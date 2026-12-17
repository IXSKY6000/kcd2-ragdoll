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
    lift=3 if mode in ("default","fatal") else int(mode in ("lift5","lift10"))
    default=mode in ("ground5","fresh5","lift5","default","fatal")
    strong=default or mode in ("launch","fresh","lift10")
    fresh=mode in ("fresh","fresh5","lift5","lift10","fatal")
    m=model(crate=crate)
    d=mj.MjData(m)
    half=np.sqrt(.5)
    if crate:
        mj.mj_step(m,d,nstep=800)
        wrist="crate"
        anchor=d.body(wrist).xpos.copy()
    elif fresh:
        mj.mj_forward(m,d)
        wrist="pelvis"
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
    if mode!="default":
        g.FedhoriaKCD.set("levee",lift)
    if not default:
        g.FedhoriaKCD.set("force",10 if strong else 1)
    if crate:
        lua.execute("""
            npc={id=2,class="BasicEntity",GetMass=function() return 1 end}
            entities[2]=npc
        """)
        if mode=="all":
            g.FedhoriaKCD.tout()
    if mode=="disabled":
        g.FedhoriaKCD.set("force",0)
    if mode=="double":
        g.FedhoriaKCD.set("force",2)
    if strong:
        g.fresh=fresh
        lua.execute("""
            function npc.actor:IsDead() return not fresh or time>=.16 end
            function npc.actor:GetPhysicalizationProfile() return self:IsDead() and "ragdoll" or "alive" end
            function npc:GetCenterOfMassPos() return com end
            function npc:GetVelocity() return velocity end
            function npc:SetVelocity(v) launch(v) end
        """)
    base=anchor.copy()
    # Keep the tip 15 mm above the floor on contact passes for both model sizes.
    base[2]=reach+(.40 if mode=="miss" else .015)
    if fresh:
        base[2]=reach+.84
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
              f'mass="{mass}" contype="0" conaffinity="0"/>')
    new=model(xml+"</body>",crate)
    state=mj.MjData(new)
    state.qpos[:m.nq]=d.qpos
    state.qvel[:m.nv]=d.qvel
    state.qpos[-7:-4]=arr(obj.pos)
    state.qpos[-4:]=[half,-half,0,0]
    start=m.ngeom
    m,d=new,state
    mj.mj_forward(m,d)
    launches=[]
    pelvis=m.body("pelvis").id if strong else None
    if strong:
        origin=d.subtree_com[pelvis].copy()
        def launch(v):
            d.qvel[:3]=arr(v)
            d.qvel[3:-6]=0
            launches.append(arr(v))
        g.launch=launch
    assert np.all(m.geom_contype[start:]==0) and np.all(m.geom_conaffinity[start:]==0)
    impulses=[]
    pending=[]
    points=[]
    def overlap():
        # Read the position assigned by Lua. Each sphere can report several
        # contacts. MuJoCo never solves those pairs (both masks stay zero).
        d.qpos[-7:-4]=arr(obj.pos)
        mj.mj_forward(m,d)
        hits=lua.table()
        points.clear()
        for i in range(start,m.ngeom):
            for j in range(1,start):
                line=np.zeros(6)
                distance=mj.mj_geomDistance(m,d,i,j,.01,line)
                if distance>=0:
                    continue
                point=(line[:3]+line[3:])/2
                points.append((j,point))
                hits[len(points)]=lua.table(collider=g.npc,partid0=i-start,
                                             partid1=j,center=vec(*point))
        return lua.table(contacts=hits)
    def impulse(part,point,direction,strength):
        pending.append((part,arr(point),arr(direction),strength))
    g.overlap=overlap
    g.receive=impulse
    lua.execute("function npc:AddImpulse(...) receive(...) end")
    travel=[]
    heights=[]
    for step in range(1,int((2.1 if strong else 1.05)/period)):
        g.time=step*period
        if mode!="still":
            speed=.55 if mode=="slow" else 1.4
            base[1]=anchor[1]+sign*np.clip((g.time-.12)*speed-.20,-.20,.13)
        g.base=vec(*base)
        if strong:
            g.com=vec(*d.subtree_com[pelvis])
            g.velocity=vec(*d.qvel[:3])
        g.callback()
        assert g.spawns==1 and not obj.destroyed and obj.gate==0 and obj.surface==0 and obj.passive,logs
        assert np.allclose(arr(obj.axis),[0,0,-1])
        assert len(pending)<=1
        for part,point,direction,n in pending:
            assert any(j==part and np.allclose(pt,point) for j,pt in points), (part,point,logs)
            assert np.allclose(direction,[0,sign,0])
            assert 0<n<=35
            # Apply exactly the recorded local impulse over one simulation step.
            mj.mj_applyFT(m,d,direction*n/m.opt.timestep,np.zeros(3),point,
                          m.geom_bodyid[part],d.qfrc_applied)
            impulses.append(n)
        mj.mj_step(m,d)
        d.qfrc_applied[:]=0
        pending.clear()
        mj.mj_step(m,d,nstep=round(period/m.opt.timestep)-1)
        travel.append(sign*(d.body(wrist).xpos[1]-initial[1]))
        if lift:
            heights.append(d.subtree_com[pelvis,2]-origin[2])
    peak=max(travel)
    if strong:
        shift=sign*(d.subtree_com[pelvis,1]-origin[1])
        extra=""
        if lift:
            if fresh:
                assert max(heights)>.02 and heights[-1]<max(heights)-.02, (max(heights), heights[-1])
            if not fresh:
                assert max(heights)<.10, max(heights)
            elif lift==3:
                assert .3 < max(heights) < .7, max(heights)
            extra=f" rise={max(heights):.3f}m"
        print(f"{reach:.3f}m {mode:8s} {wrist} dt={period:.3f}s COM shift={shift:.3f}m{extra}")
        assert len(launches)==1,(logs,launches,impulses)
        if default:
            assert len(impulses)==1 and impulses[0]<=12,(logs,impulses)
            assert np.allclose(launches[0],[0,2.25*sign,lift if fresh else 0]),launches
            assert any("x5" in msg for msg in logs) and shift>.05,(shift,logs)
        else:
            assert not impulses and np.allclose(launches[0],[0,6*sign,lift]),launches
            assert any("Vecteur 3D" in msg for msg in logs),logs
            assert shift>1.0,(shift,logs)
        assert any("Deplacement horizontal" in msg for msg in logs),logs
        return
    print(f"{reach:.3f}m {mode:8s} {wrist} dt={period:.3f}s impulses={impulses} target shift={peak:.3f}m")
    if mode in ("touch","slow","all","double"):
        assert impulses and .002<peak<1.5,(logs,peak)
        assert np.isclose(impulses[0],(1 if crate else 2.5)*speed*(2 if mode=="double" else 1))
    else:
        assert not impulses and max(map(abs,travel))<.01,(logs,peak)
    if not crate:
        assert d.body("pelvis").xpos[2]<.20
    assert not np.any(d.xfrc_applied) and not np.any(d.qfrc_applied)

def simulate_shot(package, kind, fresh, fallback, power, lift=0):
    """Drive the packaged OnHit and followLaunch using a free articulated body."""
    with zipfile.ZipFile(package) as outer:
        pak = outer.read("Data/fedhoria_kcd.pak")
    with zipfile.ZipFile(io.BytesIO(pak)) as archive:
        code = archive.read("Scripts/Mods/fedhoria_kcd.lua").decode()
    m = model()
    d = mj.MjData(m)
    pelvis = m.body("pelvis").id
    if not fresh:
        d.qpos[2] = .16
        d.qpos[3:7] = [np.sqrt(.5), np.sqrt(.5), 0, 0]
        mj.mj_step(m, d, nstep=800)
    mj.mj_forward(m, d)
    lua = LuaRuntime(unpack_returned_tuples=True)
    g = lua.globals()
    logs, launches = [], []
    def launch(v):
        launches.append([v.x, v.y, v.z])
        d.qvel[:3] = launches[-1]
    def vector(v):
        return lua.table(x=float(v[0]), y=float(v[1]), z=float(v[2]))
    names = {"Hips":"pelvis", "Spine2":"chest", "LeftUpLeg":"Lhip", "RightUpLeg":"Rhip",
             "LeftLeg":"Lknee", "RightLeg":"Rknee", "LeftArm":"Lshoulder", "RightArm":"Rshoulder"}
    g.joints = lua.table_from(list(names))
    g.jointPosition = lambda name: vector(d.body(names[name]).xpos)
    g.launch, g.report = launch, logs.append
    g.kind, g.fallback, g.fresh = kind, fallback, fresh
    g.com = vector(d.subtree_com[pelvis])
    g.origin = vector(d.subtree_com[pelvis] - [0, 10, 0])
    lua.execute("""
        time=0
        Script={SetTimer=function(ms,fn) callback=fn end}
        player={id=1,GetWorldPos=function() return origin end}
        body={id=2,class="NPC",actor={IsDead=function() return not fresh or fired==true end}}
        function body:GetCenterOfMassPos() return com end
        function body:GetWorldPos() return com end
        function body:GetVelocity() return velocity end
        function body:GetBoneNameFromTable(i) return joints[i+1] end
        function body:GetBonePos(name) return jointPosition(name) end
        function body:SetVelocityEx(v,w)
            assert(w.x==0 and w.y==0 and w.z==0)
            launch(v)
        end
        SinglePlayer={Client={OnHit=function() fired=true end}}
        System={GetCurrTime=function() return time end,
            GetEntity=function(id) if id==2 then return body end end,
            LogAlways=function(line) report(line) end}
    """)
    lua.execute(code)
    if lift:
        g.FedhoriaKCD.set("levee_projectile", lift)
    if power != 4:
        g.FedhoriaKCD.set("projectile", power)
    lua.execute("""
        local hit={type=kind,shooterId=1,target=body,pos=com}
        if not fallback then hit.dir={x=0,y=17,z=0} end
        SinglePlayer.Client:OnHit(hit)
    """)
    start = d.subtree_com[pelvis, 1]
    movement = None
    heights = []
    for step in range(160):
        g.time = step * .016
        g.com = vector(d.subtree_com[pelvis])
        g.velocity = vector(d.qvel[:3])
        g.callback()
        sample = launches and movement is None
        if sample:
            initial_z = d.subtree_com[pelvis, 2]
            before = [d.body(name).xpos[1] for name in names.values()]
        mj.mj_step(m, d, nstep=8)
        if launches:
            heights.append(d.subtree_com[pelvis, 2] - initial_z)
        if sample:
            movement = np.array([d.body(name).xpos[1] for name in names.values()]) - before
    shift = d.subtree_com[pelvis, 1] - start
    assert len(launches) == 1 and np.allclose(launches[0], [0, 1.2*power, lift if fresh else 0]), (launches, logs)
    assert any("Tir | Deplacement horizontal" in entry for entry in logs), logs
    assert np.min(movement) > 0, (movement, logs)
    if not fresh and lift:
        assert max(heights) < .10 and shift > .05, (max(heights), shift, logs)
    elif lift:
        assert .3 < max(heights) < .7 and heights[-1] < .1, (max(heights), heights[-1], logs)
        assert .5 < shift < 4, (shift, logs)
    elif power == 2:
        assert .05 < shift < 2.5, (shift, logs)
    elif power in (3, 4):
        assert .15 < shift < 5 and max(heights) < .15, (shift, max(heights), logs)
    else:
        assert 8 < shift < 13, (shift, logs)
    print(f"projectile {kind} x{power} fresh={fresh} fallback={fallback} COM shift={shift:.3f}m lift={lift} rise={max(heights):.3f}m")

if __name__=="__main__":
    root=Path(__file__).resolve().parents[1]
    import sys
    sys.path.insert(0,str(root))
    from build import build
    package=build(False,flat=True)
    for kind in ("arrow", "bolt", "bullet"):
        for fresh in (False, True):
            for fallback in (False, True):
                for power in (2, 3, 4, 10):
                    simulate_shot(package, kind, fresh, fallback, power)
                simulate_shot(package, kind, fresh, fallback, 2, lift=3)
    for sign in (-1,1):
        for period in (.016,.034):
            for mode in ("touch","slow","double","miss","still","disabled","crate","all","launch","fresh","ground5","fresh5","lift5","lift10","default","fatal"):
                for reach,width in [(.85,.09),(.686,.06)]:
                    simulate(package,sign,mode,period,reach,width)
