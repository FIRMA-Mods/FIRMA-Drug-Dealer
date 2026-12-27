-- Home occupants. Reuse the property sweep and all its final deletion guards.
-- VISE handles are session-local. Remember an ambient model and its first
-- interior position relative to this particular title, never an entire model.
local M={}
function M.new(host,properties,titles,inside,employee)
    local api,watch,cache={},{},{}
    local function call(...)
        local ok,a,b,c=pcall(host.native.call,...)
        if ok then return a,b,c end
        return nil
    end
    local function valid(h)
        local ok,v=pcall(host.native.handle_valid,h)
        return ok and v==true
    end
    local function key(k) return "firma_resident_"..properties[k].id end
    local function warn(k)
        if host.log then host.log("Firma: registro de moradores protegido / "..properties[k].name) end
    end
    local function write(k,value)
        local ok,r=pcall(host.storage.set,key(k),value)
        local read,v=pcall(host.storage.get,key(k))
        if ok and r~=false and read and v==value then return true end
        warn(k)
        return false
    end
    function api.sold(k)
        for h,a in pairs(watch) do if a.k==k then watch[h]=nil end end
        local ok,v=pcall(host.storage.get,key(k))
        if ok and v and v~="" then write(k,"") end
        cache[k]=nil
    end
    local function load(k)
        local stamp=titles[k].stamp
        if cache[k] and cache[k].stamp==stamp then return cache[k] end
        local data={stamp=stamp,rows={}}
        cache[k]=data
        local ok,v=pcall(host.storage.get,key(k))
        if ok and (v==nil or v=="") then return data end
        local seq=ok and type(v)=="string" and string.split(v,";")
        if not seq or #seq>9 or not seq[1]:match("^[1-9]%d*$") then
            data.locked=true;warn(k);return data
        end
        if seq[1]~=stamp then return data end
        for i=2,#seq do
            local m,x,y,z=seq[i]:match("^(%x+),(%-?%d+),(%-?%d+),(%-?%d+)$")
            if not m or #m~=16 or m:match("^0+$") or math.abs(tonumber(x))>120
                or math.abs(tonumber(y))>120 or math.abs(tonumber(z))>50 then
                data.locked=true;warn(k);return data
            end
            table.insert(data.rows,{m=m,x=tonumber(x)/10,y=tonumber(y)/10,z=tonumber(z)/10})
        end
        return data
    end
    local function matches(data,a)
        for _,r in ipairs(data.rows) do
            if r.m==a.m and (r.x-a.x)^2+(r.y-a.y)^2<=3^2 and math.abs(r.z-a.z)<=1.8 then return true end
        end
        return false
    end
    local function record(a)
        local data=load(a.k)
        if data.locked or matches(data,a) then return end
        if #data.rows>=8 then warn(a.k);data.locked=true;return end
        local seq={data.stamp}
        table.insert(data.rows,{m=a.m,x=a.x,y=a.y,z=a.z})
        for _,r in ipairs(data.rows) do
            table.insert(seq,table.concat({r.m,math.round(r.x*10),math.round(r.y*10),math.round(r.z*10)},","))
        end
        if not write(a.k,table.concat(seq,";")) then
            table.remove(data.rows);data.locked=true
        elseif host.log then host.log("Firma: morador registrado / "..properties[a.k].name) end
    end
    local function model(h)
        local v=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        if type(v)~="string" then return end
        local m=v:lower():gsub("^0x","")
        if #m>16 or not m:match("^%x+$") or m:match("^0+$") then return end
        return string.rep("0",16-#m)..m
    end
    local function own(k)
        local t=titles[k]
        return t and t.stamp and t.mode~="closed" and t.mode~="sold" and t.ready~=false
    end
    local function inspect(k,h,ped,ref)
        if not own(k) or h==ped or not valid(h) or not ref or ref<=0 or employee(h,k) then return end
        if call("ENTITY::IS_ENTITY_A_PED","h->b",h)~=true
            or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
            or call("PED::IS_PED_HUMAN","h->b",h)~=true
            or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false
            or call("PED::IS_PED_IN_ANY_VEHICLE","h,b->b",h,false)~=false
            or call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",h)~=ref then return end
        local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,false)
        local s=properties[k]
        if not (x and y and z and inside(x,y,z,ref,ref,true,s)) then return end
        local ours=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",ped)
        local theirs=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)
        local group=call("PED::GET_PED_GROUP_INDEX","h->i32",ped)
        if not ours or not theirs or (theirs~=0 and ours==theirs) or not group
            or (group>=0 and call("PED::IS_PED_GROUP_MEMBER","h,i32,b->b",h,group,false)~=false) then return end
        local m=model(h)
        if not m then return end
        return {k=k,m=m,x=x-s.at[1],y=y-s.at[2],z=z-s.at[3],stamp=titles[k].stamp}
    end
    local function killed(h,ped,first,last)
        if last and last.stamp==first.stamp and last.m==first.m
            and call("PED::GET_PED_SOURCE_OF_DEATH","h->h",h)==ped then record(first) end
        watch[h]=nil
    end
    -- Only return true for a *live replacement*. The caller still performs
    -- its own crew, group, title, interior and mission checks before removal.
    function api.allow(k,h,ped,ref,tick,enabled)
        if not enabled then return false end
        local a=inspect(k,h,ped,ref)
        if not a then return false end
        local prev=watch[h]
        if not prev or prev.k~=k or prev.m~=a.m or prev.stamp~=a.stamp then prev=nil end
        local dead=call("ENTITY::IS_ENTITY_DEAD","h->b",h)
        if dead==true then
            if prev then killed(h,ped,prev,a) end
            return false
        end
        if dead~=false or call("PED::GET_RELATIONSHIP_BETWEEN_PEDS","h,h->i32",h,ped)~=3 then return false end
        local data=load(k)
        if data.locked then return false end
        local first=prev or a
        first.seen=tick
        watch[h]=first
        return matches(data,first) and matches(data,a)
    end
    -- GET_CLOSEST_PED often stops returning a ped immediately after death.
    -- Poll only previously qualified occupants, even between grid passes.
    function api.step(tick,ped,enabled,refs,x,y,z)
        if not enabled or not ped then table.clear(watch);return end
        for h,a in pairs(watch) do
            if tick-a.seen>360 or not own(a.k) or not valid(h) then watch[h]=nil;continue end
            if call("ENTITY::IS_ENTITY_DEAD","h->b",h)==true then
                killed(h,ped,a,inspect(a.k,h,ped,refs[a.k]))
            end
        end
        -- A close-range shot can precede the first grid pass. Only inspect
        -- the player's focus near a title, and never remove via this path.
        for k,s in pairs(properties) do
            if not own(k) or not refs[k] or refs[k]<=0 or math.abs(z-s.at[3])>8
                or (x-s.at[1])^2+(y-s.at[2])^2>18^2 then continue end
            local out=buffer.create(16)
            if call("PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT","i32,buf->b",0,out)==true
                or call("PLAYER::GET_PLAYER_TARGET_ENTITY","i32,buf->b",0,out)==true then
                local h=buffer.tostring(out)
                if not watch[h] then api.allow(k,h,ped,refs[k],tick,true) end
            end
        end
    end
    return api
end
return M
