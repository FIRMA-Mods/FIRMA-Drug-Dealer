-- Regional supervision is a reference to an existing employee contract.
-- Pick a manager, then add or remove individual sites from the same screen.
local M={}
local function short(home)
    return (home.name:gsub("^Boca d[aeo] ",""))
end
function M.new(host,biz,refresh)
    local ui={}
    local selected={}
    local function view(k)
        local homes,list,trust=biz.regionalRoster()
        local here=biz.get(k)
        local byId={}
        local first
        for i,m in ipairs(list) do
            byId[m.id]=i
            if m.status=="Ativo" then
                if not first or m.base==k then first=i end
            end
        end
        local i=byId[selected[k]] or (here and byId[here.supervisor]) or first or 1
        selected[k]=list[i] and list[i].id
        return homes,list,trust,i
    end
    function ui.build(k,add)
        local homes,list,trust,i=view(k)
        local manager=list[i]
        if not manager then
            add("Sem gerente","Equipe local")
            add("Contrate ou promova","Gerente")
            add("Lealdade minima",trust.."%")
            add("Abra a base","Para iniciar")
            return
        end
        local base=biz.get(manager.base)
        if not base then return end
        local n=0
        for _,h in ipairs(homes) do
            if h.supervisor==manager.id then n+=1 end
        end
        add(manager.name,#list>1 and i.."/"..#list.." Trocar" or "Gerente",#list>1 and "region|next" or nil)
        add("Base",short(base))
        add("Situacao",manager.status)
        add("Supervisiona",tostring(n).." de "..(#homes-1))
        if #homes<2 then add("Adquira outra boca","Imoveis");return end
        if manager.status~="Ativo" then add("Reative na base","Equipe") end
        for _,h in ipairs(homes) do
            if h==base then continue end
            local packed=manager.id..","..h.k
            if h.supervisor==manager.id then
                local state=not h.open and "Fechada" or not h.regional and "Em pausa" or h.auto and "Auto" or "Manual"
                add(short(h),state,"region|remove|"..packed)
            elseif h.supervisor then
                add(short(h),"Outro gerente")
            else
                add(short(h),manager.status=="Ativo" and "Vincular" or "Sem acesso","region|assign|"..packed)
            end
        end
        add("Enter no vinculo","Remove")
        add("Ao vincular","Ativa auto")
        add("Salario","So na base")
    end
    function ui.act(k,arg,extra)
        if not biz.get(k) then return false,"Imovel indisponivel" end
        local _,list,_,i=view(k)
        local m=list[i]
        if not m then return false,"Contrate um gerente" end
        if arg=="next" then
            local nextManager=list[i%#list+1]
            selected[k]=nextManager.id
            refresh()
            return true,nextManager.name
        end
        local id,key=(extra or ""):match("^(%d+),([a-z])$")
        if not id or id~=m.id then return false,"Selecione o gerente" end
        local target=biz.get(key)
        if not target or key==m.base then return false,"Destino indisponivel" end
        if arg=="assign" then
            return biz.act(key,"supervise",id)
        elseif arg=="remove" and target.supervisor==id then
            return biz.act(key,"supervise",false)
        end
        return false,"Vinculo indisponivel"
    end
    function ui.step(tick)
        if tick%300~=0 then return end
        for k in pairs(selected) do if not biz.get(k) then selected[k]=nil end end
    end
    return ui
end
return M
