-- Team correspondence and thirty active-day accounts are isolated from the game ledger.
local M={}
local function clean(s)
    return (tostring(s):gsub("[;|\n\r]"," "))
end
local pages={police="Policia",security="Seguranca",finance="Financeiro",staff="Equipe local",history="Historico",stock="Estoque local",main="Administrar"}
local function name(s)
    return (s.name or s.k):gsub("^Boca d[aeo] ","")
end
function M.new(host,p,refresh,money)
    local m,letters,days={},{},{}
    local seq=0
    local function load(key)
        if not host.storage then return "" end
        local ok,v=pcall(host.storage.get,key)
        if not ok or (v~=nil and type(v)~="string") then m.error=true;return "" end
        return v or ""
    end
    local function write(key,data)
        if not host.storage or m.error then return end
        local ok,saved=pcall(host.storage.set,key,data)
        if not ok or saved==false then m.error=true end
    end
    local key="firma_letters_v1"
    for row in load(key):gmatch("[^;]+") do
        local f=string.split(row,"|")
        if #f==9 and tonumber(f[1]) and pages[f[7]] and #letters<24 then
            table.insert(letters,f)
            seq=math.max(seq,tonumber(f[1]))
        end
    end
    local function save()
        local out={}
        for _,a in ipairs(letters) do table.insert(out,table.concat(a,"|")) end
        write(key,table.concat(out,";"))
        refresh()
    end
    function m.hasLetters() return #letters>0 end
    function m.unread()
        local count=0
        for _,a in ipairs(letters) do if a[2]=="0" then count+=1 end end
        return count
    end
    local function find(id)
        for i,a in ipairs(letters) do if a[1]==id then return a,i end end
    end
    m.find=find
    function m.post(s,text,page,role,subject,author)
        local sender="Firma"
        for _,w in ipairs(s.staff) do
            if w.active and w.owed<2*w.wage then
                if w.role==(role or "Gerente") then sender=w.name;break end
                if w.role=="Gerente" then sender=w.name end
            end
        end
        sender=author or sender
        local stamp="Dia "..s.days.." + "..s.hours.." h"
        local body=clean(text)
        for _,a in ipairs(letters) do
            if a[3]==s.k and a[6]==body and a[8]==stamp and a[5]==clean(sender) then return end
        end
        seq+=1
        table.insert(letters,1,{tostring(seq),"0",s.k,clean(name(s)),clean(sender),body,page or "history",stamp,subject or pages[page] or "Aviso"})
        if #letters>24 then table.remove(letters) end
        save()
    end
    local function dayKey(k) return "firma_week_v1_"..k end
    for k in ("abcdefghijklmnopqrstuvw"):gmatch(".") do
        days[k]={}
        for line in load(dayKey(k)):gmatch("[^;]+") do
            local d,i,e,n,start=line:match("^(%d+)|(%d+)|(%d+)|(%d+)|?(%d*)$")
            if d and #days[k]<30 then table.insert(days[k],{tonumber(d),tonumber(i),tonumber(e),tonumber(n),tonumber(start)}) end
        end
    end
    function m.lost(s)
        if m.chronicle then m.chronicle.loss(s) end
        days[s.k]={}
        write(dayKey(s.k),"")
        for _,a in ipairs(letters) do if a[3]==s.k then a[3]="-" end end
        m.post(s,"A unidade foi tomada. A equipe local foi desfeita.","history",nil,"Perda")
        letters[1][3]="-"
        save()
    end
    function m.close(s)
        local list=days[s.k]
        if not list then return end
        if list[1] and list[1][1]==s.days then return end
        if list[1] and list[1][1]~=s.days-1 then table.clear(list) end
        if m.chronicle then m.chronicle.close(s) end
        local start=list[1] and (list[1][5] or list[#list][1]) or s.days
        table.insert(list,1,{s.days,s.income,s.operatingExpense or s.expense,s.sales,start})
        if #list>30 then table.remove(list) end
        local rows={}
        for _,v in ipairs(list) do table.insert(rows,table.concat(v,"|")) end
        write(dayKey(s.k),table.concat(rows,";"))
        if #list>=7 and (s.days-start+1)%7==0 then
            local net=0
            for i,r in ipairs(list) do if i>7 then break end; net+=r[2]-r[3] end
            m.post(s,"Sete dias fechados. "..(net<0 and "Prejuizo de " or "Lucro de ")..money(math.abs(net))..".","finance",nil,"Semana")
        end
        refresh()
    end
    -- Aggregate by completed active days per site, not calendar dates.
    function m.period(n)
        local result={income=0,expense=0,bySite={},bars={},closed=0}
        for _,h in ipairs(p.homes) do
            local k=h[1]
            local total,count=0,0
            for i,r in ipairs(days[k] or {}) do
                if i>n then break end
                result.income+=r[2]
                result.expense+=r[3]
                total+=r[2]-r[3]
                count+=1
                result.bars[i]=(result.bars[i] or 0)+r[2]-r[3]
            end
            result.closed=math.max(result.closed,count)
            result.bySite[k]={net=total,count=count}
        end
        return result
    end
    function m.act(id,sel)
        if id=="all" then
            for _,a in ipairs(letters) do a[2]="1" end
            save()
            return sel
        end
        local a=find(id)
        if not a then return 1 end
        a[2]="1"
        save()
        return p.detail("letter"..id,sel)
    end
    function m.back(sel)
        local id=p.view and p.view:match("^letter(%d+)$")
        if id then
            local _,i=find(id)
            p.detail("mail",sel)
            return i or 1
        end
        if p.view and p.view:match("^week[a-w]$") then
            p.detail("week",sel)
            return m.lastWeek or 1
        end
        return p.detail(nil,sel)
    end
    local function signed(n) return (n<0 and "-" or "")..money(math.abs(n)) end
    function m.build(add)
        local view=p.view or ""
        if view=="mail" then
            for _,a in ipairs(letters) do
                add((a[2]=="0" and "* " or "")..a[4],a[9],"letter|"..a[1])
            end
            if #letters==0 then add("Nenhum recado","") end
            if m.unread()>0 then add("Marcar todos lidos","Enter","letter|all") end
            if m.error then add("Falha ao salvar","Sessao") end
            add("Voltar","<","view|")
            return "Recados",m.unread().." novos","Abrir recado","Enter"
        elseif view=="week" then
            local income,expense=0,0
            for _,h in ipairs(p.homes) do
                local list=days[h[1]] or {}
                local net=0
                for i,r in ipairs(list) do if i>7 then break end; income+=r[2];expense+=r[3];net+=r[2]-r[3] end
                add(h[2]:gsub("^Boca d[aeo] ",""),#list==0 and "Sem dados" or signed(net),"view|week"..h[1])
            end
            add("Receita",money(income))
            add("Despesas",money(expense))
            add("Resultado",signed(income-expense))
            if m.error then add("Falha ao salvar","Sessao") end
            add("Voltar","<","view|")
            return "Ultimos 7 dias","Por boca","Dias ativos completos",""
        elseif view:match("^week[a-w]$") then
            local k=view:sub(-1)
            local s=p.business.get(k)
            local list=days[k] or {}
            local income,expense=0,0
            for i,r in ipairs(list) do if i>7 then break end;
                add("Dia "..r[1],signed(r[2]-r[3]))
                income+=r[2];expense+=r[3]
            end
            if #list==0 then add("Aguarde o fechamento","24 h") end
            add("Receita",money(income))
            add("Despesas",money(expense))
            add("Resultado",signed(income-expense))
            if s then add("Financeiro","Abrir","biz|"..k.."|view|finance") end
            add("Voltar","<","mailback|")
            return s and name(s) or "Indisponivel",math.min(#list,7).."/7 dias","Dias ativos completos",""
        else
            local a=find(view:sub(7))
            if a then
                add("De",a[5])
                add("Operacao",a[8])
                local text=a[6]
                while #text>29 do
                    local cut=text:sub(1,29):match("^.*() ") or 30
                    add(text:sub(1,cut-1),"")
                    text=text:sub(cut==30 and 30 or cut+1)
                end
                add(text,"")
                if a[3]~="-" and p.business.get(a[3]) then
                    add("Responder ao gerente","Decidir","biz|"..a[3].."|view|respond|"..a[1])
                    add(pages[a[7]],"Abrir","biz|"..a[3].."|view|"..a[7])
                end
            end
            add("Voltar","<","mailback|")
            return a and a[4] or "Recado expirado",a and a[9] or "","Voltar","<"
        end
    end
    return m
end
return M