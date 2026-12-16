"""Optional physics smoke test: standalone articulated proxy on a level plane.
Needs Python, numpy, mujoco 3.3 and lupa with Lua 5.1. No game assets.
"""
from pathlib import Path
import zipfile
import io
import numpy as np
import mujoco as mj
from lupa.lua51 import LuaRuntime

def model(proxy="", crate=False):
    if crate:
        return mj.MjModel.from_xml_string("""
        <mujoco><option timestep="0.002" integrator="implicitfast"/>
        <worldbody>
            <geom type="plane" size="5 5 .05" contype="2" conaffinity="1"/>
            <body name="crate" pos="0 0 .11"><freejoint/>
                <geom type="box" size=".1 .1 .1" mass="1" contype="1" conaffinity="2"/>
            </body>""" + proxy + "</worldbody></mujoco>")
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
    return mj.MjModel.from_xml_string(xml+"</body>"+proxy+"</worldbody></mujoco>")

def simulate(package, sign, mode, period, reach, width):
    # Let the target settle before introducing the moving object.
    crate=mode in ("crate","all")
    m=model(crate=crate)
    d=mj.MjData(m)
    half=np.sqrt(.5)
    if crate:
        mj.mj_step(m,d,nstep=800)
        wrist="crate"
        anchor=d.body(wrist).xpos.copy()
    else:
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
    g.root=vec(*d.body("crate" if crate else "pelvis").xpos)
    g.reach,g.width=reach,width
    lua.execute("""
        time=0
        Script={SetTimer=function(ms,fn) callback=fn end}
        player={id=1,GetWorldPos=function() return root end,
            human={IsWeaponDrawn=function() return true end,
                   GetItemInHand=function(self,hand) if hand==0 then return "test" end end}}
        npc={id=2,class="NPC",actor={IsDead=function() return true end,
            GetPhysicalizationProfile=function() return "ragdoll" end}}
        function npc:GetWorldPos() return root end
        held={id=3,class="PickableItem",item={
                GetId=function() return "test" end,
                GetEntityHoldingInHand=function() return player end},
              GetWorldPos=function() return base end,
              GetDirectionVector=function(self,i) if i==2 then return {x=0,y=0,z=-1} end end,
              GetLocalBBox=function()
                  return {x=-.0085,y=-width/2,z=-.11},{x=.0085,y=width/2,z=reach}
              end}
        entities={[2]=npc,[3]=held}
        System={GetCurrTime=function() return time end,
                GetEntity=function(id) return entities[id] end,
                GetEntitiesInSphere=function() return entities end,LogAlways=function(m) report(m) end}
    """)
    logs=[]
    g.report=logs.append
    lua.execute(Path(__file__).with_name("engine.lua").read_text())(g)
    lua.execute(code)
    if crate:
        # No NPC or working overlap query. Compare identical paths with and
        # without the diagnostic using only the two masks from the packaged Lua.
        g.entities[2]=None
        g.badQuery=True
        if mode=="all":
            g.FedhoriaKCD.tout()
    base=anchor.copy()
    # Keep the tip 15 mm above the floor on contact passes for both model sizes.
    base[2]=reach+(.40 if mode=="miss" else .015)
    base[1]-=.20*sign
    g.base=vec(*base)
    g.callback()
    obj=g.proxy
    assert obj and obj.gate==0,logs
    # Build exactly the set of spheres created by the Lua. The test primitive
    # has its origin on its base (see engine.lua). Local Y points down.
    xml='<body name="proxy" gravcomp="1"><freejoint/>'
    for slot in obj.slots.values():
        pos=arr(slot.pos)+np.array([0,0,.5*slot.scale])
        xyz=" ".join(map(str,pos))
        mass=obj.mass/(len(obj.slots)+1)
        xml+=(f'<geom type="sphere" pos="{xyz}" size="{slot.scale/2}" '
              f'mass="{mass}" contype="4" conaffinity="1"/>')
    new=model(xml+"</body>",crate)
    state=mj.MjData(new)
    state.qpos[:m.nq]=d.qpos
    state.qvel[:m.nv]=d.qvel
    state.qpos[-7:-4]=arr(obj.pos)
    state.qpos[-4:]=[half,-half,0,0]
    start=m.ngeom
    m,d=new,state
    m.geom_conaffinity[start:]=0
    m.geom_contype[start:]=0
    mj.mj_forward(m,d)
    assert abs(m.body("proxy").mass[0]-3)<1e-5
    def overlap():
        # The equivalent of CheckCollisions. Distances are queried even when
        # response is off. Only MuJoCo's native solver produces contact forces.
        hits=lua.table()
        for i in range(start,m.ngeom):
            for j in range(start):
                if mj.mj_geomDistance(m,d,i,j,.01,None)<0:
                    collider=g.npc if j else None
                    if mode=="blocked":
                        hits[2]=lua.table(collider=lua.table(id=9))
                    hits[1]=lua.table(collider=collider)
                    return lua.table(contacts=hits)
        return lua.table(contacts=hits)
    g.overlap=overlap
    active=0
    travel=[]
    for step in range(1,int(1.05/period)):
        g.time=step*period
        if mode!="still":
            speed=.55 if mode=="slow" else 1.4
            base[1]=anchor[1]+sign*np.clip((g.time-.12)*speed-.20,-.20,.13)
        g.base=vec(*base)
        obj.pos=vec(*d.body("proxy").xpos)
        rotation=d.body("proxy").xmat.reshape((3,3))
        obj.axis=vec(*rotation[:,1])
        g.callback()
        assert g.spawns==1 and not obj.destroyed,logs
        # Only the independent proxy gets velocity commands.
        d.qvel[-6:-3]=arr(obj.velocity)
        d.qvel[-3:]=rotation.T @ arr(obj.spin)
        active+=int(obj.gate!=0)
        m.geom_conaffinity[start:]=1 if obj.gate else 0
        m.geom_contype[start:]=2 if obj.surface else 0
        mj.mj_step(m,d,nstep=round(period/m.opt.timestep))
        travel.append(sign*(d.body(wrist).xpos[1]-initial[1]))
    peak=max(travel)
    print(f"{reach:.3f}m {mode:7s} {wrist} dt={period:.3f}s active frames={active} target shift={peak:.3f}m")
    if mode in ("touch","slow","all"):
        assert active and .005<peak<.5,(logs,travel)
    else:
        assert active==0 and max(map(abs,travel))<.01,(logs,travel)
    if crate:
        assert active==(len(travel) if mode=="all" else 0)
    else:
        assert d.body("pelvis").xpos[2]<.20
    assert not np.any(d.xfrc_applied) and not np.any(d.qfrc_applied)

if __name__=="__main__":
    root=Path(__file__).resolve().parents[1]
    import sys
    sys.path.insert(0,str(root))
    from build import build
    package=build(False,flat=True)
    for sign in (-1,1):
        for period in (.016,.034):
            for mode in ("touch","slow","miss","still","blocked","crate","all"):
                for reach,width in [(.85,.09),(.686,.06)]:
                    simulate(package,sign,mode,period,reach,width)
