-- Inter-property stock only. Inventory remains authoritative in firma_ops.
-- The old fleet storage is left untouched. The van now only affects capacity.
local M={}
local function name(s)
    return (s.name:gsub("^Boca d[aeo] ",""))
end
function M.new(biz,p)
    local api={}
    local function stock(k)
        for _,h in ipairs(p.homes) do
            if h[1]~=k or not h[14] or h[14]=="" then continue end
            local items,total={},0
            for i,text in ipairs(string.split(h[14],",")) do
                local qty=tonumber(text)
                if not qty or qty<0 or qty%1~=0 then return end
                items[i]=qty
                total+=qty
            end
            return total,items
        end
    end
    local function room(dst)
        local used=stock(dst.k)
        if used then return math.max(0,dst.capacity-used) end
    end
    local function available(s,dst,item)
        if not dst or dst==s or dst.losing then return nil,"Destino indisponivel" end
        if not s.open then return nil,"Abra a boca de origem" end
        if s.busy or dst.busy then return nil,"Aguarde a operacao" end
        local cap=biz.transferLimit(s)
        if cap<=0 then return nil,"Ative um motorista" end
        local free=room(dst)
        local sum,items=stock(s.k)
        if not free or not sum then return nil,"Atualizando estoque" end
        if free==0 then return nil,"Destino cheio" end
        if item~=0 then
            if not item or not p.itemName[item] then return nil,"Produto invalido" end
            sum=items[item] or 0
        end
        if sum==0 then return nil,"Sem estoque" end
        return math.min(sum,free,cap)
    end
    function api.order(s,to,index,amount)
        local dst,item,limit=biz.get(to),tonumber(index),tonumber(amount)
        local max,msg=available(s,dst,item)
        if not max then return nil,msg end
        if not limit or limit%1~=0 or limit<1 or limit>max then return nil,"Confira o limite atual" end
        return {to=to,item=item>0 and item or nil,limit=limit},limit.." un. > "..name(dst)
    end
    function api.build(s,page,to,index,add)
        if page=="move" then
            local cap=biz.transferLimit(s)
            local total=stock(s.k)
            add("Origem",name(s))
            if not s.open then add("Abrir operacao","Pausada","toggle") end
            if cap==0 then add("Motorista","Equipe","view|staff") end
            add("Disponivel",total and total.." un." or "Atualizando")
            add("Limite por envio",cap.." un.")
            local count=0
            for _,h in ipairs(p.homes) do
                local dst=biz.get(h[1])
                if not dst or dst==s or dst.losing then continue end
                count+=1
                local free=room(dst)
                add(name(dst),free==0 and "Cheio" or dst.mode,"view|cargo|"..dst.k)
            end
            if count==0 then add("Falta outra boca") end
            return "Enviar estoque",s.mode,"Escolha o destino","Enter"
        end
        local dst=biz.get(to)
        if not dst or dst==s or dst.losing then return "Destino indisponivel","","Voltar","<" end
        local item=page=="quantity" and tonumber(index) or 0
        local max,msg=available(s,dst,item)
        local free=room(dst)
        add("De",name(s))
        add("Para",name(dst))
        add("Espaco livre",free and free.." un." or "Atualizando")
        if not max then
            add(msg)
        elseif page=="cargo" then
            local _,items=stock(s.k)
            for i,n in ipairs(items) do
                if n>0 and p.itemName[i] then
                    add(p.itemName[i],n.." un.","view|quantity|"..to.."|"..i)
                end
            end
            add("Sem filtrar","Ate "..max,"view|quantity|"..to.."|0")
        else
            add("Produto",p.itemName[item] or "Sem filtrar")
            local function send(label,n)
                add(label,n.." un.","move|"..to.."|"..item.."|"..n)
            end
            send("Enviar maximo",max)
            for _,n in {1,5,10,25,50,100,250,500,1000} do
                if n<max then send("Enviar ate",n) end
            end
        end
        return page=="cargo" and "Produto" or "Limite de envio",dst.mode,"Limite atual",max and max.." un." or "-"
    end
    return api
end
return M
