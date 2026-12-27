-- Corner slots are owned by drug-inv. Observe new spawns only, never move or delete a ped.
local M={}
function M.new(host,models,uniform)
    local api,posts,pool={}, {}, {}
    for _,model in ipairs(models) do pool[model]=true end
    local function call(...)
        local ok,a,b,c=pcall(host.native.call,...)
        if ok then return a,b,c end
    end
    local function invoke(...)
        local ok,result=pcall(host.native.call,...)
        return ok and result~=false
    end
    local function valid(h)
        if not h then return false end
        local ok,result=pcall(host.native.handle_valid,h)
        return ok and result==true and call("ENTITY::IS_ENTITY_DEAD","h->b",h)==false
    end
    local function model(h)
        return tostring(call("ENTITY::GET_ENTITY_MODEL","h->u64",h) or ""):lower():gsub("^0x","")
    end
    local function scan(p)
        local out=buffer.create(16)
        local result=call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",
            p[1],p[2],p[3],0.75,true,true,out,false,true,true,true)
        if result==true then return buffer.tostring(out) end
        if result==false then return false end
    end
    function api.watch(slot,c,p,expected,tick)
        local old=posts[slot]
        if old and old.c==c then old.next=tick;return end
        if old then api.stop(slot) end
        local before=scan(p)
        if before==nil then return end
        posts[slot]={c=c,at=p,expected=expected,before=before,next=tick+2,expires=tick+420}
    end
    function api.stop(slot)
        local a=posts[slot]
        if a and uniform and uniform.forget then uniform.forget(a.h) end
        posts[slot]=nil
    end
    local function acquire(a)
        local h=scan(a.at)
        if not h or h==a.before or not valid(h) or h==call("PLAYER::PLAYER_PED_ID","->h") then return end
        local m=model(h)
        -- The plugin can restore an earlier swap from drug_crew_looks.txt.
        if m~=a.expected and not pool[m] then return end
        for _,other in pairs(posts) do if other.h==h then return end end
        local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,false)
        if not z or (x-a.at[1])^2+(y-a.at[2])^2>0.32^2 or math.abs(z-a.at[3])>0.48 then return end
        a.h,a.model=h,m
    end
    local function equip(a,tick)
        local h=a.h
        if not valid(h) or model(h)~=a.model then a.h=nil;return end
        local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,false)
        if not z or (x-a.c.x)^2+(y-a.c.y)^2>42^2 or math.abs(z-a.c.z)>6 then return end
        if uniform then uniform.apply(h) end
        if bit32.band(a.c.up,4)~=0 and not a.armour then
            -- VISE 1.0.1 exposes armour as six body zones. Set once, never regenerate.
            a.armour=true
            for zone=0,5 do
                invoke("PED::_FORCE_SET_PED_ARMOUR_ON_BODY_PART","h,f32,i32,b->",h,100/6,zone,false)
            end
        end
        if bit32.band(a.c.up,2)~=0 and not a.guns then
            -- SDK npc_director verified loadout and reason; AI behaviour stays with drug-inv.
            if invoke("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED","h,u32,u32->",h,0xADBC0C67,0x066532DD) then
                a.guns=true
                a.show=tick+40
            end
        end
        if a.show and tick>=a.show then
            invoke("WEAPON::SET_PED_CURRENT_WEAPON_VISIBLE","h,b,b,b->",h,true,false,false)
            a.show=nil
        end
    end
    function api.step(tick)
        for i,a in pairs(posts) do
            if tick<a.next then continue end
            if not a.h then
                if tick>a.expires then posts[i]=nil;continue end
                acquire(a)
                a.next=tick+(a.h and 16 or 9)
            else
                equip(a,tick)
                a.next=tick+(a.show and 43 or 175)
            end
        end
    end
    return api
end
return M
