-- The business layer owns only its local cash, contracts and improvements.
-- Both inventory and player funds stay with their existing script owners.
local M={}
M.settings={
    -- Chance per 24 played hours, before exposure, territory and protection.
    risk={Raro=2,Normal=6,Desligado=0},
    graceDays=5,cooldownDays=12,warningHours=24,lethalPercent=15,
    slots={a=4,b=2,c=3,d=3,e=4,f=5}, maxReforms=4,
    traitHigh=70,training=250,courageBonus=3,honestRisk=0.5,
    trust=60,history=18,transferLimit=250,
}
local reserves={1,2,3,7}
local shares={100,75,50,25,0}
local KEY="firma_business_v1"
local roles={"Vendedor","Seguranca","Gerente","Embalador","Motorista","Recrutador"}
local pay={
    Vendedor={fee=1800,wage=240},Seguranca={fee=3000,wage=350},
    Gerente={fee=6500,wage=600},Embalador={fee=1500,wage=180},
    Motorista={fee=2600,wage=280},Recrutador={fee=2200,wage=210},
}
local upgrades={"Reforma","Porta","Alarme","Cameras","Cofre","Oculto","Estante","Computador","Sofa","ArCondicionado"}
local prices={Reforma=4500,Porta=1800,Alarme=2000,Cameras=3500,Cofre=3000,Oculto=4800,Estante=1500,Computador=4200,Sofa=1200,ArCondicionado=2600}
local modes={"Mista","Vendas","Deposito","Producao","Distribuicao"}
local risks={"Raro","Normal","Desligado"}
local fields={"cash","heat","rep","income","expense","sales","totalIncome","totalExpense",
    "days","hours","alert","lastIncome","lastExpense","investment","totalSales","surge","outage"}
local employeeFields={"loyalty","wage","level","days","xp","owed"}
local function pct(n) return math.clamp(math.floor(n),0,100) end
local function cycle(list,v) return list[(table.find(list,v) or 0)%#list+1] end
local function flag(v) return v and "1" or "0" end
local function clean(s) return (tostring(s):gsub("[|\r\n]"," ")) end
-- Optional X record keeps previous careers readable without changing H or W rows.
local extension={"investigation","policeWait","policeRaid","policeReport","warehouse","shop","van","accountant","mechanic","shopTotal","seizedCash","seizedUnits"}
local offers={
    warehouse={"Galpao",18000,"+15000 de capacidade"},
    shop={"Loja do bairro",12000,"Receita por dia aberto"},
    van={"Utilitario",9500,"Dobra transferencias"},
    accountant={"Contador",2800,"Loja rende mais $200/dia"},
    mechanic={"Mecanico",2400,"Encurta pausa por reparo"},
}
-- Gross expenses stay untouched for cash-flow reports. Only identifiable
-- one-off capital and hiring costs are excluded from operating expenses.
local function operating(s)
    s.operatingExpense=math.max(0,s.expense-s.todayInvestment)
end
local function blank(k)
    local s={k=k,reserveDays=1,share=100,mode="Mista",open=false,auto=false,hq=false,staff={},upgrades={},history={}}
    for _,f in ipairs(fields) do s[f]=0 end
    for _,f in ipairs(upgrades) do s.upgrades[f]=0 end
    for _,f in ipairs(extension) do s[f]=0 end
    s.rep=45
    s.todayInvestment,s.operatingExpense=0,0
    return s
end
local function number(v)
    assert(type(v)=="string" and v:match("^%d+$") and #v<=15)
    return tonumber(v)
end
local function decode(raw,states)
    local lines=string.split(raw,"\n")
    local head=string.split(lines[1],"|")
    assert(head[1]=="1" and table.find(risks,head[2]))
    local maxId,wait,minutes=number(head[3]),number(head[4]),number(head[5])
    assert(minutes<60)
    for i=2,#lines do
        local a=string.split(lines[i],"|")
        local tag,k=a[1],a[2]
        assert(k:match("^[a-z]$"))
        local s=states[k]
        if tag=="H" then
            assert(not s and table.find(modes,a[3]) and (#a==6+#fields+#upgrades or #a==6+#fields+6))
            s=blank(k)
            states[k]=s
            s.mode,s.open,s.auto,s.hq=a[3],a[4]=="1",a[5]=="1",a[6]=="1"
            for j,f in ipairs(fields) do s[f]=number(a[6+j]) end
            for j,f in ipairs(upgrades) do s.upgrades[f]=number(a[6+#fields+j] or "0") end
        elseif tag=="X" then
            assert(s and #a==2+#extension)
            for j,f in ipairs(extension) do s[f]=number(a[j+2]) end
            assert(s.investigation<=100 and s.policeRaid<=1 and s.policeReport<=2)
            for f in pairs(offers) do assert(s[f]<=1) end
        elseif tag=="J" then
            assert(s and #a==6)
            s.counsel,s.warrants,s.interviews,s.arrests=number(a[3]),number(a[4]),number(a[5]),number(a[6])
            assert(s.counsel<=1)
        elseif tag=="T" then
            local w=s and s.staff[#s.staff]
            assert(w and #a==11 and w.id==a[3] and not w.training)
            w.training={}
            for i=1,4 do
                w.training[i]=number(a[i+3])
                assert(w.training[i]<=100)
            end
            w.questioned,w.booked,w.informed,w.raiseDue=number(a[8]),number(a[9]),number(a[10]),number(a[11])
        elseif tag=="I" then
            local w=s and s.staff[#s.staff]
            assert(w and #a==4 and w.id==a[3])
            w.cases=w.cases or {}
            table.insert(w.cases,a[4])
        elseif tag=="D" then
            local w=s and s.staff[#s.staff]
            assert(w and #a==4 and w.id==a[3] and not w.active and not w.detained)
            w.detained=number(a[4])
            assert(w.detained>=1 and w.detained<=24)
        elseif tag=="E" then
            assert(s and #a==4 and table.find(reserves,number(a[3])) and table.find(shares,number(a[4])))
            s.reserveDays,s.share=number(a[3]),number(a[4])
        elseif tag=="R" then
            -- Optional supervisor reference. Contracts, wages and appearance remain at the base.
            assert(s and not s.supervisor and #a==3 and number(a[3])>0 and number(a[3])<=maxId)
            s.supervisor=a[3]
        elseif tag=="W" then
            assert(s and pay[a[5]] and #a==7+#employeeFields and number(a[3])<=maxId)
            local w={id=a[3],name=a[4],role=a[5],model=a[6],active=a[7]=="1"}
            for j,f in ipairs(employeeFields) do w[f]=number(a[7+j]) end
            table.insert(s.staff,w)
        else
            assert(s and tag=="L" and #a==3)
            table.insert(s.history,a[3])
        end
    end
    return head[2],maxId,wait,minutes
end

function M.new(host,refresh,io)
    local cfg=M.settings
    local biz={offers=offers,roles=roles,pay=pay,upgrades=upgrades,maxReforms=cfg.maxReforms,risk="Raro"}
    local states,owned,blocked,automation={},{},{},{}
    local maxId,wait,minutes=0,0,0
    local prev,readonly=nil,false
    -- Name and model survive hiring, promotion, save reload and relocation.
    function biz.profile(w)
        local key=(w.name or "").."|"..(w.model or "")
        local n=17
        for i=1,#key do n=(n*131+key:byte(i))%2147483647 end
        local function draw()
            n=(n*48271)%2147483647
            return n%100+1
        end
        local training=w.training or {}
        local a,h,c=draw(),draw(),draw()
        local trait=w.role=="Seguranca" and c or (w.role=="Gerente" or w.role=="Motorista") and h or a
        local ability=math.floor(0.35*trait+0.25*(w.loyalty or w.steady or 50)+8*(w.level or 1))
        a,h,c=pct(a+(training[1] or 0)),pct(h+(training[2] or 0)),pct(c+(training[3] or 0))
        return {ambition=a,discipline=h,honesty=h,courage=c,competence=pct(ability+(training[4] or 0)),fast=a>=cfg.traitHigh,
            honest=h>=cfg.traitHigh,brave=c>=cfg.traitHigh}
    end
    biz.skills={"Ambicao","Disciplina","Coragem","Competencia"}
    function biz.traitValue(w,i)
        local t=biz.profile(w)
        return ({t.ambition,t.discipline,t.courage,t.competence})[i]
    end
    local function fileCase(w,s,text)
        w.cases=w.cases or {}
        table.insert(w.cases,1,clean((s.name or s.k).." / D"..s.days.." "..s.hours.."h / "..text))
        if #w.cases>6 then table.remove(w.cases) end
    end
    function biz.nextWage(w) return w.wage+math.ceil(pay[w.role].wage*0.1) end
    -- Internal reassignments keep the negotiated rate, subject to the new floor.
    function biz.roleWage(w,role)
        if w and pay[role] then return math.max(w.wage,pay[role].wage) end
    end
    biz.traits=cfg
    local function emit(event,data) pcall(host.events.emit,event,data) end
    local function say(text) emit("drug_state","M|Firma - "..text) end
    local function history(s,text,alert,page,role,subject)
        if io.mail and io.mail.chronicle then pcall(io.mail.chronicle.history,s,text,page,subject) end
        table.insert(s.history,1,clean(text))
        if #s.history>cfg.history then table.remove(s.history) end
        if alert and io.mail then pcall(io.mail.post,s,text,page,role,subject) end
        if alert then say((s.name or s.k).." - "..text) end
    end
    local function import(name)
        local ok,module=pcall(require,name)
        if ok then return module end
        return require("./"..name) -- Standalone Luau uses relative paths.
    end
    local Empire=import("firma_empire")
    local empire=Empire.new(host,biz,function()
        local list={}
        for k in pairs(owned) do
            if states[k] and not states[k].losing then table.insert(list,states[k]) end
        end
        table.sort(list,function(a,b) return a.k<b.k end)
        return list
    end,history,io.mail)
    biz.empire=empire
    if host.storage then
        local ok,raw=pcall(host.storage.get,KEY)
        if not ok then readonly=true
        elseif raw~=nil and raw~="" then
            local valid,r,id,w,m=pcall(decode,raw,states)
            if valid then biz.risk,maxId,wait,minutes=r,id,w,m
            else states={};readonly=true end
        end
    end
    -- Legacy snapshots have no expense dates. Only deduct the minimum
    -- investment that cannot possibly have been spent on earlier days.
    for _,s in pairs(states) do
        s.todayInvestment=math.clamp(s.investment-(s.totalExpense-s.expense),0,s.expense)
    end
    -- Keep visit offsets out of the legacy ledger format. The recorded sales
    -- total prevents applying a stale offset to a different save.
    local creditKey="firma_counter_v1"
    local creditCache=""
    if host.storage then
        local ok,raw=pcall(host.storage.get,creditKey)
        if ok and type(raw)=="string" then
            creditCache=raw
            -- Distinct separator keeps this section invisible to older readers.
            for k,day,total,spent,value in raw:gmatch("I([a-w]),(%d+),(%d+),(%d+),(%d+);") do
                local s=states[k]
                local amount=tonumber(value)
                if s and s.days==tonumber(day) and s.totalExpense==tonumber(total)
                    and s.expense==tonumber(spent) and amount<=math.min(s.investment,s.expense) then
                    s.todayInvestment=amount
                end
            end
            for k,total,n in raw:gmatch("([a-w]):(%d+):(%d+);") do
                local s=states[k]
                if s and s.totalSales==tonumber(total) and tonumber(n)<=s.totalSales then s.counterUnits=tonumber(n) end
            end
        end
    end
    local function saveCredits()
        if not host.storage then return end
        local parts={}
        for k,s in pairs(states) do
            if s.todayInvestment>0 then
                table.insert(parts,table.concat({"I"..k,s.days,s.totalExpense,s.expense,s.todayInvestment},",")..";")
            end
            if (s.counterUnits or 0)>0 then table.insert(parts,k..":"..s.totalSales..":"..s.counterUnits..";") end
        end
        table.sort(parts)
        local value=table.concat(parts)
        if value==creditCache then return end
        local ok,result=pcall(host.storage.set,creditKey,value)
        local read,raw=pcall(host.storage.get,creditKey)
        if ok and result~=false and read and raw==value then creditCache=value
        elseif host.log then host.log("Firma: falha ao salvar ajuste de vendas presenciais") end
    end
    for _,s in pairs(states) do s.expected=s.cash end
    local function adjust(s,n)
        s.expected=(s.expected or s.cash)+n
    end
    local function managerStatus(base,w)
        if not base.open or base.losing then return "Base fechada" end
        if not w.active then return "Em pausa" end
        if biz.recovering and biz.recovering(w) then return "Em recuperacao" end
        if w.owed>=2*w.wage then return "Sem salario" end
        if w.loyalty<cfg.trust then return "Lealdade < "..cfg.trust end
        return "Ativo"
    end
    local function resolve(id)
        if id then
            for k in pairs(owned) do
                local base=states[k]
                for _,w in ipairs(base.staff) do
                    if w.id==id and w.role=="Gerente" then return base,w,managerStatus(base,w) end
                end
            end
        end
    end
    -- Removal, death and loss of the base revoke the role. Pauses keep it for later.
    local function revoke(w)
        empire.revoke(w)
        if w.role~="Gerente" then return end
        for _,s in pairs(states) do
            if s.supervisor==w.id then
                s.supervisor=nil
                if not s.localManager then s.auto=false end
                history(s,"Sem regional: "..w.name,true,"staff","Gerente","Gerencia")
            end
        end
    end
    local ranks={"Boca improvisada","Boca estruturada","Ponto consolidado","Centro de distribuicao","Sede da faccao"}
    local function equipped(s,key)
        if s.upgrades[key]==0 then return 0 end
        if biz.equipmentInstalled then return biz.equipmentInstalled(s.k,key) and 1 or 0 end
        if key=="Cameras" and s.k=="g" then return biz.cameraInstalled and biz.cameraInstalled(s.k) and 1 or 0 end
        return 1
    end
    local inspect
    local function save()
        if readonly then return end
        -- A change in one payroll can affect several other sites immediately.
        for k in pairs(owned) do
            local s=states[k]
            local gap=s.cash-(s.expected or s.cash)
            if gap~=0 then
                s.cashGap=(s.cashGap or 0)+gap
                history(s,"Diferenca de caixa $"..gap,true)
            end
            s.expected=s.cash
            inspect(s) -- Revalidate network appointments after payroll or contract changes.
        end
        if host.storage then
            local lines={table.concat({"1",biz.risk,maxId,wait,minutes},"|")}
            for k,s in pairs(states) do
                local row={"H",k,s.mode,flag(s.open),flag(s.auto),flag(s.hq)}
                for _,f in ipairs(fields) do table.insert(row,s[f]) end
                for _,f in ipairs(upgrades) do table.insert(row,s.upgrades[f]) end
                table.insert(lines,table.concat(row,"|"))
                local ext={"X",k}
                for _,f in ipairs(extension) do table.insert(ext,s[f]) end
                table.insert(lines,table.concat(ext,"|"))
                if s.counsel or s.warrants or s.interviews or s.arrests then
                    table.insert(lines,table.concat({"J",k,s.counsel or 0,s.warrants or 0,s.interviews or 0,s.arrests or 0},"|"))
                end
                if s.reserveDays~=1 or s.share~=100 then
                    table.insert(lines,table.concat({"E",k,s.reserveDays,s.share},"|"))
                end
                if s.supervisor then table.insert(lines,"R|"..k.."|"..s.supervisor) end
                for _,w in ipairs(s.staff) do
                    local data={"W",k,w.id,clean(w.name),w.role,w.model,flag(w.active)}
                    for _,f in ipairs(employeeFields) do table.insert(data,w[f]) end
                    table.insert(lines,table.concat(data,"|"))
                    if w.training or w.questioned or w.raiseDue then
                        local t=w.training or {}
                        table.insert(lines,table.concat({"T",k,w.id,t[1] or 0,t[2] or 0,t[3] or 0,t[4] or 0,
                            w.questioned or 0,w.booked or 0,w.informed or 0,w.raiseDue or 0},"|"))
                    end
                    for _,line in ipairs(w.cases or {}) do table.insert(lines,"I|"..k.."|"..w.id.."|"..clean(line)) end
                    if w.detained then table.insert(lines,"D|"..k.."|"..w.id.."|"..w.detained) end
                end
                for _,line in ipairs(s.history) do table.insert(lines,"L|"..k.."|"..line) end
            end
            local encoded=table.concat(lines,"\n")
            local ok,result=pcall(host.storage.set,KEY,encoded)
            if ok and result~=false then
                local valid,text=pcall(host.storage.get,KEY)
                ok=valid and text==encoded
            end
            if not ok or result==false then
                readonly=true
                say("Falha ao gravar. Confira espaco do Firma.")
            end
        end
        if not readonly then
            if empire.advance() then for k in pairs(owned) do inspect(states[k]) end end
            empire.flush()
            saveCredits()
        end
        refresh()
    end
    inspect=function(s)
        operating(s)
        local k=s.k
        s.level=s.upgrades.Reforma+1
        s.slots=math.min(9,(cfg.slots[k] or 2)+s.level-1+empire.slots(s))
        s.payroll,s.debt,s.guards,s.manager=0,0,0,false
        local count={}
        local brave=0
        for _,role in ipairs(roles) do count[role]=0 end
        for _,w in ipairs(s.staff) do
            s.debt+=w.owed
            if w.active then
                s.payroll+=w.wage
                if w.owed<2*w.wage and not (biz.recovering and biz.recovering(w)) then
                    count[w.role]+=w.level
                    if w.role=="Gerente" and w.loyalty>=cfg.trust then s.manager=true end
                    if w.role=="Seguranca" then
                        s.guards+=1
                        if biz.profile(w).brave then brave+=1 end
                    end
                end
            end
        end
        s.localManager=s.manager
        local base,_,status=resolve(s.supervisor)
        s.regional=base~=nil and base~=s and status=="Ativo"
        s.manager=s.localManager or s.regional or empire.managed(s)
        s.count=count
        local u=s.upgrades
        local effects={}
        local total=0
        for _,key in ipairs(upgrades) do
            if key~="Reforma" and key~="Oculto" then
                effects[key]=equipped(s,key)
                if key~="Computador" then total+=effects[key] end
            end
        end
        s.effects=effects
        -- Keep the legacy save column. Seven active upgrades now suffice.
        s.tier=total==7 and 5 or 1+math.floor(total/2)
        s.tierName=ranks[s.tier]
        s.equipmentCount=total
        s.comfort=effects.Sofa*50+effects.ArCondicionado*50
        s.productivity=100+effects.ArCondicionado*20
        local capacity=5000+5000*effects.Estante+15000*s.warehouse
        local oldCapacity=s.capacity
        s.capacity=capacity
        s.security=pct(8+effects.Porta*14+effects.Alarme*10+effects.Cameras*12+u.Reforma*3+
            math.min(40,12*s.guards+4*count.Seguranca+cfg.courageBonus*brave)+(s.hq and 10 or 0)+empire.defense(s))
        if biz.roomEffects then
            biz.roomEffects(s)
            s.equipmentCount=math.min(7,total+(s.extraGear or 0))
            s.tier=s.equipmentCount==7 and 5 or 1+math.floor(s.equipmentCount/2)
            s.tierName=ranks[s.tier]
        end
        if oldCapacity~=s.capacity then emit("firma_capacity",k.."|"..s.capacity) end
        s.zone=io.zone and io.zone(k) or "neutral"
        local enabled=not readonly and s.open and s.manager and s.auto and (s.mode=="Mista" or s.mode=="Producao")
        local benches=s.open and s.outage==0 and (s.mode=="Producao" or s.mode=="Mista") and (s.workbench or 0) or 0
        if s.sentBenches~=benches or automation[k]==nil then
            emit("firma_benches",k.."|"..benches)
            s.sentBenches=benches
        end
        if automation[k]~=enabled then
            automation[k]=enabled
            emit("firma_biz_auto",k.."|"..flag(enabled))
        end
        return s
    end
    function biz.refreshEquipment(k)
        if owned[k] and states[k] then inspect(states[k]) end
    end
    function biz.sync(homes)
        empire.feed(homes)
        local current={}
        for _,h in ipairs(homes) do
            local k=h[1]
            if k:match("^[a-z]$") and not blocked[k] then
                current[k]=h
                local s=states[k] or blank(k)
                states[k]=s
                s.name,s.inside=biz.siteName and biz.siteName(k,h[2]) or h[2],h[6]=="1"
            end
        end
        for k in pairs(blocked) do
            local present=false
            for _,h in ipairs(homes) do if h[1]==k then present=true end end
            if not present then blocked[k]=nil end
        end
        for k in pairs(owned) do
            if not current[k] and automation[k]~=nil then
                emit("firma_benches",k.."|0")
                automation[k]=false
                emit("firma_biz_auto",k.."|0")
            end
        end
        owned=current
        emit("firma_takeover_risk",readonly and "Desligado" or biz.risk)
        -- Older saves can have simultaneous outstanding warrants. Keep one,
        -- retaining the investigation at the other properties.
        local first
        for k in pairs(owned) do
            if states[k].policeRaid==1 and (not first or k<first) then first=k end
        end
        for k in pairs(owned) do
            local s=states[k]
            if k~=first and s.policeRaid==1 then s.policeRaid,s.investigation=0,99 end
        end
        for k in pairs(owned) do inspect(states[k]) end
        if not readonly and empire.advance() then
            for k in pairs(owned) do inspect(states[k]) end
            empire.flush()
        end
    end
    function biz.regionalRoster()
        local homes,managers={},{}
        for k in pairs(owned) do
            local base=states[k]
            table.insert(homes,base)
            for _,w in ipairs(base.staff) do
                if w.role=="Gerente" then
                    table.insert(managers,{id=w.id,name=w.name,base=k,status=managerStatus(base,w)})
                end
            end
        end
        table.sort(homes,function(a,b) return a.k<b.k end)
        table.sort(managers,function(a,b) return tonumber(a.id)<tonumber(b.id) end)
        return homes,managers,cfg.trust
    end
    function biz.get(k) return owned[k] and states[k] or nil end
    function biz.cost(k,key)
        local s=biz.get(k)
        if not s or key=="Computador" or not prices[key] then return nil end
        local n=s.upgrades[key]
        if n>=(key=="Reforma" and cfg.maxReforms or 1) then return nil end
        return prices[key]*(n+1)
    end
    function biz.fee(k,role)
        local s=biz.get(k)
        if not s or not pay[role] then return nil end
        return math.floor(pay[role].fee*(s.count.Recrutador>0 and 0.8 or 1))
    end
    local function entry(s,kind,amount,detail)
        if io.entry and amount>0 then pcall(io.entry,kind,amount,s.name or s.k,detail) end
    end
    local function expense(s,n,kind,detail)
        entry(s,kind,n,detail)
        s.expense+=n
        s.totalExpense+=n
        if kind=="hire" or kind=="property" or kind=="upgrade" then
            s.investment+=n
            s.todayInvestment+=n
        end
        operating(s)
    end
    local function settle(s)
        for _,w in ipairs(s.staff) do
            local due=math.min(s.cash,w.owed)
            w.owed-=due
            adjust(s,-due);s.cash-=due
            entry(s,"paid",due,w.name)
        end
    end
    local function commit(s,msg)
        if msg then history(s,msg) end
        inspect(s)
        save()
        return true,msg or "Atualizado"
    end
    -- Check space before asking the external wallet to make an irreversible payment.
    local function roomForPurchase()
        local db=host.storage
        if not db or not db.remove then return true end
        local key="firma_payment_probe_v1"
        local pad=string.rep("0",4096)
        local ok,status=pcall(db.set,key,pad)
        if not ok or status==false then return false end
        local got,text=pcall(db.get,key)
        local cleared,removed=pcall(db.remove,key)
        return got and text==pad and cleared and removed~=false
    end
    function biz.roomTrade(s,amount,detail,kind)
        if readonly or not s or biz.get(s.k)~=s or s.busy or s.losing or type(amount)~="number"
            or amount%1~=0 or s.cash<amount or not roomForPurchase() then return false end
        local before=table.clone(s)
        before.history=table.clone(s.history)
        adjust(s,-amount)
        s.cash-=amount
        if amount>0 then
            s.expense+=amount;s.totalExpense+=amount
            if not kind or kind=="upgrade" then
                s.investment+=amount;s.todayInvestment+=amount
            end
            operating(s)
        elseif amount<0 then
            s.income-=amount;s.totalIncome-=amount
        end
        history(s,detail or "Mobiliario")
        save()
        if readonly then
            for _,key in {"cash","expected","cashGap","investment","todayInvestment","operatingExpense","expense","totalExpense","income","totalIncome","history"} do
                s[key]=before[key]
            end
            return false,"Falha ao registrar. Caixa preservado."
        end
        entry(s,kind or (amount>0 and "upgrade" or "other"),math.abs(amount),detail)
        return true
    end
    -- Reuse the ordinary cash withdrawal path. Asset removal and the cash
    -- credit are one business snapshot; undo the furniture on a failed save.
    function biz.resale(s)
        local furniture=0
        if biz.furnitureValue then
            furniture=biz.furnitureValue(s.k)
            if not furniture then return nil end
        end
        local gross=0
        for key,n in pairs(s.upgrades) do gross+=prices[key]*n*(n+1)/2 end
        for _,key in {"warehouse","shop","van"} do gross+=offers[key][2]*s[key] end
        return math.floor(gross/2)+furniture,furniture
    end
    function biz.retire(k,dryRun)
        local s=biz.get(k)
        if readonly or not s or k<"g" or s.losing or s.busy or s.policeRaid>0 or s.alert>0 then
            return false,"Operacao indisponivel"
        end
        if s.open then return false,"Suspenda a operacao primeiro" end
        if s.debt>0 then return false,"Quite as diarias atrasadas" end
        if #s.staff>0 then return false,"Transfira ou dispense a equipe" end
        local raw=owned[k][14]
        if not raw or raw=="" then return false,"Aguardando estoque" end
        local row=string.split(raw,",")
        if biz.finance and #row~=#biz.finance.names then return false,"Estoque incompleto" end
        for _,n in ipairs(row) do if tonumber(n)~=0 then return false,"Retire o estoque primeiro" end end
        local amount,furniture=biz.resale(s)
        if not amount then return false,"Mobiliario indisponivel" end
        if dryRun then return true,"Liquidacao",amount+s.cash end
        if amount==0 then
            if s.cash>0 then return false,"Saque o saldo em Financeiro no local",s.cash end
            return true,"Sem pendencias",0
        end
        if not roomForPurchase() then return false,"Sem espaco para gravar" end
        local rollback
        if biz.liquidateFurniture then
            local value,undo=biz.liquidateFurniture(k)
            if value~=furniture then
                if undo then undo() end
                return false,"Mobiliario ocupado"
            end
            rollback=undo
        elseif furniture>0 then return false,"Mobiliario indisponivel" end
        local old=table.clone(s)
        s.upgrades=table.clone(s.upgrades)
        for key in pairs(s.upgrades) do s.upgrades[key]=0 end
        s.warehouse,s.shop,s.van,s.accountant,s.mechanic=0,0,0,0,0
        local success=biz.roomTrade(s,-amount,"Liquidacao dos bens")
        if not success then
            for key,v in pairs(old) do s[key]=v end
            if rollback and not rollback() then return false,"Falha ao recuperar mobiliario" end
            return false,"Falha ao registrar liquidacao"
        end
        return false,"Bens liquidados. Saque em Financeiro no local.",s.cash
    end
    local function charge(s,amount,apply)
        if not roomForPurchase() then
            if s.pendingHire or biz.pending then s.pendingHire,biz.pending=nil,nil end
            return false,"Sem espaco para salvar. Nada cobrado."
        end
        if s.busy then return false,"Aguarde o pagamento" end
        local token={}
        s.busy=token
        local accepted=true
        local function done(ok)
            if s.busy~=token then return end
            s.busy=nil
            if s.pendingHire then s.pendingHire,biz.pending=nil,nil end
            if ok and states[s.k]==s then
                apply()
                inspect(s)
                save()
            else
                accepted=false
                say("Pagamento recusado")
                refresh()
            end
        end
        local ok,res=pcall(io.charge,amount,done)
        if not ok or res==false then done(false) end
        return accepted,not accepted and "Pagamento recusado" or s.busy and "Confirme o pagamento" or "Pago"
    end
    local function collect(s,amount)
        if amount<1 then return false,"Caixa vazio" end
        if s.busy then return false,"Pagamento pendente" end
        local token={}
        s.busy=token
        adjust(s,-amount);s.cash-=amount
        local accepted=true
        local function done(ok)
            if s.busy~=token then return end
            s.busy=nil
            if ok then entry(s,"draw",amount);history(s,"Retirada $"..amount)
            else
                accepted=false
                adjust(s,amount);s.cash+=amount
                say("Retirada recusada")
            end
            save()
        end
        local ok,res=pcall(io.payout,amount,done)
        if not ok or res==false then done(false) end
        return accepted,not accepted and "Falha na retirada" or s.busy and "Retirada em curso" or "Retirado $"..amount
    end
    function biz.transferLimit(s)
        return cfg.transferLimit*s.count.Motorista*(1+s.van)*(s.mode=="Distribuicao" and 2 or 1)
    end
    local function move(s,arg)
        local to,limit,item=arg,biz.transferLimit(s),nil
        if type(arg)=="table" then
            to,item=arg.to,arg.item
            if item~=nil and (type(item)~="number" or item%1~=0 or item<1 or item>255) then
                return false,"Produto invalido"
            end
            local n=arg.limit
            if n~=nil then
                if type(n)~="number" or n%1~=0 or n<1 or n>100000000 then return false,"Quantidade invalida" end
                limit=math.min(n,limit)
            end
        end
        if type(to)~="string" then return false,"Destino invalido" end
        local dst=biz.get(to)
        if not dst or dst==s or dst.losing then return false,"Destino invalido" end
        if not s.open or s.count.Motorista<1 then return false,"Ative um motorista" end
        if not io.transfer or dst.busy then return false,"Destino indisponivel" end
        local token={}
        s.busy,dst.busy=token,token
        local moved
        local function done(qty,products)
            if s.busy~=token or dst.busy~=token then return end
            moved=tonumber(qty) or 0
            s.busy,dst.busy=nil,nil
            if (tonumber(qty) or 0)>0 then
                if biz.finance then biz.finance.log(s,dst,moved,products,type(arg)=="table" and arg.auto) end
                history(s,"Enviado: "..qty.." un. para "..(dst.name or to),true,"stock","Motorista","Transferencia")
                history(dst,"Recebido: "..qty.." un. de "..(s.name or s.k))
                save()
            else say("Sem estoque transferivel") end
        end
        local bounds=type(arg)=="table" and arg or {}
        local ok,res=pcall(io.transfer,s.k,to,limit,done,item,bounds.floor,bounds.target,bounds.minimum)
        if not ok or res==false then done(0) end
        if moved then
            if moved<=0 then return false,"Sem estoque transferivel" end
            return true,"Enviado: "..moved.." un."
        end
        return true,"Transferencia solicitada"
    end
    local function hire(s,arg)
        if #s.staff>=s.slots then return false,"Reforme para abrir vagas" end
        if type(arg)~="table" then return false,"Escolha a funcao" end
        local c,role=arg.candidate,arg.role
        local fee=biz.fee(s.k,role)
        if not fee or not c or type(c.id)~="string" or not c.id:match("^[ps]%d+$") then return false,"Candidato invalido" end
        if biz.pending then return false,"Admissao em andamento" end
        local name,model,id=clean(c.name),clean(c.model or ""),c.id
        local loyalty=pct((tonumber(c.steady) or 50)+(s.count.Recrutador>0 and 8 or 0))
        biz.pending=id
        local ok,msg=charge(s,fee,function()
            maxId+=1
            table.insert(s.staff,{id=tostring(maxId),name=name,model=model,role=role,
                loyalty=loyalty,level=1,active=true,wage=pay[role].wage,days=0,xp=0,owed=0})
            expense(s,fee,"hire",name)
            history(s,"Admissao "..name.." $"..fee)
            emit("firma_candidate_hired",id)
            biz.pending=nil
        end)
        if not s.busy then biz.pending=nil else s.pendingHire=id end
        return ok,msg
    end
    function biz.reserve(s)
        return s.payroll*s.reserveDays+s.debt
    end
    function biz.available(s)
        return s.cash-biz.reserve(s)
    end
    function biz.payout(s)
        if not s.manager or not s.auto or not s.open or s.alert>0 or s.losing then return 0 end
        return math.floor(math.max(0,biz.available(s))*s.share/100)
    end
    -- Holdings only. Deposits and withdrawals never change operating results.
    function biz.network()
        local metrics={"cash","income","expense","lastIncome","lastExpense","totalIncome","totalExpense",
            "debt","payroll","investment","totalSales","todayInvestment","operatingExpense"}
        local r={homes=0,open=0,shortfall=0,surplus=0,payout=0,sites={}}
        for _,key in ipairs(metrics) do r[key]=0 end
        for k in ("abcdefghijklmnopqrstuvw"):gmatch(".") do
            local s=biz.get(k)
            if s and not s.losing then
                operating(s)
                table.insert(r.sites,s)
                r.homes+=1
                if s.open then r.open+=1 end
                for _,key in ipairs(metrics) do r[key]+=s[key] end
                local amount=biz.available(s)
                r.shortfall+=math.max(0,-amount)
                r.surplus+=math.max(0,amount)
                r.payout+=biz.payout(s)
            end
        end
        return r
    end
    function biz.act(k,action,arg)
        if readonly then return false,"Dados protegidos" end
        local s=biz.get(k)
        if not s or s.losing then return false,"Imovel indisponivel" end
        if s.busy then return false,"Aguarde a operacao" end
        if action=="lawyer" then
            if s.counsel==1 then return false,"Advogado ja contratado" end
            return charge(s,1500,function()
                s.counsel=1
                expense(s,1500,"legal","Advogado da equipe")
                for _,w in ipairs(s.staff) do
                    if w.detained then w.detained=math.min(6,w.detained) end
                end
                history(s,"Advogado contratado por $1500")
            end)
        end
        if action=="govern" then
            if type(arg)~="table" then return false,"Comando invalido" end
            local ok,msg=empire.action(s,arg.kind,arg.value,arg.id)
            if not ok then return false,msg end
            for j in pairs(owned) do inspect(states[j]) end
            return commit(s,msg)
        elseif action=="enterprise" then
            local offer=offers[arg]
            if not offer or s[arg]~=0 then return false,"Ja adquirido" end
            if arg=="accountant" and s.shop==0 then return false,"Compre a loja primeiro" end
            if arg=="mechanic" and s.van==0 then return false,"Compre o utilitario primeiro" end
            local contract=arg=="accountant" or arg=="mechanic"
            return charge(s,offer[2],function()
                s[arg]=1
                expense(s,offer[2],contract and "hire" or arg=="van" and "upgrade" or "property",offer[1])
                history(s,offer[1].." -$"..offer[2],true,"history",nil,"Empresa")
            end)
        elseif action=="hire" then return hire(s,arg)
        elseif action=="reserve" then
            s.reserveDays=cycle(reserves,s.reserveDays)
            return commit(s,"Reserva: "..s.reserveDays.." diaria(s)")
        elseif action=="share" then
            s.share=cycle(shares,s.share)
            return commit(s,"Repasse: "..s.share.."% da sobra")
        elseif action=="surplus" then
            if not s.inside then return false,"Entre no imovel" end
            local n=biz.available(s)
            if n<=0 then return false,"Sem excedente" end
            if n~=tonumber(arg) then return false,"Saldo mudou. Confira" end
            return collect(s,n)
        elseif action=="collect" then
            if not s.inside then return false,"Entre no imovel" end
            if arg~=nil and arg~="" and tonumber(arg)~=s.cash then return false,"Saldo mudou. Confira" end
            return collect(s,s.cash)
        elseif action=="deposit" or action=="cover" then
            if not s.inside then return false,"Entre no imovel" end
            local n=tonumber(arg)
            if action=="cover" and n~=-biz.available(s) then return false,"Saldo mudou. Confira" end
            if not n or n%1~=0 or n<1 or n>10000000 then return false,"Valor invalido" end
            return charge(s,n,function()
                adjust(s,n);s.cash+=n
                settle(s)
                entry(s,"deposit",n)
                history(s,"Deposito $"..n)
            end)
        elseif action=="move" then return move(s,arg)
        elseif action=="toggle" then
            empire.cancelPause(s)
            s.open=not s.open
            if not s.open then s.alert=0 end
            return commit(s,s.open and "Operacao aberta" or "Operacao suspensa")
        elseif action=="hq" then
            for key,v in pairs(states) do
                if key~=k and v.hq then v.hq=false;inspect(v) end
            end
            s.hq=true
            return commit(s,"Sede definida")
        elseif action=="supervise" then
            if arg==false then
                if not s.supervisor then return false,"Sem gerente regional" end
                s.supervisor=nil
                if not s.localManager then s.auto=false end
                return commit(s,"Regional removido")
            end
            local base,w,status=resolve(arg)
            if not base then return false,"Gerente indisponivel" end
            if s==base then return false,"Gerente ja trabalha aqui" end
            if status~="Ativo" then return false,status end
            if s.supervisor and s.supervisor~=arg then return false,"Remova o regional atual" end
            if s.supervisor==arg then return false,"Ja supervisionada" end
            s.supervisor=arg
            s.auto=true
            history(base,"Supervisiona "..s.name)
            return commit(s,"Regional: "..w.name)
        elseif action=="auto" then
            if not s.auto and not s.manager then return false,"Gerente com 60 de lealdade" end
            s.auto=not s.auto
            return commit(s,s.auto and "Gestao automatica" or "Gestao manual")
        elseif action=="mode" then
            if arg==nil or arg=="" then s.mode=cycle(modes,s.mode)
            elseif table.find(modes,arg) then s.mode=arg
            else return false,"Perfil invalido" end
            return commit(s,"Perfil: "..s.mode)
        elseif action=="risk" then
            biz.risk=cycle(risks,biz.risk)
            emit("firma_takeover_risk",biz.risk)
            if biz.risk=="Desligado" then
                for _,v in pairs(states) do v.alert=0 end
            end
            return commit(s,"Risco geral: "..biz.risk)
        elseif action=="upgrade" then
            local price=biz.cost(k,arg)
            if not price then return false,"Melhoria indisponivel" end
            return charge(s,price,function()
                s.upgrades[arg]+=1
                expense(s,price,"upgrade",arg)
                history(s,arg.." $"..price)
            end)
        end
        for i,w in ipairs(s.staff) do
            if w.id~=(type(arg)=="table" and arg.id or tostring(arg)) then continue end
            if w.detained then return false,"Detido por mais "..w.detained.."h" end
            if action=="pause" then
                w.active=not w.active
                return commit(s,w.name..(w.active and " ativo" or " em pausa"))
            elseif action=="train" then
                local skill=type(arg)=="table" and tonumber(arg.skill)
                if not skill or not biz.skills[skill] then return false,"Treino invalido" end
                local value=biz.traitValue(w,skill)
                if value>=100 then return false,"Nivel maximo" end
                if w.owed>0 or s.cash<cfg.training or biz.recovering and biz.recovering(w) then return false,"Verifique caixa, salario e saude" end
                local old=w.training
                w.training=table.clone(old or {})
                w.training[skill]=math.min(100,(w.training[skill] or 0)+math.min(10,100-value))
                local msg=w.name.." / "..biz.skills[skill].." "..biz.traitValue(w,skill).."/100"
                if not biz.roomTrade(s,cfg.training,"Treino "..msg,"training") then
                    w.training=old;return false,"Falha ao registrar treino"
                end
                return true,msg
            elseif action=="raise" then
                w.raiseDue=nil
                w.wage=biz.nextWage(w)
                w.loyalty=pct(w.loyalty+8)
                return commit(s,"Diaria $"..w.wage)
            elseif action=="promote" or action=="role" then
                local role=action=="promote" and "Gerente" or type(arg)=="table" and arg.role
                local wage=biz.roleWage(w,role)
                if not wage then return false,"Funcao invalida" end
                if role==w.role then return false,"Ja exerce esta funcao" end
                if role=="Gerente" and (w.loyalty<cfg.trust or w.level<2) then
                    return false,"Exige nv. 2 e lealdade "..cfg.trust
                end
                if w.owed>0 then return false,"Quite os salarios" end
                if type(arg)=="table" and arg.wage~=nil and tonumber(arg.wage)~=wage then
                    return false,"Diaria mudou. Confira"
                end
                revoke(w)
                w.role,w.wage,w.raiseDue=role,wage,nil
                return commit(s,w.name.." virou "..role.." ($"..wage.."/dia)")
            elseif action=="fire" then
                if w.owed>0 then return false,"Quite os salarios" end
                table.remove(s.staff,i)
                revoke(w)
                return commit(s,"Dispensa: "..w.name)
            elseif action=="transfer" and type(arg)=="table" then
                local dst=biz.get(arg.to)
                if not dst or dst==s or dst.busy or dst.losing then return false,"Destino indisponivel" end
                if #dst.staff>=dst.slots then return false,"Destino sem vagas" end
                if w.owed>0 then return false,"Quite os salarios" end
                table.remove(s.staff,i)
                table.insert(dst.staff,w)
                if dst.supervisor==w.id then dst.supervisor=nil end
                inspect(dst)
                history(dst,"Chegou "..w.name)
                return commit(s,"Transferido "..w.name)
            end
        end
        return false,"Acao indisponivel"
    end
    local function chance(n)
        return n>0 and (io.random or math.random)(1,10000)<=n*100
    end
    local captured=""
    host.events.on("firma_taken_sites",function(ids)
        if type(ids)=="string" and ids:match("^[a-w]*$") then captured=ids end
    end)
    local function rival(s)
        if s.zone=="war" then return 1.8 end
        if s.zone=="rival" then return 1.4 end
        if s.zone=="own" then return 0.55 end
        return 1
    end
    local function resolveDefense(s,early)
        if not biz.police or not biz.police.defended or not biz.police.defended(s,early) then return false end
        s.alert=0
        history(s,"Invasao repelida pela defesa local.",true,"security","Seguranca","Defesa")
        return true
    end
    local function incident(s)
        if resolveDefense(s,false) then return end
        local loss=math.floor(s.cash*(s.effects.Cofre>0 and 0.03 or 0.15))
        adjust(s,-loss);s.cash-=loss
        expense(s,loss,"loss")
        local present={}
        for i,w in ipairs(s.staff) do if w.active then table.insert(present,i) end end
        if #present>0 and chance(cfg.lethalPercent*(1-s.security/120)) then
            local index=present[(io.random or math.random)(1,#present)]
            local w=table.remove(s.staff,index)
            revoke(w)
            history(s,"Morte: "..w.name,true,"staff","Gerente","Baixa")
            inspect(s)
        elseif #present>0 and biz.wound and chance(35*(1-s.security/120)) then
            biz.wound(s,s.staff[present[(io.random or math.random)(1,#present)]],history)
            inspect(s)
        end
        if s.security>=85 or s.inside or not chance((100-s.security)*0.45*rival(s)) then
            history(s,"Defesa: perdeu $"..loss,true,"security","Seguranca","Defesa")
            return
        end
        -- Only drug_trap can revoke ownership. Never destroy the ledger on request.
        s.losing=true
        s.open=false
        inspect(s)
        history(s,"Invasao: perdeu $"..loss,true,"security","Seguranca","Invasao")
        emit("firma_home_loss",s.k)
        s.losing=nil
    end
    -- The inventory snapshot belongs to the phone. Missing data isn't an empty store.
    local function inventoryNotice(s)
        local row=owned[s.k]
        if not s.manager or not row or type(row[14])~="string" or row[14]=="" then return end
        local total=0
        for _,v in ipairs(string.split(row[14],",")) do
            local n=tonumber(v)
            if not n or n<0 then return end
            total+=n
        end
        local message
        if total==0 and (s.mode=="Mista" or s.mode=="Vendas") and s.count.Vendedor>0 then
            message="Estoque vazio. Envie produtos de outra unidade."
        elseif total>=0.9*s.capacity and s.mode~="Vendas" then
            message="Estoque em "..total.."/"..s.capacity..". Confira os destinos."
        end
        if message then
            local _,manager=resolve(s.supervisor)
            history(s,message)
            if io.mail then
                pcall(io.mail.post,s,message,"stock","Gerente","Estoque",s.regional and not s.localManager and manager and manager.name or nil)
            end
            say((s.name or s.k).." - "..message)
        end
    end
    local function daily(s)
        s.days+=1
        empire.daily(s)
        inventoryNotice(s)
        if s.shop==1 and s.outage==0 then
            local gross=empire.gross(s)
            adjust(s,gross)
            s.cash+=gross
            s.shopTotal+=gross
            s.income+=gross
            s.totalIncome+=gross
            entry(s,"other",gross,"Loja do bairro")
            history(s,"Loja +$"..gross)
        end
        for _,w in ipairs(s.staff) do
            if not w.active then continue end
            w.owed+=w.wage
            expense(s,w.wage,"wage",w.name)
            w.days+=1
            w.xp+=biz.profile(w).fast and 25 or 20
            w.level=math.min(5,1+math.floor(w.xp/100))
        end
        settle(s)
        inspect(s)
        for _,w in ipairs(s.staff) do
            if not w.active then continue end
            local previous=w.loyalty
            local change=w.owed>0 and -12 or w.wage>pay[w.role].wage and 5 or 3
            if w.owed==0 then change+=s.effects.Sofa*2 end
            w.loyalty=pct(previous+change)
            if biz.staffDay then biz.staffDay(s,w,history) end
            if not w.active then continue end
            if io.mail and previous>=40 and w.loyalty<40 and w.owed>0 then
                pcall(io.mail.post,s,"Meu pagamento esta atrasado. Ainda faltam $"..w.owed..". Quando vai acertar?","finance",nil,"Pagamento",w.name)
            elseif io.mail and w.level==2 and w.xp-(biz.profile(w).fast and 25 or 20)<100 and w.role~="Gerente" and w.loyalty>=cfg.trust and w.owed==0 then
                pcall(io.mail.post,s,"Cheguei ao nivel 2. Se precisar de gerente, pode contar comigo.","staff",nil,"Promocao",w.name)
            end
            if (w.raiseDue or 0)==0 and w.owed==0 and w.days>0 and w.days%(biz.profile(w).fast and 7 or 10)==0 and w.level>=2
                and w.wage<math.floor(pay[w.role].wage*(1+0.10*(w.level-1))) then
                w.raiseDue=biz.nextWage(w)
                if io.mail then pcall(io.mail.post,s,"Estou no nivel "..w.level..". Podemos rever minha diaria para $"..biz.nextWage(w).."?","staff",nil,"Aumento",w.name) end
            end
            if w.loyalty<40 and s.cash>0 and chance((40-w.loyalty)*(1-s.security/150)*(biz.profile(w).honest and cfg.honestRisk or 1)) then
                local stolen=math.ceil(s.cash*(s.effects.Cofre>0 and 0.02 or 0.1))
                adjust(s,-stolen);s.cash-=stolen
                expense(s,stolen,"loss")
                w.active=false
                history(s,w.name.." desviou $"..stolen,true,"staff","Gerente","Desvio")
            end
        end
        inspect(s)
        if s.debt>0 then history(s,"Salarios em atraso $"..s.debt,true,"finance","Gerente","Salarios") end
        s.rep=pct(s.rep+(s.debt>0 and -5 or s.sales>0 and 2 or 0))
        if s.sales>0 and s.debt==0 and chance(12) then
            s.surge=13
            history(s,"Demanda alta por "..s.surge.."h",true,"stock","Vendedor","Demanda")
        elseif s.sales>0 and chance(5) then
            s.outage=s.generator and 1 or s.mechanic==1 and 2 or 5
            history(s,"Reparo: vendas paradas "..s.outage.."h",true,"history","Gerente","Reparo")
        elseif s.count.Recrutador>0 and #s.staff<s.slots and chance(10) then
            history(s,"Recrutador indica candidatos",true,"staff","Recrutador","Contratacao")
        end
        s.heat=pct(s.heat-8-s.upgrades.Oculto*4)
        operating(s)
        history(s,"Dia "..s.days.." operacional $"..(s.income-s.operatingExpense))
        if io.mail then pcall(io.mail.close,s) end
        s.lastIncome,s.lastExpense=s.income,s.expense
        s.income,s.expense,s.sales=0,0,0
        s.todayInvestment,s.operatingExpense=0,0
        if s.policeRaid==0 and s.days>=cfg.graceDays and wait==0 and s.alert==0 and not s.inside then
            local chancePerDay=cfg.risk[biz.risk]*rival(s)*(1+s.heat/150)*(1-s.security/130)
            local revenge=captured:find(s.k,1,true)~=nil
            if chance(chancePerDay*(revenge and 1.75 or 1)) then
                s.alert=cfg.warningHours+12*s.effects.Alarme
                wait=24*cfg.cooldownDays
                history(s,(revenge and "Retomada rival em " or "Invasao em ")..s.alert.."h. Reforce ou feche!",true,"security","Seguranca","Invasao")
            end
        end
        local payout=biz.payout(s)
        if payout>0 and not s.busy then collect(s,payout) end
    end
    local function sell(s,visit)
        if s.busy or s.outage>0 or s.count.Vendedor<1 or (s.mode~="Mista" and s.mode~="Vendas") then return end
        local zone=s.zone=="own" and 1.2 or s.zone=="war" and 0.55 or 1
        local market=empire.summary(s)
        local limit=math.max(1,math.floor(zone*market.demand/100*(s.surge>0 and 1.6 or 1)*(s.mode=="Vendas" and 1.3 or 1)*
            (2*s.count.Vendedor+s.count.Embalador+(s.workbench or 0)+s.level)*(0.5+s.rep/100)*s.productivity/100))
        if visit then
            limit=1
        elseif (s.counterUnits or 0)>0 then
            -- Subtract units already served in person from the next simulated batch.
            local used=math.min(s.counterUnits,limit)
            s.counterUnits-=used
            limit-=used
            if limit==0 then return end
        end
        local token={}
        s.busy=token
        local function done(dollars,qty,products)
            if s.busy~=token then return end
            s.busy=nil
            if states[s.k]~=s or not dollars or dollars<1 or not qty or qty<1 then return end
            dollars,qty=math.floor(dollars),math.floor(qty)
            entry(s,"home",dollars,products or ("Lote="..qty))
            emit("firma_network_sale","home")
            s.income+=dollars
            s.totalIncome+=dollars
            s.sales+=qty
            s.totalSales+=qty
            empire.sale(s,qty,products)
            if s.cash<5000 and s.cash+dollars>=5000 then
                history(s,"Caixa atingiu $"..(s.cash+dollars),true)
            end
            adjust(s,dollars)
            s.cash+=dollars
            s.heat=pct(s.heat+(s.upgrades.Oculto>0 and 1 or 2))
            settle(s)
            if visit then
                s.counterUnits=(s.counterUnits or 0)+qty
                if biz.police and biz.police.receipt then biz.police.receipt(s,visit,chance,history) end
                local msg="Balcao +"..dollars.." ("..qty..")"
                if visit.contact then msg=msg.." / "..visit.contact.name.." / "..(tostring(products):match("^([^=]+)=") or "Lote") end
                history(s,msg)
                say((s.name or s.k).." - "..msg)
                if host.log then host.log("Firma: venda presencial "..s.k.." "..msg) end
            else
                history(s,"Venda +"..dollars.." ("..qty..")")
            end
            emit("firma_home_stock_ask","")
            inspect(s)
            save()
        end
        local ok,res=pcall(io.sell,s.k,limit,done,market.price,visit and visit.contact and visit.contact.fav)
        if not ok or res==false then done(0,0) end
    end
    function biz.counterSale(s,visit)
        if readonly or not s or biz.get(s.k)~=s or not s.open or s.losing or s.busy or s.outage>0
            or s.zone=="war" or s.policeRaid>0 or (s.mode~="Mista" and s.mode~="Vendas")
            or not visit or visit.submitted or not visit.h then return false end
        local worker=visit.worker
        if not worker or worker.role~="Vendedor" or worker.serving~="customer" or not worker.confirmed
            or not worker.handle or worker.handle==visit.h or (worker.mode or 0)~=0 then return false end
        for _,w in ipairs(s.staff) do
            if w.id==worker.id and w.role=="Vendedor" and w.active and w.owed<2*w.wage then
                visit.submitted=true
                sell(s,visit)
                return true
            end
        end
        return false
    end
    function biz.resolvePolice(s)
        if readonly or not io.seize or not s or biz.get(s.k)~=s or s.busy or s.losing or s.alert>0 or s.policeRaid~=1 then return false end
        local token={}
        s.busy=token
        local accepted=true
        local function complete(n)
            if s.busy~=token then return end
            s.busy=nil
            if not n or n<0 or states[s.k]~=s then accepted=false;return end
            local fine=math.floor(s.cash*(s.upgrades.Oculto>0 and 0.02 or 0.08))
            adjust(s,-fine)
            s.cash-=fine
            s.seizedCash+=fine
            s.seizedUnits+=n
            expense(s,fine,"fine","Batida")
            s.warrants=(s.warrants or 0)+1
            for _,w in ipairs(s.staff) do
                if not w.active or w.detained then continue end
                s.interviews=(s.interviews or 0)+1
                w.questioned=(w.questioned or 0)+1
                fileCase(w,s,"Interrogatorio"..(s.counsel==1 and " com advogado" or ""))
                history(s,w.name.." prestou depoimento.",true,"police","Gerente","Interrogatorio")
                if n>0 then
                    w.active=false
                    w.detained=s.counsel==1 and 6 or 24
                    s.arrests=(s.arrests or 0)+1
                    w.booked=(w.booked or 0)+1
                    fileCase(w,s,"Detencao por "..w.detained.."h")
                    history(s,w.name.." detido por "..w.detained.."h",true,"police","Gerente","Prisao")
                end
                break
            end
            s.policeRaid,s.investigation,s.policeReport,s.policeWait=0,0,0,48
            s.heat=pct(s.heat-20)
            s.rep=pct(s.rep-5)
            history(s,"Batida: -$"..fine.." e "..n.." un.",true,"security","Gerente","Apreensao")
            inspect(s)
            save()
        end
        local ok,res=pcall(io.seize,s.k,10,complete)
        if not ok or res==false then complete(nil) end
        return accepted
    end
    local function hour()
        if wait>0 then wait-=1 end
        local changed=wait>0
        local warrant
        for k in pairs(owned) do if states[k].policeRaid==1 then warrant=k;break end end
        for k in pairs(owned) do
            local s=states[k]
            if s then empire.hour(s);if empire.operations(s) then changed=true end end
            if s then
                for _,w in ipairs(s.staff) do
                    if not w.detained then continue end
                    changed=true
                    if w.detained==24 and biz.police and biz.police.statement then
                        local count,target=biz.police.statement(s,w,owned,biz.get,chance,history,biz.profile(w).discipline)
                        if count then
                            w.informed=(w.informed or 0)+count
                            fileCase(w,s,count>0 and "Informacoes reveladas: "..count.." / "..target or "Sem informacoes reveladas")
                        end
                    end
                    w.detained-=1
                    if w.detained==0 then
                        w.active,w.detained=true,nil
                        fileCase(w,s,"Liberado")
                        history(s,w.name.." liberado.",true,"staff","Gerente","Liberdade")
                        inspect(s)
                    end
                end
                if biz.police and biz.police.hour(s,chance,history,warrant==nil or warrant==k) then changed=true end
                if s.policeRaid==1 then warrant=k end
            end
            if not s or not s.open then continue end
            changed=true
            inspect(s)
            s.hours+=1
            s.surge=math.max(0,s.surge-1)
            s.outage=math.max(0,s.outage-1)
            if s.alert>0 then
                if s.alert>1 then
                    s.alert-=1
                    if s.alert==6 then history(s,"Invasao em 6h!",true,"security","Seguranca","Invasao") end
                elseif not s.busy then
                    s.alert=0
                    incident(s)
                    if not s.open then continue end
                end
            end
            if s.hours>=24 then s.hours-=24;daily(s) end
            if s.hours%2==1 then sell(s) end
        end
        if changed then save() else empire.flush() end
    end
    -- A sleep jump can cross several sale windows. The inventory script
    -- answers asynchronously, so never run past an unsettled transaction.
    local pendingHours,report,processing=0,nil,false
    local function settleClock()
        if readonly or processing or (pendingHours==0 and not report) then return end
        for k in pairs(owned) do if states[k] and states[k].busy then return end end
        if pendingHours>0 then
            processing=true
            pendingHours-=1
            hour()
            processing=false
            return
        end
        local old=report
        report=nil
        local net,units=0,0
        for k,t in pairs(old.sites) do
            local s=biz.get(k)
            if s==t.site then
                net+=s.totalIncome-t.income-(s.totalExpense-t.expense)
                units+=s.totalSales-t.sales
            end
        end
        local msg=string.format("%dh%02d de jogo | %d un. | Resultado %s$%d",
            math.floor(old.elapsed/60),old.elapsed%60,units,net<0 and "-" or "+",math.abs(net))
        say(msg)
        if host.log then host.log("Firma: "..msg) end
    end
    pcall(host.events.on,"firma_home_clock_reset",function() prev=nil end)
    pcall(host.events.on,"firma_home_clock",function(data)
        if readonly or type(data)~="string" then return end
        local d,h,m=data:match("^(%d+)|(%d+)|(%d+)$")
        if not d or tonumber(h)>23 or tonumber(m)>59 then return end
        local now=tonumber(d)*1440+tonumber(h)*60+tonumber(m)
        local delta=now-(prev or now)
        prev=now
        if delta<=0 or delta>1440 then return end
        if delta>=60 and next(owned) then
            if not report then
                report={elapsed=0,sites={}}
                for k in pairs(owned) do
                    local s=states[k]
                    report.sites[k]={site=s,income=s.totalIncome,expense=s.totalExpense,sales=s.totalSales}
                end
            end
            report.elapsed+=delta
        end
        local elapsed=minutes+delta
        minutes=elapsed%60
        pendingHours+=math.floor(elapsed/60)
        settleClock()
    end)
    pcall(host.events.on,"firma_home_loss_failed",function(k)
        local s=states[k]
        if not s then return end
        history(s,"Falha ao salvar. Imovel mantido. Reabra a unidade.",true,"main",nil,"Reabrir")
        save()
    end)
    pcall(host.events.on,"firma_home_lost",function(k)
        local s=states[k]
        if not s then return end
        if io.mail then pcall(io.mail.lost,s) end
        say(k>="g" and "Operacao do imovel encerrada." or (s.name or k).." foi tomada. Reconquiste em Ctrl J > Gestão.")
        emit("firma_biz_auto",k.."|0")
        for _,w in ipairs(s.staff) do revoke(w) end
        empire.lost(k)
        states[k],owned[k],automation[k],blocked[k]=nil,nil,nil,true
        save()
    end)
    function biz.step(tick)
        settleClock()
        if not readonly and tick%30==0 and biz.police and biz.police.defended then
            local changed=false
            for k in pairs(owned) do
                local s=states[k]
                if s and s.open and not s.losing and not s.busy and s.alert>0 and s.alert<=2
                    and resolveDefense(s,true) then changed=true end
            end
            if changed then save() end
        end
        if tick%300~=0 then return end
        if readonly then
            if not biz.warned then say("Dados indisponiveis. Gestao suspensa.");biz.warned=true end
            return
        end
        for k in pairs(owned) do
            automation[k]=nil
            states[k].capacity=nil
            inspect(states[k])
        end
    end
    return biz
end
return M
