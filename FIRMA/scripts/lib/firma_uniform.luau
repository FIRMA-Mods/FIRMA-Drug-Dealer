-- VISE item templates from the shipped clothing samples and VDT strap kits.
local M={styles={"Camiseta","Luvas","Camiseta + luvas","Pessoal","Alca diagonal","Alcas duplas","Camiseta + diagonal","Camiseta + duplas","Luvas + diagonal"}}
local kits={{1},{2},{1,2},{},{3},{4},{1,3},{1,4},{2,3}}
function M.new(host)
    local api,cache,selected={},{},4
    if host.events then
        pcall(host.events.on,"firma_uniform_style",function(data)
            local n=tonumber(data)
            if kits[n] then selected=n end
        end)
    end
    local function call(...)
        local ok,value=pcall(host.native.call,...)
        if ok then return value end
    end
    local function release(c)
        if c then call("MISC::_RELEASE_OUTFIT_COLLECTION","u32->",c) end
    end
    local function snapshot(h)
        local c=call("MISC::_REQUEST_OUTFIT_COLLECTION","->u32")
        if type(c)~="number" or c<=0 or c>=4294967295 then return end
        if call("MISC::_COPY_PED_OUTFIT_TO_COLLECTION","h,u32->b",h,c)==true then return c end
        release(c)
    end
    local function wear(h,c)
        return call("MISC::_FORCE_APPLY_OUTFIT_FROM_COLLECTION_TO_PED","i32,u64,h,i32->b",c,"0x0",h,142)==true
    end
    local function valid(h)
        local ok,result=pcall(host.native.handle_valid,h)
        return ok and result==true
    end
    function api.forget(h)
        if cache[h] then release(cache[h].base);cache[h]=nil end
    end
    function api.apply(h,style)
        local id=style or selected
        if not kits[id] or not h or not valid(h) then return false,"Funcionario indisponivel" end
        local player=call("PLAYER::PLAYER_PED_ID","->h")
        if not player or player==h then return false,"Personagem invalido" end
        local old=cache[h]
        if (old and old.id or 4)==id then return true,M.styles[id] end
        for ped in pairs(cache) do if not valid(ped) then api.forget(ped) end end
        if id==4 then
            if not wear(h,old.base) then return false,"Falha ao restaurar roupa" end
            api.forget(h)
            return true,M.styles[id]
        end
        local base=old and old.base or snapshot(h)
        if not base then return false,"Falha ao ler roupa do NPC" end
        local work=snapshot(h)
        local function fail(reason)
            release(work)
            if not old then release(base) end
            return false,reason
        end
        if not work then return fail("Sem colecao para o traje") end
        local male=call("PED::IS_PED_MALE","h->b",h)
        local items={0x42A8120A,0x20F4D4A8,male and 0xdbf0a6d5 or 0xb01b8e71,male and 0xeaab6b3d or 0x4d577ec8}
        if old then
            for _,k in ipairs(kits[old.id]) do
                if call("MISC::_REMOVE_OUTFIT_COLLECTION_ITEM","u32,u32->b",work,items[k])~=true then
                    return fail("Volte a Pessoal antes de trocar")
                end
            end
        end
        for _,k in ipairs(kits[id]) do
            local pair=string.format("0x44e21c90%08x",items[k])
            if call("MISC::_INSERT_OUTFIT_COLLECTION_ITEM","u32,u64->b",work,pair)~=true then
                return fail("Peca recusada: "..M.styles[k==3 and 5 or k==4 and 6 or k])
            end
        end
        if not wear(h,work) then return fail("Jogo recusou o traje neste modelo") end
        release(work)
        cache[h]={id=id,base=base}
        return true,M.styles[id]
    end
    return api
end
return M
