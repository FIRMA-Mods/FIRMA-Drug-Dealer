-- An optional parked car for an occupied turf. Never take a matching
-- civilian vehicle: only a tracked VISE create request proves provenance.
local M={}
M.names={"sandkingxt","primo","buffalo6","gauntlet4","sultan","dominatorclassic","baller8","futo"}
function M.count(owned,control,maximum)
    local influence=math.clamp(owned and control or 100-control,0,100)
    return math.clamp(2+math.floor(influence*(maximum-2)/100+0.5),2,maximum)
end
function M.new(host,ground)
    local api,car,after={},nil,0
    local function call(...)
        local ok,x,y=pcall(host.native.call,...)
        if ok then return x,y end
    end
    local function release()
        if not car then return end
        if car.id then call("VISE::_CREATE_RELEASE","u32->",car.id) end
        if car.h and type(car.h)=="string" and #car.h==16 then
            local ok,valid=pcall(host.native.handle_valid,car.h)
            if ok and valid and call("ENTITY::GET_ENTITY_MODEL","h->u64",car.h)==car.model then
                call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(car.h))
            end
        end
        car=nil
    end
    api.clear=release
    function api.step(now,block,player,ped)
        local g=block and block.gang
        local model=g and (g==0 and "caracara4x4" or M.names[g])
        if car then
            if car.id then
                local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",car.id)
                if state==1 and now<car.expires then return end
                call("VISE::_CREATE_RELEASE","u32->",car.id)
                car.id=nil
                if state~=2 then car=nil;return end
                car.h=h
            end
            if block~=car.block or g~=car.g or (car.x-player.x)^2+(car.y-player.y)^2>130^2 then release() end
            return
        end
        if not model or not block.hx or now<after or not host.mm3_64 or not host.native or not host.native.resolve then return end
        local d=(block.hx-player.x)^2+(block.hy-player.y)^2
        if d>100^2 or d<22^2 or math.abs(block.hz-player.z)>20 then return end
        after=now+15
        for _,name in ipairs({"_CREATE_VEHICLE_TRACKED","_CREATE_RESULT","_CREATE_RELEASE"}) do
            local ok,v=pcall(host.native.resolve,"VISE::"..name)
            if not ok or not v then return end
        end
        local ok,hash=pcall(host.mm3_64,model)
        if not ok or type(hash)~="string" then return end
        for j=0,5 do
            local angle=(j+now*0.11)*math.pi/3
            local x,y,z=ground(block.hx+math.cos(angle)*15,block.hy+math.sin(angle)*15,block.hz,ped)
            if not x or (x-player.x)^2+(y-player.y)^2<16^2 then continue end
            if call("MISC::IS_POSITION_OCCUPIED","v3,f32,b,b,b,b,b,h,b->b",x,y,z+1.5,3.8,false,true,true,true,true,ped,false)~=false then continue end
            local id=call("VISE::_CREATE_VEHICLE_TRACKED","u64,v3,f32->u32",hash,x,y,z+0.4,angle)
            if type(id)=="number" and id>0 then
                car={id=id,block=block,g=g,x=x,y=y,model=hash,expires=now+12}
                after=now+150
            end
            return
        end
    end
    return api
end
return M