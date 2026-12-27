-- Consolidated operating statement. Each page stores the running balances and
-- its last 16 entries together, so past detail pages can be read on demand.
local Ledger={}
local names={
 direct="Venda direta",corner="Esquina",home="Boca",gang="Gangue",
 bonus="Bonus",other="Outras entradas",refund="Reembolso",cut="Comissoes",
 training="Treinamento",stock="Compras",credit="Fiado pago",supply="Insumos",hire="Contratacoes",
 wage="Folha das bocas",guard="Diarias de segurancas",loss="Perdas e desvios",
 fine="Multas",tax="Taxas",legal="Advogado",pact="Acordos",tip="Informantes",
 phone="Celular",property="Imoveis",upgrade="Melhorias",
 draw="Recolhimentos",deposit="Depositos",paid="Folha paga"
}
local sales={"direct","corner","home","gang"}
local extras={"bonus","other","refund"}
local costs={"training","cut","stock","credit","supply","hire","wage","guard","loss","fine","tax","legal","pact","tip","phone"}
local investments={"property","upgrade"}
local transfers={"draw","deposit","paid"}
local categories={sales,extras,costs,investments,transfers}
local titles={"Vendas brutas","Outras entradas","Despesas","Investimentos","Movimentos internos"}
local bucket={}
for group,keys in ipairs(categories) do for _,key in ipairs(keys) do bucket[key]=group end end
local root="firma_dre_v1_"
local function date(host)
    local function part(k)
        local ok,n=pcall(host.native.call,"CLOCK::GET_CLOCK_"..k,"->i32")
        return ok and tonumber(n) or 0
    end
    if not host.native then return "--","--" end
    return string.format("%02d/%02d/%04d",part("DAY_OF_MONTH"),part("MONTH")+1,part("YEAR")),
        string.format("%02d:%02d",part("HOURS"),part("MINUTES"))
end
local function pack(t)
    local result={}
    for k,n in pairs(t) do table.insert(result,k.."="..n) end
    return table.concat(result,",")
end
local function unpackTotals(str)
    local out={}
    for k,n in str:gmatch("(%a+)=(%d+)") do out[k]=tonumber(n) end
    return out
end
local function bump(t,k,n,cut)
    t[k]=(t[k] or 0)+n
    if bucket[k]==1 then t.count=(t.count or 0)+1 end
    t.cut=(t.cut or 0)+cut
end
local function sum(t,keys)
    local n=0
    for _,k in ipairs(keys) do n+=t[k] or 0 end
    return n
end
local function clean(s)
    return (tostring(s or ""):gsub("[;|%c]"," "))
end
function Ledger.new(host,p,refresh,money,icons,units)
    local L={}
    local function get(k)
        return host.storage.get(root..k)
    end
    local function put(k,v)
        if host.storage.set(root..k,v)==false then error("write failed") end
    end
    local page,all,today,day,lines=1,{},{},nil,{}
    local function read(index)
        local raw=get(index)
        if type(raw)~="string" then return end
        local parts=string.split(raw,";")
        local header=string.split(table.remove(parts,1),"|")
        assert(#header==3 and #parts<=16)
        return parts,header
    end
    local function load()
        local pointer=get("head")
        if pointer==nil or pointer=="" then return end
        page=assert(tonumber(pointer))
        local items,header=read(page)
        assert(items and header)
        lines,day,all,today=items,header[1],unpackTotals(header[2]),unpackTotals(header[3])
    end
    local healthy=pcall(load)
    local latest={}
    pcall(host.events.on,"firma_fifo",function(s)
        local key,cost=s:match("^([^|]+)|(.+)$")
        if key then latest={key,tonumber(cost)} end
    end)
    local function margin(t,prod,gross,net,cost)
        if not cost or cost<0 or not prod or not prod:match("^[%a ]+$") then return end
        prod=prod:gsub(" ","")
        local cents=math.floor(cost*100+0.5)
        for _,key in ipairs({"All",prod}) do
            t["basis"..key]=(t["basis"..key] or 0)+cents
            t["net"..key]=(t["net"..key] or 0)+net
            t["gross"..key]=(t["gross"..key] or 0)+gross
        end
    end
    function L.record(k,n,source,detail,cut,basis)
        n,cut=tonumber(n),tonumber(cut) or 0
        if not bucket[k] or not n or n<1 or n%1~=0 or n>1e10 or cut<0 or cut>n or cut%1~=0 then return end
        if not healthy then return end
        local ok=pcall(function()
            local d,time=date(host)
            local nextAll,nextDay=table.clone(all),d==day and table.clone(today) or {}
            bump(nextAll,k,n,cut)
            bump(nextDay,k,n,cut)
            basis=tonumber(basis)
            if k=="direct" then
                if latest[1]==detail then basis=latest[2] end
                latest={}
            end
            if bucket[k]==1 then
                for item in tostring(detail):gmatch("[^,]+") do
                    local name,q,price,cost=item:match("^([^=]+)=(%d+)=?(%d*)=?([%d.]*)$")
                    local gross=tonumber(price) or n
                    for _,t in ipairs({nextAll,nextDay}) do
                        margin(t,name,gross,gross-cut,tonumber(cost) or basis)
                    end
                end
            end
            local target=page+(#lines>=16 and 1 or 0)
            local batch=target==page and table.clone(lines) or {}
            table.insert(batch,table.concat({k,n,d,time,clean(source),clean(detail),cut,basis or ""},"|"))
            put(target,d.."|"..pack(nextAll).."|"..pack(nextDay)..";"..table.concat(batch,";"))
            if page~=target or #lines==0 then put("head",tostring(target)) end
            page,all,today,day,lines=target,nextAll,nextDay,d,batch
        end)
        if not ok then healthy=false;host.log("Firma DRE: registro indisponivel") end
        if p.view and p.view:sub(1,4)=="dre|" then refresh() end
    end
    pcall(host.events.on,"firma_entry",function(raw)
        if type(raw)=="string" then L.record(table.unpack(string.split(raw,"|"))) end
    end)
    local stack={}
    function L.daily()
        if not healthy then return nil,true end
        local t=day==date(host) and today or {}
        local partial=(t.grossAll or 0)<sum(t,sales)
        if partial and not t.grossAll then return nil,true end
        local expenses=sum(t,costs)-(t.stock or 0)-(t.credit or 0)-(t.cut or 0)
        return math.floor((t.netAll or 0)-(t.basisAll or 0)/100+sum(t,extras)-expenses+0.5),partial
    end
    function L.active() return p.view and p.view:sub(1,4)=="dre|" end
    function L.back()
        local old=table.remove(stack)
        p.detail(old and old.view or nil,1)
        return old and old.sel or p.parent or 1
    end
    function L.act(cmd,sel)
        if cmd=="dre|back" then return L.back() end
        if not L.active() then stack={} end
        if cmd:sub(1,9)~="dre|page|" and not (cmd:match("^dre|summary|") and p.view and p.view:match("^dre|summary|")) then table.insert(stack,{view=p.view,sel=sel}) end
        if cmd=="dre|latest" then cmd="dre|page|"..page end
        return p.detail(cmd,sel)
    end
    function L.build(row)
        local f=string.split(p.view,"|")
        local function add(label,value,cmd)
            row(cmd and icons.cash or icons.dot,label,value or "",cmd and "dre|"..cmd or nil)
        end
        local function amount(n) return (n<0 and "-" or "")..money(math.abs(n)) end
        local title,value,hint,right="Financeiro","","Desde a atualizacao",""
        local d=date(host)
        local t=f[3]=="day" and (d==day and today or {}) or all
        if f[2]=="profit" then
            title,value="Lucro por produto",f[3]=="day" and "Hoje" or "Total"
            hint="Apenas custos conhecidos"
            local list={}
            for key in pairs(t) do
                local prod=key:match("^basis(%a+)$")
                if prod and prod~="All" then table.insert(list,prod) end
            end
            table.sort(list)
            table.insert(list,1,"All")
            for _,prod in ipairs(list) do
                local cost=(t["basis"..prod] or 0)/100
                local gross=t["gross"..prod] or 0
                local net=t["net"..prod] or 0
                add(prod=="All" and "Vendas com custo" or prod,money(gross))
                add("Custo dos lotes",money(math.floor(cost+0.5)))
                add("Lucro bruto",amount(math.floor(gross-cost+0.5)))
                add("Retorno bruto",cost>0 and math.floor(100*(gross-cost)/cost+0.5).."%" or "--")
                add("Apos comissao",amount(math.floor(net-cost+0.5)))
            end
            add("Sem custo apurado",money(sum(t,sales)-(t.grossAll or 0)))
        elseif f[2]=="page" or f[2]=="item" then
            local index=tonumber(f[3]) or page
            local ok,items=pcall(read,index)
            if index==page then items=lines;ok=true end
            if not ok or not items then
                hint="Historico indisponivel"
            elseif f[2]=="page" then
                title,value="Extrato",index.."/"..page
                hint="Mais recentes primeiro"
                if index<page then add("Mais recentes","Abrir","page|"..(index+1)) end
                for i=#items,1,-1 do
                    local r=string.split(items[i],"|")
                    local g=bucket[r[1]]
                    local sign=g==5 and "" or g>2 and "-" or "+"
                    add(r[4].." "..names[r[1]],sign..money(tonumber(r[2])),"item|"..index.."|"..i)
                end
                if index>1 then add("Mais antigos","Abrir","page|"..(index-1)) end
                if #items==0 then hint="Nenhum movimento ainda" end
            else
                local r=string.split(items[tonumber(f[4])],"|")
                title,value=names[r[1]],money(tonumber(r[2]))
                hint,right=r[3],r[4]
                add(r[5], "")
                if tonumber(r[7])>0 then
                    add("Comissao",money(tonumber(r[7])))
                    add("Liquido",money(tonumber(r[2])-tonumber(r[7])))
                end
                for item in r[6]:gmatch("[^,]+") do
                    local prod,q,price,cost=item:match("^([^=]+)=(%d+)=?(%d*)=?([%d.]*)$")
                    if prod then
                        add(prod,units.qty(tonumber(q),prod))
                        if price~="" then add("Subtotal",money(tonumber(price))) end
                        local basis=tonumber(cost) or tonumber(r[8] or "")
                        if basis then
                            add("Custo do lote",money(math.floor(basis+0.5)))
                            add("Lucro da venda",amount(math.floor((tonumber(price) or tonumber(r[2]))-tonumber(r[7])-basis+0.5)))
                        elseif bucket[r[1]]==1 then add("Custo","Desconhecido") end
                    else add(item,"") end
                end
            end
        elseif f[2]=="group" then
            local g=tonumber(f[4])
            title,value=titles[g],money(sum(t,categories[g]))
            hint=f[3]=="day" and d or "Desde a atualizacao"
            for _,k in ipairs(categories[g]) do add(names[k],money(t[k] or 0)) end
        else
            local scope=f[3]=="day" and "day" or "all"
            local gross=sum(t,sales)
            local income=gross+sum(t,extras)
            local result=income-sum(t,costs)
            local cash=result-sum(t,investments)+(t.wage or 0)-(t.paid or 0)
            title,value="Saldo operacional",amount(result)
            hint,right=scope=="day" and d or "Desde a atualizacao",(t.count or 0).." vendas"
            add("Extrato completo","Abrir","latest")
            local daily,partial=L.daily()
            add(partial and "Lucro parcial hoje" or "Lucro hoje",daily and amount(daily) or "Sem custo")
            add("Lucro por produto","Ver","profit|"..scope)
            if p.balances then
                local street,homes,gap=p.balances()
                add("Caixa das esquinas",money(street))
                add("Caixa das bocas",money(homes))
                add("Diferencas de caixa",money(gap))
            end
            add("Periodo",scope=="day" and "Hoje" or "Acumulado","summary|"..(scope=="day" and "all" or "day"))
            for g=1,4 do add(titles[g],money(sum(t,categories[g])),"group|"..scope.."|"..g) end
            add("Total de entradas",amount(income))
            add("Total de saidas",amount(income-cash))
            add("Fluxo liquido",amount(cash))
            add("Repasses e folha","Ver","group|"..scope.."|5")
            if gross>0 then add("Saldo sobre vendas",math.floor(100*result/gross+0.5).."%") end
        end
        add("Voltar","<","back")
        if not healthy then hint,right="Erro ao gravar extrato","" end
        return title,value,hint,right
    end
    return L
end
return Ledger
