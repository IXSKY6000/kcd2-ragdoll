-- Optional standalone diagnostic. Only inspect the live scene on request.
if FedhoriaSonde then return end
local probe = {}
local label = "[FRAISE] Sonde 1.0.0 | "
local generation = 0

local function log(s) System.LogAlways(label..s) end
local function message(s)
    log(s)
    if Game and Game.SendInfoText then pcall(Game.SendInfoText,label..s,false,nil,3) end
end
local function read(obj,key,...)
    if type(obj)=="table" and type(obj[key])=="function" then
        local ok,value,second=pcall(obj[key],obj,...)
        if ok then return value,second end
    end
    return nil
end
local function query(fn,...)
    if type(fn)=="function" then
        local ok,value=pcall(fn,...)
        if ok then return value end
    end
    return nil
end
local function text(x)
    if x==nil then return "?" end
    return (tostring(x):gsub("[%c%%]"," "):sub(1,90))
end
local function vec(v)
    if type(v)=="table" and type(v.x)=="number" and type(v.y)=="number"
        and type(v.z)=="number" then return {x=v.x,y=v.y,z=v.z} end
end
local function delta(v,o)
    if v and o then return vec{x=v.x-o.x,y=v.y-o.y,z=v.z-o.z} end
end
local function xyz(v)
    if not v then return "?" end
    return string.format("%.3f,%.3f,%.3f",v.x,v.y,v.z)
end
local function distance(v,o)
    local d=delta(v,o)
    if d then return math.sqrt(d.x*d.x+d.y*d.y+d.z*d.z) end
end
local function gap(v,o)
    local n=distance(v,o)
    return n and string.format("%.3f",n) or "?"
end
local function yes(x) return x==true or x==1 end
local function valid(id)
    if not id or type(id)=="boolean" then return false end
    if type(id)=="number" and id<=0 then return false end
    local s=tostring(id):lower():gsub("[%s{}%-]","")
    return s~="" and s~="nil" and s~="null" and not s:match("^0+$")
        and not s:match("^0x0+$") and not s:match("%(nil%)") and not s:match(":0x0+$")
end

-- Keep only bone names between samples. Record the actual rig so attachment
-- names can be compared with the hands and the belt, even on a different rig.
local function joints(hero)
    local result,names,gaps={},{},0
    for i=0,1023 do
        local name=read(hero,"GetBoneNameFromTable",i)
        if type(name)~="string" or name=="" then
            gaps=gaps+1
            if gaps>=2 then break end
        else
            gaps=0
            local k=name:lower():gsub("^.*[:|/]",""):gsub("[^a-z0-9]",""):gsub("^bip%d*","")
            if k:match("hand") or k:match("wrist") or k:match("weapon") or k:match("holster")
                or k:match("scabbard") or k:match("pelvis") or k:match("palm") or k=="hips" then
                if #names<24 then names[#names+1]=text(name) end
                if k=="pelvis" or k=="hips" then result.hip=name end
                for _,side in ipairs({"r","l"}) do
                    local long=side=="r" and "right" or "left"
                    for _,word in ipairs({"hand","wrist","palm"}) do
                        if k==side..word or k==long..word or k==word..side or k==word..long then
                            if word=="hand" or not result[side] then result[side]=name end
                        end
                    end
                    if k==long.."weaponslot" then result[side.."slot"]=name end
                end
            end
        end
    end
    log("os="..table.concat(names," | "))
    return result
end

local function snapshot(hero,run)
    local bones=run.bones
    local function pos(bone)
        if type(bone)=="string" and bone~="" then return vec(read(hero,"GetBonePos",bone)) end
    end
    local hip=pos(bones.hip) or vec(read(hero,"GetWorldPos"))
    local r,l=pos(bones.r),pos(bones.l)
    local drawn=read(hero.human,"IsWeaponDrawn")
    local ids={}
    for i=1,2 do ids[i]=read(hero.human,"GetItemInHand",i-1) end
    local function record(s) log(string.format("%02d | %s",run.n,s)) end
    record("sortie="..text(drawn).." R="..text(ids[1]).." L="..text(ids[2])
        .." mainD="..xyz(delta(r,hip)).." mainG="..xyz(delta(l,hip)))
    for i,name in ipairs({"RightWeapon","LeftWeapon","weapon_holster_left","weapon_holster_right","scabbard_left"}) do
        local bone=read(hero,"GetAttachmentBone",0,name)
        if not bone or bone=="" then bone=i==1 and bones.rslot or i==2 and bones.lslot or nil end
        local cgf=read(hero,"GetAttachmentCGF",0,name)
        if bone or (type(cgf)=="string" and cgf~="") then
            local p=pos(bone)
            local dir=p and vec(read(hero,"GetBoneDir",bone))
            record(name.." os="..text(bone).." modele="..text(cgf).." rel="..xyz(delta(p,hip))
                .." dD="..gap(p,r).." dG="..gap(p,l).." dir="..xyz(dir))
        end
    end

    -- WUIDs identify inventory items, never world entities. Neither a nearby
    -- child nor a model path proves the object is held by this player.
    local seen={}
    local function inspect(e,source,hand)
        if type(e)~="table" or e==hero or (hero.id and e.id==hero.id) or e.actor then return end
        if seen[e] then return end
        local item=e.item or e
        local id=read(item,"GetId")
        local holder=read(item,"GetEntityHoldingInHand")
        local mine=holder==hero or (type(holder)=="table" and hero.id and holder.id==hero.id)
        if not hand and valid(id) then
            for i=1,2 do
                if valid(ids[i]) and id==ids[i] then hand=i end
            end
        end
        if source=="zone" and not hand and not mine and e.class~="PlayerWeapon" then return end
        if source=="enfant" and not hand and not mine and not e.GetWorldPos then return end
        seen[e]=true
        local p=vec(read(e,"GetWorldPos"))
        local lo,hi=read(e,"GetLocalBBox")
        local z=p and vec(read(e,"GetDirectionVector",2))
        local volume=read(e,"GetVolume",0)
        local extra=read(e,"GetVolume",1)
        local hidden=read(e,"IsHidden")
        local proof=hand and (hand==1 and "D" or "G") or mine and "joueur" or "?"
        record(source.." classe="..text(e.class).." lien="..proof.." porteur="..
            (mine and "joueur" or holder and "autre" or "?").." masque="..text(hidden)
            .." rel="..xyz(delta(p,hip)).." dD="..gap(p,r).." dG="..gap(p,l)
            .." axeZ="..xyz(z).." bbox="..xyz(delta(vec(hi),vec(lo))).." vol="..text(volume)..","..text(extra))
        local count=read(e,"GetSlotCount")
        for slot=0,math.min(tonumber(count) or 0,4)-1 do
            if yes(read(e,"IsSlotGeometry",slot)) then
                local base=vec(read(e,"GetSlotWorldPos",slot))
                local a=vec(read(e,"GetSlotHelperPos",slot,"slt_0",false))
                local b=vec(read(e,"GetSlotHelperPos",slot,"sharpening_center",false))
                local c=vec(read(e,"GetSlotHelperPos",slot,"pck_ir_1",false))
                -- Missing helper names may resolve to the slot origin.
                record("slot="..slot.." origine="..xyz(delta(base,hip)).." slt_0="..xyz(delta(a,hip))
                    .." sharpening_center="..xyz(delta(b,hip)).." pck_ir_1="..xyz(delta(c,hip)))
            end
        end
        local nearRoot=distance(p,hip)
        if yes(drawn) and (hand or mine) and (not holder or mine) and not yes(hidden)
            and nearRoot and nearRoot<=2.5 then
            run.located=true
            if (tonumber(volume) or 0)>0 or (tonumber(extra) or 0)>0 then run.volume=true end
        end
    end
    for i=1,2 do
        local id=ids[i]
        if valid(id) then
            local obj=type(id)=="table" and id or query(ItemManager and ItemManager.GetItem,id)
            if type(obj)=="table" then inspect(obj,"inventaire",i) end
        end
    end
    local count=read(hero,"GetChildCount")
    for i=0,math.min(tonumber(count) or 0,12)-1 do inspect(read(hero,"GetChild",i),"enfant") end
    local root=vec(read(hero,"GetWorldPos"))
    local list=root and query(System.GetEntitiesInSphere,root,2.5)
    if type(list)=="table" then
        for _,e in pairs(list) do
            if type(e)=="table" and (e.class=="PlayerWeapon" or e.item) then inspect(e,"zone") end
        end
    end
end

function probe.start()
    local hero=player or g_localActor
    if not hero or not hero.human or not Script or not Script.SetTimer then
        message("Charge une sauvegarde puis tape fed_sonde")
        return
    end
    generation=generation+1
    local session=generation
    local run={n=0,bones=joints(hero),playerId=hero.id}
    log("p_draw_helpers="..text(query(System.GetCVar,"p_draw_helpers"))
        .." wh_cs_DebugPhys="..text(query(System.GetCVar,"wh_cs_DebugPhys")))
    message("10 s | Bouge la main puis range et ressors l'objet")
    local function tick()
        if session~=generation or FedhoriaSonde~=probe then return end
        local current=player or g_localActor
        if not current or not current.human or current.id~=run.playerId then message("Mesure interrompue") return end
        run.n=run.n+1
        local ok,err=pcall(snapshot,current,run)
        if not ok then message("Lecture interrompue | "..text(err)) return end
        if run.n<21 then Script.SetTimer(500,tick) return end
        local result=run.volume and "volume candidat" or run.located and "position seule" or "objet non localise"
        message("Termine | "..result.." | kcd.log")
    end
    tick()
end
function probe.cancel() generation=generation+1 end
FedhoriaSonde=probe
System.AddCCommand("fed_sonde","FedhoriaSonde.start()","FRAISE | Diagnostic de 10 secondes dans kcd.log")
if UIAction and UIAction.RegisterEventSystemListener then
    pcall(UIAction.RegisterEventSystemListener,probe,"System","OnGameplayStarted","cancel")
end
log("Commande fed_sonde prete")
