-- Per-site settings live with the existing organization save.
local M={}
local steps={floor={0,25,50,100,250,500,1000,2500,5000},cap={25,50,100,250,500,1000},target={50,100,250,500,1000,2500,5000,10000}}
local fronts={"Loja de bairro","Lavanderia","Oficina"}
function M.blank()
    return {floor=50,cap=100,target=250,enabled=false,dest="",pause=0,front=1,rules={}}
end
function M.encode(o)
    local f={"@",o.floor,o.cap,o.target,o.enabled and 1 or 0,o.dest,o.pause,o.front}
    for i,r in pairs(o.rules or {}) do
        table.insert(f,table.concat({i,r.min,r.max,r.keep},","))
    end
    return table.concat(f,":")
end
function M.decode(text)
    local f=string.split(text,":")
    local o={floor=tonumber(f[2]),cap=tonumber(f[3]),target=tonumber(f[4]),enabled=f[5]=="1",dest=f[6],pause=tonumber(f[7]),front=tonumber(f[8])}
    o.rules={}
    for j=9,#f do
        local i,lo,hi,keep=f[j]:match("^(%d+),(%d+),(%d+),(%d+)$")
        i,lo,hi,keep=tonumber(i),tonumber(lo),tonumber(hi),tonumber(keep)
        assert(i and i>=1 and i<=255 and not o.rules[i] and table.find(steps.floor,lo) and lo>0
            and table.find(steps.target,hi) and hi>=lo and table.find(steps.floor,keep))
        o.rules[i]={min=lo,max=hi,keep=keep}
    end
    assert(#f>=8 and (f[5]=="1" or f[5]=="0") and (o.dest=="" or o.dest:match("^[a-w]$")))
    assert(o.pause and o.pause%1==0 and o.pause>=0 and o.pause<=24 and fronts[o.front])
    for k,values in pairs(steps) do assert(table.find(values,o[k])) end
    return o
end
function M.new(biz,owned,history,options,level,save)
    local api,stock,items,cursor={},{},{},{}
    function api.feed(homes)
        stock,items={},{}
        for _,h in ipairs(homes) do
            if type(h[14])~="string" or h[14]=="" then continue end
            local total,row=0,{}
            for _,v in ipairs(string.split(h[14],",")) do
                local n=tonumber(v)
                if not n or n<0 or n%1~=0 then total=nil;break end
                total+=n;table.insert(row,n)
            end
            stock[h[1]]=total;items[h[1]]=total and row
        end
    end
    function api.influence(s)
        return math.clamp(math.floor((s.rep or 0)/2)+level()*3+(s.shop==1 and 12 or 0)+(s.hq and 8 or 0)+(s.zone=="own" and 6 or 0),0,100)
    end
    function api.gross(s)
        local o=options(s)
        local bonus=o.front==2 and (s.accountant==1 and 200 or 50) or o.front==3 and (s.mechanic==1 and 350 or 100) or 0
        return 250+50*s.tier+math.floor(s.rep*2)+200*s.accountant+bonus+api.influence(s)*2+(level()==8 and 500 or 0)
    end
    function api.cancelPause(s)
        local o=options(s)
        if o.pause>0 then o.pause=0;save() end
    end
    function api.operations(s)
        local o=options(s)
        if o.pause>0 then
            if s.open then api.cancelPause(s);return false end
            o.pause-=1
            if o.pause==0 then
                if not s.losing and s.policeRaid==0 and s.zone~="war" then
                    s.open=true
                    history(s,"Reaberta apos pausa.",true,"main","Gerente","Retomada")
                else history(s,"Risco ativo. Reabra manualmente.",true,"main","Gerente","Retomada") end
            end
            save()
            return true
        end
        if not o.enabled or not s.open or not s.auto or not s.manager or s.busy or s.losing
            or s.outage>0 or s.policeRaid>0 or s.alert>0 or s.count.Motorista==0 then return false end
        local dest=biz.get(o.dest)
        if not dest or dest==s or not dest.open or dest.losing or dest.busy or dest.policeRaid>0 or dest.alert>0 then return false end
        local from,to=stock[s.k],stock[dest.k]
        if not from or not to then return false end
        if next(o.rules) then
            -- One shipment per hour. A configured route excludes unlisted products.
            local source,receiver=items[s.k],items[dest.k]
            if not source or not receiver or #source~=#receiver then return false end
            for j=1,#source do
                local i=((cursor[s.k] or 0)+j-1)%#source+1
                local r=o.rules[i]
                if not r or receiver[i]>=r.min then continue end
                local n=math.min(source[i]-r.keep,r.max-receiver[i],dest.capacity-to,o.cap,biz.transferLimit(s))
                if n<=0 then continue end
                cursor[s.k]=i
                local ok=biz.act(s.k,"move",{to=dest.k,item=i,limit=n,floor=r.keep,target=r.max,minimum=r.min,auto=true})
                if ok then stock[s.k],stock[dest.k]=nil,nil end
                return ok
            end
            return false
        end
        local amount=math.min(from-o.floor,math.min(o.target,dest.capacity)-to,o.cap,biz.transferLimit(s))
        if amount<=0 then return false end
        -- The stock owner validates limits again on receipt. Invalidate snapshots
        -- after submission so a sleep jump cannot reuse the same observation.
        local ok=biz.act(s.k,"move",{to=dest.k,limit=amount,floor=o.floor,target=o.target,auto=true})
        if ok then stock[s.k],stock[dest.k]=nil,nil end
        return ok
    end
    function api.action(s,kind,arg)
        local o=options(s)
        local old=table.clone(o)
        local msg
        if kind=="front" then
            local n=tonumber(arg)
            if not fronts[n] or s.shop~=1 or level()<n*2-1 then return false,"Fachada indisponivel" end
            o.front=n
            msg="Fachada: "..fronts[n]
        elseif type(arg)=="string" and arg:match("^rule") then
            local cmd,id=arg:match("^rule(%a+)(%d+)$")
            id=tonumber(id)
            if not id or id<1 or id>255 or not biz.finance or not biz.finance.names[id] then return false,"Item invalido" end
            local rules=table.clone(o.rules)
            local r=table.clone(rules[id] or {min=25,max=100,keep=0})
            if cmd=="off" then
                rules[id]=nil
            elseif cmd=="on" then
                rules[id]=r
            elseif rules[id] and (cmd=="min" or cmd=="keep" or cmd=="max") then
                local values=cmd=="max" and steps.target or steps.floor
                local n=table.find(values,r[cmd])
                repeat
                    n=n%#values+1
                until cmd=="keep" or cmd=="max" and values[n]>=r.min or cmd=="min" and values[n]>0 and values[n]<=r.max
                r[cmd]=values[n]
                rules[id]=r
            else return false,"Regra indisponivel" end
            o.rules=rules
            if not next(rules) then o.enabled=false end
            msg=not next(rules) and "Sem regras. Automacao pausada." or "Limites atualizados"
        elseif steps[arg] then
            local list=steps[arg]
            o[arg]=list[table.find(list,o[arg])%#list+1]
            msg=({floor="Reserva",cap="Limite",target="Meta no destino"})[arg].." "..o[arg]
        elseif arg=="enable" then
            if not o.enabled and (not biz.get(o.dest) or not s.manager or not s.auto or s.count.Motorista==0) then
                return false,"Exige destino, gerente auto e motorista"
            end
            o.enabled=not o.enabled
            msg=o.enabled and "Reposicao automatica ativa" or "Reposicao desativada"
        elseif arg=="pause6" or arg=="pause12" or arg=="pause24" then
            if not s.open or s.alert>0 or s.policeRaid>0 then return false,"Pausa indisponivel" end
            o.pause=tonumber(arg:sub(6))
            msg="Pausa de "..o.pause.." h"
        elseif type(arg)=="string" and arg:match("^dest[a-w]$") then
            local k=arg:sub(5)
            local dst=biz.get(k)
            if not dst or dst==s or dst.losing then return false,"Destino invalido" end
            local seen={[s.k]=true}
            while dst do
                if seen[dst.k] then return false,"Circuito de envios" end
                seen[dst.k]=true
                dst=biz.get(options(dst).dest)
            end
            o.dest,o.enabled=k,false
            msg="Destino alterado. Ative a reposicao."
        elseif arg=="clear" then
            o.enabled,o.dest=false,""
            msg="Destino removido"
        else return false,"Opcao invalida" end
        if not save() then
            for k,v in pairs(old) do o[k]=v end
            return false,"Falha ao salvar"
        end
        if o.pause>0 then s.open=false end
        return true,msg
    end
    function api.build(s,page,add,money,id)
        local o=options(s)
        if page=="fronts" and id=="rank" then
            local list=owned()
            local function margin(d)
                if d.totalIncome<=0 then return -math.huge end
                return (d.totalIncome-d.totalExpense)*100/d.totalIncome
            end
            table.sort(list,function(a,b)
                local x,y=margin(a),margin(b)
                if x==y then return a.k<b.k end
                return x>y
            end)
            for _,d in ipairs(list) do
                add(d.name,d.totalIncome>0 and string.format("%.1f%%",margin(d)) or "Sem receita","view|fronts|site"..d.k)
            end
            return "Margem acumulada","Rede","Inclui investimentos",""
        elseif page=="fronts" and id and id:match("^site[a-w]$") then
            local d=biz.get(id:sub(-1))
            if not d then return "Boca indisponivel","","","" end
            local function net(inc,exp)
                return (inc<exp and "-" or "")..money(math.abs(inc-exp))
            end
            add("Atividade",d.mode)
            add("Resultado hoje",net(d.income,d.expense))
            add("Resultado ontem",net(d.lastIncome,d.lastExpense))
            add("Resultado acumulado",net(d.totalIncome,d.totalExpense))
            add("Receita total",money(d.totalIncome))
            add("Despesas totais",money(d.totalExpense))
            add("Receita da fachada",money(d.shopTotal))
            add("Ultimas ocorrencias",tostring(#d.history))
            for i=1,math.min(5,#d.history) do add(d.history[i]) end
            return d.name,"Desempenho","Influencia",api.influence(d).."/100"
        end
        if page=="fronts" then
            add("Margem por boca","Comparar","view|fronts|rank")
            add("Influencia local",api.influence(s).."/100")
            if s.shop==0 then add("Adquirir loja","Empresas","view|asset|shop")
            else
                for i,name in ipairs(fronts) do
                    local min=i*2-1
                    add(name,i==o.front and "Atual" or level()<min and "Nivel "..min or "Selecionar",
                        i~=o.front and level()>=min and "govern|front|"..i or nil)
                end
                add("Lavanderia","Contador +$200")
                add("Oficina","Mecanico +$350")
                add("Previsao em 24h",money(api.gross(s)))
                add("Receita acumulada",money(s.shopTotal))
            end
            return "Fachadas","Empresa","Influencia","+$2 por ponto"
        end
        local dest=biz.get(o.dest)
        add("Reposicao automatica",o.enabled and "Ativa" or "Desligada","govern|supply|enable")
        add("Gerente",s.manager and (s.auto and "Auto" or "Manual") or "Ausente","view|leaders")
        add("Limite por envio",tostring(o.cap),"govern|supply|cap")
        add("Limites por produto",next(o.rules) and "Seletivo" or "Todos","view|limits")
        add("Transferencias","Extrato","view|journal")
        if not next(o.rules) then
            add("Reserva na origem",tostring(o.floor),"govern|supply|floor")
            add("Alvo no destino",tostring(o.target),"govern|supply|target")
        end
        add("Motorista",biz.transferLimit(s).." un.","view|staff")
        add("Margem por boca","Comparar","view|fronts|rank")
        add("Historico local","Movimentos","view|history")
        if o.pause>0 then add("Reabrir agora",o.pause.." h","toggle")
        elseif s.open then
            for _,h in {6,12,24} do add("Fechar por "..h.." h","Pausa","govern|supply|pause"..h) end
        else add("Abrir operacao","Pausada","toggle") end
        if o.dest~="" then add("Remover destino","Limpar","govern|supply|clear") end
        for _,d in ipairs(owned()) do
            if d~=s then add(d.name,d==dest and "Destino" or d.mode,d~=dest and "govern|supply|dest"..d.k or nil) end
        end
        return "Abastecimento","Por hora","Destino",dest and dest.name or "Escolha uma boca"
    end
    return api
end
return M
