-- Short-range markers are attached to the exact employees owned by the native
-- plugin. Never mark a post by coordinates: the employee may be away or absent.
local M={}
local colors={Vendedor="color_green",Seguranca="color_blue",Gerente="color_yellow"}
local function readHandle(host,slot,id)
    local read=host.input.is_key_down
    -- A single synchronous response, status then 128 bits in little-endian order.
    host.events.emit("firma_match","H:"..slot..":"..id)
    if read(0x16)~=true then return end
    local bytes=buffer.create(16)
    for i=0,15 do
        local v=0
        for bit=0,7 do
            if read(0x16) then v+=2^bit end
        end
        buffer.writeu8(bytes,i,v)
    end
    return buffer.tostring(bytes)
end
function M.new(host,matches)
    local api,live,retry={},{},{}
    local function call(...)
        local ok,v,x,y=pcall(host.native.call,...)
        if ok then return v,x,y end
    end
    local function alive(h)
        local ok,valid=pcall(host.native.handle_valid,h)
        return ok and valid==true and call("ENTITY::IS_ENTITY_DEAD","h->b",h)==false
    end
    local function remove(i)
        local a=live[i]
        if a then
            local out=buffer.create(16)
            buffer.writei32(out,0,a.blip)
            call("MAP::REMOVE_BLIP","buf->",out)
            live[i]=nil
        end
        retry[i]=nil
    end
    function api.clear()
        for i in pairs(live) do remove(i) end
        table.clear(retry)
    end
    local function modifier(b,k,on)
        return call(on and "MAP::BLIP_ADD_MODIFIER" or "MAP::BLIP_REMOVE_MODIFIER","i32,u32->b",b,host.joaat(k))
    end
    local palette={color_green=0x34DE82,color_blue=0x419DFF,color_yellow=0xFFD34A,color_white=0xFFFFFF}
    local styles,row={}
    local function style(color)
        if styles[color] then return styles[color] end
        local map=host.gameui and host.gameui.map
        if not map or not map.style_add then return end
        if not row then
            local ok,id=pcall(map.row_add,"firma_staff_row",{label="Firma • Equipe"})
            if ok and type(id)=="number" and id~=0 then row=id end
        end
        local ok,id=pcall(map.style_add,"firma_ally_"..color,{
            parent=host.joaat("blip_style_objective"),category=row,sprite_color=palette[color]})
        if ok and type(id)=="number" and id~=0 then
            styles[color]=id
            return id
        end
    end
    local function attach(i,w,h,t)
        local color=colors[w.role] or "color_white"
        local custom=style(color)
        -- Keep the map position independent of the ped's overhead UI.
        local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
        if not z or (x==0 and y==0) then return end
        local b=call("MAP::BLIP_ADD_FOR_COORDS","u32,v3->i32",custom or host.joaat("blip_style_objective"),x,y,z)
        if type(b)~="number" or b==0 then return end
        local tracked=true
        local a={tracked=tracked,id=w.id,role=w.role,h=h,blip=b,expires=-1,check=t+144}
        live[i]=a
        if not custom then modifier(b,"blip_modifier_friendly",true) end
        modifier(b,"blip_modifier_short_range",true)
        local applied=custom or call("MAP::_BLIP_OVERRIDE_COLOUR","i32,b,u32->b",b,true,host.joaat(color))
        if host.log then host.log("Firma: ally "..w.id.." blip="..b.." "..color.."="..tostring(applied)) end
        return a
    end
    local function combat(a,t)
        if call("PED::IS_PED_SHOOTING","h->b",a.h) or call("PED::IS_PED_IN_MELEE_COMBAT","h->b",a.h) then
            a.expires=t+120
        end
        local hot=t<a.expires
        if a.hot==hot then return end
        if hot or a.hot then modifier(a.blip,"blip_modifier_flash_forever",hot) end
        call("HUD::SET_BLIP_SCALE","i32,f32->b",a.blip,hot and 1.0 or 0.64)
        a.hot=hot
    end
    function api.step(t,actors)
        if not host.native or not host.native.call or not host.native.handle_valid or
            not host.input or not host.events or not host.joaat then return end
        for i,a in pairs(live) do
            local w=actors and actors[i]
            if not w or not w.pos or w.id~=a.id or w.role~=a.role then remove(i) end
        end
        -- Spread handle requests and combat polls across frames, even with nine staff.
        local i=t%12+1
        local w=actors and actors[i]
        if not w or not w.pos or not w.id or t<(retry[i] or 0) then return end
        local a=live[i]
        if a and (not alive(a.h) or (matches and not matches(host,a.h,i,w.id))) then
            remove(i)
            a=nil
        end
        w.handle=a and a.h or nil
        if a then w.confirmed=true end
        if a and t>=a.check then
            a.check=t+144
            -- DOES_BLIP_EXIST alone gives false negatives across script contexts.
            local x,y,z=call("MAP::GET_BLIP_COORDS","i32->v3",a.blip)
            if x==0 and y==0 and z==0 and call("MAP::DOES_BLIP_EXIST","i32->b",a.blip)==false then
                live[i]=nil
                a=nil
            end
        end
        if not a then
            retry[i]=t+36
            local ok,h=pcall(readHandle,host,i,w.id)
            w.confirmed,w.handle=false,nil
            if not ok or not h or not alive(h) or (matches and not matches(host,h,i,w.id)) then return end
            w.confirmed,w.handle=true,h
            a=attach(i,w,h,t)
            if not a then return end
            retry[i]=nil
        end
        if a.tracked then
            local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",a.h,true)
            if z and (x~=0 or y~=0) then call("MAP::SET_BLIP_COORDS","i32,v3,b->b",a.blip,x,y,z,true) end
        end
        combat(a,t)
    end
    return api
end
return M
