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
            self.pushes[#self.pushes+1]={key=keys[part+1] or "auto",n=n,dir=dir,time=w.time,pos=pos}
        end
        return e
    end
    setmetatable(w,{__index=_G})
    setfenv(assert(loadstring(source)),w)()
    return w
end

local function lie(e)
    for _,pt in pairs(e.p) do pt.y,pt.z=1-pt.z,0.16+pt.y end
end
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
    local result,target=game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    assert(result=="chain" and target==e)
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    assert(e.requests==0 and e.stops==0)
    e.dead=true
    game:wait(0.005)
    assert(e.stops==1 and e.requests==1 and e.profile=="ragdoll")
    game:wait(0.5)
    assert(e.stops==1 and e.requests==1 and e.direct==0 and #e.pushes==0)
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
    assert(#e.pushes==0 and e.stops+e.direct+e.requests==0)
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
    assert(#e.pushes==0 and #e.launches==0)
    assert(table.concat(game.hud," "):match("0 PV"))
    assert(table.concat(game.hud," "):match("profil ragdoll"))
    assert(table.concat(game.messages," "):match("vitesse verticale mesuree"))
    for _,m in ipairs(game.hud) do assert(m:find("CITRON 0.8.0",1,true)) end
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
    assert(e.requests==1 and #e.pushes==0)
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
    assert(game.FedhoriaKCD.word=="CITRON")
    local label="Fedhoria CITRON 0.8.0 "..(diagnostic and "TEST" or "Standard")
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
    assert(#e.launches==0 and #e.pushes==0)
    assert(table.concat(game.messages," "):match("raycast unavailable"))
    lie(e)
    game:wait(1.3)
    assert(#e.launches==2 and #e.pushes>0)
end)
check("console list, safe edits, export, legacy shortcuts and reset",function()
    local game=world()
    local function set(name,value)
        local text=game.commands.fed_set:gsub("%%%%",function() return string.format("%q,%q",name,value) end)
        setfenv(assert(loadstring(text)),game)()
    end
    game:cmd("params")
    assert(table.concat(game.messages," "):match("fed_set.*bras=1.*sol=1.1"))
    local original=game:cmd("export")
    assert(original:match("FED_CONFIG actif=1 force=1 reveil=1 roulis=1 bras=1 sol=1.1"))
    set("reveil","0.5")
    set("sol","9")
    set("unknown","0")
    assert(game:cmd("export")==original)
    set("reveil","0")
    set("bras","1,3")
    set("sol","4")
    game:cmd("power")
    assert(game:cmd("export"):match("force=1.25 reveil=0 roulis=1 bras=1.3.*sol=4"))
    game:cmd("reset")
    assert(game:cmd("export")==original)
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
    assert(table.concat(game.hud," "):match("Sol | roulis"))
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
    assert(table.concat(game.hud," "):match("Sol | roulis"))
end)

check("free fall, first grounded wake, two opposed velocity pulses and full release",function()
    local game=world()
    local e=game:npc(2)
    local pulses,wakes,pins={},0,0
    function e:SetVelocityEx(v,w)
        table.insert(pulses,{v=v,w=w,t=game.time,wakes=wakes})
    end
    function e:SetPhysicParams() pins=pins+1 end
    function e:GetMass() return 80 end
    function e:AwakePhysics() wakes=wakes+1 end
    game:wait(0.08)
    e.dead=true
    game:wait(1)
    lie(e)
    game.ground=false
    game:wait(0.7)
    game.ground=true
    e.velocity=v(0,0,-5)
    game:wait(0.3)
    assert(#e.pushes==0 and #pulses==0 and wakes==0)
    e.velocity=z
    game:wait(1.3)
    local a,b=pulses[1],pulses[2]
    assert(#pulses==2 and #e.launches==0 and a.wakes>0 and b.wakes>a.wakes)
    assert(a.v.x<0 and b.v.x>0 and a.v.z>0 and b.v.z<0)
    assert(a.w.y<0 and b.w.y>0 and mag(a.w)<4 and mag(b.w)<4)
    for _,x in ipairs(pulses) do
        assert(math.abs(x.v.z)<=0.11 and mag(x.v)<0.6)
        near(x.v.y,0)
    end
    near(b.t-a.t,0.55,0.04)
    local types={}
    for i=1,#e.pushes,2 do
        local push,other=e.pushes[i],e.pushes[i+1]
        assert(push.n>=3.28 and push.time-a.t<1.1)
        near(push.n,other.n)
        near(push.dir.x,-other.dir.x)
        near(push.dir.y,-other.dir.y)
        near(push.dir.z,-other.dir.z)
        types[push.key]=(types[push.key] or 0)+1
    end
    assert(types.chest and types.pelvis and types.Lelbow==2 and types.Relbow==2)
    assert(not types.Lankle and not types.Rankle and not types.Lhand and not types.Rhand and pins==0)
    assert(game:cmd("status"):match("chutes=1 os=18"))
    assert(table.concat(game.hud," "):find("Sol | roulis 1.1 s",1,true))
    assert(table.concat(game.hud," "):match("Repos | amplitude"))
    local n,awake=#e.pushes,wakes
    game:wait(2)
    assert(#e.pushes==n and #pulses==2 and wakes==awake)
end)

check("old SetVelocity path, missing impulses and an arbitrary heading",function()
    local game=world()
    local e=game:npc(2,"NPC_Female")
    game:wait(0.08)
    e.dead=true
    lie(e)
    for _,p in pairs(e.p) do p.x,p.y=-p.y,p.x end
    function e:SetVelocityEx() return false end
    e.AddImpulse=nil
    game:wait(1.55)
    assert(#e.launches==2 and e.launches[1].y*e.launches[2].y<0)
    near(e.launches[1].x,0)
    assert(table.concat(game.messages," "):find("poussee 2 | SetVelocity |",1,true))
end)

check("impulses alone give opposite torques with arms disabled",function()
    local game=world()
    local e=game:npc(2)
    game.FedhoriaKCD.set("bras","0")
    e.SetVelocity=nil
    game:wait(0.08)
    e.dead=true
    lie(e)
    game:wait(1.55)
    local first,last
    for i=1,#e.pushes,2 do
        local a,b=e.pushes[i],e.pushes[i+1]
        assert(a.key=="chest" or a.key=="pelvis")
        local moment=(a.pos.x-b.pos.x)*a.dir.z*a.n
        first=first or moment
        last=moment
    end
    assert(first*last<0)
end)

check("duration limits, wake and arm-only switches",function()
    for _,time in ipairs({0.5,1.1,4}) do
        local game=world()
        local e=game:npc(2)
        game.FedhoriaKCD.set("sol",time)
        game.FedhoriaKCD.set("roulis","0")
        game.FedhoriaKCD.set("reveil","0")
        local wakes=0
        function e:AwakePhysics() wakes=wakes+1 end
        game:wait(0.08)
        e.dead=true
        lie(e)
        game:wait(time+0.4)
        assert(#e.launches==0 and wakes==0)
        assert(#e.pushes==(time==4 and 32 or 8))
        for _,push in ipairs(e.pushes) do
            assert(push.key:match("elbow") or push.key:match("shoulder"))
            assert(push.time-e.pushes[1].time<time)
        end
        assert(table.concat(game.messages," "):find(" | repos | ",1,true))
    end
end)

check("missed ground contact never queues a burst or restarts the clock",function()
    local game=world()
    local e=game:npc(2)
    game:wait(0.08)
    e.dead=true
    lie(e)
    game:wait(0.4)
    assert(#e.launches==1)
    local n=#e.pushes
    game.ground=false
    game:wait(1.3)
    game.ground=true
    game:wait(1.3)
    assert(#e.launches==1 and #e.pushes==n)
end)

check("water, revival and disappearing neighbours cannot create late pulses",function()
    local game=world()
    local a,b,c=game:npc(2),game:npc(3),game:npc(4)
    game.CryAction={GetWaterInfo=function(p) return p.x>0.5 and 1 or -1 end}
    game:wait(0.08)
    for _,e in ipairs({a,b,c}) do e.dead=true lie(e) end
    a.p.pelvis.x=1
    game:wait(0.4)
    b.dead=false
    game.entities[4]=nil
    game:wait(1.6)
    assert(#a.launches==0 and #a.pushes==0 and #b.launches==1 and #c.launches==1)
end)

print(total.." tests passed")
