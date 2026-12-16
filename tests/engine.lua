-- Simulated KCD entity bindings shared with the optional physics test.
return function(g)
    g.ENTITY_FLAG_NO_SAVE,g.ENTITY_FLAG_CLIENT_ONLY=32768,256
    g.geom_colltype0,g.geom_colltype_player,g.geom_colltype_explosion=1,2,4
    g.ent_sleeping_rigid,g.ent_rigid,g.ent_living,g.ent_independent=2,4,8,16
    g.collision_class_living,g.gcc_player_all,g.gcc_rigid=4,3072,32768
    g.gcc_ai,g.collision_class_terrain=131072,1
    g.PHYSICPARAM_PART_FLAGS,g.PHYSICPARAM_COLLISION_CLASS,g.PHYSICPARAM_SIMULATION=16,21,5
    g.PE_RIGID=2
    g.spawns,g.removed,g.hits=0,0,{}
    function g.System.SpawnEntity(spec)
        assert(spec.class=="GeomEntity" and not spec.properties.Physics.bPhysicalize)
        assert(spec.flags==33024 and spec.properties.bSaved_by_game==false)
        g.spawns=g.spawns+1
        local e={id=g.spawns+50,class=spec.class,pos=spec.position,slots={},spec=spec,changes=0}
        g.entities[e.id]=e
        g.proxy=e
        function e:GetName() return self.spec.name end
        function e:SetFlags(n,unset) assert(n==32768 and unset==0) self.nosave=true end
        function e:SetDirectionVector(d) self.axis=d end
        function e:GetDirectionVector(n) assert(n==1) return self.axis end
        function e:GetWorldPos() return self.pos end
        function e:SetPos(pos)
            assert(self.gate==0 and self.class=="GeomEntity")
            self.pos=pos
            self.realignments=(self.realignments or 0)+1
        end
        function e:LoadObject(i,path) self.slots[i]={path=path} return i end
        function e:GetLocalBBox() return {x=-.5,y=-.5,z=0},{x=.5,y=.5,z=1} end
        function e:IsSlotGeometry(i)
            if g.noSphere and self.slots[i].path:match("sphere") then return false end
            return self.slots[i]~=nil
        end
        function e:SetSlotScale(i,n) self.slots[i].scale=n end
        function e:SetSlotPos(i,p) self.slots[i].pos=p end
        function e:DrawSlot(i,on) self.slots[i].visible=on end
        function e:Physicalize(slot,typ,params)
            assert(slot==-1 and typ==2 and self.nosave)
            self.mass=params.mass*(#self.slots+1)
        end
        function e:GetVolume(slot)
            if g.badVolume or not self.slots[slot] then return 0 end
            return .52
        end
        function e:SetPhysicParams(key,p)
            if key==16 then
                if p.flags_mask==0x1000000 then
                    assert(p.flags==0x1000000 and self.gate==0)
                    self.passive=true
                    return
                end
                assert(p.flags==p.flags_collider and p.flags==0)
                assert(p.flags_mask==0xFFFF and p.flags_collider_mask==65535)
                self.surface=p.flags
                self.gate=p.flags_collider
                self.changes=self.changes+1
            elseif key==21 then
                if g.badFilter then return false end
                assert(p.collisionClassUNSET==-1 and p.collisionClassIgnore==-1)
                assert(p.collisionClass==0)
                self.filter=p.collisionClassIgnore
            elseif key==5 then
                assert(p.gravity.z==0 and p.freefall_gravity.z==0)
                self.gravity=p.gravity
            else error("unknown physics parameter") end
        end
        function e:CheckCollisions(mask,types)
            assert(mask==30 and types==4091 and self.gate==0 and self.passive)
            self.queryMask=mask
            if g.badQuery then error("missing binding") end
            if g.overlap then return g.overlap() end
            return {contacts=g.hits}
        end
        function e:AwakePhysics() self.awake=true end
        function e:SetVelocityEx(v,w) self.velocity,self.spin=v,w end
        function e:DestroyPhysics() self.destroyed=true end
        return e
    end
    function g.System.RemoveEntity(id)
        local e=assert(g.entities[id])
        assert(e.class=="GeomEntity")
        g.entities[id]=nil
        g.removed=g.removed+1
    end
end
