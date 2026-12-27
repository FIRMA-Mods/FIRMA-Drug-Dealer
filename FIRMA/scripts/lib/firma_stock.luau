-- One live, read-only projection; never write stock or infer an empty missing feed.
local M={}
function M.new(host,p,office,corners,grams)
    local api={}
    local filter,choice=nil,nil
    local function qty(i,n)
        return p.qty and p.qty(n,p.itemName[i]) or n.." un."
    end
    local function snapshot()
        local list,index,byProduct={}, {}, {}
        local sum,partial=0,false
        for i in ipairs(p.itemName) do byProduct[i]=0 end
        local function append(id,label,raw,link,expected)
            if index[id] then return end
            local t={id=id,label=label,data={},link=link,count=0}
            index[id]=t
            table.insert(list,t)
            if type(raw)=="string" then raw=string.split(raw,",") end
            for i in ipairs(p.itemName) do
                local n=raw and tonumber(raw[i])
                if not n or n<0 or n%1~=0 then partial=true;return end
                t.data[i]=n
                t.count+=n
            end
            if expected and expected~=t.count then partial=true;return end
            t.ok=true
            sum+=t.count
            for i,n in ipairs(t.data) do byProduct[i]+=n end
        end
        append("pocket","Bolso",grams)
        for _,h in ipairs(p.homes) do
            local s=office.biz.get(h[1])
            if not s or s.losing then continue end
            append("h"..h[1],"Boca / "..h[2],h[14],"biz|"..h[1].."|view|move")
        end
        if corners.ready and not corners.ready() then partial=true end
        for _,c in ipairs(corners.list()) do
            append("c"..c.id,"Rua / "..c.name,c.stock,"corner|open|"..c.id,c.sum)
        end
        return list,index,byProduct,sum,partial
    end
    local only=false
    function api.toggle() only=not only end
    function api.reset() filter,choice=nil,nil end
    function api.back()
        if choice then choice=nil;return true end
        if filter then filter=nil;return true end
        return false
    end
    function api.build(add)
        local list,index,totals,sum,partial=snapshot()
        local function destination(t)
            if not t.link then return end
            local home=t.id:sub(1,1)=="h"
            add(home and "Enviar estoque" or "Gerir esquina","Abrir","stock|link|"..t.id)
        end
        local function location(t,i)
            if only and t.ok and (i and t.data[i] or t.count)==0 then return end
            local value="Atualizando"
            if t.ok then value=i and qty(i,t.data[i]) or t.count.." un." end
            local action=i and "link" or "place"
            add(t.label,value,(not i or t.link) and "stock|"..action.."|"..t.id or nil)
        end
        local title="Estoque consolidado"
        if not filter then
            add("Por local",#list.." locais","stock|locations")
            add("Por produto",#totals.." tipos","stock|products")
            add(partial and "Total parcial" or "Total registrado",sum.." un.")
            add("Atualizar","Consultar","stock|refresh")
            if partial then add("Aguardando dados","Parcial") end
        elseif filter=="locations" and choice then
            local t=index[choice]
            if t then
                title=t.label
                if t.ok then
                    add("Total registrado",t.count.." un.")
                    for i,n in ipairs(t.data) do
                        if n>0 then add(p.itemName[i],qty(i,n)) end
                    end
                else add("Atualizando estoque") end
                destination(t)
            else add("Local indisponivel") end
        elseif filter=="locations" then
            title="Estoque por local"
            for _,t in ipairs(list) do location(t) end
        elseif choice then
            title=p.itemName[choice]
            add(partial and "Total parcial" or "Total",qty(choice,totals[choice]))
            for _,t in ipairs(list) do location(t,choice) end
        else
            title="Estoque por produto"
            if partial then add("Totais parciais","Atualizando") end
            for i,n in ipairs(totals) do if not only or n>0 then add(p.itemName[i],qty(i,n),"stock|item|"..i) end end
        end
        if filter then add("Voltar","<","stock|back") end
        return only and title.." / Com saldo" or title
    end
    function api.act(cmd,tick)
        local a,id=cmd:match("^stock|(%a+)|?([^|]*)$")
        if a=="refresh" then
            for _,event in {"firma_home_stock_ask","firma_homes_ask","firma_vendor_ask"} do
                pcall(host.events.emit,event,"")
            end
            p.notice("Atualizacao solicitada",tick)
            return
        elseif a=="back" then api.back()
        elseif a=="locations" or a=="products" then filter,choice=a,nil
        elseif a=="item" and p.itemName[tonumber(id)] then filter,choice="products",tonumber(id)
        elseif a=="link" or a=="place" then
            local _,index=snapshot()
            local t=index[id]
            if not t then p.notice("Local indisponivel",tick);return end
            if a=="link" then return t.link end
            filter,choice="locations",id
        else return end
        return "reset"
    end
    return api
end
return M
