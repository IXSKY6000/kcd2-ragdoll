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

def simulate(package,pose,binding="SetVelocityEx",speed=0,arms=1):
    m=model()
    d=mj.MjData(m)
    d.qvel[1]=speed
    if pose!="standing":
        # Start with both arms extended sideways.
        half=np.sqrt(.5)
        d.qpos[2]=.16
        d.qpos[3:7]=[half,half if pose=="supine" else -half,0,0]
        for side,direction in [("L",1),("R",-1)]:
            j=m.body(side+"shoulder").jntadr[0]
            a=m.jnt_qposadr[j]
            d.qpos[a:a+4]=[half,0,direction*half,0]
    mj.mj_forward(m,d)
    lua=LuaRuntime(unpack_returned_tuples=True)
    with zipfile.ZipFile(package) as archive:
        pak=archive.read("Data/fedhoria_kcd.pak")
    with zipfile.ZipFile(io.BytesIO(pak)) as archive:
        code=archive.read('Scripts/Mods/fedhoria_kcd.lua').decode()
    def vec(x,y,z):
        return lua.table(x=float(x),y=float(y),z=float(z))
    def arr(v):
        return np.array([v.x,v.y,v.z],dtype=float)
    def impulse(idx,pt,direction,n):
        if idx<0: return
        mj.mj_applyFT(m,d,arr(direction)*(n/m.opt.timestep),np.zeros(3),arr(pt),idx+1,d.qfrc_applied)
    def locate(name):
        xyz=d.body(name).xpos.copy()
        if name=='chest': xyz+=d.body(name).xmat.reshape((3,3))[:,2]*.115
        return vec(*xyz)
    def velocity(name,angular):
        v=np.zeros(6)
        mj.mj_objectVelocity(m,d,mj.mjtObj.mjOBJ_BODY,m.body(name).id,v,0)
        return vec(*(v[:3] if angular else v[3:]))
    pulses=[]
    def launch(v,w):
        pulses.append(g.time)
        d.qvel[:3]=arr(v)
        d.qvel[3:]=0
        if w is not None:
            d.qvel[3:6]=d.body("pelvis").xmat.reshape((3,3)).T @ arr(w)
    g=lua.globals()
    g.launch,g.binding=launch,binding
    g.locate,g.impulse,g.velocity=locate,impulse,velocity
    g.names=lua.table_from([m.body(i).name for i in range(1,m.nbody)])
    g.center=lambda:vec(*d.subtree_com[1])

    lua.execute("""
        time=0
        Script={SetTimer=function(ms,fn) if ms>1 then callback=fn end end}
        player={id=1,GetWorldPos=function() return locate("pelvis") end}
        npc={id=2,class="NPC",actor={IsDead=function() return time>0 end}}
        function npc:GetWorldPos() return locate("pelvis") end
        function npc:GetVelocity() return velocity("pelvis",false) end
        function npc:GetMass() return 80 end
        function npc:GetCenterOfMassPos() return center() end
        function npc:GetBoneNameFromTable(i)
            local name=names[i+1]
            if name then return name:gsub("^([LR])hip","%1thigh"):gsub("^([LR])shoulder","%1upperarm") end
        end
        local function key(name) return name:gsub("thigh","hip"):gsub("upperarm","shoulder") end
        function npc:GetBonePos(name) return locate((key(name))) end
        function npc:GetBoneVelocity(slot,name) return velocity(key(name),false) end
        function npc:GetBoneAngularVelocity(slot,name) return velocity(key(name),true) end
        function npc:AddImpulse(id,p,dir,n) impulse(id,p,dir,n) end
        if binding~="AddImpulse" then
            npc[binding]=function(self,v,w) launch(v,w) end
        end
        Physics={RayWorldIntersection=function(p,v)
            if p.z>=0 and p.z<=-v.z then return {{dist=p.z}} end
            return {}
        end}
        System={GetCurrTime=function() return time end,
                GetEntity=function() return npc end,
                GetEntitiesInSphere=function() return {npc} end,LogAlways=function(m) report(m) end}
    """)
    lua.execute("""
        PHYSICPARAM_CONSTRAINT,PHYSICPARAM_REMOVE_CONSTRAINT=10,11
        function npc:SetPhysicParams() worldPins=true end
    """)
    logs=[]
    g.report=logs.append
    lua.execute(code)
    g.callback()
    g.FedhoriaKCD.set("bras",str(arms))
    angles,heights,wrist=[],[],[]
    rolling=False
    for i in range(1,151):
        g.time=i*.034
        start=len(logs)
        g.callback()
        for line in logs[start:]:
            if " | sol | " in line: rolling=True
            if " | repos | " in line: rolling=False
        mj.mj_step(m,d)
        d.qfrc_applied[:]=0
        mj.mj_step(m,d,nstep=16)
        if rolling:
            chest=d.body("chest")
            angles.append(np.degrees(np.arcsin(chest.xmat[6])))
            heights.append(d.body("pelvis").xpos[2])
            wrist.append((d.body("Lhand").xpos-chest.xpos) @ chest.xmat.reshape((3,3)))
    report="\n".join(logs)
    assert not g.worldPins and "repos" in report and len(angles)>0,report
    low,high,peak=min(angles),max(angles),max(heights)
    displacement=np.linalg.norm(np.ptp(wrist,axis=0))
    print(f"{pose:>8} {binding:>13} speed={speed:.1f} arms={arms} "
          f"roll={low:.0f}..{high:.0f} deg peak pelvis={peak:.2f} m "
          f"wrist range={displacement:.2f} m pulses={pulses}")
    assert "refuse" not in report and "controle des os" not in report,report
    assert low < -8 and high > 8 and 35 < high-low < 120
    assert peak < (.55 if pose=="standing" else .25)
    assert .1 < displacement < .95
    assert len(pulses)==(0 if binding=="AddImpulse" else 2)
    if pulses: assert .54 <= pulses[1]-pulses[0] <= .60
    assert 30<=len(angles)<=33
    return displacement

if __name__=="__main__":
    root=Path(__file__).resolve().parents[1]
    import sys
    sys.path.insert(0,str(root))
    from build import build
    package=build(True,flat=True)
    for pose in ("supine","prone"):
        for binding in ("SetVelocityEx","SetVelocity","AddImpulse"):
            travel=simulate(package,pose,binding)
            if pose=="supine" and binding=="SetVelocityEx": active=travel
    for speed in (-1.6,-.8,.8,1.6):
        simulate(package,"standing",speed=speed)
    assert active > simulate(package,"supine",arms=0)+.03
