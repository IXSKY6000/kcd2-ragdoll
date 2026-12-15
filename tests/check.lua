-- Minimal retail API doubles. These tests run without the game.
local file=assert(io.open(arg[1],"rb"))
local source=file:read("*a")
file:close()
local diagnostic=arg[3]=="True"
local total=0
local function check(label,test)
    test()
    total=total+1
    print("ok "..total.." - "..label)
end
local function near(a,b,tol)
    assert(math.abs(a-b)<(tol or 1e-6),a.." ~= "..b)
end
local function v(x,y,z) return {x=x,y=y,z=z} end
local function mag(p) return math.sqrt(p.x*p.x+p.y*p.y+p.z*p.z) end
local z,front=v(0,0,0),v(0,1,0)
local function skeleton()
    local p={pelvis=v(0,0,0.93),chest=v(0,0,1.30),neck=v(0,0,1.50),head=v(0,0,1.65)}
    for _,side in ipairs({"L","R"}) do
        local sign=side=="L" and -1 or 1
        for key,data in pairs({hip={0.10,0,0.92},knee={0.11,0,0.51},ankle={0.12,0,0.1},
            toe={0.12,0.15,0.05},shoulder={0.2,0,1.46},elbow={0.3,0,1.2},hand={0.35,0,0.98}}) do
            p[side..key]=v(data[1]*sign,data[2],data[3])
        end
    end
    return p
end
local function frame(t,ground)
    return {now=t, dt=1/30, pos=skeleton(), spin={}, velocity=v(0,0,-1),
            chestVz=-1,ground=ground}
end
local function ignore() end
local function world()
    local w={time=0, queue={}, entities={}, commands={}, messages={}, ground=true, called=0}
    w.player={id=1,GetWorldPos=function() return z end}
    w.ent_all=287
    w.hud={}
    w.Game={SendInfoText=function(msg) table.insert(w.hud,msg) end}
    w.SinglePlayer={Client={OnHit=function(self,hit)
        w.called=w.called+1
        return "chain",hit.target
    end}}
    w.System={
        GetCurrTime=function() return w.time end,
        GetEntity=function(id) return w.entities[id] end,
        GetEntitiesInSphereByClass=function(pos,r,class)
            assert(pos==z and r==30)
            local found={}
            for id,e in pairs(w.entities) do
                if e.class==class then found[id]=e end
            end
            return found
        end,
        LogAlways=function(line) table.insert(w.messages,line) end,
        AddCCommand=function(key,command) w.commands[key]=command end
    }
    w.Physics={RayWorldIntersection=function(pos,dir,max,mask,skip)
        assert(mask==287 and max==1 and skip and dir.z<0)
        if w.ground and pos.z<=-dir.z then return {{dist=pos.z, normal=v(0,0,1)}} end
        return {}
    end}
    w.Script={SetTimer=function(ms,fn)
        table.insert(w.queue,{due=w.time+ms*0.001,fn=fn})
    end}
    w.UIAction={RegisterEventSystemListener=function(t,channel,event,method)
        assert(channel=="System" and event=="OnGameplayStarted")
        w.restart=t[method]
    end}
    function w:wait(dt)
        local stop=self.time+dt
        while #self.queue>0 do
            table.sort(self.queue,function(a,b) return a.due<b.due end)
            if self.queue[1].due>stop then break end
            local item=table.remove(self.queue,1)
            self.time=item.due
            item.fn()
        end
        self.time=stop
    end
    function w:cmd(key)
        local call=assert(loadstring(assert(self.commands["fed_"..key])))
        setfenv(call,self)()
        return self.messages[#self.messages]
    end
    function w:npc(id,class)
        local e={id=id,class=class or "NPC",p=skeleton(),pushes={},dead=false,velocity=z}
        self.entities[id]=e
        e.actor={IsDead=function() return e.dead end, IsUnconscious=function() return e.out end,
            GetHeadPos=function() return e.p.head end}
        e.human={IsMounted=function() return e.horse end}
        function e:GetWorldPos() return z end
        function e:GetVelocity() return self.velocity end
        e.launches={}
        function e:SetVelocity(velocity)
            assert(self.dead or self.hp==0)
            table.insert(self.launches,velocity)
        end
        function e:GetDirectionVector() return front end
        local joints={"Pelvis","Spine2","Neck","Head"}
        for _,side in ipairs({"L","R"}) do
            for _,name in ipairs({"Thigh","Calf","Foot","Toe0","UpperArm","Forearm","Hand"}) do
                table.insert(joints,side.." "..name)
            end
        end
        local keys={"pelvis","chest","neck","head","Lhip","Lknee","Lankle","Ltoe","Lshoulder",
            "Lelbow","Lhand","Rhip","Rknee","Rankle","Rtoe","Rshoulder","Relbow","Rhand"}
        function e:GetBoneNameFromTable(index)
            if joints[index+1] then return "Bip01 "..joints[index+1] end
        end
        function e:GetBonePos(name)
            for i,k in ipairs(keys) do
                if self:GetBoneNameFromTable(i-1)==name then return self.p[k] end
            end
        end
        function e:GetBoneVelocity(slot,name) return self.velocity end
        function e:GetBoneAngularVelocity(slot,name) return z end
        function e:AddImpulse(part,pos,dir,n)
            assert((self.dead or self.hp==0) and not self.horse and (not self.out or self.hp==0))
            near(mag(dir),1)
            assert(n>0 and n<=17.5 and mag(pos)<4)
            self.pushes[#self.pushes+1]={key=keys[part+1] or "auto",n=n,dir=dir}
        end
        return e
    end
    setmetatable(w,{__index=_G})
    setfenv(assert(loadstring(source)),w)()
    return w
end
local w=world()
w.FedhoriaKCD=nil
local Fedh,cord=setfenv(assert(loadstring(source.."\nreturn Fedh,cord")),w)()
check("planted leg loads the floor, swing clears it, no body lift or velocity override",function()
    for _,dt in ipairs({1/30,0.048,0.075}) do
        for _,mass in ipairs({54,80,105}) do
            local s=Fedh.new(0,z,front)
            s.mass=mass
            local load,lift,seen,first=false,false,false,nil
            for i=1,math.floor(1.7/dt) do
                local f=frame(i*dt,true)
                f.dt,f.velocity,f.height=dt,z,1.3
                local net=v(0,0,0)
                Fedh.step(s,f,function(k,p,j,c)
                    assert(mag(j)<=14.00001)
                    if c=="Lplant+" and j.z< -3 then load=true end
                    if c=="Rplant+" and j.z>1 then lift=true end
                    net.x,net.y,net.z=net.x+j.x,net.y+j.y,net.z+j.z
                end)
                near(mag(net),0)
                if s.step then
                    first=first or s.step.side
                    seen=seen or first~=s.step.side
                end
            end
            assert(s.mode=="chute" and first=="R" and seen and lift and load)
        end
    end
end)
check("centre of mass, speed, terrain and a missing foothold change the plan",function()
    local function plan(x,speed,probe)
        local s=Fedh.new(0,z,front)
        local f=frame(0.033,true)
        f.center,f.velocity=v(x,0,0.97),v(0,speed,0)
        f.floorAt=probe or function(pt) return pt.y>0.1 and 0.065 or 0 end
        Fedh.step(s,f,ignore)
        return s.step
    end
    local left,right=plan(-0.15,0),plan(0.15,0.9)
    assert(left.side=="L" and right.side=="R")
    assert(right.target.y>left.target.y and right.target.x>0.16)
    near(right.target.z,0.15)
    assert(not plan(0,0,function(pt) if pt.y<0.08 then return 0 end end))
    assert(not plan(0,0,function() return nil end))
end)
check("ground roll changes direction under damping with zero net translation",function()
    for _,sign in ipairs({-1,1}) do
        local s=Fedh.new(0,z,front,v(sign*0.18,0.35,0.17))
        local angle,omega,high,low=0,0,0,0
        for i=0,96 do
            local f=frame(i/30,true)
            f.contact,f.height=true,0.17
            f.pos.pelvis,f.pos.chest,f.pos.head=v(0,0,0.17),v(0,0.37,0.17),v(0,0.72,0.17)
            for _,key in ipairs({"Lshoulder","Rshoulder"}) do
                local r=key=="Lshoulder" and -0.2 or 0.2
                f.pos[key]=v(r*math.cos(angle),0.50,0.17-r*math.sin(angle))
            end
            f.spin.chest=v(0,omega,0)
            local torque,net=0,v(0,0,0)
            local keep=Fedh.step(s,f,function(k,p,j,channel)
                assert(f.now>=0.08 and f.now<3.2)
                net.x,net.y,net.z=net.x+j.x,net.y+j.y,net.z+j.z
                if channel:match("^roll") then torque=torque+(p.z-0.17)*j.x-p.x*j.z end
            end)
            assert(keep==(i<96))
            near(mag(net),0)
            omega=omega*0.90+torque/2.5
            angle=angle+omega/30
            high,low=math.max(high,angle*sign),math.min(low,angle*sign)
            assert(math.abs(angle)<1.50)
        end
        assert(high>0.65 and low< -0.55)
    end
end)
check("hand tracks the same surface point after translation, fall and rotation",function()
    local s=Fedh.new(0,z,front,v(0.09,0.115,1.18))
    local f=frame(0,true)
    Fedh.step(s,f,ignore)
    assert(s.anchor.measured and s.reachSide=="R")
    local function transform(p) return v(1+p.y,0.2+p.z,0.18+p.x) end
    for key,p in pairs(f.pos) do f.pos[key]=transform(p) end
    f.now,f.height,f.contact=0.4,0.18,true
    Fedh.step(s,f,ignore)
    f.now=0.6
    f.pos.Rhand=transform(s.hit)
    Fedh.step(s,f,ignore)
    near(s.handDistance,0)
    f.pos.Rhand.x=f.pos.Rhand.x+0.12
    f.now=0.72
    local pulling=false
    Fedh.step(s,f,function(k,p,j,c) if c=="cordR+" and j.x<0 then pulling=true end end)
    near(s.handDistance,0.12)
    assert(pulling)
end)
check("opposite hand reaches an injured arm and missing data selects the abdomen",function()
    local s=Fedh.new(0,z,front,v(-0.31,0,1.16))
    Fedh.step(s,frame(0,true),ignore)
    assert(s.reachSide=="R" and s.anchor.measured)
    local fallback=Fedh.new(0,z,front)
    Fedh.step(fallback,frame(0,true),ignore)
    assert(not fallback.anchor.measured and fallback.anchor.a=="pelvis")
end)
check("early contact, bounce and second landing never restart support or timer",function()
    local s=Fedh.new(0,z,front)
    local f=frame(0.1,true)
    f.contact=true
    Fedh.step(s,f,function() error("pause on impact") end)
    f.contact,f.ground,f.now=false,false,0.5
    Fedh.step(s,f,function() error("ground drive in air") end)
    f.ground,f.now,f.contact=true,1.2,true
    Fedh.step(s,f,ignore)
    near(s.landed,0.1)
    f.now=3.31
    assert(not Fedh.step(s,f,ignore))
end)
check("angular servo gain, opposition, saturation and fade",function()
    local angle=0.1
    local aim=v(0,math.sin(angle),math.cos(angle))
    local axis=v(0,0,1)
    near(Fedh.correction(axis,aim,z,1,1).x,-1.5)
    near(Fedh.correction(axis,aim,v(-1.5,0,2),1,1).x,0)
    near(mag(Fedh.correction(axis,front,z,1,0.5)),200*math.pi/180)
end)
check("closed loop reduces a torso angle error without net translation",function()
    local s=Fedh.new(0,z,front)
    local angle,omega=-0.25,0
    for i=1,24 do
        local f=frame(i/30,true)
        f.chestVz=0
        f.pos.head=v(0,0.35*math.sin(angle),1.30+0.35*math.cos(angle))
        f.spin.chest=v(-omega,0,0)
        local torque,net=0,v(0,0,0)
        Fedh.step(s,f,function(k,p,j,channel)
            if channel~="chesttip" and channel~="chestbase" then return end
            torque=torque+(p.z-1.3)*j.y-p.y*j.z
            net.x,net.y,net.z=net.x+j.x,net.y+j.y,net.z+j.z
        end)
        near(mag(net),0)
        omega=omega+torque/3.12
        angle=angle+omega/30
    end
    assert(angle>0.11 and angle<0.22,angle)
end)
check("free fall goes straight to landing without a mid-air step",function()
    local s=Fedh.new(0,z,front)
    local f=frame(0,false)
    f.velocity.z=-30
    Fedh.step(s,f,ignore)
    assert(s.air)
    near(s.rate,1.5)
    f.ground,f.height,f.now,f.velocity.z=true,1.15,0.2,-2
    Fedh.step(s,f,function(k,p,j,c) assert(not c:match("plant")) end)
    assert(s.mode=="chute")
    f.contact,f.now=true,0.7
    Fedh.step(s,f,function() error("contact should pause drive") end)
    assert(s.mode=="sol")
    f.now=3.91
    assert(not Fedh.step(s,f,ignore))
end)
check("water reaches for the head after 0.5 s",function()
    local s=Fedh.new(0,z,front)
    local f=frame(0,false)
    f.wet=true
    Fedh.step(s,f,ignore)
    local hands={}
    f.now=0.51
    Fedh.step(s,f,function(key,p,j) hands[key]=j end)
    assert(hands.Lhand.z>0 and hands.Rhand.z>0)
end)
check("boot, hit forwarding, tracking, commands and rest",function()
    local game=world()
    local e=game:npc(2)
    game:wait(0.08)
    local a,b=game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    assert(a=="chain" and b==e and game.called==1)
    e.dead=true
    game:wait(0.5)
    local types={}
    for _,hit in ipairs(e.pushes) do types[hit.key]=true end
    assert(types.chest and (types.Lelbow or types.Relbow) and types.Lankle and types.Rankle)
    local status=game:cmd("status")
    assert(status:match("chutes=1 os=18"),status)
    game:wait(1.15)
    for _,point in pairs(e.p) do point.z=0.15 end
    game:wait(3.3)
    assert(table.concat(game.hud," "):match("Sol"))
    assert(table.concat(game.messages," "):match("titube.*chute.*sol.*repos"))
    local n=#e.pushes
    game:wait(1)
    assert(n==#e.pushes and game:cmd("status"):match("chutes=1 "))
    assert(game:cmd("power"):match("1%.25"))
    assert(game:cmd("power"):match("0%.65"))
    assert(game:cmd("power"):match("1%.00"))
end)
check("player, old corpses, unconscious, mounted and non-human excluded",function()
    local game=world()
    local old,animal,ko,rider,dummy=game:npc(2),game:npc(3,"Dog"),game:npc(4),game:npc(5),game:npc(6)
    old.dead=true
    dummy.Properties={bIsDummy=true}
    game:wait(0.08)
    ko.out,rider.horse=true,true
    ko.dead,rider.dead,dummy.dead,animal.dead=true,true,true,true
    game:wait(0.6)
    assert(game:cmd("status"):match("chutes=0 "))
end)
check("running, both skeletons, fall, despawn and revive",function()
    local game=world()
    local a,b=game:npc(2),game:npc(3,"NPC_Female")
    a.velocity=v(2,0,0)
    game:wait(0.08)
    a.dead,b.dead=true,true
    game:wait(0.45)
    local legs=false
    for _,hit in ipairs(a.pushes) do if hit.key=="Lknee" then legs=true end end
    assert(legs and #b.pushes>0)
    game.ground=false
    game:wait(0.15)
    assert(game:cmd("status"):match("libres=2"),table.concat(game.messages," \n"))
    local n,m=#a.pushes,#b.pushes
    game.entities[2]=nil
    b.dead=false
    game:wait(0.3)
    assert(n==#a.pushes and m==#b.pushes)
end)
check("reloading a save cancels previous timers and live samples",function()
    local game=world()
    local e=game:npc(2)
    game:wait(0.08)
    e.dead=true
    game.restart()
    game.restart()
    game:wait(0.7)
    assert(#game.queue==1 and #e.pushes==0)
    e.dead=false
    game:wait(0.25)
    game:cmd("toggle")
    e.dead=true
    game:wait(0.2)
    game:cmd("toggle")
    game:wait(0.5)
    assert(#e.pushes==0)
end)
check("missing bone API degrades to torso control",function()
    local game=world()
    local e=game:npc(2)
    e.GetBoneNameFromTable=nil
    game:wait(0.08)
    e.dead=true
    game:wait(0.4)
    assert(#e.pushes>0 and e.pushes[1].key=="auto")
    assert(game:cmd("status"):match("os=0 "))
end)
check("thresholded impulses stay paired at each tick for a real mass",function()
    local game=world()
    local e=game:npc(2)
    function e:GetMass() return 80 end
    game:wait(0.08)
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    e.dead=true
    local last=0
    for i=1,20 do
        game:wait(0.034)
        local x,y,z=0,0,0
        for k=last+1,#e.pushes do
            local push=e.pushes[k]
            assert(push.n>=0.04*80)
            x,y,z=x+push.dir.x*push.n,y+push.dir.y*push.n,z+push.dir.z*push.n
        end
        near(mag(v(x,y,z)),0)
        last=#e.pushes
    end
    assert(last>0 and #e.launches==0)
end)
check("a partial skeleton or a disappearing NPC cannot stop its neighbours",function()
    local game=world()
    local a,b,c=game:npc(2),game:npc(3),game:npc(4)
    function a:GetBoneNameFromTable(i)
        return ({"Bip01_Pelvis","Bip01_Spine2","Bip01_Head"})[i+1]
    end
    function b:GetWorldPos() error("unloaded") end
    game:wait(0.08)
    a.dead,b.dead,c.dead=true,true,true
    game:wait(0.4)
    assert(#a.pushes>0 and #b.pushes==0 and #c.pushes>0)
    assert(#game.queue==1)
end)
local function instrument(e,profile)
    e.stops,e.requests,e.direct=0,0,0
    e.profile=profile
    function e:StopAnimation(slot,layer)
        assert(slot==0 and layer==-1 and (self.dead or self.hp==0))
        self.stops=self.stops+1
    end
    function e.actor:GetPhysicalizationProfile() return e.profile end
    function e.actor:SetPhysicalizationProfile(name)
        assert(name=="ragdoll" and (e.dead or e.hp==0))
        e.requests=e.requests+1
        e.profile=name
    end
    function e.actor:RagDollize()
        e.direct=e.direct+1
        e.profile="ragdoll"
    end
end
check("lethal hit stops playback on the next timer before the proximity scan",function()
    local game=world()
    local e=game:npc(2)
    instrument(e,"alive")
    game:wait(0.06)
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    assert(e.requests==0 and e.stops==0)
    e.dead=true
    game:wait(0.005)
    assert(e.stops==1 and e.requests==1 and e.profile=="ragdoll")
    game:wait(0.5)
    assert(e.stops==1 and e.requests==1 and e.direct==0 and #e.pushes>0)
end)
check("no interruption of a native ragdoll or old corpse",function()
    local game=world()
    local e,old=game:npc(2),game:npc(3)
    instrument(e,"RagDoll")
    instrument(old,"alive")
    old.dead=true
    game:wait(0.08)
    e.dead=true
    game:wait(0.3)
    assert(#e.pushes>0 and e.stops+e.direct+e.requests==0)
    assert(old.stops+old.direct+old.requests==0)
end)
check("no forced transition after a nonlethal hit, knockout or reload",function()
    local game=world()
    local e=game:npc(2)
    instrument(e,"alive")
    game:wait(0.08)
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    game:wait(0.01)
    assert(e.requests+e.direct==0)
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    e.out=true
    game:wait(0.01)
    assert(e.requests+e.direct==0)
    e.out=false
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    game.restart()
    e.dead=true
    game:wait(0.5)
    assert(e.stops+e.requests+e.direct==0)
end)
check("one retry when animation keeps the actor alive, no loop",function()
    local game=world()
    local e=game:npc(2,"NPC_Female")
    instrument(e,"alive")
    function e.actor:SetPhysicalizationProfile() e.requests=e.requests+1 end
    function e.actor:RagDollize() e.direct=e.direct+1 end
    game:wait(0.08)
    e.dead=true
    game:wait(0.9)
    assert(e.requests==1 and e.direct==1 and e.stops==2)
end)
check("missing profile getter and setter fall back to actor ragdoll",function()
    local game=world()
    local e=game:npc(2)
    instrument(e,nil)
    e.actor.SetPhysicalizationProfile=nil
    e.actor.GetPhysicalizationProfile=nil
    game:wait(0.08)
    e.dead=true
    game:wait(0.6)
    assert(e.direct==1 and e.stops==1)
end)

local function setHealth(e,hp)
    e.hp=hp
    e.soul={GetState=function(self,name)
        assert(name=="health")
        return e.hp
    end}
end
check("positive to zero HP skips a delayed death flag within one 16 ms interval",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,18)
    instrument(e,"alive")
    game:wait(0.081)
    e.hp=0
    game:wait(0.016)
    assert(not e.dead and e.stops==1 and e.requests==1 and e.profile=="ragdoll")
    game:wait(0.6)
    assert(#e.pushes>0 and #e.launches==0)
    assert(table.concat(game.hud," "):match("0 PV"))
    assert(table.concat(game.hud," "):match("profil ragdoll"))
    assert(table.concat(game.messages," "):match("vitesse verticale mesuree"))
    for _,m in ipairs(game.hud) do assert(m:find("CERISE 0.7.0",1,true)) end
    e.dead=true
    game:wait(1.7)
    assert(e.requests==1 and game:cmd("status"):match("chutes=1 "))
end)
check("zero crossing during unconscious transition, but no push for a live KO",function()
    local game=world()
    local a,b=game:npc(2),game:npc(3)
    for _,e in ipairs({a,b}) do
        setHealth(e,24)
        instrument(e,"alive")
    end
    game:wait(0.09)
    a.out,b.out=true,true
    a.hp,b.hp=0,10
    game:wait(0.6)
    assert(a.stops==1 and a.profile=="ragdoll")
    assert(b.stops==0 and #b.launches==0 and #b.pushes==0)
end)
check("zero at first sight, lost source and positive health never fake a crossing",function()
    local game=world()
    local old,missing,live=game:npc(2),game:npc(3),game:npc(4)
    for _,e in ipairs({old,missing,live}) do
        setHealth(e,18)
        instrument(e,"alive")
    end
    old.hp=0
    game:wait(0.08)
    missing.soul=nil
    function missing.actor:GetHealth() return 0 end
    live.hp=0.01
    game:wait(0.7)
    for _,e in ipairs({old,missing,live}) do
        assert(e.stops==0 and #e.pushes==0 and #e.launches==0)
    end
end)
check("actor fallback and fresh wrappers still detect the same human by ID",function()
    local game=world()
    local e=game:npc(2,"Civilian")
    e.soul={}
    e.hp=1
    e.actor.IsDead=nil
    function e.actor:GetHealth() return self==e.actor and e.hp or nil end
    instrument(e,"alive")
    local function view() return setmetatable({},{__index=e}) end
    game.System.GetEntitiesInSphere=function() return {view(),game.player} end
    game.System.GetEntity=function() return view() end
    game:wait(0.07)
    e.hp=0
    game:wait(0.5)
    assert(e.requests==1 and #e.pushes>0)
    assert(game:cmd("status"):match("chutes=1 "))
end)
check("the physical slot is used once when both actor methods are ignored",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,100)
    instrument(e,"alive")
    function e.actor:SetPhysicalizationProfile() e.requests=e.requests+1 end
    function e.actor:RagDollize() e.direct=e.direct+1 end
    local slots=0
    function e:RagDollize(slot)
        assert(slot==0)
        slots=slots+1
        self.profile="ragdoll"
    end
    game:wait(0.08)
    e.hp=0
    game:wait(0.6)
    assert(slots==1 and e.requests==1 and e.direct==1 and e.stops==3)
end)
check("recovery before the first tick cancels the queued motion",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,1)
    instrument(e,"alive")
    game:wait(0.08)
    e.hp=0
    game:wait(0.025)
    assert(e.stops==1)
    e.hp=20
    game:wait(0.5)
    assert(#e.launches==0 and #e.pushes==0 and e.stops==1)
end)
check("Systems entry loads at most one controller, release word in every edition",function()
    local game=world()
    local loadBoot=assert(loadfile(arg[2]))
    local reloads=0
    game.Script.ReloadScript=function(path)
        assert(path=="Scripts/Mods/fedhoria_kcd.lua")
        reloads=reloads+1
        setfenv(assert(loadstring(source)),game)()
    end
    game.FedhoriaKCD=nil
    game.queue={}
    setfenv(loadBoot,game)()
    setfenv(loadBoot,game)()
    setfenv(assert(loadstring(source)),game)()
    assert(reloads==1 and #game.queue==1)
    assert(game.FedhoriaKCD.diagnostic==diagnostic)
    game.System.GetCVar=function(name) return 0 end
    game:wait(1.7)
    assert(#game.queue==1 and #game.hud==1)
    assert(game.FedhoriaKCD.word=="CERISE")
    local label="Fedhoria CERISE 0.7.0 "..(diagnostic and "TEST" or "Standard")
    assert(game.hud[1]:find(label,1,true))
    game:cmd("status")
    assert(game.hud[2]:find(label,1,true))
    assert(table.concat(game.messages," "):match("wh_HitReaction_Enabled=0"))
end)
check("broken physics probe does not prevent the final slot request or physics fallback",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,60)
    instrument(e,"alive")
    local movement,slot=nil,nil
    function e.actor:SetMovementControlledByAnimation(enabled) movement=enabled end
    function e.actor:SetPhysicalizationProfile() end
    function e.actor:RagDollize() end
    function e:RagDollize(i) slot=i end
    game.Physics.RayWorldIntersection=function() error("raycast unavailable") end
    game:wait(0.08)
    assert(movement==nil)
    e.hp=0
    game:wait(0.6)
    assert(movement==false and slot==0)
    assert(#e.launches==0 and #e.pushes>0)
    assert(table.concat(game.messages," "):match("raycast unavailable"))
end)
check("no linear velocity override for a moving, falling or grounded body",function()
    local game=world()
    local a,b,c=game:npc(2),game:npc(3),game:npc(4)
    a.velocity=v(0,0.35,0)
    b.velocity=v(0,0,-2.8)
    c.p.chest.z=0.15
    game:wait(0.08)
    a.dead,b.dead,c.dead=true,true,true
    game:wait(0.55)
    assert(#a.launches+#b.launches+#c.launches==0)
end)
check("ground motion passes the engine mass threshold and stops after 3.2 seconds",function()
    local game=world()
    local e=game:npc(2)
    function e:GetMass() return 80 end
    game:wait(0.08)
    e.dead=true
    for _,p in pairs(e.p) do p.y,p.z=p.z,0.16 end
    local last=0
    for i=1,3 do
        game:wait(1)
        assert(#e.pushes>last)
        local net=v(0,0,0)
        for k=last+1,#e.pushes do
            local a=e.pushes[k]
            assert(a.n>=3.2 and a.n<=14)
            net.x,net.y,net.z=net.x+a.dir.x*a.n,net.y+a.dir.y*a.n,net.z+a.dir.z*a.n
        end
        near(mag(net),0)
        last=#e.pushes
    end
    game:wait(0.3)
    last=#e.pushes
    game:wait(1)
    assert(#e.pushes==last and #e.launches==0)
end)
check("no bone or ray API still falls back to one timed ground phase",function()
    local game=world()
    local e=game:npc(2)
    e.GetBoneNameFromTable=nil
    game.Physics=nil
    game:wait(0.08)
    e.dead=true
    game:wait(5.5)
    assert(table.concat(game.messages," "):match("titube.*chute.*sol.*repos"))
end)
check("late hit replaces fallback, HUD distinguishes bone and exact position",function()
    for _,mode in ipairs({"impact","os","ventre"}) do
        local game=world()
        local e=game:npc(2)
        game:wait(0.08)
        e.dead=true
        game:wait(0.1)
        if mode=="impact" then
            game.SinglePlayer.Client:OnHit({targetId=2,pos=v(-0.09,0.12,1.3)})
        elseif mode=="os" then
            game.SinglePlayer.Client:OnHit({target=e,ipart=1})
        end
        game:wait(0.3)
        for _,pt in pairs(e.p) do pt.y,pt.z=pt.z,0.15 end
        game:wait(0.3)
        assert(table.concat(game.hud," "):match("main "..mode),mode)
    end
end)
check("angular restart only on a stalled prone body, at most once per turn",function()
    for _,speed in ipairs({0,2}) do
        local game=world()
        local e=game:npc(2)
        local wakes,restarts=0,0
        e.velocity=v(speed,0,0)
        function e:AwakePhysics(n) assert(n==1) wakes=wakes+1 end
        function e:SetVelocityEx(linear,angular)
            assert(linear.z==0 and mag(angular)<=3.11 and math.abs(angular.z)<0.001)
            restarts=restarts+1
        end
        game:wait(0.08)
        e.dead=true
        game:wait(0.48)
        assert(wakes==0 and restarts==0)
        for _,pt in pairs(e.p) do pt.y,pt.z=pt.z,0.15 end
        game:wait(3.6)
        assert(wakes>=20 and wakes<=34)
        assert((speed==0 and restarts>=2 and restarts<=4) or (speed==2 and restarts==0))
        assert(table.concat(game.messages," "):match("Bilan.*amplitude=0 deg"))
    end
end)
check("console list, safe edits, export, legacy shortcuts and reset",function()
    local game=world()
    local function set(name,value)
        local text=game.commands.fed_set:gsub("%%%%",function() return string.format("%q,%q",name,value) end)
        setfenv(assert(loadstring(text)),game)()
    end
    game:cmd("params")
    assert(table.concat(game.messages," "):match("fed_set.*mains=2.*appuis=1"))
    local original=game:cmd("export")
    assert(original:match("FED_CONFIG actif=1 force=1 mains=2 guide=1 prise=1 ventre=0 reveil=1 roulis=1 sol=3.2 appuis=1"))
    set("mains","1.5")
    set("sol","9")
    set("unknown","0")
    assert(game:cmd("export")==original)
    set("mains","1")
    set("prise","1,3")
    set("sol","4")
    game:cmd("power")
    assert(game:cmd("export"):match("force=1.25 mains=1 guide=1 prise=1.3.*sol=4"))
    game:cmd("reset")
    assert(game:cmd("export")==original)
end)
check("wakes before arm impulses even without roll, then releases on time",function()
    for hands=0,2 do
        local game=world()
        local e=game:npc(2)
        local mod=game.FedhoriaKCD
        mod.set("mains",hands)
        mod.set("roulis",0)
        mod.set("sol",1.5)
        local awake=nil
        function e:AwakePhysics(n) awake=game.time end
        local impulse=e.AddImpulse
        function e:AddImpulse(...)
            assert(awake and game.time-awake<0.14)
            impulse(self,...)
        end
        game:wait(0.08)
        e.dead=true
        for _,pt in pairs(e.p) do pt.y,pt.z=pt.z,0.15 end
        game:wait(1.7)
        local arms={}
        for _,j in ipairs(e.pushes) do
            if j.key:match("elbow") then arms[j.key]=true end
        end
        assert((arms.Lelbow and 1 or 0)+(arms.Relbow and 1 or 0)==hands)
        local last=awake
        game:wait(0.35)
        assert(last==awake)
    end
end)
check("cord only pulls when taut, with balanced forces on a moving body",function()
    local s={previousCords={},cords={}}
    local f=frame(0,true)
    local function sample(x,d)
        local a,b=v(x+d,0.12,0.16),v(x,0.12,0.16)
        local pushes={}
        f.now=f.now+f.dt
        s.previousCords,s.cords=s.cords,{}
        cord(s,f,function(k,p,j,c) pushes[#pushes+1]={k=k,p=p,j=j} end,
            "R","Relbow",a,"chest",b,0.05,1)
        if #pushes==0 then return 0 end
        local first,last=pushes[1],pushes[2]
        assert(#pushes==2 and first.p==a and last.p==b)
        assert(first.k=="Relbow" and last.k=="chest")
        assert(first.j.x<0 and first.j.x>=-6.2)
        near(first.j.x+last.j.x,0)
        near(first.j.y,0)
        near(first.j.z,0)
        return -first.j.x
    end
    near(sample(0,0.04),0)
    local moving=sample(0,0.14)
    local steady=sample(0,0.14)
    assert(moving>steady and steady>0)
    near(sample(1.7,0.14),steady)
    assert(sample(1.7,0.09)<steady)
    near(sample(1.7,0.01),0)
    near(sample(1.7,2.1),0)
end)
check("arm hit pulls the other forearm towards the moving impact, without vertical offset",function()
    local s=Fedh.new(0,z,front,v(-0.30,0,1.20))
    local f=frame(0,true)
    f.contact=true
    Fedh.step(s,f,ignore)
    f.now=0.36
    for _,p in pairs(f.pos) do p.y,p.z=2-p.z,0.17+p.y end
    -- Bring the hit elbow across the body and within reach of the opposite arm.
    f.pos.Lelbow.x=-0.08
    local pivot
    Fedh.step(s,f,function(k,p,j,c)
        if c=="cordR-" then
            assert(k=="Lshoulder" or k=="Lelbow")
            pivot=p
        end
        assert(c~="cordL+")
    end)
    assert(pivot)
    near(pivot.x,f.pos.Lelbow.x)
    near(pivot.y,f.pos.Lelbow.y)
    near(pivot.z,f.pos.Lelbow.z)
end)
check("a missing torso never supplies a floating anchor",function()
    local s=Fedh.new(0,z,front)
    local f=frame(0,true)
    f.contact,s.trunkKnown=true,false
    Fedh.step(s,f,ignore)
    f.now=0.45
    Fedh.step(s,f,ignore)
    assert(not next(s.cords) and not s.handSamples)
end)
check("no world constraints or residual forces on exits and interruptions",function()
    for _,exit in ipairs({"time","toggle","mains","reload","revive","air","error","guide"}) do
        local game=world()
        local e=game:npc(2)
        game.FedhoriaKCD.set("roulis",0)
        game.PHYSICPARAM_CONSTRAINT,game.PHYSICPARAM_REMOVE_CONSTRAINT=10,11
        local pins=0
        function e:SetPhysicParams() pins=pins+1 end
        game:wait(0.08)
        e.dead=true
        for _,pt in pairs(e.p) do pt.y,pt.z=pt.z,0.16 end
        game:wait(0.56)
        assert(#e.pushes>0 and table.concat(game.hud," "):match("cordes 2"))
        if exit=="time" then game:wait(3.1)
        elseif exit=="toggle" then game:cmd("toggle")
        elseif exit=="mains" then game.FedhoriaKCD.set("mains",0)
        elseif exit=="reload" then game.restart()
        elseif exit=="revive" then e.dead=false
        elseif exit=="air" then game.ground=false
        elseif exit=="guide" then game.FedhoriaKCD.set("guide",0)
        else function e:GetWorldPos() error("unloaded") end end
        local n=#e.pushes
        game:wait(0.2)
        assert(pins==0)
        if exit=="guide" then
            -- Only local joint bending remains, without a chest pull.
            for k=n+1,#e.pushes do assert(e.pushes[k].key~="chest") end
        else
            assert(n==#e.pushes,exit)
        end
    end
end)
check("stagger begins gently, before any hand pull",function()
    local s=Fedh.new(0,z,front)
    for i=1,10 do
        local f=frame(i/30,true)
        f.height,f.velocity=1.3,z
        Fedh.step(s,f,function(k,p,j,channel)
            if i==1 then near(mag(j),0) end
            if i<=3 then assert(not channel:match("^cord")) end
        end)
    end
end)
check("arms first exposed at landing, high IDs, gaps and namespaced joints",function()
    local game=world()
    local e=game:npc(2)
    local names={[1]="Bip01 Pelvis",[2]="Bip01 Spine2",[3]="Bip01 Head",
        [301]="human:Bip01 L Wrist_01",[302]="human:Bip01 R Wrist_01",
        [303]="human:Bip01 L Forearm",[304]="human:Bip01 R Forearm"}
    local parts={[1]="pelvis",[2]="chest",[3]="head",[301]="Lhand",[302]="Rhand",
        [303]="Lelbow",[304]="Relbow"}
    local ready=false
    function e:GetBoneNameFromTable(i)
        if not ready and i>3 then return end
        if i>0 and i<=304 and i~=134 then return names[i] or "unused" end
    end
    function e:GetBonePos(name)
        for id,k in pairs(parts) do if name==names[id] and (ready or id<=3) then return self.p[k] end end
    end
    local actual={}
    local impulse=e.AddImpulse
    function e:AddImpulse(idx,...)
        actual[idx]=true
        impulse(self,idx,...)
    end
    game:wait(0.08)
    e.dead=true
    game:wait(1.25)
    ready=true
    for _,pt in pairs(e.p) do pt.y,pt.z=pt.z,0.16 end
    game:wait(0.65)
    assert(actual[303] and actual[304] and game:cmd("os"):find("Wrist_01",1,true))
    assert(table.concat(game.hud," "):match("main ventre.*cordes 2"))
end)
check("name-only wrist positions keep impulses without guessing a part ID",function()
    local game=world()
    local e=game:npc(2)
    local lookup={}
    for i=0,17 do
        local name=e:GetBoneNameFromTable(i)
        lookup[name]=e:GetBonePos(name)
    end
    e.GetBoneNameFromTable=nil
    function e:GetBonePos(name) return lookup[name] end
    game.PHYSICPARAM_CONSTRAINT,game.PHYSICPARAM_REMOVE_CONSTRAINT=10,11
    local calls=0
    function e:SetPhysicParams() calls=calls+1 end
    game:wait(0.08)
    e.dead=true
    for _,pt in pairs(e.p) do pt.y,pt.z=pt.z,0.16 end
    game:wait(0.65)
    assert(game:cmd("os"):find("Hand (position)",1,true))
    assert(calls==0 and #e.pushes>0)
    assert(table.concat(game.hud," "):match("main ventre.*cordes 2"))
end)
check("forearm-only guidance releases with no fictitious wrist score",function()
    local game=world()
    local e=game:npc(2)
    local read=e.GetBonePos
    function e:GetBonePos(name)
        if not name:match("Hand") then return read(self,name) end
    end
    game.PHYSICPARAM_CONSTRAINT,game.PHYSICPARAM_REMOVE_CONSTRAINT=10,11
    local pins=0
    function e:SetPhysicParams() pins=pins+1 end
    game:wait(0.08)
    e.dead=true
    for _,pt in pairs(e.p) do pt.y,pt.z=pt.z,0.16 end
    game:wait(3.6)
    local hud=table.concat(game.hud," ")
    assert(hud:find("relais avant-bras",1,true) and not hud:find("12 cm"))
    assert(pins==0 and hud:match("cordes 2"))
end)
print(total.." tests passed")
