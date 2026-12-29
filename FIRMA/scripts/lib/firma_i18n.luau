-- Render-time localization. Save keys, event payloads, amounts and command IDs stay unchanged.
local M={}
local languages={pt=0,en=1,es=2,fr=3,ru=4,pl=5,de=6,it=7}
local order={"pt","en","es","fr","ru","pl","de","it"}
local names={pt="Português",en="English",es="Español",fr="Français",ru="Русский",pl="Polski",de="Deutsch",it="Italiano"}
local fixed={
    ["voce so pode fazer isso num laboratorio seu."]={"You need your own lab.","Necesitas tu propio laboratorio.","Il faut votre propre labo.","Нужна своя лаборатория.","Potrzebujesz własnego laboratorium.","Du brauchst ein eigenes Labor.","Serve un tuo laboratorio."},
    ["chegue mais perto do laboratorio."]={"Move closer to the lab.","Acércate al laboratorio.","Approchez du labo.","Подойдите к лаборатории.","Podejdź do laboratorium.","Geh näher ans Labor.","Avvicinati al laboratorio."},
    ["labhand263"]={"in hand","en mano","en main","в руках","w ręku","in der Hand","in mano"},
    ["lablocus263"]={"in lab","en laboratorio","au labo","в лаборатории","w laboratorium","im Labor","in laboratorio"},
    ["labadjust263"]={"Adjust amount, press","Ajusta y pulsa","Ajustez puis appuyez sur","Укажите количество и нажмите","Ustaw ilość i naciśnij","Menge wählen, dann","Regola e premi"},
    ["labtake263"]={"Take","Retirar","Retirer","Забрать","Weź","Entnehmen","Preleva"},
    ["labstore263"]={"Store","Guardar","Stocker","Оставить","Odłóż","Einlagern","Deposita"},
    ["fracionar um"]={"Split one","Dividir uno","Fractionner une unite","Разделить одну","Podziel jedną","Eine aufteilen","Dividi una dose"},
    ["fracionar uma"]={"Split one","Dividir uno","Fractionner une unite","Разделить одну","Podziel jedną","Eine aufteilen","Dividi una dose"},
    ["fracionar tudo"]={"Split all","Dividir todo","Tout fractionner","Разделить всё","Podziel wszystko","Alles aufteilen","Dividi tutto"},
    ["embalar um grama"]={"Pack 1 g","Envasar 1 g","Emballer 1 g","Упаковать 1 г","Zapakuj 1 g","1 g verpacken","Confeziona 1 g"},
    ["embalar 1 g"]={"Pack 1 g","Envasar 1 g","Emballer 1 g","Упаковать 1 г","Zapakuj 1 g","1 g verpacken","Confeziona 1 g"},
    ["guardar no laboratorio"]={"Store in lab","Guardar en laboratorio","Stocker au labo","Оставить в лаборатории","Zostaw w laboratorium","Im Labor lagern","Deposita in laboratorio"},
    ["tirar do laboratorio"]={"Take from lab","Retirar del laboratorio","Retirer du labo","Забрать из лаборатории","Weź z laboratorium","Aus Labor holen","Ritira dal laboratorio"},
    ["guardar no fogao"]={"Store at stove","Guardar en cocina","Stocker dans la cuisine","Оставить у плиты","Zostaw przy kuchence","Am Herd lagern","Deposita ai fornelli"},
    ["tirar do fogao"]={"Take from stove","Retirar de cocina","Retirer de la cuisine","Забрать у плиты","Weź przy kuchence","Vom Herd holen","Ritira dai fornelli"},
    ["cozinhar"]={"Cook","Cocinar","Cuisiner","Готовить","Gotuj","Kochen","Cucina"},
    ["remover este laboratorio"]={"Remove this lab","Eliminar laboratorio","Supprimer ce labo","Убрать лабораторию","Usuń laboratorium","Labor entfernen","Rimuovi laboratorio"},
    ["batizar seu produto"]={"Cut product","Adulterar producto","Couper le produit","Разбавить продукт","Rozcieńcz produkt","Produkt strecken","Taglia il prodotto"},
    ["mover este fogao para onde voce esta"]={"Move stove here","Mover cocina aquí","Déplacer la cuisinière ici","Переместить плиту сюда","Przenieś kuchenkę tutaj","Herd hierher versetzen","Sposta qui i fornelli"},
    ["tudo"]={"All","Todo","Tout","Всё","Wszystko","Alles","Tutto"},
    ["fogao"]={"Stove","Cocina","Cuisinière","Плита","Kuchenka","Herd","Fornelli"},
    ["laboratorio"]={"Lab","Laboratorio","Labo","Лаборатория","Laboratorium","Labor","Laboratorio"},
    ["com voce, guardado aqui (seguro se morrer), na mao."]={"Bag / Lab (kept after death) / In hand","Bolsa / Laboratorio (seguro al morir) / Mano","Sac / Labo (conservé après la mort) / En main","Сумка / Лаборатория (сохраняется после смерти) / В руках","Torba / Laboratorium (zostaje po śmierci) / W ręku","Tasche / Labor (bleibt nach Tod) / Hand","Borsa / Laboratorio (al sicuro dopo la morte) / Mano"},
    ["fracione oncas, embale baseados e saquinhos, guarde."]={"Split items, pack joints or bags, or store stock.","Divide, empaqueta o guarda el producto.","Fractionnez, emballez ou stockez la marchandise.","Разделите, упакуйте или оставьте товар.","Podziel, zapakuj lub odłóż towar.","Ware aufteilen, verpacken oder lagern.","Dividi, confeziona o conserva il prodotto."},
    ["enter numa droga faz"]={"Enter on item","Enter sobre el producto","Enter sur le produit","Enter на товаре","Enter na produkcie","Enter am Produkt","Enter sul prodotto"},
    ["a numa droga faz"]={"A on item","A sobre el producto","A sur le produit","A на товаре","A na produkcie","A am Produkt","A sul prodotto"},
    ["x numa droga faz"]={"X on item","X sobre el producto","X sur le produit","X на товаре","X na produkcie","X am Produkt","X sul prodotto"},
    ["setas mover enter usar esc sair"]={"Arrows Move    Enter Select    Esc Close"},
    ["setas ajustar enter ok backspace voltar esc sair"]={"Arrows Adjust   Enter OK   Backspace Back   Esc Close"},
    ["mover direcional escolher a fechar b"]={"D-pad Move   A Select   B Close"},
    ["mover direcional escolher x fechar o"]={"D-pad Move   X Select   O Close"},
    ["quantia direcional (cima/baixo 10) ok a voltar b"]={"D-pad Amount (Up/Down 10)   A OK   B Back"},
    ["quantia direcional (cima/baixo 10) ok x voltar o"]={"D-pad Amount (Up/Down 10)   X OK   O Back"},
    ["maconha"]={"Weed","Marihuana","Cannabis","Трава","Marihuana","Gras","Erba"},["cocaina"]={"Cocaine","Cocaína","Cocaïne","Кокаин","Kokaina","Kokain","Cocaina"},["acido"]={"Acid","Ácido","Acide","Кислота","Kwas","Säure","Acido"},["cristal"]={"Crystal","Cristal","Cristal","Кристалл","Kryształ","Kristall","Cristallo"},
    ["cogumelos"]={"Shrooms"},["vapes de thc"]={"THC Vapes"},["esteroides"]={"Steroids"},

    ["Compare os planos de segurança, chame a equipe ou dispense os agentes."]={"Compare plans, call your guards or stand them down.","Compara planes, llama a tus agentes o retíralos.","Comparez les offres, appelez ou renvoyez vos agents."},
    ["Altere o idioma do painel e do aplicativo."]={"Change the dashboard and app language.","Cambia el idioma del panel y de la aplicación.","Modifiez la langue du panneau et de l’application."},
    ["Alterne entre instalação automática e manual em todos os imóveis."]={"Switch between automatic and manual placement for all properties.","Cambia entre instalación automática y manual en todas las propiedades.","Choisissez le placement automatique ou manuel pour tous les biens."},
    ["Compare os resultados de hoje por boca e esquina."]={"Compare results by site and street corner.","Compara los resultados por local y esquina.","Comparez les résultats par site et par coin de rue."},
    ["Consulte prisões, depoimentos e apreensões."]={"Review arrests, statements and seizures.","Consulta arrestos, declaraciones e incautaciones.","Consultez les arrestations, les témoignages et les saisies."},
    ["Abra a caixa de recados."]={"Open the inbox.","Abre los mensajes.","Ouvrez la messagerie."},
    ["Consulte os acontecimentos recentes da organização."]={"Review recent events.","Consulta los últimos eventos.","Consultez les derniers événements."},
    ["Abra a gestão deste imóvel."]={"Manage this property.","Gestiona esta propiedad.","Gérez ce bien."},
    ["Início / fim"]={"First / last","Inicio / fin","Début / fin"},
    ["Navegar"]={"Navigate","Navegar","Parcourir"},
    ["Sem ações"]={"No actions","Sin acciones","Aucune action"},
    ["Leitura"]={"Read only","Lectura","Lecture"},
    ["Sem registros"]={"No records","Sin registros","Aucune donnée"},
    ["Selecionar"]={"Select","Elegir","Choisir"},
    ["Confirmar"]={"Confirm","Confirmar","Confirmer"},
    ["Provar"]={"Try on","Probar","Essayer"},
    ["Tamanho"]={"Size","Tamaño","Taille"},
    ["Atalhos"]={"Shortcuts","Atajos","Raccourcis"},
    ["Enter: abrir   Backspace: voltar"]={"Enter: open   Backspace: back","Enter: abrir   Backspace: volver","Enter: ouvrir   Backspace: retour"},
    ["Instalacao geral"]={"Global placement","Instalación general","Placement global"},
    ["Seguranca pessoal"]={"Bodyguard","Guardaespaldas","Garde du corps"},
    ["Escolta"]={"Escort","Escolta","Escorte"},
    ["Dispensar"]={"Stand down","Retirar","Renvoyer"},
    ["Chamar"]={"Call","Llamar","Appeler"},
    ["Garagem"]={"Garage","Garaje","Garage"},
    ["Recolher blindado"]={"Return vehicle","Guardar blindado","Ranger le blindé"},
    ["Operacao das bocas"]={"Operating balance","Saldo operativo","Solde opérationnel"},
    ["Custo operacional"]={"Operating costs","Gastos operativos","Charges"},
    ["Investimentos hoje"]={"Invested today","Inversión de hoy","Investi ce jour"},
    ["Com investimentos"]={"After investment","Tras inversiones","Après investissement"},
    ["Automatica"]={"Automatic","Automática","Automatique"},
    ["Solicitar"]={"Request","Solicitar","Demander"},
    ["Na garagem"]={"In garage","En el garaje","Au garage"},
    ["Em espera"]={"Standby","En espera","En attente"},
    ["Todos os imoveis"]={"All properties","Todos los inmuebles","Tous les biens"},
    ["Enter para alternar"]={"Enter to toggle","Enter para cambiar","Entrée pour changer"},
    ["Idioma / Language"]={"Language","Idioma","Langue"},
    ["Pegue o celular: o Firma está na tela inicial."]={"Open Firma on the phone home screen.","Abre Firma en la pantalla de inicio del móvil.","Ouvrez Firma sur l’écran d’accueil du téléphone."},
    ["Ate 45 m"]={"Within 45 m","Hasta 45 m","À moins de 45 m"},
    ["Cima / baixo   Ver fotos     Enter   Detalhes e compra"]={"Up / down  Browse photos    Enter  Details and purchase","Arriba / abajo  Ver fotos    Enter  Detalles y compra","Haut / bas  Photos    Entrée  Détails et achat"},
    ["Todos os atalhos do celular. Compras presenciais exigem proximidade."]={"Phone shortcuts. Be nearby for in-person purchases.","Atajos del móvil. Acércate para comprar en persona.","Raccourcis du téléphone. Approchez-vous pour acheter sur place."},
    ["Idioma"]={"Language","Idioma","Langue"},
    ["Finanças"]={"Finances","Finanzas","Finances"},
    ["Resumo"]={"Overview","Resumen","Vue d’ensemble"},
    ["Gestão"]={"Management","Gestión","Gestion"},
    ["Equipe"]={"Staff","Personal","Personnel"},
    ["Esquinas"]={"Corners","Esquinas","Coins de rue"},
    ["Estoque"]={"Stock","Inventario","Stock"},
    ["Ações"]={"Actions","Acciones","Actions"},
    ["Aqui"]={"Here","Aquí","Ici"},
    ["Imobiliária"]={"Real estate","Inmobiliaria","Immobilier"},
    ["Ajustes"]={"Settings","Ajustes","Réglages"},
    ["Idioma salvo"]={"Language saved","Idioma guardado","Langue enregistrée"},
    ["Idioma temporario"]={"Session only","Solo esta sesión","Cette session seulement"},
    ["F I R M A"]={"F I R M A","F I R M A","F I R M A"},
    ["Entrar"]={"Enter","Entrar","Entrer"},
    ["Boca"]={"Trap house","Punto de venta","Point de vente"},
    ["Bocas"]={"Trap houses","Puntos de venta","Points de vente"},
    ["INIMIGOS RESTANTES"]={"ENEMIES LEFT","ENEMIGOS RESTANTES","ENNEMIS RESTANTS"},
    ["Cima / baixo"]={"Up / down","Arriba / abajo","Haut / bas"},
    ["< >   Abas"]={"< >   Tabs","< >   Pestañas","< >   Onglets"},
    ["< > Abas    Cima / baixo Selecionar    Enter Abrir    Backspace Voltar"]={
        "< > Tabs    Up / down Select    Enter Open    Backspace Back",
        "< > Pestañas    Arriba / abajo Elegir    Enter Abrir    Backspace Volver",
        "< > Onglets    Haut / bas Choisir    Entrée Ouvrir    Retour arrière Retour"},
    ["PgUp / PgDn   Tamanho"]={"PgUp / PgDn   Size","PgUp / PgDn   Tamaño","PgUp / PgDn   Taille"},
    ["Cima / baixo   Capítulo      < >   Página      Enter   Avançar      Backspace   Voltar"]={
        "Up / down  Chapter    < >  Page    Enter  Next    Backspace  Back",
        "Arriba / abajo  Capítulo    < >  Página    Enter  Siguiente    Backspace  Volver",
        "Haut / bas  Chapitre    < >  Page    Entrée  Suite    Retour arrière  Retour"},
}
local folds="aaaaaaaceeeeiiiidnoooooxouuuuytsaaaaaaaceeeeiiiidnooooo/ouuuuyty"
local function fold(s)
    local a=s:gsub("\195([\128-\191])",function(b)
        local i=string.byte(b)-127
        return folds:sub(i,i)
    end)
    return (a:lower():gsub("%s+"," "):gsub("^ ",""):gsub(" $",""))
end
function M.new(host,loadModule)
    local dict,cache,n={}, {},0
    local api={code="pt",order=order,names=names}
    local function load(code)
        if not languages[code] then return false end
        if api.code==code then return true end
        local fresh={}
        if code~="pt" then
            for index=1,(languages[code]>3 and 6 or 4) do
                local ok,result=pcall(loadModule,"firma_words_"..code..index)
                if not ok or type(result)~="table" then
                    if host.log then host.log("Firma language file unavailable: "..tostring(result)) end
                    return false
                end
                for key,val in pairs(result) do fresh[key]=val end
            end
            for key,values in pairs(fixed) do if values[languages[code]] then fresh[fold(key)]=values[languages[code]] end end
        end
        api.code,dict,cache,n=code,fresh,{},0
        return true
    end
    local function translate(s)
        local key=fold(s)
        if key:match(" no lab %d+ na mao$") then
            return (s:gsub(" no lab"," "..dict.lablocus263):gsub(" na mao$"," "..dict.labhand263))
        end
        local item,verb,button=key:match("^quanto de (.-) (%a+)%? ajuste e aperte (%a+)%.$")
        if item and (verb=="guardar" or verb=="tirar") then
            return (verb=="guardar" and dict.labstore263 or dict.labtake263).." "..(dict[item] or item).."? "..dict.labadjust263.." "..(button=="enter" and "Enter" or button:upper()).."."
        end
        local direct=dict[key]
        if direct then return (s:match("^%s*") or "")..direct..(s:match("%s*$") or "") end
        local tokens,ends={},{}
        for i,w,j in s:gmatch("()([%a\128-\255]+)()") do
            table.insert(tokens,i)
            table.insert(ends,j-1)
        end
        local out,start,i={},1,1
        while i<=#tokens do
            local found=false
            for j=math.min(#tokens,i+6),i,-1 do
                local a=s:sub(tokens[i],ends[j])
                local v=dict[fold(a)]
                if v and (#a>1 or j>i) and not a:find("%d") then
                    table.insert(out,s:sub(start,tokens[i]-1))
                    table.insert(out,v)
                    start,i,found=ends[j]+1,j+1,true
                    break
                end
            end
            if not found then i+=1 end
        end
        table.insert(out,s:sub(start))
        return table.concat(out)
    end
    function api.text(s)
        if api.code=="pt" or type(s)~="string" or s=="" then return s end
        if cache[s] then return cache[s] end
        if n>=700 then cache,n={},0 end
        local result=translate(s)
        if languages[api.code]>3 then
            result=result:gsub("ФИРМА","FIRMA")
        end
        cache[s],n=result,n+1
        return result
    end
    function api.name() return names[api.code] end
    function api.set(code,persist)
        if not load(code) then return false end
        if persist then
            pcall(host.events.emit,"firma_language",code)
            local ok,res=pcall(host.storage.set,"firma_language",code)
            return ok and res~=false
        end
        return true
    end
    function api.next()
        return api.set(order[(languages[api.code]+1)%#order+1],true)
    end
    local ok,choice=pcall(host.storage.get,"firma_language")
    local good,default=pcall(loadModule,"firma_default_language")
    load(ok and languages[choice] and choice or good and default or "pt")
    return api
end
return M
