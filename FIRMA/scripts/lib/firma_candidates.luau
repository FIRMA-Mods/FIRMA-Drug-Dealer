-- Firma | candidate directory. No world NPC is moved, cloned, frozen or removed.
-- An invitation creates a persistent application. The employer owns payment
-- and the actual employee. The game chooses skins within a ped model.
local M = { key=0x76, distance=5, phoneSlots=3, streetSlots=5 } -- F7
local KEY="firma_candidates_v1"
-- Same male/female civilian model pools used for recurring characters in drug_orders.
local men={"13bb5f7616899f6d","2a183feb65e84a8c","6f4a92e77592f563","2d0764b63ae0cb7e","cb497456903293de","d224e0da84676162","f1b508c8730603af","f77e3d519688c722","f404154f7cfdecae","d13b84fea300d58a"}
local women={"09ba59df13c72376","9a3a5aaaee35d3e4","359c45c3dc9c9e9c","da38b803052ade88","05fe32fb3876d61d","f445696978a971d6","0fffdd3e009c810b","462ca4008ce9cb29","3def2922a3d1af6b","2eba96a1a9ca9c32"}
local maleNames={"Caio","Bruno","Davi","Joao","Pedro","Iago","Danilo","Leo","Igor","Mateus","Tiago","Raul","Ivan"}
local femaleNames={"Lara","Ana","Joana","Livia","Mila","Isis","Carol","Luma","Julia","Renata","Diana","Sofia","Sara"}
local family={"Reis","Lima","Luz","Nunes","Rocha","Cruz","Barros","Pires","Prado","Moura","Ramos","Silva","Costa","Brito","Neto","Alves","Paiva"}
local function modelHex(value)
    -- u64 in VISE is a hexadecimal string. Never round-trip it through a double.
    if type(value)~="string" then return nil end
    local s=value:lower():gsub("^0x","")
    if #s>16 or not s:match("^%x+$") or s:match("^0+$") then return nil end
    return string.rep("0",16-#s)..s
end
local function target(host)
    local native=host.native
    if not native or not native.call or not native.handle_valid then return end
    local function call(...)
        local ok,v,y,z=pcall(native.call,...)
        if ok then return v,y,z end
        return nil
    end
    local me=call("PLAYER::PLAYER_PED_ID","->h")
    if not me or not native.handle_valid(me) then return end
    local buf=buffer.create(16)
    if call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY","i32,buf,i32,b->b",0,buf,0,true)~=true then
        return nil,"Foque em um pedestre por perto e aperte F7."
    end
    local h=buffer.tostring(buf)
    if h==me or not native.handle_valid(h)
        or call("ENTITY::IS_ENTITY_A_PED","h->b",h)~=true
        or call("PED::IS_PED_HUMAN","h->b",h)~=true
        or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
        or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false
        or call("ENTITY::IS_ENTITY_DEAD","h->b",h)~=false
        or call("PED::IS_PED_ON_FOOT","h->b",h)~=true
        or call("PED::IS_PED_ON_FOOT","h->b",me)~=true
        or call("PED::IS_PED_IN_COMBAT","h,h->b",h,me)~=false then return end
    local mine=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",me)
    local theirs=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)
    if mine and mine~=0 and mine==theirs then return end
    local relation=call("PED::GET_RELATIONSHIP_BETWEEN_PEDS","h,h->i32",h,me)
    if type(relation)=="number" and relation>=0 and relation~=3 then return end
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
    local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",me,true)
    if not (x and y and z and a and b and c) then return end
    if not ((x-a)^2+(y-b)^2+(z-c)^2<=M.distance^2) then
        return nil,"Chegue mais perto. Limite de "..M.distance.." m."
    end
    local model=modelHex(call("ENTITY::GET_ENTITY_MODEL","h->u64",h))
    local male=call("PED::IS_PED_MALE","h->b",h)
    if model and type(male)=="boolean" then return h,model,male end
end
function M.new(host,refresh)
    local p={list={}}
    local serial,held=0,false
    local seen,recent={},{}
    local blockedSave=false
    local function find(id)
        for i,r in ipairs(p.list) do if r.id==id then return r,i end end
    end
    function p.find(id) return (find(id)) end
    local function append(source,model,male)
        serial+=1
        if not model then
            male=serial%2==1
            local pool=male and men or women
            model=pool[math.floor((serial-1)/2)%#pool+1]
        end
        local names=male and maleNames or femaleNames
        local alias=names[(serial-1)%#names+1].." "..family[(serial*7-1)%#family+1]
        local stat=35+(serial*29+tonumber(model:sub(-4),16))%61
        local id=(source=="Rua" and "s" or "p")..serial
        local record={id=id,name=alias,model=model,steady=stat,source=source}
        table.insert(p.list,record)
        return record
    end
    local function save()
        if not blockedSave and host.storage and host.storage.set then
            local data={tostring(serial)}
            for _,r in ipairs(p.list) do table.insert(data,table.concat({r.id,r.name,r.model,r.steady},"|")) end
            local ok,result=pcall(host.storage.set,KEY,table.concat(data,";"))
            if (not ok or result==false) and host.log then host.log("Firma: candidate storage write failed") end
        end
        if refresh then refresh() end
    end
    local function load()
        local count,street=0,0
        if host.storage and host.storage.get then
            local ok,s=pcall(host.storage.get,KEY)
            if ok and type(s)=="string" and s:match("^%d+;") then
                serial=math.min(tonumber(s:match("^%d+")),100000000)
                for item in s:gmatch(";([^;]+)") do
                    local id,name,model,steady=item:match("^([ps]%d+)|([%a ]+)|(%x+)|(%d+)$")
                    local n=id and tonumber(id:sub(2))
                    local phone=id and id:sub(1,1)=="p"
                    if id and n>0 and n<=100000000 and not find(id) and #name<=32 and #model==16 and modelHex(model)
                        and tonumber(steady)<=100 and (phone and count<M.phoneSlots or not phone and street<M.streetSlots) then
                        table.insert(p.list,{id=id,name=name,model=model,steady=tonumber(steady),source=phone and "Celular" or "Rua"})
                        serial=math.max(serial,n)
                        if phone then count+=1 else street+=1 end
                    end
                end
            elseif not ok or (s~=nil and s~="") then
                blockedSave=true
                if host.log then host.log("Firma: candidate data unreadable, using session only") end
            end
        end
        if count<M.phoneSlots then
            for _=count+1,M.phoneSlots do append("Celular") end
            save()
        end
    end
    function p.hired(id)
        local r,index=find(id)
        if not r then return false end
        table.remove(p.list,index)
        if r.source=="Celular" then append("Celular") end
        save()
        return true
    end
    p.dismiss=p.hired
    local function say(s) pcall(host.events.emit,"drug_state","M|Firma - "..s) end
    function p.step(blocked)
        if not (host.input and host.input.is_key_down) then return end
        local ok,v=pcall(host.input.is_key_down,M.key)
        local last=held
        held=ok and v==true
        if blocked or last or not held then return end
        if #p.list>=M.phoneSlots+M.streetSlots then
            say("Lista cheia. Dispense ou contrate um candidato da rua.")
            return
        end
        local success,h,model,male=pcall(target,host)
        if not success or not h then
            say(success and model or "Convite recusado. Escolha outro pedestre.")
            return
        end
        if seen[h] then say("Essa pessoa recebeu seu convite antes.");return end
        local applicant=append("Rua",model,male)
        seen[h]=true
        table.insert(recent,h)
        if #recent>64 then seen[table.remove(recent,1)]=nil end
        save()
        say(applicant.name.." aceitou o convite. Confira os candidatos no Firma.")
    end
    load()
    pcall(host.events.on,"firma_defeated",function(raw)
        if type(raw)~="string" or blockedSave or #p.list>=M.phoneSlots+M.streetSlots then return end
        local side,generation,loss=raw:match("^(%d+)|(%d+)|(%d+)$")
        if not side or not host.storage then return end
        local key="firma_defeated_"..side
        local ok,old=pcall(host.storage.get,key)
        if not ok or old==raw then return end
        local wrote,done=pcall(host.storage.set,key,raw)
        if not wrote or done==false then return end
        local applicant=append("Rua")
        applicant.steady=math.min(55,applicant.steady)
        applicant.name="Ex "..applicant.name
        save()
        say(applicant.name.." saiu da faccao derrotada. Veja os candidatos.")
    end)
    pcall(host.events.on,"firma_candidate_hired",function(id) p.hired(id) end)
    return p
end
return M

