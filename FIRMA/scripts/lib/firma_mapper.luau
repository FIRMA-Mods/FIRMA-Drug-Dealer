-- FIRMA player surveys. One record per slot in the trap script's own save.
-- No bundled addresses. The game reports both positions and optional door ID.
local M={}
local kinds={"Casa","Apartamento","Loft","Mansao","Chale","Galpao"}
local prices={45000,85000,150000,260000,450000,750000,1250000}
local function near(a,b,r)
    return (a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2<=r*r
end
local function key(i) return "firma_map_v1_"..i end
local function decode(i,raw)
    if type(raw)~="string" then return end
    local f=string.split(raw,"|")
    if #f~=9 then return end
    for j=1,8 do
        f[j]=tonumber(f[j])
        if not f[j] or not (math.abs(f[j])<50000) then return end
    end
    if not kinds[f[1]] or not prices[f[2]] then return end
    local a,d={f[3],f[4],f[5]},{f[6],f[7],f[8]}
    if not near(a,d,36) then return end
    local no=f[9]
    if no~="-" and (#no~=16 or not no:match("^%x+$") or no=="0000000000000000") then return end
    return {id="survey"..i,name=kinds[f[1]]..string.format(" %02d",i-6),price=prices[f[2]],
        at=a,door={x=d[1],y=d[2],z=d[3]},lot={},doorId=no~="-" and no or nil}
end
function M.new(store,properties,log)
    local reserved={}
    local api={}
    for i=7,23 do
        local ok,raw=pcall(store.get,key(i))
        if not ok or (raw~=nil and raw~="") then
            reserved[i]=true
            local p=ok and decode(i,raw)
            if p and not properties[i] then properties[i]=p
            else log("FIRMA mapper: protected record "..i) end
        end
    end
    local entrance,door
    function api.cancel() entrance,door=nil,nil end
    function api.mark(pos,no)
        api.cancel()
        if not pos then return "Fique a pe junto a entrada" end
        entrance=pos
        door=no and no:lower():match("^0x(%x+)$") or nil
        if door and (#door~=16 or door=="0000000000000000") then door=nil end
        return door and "Porta detectada. Entre no imovel" or "Entrada marcada sem fechadura"
    end
    function api.save(pos,interior,kind,price,spots)
        if not entrance then return "Marque a entrada primeiro" end
        if not pos or not interior or interior<=0 then return "Entre a pe em um interior acessivel" end
        if not near(pos,entrance,35) then return "Muito longe da entrada (35 m)" end
        if not kinds[kind] or not prices[price] then return "Faixa invalida" end
        for _,p in pairs(properties) do
            if near(pos,p.at,8) or (door and p.doorId==door) or near(entrance,{p.door.x,p.door.y,p.door.z},2) then
                return "Imovel ja cadastrado"
            end
        end
        for _,p in pairs(spots) do
            if p.at and near(pos,p.at,8) then return "Local ja utilizado" end
        end
        for i=7,23 do
            if properties[i] or reserved[i] or spots[i] then continue end
            local check,prior=pcall(store.get,"firma_home_survey"..i.."_v1")
            if not check or (prior~=nil and prior~="") then continue end
            local raw=string.format("%d|%d|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%s",kind,price,pos[1],pos[2],pos[3],entrance[1],entrance[2],entrance[3],door or "-")
            local p=decode(i,raw)
            if not p then return "Coordenadas invalidas" end
            local ok,r=pcall(store.set,key(i),raw)
            local read,value=pcall(store.get,key(i))
            if not ok or r==false or not read or value~=raw then
                reserved[i]=true
                return "Falha ao salvar. Reinicie e confira"
            end
            properties[i]=p
            api.cancel()
            log("FIRMA mapper: saved "..i)
            return p.name.." na imobiliaria",i
        end
        return "Sem vagas livres (17 locais)"
    end
    return api
end
function M.ui(host)
    local kind,price=1,3
    local ui={message="Marque a entrada a pe"}
    host.events.on("firma_map_reply",function(msg) ui.message=msg end)
    function ui.rows(add,money)
        add("1. Marcar entrada","Perto da porta","map|mark")
        add("Tipo de imovel",kinds[kind],"map|kind")
        add("Preco de venda",money(prices[price]),"map|price")
        add("2. Cadastrar interior","Dentro, a pe","map|save")
        add("Cancelar cadastro","Limpar entrada","map|cancel")
    end
    function ui.use(cmd)
        if cmd=="kind" then kind=kind%#kinds+1
        elseif cmd=="price" then price=price%#prices+1
        else
            ui.message="Aguardando mapeador"
            local ok,n=pcall(host.events.emit,"firma_map_request",cmd.."|"..kind.."|"..price)
            if not ok or n==0 then ui.message="Mapeador indisponivel" end
        end
    end
    return ui
end
return M
