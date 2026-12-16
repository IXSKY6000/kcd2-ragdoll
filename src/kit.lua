-- Vanilla item classes from Libs/Tables/item/item.xml. A class GUID selects
-- what to create. Only an observed inventory instance (WUID) can be removed.
local kitItems={
    {name="arc",class="0fffb172-2183-4545-bbdb-01e04a3ff32f",amount=1},
    {name="fleches",class="ad6f0f01-aec4-44d1-982c-1210eb01b74a",amount=20},
    {name="canon a main",class="ea78735d-b371-46d4-a039-bef0ebbb088e",amount=1},
    {name="balles",class="f10ded12-a41c-40bf-a8ae-883d4e845059",amount=10},
    {name="arbalete",class="7673efc2-0566-4dde-9e18-f96c7790ce2e",amount=1},
    {name="carreaux",class="8460003f-637f-4713-92c9-4954037c4b9c",amount=20}
}

local function installKit(mod,log,notice)
    local classes,ledger={},nil
    for _,spec in ipairs(kitItems) do classes[spec.class]=spec end

    local function tell(msg)
        log(msg)
        notice(msg)
    end

    -- GetInventoryTable can be sparse. Validate totals independently so a
    -- missing or unreadable old stack can never be mistaken for a new one.
    local function snapshot(inv)
        local ids=optional(inv,"GetInventoryTable")
        if type(ids)~="table" then return end
        local rows,totals={},{}
        for _,id in pairs(ids) do
            local ok,item=pcall(ItemManager.GetItem,id)
            local class=ok and item and type(item.class)=="string" and item.class:lower()
            if classes[class] then
                local n,key=item.amount,tostring(id)
                if not validHandle(id) or rows[key] or type(n)~="number" or n<1 or n~=math.floor(n) then return end
                rows[key]={id=id,class=class,amount=n}
                totals[class]=(totals[class] or 0)+n
            end
        end
        for class in pairs(classes) do
            if (totals[class] or 0)~=optional(inv,"GetCountOfClass",class) then return end
        end
        return rows,totals
    end

    -- A merged stack retains its pre-kit floor. Spending can only reduce
    -- our allowance. A later refill never restores spent test ammunition.
    local function remaining(row,n)
        return math.max(0,math.min(row.left,n-row.floor))
    end

    local function remove(inv)
        if not ledger then return tell("Aucun kit suivi dans cette partie") end
        local rows=snapshot(inv)
        if not rows then return tell("Retrait annule | inventaire non verifie") end
        local removed=0
        for key,row in pairs(ledger.items) do
            local item=rows[key]
            if not item or item.class~=row.class then
                ledger.items[key]=nil
            else
                local before=inv:GetCountOfClass(row.class)
                local n=remaining(row,item.amount)
                -- Another original stack may have merged into this WUID.
                if classes[row.class].amount>1 then
                    n=math.min(n,math.max(0,before-(ledger.original[row.class] or 0)))
                end
                if n>0 then
                    -- Reserve the allowance before calling into the engine.
                    row.left=0
                    pcall(inv.DeleteItem,inv,item.id,n)
                    local after=inv:GetCountOfClass(row.class)
                    local delta=clamp(before-after,0,n)
                    removed=removed+delta
                    row.left=n-delta
                end
                if n==0 or row.left==0 then ledger.items[key]=nil end
            end
        end
        if next(ledger.items) then
            return tell("Kit partiel | desequipe les objets et retape fed_retire")
        end
        ledger=nil
        tell("Kit retire | "..removed.." unites retirees de ton inventaire")
    end

    local function give(inv,hero)
        if ledger then return tell("Kit deja suivi | fed_retire avant de recommencer") end
        local before,totals=snapshot(inv)
        if not before then return tell("Ajout annule | inventaire non verifie") end
        ledger={owner=hero.id,items={},original=totals,nextCheck=0}
        local complete=true
        for _,spec in ipairs(kitItems) do
            -- Request a distinct condition for ammo to discourage auto-stacking.
            local ok,result=pcall(inv.CreateItem,inv,spec.class,spec.amount>1 and .97 or 1,spec.amount)
            if not ok or result==false then complete=false break end
        end
        local after,counts=snapshot(inv)
        if not after then
            ledger=nil
            return tell("Kit non verifiable | aucun retrait automatique, recharge avant le test")
        end
        for _,spec in ipairs(kitItems) do
            local added=0
            for key,row in pairs(after) do
                if row.class==spec.class then
                    local old=before[key]
                    row.floor=old and old.amount or 0
                    row.left=row.amount-row.floor
                    if row.left>0 and added+row.left<=spec.amount and (not old or old.class==row.class) then
                        added=added+row.left
                        ledger.items[key]=row
                    end
                end
            end
            local total=(counts[spec.class] or 0)-(totals[spec.class] or 0)
            if added~=spec.amount or total~=spec.amount then complete=false end
        end
        if not complete then
            log("Ajout incomplet | annulation des ajouts verifies")
            remove(inv)
            return tell(ledger and "Kit incomplet | retape fed_retire" or "Kit incomplet | ajout annule")
        end
        tell("Kit ajoute | arc + 20 fleches, canon + 10 balles, arbalete + 20 carreaux | fed_retire")
    end

    local function command(action)
        local hero=player or g_localActor
        local inv=hero and hero.inventory
        if not inv or not inv.DeleteItem or not inv.CreateItem or not ItemManager or not ItemManager.GetItem
            or (ledger and ledger.owner~=hero.id) then return tell("Kit indisponible | inventaire du joueur") end
        local ok,err=pcall(action,inv,hero)
        if not ok then log("Kit | "..tostring(err)) tell("Kit interrompu | voir kcd.log") end
    end
    function mod.kit() command(give) end
    function mod.retire() command(remove) end

    -- Outside commands, sample only the tracked ammo WUIDs, never the whole
    -- inventory. Controller toggles preserve the ledger. A save load clears it.
    return function(hero,now)
        if not hero then ledger=nil return end
        if not ledger or ledger.owner~=hero.id or now<ledger.nextCheck then return end
        ledger.nextCheck=now+.2
        for _,row in pairs(ledger.items) do
            if row.left>0 and classes[row.class].amount>1 then
                local ok,item=pcall(ItemManager.GetItem,row.id)
                if ok and type(item)=="table" and type(item.class)=="string" and item.class:lower()==row.class and type(item.amount)=="number" then
                    row.left=remaining(row,item.amount)
                end
            end
        end
    end
end
