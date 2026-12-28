-- Private fleet. Only VISE tracked requests grant ownership of a live handle.
local M={}
M.models={
    {name="Comet S2",model="comet7",price=180000},
    {name="Caracara 4x4",model="caracara4x4",price=125000},
    {name="Baller ST-D",model="baller8",price=155000},
    {name="Gauntlet Hellfire",model="gauntlet4",price=145000},
}
local checks={"VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE","VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE","VISE::_CREATE_VEHICLE_TRACKED","VISE::_CREATE_RESULT","VISE::_CREATE_RELEASE",
    "VEHICLE::SET_VEHICLE_TYRES_CAN_BURST","VEHICLE::SET_DISABLE_VEHICLE_PETROL_TANK_DAMAGE",
    "VEHICLE::GET_VEHICLE_ENGINE_HEALTH","VEHICLE::SET_VEHICLE_ENGINE_HEALTH",
    "VEHICLE::GET_VEHICLE_BODY_HEALTH","VEHICLE::SET_VEHICLE_BODY_HEALTH",
    "MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","PATH::IS_POINT_ON_ROAD","MISC::IS_POSITION_OCCUPIED"}
-- Stock mod items, not invincibility flags. Body Armour 4 is the heavy chassis kit.
local parts={
    {0xBF7DCC43,0xB8F23806,"Vidros"},
    {0x76694229,0x06F8B9A9,"Lataria"},
    {0xC496B855,0x814A5969,"Pneus"},
}
local levels={[0xCDFB47AB]=1,[0xDB37E224]=2,[0xF9951EE2]=3,[0x06F8B9A9]=4,[0x46564C08]=5}
local function hex(x) return type(x)=="number" and string.format("%08X",x) or "?" end
local function normalize(v) return (tostring(v):lower():gsub("^0x","")) end
function M.new(host)
    local api,car,job,nextCheck,msg={},nil,nil,0,"Na garagem"
    local function call(name,...)
        local ok,x,y,z=pcall(host.native.call,name,...)
        if ok then return x,y,z end
        if host.log and api.lastError~=name then
            api.lastError=name;host.log("FIRMA garage "..name.." "..tostring(x))
        end
    end
    local function valid(h)
        if type(h)~="string" or #h~=16 then return false end
        local ok,v=pcall(host.native.handle_valid,h)
        return ok and v==true
    end
    local function mine(c)
        return c and valid(c.h) and normalize(call("ENTITY::GET_ENTITY_MODEL","h->u64",c.h))==normalize(c.hash)
    end
    local function equipped(h,part)
        local id=call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE","h,u32->u32",h,part[1])
        if id==part[2] or call("VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE","h,u32->b",h,part[2])==true then return part[2] end
        return id
    end
    -- Native tracker slot and item ids, verified against the Kerosene vehicle catalog.
    local trackerSlot=0x8C570222
    local trackers={0x8BC8BE8D,0x3A402C7E,0xBCD8A25F,0x6CFDDD3E,0x2147F71C}
    local function tracker(h)
        local slot=call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE","h,u32->u32",h,trackerSlot)
        for _,id in ipairs(trackers) do
            if slot==id or call("VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE","h,u32->b",h,id)==true then return id end
        end
        if slot==0 or slot==trackerSlot then return 0 end
        if type(slot)=="number" and slot>0 and slot<4294967295 then return slot end
    end
    local function clean(c)
        local h=c.h
        local found=tracker(h)
        if c.escort then
            local direct=call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE","h,u32->u32",h,trackerSlot)
            if c.lastSlot~=direct then
                c.lastSlot=direct
                if host.log then host.log("SG slot SUV "..hex(direct)) end
            end
        end
        if found~=0 then
            if found then call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE","h,u32->",h,found) end
            for _,id in ipairs(trackers) do
                if id~=found then call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE","h,u32->",h,id) end
            end
            call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE","h,u32->",h,trackerSlot)
            found=tracker(h)
        end
        if host.log and c.lastTracker~=tostring(found) then
            host.log("FIRMA garage tracker "..c.name.." "..hex(found))
        end
        c.lastTracker=tostring(found)
        c.tracker=found
        return found
    end
    function api.clean()
        if not mine(car) then return "Solicite um blindado FIRMA" end
        car.recheck=0
        local n=clean(car)
        return n==0 and "Sem rastreador" or n and "Rastreador ativo. Aguarde" or "Rastreador nao confirmado"
    end
    local function install(c)
        for _,part in ipairs(parts) do
            if equipped(c.h,part)~=part[2] then
                call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE","h,u32->",c.h,part[2])
            end
        end
    end
    -- Read only: never touch a story vehicle or an untracked car.
    function api.inspect()
        local ped=call("PLAYER::PLAYER_PED_ID","->h")
        if not valid(ped) or call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,true,false,false)~=true then return "Entre no carro para consultar" end
        local h=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",ped,false)
        if not valid(h) then return "Carro indisponivel" end
        local ids={}
        for i,part in ipairs(parts) do ids[i]=equipped(h,part) end
        local function label(i)
            if ids[i]==parts[i][2] then return i==2 and "4" or "blindados" end
            if i==2 and levels[ids[i]] then return tostring(levels[ids[i]]) end
            if ids[i]==nil then return "?" end
            return "outro"
        end
        if host.log then host.log("FIRMA armor model="..normalize(call("ENTITY::GET_ENTITY_MODEL","h->u64",h)).." glass="..hex(ids[1]).." body="..hex(ids[2]).." tyres="..hex(ids[3])) end
        local tracking=tracker(h)
        return (tracking==0 and "Sem rastreador" or tracking and "Rastreador ativo" or "Rastreador ?").." / Vidros: "..label(1).." / Lataria: "..label(2).." / Pneus: "..label(3)
    end
    local function inspectGlass(c)
        local intact=call("VEHICLE::_ARE_ALL_VEHICLE_WINDOWS_UNBROKEN","h->b",c.h)
        if intact==nil then intact=call("VEHICLE::ARE_ALL_VEHICLE_WINDOWS_INTACT","h->b",c.h) end
        if intact==false then c.broken=true end
    end
    local function release(c)
        if mine(c) then
            if c.escort and call("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",c.h,-1)==true and call("VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS","h->i32",c.h)==0 then
                if pcall(host.native.call,"VEHICLE::DELETE_VEHICLE","buf->",buffer.fromstring(c.h)) then return end
            end
            call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(c.h))
        end
    end
    function api.clear()
        if job then call("VISE::_CREATE_RELEASE","u32->",job.id) end
        release(car)
        car,job,nextCheck,msg=nil,nil,0,"Na garagem"
    end
    function api.escortVehicle()
        if not mine(car) then return nil,job~=nil end
        if not car.escort or not car.locked or car.attempts then return nil,true end
        return car.h,true
    end
    function api.status()
        if car and car.escort then
            if not car.locked then return "SUV indisponivel" end
            if car.attempts then return "Verificando SUV" end
            if car.tracker~=0 then return "Uso da equipe / rastreador" end
            return "SUV da equipe"
        end
        return msg
    end
    function api.available(i)
        local m=M.models[i]
        if not m or not host.native or not host.native.handle_valid or not host.mm3_64 then return false,"VISE indisponível" end
        for _,name in ipairs(checks) do
            local ok,value=pcall(host.native.resolve,name)
            if not ok or not value then return false,"Atualize o VISE" end
        end
        local ok,hash=pcall(host.mm3_64,m.model)
        if not ok or type(hash)~="string" or call("STREAMING::IS_MODEL_VALID","u64->b",hash)~=true then
            return false,"Modelo indisponível"
        end
        return true,m.name,hash
    end
    local function fail(reason)
        msg=reason
        if host.log then host.log("FIRMA garage "..reason) end
        return false,reason
    end
    function api.request(i,t,front,escort)
        if job then return false,msg end
        local ok,name,hash=api.available(i)
        if not ok then return fail(name) end
        local ped=call("PLAYER::PLAYER_PED_ID","->h")
        if not valid(ped) then return fail("Jogador indisponível") end
        if call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,true,false,false)~=false then
            return fail("Saia do veículo")
        end
        local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",ped,true)
        if not z or call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",x,y,z+0.5)~=0 then
            return fail("Vá para a rua")
        end
        local move=false
        if mine(car) and car.index==i then
            local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",car.h,true)
            local hp=call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH","h->f32",car.h)
            inspectGlass(car)
            if not car.broken and c and (x-a)^2+(y-b)^2+(z-c)^2<25^2 and hp and hp>0 then
                if not front then return fail(name.." ja esta perto. Use Posicionar a frente") end
                if call("VEHICLE::IS_VEHICLE_SEAT_FREE","h,i32->b",car.h,-1)~=true
                    or call("VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS","h->i32",car.h)~=0
                    or (call("ENTITY::GET_ENTITY_SPEED","h->f32",car.h) or 99)>0.3 then
                    return fail("O carro precisa estar vazio e parado")
                end
                move=true
            end
        end
        local ground,normal=buffer.create(32),buffer.create(32)
        local heading=call("ENTITY::GET_ENTITY_HEADING","h->f32",ped) or 0
        for j=0,(front and 2 or escort and 95 or 23) do
            local r=front and (6+j*2) or (escort and 8+math.floor(j/16)*6 or 8+math.floor(j/8)*6)
            local angle=front and heading or heading+j*math.pi/(escort and 8 or 4)
            local a,b=x-math.sin(angle)*r,y+math.cos(angle)*r
            if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",a,b,z+3,ground,normal)~=true then continue end
            local c=buffer.readf32(ground,0)
            if not (math.abs(c-z)<3.5) or (not front and call("PATH::IS_POINT_ON_ROAD","v3->b",a,b,c)~=true)
                or call("INTERIOR::GET_INTERIOR_AT_COORDS","v3->i32",a,b,c+1)~=0
                or call("MISC::IS_POSITION_OCCUPIED","v3,f32,b,b,b,b,b,h,b->b",a,b,c+1,escort and 2.15 or 3,false,true,true,true,true,ped,false)~=false then continue end
            if move then
                local ok=pcall(host.native.call,"ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b->",car.h,a,b,c+0.55,false,false,false)
                if not ok then return fail("Falha ao mover o carro") end
                call("ENTITY::SET_ENTITY_HEADING","h,f32->",car.h,heading)
                local nx,ny,nz=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",car.h,true)
                if not nz or (nx-a)^2+(ny-b)^2>4 then return fail("Posicao nao confirmada") end
                msg=name.." a "..r.." m"
                return true,msg
            end
            local id=call("VISE::_CREATE_VEHICLE_TRACKED","u64,v3,f32->u32",hash,a,b,c+0.4,heading)
            if type(id)~="number" or id<=0 then return fail("Falha ao chamar veículo") end
            job={id=id,escort=escort,index=i,hash=hash,untilTime=t+15,name=name}
            msg="Chegando: "..name
            if host.log then host.log("FIRMA garage "..name.." id="..id.." front="..tostring(front).." r="..r) end
            return true,msg
        end
        if escort then return fail("Aguardando rua livre") end
        return fail(front and "Libere 6 a 10 m a frente em terreno plano" or "Sem rua livre. Use Posicionar a frente")
    end
    -- Absorb 95% of new nonfatal engine/body damage. Never resurrect or slowly auto-heal.
    local function shield(c,key)
        local getter="VEHICLE::GET_VEHICLE_"..key.."_HEALTH"
        local hp=call(getter,"h->f32",c.h)
        if type(hp)~="number" then return false end
        if c[key] and hp>0 and hp<c[key] then
            local target=hp+(c[key]-hp)*0.95
            call("VEHICLE::SET_VEHICLE_"..key.."_HEALTH","h,f32->",c.h,target)
            local actual=call(getter,"h->f32",c.h)
            if not actual or actual<=hp then c[key]=hp;return false end
            hp=actual
        end
        c[key]=hp
        return true
    end
    function api.step(t)
        if job then
            local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",job.id)
            if state~=1 or t>=job.untilTime then
                local new=job
                job=nil
                call("VISE::_CREATE_RELEASE","u32->",new.id)
                new.h=h
                if state~=2 or not mine(new) then
                    fail("Entrega falhou ("..tostring(state).."). Tente de novo");return
                end
                local tyres=pcall(host.native.call,"VEHICLE::SET_VEHICLE_TYRES_CAN_BURST","h,b->",h,false)
                local tank=pcall(host.native.call,"VEHICLE::SET_DISABLE_VEHICLE_PETROL_TANK_DAMAGE","h,b->",h,true)
                if not shield(new,"ENGINE") or not shield(new,"BODY") then
                    release(new);msg="Falha na blindagem";return
                end
                release(car)
                car=new
                car.partial=not tyres or not tank
                if car.escort then
                    car.locked=pcall(host.native.call,"VEHICLE::SET_VEHICLE_DOORS_LOCKED_FOR_ALL_PLAYERS","h,b->",car.h,true)
                    call("VEHICLE::SET_VEHICLE_MOD_KIT","h,i32->",car.h,0)
                    call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE","h,u32->",car.h,0x1A0723F2)
                end
                install(car)
                clean(car)
                car.recheck=0
                car.attempts=1
                car.inspect=t+1
                msg="Verificando blindagem"
            end
        end
        if not car or t<nextCheck then return end
        nextCheck=t+0.2
        if not mine(car) then car=nil;msg="Na garagem";return end
        local engine=shield(car,"ENGINE")
        local body=shield(car,"BODY")
        if not engine or not body then msg="Blindagem parcial" end
        if car.recheck<6 then
            clean(car)
            car.recheck+=1
        end
        if t>=car.inspect then
            car.inspect=t+1
            if car.attempts then
                local missing={}
                for _,part in ipairs(parts) do
                    if equipped(car.h,part)~=part[2] then table.insert(missing,part[3]) end
                end
                if #missing==0 then
                    msg=car.partial and "Blindagem parcial" or "Entregue: "..car.name
                    car.attempts=nil
                elseif car.attempts<3 then
                    install(car)
                    car.attempts+=1
                else
                    msg="Sem confirmar: "..table.concat(missing,", ")
                    car.attempts=nil
                end
            end
            inspectGlass(car)
            if not car.attempts then
                local old=car.tracker
                local n=clean(car)
                if n==nil then msg="Rastreador nao confirmado"
                elseif n~=0 then msg="Rastreador ativo. Nao entre!"
                elseif old~=0 or msg=="Rastreador ativo. Nao entre!" or msg=="Rastreador nao confirmado" then msg="Sem rastreador" end
            end
            if car.broken then msg="Vidro quebrado. Solicite outro" end
        end
        if car.ENGINE<=0 then release(car);car=nil;msg="Danificado. Chame de novo" end
    end
    return api
end
return M

