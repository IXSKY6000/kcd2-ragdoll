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
    for _,m in ipairs(game.hud) do assert(m:find("POIRE 0.9.0",1,true)) end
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
    assert(game.FedhoriaKCD.word=="POIRE")
    local label="Fedhoria POIRE 0.9.0 "..(diagnostic and "TEST" or "Standard")
    assert(game.hud[1]:find(label,1,true))
    game:cmd("status")
    assert(game.hud[2]:find(label,1,true))
    assert(table.concat(game.messages," "):match("wh_HitReaction_Enabled=0"))
end)
check("native transition completes without any artificial motion",function()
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
    assert(not table.concat(game.messages," "):match("raycast unavailable"))
    lie(e)
    game:wait(5)
    assert(#e.launches==0 and #e.pushes==0)
end)
check("console list, safe edits, export, legacy shortcuts and reset",function()
    local game=world()
    local function set(name,value)
        local text=game.commands.fed_set:gsub("%%%%",function() return string.format("%q,%q",name,value) end)
        setfenv(assert(loadstring(text)),game)()
    end
    game:cmd("params")
    assert(table.concat(game.messages," "):match("fed_set.*contact=1.*longueur=0.85"))
    local original=game:cmd("export")
    assert(original:match("FED_CONFIG actif=1 contact=1 pnj=1 force=1 longueur=0.85 axe=3 inverse=0"))
    set("pnj","0.5")
    set("longueur","9")
    set("unknown","0")
    assert(game:cmd("export")==original)
    set("pnj","0")
    set("longueur","1,3")
    set("inverse","1")
    game:cmd("power")
    assert(game:cmd("export"):match("pnj=0 force=1.25 longueur=1.3 axe=3 inverse=1"))
    game:cmd("reset")
    assert(game:cmd("export")==original)
end)
-- Retired controllers and changes to combat collision filters must stay
-- out of both packages, even if the corresponding engine APIs exist.
check("query-only proxy, no velocity or combat writes",function()
    for _,api in ipairs({"SetVelocity","SetPhysicParams","PhysicalizeAttachment","CreateHit",
        "ServerHit","SetAttachment","SetWorldPos","SetPhysicalFlags","SpawnEntity","SetHealth"}) do
        assert(not source:find(api,1,true),api)
    end
end)

local function equip(e,side)
    side=side or 0
    e.human=e.human or {}
    e.drawn=true
    e.item="item-a"
    e.base=v(-.08,0,.2)
    e.axis=front
    function e.human:IsWeaponDrawn() return e.drawn end
    function e.human:GetItemInHand(hand)
        if hand==side then return e.item end
    end
    local joint=(side==0 and "Right" or "Left").."WeaponSlot"
    function e:GetAttachmentBone(slot,name)
        if slot==0 and name.."Slot"==joint then return joint end
    end
    function e:GetBonePos(name) if name==joint then return self.base end end
    function e:GetBoneDir(name) if name==joint then return self.axis end end
end

-- Sweep across a surface at x=0, near the end of the held segment.
local function scene(owner,side)
    local game=world()
    local body=game:npc(2)
    body.dead=true
    lie(body)
    instrument(body,"ragdoll")
    body.wakes=0
    function body:AwakePhysics() self.wakes=self.wakes+1 end
    local carrier=owner=="npc" and game:npc(3) or game.player
    equip(carrier,side)
    game.rays=0
    game.Physics.RayWorldIntersection=function(a,d,count,mask,skip,skip2)
        game.rays=game.rays+1
        game.skip,game.skip2=skip,skip2
        game.count,game.mask=count,mask
        if d.x>0 and a.x<=0 and a.x+d.x>=0 and a.y>=0.68 and a.y<=.91 then
            local pt=v(0,a.y,a.z)
            return {{pos=pt,normal=v(-1,0,0),entity=body,partid=1}}
        end
        if game.wall and d.y>0.1 then return {{dist=0.04,normal=v(0,-1,0)}} end
        return {}
    end
    return game,carrier,body
end

check("rest is passive, one local push on a confirmed contact with an old body",function()
    local g,e,b=scene()
    g:wait(.4)
    assert(#b.pushes==0 and b.wakes==0 and g.rays==0)
    e.base.x=0.02
    g:wait(.05)
    assert(#b.pushes==1 and b.wakes==1 and b.requests+b.stops==0)
    local p=b.pushes[1]
    near(p.dir.x,1)
    near(p.pos.x,.008)
    assert(p.key=="chest" and p.n<=9 and p.n>3.2)
    assert(g.mask==287 and g.count==1 and g.skip==1)
    assert(table.concat(g.hud," "):match("Contact joueur"))
    assert(g:cmd("os"):find("RightWeaponSlot"))
    g:wait(1)
    assert(#b.launches==0 and #b.pushes==1 and b.wakes==1)
    assert(g:cmd("status"):match("chutes=0 contacts=1"))
    e.base.x=-.04
    g:wait(.03)
    e.base.x=.04
    g:wait(.03)
    assert(#b.pushes==2)
end)

check("NPC secondary slot and player-only setting",function()
    local g,e,b=scene("npc",1)
    g:wait(.1)
    e.base.x=.06
    g:wait(.2)
    assert(#b.pushes==1 and g.skip==3)
    assert(table.concat(g.hud," "):match("Contact PNJ.*LeftWeaponSlot"))
    g.FedhoriaKCD.set("pnj","0")
    e.base.x=-.04
    g:wait(.2)
    e.base.x=.04
    g:wait(.2)
    assert(#b.pushes==1)
end)

check("a wall between the holder and the contact masks the sweep",function()
    local g,e,b=scene()
    g.wall=true
    g:wait(.1)
    e.base.x=.04
    g:wait(.12)
    assert(g.rays>0 and #b.pushes==0 and b.wakes==0)
end)

check("a living, revived, unconscious or absent target never receives a push",function()
    for i=1,6 do
        local g,e,b=scene()
        g:wait(.09)
        if i==1 then b.dead=false
        elseif i==2 then b.out=true
        elseif i==3 then g.entities[b.id]=nil
        elseif i==4 then b.profile="alive"
        elseif i==5 then setHealth(b,12)
        else b.horse=true end
        e.base.x=.03
        g:wait(.04)
        assert(g.rays>0 and b.wakes==0 and #b.pushes==0)
    end
end)

check("no contact from a draw, swap, teleport, disabled probe or interrupted save",function()
    for i=1,7 do
        local g,e,b=scene()
        g:wait(.09)
        if i==1 then e.drawn=false
        elseif i==2 then e.item="other"
        elseif i==3 then e.base.x=1.2
        elseif i==4 then g.FedhoriaKCD.set("contact","0")
        elseif i==5 then g.restart()
        elseif i==6 then e.item=nil
        else g.Physics=nil end
        if i~=3 then e.base.x=.03 end
        g:wait(.18)
        e.drawn=true
        g:wait(.2)
        assert(b.wakes==0 and #b.pushes==0)
    end
end)

check("visible model bounds override the estimated length and skip the held entity",function()
    local g,e,b=scene()
    local obj={class="PlayerWeapon",id=8}
    function obj:GetWorldPos() return e.base end
    function obj:GetLocalBBox() return v(-.05,-.05,-.1),v(.05,.05,.80) end
    function obj:GetDirectionVector(i) if i==2 then return front end end
    function e:GetChildCount() return 1 end
    function e:GetChild(i) if i==0 then return obj end end
    g.FedhoriaKCD.set("longueur",".25")
    g:wait(.1)
    e.base.x=.05
    g:wait(.1)
    assert(#b.pushes==1 and g.skip2==8 and g:cmd("os"):match("modele"))
end)

check("normal velocity, retreat and missing part ID on direct segment",function()
    local g,e,b=scene()
    g.Physics.RayWorldIntersection=function(a,d)
        if d.y>.6 then return {{entityId=b.id,dist=.58,normal=v(0,-1,0)}} end
        return {}
    end
    g:wait(.1)
    e.base.y=-.04
    g:wait(.05)
    assert(#b.pushes==0)
    b.velocity=v(0,5,0)
    e.base.y=0
    g:wait(.05)
    assert(#b.pushes==0)
    b.velocity=z
    e.base.y=.045
    g:wait(.05)
    assert(#b.pushes==1 and b.pushes[1].key=="auto")
    near(b.pushes[1].dir.y,1)
end)

check("contact can be switched off independently of the zero-HP transition",function()
    local g,e,b=scene()
    g.FedhoriaKCD.set("contact","0")
    local other=g:npc(5)
    instrument(other,"alive")
    setHealth(other,10)
    g:wait(.1)
    other.hp=0
    e.base.x=.03
    g:wait(.45)
    assert(other.stops==1 and other.requests==1 and #other.pushes==0)
    assert(#b.pushes==0 and g.rays==0)
end)

check("a lethal hit never generates an extra contact during the transition",function()
    local g,e,b=scene()
    b.dead=false
    b.profile="alive"
    g:wait(.1)
    b.dead=true
    g:wait(.13)
    e.base.x=.04
    g:wait(.25)
    assert(#b.pushes==0 and b.requests==1)
    g:wait(.18)
    e.base.x=-.06
    g:wait(.15)
    e.base.x=.03
    g:wait(.15)
    assert(#b.pushes==1 and b.requests==1)
end)

check("local Z is recovered from the joint basis even when local Y points vertically",function()
    local g,e,b=scene()
    e.axis=v(0,0,-1)
    function e:GetBoneLocal(joint,q)
        return v(q.x,-q.z,q.y)
    end
    g:wait(.1)
    e.base.x=.04
    g:wait(.05)
    assert(#b.pushes==1 and g:cmd("os"):find("RightWeaponSlot z",1,true))
end)

print(total.." tests passed")
