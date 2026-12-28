-- Read-only financial projections. Product detail is the existing FIFO sales record.
local M={}
function M.new(host,biz,p,money,properties)
    local api={names=p.itemName or {}}
    local costs,estates={},{}
    local function listen(name,fn) pcall(host.events.on,name,fn) end
    listen("firma_asset_costs",function(raw)
        costs={}
        for k,i,n,c in raw:gmatch("([a-w])|(%d+)|(%d+)|(%d+)") do
            costs[k]=costs[k] or {}
            costs[k][tonumber(i)]={qty=tonumber(n),cost=tonumber(c)/100}
        end
    end)

    listen("firma_property_status",function(raw)
        local f=string.split(raw,"|")
        if not f[1]:match("^[g-w]$") then return end
        if tonumber(f[6]) then properties[f[1]:byte()-96]={price=tonumber(f[6])} end
        local status=f[2]
        estates[f[1]]=(status=="residential" or status=="active" or status=="closed" or status=="sell" or status=="confirm") and true or false
    end)
    local function stock(k)
        for _,h in ipairs(p.homes or {}) do
            if h[1]~=k or not h[14] or h[14]=="" then continue end
            local row={}
            for i,n in ipairs(string.split(h[14],",")) do row[i]=tonumber(n) end
            return row
        end
        return {}
    end
    function api.alerts()
        local list={}
        for _,s in ipairs(biz.network().sites) do
            local o=biz.empire.supply(s)
            local d=biz.get(o.dest)
            if not d or d.losing or not next(o.rules) then continue end
            local row=stock(d.k)
            for id,r in pairs(o.rules) do
                if row[id] and row[id]<r.min and api.names[id] then
                    table.insert(list,{k=d.k,name=d.name,item=api.names[id],qty=row[id],min=r.min,source=s.k,id=id})
                end
            end
        end
        table.sort(list,function(a,b) return a.source==b.source and a.id<b.id or a.source<b.source end)
        return list
    end
    local function signed(n)
        return (n<0 and "-" or "")..money(math.round(math.abs(n)))
    end
    local function result(s)
        local products=biz.empire.products(s)
        local units,basis,revenue,partial=0,0,0,false
        for _,v in pairs(products) do
            units+=v.qty;basis+=v.cost/100;revenue+=v.income
            if v.unknown>0 then partial=true end
        end
        local overhead=math.max(0,s.totalExpense-(s.investment or 0))
        return {k=s.k,name=s.name,net=math.round(s.totalIncome-overhead-basis),overhead=overhead,
            partial=partial or units~=s.totalSales,basis=basis,revenue=revenue,products=products}
    end
    function api.results()
        local list={}
        for _,s in ipairs(biz.network().sites) do table.insert(list,result(s)) end
        table.sort(list,function(a,b) return a.net==b.net and a.k<b.k or a.net>b.net end)
        return list
    end
    local function costStock()
        local byItem={}
        local partial,sum=false,0
        for _,s in ipairs(biz.network().sites) do
            local t=stock(s.k)
            for i in ipairs(api.names) do
                local x=byItem[i] or {known=0,cost=0,total=0}
                byItem[i]=x
                if t[i]==nil then partial=true;continue end
                x.total+=t[i]
                local v=costs[s.k] and costs[s.k][i]
                if v and v.qty<=t[i] then
                    x.known+=v.qty;x.cost+=v.cost;sum+=v.cost
                end
                if t[i]>0 and (not v or v.qty~=t[i]) then partial=true end
            end
        end
        return byItem,math.round(sum),partial
    end
    function api.worth()
        local r=biz.network()
        local t={cash=r.cash,street=p.balances and p.balances() or 0,debt=r.debt,assets=0,homes=0}
        local partial
        t.items,t.basis,partial=costStock()
        local seen={}
        for _,s in ipairs(r.sites) do
            local value=biz.resale(s)
            if not value then partial=true end
            t.assets+=value or 0
            seen[s.k]=true
        end
        for _,h in ipairs(p.homes or {}) do
            if h[1]<"g" and seen[h[1]] then t.homes+=tonumber(h[3]) or 0 end
        end
        for slot,v in pairs(properties) do
            local k=string.char(slot+96)
            if seen[k] or estates[k] then t.homes+=v.price
            elseif estates[k]==nil then partial=true end
        end
        return t.cash+t.street+t.assets+t.homes+t.basis-t.debt,partial,t
    end
    local historyKey="firma_shiplog_v1"
    local journal={}
    local ok,raw=pcall(function() return host.storage and host.storage.get(historyKey) end)
    local locked=not ok or raw and type(raw)~="string"
    if not locked then
        for row in (raw or ""):gmatch("[^;]+") do
            if row:match("^[a-w]|[a-w]|%d+|%d+|[AM]|") then table.insert(journal,row) else locked=true end
        end
    end
    function api.log(s,d,n,products,automatic)
        if p.chronicle then pcall(p.chronicle.ship,s,d,n,automatic) end
        if locked then return end
        local record=table.concat({s.k,d.k,s.days,s.hours,automatic and "A" or "M",products or "Lote="..n,s.name,d.name},"|")
        table.insert(journal,1,record)
        if #journal>24 then table.remove(journal) end
        local data=table.concat(journal,";")
        if host.storage then
            local saved,value=pcall(host.storage.set,historyKey,data)
            locked=not saved or value==false
        end
    end
    function api.build(s,page,id,add)
        if page=="journal" then
            local found=false
            for _,line in ipairs(journal) do
                local f=string.split(line,"|")
                if id~="all" and f[1]~=s.k and f[2]~=s.k then continue end
                found=true
                add(id=="all" and (f[7].." > "..f[8]) or (f[1]==s.k and "Para "..f[8] or "De "..f[7]),f[5]=="A" and "Auto" or "Manual")
                for name,n in f[6]:gmatch("([^=,]+)=(%d+)") do add(name,n.." un.") end
                add("Tempo da origem","D"..f[3].." + "..f[4].."h")
            end
            if not found then add("Sem transferencias") end
            if locked then add("Extrato indisponivel") end
            return "Transferencias",id=="all" and "Rede" or s.name,"Ultimos 24 envios da rede",""
        elseif page=="limits" then
            local o=biz.empire.supply(s)
            local dest=biz.get(o.dest)
            local row=dest and stock(dest.k) or {}
            local i=tonumber(id)
            if not i or not api.names[i] then
                add("Destino",dest and dest.name or "Escolha em Abastecimento")
                add("Regra",next(o.rules) and "So itens ativos" or "Todos os itens")
                for index,name in ipairs(api.names) do
                    local r=o.rules[index]
                    local v=r and r.min.." a "..r.max or "Configurar"
                    if r and row[index] and row[index]<r.min then v="Baixo / "..v end
                    add(name,v,"view|limits|"..index)
                end
                return "Limites por produto",s.name,"Limite em unidades",""
            end
            local r=o.rules[i]
            add("Reposicao seletiva",r and "Remover" or "Ativar","govern|supply|rule"..(r and "off" or "on")..i)
            add("Saldo no destino",tostring(row[i] or "--"))
            if r then
                add("Enviar abaixo de",tostring(r.min),"govern|supply|rulemin"..i)
                add("Completar ate",tostring(r.max),"govern|supply|rulemax"..i)
                add("Manter na origem",tostring(r.keep),"govern|supply|rulekeep"..i)
            end
            add("Rota",o.enabled and "Ligada" or "Desligada","view|supply")
            return api.names[i],"Unidades","Destino",dest and dest.name or "Pendente"
        elseif page=="worth" then
            local total,partial,t=api.worth()
            add("Caixa das bocas",money(t.cash))
            add("Caixa das esquinas",money(t.street))
            add("Imoveis",money(t.homes))
            add("Bens em revenda",money(t.assets))
            add("Estoque das bocas",money(t.basis),"view|average")
            add("Dividas de folha",signed(-t.debt))
            add("Saldo patrimonial",signed(total))
            return "Patrimonio",partial and "Parcial" or "Rede","Sem carteira ou estoque de rua",""
        elseif page=="average" then
            local byItem,total,partial=costStock()
            for i,v in ipairs(byItem) do
                if v.total==0 then continue end
                add(api.names[i],v.known.."/"..v.total.." un.")
                add("Custo medio",v.known>0 and string.format("$%.2f",v.cost/v.known) or "Desconhecido")
                add("Custo conhecido",signed(v.cost))
            end
            if total==0 then add("Sem custo registrado") end
            return "Custo de aquisicao",signed(total),partial and "Amostra parcial" or "Estoque das bocas",""
        elseif page=="result" and id and biz.get(id) then
            local d=biz.get(id)
            local v=result(d)
            add("Receita",money(d.totalIncome))
            add("Gastos operacionais",money(v.overhead))
            add("Custo vendido conhecido",signed(v.basis))
            add(v.partial and "Operacao parcial" or "Resultado operacional",signed(v.net))
            add("Investimentos",money(d.investment or 0))
            add("Apos investimentos",signed(v.net-(d.investment or 0)))
            if v.revenue>0 then
                local names={}
                for name in pairs(v.products) do table.insert(names,name) end
                table.sort(names)
                for _,name in ipairs(names) do
                    local product=v.products[name]
                    local share=product.income/v.revenue
                    local net=product.income-product.cost/100-v.overhead*share
                    add(name,product.unknown>0 and "Custo incompleto" or signed(net))
                end
                add("Gastos rateados","Por receita de vendas")
            end
            return d.name,"Acumulado","Produtos com rateio estimado",""
        else
            for _,v in ipairs(api.results()) do
                add(v.name,(v.partial and "Parcial " or "")..signed(v.net),"view|result|"..v.k)
            end
            return "Resultado por imovel","Acumulado","Operacao sem investimentos",""
        end
    end
    return api
end
return M
