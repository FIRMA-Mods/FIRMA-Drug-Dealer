local M={}
function M.new(host,refresh)
    local ui,rows,history,selected,last={}, {}, {},1,nil
    host.events.on("firma_diplomacy_state",function(data)
        if type(data)~="string" or data==last then return end
        local list,events=data:match("^([^\n]+)\n(.*)$")
        if not list then return end
        local parsed={}
        for row in list:gmatch("[^;]+") do
            local f=string.split(row,"|")
            if #f~=10 or not tonumber(f[7]) then return end
            table.insert(parsed,f)
        end
        rows,history,last=parsed,string.split(events,";"),data
        refresh()
    end)
    function ui.build(add)
        local r=rows[selected]
        if not r then add("Aguardando dados","Territorios");return end
        add(r[1],selected.."/"..#rows.." Trocar","diplomacy|next")
        add("Lider",r[2])
        add("Territorios",r[3])
        add("Aliado regional",r[5])
        add("Relacao",r[4])
        add("Hostilidade",r[10])
        local function cmd(a)return "diplomacy|"..selected..":"..a..":"..r[9]..":"..r[7] end
        if r[6]=="Aliar" or r[6]=="Apoio" then
            if r[6]=="Aliar" then add("Firmar aliança","Até o fim do pacto",cmd("ally"))
            else add("Defesa conjunta","Ativa") end
            add("Perda de domínio","-25% nos ataques")
            add("Apoio na esquina","1 em 4 ataques")
        elseif r[6]=="Oferta" then
            add("Expira em",r[8].." dias")
            add("Aceitar pacto",r[7].." dias",cmd("agree"))
            if tonumber(r[7])<4 and r[10]=="0" then add("Contraproposta","4 dias",cmd("counter")) end
            add("Recusar","Pacto",cmd("reject"))
        elseif r[6]=="Propor" then add("Negociar pacto","Propor",cmd("offer"))
        else add("Negociacao",r[6]) end
        for _,v in ipairs(history) do
            if v~="" then
                local stamp,msg=v:match("^(D%d+) (.+)$")
                if stamp then
                    while #msg>22 do
                        local split=msg:sub(1,22):match("^.*() ") or 22
                        add(msg:sub(1,split),stamp)
                        msg,stamp=msg:sub(split+1),""
                    end
                    add(msg,stamp)
                end
            end
        end
    end
    function ui.act(arg)
        if #rows==0 then return false,"Dados indisponiveis" end
        if arg=="next" then selected=selected%#rows+1;refresh();return true,rows[selected][1] end
        if type(arg)~="string" or tonumber(arg:match("^(%d+):"))~=selected then return false,"Atualize a proposta" end
        local ok,n=pcall(host.events.emit,"firma_diplomacy_action",arg)
        if not ok or n==0 then return false,"Negociacao indisponivel" end
        return true,"Proposta enviada"
    end
    return ui
end
return M
