local M={}
function M.new(N,properties,homes,doors,lockSet,log)
    local state={}
    local api={}
    function api.register(k,p)
        local list={}
        local entry=false
        for word in string.gmatch((p.doorId and "+"..p.doorId or ""), "%S+") do
            local front=word:sub(1,1)=="+"
            entry=entry or front
            table.insert(list,{no="0x"..word:sub(-16),front=front})
        end
        table.sort(list,function(a,b) return a.front and not b.front end)
        state[k]={list=list,entry=entry,cursor=1}
    end
    for k,p in pairs(properties) do api.register(k,p) end
    local function release(s)
        for _,item in ipairs(s.list) do
            if item.touched then
                pcall(N,"0x395269F19E3F424E","u64,b,i32,i32,i32->",item.no,true,0,0,0x2C0001)
                item.touched=nil
            end
        end
    end
    function api.release()
        for _,s in pairs(state) do release(s) end
    end
    local function apply(k,item,locked)
        local ok,current=pcall(N,"OBJECT::_IS_LOCKED_DOOR","u64->b",item.no)
        if not ok or type(current)~="boolean" then return false end
        if current==locked then return true end
        item.touched=true
        local success=lockSet(nil,locked,item.no)==locked
        if item.report~=success then
            log("Firma access: "..properties[k].name.." "..item.no.." "..(locked and "lock" or "unlock").." verified="..tostring(success))
            item.report=success
        end
        return success
    end
    function api.toggle(k)
        local s,d=state[k],doors[k]
        if not s or not s.entry or not d or not s.near or not s.stamp or s.stamp~=homes[k].stamp then return false end
        local target=not d.locked
        local ok=true
        for _,item in ipairs(s.list) do
            if item.front and not apply(k,item,target) then ok=false end
        end
        if ok then d.locked=target end
        s.cursor=1
        return ok
    end
    function api.step(x,y,z,allowed)
        for k,s in pairs(state) do
            local stamp=homes[k] and homes[k].stamp
            local p=properties[k]
            if s.stamp~=stamp then
                release(s)
                if not s.entry then for _,item in ipairs(s.list) do item.front=false end end
                s.cursor,s.stamp=1,stamp
                doors[k]=if stamp and s.entry then {locked=false,list={p.door}} else nil
            end
            if not stamp then continue end
            local a=p.at
            if not allowed or (x-a[1])^2+(y-a[2])^2>100^2 or math.abs(z-a[3])>25 then
                if s.near then release(s); s.near=nil end
                continue
            end
            s.near=true
            -- Bound the number of native calls even in the largest mansion.
            for _=1,math.min(3,#s.list) do
                local item=s.list[s.cursor]
                apply(k,item,item.front and doors[k]~=nil and doors[k].locked)
                s.cursor=s.cursor%#s.list+1
            end
        end
    end
    return api
end
return M
