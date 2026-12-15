"""Optional physics smoke test: standalone articulated proxy on a level plane.
Needs Python, numpy, mujoco 3.3 and lupa with Lua 5.1. No game assets.
"""
import re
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

def simulate(speed,sign,package,spread=False,guided=False):
    m=model()
    d=mj.MjData(m)
    d.qvel[1]=speed
    if spread:
        # Start supine with both arms extended sideways. No prior hand drive.
        half=np.sqrt(.5)
        d.qpos[2]=.16
        d.qpos[3:7]=[half,half,0,0]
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
        # Isolate the guides in the second supine trial.
        if idx<0 or guided: return
        mj.mj_applyFT(m,d,arr(direction)*(n/m.opt.timestep),np.zeros(3),arr(pt),idx+1,d.qfrc_applied)
    def locate(name):
        xyz=d.body(name).xpos.copy()
        if name=='chest': xyz+=d.body(name).xmat.reshape((3,3))[:,2]*.115
        return vec(*xyz)
    def velocity(name,angular):
        v=np.zeros(6)
        mj.mj_objectVelocity(m,d,mj.mjtObj.mjOBJ_BODY,m.body(name).id,v,0)
        return vec(*(v[:3] if angular else v[3:]))
    # Approximate the native point constraint with a damped, capped spring.
    grips={}
    def constrain(kind,params):
        if kind==11:
            grips.pop(params.id)
        elif params.action==1:
            grips[params.id]["target"]=arr(params.pivot1)
            grips[params.id]["limit"]=params.max_pull_force
        else:
            body=d.body(params.entity_part_id_1+1)
            local=body.xmat.reshape(3,3).T@(arr(params.pivot)-body.xpos)
            grips[params.id]=dict(body=body,local=local)
        return params.id
    def advance_guides():
        for grip in grips.values():
            body=grip["body"]
            pos=body.xpos+body.xmat.reshape(3,3)@grip["local"]
            jac=np.empty((3,m.nv))
            mj.mj_jac(m,d,jac,None,pos,body.id)
            force=850*(grip["target"]-pos)-60*(jac@d.qvel)
            d.qfrc_applied[:]+=jac.T@force/max(1,np.linalg.norm(force)/grip["limit"])
    g=lua.globals()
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
        SinglePlayer={Client={OnHit=function() end}}
        Physics={RayWorldIntersection=function(p,v)
            if p.z>=0 and p.z<=-v.z then return {{dist=p.z}} end
            return {}
        end}
        System={GetCurrTime=function() return time end,
                GetEntity=function() return npc end,
                GetEntitiesInSphere=function() return {npc} end,LogAlways=function(m) report(m) end}
    """)
    if guided:
        g.constrain=constrain
        lua.execute("""
            PHYSICPARAM_CONSTRAINT,PHYSICPARAM_REMOVE_CONSTRAINT=10,11
            function npc:SetPhysicParams(kind,params) return constrain(kind,params) end
        """)
    logs=[]
    g.report=logs.append
    lua.execute(code)
    g.callback()
    if not spread:
        g.SinglePlayer.Client.OnHit(g.SinglePlayer.Client,lua.table(target=g.npc,pos=vec(.075*sign,.105,1.26)))
    else:
        g.FedhoriaKCD.set("roulis","0")
    distances=[]
    swing="Rankle" if sign>0 else "Lankle"
    height,travel,peak=0,0,0
    for i in range(1,151):
        g.time=i*.034
        g.callback()
        if grips:
            for _ in range(17):
                advance_guides()
                mj.mj_step(m,d)
                d.qfrc_applied[:]=0
        else:
            mj.mj_step(m,d)
            d.qfrc_applied[:]=0
            mj.mj_step(m,d,nstep=16)
        if spread and .6<g.time<2.8:
            target=d.body("pelvis").xpos*.4+arr(locate("chest"))*.6
            target+=d.body("chest").xmat.reshape((3,3))[:,1]*.15
            distances.append([np.linalg.norm(d.body(k+"hand").xpos-target) for k in ("L","R")])
        peak=max(peak,d.body("pelvis").xpos[2])
        if g.time<.44:
            foot=d.body(swing).xpos
            height=max(height,foot[2])
            travel=max(travel,abs(foot[1]))
    if spread:
        median=np.median(distances,axis=0)
        assert not grips
        print("Guide only" if guided else "Impulses only","supine wrist distances (m)",median)
        assert np.max(median)<.24
        return
    report="\n".join(logs)
    match=re.search(r"pas vises=(\d+) .*amplitude=(\d+) deg .*distance main min=(\d+) cm",report)
    assert match and "repos" in report,report
    steps,arc,hand=map(int,match.groups())
    print(f"v={speed:.1f} side={sign:+} steps={steps} foot z={height:.2f} m "
          f"foot travel={travel:.2f} m roll={arc} deg nearest hand={hand} cm")
    assert steps>=1 and peak<1.01 and d.body("pelvis").xpos[2]<.45
    assert 35<=arc<=165 and hand<14
    if speed==0:
        assert height>.12 and travel>.12

if __name__=="__main__":
    root=Path(__file__).resolve().parents[1]
    import sys
    sys.path.insert(0,str(root))
    from build import build
    package=build(True,flat=True)
    simulate(0,1,package,spread=True)
    simulate(0,1,package,spread=True,guided=True)
    for sign in (-1,1):
        for speed in (0,.8,1.7):
            simulate(speed,sign,package)
