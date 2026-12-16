"""Optional physics smoke test: standalone articulated proxy on a level plane.
Needs Python, numpy, mujoco 3.3 and lupa with Lua 5.1. No game assets.
"""
from pathlib import Path
import zipfile
import io
import numpy as np
import mujoco as mj
from lupa.lua51 import LuaRuntime

def model():
    xml = """
    <mujoco><option timestep="0.002" gravity="0 0 -9.81" integrator="implicitfast"/>
    <default>
        <geom type="capsule" friction=".75 .01 .001" contype="1" conaffinity="2"/>
        <joint damping="1.8" armature="0.04"/>
    </default>
    <worldbody>
        <geom type="plane" size="5 5 .05" contype="2" conaffinity="1"/>
        <body name="pelvis" pos="0 0 .935">
          <freejoint/>
          <geom fromto="-.103 0 .04 .103 0 .04" size=".119" mass="15"/>
          <body name="chest" pos="0 0 .216">
            <joint type="ball" range="0 41" damping="6"/>
            <geom type="box" pos="0 0 .125" size=".169 .101 .173" mass="25"/>
            <body name="head" pos="0 0 .447">
                <joint type="ball" range="0 35"/>
                <geom fromto="0 0 -.044 0 0 .079" size=".096" mass="5"/>
            </body>"""
    for side,x in [('L',-1),('R',1)]:
        xml+=f"""
            <body name="{side}shoulder" pos="{x*.199} 0 .26">
                <joint type="ball" range="0 150"/>
                <geom fromto="0 0 0 0 0 -.288" size=".053" mass="2.3"/>
                <body name="{side}elbow" pos="0 0 -.288">
                    <joint axis="1 0 0" range="0 148"/>
                    <geom fromto="0 0 0 0 0 -.263" size=".043" mass="1.45"/>
                    <body name="{side}hand" pos="0 0 -.263">
                        <geom fromto="0 0 0 0 0 -.105" size=".038" mass=".65"/>
                    </body>
                </body>
            </body>"""
    xml+="</body>"
    for side,x in [('L',-1),('R',1)]:
        xml+=f"""
          <body name="{side}hip" pos="{x*.106} 0 0">
            <joint axis="1 0 0" range="-35 120" damping="3"/>
            <joint axis="0 1 0" range="-35 35" damping="3"/>
            <joint axis="0 0 1" range="-25 25" damping="2"/>
            <geom fromto="0 0 0 0 0 -.421" size=".084" mass="7.5"/>
            <body name="{side}knee" pos="0 0 -.421">
              <joint axis="1 0 0" range="-136 0" damping="2"/>
              <geom fromto="0 0 0 0 0 -.423" size=".06" mass="4"/>
              <body name="{side}ankle" pos="0 0 -.423">
                <joint axis="1 0 0" range="-29 28"/>
                <geom type="box" size=".061 .121 .047" pos="0 .053 -.043" mass="1.5"/>
                <body name="{side}toe" pos="0 .15 -.043"/>
              </body>
            </body>
          </body>"""
    return mj.MjModel.from_xml_string(xml+"</body></worldbody></mujoco>")

def simulate(package, sign, mode, period):
    # Rest the articulated body on the floor, then sweep a virtual segment
    # past the forearm. The Lua in the shipped PAK does all contact decisions.
    m=model()
    d=mj.MjData(m)
    half=np.sqrt(.5)
    d.qpos[2]=.16
    d.qpos[3:7]=[half,half,0,0]
    for side,direction in [("L",1),("R",-1)]:
        j=m.body(side+"shoulder").jntadr[0]
        a=m.jnt_qposadr[j]
        d.qpos[a:a+4]=[half,0,direction*half,0]
    mj.mj_step(m,d,nstep=800)
    wrist="Lhand" if sign<0 else "Rhand"
    elbow="Lelbow" if sign<0 else "Relbow"
    anchor=(d.body(elbow).xpos+d.body(wrist).xpos)/2
    initial=d.body(wrist).xpos.copy()
    lua=LuaRuntime(unpack_returned_tuples=True)
    with zipfile.ZipFile(package) as archive:
        pak=archive.read("Data/fedhoria_kcd.pak")
    with zipfile.ZipFile(io.BytesIO(pak)) as archive:
        code=archive.read('Scripts/Mods/fedhoria_kcd.lua').decode()
    def vec(x,y,z):
        return lua.table(x=float(x),y=float(y),z=float(z))
    def arr(v):
        return np.array([v.x,v.y,v.z],dtype=float)
    g=lua.globals()
    contacts=[]
    def impulse(idx,pt,direction,n):
        assert idx>0 and n<=9
        contacts.append((g.time,m.body(idx).name,n))
        mj.mj_applyFT(m,d,arr(direction)*(n/m.opt.timestep),np.zeros(3),arr(pt),idx,d.qfrc_applied)
    def ray(pos,delta):
        geom=np.array([-1],dtype=np.int32)
        axis=arr(delta)
        length=np.linalg.norm(axis)
        axis/=length
        distance=mj.mj_ray(m,d,arr(pos),axis,None,True,-1,geom)
        if not 0<=distance<=length:
            return lua.table()
        body=int(m.geom_bodyid[geom[0]])
        hit=lua.table(pos=vec(*(arr(pos)+distance*axis)),dist=distance,partid=body)
        if body: hit.entity=g.npc
        return lua.table_from([hit])
    g.ray,g.impulse=ray,impulse
    g.root=vec(*d.body("pelvis").xpos)
    lua.execute("""
        time=0
        Script={SetTimer=function(ms,fn) callback=fn end}
        player={id=1,GetWorldPos=function() return root end,
            GetAttachmentBone=function() return "RightWeaponSlot" end,
            GetBonePos=function() return base end,
            GetBoneLocal=function(self,name,dir) return {x=dir.x,y=-dir.y,z=-dir.z} end,
            human={IsWeaponDrawn=function() return true end,
                   GetItemInHand=function(self,hand) if hand==0 then return "test" end end}}
        npc={id=2,class="NPC",actor={IsDead=function() return true end}}
        function npc:GetWorldPos() return root end
        function npc:GetMass() return 80 end
        function npc:AddImpulse(id,p,dir,n) impulse(id,p,dir,n) end
        Physics={RayWorldIntersection=function(p,v) return ray(p,v) end}
        System={GetCurrTime=function() return time end,
                GetEntity=function() return npc end,
                GetEntitiesInSphere=function() return {npc} end,LogAlways=function(m) report(m) end}
    """)
    logs=[]
    g.report=logs.append
    lua.execute(code)
    if mode=="off":
        g.FedhoriaKCD.set("contact","0")
    for step in range(int(.85/period)):
        g.time=step*period
        base=anchor.copy()
        base[2]+=.82 if mode!="miss" else 1.25
        if mode!="still":
            base[1]+=sign*np.clip((g.time-.30)*3,-.25,.25)
        g.base=vec(*base)
        g.callback()
        mj.mj_step(m,d)
        d.qfrc_applied[:]=0
        mj.mj_step(m,d,nstep=int(round(period/m.opt.timestep))-1)
    change=d.body(wrist).xpos-initial
    print(f"{mode:6s} {wrist} dt={period:.3f}s contacts={len(contacts)} wrist shift={change[1]:.3f}m")
    if mode=="touch":
        assert len(contacts)==1 and contacts[0][1]==elbow,(contacts,logs)
        assert 0.01 < sign*change[1] < .6
    else:
        assert not contacts and np.linalg.norm(change)<.01,(contacts,logs)
    assert d.body("pelvis").xpos[2]<.20

if __name__=="__main__":
    root=Path(__file__).resolve().parents[1]
    import sys
    sys.path.insert(0,str(root))
    from build import build
    package=build(False,flat=True)
    for sign in (-1,1):
        for period in (.016,.034):
            for mode in ("touch","miss","still","off"):
                simulate(package,sign,mode,period)
