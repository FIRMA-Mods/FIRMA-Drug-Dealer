-- Read-only projections of the street crew's live inventory and report.
-- All changes go through the owner's queued, location-checked commands.
local M={}
local upgrades={{"upa","Reforcar equipe",1},{"upb","Armamento",2},{"upc","Coletes",4}}
function M.new(host,p,money)
    local api,points,index={},{},{}
    local selected,page,last,ready=nil,nil,nil,false
    host.events.on("firma_vendors",function(data)
        if type(data)~="string" or data==last then return end
        local list,lookup={},{}
        for record in data:gmatch("[^;]+") do
            local a=string.split(record,"|")
            local coords=string.split(a[1],",")
            local x,y,z=tonumber(coords[1]),tonumber(coords[2]),tonumber(coords[3])
            if not x or not y or not z or #coords~=3 or #a<16 or lookup[a[1]] then continue end
            local stock={}
            for i,n in ipairs(string.split(a[13],",")) do stock[i]=math.max(0,tonumber(n) or 0) end
            local point={id=a[1],name=a[4],x=x,y=y,z=z,sum=tonumber(a[7]) or 0,cash=tonumber(a[8]) or 0,
                stock=stock,raw=a,near=a[15]=="1",up=tonumber(a[20]) or 0}
            lookup[point.id]=point
            table.insert(list,point)
        end
        points,index,last,ready=list,lookup,data,true
    end)
    local function emit(event,text)
        local ok,n=pcall(host.events.emit,event,text)
        return ok and n~=0
    end
    emit("firma_vendor_ask","")
    function api.list() return points end
    function api.ready() return ready end
    function api.reset() selected,page=nil,nil end
    function api.back()
        if page then page=nil;return true end
        if selected then selected=nil;return true end
        return false
    end
    function api.build(add)
        local c=index[selected]
        if not c then
            api.reset()
            local total,units=0,0
            for _,d in ipairs(points) do
                total+=d.cash;units+=d.sum
                add(d.name,d.near and "Aqui" or d.raw[5],"corner|open|"..d.id)
            end
            if #points==0 then add(ready and "Nenhuma esquina propria" or "Atualizando esquinas")
            else add("Caixa das esquinas",money(total));add("Estoque das esquinas",units.." un.") end
            add("Atualizar","Enter","corner|refresh")
            return "Esquinas"
        end
        local a=c.raw
        local function action(cmd) return "corner|"..cmd.."|"..c.id end
        if page=="stock" then
            if c.near then add("Abastecer aqui","Produtos",action("supply"))
            else add("Marcar no GPS",a[16].." m",action("route")) end
            for i,n in ipairs(c.stock) do
                if n>0 then
                    local name=p.itemName[i] or "Produto "..i
                    add(name,p.qty and p.qty(n,name) or n.." un.")
                end
            end
            if c.sum==0 then add("Sem estoque") end
        elseif page=="upgrades" then
            for i,u in ipairs(upgrades) do
                local has=c.up//u[3]%2==1
                local cost=tonumber(a[20+i])
                add(u[2],has and "Adquirido" or cost and money(cost) or "Indisponivel",
                    c.near and not has and cost and action(u[1]) or nil)
            end
            if not c.near then add("Comprar no local","GPS",action("route")) end
        elseif page=="report" then
            local r=string.split(a[14],",")
            for i,title in ipairs({"Vendas hoje","Receita hoje","Recolhido hoje","Vendas totais","Receita total","Total recolhido"}) do
                local v=tonumber(r[i]) or 0
                add(title,(i==1 or i==4) and tostring(v) or money(v))
            end
            add("Comissao",(a[17] or "30").."%")
        else
            add(a[2],a[5])
            add("Estoque",c.sum.." un.",action("stock"))
            add("Melhorias","Ver",action("upgrades"))
            add("Relatorio",money(c.cash),action("report"))
            if c.near then
                add("Recolher aqui",money(c.cash),c.cash>0 and action("collect") or nil)
                add("Abastecer aqui","Produtos",action("supply"))
            else
                add("Marcar no GPS",a[16].." m",action("route"))
                add("Coleta e abastecimento","No local")
            end
        end
        add("Voltar","<",action("back"))
        return c.name
    end
    function api.act(cmd,tick)
        if cmd=="corner|refresh" then emit("firma_vendor_ask","");return end
        local act,id=cmd:match("^corner|(%a+)|([^|]+)$")
        local c=index[id]
        if not c then p.notice("Esquina indisponivel",tick);api.reset();return "reset" end
        if act=="open" then selected,page=id,nil;return "reset" end
        if selected~=id then return end
        if act=="back" then api.back();return "reset" end
        if act=="stock" or act=="report" or act=="upgrades" then page=act;return "reset" end
        local label
        if act~="route" and not c.near then p.notice("Va ate a esquina",tick);return end
        if act=="collect" then
            if c.cash<=0 then return end
            label="Recolher "..money(c.cash)
        elseif act~="route" and act~="supply" then
            for i,u in ipairs(upgrades) do
                local price=tonumber(c.raw[20+i])
                if act==u[1] and price and c.up//u[3]%2==0 then label=u[2].." "..money(price) end
            end
            if not label then return end
        end
        if label and not p.confirm(cmd..label,label,tick) then return end
        if not emit("firma_vendor_cmd",act.."|"..id) then p.notice("Esquina indisponivel",tick);return end
        if act=="supply" then api.reset();return "close" end
        p.notice("Solicitacao enviada",tick)
    end
    return api
end
return M
