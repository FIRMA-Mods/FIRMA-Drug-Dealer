-- VDT: teclado PT-BR adaptado de ViceHustling 1.7.1, sylvester, CC BY-NC 4.0. Veja LICENSE.txt.
-- Drug Dealer: the phone and the menus (VISE Luau script, GTA VI 1.0.2.1).
--
--   the phone      the dealing app, on the game's own phone: its TRAP tile opens it (set 120;
--                  where no tile can be made, a prompt with the app's name). Pages: ORDERS,
--                  STASH, SPOTS (kitchens, trap houses, the Plug), LINE, TURF WARS.
--   the kitchen    its menu, only in a kitchen: break ounces down, pack, stash.
--   the Plug       his menu, only when you stand with him: buy.
--                  Both are the game's own list menu (drug_dealer.luau), or drawn here.
--
--   O         closes what is open     Arrows move and switch pages
--   Enter     do what the row says; with nothing open: the Plug's menu
--
-- With a controller (buttons in CONFIG; on a DualSense LB is L1, LT L2, A Cross, B Circle,
-- Y Triangle):
--   B                  close what is open
--   D-pad              up / down, previous / next page        A   do what the row says
--   LT + Y             with the Plug: his menu (lock on to him first). A kitchen's: its stove's Triangle
--   A                  with nothing open: take a customer's text or call (set 238; LB + A too)
--   LB + A / LB + B    with nothing open: hand over / cancel an order; LB + B ignores a text
--
-- The other drug scripts do the work: this file shows what they say ("drug_state") and tells
-- them what you picked ("drug_cmd").
--
-- Edit CONFIG below and save: the file reloads live.

local CONFIG = {
    desk_key=0x4A, -- Ctrl + J, 0 disables
	enabled = true,
	key_menu = 0x4F,      -- O (Windows virtual-key codes)
	key_up = 0x26, -- Up
	key_down = 0x28, -- Down
	key_left = 0x25, -- Left
	key_right = 0x27, -- Right
	key_use = 0x0D, -- Enter
	bulk = require("firma_bulk"),
	app_name = "Firma",    -- what the dealing app is called
	real_phone = true,    -- the app is on the game's phone, opens only while that is out;
						  -- false: opens anywhere, on a phone drawn at the bottom right
	preload_screen = true, -- prepare the first page offscreen on the phone home screen
	real_screen = true,   -- the app is drawn into the phone's own display; false: over it
	-- real_screen off: the phone's display in metres from its middle: left, right, bottom,
	-- top, how far in front.
	phone_face = { -0.0426, 0.0358, -0.0572, 0.0802, 0 },
	-- Where it is when the game does not say: corners clockwise from top left, as parts
	-- of the screen's width and height.
	phone_quad = { 0.4107, 0.1722, 0.5968, 0.1893, 0.5446, 0.8315, 0.3544, 0.7827 },
	phone_x = -1,         -- with real_phone off: the drawn phone's top-left corner, in pixels
	phone_y = -1,         -- from the screen's top-left corner; -1 = at the bottom right
	phone_scale = 0,      -- and its size (1, 2, 3 ...); 0 = as everything else
	game_prompt = true,   -- the app's prompt is one of the game's own (its letters, its
						  -- button); false, after the keyboard's O, or if that fails: drawn, here:
	prompt_x = 0.0745,    -- its right end from the screen's right edge and its height from the
	prompt_y = 0.8155,    -- top, both as parts of the screen's height
	pad = true,           -- the controller; false switches it off
	kb_move = { 0x57, 0x41, 0x53, 0x44, 0x01, 0x02 },   -- set 189z11: W A S D and the mouse's two buttons: the keyboard is in use
	pad_hold = 0xC8,      -- LB: held for "open" and for answering with the menu closed
	pad_menu = 0xCE,      -- D-pad right (with LB held)
	pad_up = 0xCB,        -- D-pad. Windows' gamepad key codes: A 0xC3, B 0xC4, X 0xC5, Y 0xC6,
	pad_down = 0xCC,      -- RB 0xC7, LB 0xC8, LT 0xC9, RT 0xCA, D-pad up 0xCB, down 0xCC,
	pad_left = 0xCD,      -- left 0xCD, right 0xCE, Menu 0xCF, View 0xD0, left stick 0xD1,
	pad_right = 0xCE,     -- right stick 0xD2
	pad_yes = 0xC3,       -- A: select; with LB and the menu closed: take the order, hand over
	pad_no = 0xC4,        -- B: close; with LB and the menu closed: ignore the text, cancel
	pad_later = 0xC5,     -- X (Square): with LB and the menu closed: book the text for later (the
	                      -- time last chosen on ORDERS, 2 hours on at first)
	-- Set 238 ("Change the keybinds for accepting calls to just X"): with the menu closed, A (Cross)
	-- alone takes a customer's text or call. A is also the game's sprint, so a press counts only
	-- once the text has been up take_wait seconds and A had been let go take_gap seconds (sprint
	-- taps do not take it), not while a game list is open, nor while drug_cook.luau's cook bar
	-- or a piece being put down (drug_cook / drug_grow) wants A. LB + A still takes it at once.
	take_lone = true,     -- false: LB + A only, as before set 238
	take_wait = 0.5,
	take_gap = 0.4,
	pad_aim = 0xC9,       -- LT (L2): held with the Plug, with the button below: his menu
	pad_stove = 0xC6,     -- Y (Triangle): with LT held with the Plug. 0 = no such way in
	pad_ps = 0xD9,        -- not a button: "down" while the pad is a PlayStation one
	pad_block = 0xDA,     -- nor this: asked for while a menu is open with a controller, the
						  -- plugin holds the game's own controls (the next code up, in a
						  -- vehicle: all but the driving; the one after, with the phone out
						  -- there: only getting out). 0 = leave them on
	select = true,        -- set 233: on the game's phone the app's rows are also done by the phone's
						  -- own Select, taken from the game while the app is up (VISE 0.9.1,
						  -- lib\drug_select.luau). false, an older VISE or a refusal: the buttons
						  -- alone, as before
	select_hash = 0xE15DE0A1,   -- what the home screen's Select carries (VISE's own tile pick tests for it)
}

local TAG = "drug_menu: "
CONFIG.language=require("firma_i18n").new(vise,require)

-- PT-BR: drug names stay English in the code (they are keys); on screen they are shown in Portuguese.
-- For text drawn with the mod's own ASCII font: names in Portuguese, accents dropped (pt_ascii).
-- (Kept in one local, the rest inside the block: this file is near its locals limit. Results are
-- remembered, since the page is drawn every frame.)
local pt_ascii
do
	local PT_DRUGS = { Weed = "Maconha", Cocaine = "Cocaína", Acid = "Ácido", Crystal = "Cristal", Shrooms = "Cogumelos",
		Steroids = "Esteroides", Joint = "Baseado" }
	local function pt_names(s)
		if type(s) ~= "string" then
			return s
		end
		s = string.gsub(s, "THC Vapes", "Vapes de THC")
		s = string.gsub(s, "Coke Baggie", "Saquinho de Pó")
		s = string.gsub(s, "Acid Baggie", "Saquinho de Ácido")
		return (string.gsub(s, "%a+", PT_DRUGS))
	end
	local PT_FOLDS = "AAAAAAACEEEEIIIIDNOOOOOxOUUUUYTsaaaaaaaceeeeiiiidnooooo/ouuuuyty"
	local memo, memo_n = {}, 0
	pt_ascii = function(s)
		if type(s) ~= "string" then
			return s
		end
        if CONFIG.language.code~="pt" then s=CONFIG.language.text(pt_names(s)) end
		local m = memo[s]
		if m ~= nil then
			return m
		end
		m = string.gsub(CONFIG.language.code=="pt" and pt_names(s) or s, "\195([\128-\191])", function(c)
			local i = string.byte(c) - 127
			return string.sub(PT_FOLDS, i, i)
		end)
		m = (string.gsub(m, "[\128-\255]", ""))
		if memo_n >= 500 then
			table.clear(memo)
			memo_n = 0
		end
		memo[s], memo_n = m, memo_n + 1
		return m
	end
end

do
	local ok, available = pcall(vise.ui.available)
	if not ok or not available then
		vise.log(TAG .. "the overlay is off: the phone app and the game's lists only")
	end
end

-- ---- Drawing, scaled ----
-- Everything is laid out for scale 1 and drawn S times as big from the corner (OX, OY);
-- colours are written 0 to 255. From scale 2 up the letters are drawn here, from the
-- rectangles in FONT: 95 glyphs (ASCII 32 to 126) on a 5 x 8 grid, two characters a rectangle
-- ("0" + x + 8 * y, then "0" + (width - 1) + 8 * (height - 1)), a "!" after each glyph; GL
-- says where each starts. Made by offline-test\gen_font.py. (drug_ui.luau has the same.)
local FONT = "\z
	!2Pb0!1@3@!1`3`@4P4!2`93X3I2@0T0!09[9<0C0J0Q0X0!1188P8a1;0B0I0R0T0[0d0!11:0A0!A@30:0Z0c0!C@10:0Z0a0!\z
	:PI2@0D0P0T0!:PH4!Q1Z0a0!H4!Y9!<0C0J0Q0X0!8P<P12a2C0J0Q0!2`a290!`412<880K0R0Y0!04a2T8;0B0K0X0!3`P4:0A0H0!\z
	04@3L@a280X0!@HI2a221T890!04Q@<0C0J0!12I2a288<8P8T8!<H12I288a1[0!99Q9!99Q1Z0a0!30:0A0H0Q0Z0c0!@4P4!10:0C0L0S0Z0a0!\z
	12<880K0R0b0!<PJH12P8a280I0!8X<X12Q2!0`12I2a2<8T8!8P12a2<0\\0!0`D@11a1;0[0!0`13a3I2!0`13I2!8PLH12a2J1<0!\z
	0`4`I2!2`12a2!3Xa122X0!0`40;0B0I0R0[0d0!0`a3!0`4`B890;0!0`4`A0J0S0!8P<P12a2!0`12I2<8!8P<H12a1R0[0d0!\z
	0`12I2<8R0[0d0!13`3I288T8!2`04!0X4Xa2!0P4PY0[0b0!0X4XJ@a0c0!0848X8\\8A0C0J0Q0S0!0@4@R@I0K0!04`4<0C0J0Q0X0!\z
	1`21b1!80A0J0S0\\0!3`11a1!2090;0@0D0!`4!10:0C0!LHA2Q2a2X0!0`L@a2B1I0!A2H@a2\\0!4`H@a2A1K0!P4A2a2H@L0!\z
	9X21H2<0!a:DPA2H@!0`LHB1I0!BPa220A0!CPi130B0!0`C0J0Q0Z0c0!2`a210!@PLHJ8A0C0!@PLHB1I0!A2H@L@a2!@XA2L@a2!\z
	DXA2H@a2!@PB1I0L0!`3A2Q2H0\\0!1Xb1@2\\0!DP@Ha1[0!@@D@Y0[0b0!@HDHR8a0c0!@0D0I0K0R0Y0[0`0d0!@8D8Q0S0Z0a0h0!\z
	@4`4K0R0Y0!:8R830I0c0!2`!:8R810K0a0!A0H0J0L0S0!\z
	"
local GL, GN = table.create(95, 0), table.create(95, 0)   -- GN: how many rectangles
do
	local p = 1
	for g = 1, 95 do
		GL[g] = p
		while string.byte(FONT, p) ~= 33 do
			p += 2
		end
		GN[g] = (p - GL[g]) // 2
		p += 1
	end
end
-- FP: screen pixels a dot of the font (0 = the overlay's own letters); ADV: pixels from one
-- letter to the next; TY: how far down a text starts; CW: a letter's width in layout units.
local S, OX, OY, FP, ADV, TY, CW = 1, 0, 0, 0, 7, 0, 7
-- Warped: while WARP is on, layout units are mapped onto four corners of the screen (the
-- phone's display at a slant) by H1 to H8; boxes and dots are then thick lines.
local WARP, WS = false, 1
local H1, H2, H3, H4, H5, H6, H7, H8 = 1, 0, 0, 0, 1, 0, 0, 0
local function W(u, v)
	local w = H7 * u + H8 * v + 1
	return (H1 * u + H2 * v + H3) / w, (H4 * u + H5 * v + H6) / w
end
-- Maps the rectangle (u0, v0) - (u1, v1) onto four corners (clockwise from top left).
local function set_warp(u0, v0, u1, v1, x0, y0, x1, y1, x2, y2, x3, y3)
	local dx1, dx2, sx = x1 - x2, x3 - x2, x0 - x1 + x2 - x3
	local dy1, dy2, sy = y1 - y2, y3 - y2, y0 - y1 + y2 - y3
	local den = dx1 * dy2 - dy1 * dx2
	if math.abs(den) < 1 then
		return false
	end
	local g, h = (sx * dy2 - sy * dx2) / den, (dx1 * sy - dy1 * sx) / den
	local a, b, d, e = x1 - x0 + g * x1, x3 - x0 + h * x3, y1 - y0 + g * y1, y3 - y0 + h * y3
	local du, dv = u1 - u0, v1 - v0
	a, d, g = a / du, d / du, g / du
	b, e, h = b / dv, e / dv, h / dv
	local k0 = 1 - g * u0 - h * v0
	H1, H2, H3 = a / k0, b / k0, (x0 - a * u0 - b * v0) / k0
	H4, H5, H6 = d / k0, e / k0, (y0 - d * u0 - e * v0) / k0
	H7, H8 = g / k0, h / k0
	S, OX, OY, FP, ADV, TY, CW = 1, 0, 0, 1, 6, 3, 6
	WS = math.sqrt(math.abs((x1 - x0) * (y3 - y0) - (y1 - y0) * (x3 - x0)) / (du * dv))
	WARP = true
	return true
end
local function set_scale(s, x, y)
	WARP = false
	S, OX, OY = math.clamp(s, 1, 6), x, y
	FP = S >= 2 and math.floor(S) or 0
	ADV = FP > 0 and 6 * FP or 7
	TY = (13 * S - (FP > 0 and 7 * FP or 13)) / 2
	CW = ADV / S
end
-- The phone's own display: with REAL on, boxes, letters and lines are noted for the plugin,
-- which draws them into a surface on the phone (real_step): 230 wide from 9, 402 high from
-- 27. It keeps what was drawn: only bands that changed are sent (cut starts a band).
local REAL, BANDS, band = false, {}, nil
local DOT = string.format("%04X%04X", 65535 / 230 + 0.5, 65535 / 402 + 0.5)   -- a letter's dot
local function bx(x, y, w, h, c)
	x, y, w, h = (x - 9) / 230, (y - 27) / 402, w / 230, h / 402
	if x < 0 then
		w += x
		x = 0
	end
	if y < 0 then
		h += y
		y = 0
	end
	w, h = math.min(w, 1 - x), math.min(h, 1 - y)
	if w > 0 and h > 0 then
		band[#band + 1] = string.format("%03X%03X%03X%03X%s", x * 4095 + 0.5, y * 4095 + 0.5, w * 4095 + 0.5,
			h * 4095 + 0.5, c)
	end
end
local function cut(y)
	if REAL then
		band = { y }
		BANDS[#BANDS + 1] = band
	end
end
-- The VISE bitmap alphabet is ASCII. Draw diacritics on a separate
-- layer, without changing byte counts used by the renderer or input IDs.
CONFIG.marks={
    Presenca="Presença",Apos="Após",comissao="comissão",Diferenca="Diferença",Diferencas="Diferenças",saidas="saídas",liquido="líquido",Liquido="Líquido",Periodo="Período",atualizacao="atualização",Comissao="Comissão",Comissoes="Comissões",Contratacoes="Contratações",Diarias="Diárias",segurancas="seguranças",Depositos="Depósitos",Bonus="Bônus",
    invasoes="invasões",Preferencias="Preferências",Alteracoes="Alterações",
    precos="preços",beneficios="benefícios",moveis="móveis",Informacao="Informação",padrao="padrão",catalogo="catálogo",Catalogo="Catálogo",pressao="pressão",preco="preço",Ja="Já",Reforca="Reforça",
    imovel="imóvel",Imovel="Imóvel",Decoracoes="Decorações",Protecao="Proteção",Instalacao="Instalação",Preco="Preço",Luz="Luz",Reforco="Reforço",Acoes="Ações",Edicao="Edição",Confirmacao="Confirmação",
    Ultimas="Últimas",So="Só",relatorios="relatórios",previa="prévia",peca="peça",minima="mínima",Reposicao="Reposição",Situacao="Situação",Moveis="Móveis",Decoracao="Decoração",Peca="Peça",pecas="peças",Previa="Prévia",Rotacao="Rotação",Sofa="Sofá",Luminaria="Luminária",Armario="Armário",Televisao="Televisão",Gratis="Grátis",Avancar="Avançar",Alteracao="Alteração",Ultima="Última",vinculo="vínculo",
    posicao="posição",Contratacao="Contratação",Mercadorias="Mercadorias",producao="produção",Iluminacao="Iluminação",Operacao="Operação",Invasao="Invasão",Investigacao="Investigação",Admissao="Admissão",Salarios="Salários",Gestao="Gestão",gestao="gestão",Seguranca="Segurança",operacao="operação",Automacao="Automação",Deposito="Depósito",Cameras="Câmeras",diaria="diária",diario="diário",Salario="Salário",salario="salário",Historico="Histórico",Reputacao="Reputação",Territorio="Território",admissao="admissão",Maximo="Máximo",
    Segurancas="Seguranças",seguranca="segurança",acao="ação",Organizacao="Organização",Funcao="Função",Experiencia="Experiência",Territorios="Territórios",Relacoes="Relações",Producao="Produção",Simbolo="Símbolo",Nivel="Nível",
    Imoveis="Imóveis",imoveis="imóveis",Areas="Áreas",area="área",
    Confianca="Confiança",Pressao="Pressão",ATENCAO="ATENÇÃO",Atencao="Atenção",
    Voce="Você",voce="você",Nao="Não",nao="não",maos="mãos",unico="único",
    Comecar="Começar",laboratorio="laboratório",Laboratorio="Laboratório",
    laboratorios="laboratórios",Fogao="Fogão",fogao="fogão",reforcada="reforçada",
    reforco="reforço",Reforcar="Reforçar",Automatica="Automática",Pe="Pé",pe="pé",
    territorio="território",Territorios="Territórios",territorios="territórios",
    Distancia="Distância",Distancias="Distâncias",Preco="Preço",unidades="unidades",
    Percepcao="Percepção",Relacoes="Relações",Pessima="Péssima",medio="médio",
    unitario="unitário",invasoes="invasões",Preferencias="Preferências",Cenario="Cenário",cenario="cenário",
    simulacao="simulação",opcoes="opções",metricas="métricas",metrico="métrico",
    Cocaina="Cocaína",Acido="Ácido",remedios="remédios",
    Empresario="Empresário",Barao="Barão",preco="preço",Tregua="Trégua",
    acoes="ações",comecar="começar",estoques="estoques",so="só",
    Historico="Histórico",Ultimas="Últimas",visiveis="visíveis",Ja="Já",ja="já",ate="até",proximo="próximo",espaco="espaço",mao="mão",
    Saida="Saída",opcao="opção",Nivel="Nível",nivel="nível",rapido="rápido"
}
local R, T, L
do
	local rect, text, line, k = vise.ui.draw_rect, vise.ui.draw_text, vise.ui.draw_line, 1 / 255
	local sqrt = math.sqrt
	R = function(x, y, w, h, r, g, b, a, round)
		if REAL then
			local c = string.format("%02X%02X%02X%02X", r, g, b, a)
			local q = math.min(round or 0, w / 2, h / 2)
			if q >= 2 and a == 255 then
				-- Rounded: a cross and a box in it.
				bx(x + q * 0.55, y, w - q * 1.1, h, c)
				bx(x, y + q * 0.55, w, h - q * 1.1, c)
				bx(x + q * 0.2, y + q * 0.2, w - q * 0.4, h - q * 0.4, c)
			else
				bx(x, y, w, h, c)
			end
			return
		end
		if WARP then
			-- A thick line along the longer side, as thick as the shorter one.
			local x1, y1, x2, y2, ax, ay, bx, by
			if w >= h then
				local m = y + h / 2
				x1, y1 = W(x, m)
				x2, y2 = W(x + w, m)
				m = x + w / 2
				ax, ay = W(m, y)
				bx, by = W(m, y + h)
			else
				local m = x + w / 2
				x1, y1 = W(m, y)
				x2, y2 = W(m, y + h)
				m = y + h / 2
				ax, ay = W(x, m)
				bx, by = W(x + w, m)
			end
			ax -= bx
			ay -= by
			line(x1, y1, x2, y2, r * k, g * k, b * k, a * k, sqrt(ax * ax + ay * ay))
			return
		end
		rect(OX + x * S, OY + y * S, w * S, h * S, r * k, g * k, b * k, a * k, (round or 0) * S)
	end
    local function accents(x,y,s,r,g,b,a)
        for start,w in s:gmatch("()(%a+)") do
            local mapped=CONFIG.marks[w]
            if not mapped or #mapped==#w then continue end
            local pos=start-1
            for glyph in mapped:gmatch("[%a\195][\128-\191]*") do
                local left=x+pos*6
                pos+=1
                if #glyph==1 then continue end
                local top=y+(glyph:lower()==glyph and glyph~="Á" and glyph~="Ã" and glyph~="Ó" and glyph~="É" and 3 or 1)
                if glyph=="ç" or glyph=="Ç" then
                    R(left+2,y+10,1,1,r,g,b,a)
                    R(left+1,y+11,2,1,r,g,b,a)
                elseif glyph=="ã" or glyph=="õ" or glyph=="Ã" or glyph=="Õ" then
                    R(left,top,1,1,r,g,b,a)
                    R(left+1,top-1,2,1,r,g,b,a)
                    R(left+3,top,2,1,r,g,b,a)
                elseif glyph=="ê" or glyph=="â" or glyph=="ô" then
                    R(left+1,top,1,1,r,g,b,a)
                    R(left+2,top-1,1,1,r,g,b,a)
                    R(left+3,top,1,1,r,g,b,a)
                else
                    R(left+2,top,1,1,r,g,b,a)
                    R(left+3,top-1,1,1,r,g,b,a)
                end
            end
        end
    end
    T = function(x, y, s, r, g, b, a, big)      -- set 222: `big`: twice the size (the phone's own display only)
		s = pt_ascii(s)       -- PT-BR: the font has ASCII only
		if REAL then
            if CONFIG.language.code~="pt" then
                -- Translated phone labels already use the supported glyph set.
            elseif CONFIG.sans then
                s=s:gsub("%a+",CONFIG.marks)
            elseif not big then accents(x,y,s,r,g,b,a) end
			if #s > 0 then
				band[#band + 1] = string.format("T%03X%03X%s%02X%02X%02X%02X %s", math.max(0, x - 9) / 230 * 4095 + 0.5,
					math.max(0, y - 24) / 402 * 4095 + 0.5,
					big and string.format("%04X%04X", 131070 / 230 + 0.5, 131070 / 402 + 0.5) or DOT, r, g, b, a, s)
			end
			return
		end
		r, g, b, a = r * k, g * k, b * k, a * k
		if WARP then
			-- One dot along and one dot down, taken at the middle of the text; every letter
			-- starts where the warp puts it.
			local n = #s
			if n == 0 then
				return
			end
			y += TY
			local ox, oy = W(x + n * 3, y + 3.5)
			local ax, ay = W(x + n * 3 + 1, y + 3.5)
			local bx, by = W(x + n * 3, y + 4.5)
			ax -= ox
			ay -= oy
			bx -= ox
			by -= oy
			local wide, high = sqrt(ax * ax + ay * ay) + 0.25, sqrt(bx * bx + by * by) + 0.25
			for i = 1, n do
				local p = GL[string.byte(s, i) - 31]
				local gx, gy = W(x, y)
				while p do
					local u, v = string.byte(FONT, p, p + 1)
					if u == 33 then
						break
					end
					u -= 48
					v -= 48
					local cu, cv, cw, ch = u % 8, u // 8, v % 8 + 1, v // 8 + 1
					if cw >= ch then
						local m = cv + ch / 2
						cu -= 0.1
						cw += 0.2
						local sx, sy = gx + ax * cu + bx * m, gy + ay * cu + by * m
						line(sx, sy, sx + ax * cw, sy + ay * cw, r, g, b, a, ch * high)
					else
						local m = cu + cw / 2
						cv -= 0.1
						ch += 0.2
						local sx, sy = gx + ax * m + bx * cv, gy + ay * m + by * cv
						line(sx, sy, sx + bx * ch, sy + by * ch, r, g, b, a, cw * wide)
					end
					p += 2
				end
				x += 6
			end
			return
		end
		local px, py = OX + x * S, OY + y * S + TY
		if FP == 0 then
			text(px, py, s, r, g, b, a)
			return
		end
		for i = 1, #s do
			local p = GL[string.byte(s, i) - 31]
			while p do
				local u, v = string.byte(FONT, p, p + 1)
				if u == 33 then
					break
				end
				u -= 48
				v -= 48
				rect(px + u % 8 * FP, py + u // 8 * FP, (v % 8 + 1) * FP, (v // 8 + 1) * FP, r, g, b, a, 0)
				p += 2
			end
			px += ADV
		end
	end
	L = function(x1, y1, x2, y2, r, g, b, a, thick)
		if REAL then
			-- A row of square dabs.
			local t = thick or 1
			local n = math.max(1, math.ceil(math.max(math.abs(x2 - x1), math.abs(y2 - y1)) / (t * 0.6)))
			local c = string.format("%02X%02X%02X%02X", r, g, b, a)
			for i = 0, n do
				bx(x1 + (x2 - x1) * i / n - t / 2, y1 + (y2 - y1) * i / n - t / 2, t, t, c)
			end
			return
		end
		if WARP then
			x1, y1 = W(x1, y1)
			x2, y2 = W(x2, y2)
			line(x1, y1, x2, y2, r * k, g * k, b * k, a * k, (thick or 1) * WS)
			return
		end
		line(OX + x1 * S, OY + y1 * S, OX + x2 * S, OY + y2 * S, r * k, g * k, b * k, a * k, (thick or 1) * S)
	end
end
set_scale(2, 40, 484)   -- until drug_ui.luau says where and how big
local COMPASS = { "norte", "nordeste", "leste", "sudeste", "sul", "sudoeste", "oeste", "noroeste" }
local MODIFIERS = { 0x11, 0xA2, 0xA3, 0x12, 0xA4, 0xA5 } -- Ctrl and Alt
-- PT-BR: ORDERS, STASH, SPOTS, LINE, TURF WARS (the tab bar is laid out for their real length)
CONFIG.locale="pt-BR"
-- Record the installed game language before mapping locale IDs across builds.
do
    local ok,id=pcall(vise.native.call,"LOCALIZATION::GET_CURRENT_LANGUAGE","->i32")
    if ok and type(id)=="number" then
        CONFIG.gameLanguage=id
        vise.log("Firma: game language id "..id)
    end
end
CONFIG.strings={["pt-BR"]={tabs={"Pedidos","Estoque","Pontos","Rede","Areas","Imoveis","Lotes","Gangues","Ajustes","Equipe"},active="Vendendo",idle="Em pausa",
 heat="Pressao",here="Aqui",border="Distancia ate a divisa",zone="Territorios",footer="Setas mover  Enter usar  Esc sair",
 offer="Novo pedido",job="Em andamento"}}
CONFIG.ui=CONFIG.strings[CONFIG.locale] or CONFIG.strings["pt-BR"]
local PAGES = CONFIG.ui.tabs
-- Stable page IDs are also used by the stock, territory and team scripts.
-- Keep the former slot 7 out of the visible order without renumbering them.
CONFIG.pageIds={1,2,3,4,5,6,8,9,10,11}
function CONFIG.pageIndex(id) return table.find(CONFIG.pageIds,id) or 1 end
function CONFIG.adjacent(id,direction)
    return CONFIG.pageIds[(CONFIG.pageIndex(id)-1+direction)%#CONFIG.pageIds+1]
end
local PW, PH = 248, 416                       -- the drawn phone's size, at scale 1
-- On the game's phone the app's page is 230 wide (from 9 to 239) and as tall as that
-- phone's display: from 27 down to PHR - 27.
local PHR = 456
local MODES = { "Fracionar uma", "Fracionar tudo", "Embalar 1 g", "Guardar no laboratorio", "Tirar do laboratorio" }
local VERBS = { "k|break|", "k|all|", "k|pack|", "k|store|", "k|take|" }

-- The kitchen's drugs, in drug_dealer.luau's order.
local NAMES = { "Weed", "Cocaine", "Acid", "Crystal", "MDMA", "Shrooms", "Percocets", "Purple Drank", "THC Vapes",
	"Steroids", "Crack" }   -- the ninth, THC Vapes, is counted in vapes, not grams

-- ---- Icons ----
-- Boxes and lines in a 22 x 22 square, ten numbers a piece: 1,x,y,w,h,r,g,b,a,rounding or
-- 2,x1,y1,x2,y2,r,g,b,a,thickness. (drug_ui.luau has the same list: change both.)
local IC, AT, ic_n = table.create(214, 0), {}, 0
local function def(name, p)
	AT[name] = ic_n + 1
	IC[ic_n + 1] = #p // 10
	ic_n += 1
	for i = 1, #p, 10 do
		local shape = math.floor(p[i + 9] * 4 + 0.5)
		for k = 4, 1, -1 do
			shape = shape * 128 + math.floor(p[i + k] * 2 + 0.5)
		end
		IC[ic_n + 1] = shape * 2 + (p[i] == 1 and 1 or 0)
		IC[ic_n + 2] = ((p[i + 5] * 256 + p[i + 6]) * 256 + p[i + 7]) * 256 + p[i + 8]
		ic_n += 2
	end
end
def("Weed", {
2,11,17,11,21,60,150,60,255,1.6,
2,11,17,4,16,86,196,80,255,1.8,
2,11,17,18,16,86,196,80,255,1.8,
2,11,17,2,10,86,196,80,255,2.2,
2,11,17,20,10,86,196,80,255,2.2,
2,11,17,5,4,86,196,80,255,2.5,
2,11,17,17,4,86,196,80,255,2.5,
2,11,17,11,1,110,220,100,255,3,
})
def("Cocaine", {
1,4,3,14,17,225,235,245,80,3,
2,5,6.5,17,6.5,90,170,255,255,1.5,
1,6,11,10,7.5,250,250,250,255,3,
})
def("Acid", {
1,3,3,16,16,245,236,205,255,2,
1,4.5,4.5,5,5,236,72,153,255,2.5,
1,12.5,4.5,5,5,56,189,248,255,2.5,
1,4.5,12.5,5,5,132,204,22,255,2.5,
1,12.5,12.5,5,5,251,146,60,255,2.5,
2,11,3,11,19,150,140,110,255,1,
2,3,11,19,11,150,140,110,255,1,
})
def("Crystal", {
1,7,5,8,8,125,211,252,70,2,
2,5,8,11,2,125,211,252,255,1.8,
2,11,2,17,8,125,211,252,255,1.8,
2,17,8,11,20,125,211,252,255,1.8,
2,11,20,5,8,125,211,252,255,1.8,
2,5,8,17,8,125,211,252,255,1.4,
2,8.5,8,11,20,186,230,253,255,1,
2,13.5,8,11,20,186,230,253,255,1,
})
def("Molly", {
1,2,7,18,8,244,114,182,255,4,
1,11,7,9,8,245,245,245,255,4,
1,11,7,4,8,245,245,245,255,0,
2,5,9.5,9,9.5,255,255,255,150,1,
})
def("Shrooms", {
1,8.5,10,5,10,235,222,195,255,2,
1,2,3,18,9,201,74,58,255,4.5,
1,5.5,5,3,3,255,255,255,255,1.5,
1,11,4.5,3.5,3.5,255,255,255,255,1.75,
1,15.5,7.5,2,2,255,255,255,255,1,
})
def("Percocets", {
1,2,5,12,12,245,245,245,255,6,
2,4.5,11,11.5,11,170,170,180,255,1.2,
1,11,9,9,9,251,146,60,255,4.5,
})
def("Purple Drank", {
1,6,6,10,14,240,240,245,255,2,
1,7.5,9,7,9.5,147,51,234,255,1.5,
1,5,4,12,3,215,215,225,255,1.5,
2,14,1,12,8,248,113,113,255,1.6,
})
def("Cannabis Vape Oil", {
1,9,1,4,5,60,60,66,255,1,
1,8,6,6,10,234,179,8,240,1,
1,7.5,16,7,4.5,190,190,200,255,1,
})
def("Ecstasy", {
1,3,3,16,16,45,212,191,255,8,
2,11,6.5,11,15.5,255,255,255,255,1.4,
2,6.5,11,15.5,11,255,255,255,255,1.4,
2,7.8,7.8,14.2,14.2,255,255,255,255,1.4,
2,14.2,7.8,7.8,14.2,255,255,255,255,1.4,
})
def("Anabolics", {
1,8,2,6,3.5,160,160,170,255,1,
1,9.5,5.5,3,2.5,200,225,245,200,0,
1,6,8,10,12,200,225,245,110,2,
1,7,12.5,8,6.5,250,204,21,255,1.5,
})
def("MDMA", {
1,2.5,11,8,8,168,85,247,255,2,
1,9.5,7.5,10,11.5,192,132,252,255,2.5,
1,6,4,6,6,233,213,255,255,1.5,
2,12.5,10.5,16,14,255,255,255,190,1,
})
def("THC Vapes", {
1,9,1,4,4,40,40,46,255,1.5,
1,8,5,6,6.5,234,179,8,240,1,
1,8,11.5,6,9.5,71,85,105,255,1.5,
1,10,15,2,2,74,222,128,255,1,
2,15.5,4,18.5,1.5,220,225,235,210,1.4,
})
def("Crack", {
1,3,11,8,7,240,232,205,255,2,
1,11,9,8,9,250,245,225,255,2.5,
1,7,4,7,6,225,215,185,255,2,
})
def("Steroids", {
2,6.5,15.5,14,8,200,225,245,255,4.5,
2,7.5,14.5,11,11,250,204,21,255,2.5,
2,14,8,19.5,2.5,180,180,190,255,1,
2,6.5,15.5,3.5,18.5,160,160,170,255,1.5,
2,2,17,5,20,160,160,170,255,1.75,
})
def("cash", {
1,2,6,18,10,34,160,84,255,2,
1,8,8,6,6,20,110,56,255,3,
})
def("text", {
1,2,3,18,13,250,204,21,255,4,
2,6,15,5,19,250,204,21,255,2,
1,6,8.5,2.4,2.4,30,30,30,255,1.2,
1,9.8,8.5,2.4,2.4,30,30,30,255,1.2,
1,13.6,8.5,2.4,2.4,30,30,30,255,1.2,
})
def("pot", {
1,4,9,14,9,148,163,184,255,2,
2,2,11,4,11,148,163,184,255,2,
2,18,11,20,11,148,163,184,255,2,
2,5,7.5,17,7.5,203,213,225,255,2,
1,9.8,4,2.5,2.5,203,213,225,255,1.2,
})
def("plug", {
1,8,2,6,6,192,132,252,255,3,
1,4,9.5,14,11,168,85,247,255,5,
})
def("pin", {
1,6,3,10,10,96,165,250,255,5,
2,11,12,11,19,96,165,250,255,2,
1,9,6,4,4,20,22,28,255,2,
})
def("chair", {
1,5,3,14,11,91,216,181,255,2,
1,3,10,18,7,46,161,138,255,1,
1,5,17,3,3,91,216,181,255,0,
1,16,17,3,3,91,216,181,255,0,
})
def("upgrade", {
1,3,13,4,6,106,185,247,255,1,
1,9,9,4,10,106,185,247,255,1,
1,15,4,4,15,106,185,247,255,1,
})
def("dot", {
1,8,8,6,6,148,163,184,255,3,
})

-- The controller's buttons, for the app's prompt: Triangle (a PlayStation pad) and Y.
def("tri", {
1,1,1,20,20,255,255,255,255,10,
1,2.5,2.5,17,17,24,24,28,255,8.5,
2,11,6,5.5,15,64,226,160,255,1.75,
2,5.5,15,16.5,15,64,226,160,255,1.75,
2,16.5,15,11,6,64,226,160,255,1.75,
})
def("ybtn", {
1,1,1,20,20,255,255,255,255,10,
1,2.5,2.5,17,17,24,24,28,255,8.5,
2,7,6,11,11,255,200,40,255,2,
2,15,6,11,11,255,200,40,255,2,
2,11,11,11,16.5,255,200,40,255,2,
})

local function icon(at, ox, oy)
	for i = at + 1, at + IC[at] * 2, 2 do
		local shape, colour = IC[i], IC[i + 1]
		local box = shape % 2 == 1
		shape //= 2
		local x = shape % 128 / 2
		shape //= 128
		local y = shape % 128 / 2
		shape //= 128
		local w = shape % 128 / 2
		shape //= 128
		local h = shape % 128 / 2
		local r, g, b, a = colour // 16777216, colour // 65536 % 256, colour // 256 % 256, colour % 256
		if box then
			R(ox + x, oy + y, w, h, r, g, b, a, shape // 128 / 4)
		else
			L(ox + x, oy + y, ox + w, oy + h, r, g, b, a, shape // 128 / 4)
		end
	end
end

-- ---- What the other scripts said ----
local inbox = {}
inbox.units = require("firma_units")
inbox.units.start(vise, false)
--           -- the latest "drug_state" text of each kind, by its first letter
local stash_note = nil
local news = true

pcall(vise.events.on, "drug_state", function(text)
	if type(text) ~= "string" or #text < 2 then
		return
	end
	local kind = string.sub(text, 1, 1)
	if kind ~= "T" and kind ~= "M" then
		inbox[kind] = text
		news = true
	end
end)
pcall(vise.events.on, "drug_stash", function(text)
	stash_note = text
	news = true
end)
-- "ask|x|y|scale" or "here|x|y|scale" from drug_ui.luau: where the kitchen's and the Plug's
-- menus go and how big everything is.
local base_s, base_x, base_y = 2, 40, 300
pcall(vise.events.on, "drug_ui", function(text)
	if type(text) == "string" then
		local x, y, s = string.match(text, "^%a+|(%-?%d+)|(%-?%d+)|([%d.]+)")
		if x ~= nil then
			base_s, base_x, base_y = tonumber(s) or 2, tonumber(x), tonumber(y)
		end
	end
end)

-- ---- State ----
local tick = 0
local open = false         -- one of the three is showing
local kind = 1             -- which: 1 the phone, 2 the kitchen's menu, 3 the Plug's
local page, sel = 1, 1     -- the phone's page, and the row
local mode = 1             -- what U does to a drug in the kitchen: 1 break down one, 2 all, 3 pack
local many = 1
-- Stashing and taking out: the drug whose amount is being chosen (0 = none), the amount, and
-- the ticks a key that changes it has been held.
local pick, amount, turn = 0, 0, 0
local grams = table.create(#NAMES, 0)
local carried = table.create(#NAMES, 0)
local kept = table.create(#NAMES, 0)     -- grams stashed in the kitchen
local in_kitchen, kitchens = false, 0
local plug_placed, plug_near, plug_m, plug_dir = false, false, 0, 1
local plug_lock = false    -- the plugin tells a lock-on to the Plug: his menu opens that way
local ask_plug = false     -- drug_plug.luau asked for the Plug's menu (you locked on and pressed)
local ask_kitchen = false  -- drug_dealer.luau: you pressed the stove's Triangle
local p_name, p_price, p_left, p_count = {}, {}, {}, 0
local dealing, tier_name, sells, next_sells = false, "Vapor", "gramas", ""
local earned, sales, tier_at, next_at = 0, 0, 0, 0
local skip = 0             -- the drugs switched off on the page STASH: 2^(i-1) added for drug i
local offer_on, job_on = false, false
local job_lock = false     -- the order is handed over by locking on to the customer, not with LB + A
-- The text or the order as the phone shows it: who, the money, three lines.
local m_who, m_right, m1, m2, m3 = "", "", "", "", ""
local was = table.create(10, false)   -- keys held last tick, by slot (see pressed)
local use_pad = false      -- the last thing used was the controller: the hints name its buttons
local held = 0             -- ticks I or K has been held, for repeating
local dirty = true
local height, said = 0, -1 -- room a menu takes on the left, and what drug_ui.luau was last told
local ps = false           -- and that controller is a PlayStation one: L1, X and O in the hints
local foot = ""            -- the keys, under the rows
-- The screen, in pixels (0 = not known yet).
local scr_w, scr_h, scr_tries = 0, 0, 0
-- The game's own phone: is it out, its state, how often asking failed in a row (5 = given
-- up: the app then opens anywhere), and how often the log has said so.
local phone_out, phone_state, phone_fails, phone_said = false, -2, 0, 0
-- The phone in your hand (an entity) and its display's corners on the screen, in pixels,
-- clockwise from top left. face_ok: fresh. face_tries: failed finds (20 = given up).
local me, phone_ent, face_ok, face_tries = nil, nil, false, 0
local face = table.create(8, 0)
local face_x, face_y = buffer.create(8), buffer.create(8)
local clock = ""           -- the game's time, as its phone writes it
-- The phone's own display: the surface (-1 = none), the phone it is on, the game's own
-- surface that was on it, failed tries (2 = given up), each band as last sent, the lines to
-- send and how far, ticks to wait, is a list being drawn, and what was last noted.
local rt, rt_ent, rt_was, rt_fail, painted, queue, q_at, q_wait, q_live = -1, nil, -1, 0, {}, {}, 1, 0, false
local gen, p_gen, p_sel, p_clock = 0, -1, 0, ""
local nag, kb = -9999, false   -- when "take out your phone" was last said; O was used
local veh = false          -- in a vehicle: the plugin leaves the driving controls on
local lists, listk = false, false
-- Set 209: whether drug_dealer.luau has said if the game's list can be had (`told`), a menu
-- that waits for that answer (`want`: 2 the kitchen's, 3 the Plug's, until tick `till`), and
-- why a menu is drawn here instead (`why`; logged once a reason, `said`). Kept in `inbox`:
-- this file is at the 200 locals a script may have.
inbox.lw = { told = false, want = 0, till = 0, why = "drug_dealer.luau has not answered", said = "" }
-- Set 233: the phone's own Select for the app's rows (lib\drug_select.luau; false: not there).
inbox.sl = (function()
	local ok, m = pcall(require, "drug_select")
	if ok and type(m) == "table" and type(m.hold) == "function" and type(m.take) == "function" then
		return m
	end
	vise.log(TAG .. "lib\\drug_select.luau is not there: the app's rows read the buttons, as before")
	return false
end)()
-- Set 237 ("burner"): the LINE page's "Drop this number" (lib\drug_burner.luau; false: not there).
inbox.bn = (function()
	local ok, m = pcall(require, "drug_burner")
	if ok and type(m) == "table" and type(m.menu) == "function" then
		return m.menu()
	end
	vise.log(TAG .. "lib\\drug_burner.luau is not there: no \"Drop this number\" row, as before")
	return false
end)()

-- What is drawn; built in rebuild(), only when something changed.
local r_icon, r_label, r_value, r_cmd, r_dim, rows = {}, {}, {}, {}, {}, 0
local note1, note2, note1r, note2r, frac = "", "", "", "", -1

local parts = {}
local function split(text)
	local n = 0
	for piece in string.gmatch(text .. "|", "([^|]*)|") do
		n += 1
		parts[n] = piece
	end
	for i = n + 1, #parts do
		parts[i] = nil
	end
	return n
end

local function money(n)
	local s = tostring(math.floor(n))
	local out = ""
	while #s > 3 do
		out = "," .. string.sub(s, -3) .. out
		s = string.sub(s, 1, -4)
	end
	return "$" .. s .. out
end

-- The first `n` letters of a text, cut between words, and what is left of it. Set 112: also
-- keeps every text on the phone inside it.
local function wrap(s, n)
	s = pt_ascii(s)       -- PT-BR: measured as it is drawn
	if #s <= n then
		return s, ""
	end
	local cut = n
	for i = n + 1, 2, -1 do
		if string.byte(s, i) == 32 then
			cut = i - 1
			break
		end
	end
	return string.sub(s, 1, cut), string.sub(s, cut + (string.byte(s, cut + 1) == 32 and 2 or 1))
end

local function apart()
	return scr_w > 0 or (CONFIG.phone_x >= 0 and CONFIG.phone_y >= 0)
end

-- Is the app on the game's own phone (it opens only while that is out)?
local function real()
	return CONFIG.real_phone == true and phone_fails < 5
end

-- Where what is showing is drawn, and how big.
local function place()
	if kind ~= 1 then
		set_scale(base_s, base_x, base_y)
		return
	end
	local q = CONFIG.phone_quad
	if scr_h > 0 and real() then
		-- On the game's phone: its display's corners, as the game says or as usual.
		if face_ok and set_warp(9, 27, 239, PHR - 27, table.unpack(face)) then
			return
		end
		if type(q) == "table" and #q == 8 and set_warp(9, 27, 239, PHR - 27, q[1] * scr_w, q[2] * scr_h,
			q[3] * scr_w, q[4] * scr_h, q[5] * scr_w, q[6] * scr_h, q[7] * scr_w, q[8] * scr_h) then
			return
		end
	end
	-- A phone of the mod's own, at the bottom right.
	local s = CONFIG.phone_scale > 0 and CONFIG.phone_scale or base_s
	local x, y = CONFIG.phone_x, CONFIG.phone_y
	while scr_h > 0 and s > 1 and PH * s > scr_h - 16 do
		s -= 1
	end
	if x < 0 then
		x = scr_w > 0 and scr_w - (PW + 40) * s or base_x
	end
	if y < 0 then
		y = scr_h > 0 and math.max(8, scr_h - (PH + 20) * s) or base_y
	end
	set_scale(s, x, y)
end

local function phone_find()
	phone_ent = nil
	local N = vise.native.call
	local okm, model = pcall(N, "MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u32", me)
	for _, name in { "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND" } do
		local ok, e = pcall(N, name, "h->h", me)
		if ok and e and vise.native.handle_valid(e) then
			local ok2, m = pcall(N, "ENTITY::GET_ENTITY_MODEL", "h->u32", e)
			if ok2 and okm and m == model and type(m) == "number" and m ~= 0 then
				phone_ent = e
				return
			end
		end
	end
	if veh then     -- set 59: not counted in a vehicle (that would give up for good)
		if not was.vph then
			was.vph = true
			vise.log(TAG .. "in a vehicle the phone is in neither hand: the app is drawn where the display usually is")
		end
		return
	end
	face_tries += 1
	if face_tries == 20 then
		vise.log(TAG .. "the game does not say where the phone is: the app is drawn where the display usually is")
	end
end

-- Where the four corners of the phone's display are on the screen right now.
local function phone_track()
	face_ok = false
	local d = CONFIG.phone_face
	if scr_h <= 0 or me == nil or type(d) ~= "table" or #d ~= 5 or face_tries >= 20 then
		return
	end
	if phone_ent == nil or not vise.native.handle_valid(phone_ent) then
		-- Probe immediately on launch, then keep the usual retry budget.
		if not inbox.firstProbe and tick % 10 ~= 0 then
			return
		end
		inbox.firstProbe = false
		phone_find()
		if phone_ent == nil then
			return
		end
	end
	local N = vise.native.call
	for i = 0, 3 do
		local ok, x, y, z = pcall(N, "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", phone_ent,
			(i == 0 or i == 3) and d[1] or d[2], d[5], i < 2 and d[4] or d[3])
		if not ok or type(x) ~= "number" then
			phone_ent = nil
			return
		end
		local ok2, on = pcall(N, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z, face_x, face_y)
		if not ok2 or on ~= true then
			return
		end
		local fx, fy = buffer.readf32(face_x, 0), buffer.readf32(face_y, 0)
		if not (fx > -0.5 and fx < 1.5 and fy > -0.5 and fy < 1.5) then
			return
		end
		face[i * 2 + 1], face[i * 2 + 2] = fx * scr_w, fy * scr_h
	end
	-- Only a display of some size, the right way up, counts.
	face_ok = face[3] - face[1] > scr_w * 0.03 and face[8] - face[2] > scr_h * 0.08
end

-- Is the game's phone out? IS_PED_RUNNING_MOBILE_PHONE_TASK and its state (-1 away, 9 up).
-- In a vehicle the state alone will do: up is out, whatever the task says.
local function phone_look()
	local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
	if not ok or not vise.native.handle_valid(ped) then
		me = nil
		return
	end
	me = ped
	local ok1, task = pcall(vise.native.call, "PED::IS_PED_RUNNING_MOBILE_PHONE_TASK", "h,b->b", ped, false)
	local ok2, state = pcall(vise.native.call, "MOBILE::_GET_MOBILE_PHONE_STATE_FOR_PED", "h->i32", ped)
	if not ok1 or not ok2 or type(state) ~= "number" then
		phone_fails += 1
		if phone_fails == 5 then
			dirty = true
			vise.log(TAG .. "the game does not say whether its phone is out: the app opens anywhere, on a phone of its own")
		end
		return
	end
	phone_fails = 0
	local ok3, foot = pcall(vise.native.call, "PED::IS_PED_ON_FOOT", "h->b", ped)
	veh = ok3 and foot == false
	-- Set 60 ("it still dont work in cars or bikes"): in a vehicle the state reads -1 a moment
	-- after the phone comes up, while its task runs on: there it stays out until the task ends.
	local out = (state >= 0 and task == true) or (veh and (state == 9 or (task == true and phone_out)))
	-- Set 196f ("sometimes the app doesnt open": the log showed the tile picked ten times in a
	-- row while this still read the phone as away, state -1 all along): a pick of the phone's own
	-- tile proves the phone is out. CONFIG.picked is the tick of that pick ("app" event below): out
	-- for a second whatever the game says, then for as long as the phone task runs.
	local pk = CONFIG.picked
	if pk ~= nil then
		if not out then
			if CONFIG.pick_said ~= pk and phone_said < 60 then
				CONFIG.pick_said = pk
				local g = vise["gameui"]       -- (spelt so that the offline rig adds no stand-in for it)
				local oko, vo = false, nil
				if type(g) == "table" and type(g.phone) == "table" and type(g.phone.is_open) == "function" then
					oko, vo = pcall(g.phone.is_open)
				end
				vise.log(TAG .. "the tile was picked while the game's phone read as away (state " .. state .. ", phone task "
					.. tostring(task) .. (veh and ", in a vehicle" or ", on foot") .. ", VISE says open " .. tostring(oko and vo) .. "): taken as out")
			end
			out = tick - pk < 30 or (task == true and phone_out)
		end
		if not out then
			CONFIG.picked = nil
		end
	end
	if state ~= phone_state or out ~= phone_out then
		if phone_said < 40 then
			phone_said += 1
			vise.log(TAG .. "the game's phone is " .. (out and "out" or "away") .. " (state " .. state
				.. (task == true and "" or ", no phone task") .. (veh and ", in a vehicle)" or ")"))
		end
		phone_state = state
		if out ~= phone_out then
			phone_out, dirty = out, true
		end
	end
end

local function read_clock()
	local ok, h = pcall(vise.native.call, "CLOCK::GET_CLOCK_HOURS", "->i32")
	local ok2, m = pcall(vise.native.call, "CLOCK::GET_CLOCK_MINUTES", "->i32")
	if ok and ok2 and type(h) == "number" and type(m) == "number" then
		clock = m > 0 and string.format("%dh%02d", h % 24, m) or string.format("%dh", h % 24)      -- PT-BR: 24-hour clock ("21h", "21h30")
	end
end

-- The screen's size, from the game. Asked now and then: it changes with the window.
local function screen()
	local bw, bh = buffer.create(8), buffer.create(8)
	local ok = pcall(vise.native.call, "GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION", "buf,buf->", bw, bh)
	local w, h = buffer.readi32(bw, 0), buffer.readi32(bh, 0)
	if ok and w >= 640 and w <= 16384 and h >= 480 and h <= 8640 then
		if w ~= scr_w or h ~= scr_h then
			scr_w, scr_h, dirty = w, h, true
			vise.log(TAG .. "the screen is " .. w .. " x " .. h)
		end
	else
		scr_tries += 1
		if scr_tries == 3 then
			vise.log(TAG .. "the game does not say how big the screen is: the phone is drawn on the left"
				.. " (or set phone_x and phone_y in this file)")
		end
	end
end

local function read_plug()
	local text = inbox.P
	if text ~= nil then
		inbox.P = nil
		split(text)
		plug_placed, plug_near = parts[2] ~= "0" and parts[2], parts[3] == "1"
		plug_m, plug_dir = tonumber(parts[4]) or 0, tonumber(parts[5]) or 1
		plug_lock = parts[6] == "1"
	end
	text = inbox.S
	if text ~= nil then
		inbox.S = nil
		p_count = 0
		p_name.who = string.match(text, "^S?|?@([^,]*)")      -- set 182: which plug (kept in p_name: no new outside variable, it costs memory)
		for name, price, left in string.gmatch(text, "([^:,|]+):(%d+):(%d+)") do
			p_count += 1
			p_name[p_count], p_price[p_count], p_left[p_count] = name, tonumber(price), tonumber(left)
		end
	end
end

-- "3,0,1,..." into a list of eight numbers.
local function numbers(text, into)
	local i = 0
	for n in string.gmatch(text or "", "%d+") do
		i += 1
		if i <= #into then
			into[i] = tonumber(n) or 0
		end
	end
end

-- (Small functions on purpose: see the note in drug_ui.luau and offline-test\who.sh.)
local function read_kitchen()
	if type(stash_note) == "string" then
		for i, name in NAMES do
			grams[i] = tonumber(string.match(stash_note, name .. "=(%d+)")) or 0
		end
	end
	stash_note = nil
	local text = inbox.K
	if text ~= nil then
		inbox.K = nil
		split(text)
		in_kitchen, kitchens = parts[2] == "1", tonumber(parts[3]) or 0
		inbox.in_house = (tonumber(parts[6]) or 0) > 100      -- set 174: in a trap house of yours (a field: the chunk has no locals left)
		numbers(parts[4], carried)
		numbers(parts[5], kept)
	end
end

-- A customer's text ("O"), the order under way ("J"): also as the phone shows them.
local STAGE = { "Siga o marcador.", "Esta te esperando: entregue.", "Desca e va ate o cliente.",
	"Vindo ate o seu carro.", "Mire no cliente pra vender.", "No seu carro: entregue." }
-- Set 166 ("sell lean per set thats what it should be called not grams", "one set should cost 90"):
-- Purple Drank is counted in sets. The other scripts say "5 g of Purple Drank"; it is shown as
-- "5 deuces of Purple Drank" ("1 deuce of ...", and "12 deuces left"); set 168: deuces, was sets.
local function sets(text)
	if string.find(text, "Purple Drank", 1, true) == nil then
		return text
	end
	-- PT-BR: the other scripts say "5 g de Purple Drank" and "12 g restantes" (shown as doses).
	text = string.gsub(text, "(%d+) g de Purple Drank", function(n) return n .. (n == "1" and " dose" or " doses") .. " de Purple Drank" end)
	text = string.gsub(text, "(%d+) g restantes", function(n) return n .. (n == "1" and " dose restante" or " doses restantes") end)
	return text
end

local function read_orders()
	local text = inbox.O
	if text ~= nil then
		inbox.O, inbox.rawOffer = nil, text
		offer_on = split(text) >= 7
		if offer_on then
			if was.okey ~= parts[2] .. "|" .. parts[3] then      -- set 238: a new text: when it came
				was.okey, was.o_at = parts[2] .. "|" .. parts[3], inbox.secs()
			end
			inbox.quotePrice=tonumber(parts[5]) or 0
            if inbox.estimateKey~=parts[8] then inbox.estimate=nil end
            inbox.estimateKey=parts[8]
            if parts[8] then pcall(vise.events.emit,"firma_estimate",parts[8]) end
            m_who, m_right, m1 = parts[2], money(tonumber(parts[5]) or 0), inbox.units.text(parts[4])
			m2, m3 = wrap(inbox.units.text(parts[3]), 34)
			m3 = wrap(m3, 34)
		else
			was.okey = nil
			inbox.J = inbox.J or inbox.lastJ        -- the order under way shows again
		end
	end
	text = inbox.J
	if text ~= nil then
		inbox.J, inbox.lastJ = nil, text
		job_on = split(text) >= 7
		job_lock = job_on and parts[6] == "4"
		if job_on and not offer_on then
			m_who, m_right = parts[2], money(tonumber(parts[5]) or 0)
			m1 = inbox.units.qty(tonumber(parts[3]) or 0, parts[4]) .. " de " .. parts[4]
			m2 = STAGE[(tonumber(parts[6]) or 0) + 1] or ""
			if parts[8] == "w" and parts[6] == "0" then        -- set 200: a walk-up on his way
				m2 = "Vindo ate voce."
			end
			m3 = parts[7] == "1" and "Entregando..." or "Pago na entrega."
		end
	end
end

local function read_notes()
	news = false
	dirty = true
	read_kitchen()
	read_plug()
	local text = inbox.D
	if text ~= nil then
		inbox.D = nil
		split(text)
		dealing = parts[2] == "1"
		earned, sales = tonumber(parts[4]) or 0, tonumber(parts[5]) or 0
		tier_at, next_at = tonumber(parts[6]) or 0, tonumber(parts[7]) or 0
        inbox.career=parts[17] and {rank=parts[12],name=parts[13],score=tonumber(parts[14]),base=tonumber(parts[15]),goal=tonumber(parts[16]),trust=parts[17]} or nil
		tier_name, sells, next_sells = parts[8] or "", parts[9] or "", parts[10] or ""
		skip = tonumber(parts[11]) or 0
	end
	text = inbox.Q
	if text ~= nil then
		inbox.Q = nil
		local t = string.split(text, "|")
		inbox.times = string.split(t[2] or "", ",")
		inbox.queue = table.move(t, 3, #t, 1, {})
	end
	text = inbox.L
	if text ~= nil then
		-- Kept as inbox.list (no room for one more name at the top of this file).
		inbox.L = nil
		local line = {}
		for who, loy, drug, n in string.gmatch(text, "([^|,:]+):(%d+):([^,:]+):(%d+)") do
			table.insert(line, { who, tonumber(loy), drug, n })
		end
		inbox.list = line
		table.sort(line, function(a, b)
			return a[2] > b[2]
		end)
	end
	read_orders()
end

-- Set 237 (customers on tick): the LINE page's "Owes you" rows are lib\drug_tick.luau's (false: not
-- there, or switched off there: the page is as it was). Kept in `inbox`, as the others.
inbox.tk = (function()
	local ok, m = pcall(require, "drug_tick")
	if ok and type(m) == "table" and type(m.menu) == "function" then
		ok, m = pcall(m.menu)
		if ok then
			return m or false
		end
	end
	vise.log(TAG .. "no Owes you list: scripts\\lib\\drug_tick.luau " .. tostring(m))
	return false
end)()

-- ---- Building the rows ----
-- A hint as a PlayStation pad names its buttons: every LB, A and B standing alone.
local function P(s)
	return ps and (string.gsub(s, "%f[%w]%u%u?%f[%W]", { LB = "L1", A = "X", B = "O" })) or s
end

-- `dim` greys the row out: nothing to do there right now.
local function row(at, label, value, cmd, dim)
	if type(value) == "string" then
		value = inbox.units.text(sets(value))
	end
	label = inbox.units.text(label)
	rows += 1
	r_icon[rows], r_label[rows], r_value[rows], r_cmd[rows], r_dim[rows] = at, label, value, cmd, dim == true
end

-- The phone, ORDERS: how you stand, dealing on or off, the text or the order. Set 87, turf:
-- the page TURF WARS instead, the rows from the other scripts whose name starts with "#".
local function page_orders(turf)
    local district,nearest
    for name,price,can,word in string.gmatch(turf and inbox.C or "", "#([^|:]+):(%d+):(%d):(%a+)") do
        local label=name
        local value=can=="2" and price.." m" or can=="3" and price.." d" or money(tonumber(price))
        if word:match("^t[a-v]$") and can=="2" then
            if name:sub(1,5)=="Aqui " then
                label=name:sub(6)
                district=label
                value=CONFIG.ui.here
            elseif not nearest then nearest=value end
        end
        row(AT.pin,label,value,"p|"..word,can=="0" or can=="3")
    end
    if turf then
        note1,note1r=district or CONFIG.ui.zone,district and CONFIG.ui.here or ""
        note2,note2r=district and "Detalhes do territorio" or CONFIG.ui.border,district and (use_pad and P("A") or "Enter") or nearest or "--"
        return
    end
	note1, note1r = tier_name, money(earned)
	note2 = sales .. (sales == 1 and " venda" or " vendas")
	if next_at > 0 then
		note2r = next_sells .. " em " .. money(next_at)
		frac = math.clamp((earned - tier_at) / math.max(1, next_at - tier_at), 0, 1)
	else
		note2r, frac = "topo do jogo", 1
	end
	if inbox.career then
        local c=inbox.career
        local progress=c.goal>0 and math.clamp((c.score-c.base)/(c.goal-c.base),0,1) or 1
        local title="Nv "..c.rank.." "..c.name
        local value=c.score..(c.goal>0 and "/"..c.goal or "")
        note1,note2,note2r,frac=title,"Respeito",value,progress
    elseif type(inbox.Y) == "string" then       -- set 237: how people talk about you, no dollars to the next
		local a, b = string.match(inbox.Y, "^Y|([^|]*)|([^|]*)")
		note1, note2r, frac = a or tier_name, b or "", -1
	end
	local yes, no = use_pad and P("LB+A") or "Y", use_pad and P("LB+B") or "N"
	local take = (use_pad and CONFIG.take_lone ~= false) and P("A") or yes      -- set 238
	row(AT.text, dealing and "Parar de vender" or "Comecar a vender", dealing and "ON" or "OFF", "o|deal")
	-- Set 200 ("select on the app post up"): drug_orders.luau says "U|<posted 0/1>|<on your corner 0/1>".
	local posted = string.sub(inbox.U or "", 3, 3) == "1"
	row(AT.pin, posted and "Parar de fazer ponto" or "Fazer ponto", posted and (string.sub(inbox.U, 5, 5) == "1" and "ESQUINA" or "ON") or "OFF", "o|post")
	local h = inbox.lh or 2
	if offer_on then
		row(AT.cash, "Aceitar agora", take, "o|yes")
        if inbox.estimate and inbox.estimate>0 then
            local result=inbox.quotePrice-inbox.estimate
            row(AT.cash,"Lucro previsto",(result<0 and "-" or "")..money(math.abs(math.floor(result+0.5))))
            row(AT.dot,"Retorno no custo",math.floor(result*100/inbox.estimate+0.5).."%")
        else row(AT.dot,"Custo do pedido","Indisponivel") end
		row(AT.pin, "Agendar para " .. ((inbox.times or {})[h] or "depois"), "+" .. h .. " h", "o|later|" .. h)
		row(AT.dot, "Outro horario", "", "ui|later")
		row(AT.dot, "Ignorar", no, "o|no")
	elseif job_on then
		row(AT.cash, "Entregar", (job_lock and use_pad) and "" or yes, "d|hand")
		row(AT.pin, "Marcar no mapa de novo", "", "d|way")
		row(AT.dot, "Cancelar o pedido", no, "d|cancel")
	end
	-- Your other orders: picking one starts it (when it is time).
	for i, e in inbox.queue or {} do
		local who, drug, _, when, m = string.match(e, "^(.-);(.-);(.-);(.-);(%d+)")
		if who ~= nil then
			row(AT[drug] or AT.cash, who, when .. "  " .. m .. " m", "o|go|" .. i)
		end
	end
	for name, price, can, word in string.gmatch(inbox.C or "", "|([^#@|:][^|:]*):(%d+):(%d):(%a+)") do
		-- set 189v: imports are here too; their "2" rows are metres or minutes, as on SPOTS
		row(AT.cash, name, can == "2" and price .. " m" or money(tonumber(price)), "p|" .. word, can == "0")
	end
end

-- The phone, STASH: the grams on you, and which drugs customers may ask for.
local function page_stash()
	local on = 0
	for i = 1, #NAMES do
		if skip // 2 ^ (i - 1) % 2 < 1 then
			on += 1
		end
	end
	note1, note1r = "Com voce", on .. " de " .. #NAMES .. " ligadas"
	note2 = "Clientes so pedem o que esta ON."
	row(AT.dot, "Unidades de peso", inbox.units.us and "oz / lb / ton" or "g / kg / t", "ui|units")
	row(AT.dot, on == #NAMES and "Desligar todas" or "Ligar todas", "", "o|sell|0")
	for i, name in NAMES do
		local off = skip // 2 ^ (i - 1) % 2 >= 1
		row(AT[name], name, inbox.units.qty(grams[i],name) .. "   " .. (off and "OFF" or " ON"), "o|sell|" .. i, off)
	end
    row(AT.pot,"Consultar lotes",tostring(#inbox.panel.lots),"ui|goto|8")
end

-- The phone, SPOTS: your kitchens and where the Plug stands.
local function page_spots()
	note1 = kitchens .. (kitchens == 1 and " laboratorio" or " laboratorios")
	note1r = in_kitchen and "num laboratorio" or ""
	if not plug_placed then
		note2 = "O Fornecedor ainda nao tem ponto."
	elseif plug_near then
		note2 = "Voce esta com o Fornecedor."
	else
		note2 = "O Fornecedor: " .. plug_m .. " m ao " .. (COMPASS[plug_dir] or "norte")
	end
	row(AT.pot, in_kitchen and "Remover este laboratorio" or "Montar lab aqui", (in_kitchen or inbox.in_house) and "" or "so na boca", "k|mark",
		not (in_kitchen or inbox.in_house))
	if plug_placed ~= "2" then
		row(AT.plug, plug_placed and "Trazer o Fornecedor pra ca" or "Colocar o Fornecedor aqui", "", "p|place")
	end
	if plug_placed then
		row(AT.pin, "Marcar o Fornecedor no mapa", "", "p|way")
	end
    for name,n,can,word in string.gmatch(inbox.C or "", "@([^|:]+):(%d+):(%d):(%a+)") do
        if not word:match("^th%l$") and not word:match("^tlight") and not word:match("^tboost") then
            row(AT.pot,name,can=="2" and n.." m" or can=="3" and "aqui" or money(tonumber(n)),"p|"..word,can=="0")
        end
    end
end

inbox.panel=require("firma_panel").new(vise,function() dirty=true end,inbox.units,NAMES,money,AT)
inbox.candidates=require("firma_candidates").new(vise,function() dirty=true end)
inbox.team=require("firma_team").new(vise,function() dirty=true end,inbox.panel,inbox.candidates,AT,money)
function inbox.panel.balances()
    local street,gap=0,0
    for _,a in ipairs(inbox.team.vendors or {}) do
        street+=tonumber(a[8]) or 0
        gap+=math.abs(tonumber(a[18]) or 0)
    end
    local homes,delta=inbox.office.cash()
    return street,homes,gap+delta
end
pcall(vise.events.on,"firma_estimated",function(s)
    local key,cost=s:match("^([^|]+)|(.+)$")
    if key==inbox.estimateKey then inbox.estimate=tonumber(cost);dirty=true end
end)
inbox.panel.book=require("firma_ledger").new(vise,inbox.panel,function() dirty=true end,money,AT,inbox.units)
inbox.panel.chronicle=require("firma_chronicle").new(vise,inbox.panel,money)
inbox.panel.mail=require("firma_mail").new(vise,inbox.panel,function() dirty=true end,money)
inbox.panel.mail.chronicle=inbox.panel.chronicle
inbox.office=require("firma_office").new(vise,inbox.panel,function() dirty=true end,inbox.candidates,require("firma_business"),money,AT)
inbox.desk=require("firma_desk").new(vise,inbox.panel,inbox.office,money,CONFIG.desk_key)
inbox.panel.language=CONFIG.language
inbox.panel.tr=CONFIG.language.text
function inbox.panel.changeLanguage()
    local code=CONFIG.language.code
    local ok,guide=pcall(require,code=="pt" and "firma_guide" or "firma_guide_"..code)
    inbox.desk.guide=ok and guide or require("firma_guide")
    inbox.desk.bookmark=1
    dirty=true
end
inbox.panel.changeLanguage()
inbox.living=require("firma_living").new(vise,inbox.panel,inbox.office.biz)
inbox.panel.living=inbox.living
inbox.panel.personal=require("firma_personal").new(vise,inbox.panel,inbox.office,money,require("firma_armored"),require("firma_bodyguard"))
inbox.office.biz.police=require("firma_police").new(vise)
inbox.office.shipments=require("firma_fleet").new(inbox.office.biz,inbox.panel)
inbox.office.decor=require("firma_decor").new(vise,inbox.office.biz,inbox.panel,function() dirty=true end)
inbox.office.routes=require("firma_routes").new(vise,inbox.office.biz,function() dirty=true end)
inbox.office.regions=require("firma_regions").new(vise,inbox.office.biz,function() dirty=true end)
inbox.shelf=require("firma_shelf").new(vise,inbox.panel,inbox.office,grams)
inbox.visits=require("firma_visits").new(vise,inbox.office.biz,inbox.panel)
inbox.presence=require("firma_presence").new(vise,inbox.office.biz,inbox.panel,function() dirty=true end,
    require("firma_allies").new(vise,require("firma_presence").matches),
    require("firma_field").new(vise,inbox.panel,inbox.office,grams),inbox.visits,inbox.office.decor,inbox.team.uniformModel)
inbox.team.attach(inbox.presence)
inbox.desk.team=inbox.team
inbox.desk.corners=require("firma_corners").new(vise,inbox.panel,money)
inbox.desk.stock=require("firma_stock").new(vise,inbox.panel,inbox.office,inbox.desk.corners,grams)
function inbox.employeePage()
    local chosen=inbox.chosen
    inbox.chosen=nil
    if not chosen or tick>chosen.untilTick then return end
    local s=inbox.office.biz.get(chosen.k)
    if not s or not s.open then return end
    for i,w in ipairs(s.staff) do
        if w.id~=chosen.id or not w.active then continue end
        page,sel=inbox.panel.move(page,sel,6)
        for j,h in ipairs(inbox.panel.homes) do if h[1]==s.k then sel=j end end
        sel=inbox.panel.detail(s.k,sel)
        sel=inbox.office.act("biz|"..s.k.."|view|main",1,tick)
        sel=inbox.office.act("biz|"..s.k.."|view|staff",s.alert>0 and 4 or 3,tick)
        sel=inbox.office.act("biz|"..s.k.."|view|worker|"..w.id,i+1,tick)
        dirty=true
        return
    end
end
pcall(vise.events.on,"drug_state",function(s)
    if (inbox.desk.active or open and kind==1) and type(s)=="string" and s:sub(1,2)=="M|" and not inbox.panel.ask then
        inbox.panel.notice(s:sub(3),tick)
    end
end)
-- The phone, LINE: who has your number, their drug, loyalty (0 to 10) and what they bought.
local function page_line()
	if inbox.tk then inbox.tk.rows(inbox.Z, row, AT.cash, money) end      -- set 237: "Owes you", when somebody does
	local line = inbox.list or {}
	note1, note1r = "Seus clientes", #line .. (#line == 1 and " pessoa" or " pessoas")
	note2, note2r = "Lealdade 5+ nunca te rouba.", ""
	if inbox.bn then     -- set 237: a new number (shown once drug_orders.luau says it can be had)
		inbox.bn.row(row, AT, inbox, tick, money)
	end
	if #line == 0 then
		row(AT.dot, "Ofereca amostras", "", nil, true)
	end
	if inbox.sd == nil then        -- set 237 (loyalty): a word for the number (lib\drug_loyalty.luau)
		local ok, m = pcall(require, "drug_loyalty")
		inbox.sd = ok and type(m) == "table" and type(m.row) == "function" and m.CONFIG.on and m or false
		if not (ok and type(m) == "table" and not inbox.sd) then vise.log("drug_menu: standing: LINE shows " .. (inbox.sd and "words" or "the number, as before (no lib\\drug_loyalty.luau)")) end
	end
	note2 = inbox.sd and inbox.sd.note or note2
    if inbox.career then note2,note2r="Confianca "..inbox.career.trust.."/100",sales.." vendas" end
    row(AT.pin,"Gangues conhecidas",tostring(#inbox.panel.gangs),"ui|goto|9")
	for _, c in line do
		row(AT[c[3]] or AT.dot, c[1], inbox.sd and inbox.sd.row(c[4], c[2]) or c[4] .. (c[4] == "1" and " compra   " or " compras  ") .. c[2] .. "/10", nil, c[2] < 2)
	end
end

-- The kitchen's own menu.
local function page_kitchen()
	note1 = "Com voce, guardado aqui (seguro se morrer), na mao."
	note2 = "Fracione oncas, embale baseados e saquinhos, guarde."
	if pick > 0 then
		note2 = "Quanto de " .. NAMES[pick] .. (mode == 4 and " guardar" or " tirar") .. "? Ajuste e aperte "
			.. (use_pad and P("A") or "Enter") .. "."
	end
	row(AT.pot, (use_pad and P("A") or "Enter") .. " numa droga faz", MODES[mode], "ui|mode")
	row(AT.pin, "Remover este laboratorio", "", "k|mark")
	for i, name in NAMES do
		local g = i == 9 and "" or i == 8 and " doses" or " g"      -- set 166: Purple Drank in sets (set 168: deuces)
		if i == pick then
			row(AT[name], name, "< " .. inbox.units.qty(amount,name) .. " / " .. inbox.units.qty(mode == 4 and grams[i] or kept[i],name) .. " >", VERBS[mode] .. i)
		else
			row(AT[name], name, inbox.units.qty(grams[i],name) .. "   " .. inbox.units.qty(kept[i],name) .. " no lab   " .. carried[i] .. " na mao", VERBS[mode] .. i,
				grams[i] == 0 and carried[i] == 0 and kept[i] == 0)
		end
	end
end

-- The Plug's own menu.
local function page_plug()
	note1 = (p_name.who or "O Fornecedor") .. " repoe todo dia, mais conforme sua fama cresce."
	note2 = "Pago com o dinheiro que voce carrega."
	row(AT.cash, CONFIG.bulk.label(many), (use_pad and P("A") or "Enter"), "ui|many")
	for i = 1, p_count do
		if p_price[i] > 0 then      -- set 182: 0 = this plug does not sell it
			local n = CONFIG.bulk.count(many,p_left[i])
			row(AT[p_name[i]] or AT.dot, p_name[i].." "..n.."x", CONFIG.bulk.qty(inbox.units,p_name[i],n).." "..money(p_price[i]*n), "p|buy|" .. i .. "|" .. n, p_left[i] == 0)
		end
	end
end

inbox.destinations={"Entregas","O que carrego","Onde comprar","Contatos","Territorios","Gerir bocas","Qualidade","Rivais","Preferencias","Contratar"}
function inbox.qualityColor(q)
    return q>=85 and {84,230,153} or q>=70 and {255,214,82} or {255,105,105}
end
function inbox.dashboard()
    local street,homes,gap=inbox.panel.balances()
    local active,total=inbox.office.sellers()
    local low=0
    for _,a in ipairs(inbox.team.vendors or {}) do
        total+=1
        if a[5]=="Vendendo" then active+=1 end
        if (tonumber(a[19]) or 100)<20 then low+=1 end
    end
    local profit,partial=inbox.panel.book.daily()
    note1,note1r="A recolher",money(street+homes)
    note2=partial and "Lucro parcial hoje" or "Lucro hoje"
    note2r=profit and ((profit<0 and "-" or "")..money(math.abs(profit))) or "Sem custo"
    inbox.teamSummary="Vendedores "..active.."/"..total..(low>0 and "   Repor "..low or " ativos")
    frac=-1
    return gap
end
function inbox.startDashboard()
    inbox.quick=nil
    inbox.quick,sel=sel,1
    inbox.quickFocus="quick|1"
end
function inbox.shortcuts()
    if inbox.quick then sel,inbox.quick=inbox.quick,nil
    else
        inbox.quick,sel=sel,CONFIG.pageIndex(page)
        inbox.quickFocus="quick|"..page
    end
    inbox.panel.message,inbox.panel.ask,dirty=nil,nil,true
end
local function rebuild()
	dirty = false
	rows = 0
	note1r, note2r, frac = "", "", -1
	if kind == 1 then
		foot = use_pad and P("Direcional mover  A usar  B sair") or CONFIG.ui.footer
	else
		foot = use_pad and P("MOVER  Direcional        ESCOLHER  A        FECHAR  B")
			or "SETAS mover    ENTER usar    ESC sair"
	end
	if pick > 0 then
		local max = ((open or inbox.desk.active) and kind == 2 and mode >= 4) and (mode == 4 and grams[pick] or kept[pick]) or 0
		if max < 1 then
			pick = 0
		else
			amount = math.clamp(amount, 1, max)
			foot = use_pad and P("QUANTIA  Direcional (cima/baixo 10)     OK  A     VOLTAR  B")
				or "SETAS ajustar   ENTER OK   BACKSPACE voltar   ESC sair"
		end
	end
	if kind == 2 then
		page_kitchen()
	elseif kind == 3 then
		page_plug()
	elseif inbox.quick then
        local focus=inbox.quickFocus or r_cmd[sel]
        inbox.quickFocus=nil
        local gap=inbox.dashboard()
        local here,name=inbox.panel.here()
        for index,label in ipairs(PAGES) do
            row(index==6 and AT.chair or index==3 and AT.pin or index==1 and AT.text or AT.dot,label,inbox.destinations[index],"quick|"..CONFIG.pageIds[index])
            if index==1 then
                if here then row(AT.chair,"Aqui / "..name,"Abrir","localhome|"..here) end
                row(AT.cash,gap>0 and "Revisar caixa" or "Financeiro","Vendas e DRE","dre|summary|all")
            end
        end
        if focus then
            for i=1,rows do
                if r_cmd[i]==focus then sel=i;break end
            end
        end
    elseif page == 1 then
        page_orders()
	elseif page == 2 then
		page_stash()
	elseif page == 3 then
		page_spots()
	elseif page == 4 then
        page_line()
    elseif page==6 and inbox.panel.book.active() then
        note1,note1r,note2,note2r=inbox.panel.book.build(row)
    elseif page==6 and inbox.office.active() then
        note1,note1r,note2,note2r=inbox.office.build(row)
    elseif page==11 then
        note1,note1r,note2,note2r=inbox.team.build(row)
        frac=-1
    elseif page == 6 or page>=8 then
        local f
        note1,note1r,note2,note2r,f=inbox.panel.build(page,row,inbox.in_house or in_kitchen,in_kitchen)
        frac=f or -1
        if page==6 and not inbox.panel.view then row(AT.cash,"Financeiro","Vendas e DRE","dre|summary|all") end
	else
		page_orders(true)
	end
	for i = rows + 1, #r_label do
		r_icon[i], r_label[i], r_value[i], r_cmd[i], r_dim[i] = nil, nil, nil, nil, nil
	end
	if sel > rows then
		sel = math.max(1, rows)
	end
	-- The room taken on the left, for drug_ui.luau: a menu's, or the phone's while it has no
	-- place of its own.
	if not open then
		height = 0
	elseif kind == 1 then
		height = apart() and 0 or PH + 6
	else
		height = 40 + 36 + rows * 26 + 30 + 6
	end
end

-- ---- Doing what a row says ----
local function send(cmd)
	local ok, heard = pcall(vise.events.emit, "drug_cmd", cmd)
	if not ok or type(heard) ~= "number" or heard < 1 then
		pcall(vise.events.emit, "drug_state", "M|Ninguém respondeu: os outros scripts do mod não estão rodando.")
	end
end

local function use(i)
	local cmd = r_cmd[i]
	if cmd == nil then
		return
	end
	local panel=inbox.panel
    local prefix,id=cmd:match("^(%a+)|([^|]*)")
    if prefix=="salton" then
        panel.saltonAction(id,tick)
    elseif prefix=="dre" then
        if inbox.quick then
            page,sel=panel.move(page,inbox.quick,6)
            inbox.quick=nil
        end
        sel=panel.book.act(cmd,sel)
    elseif prefix=="localhome" then
        local current,_,active=panel.here()
        if current~=id then panel.notice("Voce saiu do imovel",tick);return end
        page,sel=panel.move(page,inbox.quick or 1,6)
        inbox.quick=nil
        sel=panel.detail(active and id or id=="g" and "salton" or "house"..id,sel)
    elseif prefix=="quick" then
        local origin=inbox.quick or 1
        inbox.quick=nil
        page,sel=panel.move(page,origin,tonumber(id))
        if page==1 and (offer_on or job_on) then sel=3 end
    elseif prefix=="work" then
        local h=panel.business.get(id)
        if h then
            page,sel=panel.move(page,sel,6)
            for j,home in ipairs(panel.homes) do if home[1]==id then sel=j end end
            sel=panel.detail(id,sel)
            sel=inbox.office.act("biz|"..id.."|view|main",1,tick)
            sel=inbox.office.act("biz|"..id.."|view|staff",h.alert>0 and 4 or 3,tick)
            if cmd:match("|hire$") then sel=inbox.office.act("biz|"..id.."|view|jobs",1,tick) end
        end
    elseif prefix=="biz" then sel=inbox.office.act(cmd,sel,tick) or sel
    elseif prefix=="team" then sel=inbox.team.act(cmd,sel,tick) or sel
    elseif prefix=="letter" then sel=panel.mail.act(id,sel)
    elseif prefix=="mailback" then sel=panel.mail.back(sel)
    elseif prefix=="view" then
        if panel.view=="week" then panel.mail.lastWeek=sel end
        sel=panel.detail(id~="" and id or nil,sel)
    elseif prefix=="opt" then
        panel.action(id,tick)
    elseif cmd:sub(1,8)=="ui|goto|" then
        page,sel=panel.move(page,sel,tonumber(cmd:sub(9)) or 1)
    elseif cmd == "ui|units" then
        inbox.units.toggle(vise)
        panel.notice(inbox.units.us and "Medidas americanas" or "Sistema metrico",tick)
        if offer_on then inbox.O = inbox.O or inbox.rawOffer end
        if job_on then inbox.J = inbox.J or inbox.lastJ end
        read_orders()
    elseif cmd == "ui|later" then
		inbox.lh = (inbox.lh or 2) % 6 + 1
	elseif cmd == "ui|mode" then
		mode = mode % #MODES + 1
	elseif cmd == "ui|many" then
		many = CONFIG.bulk.next(many,p_left)
	elseif inbox.bn and string.sub(cmd, 1, 7) == "ui|burn" then      -- set 237: asks once, then sends "b|burn|<heat level>"
		inbox.bn.press(cmd, tick, send)
	else
		if kind == 2 and mode >= 4 then
			-- Stashing or taking out: the first press asks how much, the second sends it.
			local d = tonumber(string.match(cmd, "^k|%a+|(%d+)$"))
			if d ~= nil and pick == d then
				cmd = cmd .. "|" .. amount
				pick = 0
			elseif d ~= nil and (mode == 4 and grams[d] or kept[d]) > 0 then
				pick, amount, dirty = d, mode == 4 and grams[d] or kept[d], true
				return
			end
		end
        if (cmd=="k|mark" and in_kitchen) or cmd=="d|cancel" or cmd:match("^p|buy|") or (cmd:match("^p|w") and r_value[i]:sub(1,1)=="$") then
            if not panel.confirm(cmd..r_value[i],r_label[i],tick) then
                if kind~=1 then pcall(vise.events.emit,"drug_state","M|Confirme novamente para comprar.") end
                return
            end
        end
        send(cmd)
    end
    dirty = true
end

-- One source of truth for shortcuts and the full-size panel.
inbox.desk.actions={pick=0,amount=0,mode=1,many=1}
function inbox.desk.actions.index(add)
    for i,id in ipairs(CONFIG.pageIds) do
        local label=({[2]="Inventario pessoal",[3]="Fornecedores e pontos",[4]="Clientes",[5]="Carreira e areas",[6]="Imoveis e acessos",[11]="Contratar e gerenciar"})[id] or PAGES[i]
        add(label,inbox.destinations[i],"action|"..id)
    end
    add("Comprar do fornecedor",plug_near and "Disponivel" or "Aproxime-se",plug_near and "action|13" or nil)
    add("Laboratorio",in_kitchen and "Disponivel" or "Entre no local",in_kitchen and "action|12" or nil)
end
function inbox.desk.actions.run(id,pos,add,cmd)
    local x=inbox.desk.actions
    local p=inbox.panel
    if id==13 and not plug_near or id==12 and not in_kitchen then
        x.pick=0
        if add then add("Volte ao local","Fora de alcance") end
        return 1,id,"Fora de alcance","Backspace para voltar"
    end
    local old={kind,page,sel,pick,amount,mode,many,use_pad,inbox.quick}
    kind,page,sel=id==12 and 2 or id==13 and 3 or 1,id,pos
    pick,amount,mode,many,use_pad,inbox.quick=x.pick,x.amount,x.mode,x.many,false,nil
    local ok,err=pcall(function()
        rebuild()
        if cmd=="return" then
            if pick>0 then pick=0
            elseif p.view then
                sel=page==11 and inbox.team.back(sel) or page==6 and inbox.office.active() and inbox.office.back(sel) or page==6 and p.book.active() and p.book.back() or page==6 and p.mail.back(sel) or p.detail(nil,sel)
            else page=0;sel=1 end
        elseif cmd=="inc" or cmd=="dec" then
            amount=math.max(1,amount+(cmd=="inc" and 1 or -1))
        elseif cmd then
            if cmd==r_cmd[sel] then use(sel) else p.ask=nil;p.notice("Lista atualizada. Confira o item.",tick) end
        elseif add then
            for i=1,rows do add(r_label[i],r_value[i],r_cmd[i] and "exec|"..r_cmd[i]) end
            if rows==0 then add("Nenhum registro",id==5 and "Consulte o Mapa" or "Sem dados") end
            if pick>0 then add("Quantidade","- / +   Ajustar") end
        end
    end)
    local target,nextPage=sel,page
    x.pick,x.amount,x.mode,x.many=pick,amount,mode,many
    kind,page,sel,pick,amount,mode,many,use_pad,inbox.quick=table.unpack(old,1,9)
    dirty=true
    if not ok then
        vise.log("Firma painel: "..tostring(err))
        if add then add("Opcao indisponivel","Voltar") end
        return 1,id,"Acoes","Backspace para voltar"
    end
    return target,nextPage,id==12 and "Laboratorio" or id==13 and "Fornecedor" or PAGES[CONFIG.pageIndex(id) ],x.pick>0 and "- / +   Ajustar quantidade" or table.concat({note1 or "",note1r or "",note2 or "",note2r or ""},"  ")
end

-- ---- Drawing ----
-- Each of the three has its colour: the phone pink, the kitchen orange, the Plug purple.
local ACCENT = { 94, 240, 199, 251, 146, 60, 192, 132, 252 }

local function text_right(right, y, s, r, g, b)
	s = pt_ascii(s)       -- PT-BR: measured as it is drawn
	T(right - #s * CW, y, s, r, g, b, 255)
end

-- The rows, from (x, ry) down, `w` wide and `rh` high each. Returns where they end.
-- `fit`: no more rows than that; the list scrolls to keep the chosen one in sight.
function CONFIG.fitText(value,limit)
    local label=pt_ascii(tostring(value or ""))
    if #label<=limit then return label end
    return label:sub(1,math.max(1,limit-2))..".."
end
local function draw_rows(x, ry, w, rh, fit, card)
	local a = kind * 3 - 2
	local ar, ag, ab = ACCENT[a], ACCENT[a + 1], ACCENT[a + 2]
	local ty = (rh - 14) / 2
	fit = fit or rows
	local first = math.clamp(sel - (card and fit // 2 or fit - 1), 1, math.max(1, rows - fit + 1))
	for i = first, math.min(rows, first + fit - 1) do
		if card ~= nil then
			-- Set 222, the phone's page: the rows are on a card (`card` draws a slice of it), the
			-- chosen one a lighter pill with an accent bar at its left, "ON" and "OFF" a switch.
			card(ry, ry + rh, 2)
			local v, sw, rx = pt_ascii(r_value[i]), 0, x + w - 10
			if v == "ON" or string.sub(v, -3) == " ON" then
				sw = 2
			elseif string.sub(v, -3) == "OFF" then
				sw = 1
			end
			if i == sel then
				R(x + 3, ry + 1, w - 6, rh - 2, 21, 62, 66, 255, 5)
				R(x + 3, ry + 4.5, 2.5, rh - 9, ar, ag, ab, 255, 1)
			end
			if sw > 0 then
				v = string.match(string.sub(v, 1, -4), "^(.-)%s*$") or ""
				if sw == 2 then
					R(rx - 16, ry + rh / 2 - 4.5, 16, 9, ar, ag, ab, 255, 4.5)
					R(rx - 8, ry + rh / 2 - 3, 6, 6, 255, 255, 255, 255, 3)
				else
					R(rx - 16, ry + rh / 2 - 4.5, 16, 9, 62, 64, 82, 255, 4.5)
					R(rx - 14, ry + rh / 2 - 3, 6, 6, 150, 152, 166, 255, 3)
				end
				rx -= 22
			end
			local indent=inbox.quick and 13 or 36
            local capacity=math.floor((rx-x-indent)/CW)
            v=CONFIG.fitText(v,math.max(6,math.min(16,capacity-10)))
            if i~=sel then R(x+indent,ry+rh-1,w-indent-10,1,35,51,67,255,0) end
            local quality=page==8 and not inbox.quick and tonumber(v:match("^(%d+)%%$"))
            if quality then
                local color=inbox.qualityColor(quality)
                text_right(rx,ry+ty,v,color[1],color[2],color[3])
            elseif v==CONFIG.ui.here then
                R(rx-#v*CW-4,ry+ty-1,#v*CW+8,15,94,240,199,255,3)
                text_right(rx,ry+ty,v,9,31,20)
            elseif i==sel then text_right(rx,ry+ty,v,ar,ag,ab)
            else text_right(rx,ry+ty,v,180,201,219) end
            local action=r_cmd[i] or ""
            local decor=action:find("|decor|",1,true) or action:find("|view|layout",1,true)
            local upgrade=action:find("|view|upgrades",1,true) or action:find("|view|benefit|",1,true)
            if not inbox.quick then icon(decor and AT.chair or upgrade and AT.upgrade or r_icon[i],x+8,ry+(rh-24)/2) end
            if rows>fit then
                R(x+w-2,ry,1.5,rh,43,65,81,255,0)
                local start=(first-1)*fit/rows
                local stop=start+fit*fit/rows
                local a,b=math.max(0,start-i+first),math.min(1,stop-i+first)
                if b>a then R(x+w-2,ry+a*rh,1.5,(b-a)*rh,103,209,159,255,0) end
            end
            local room=math.max(3,capacity-#v-(v==CONFIG.ui.here and 2 or 1))
            local lab=pt_ascii(r_label[i])
            if #lab>room then lab=lab:sub(1,room-2)..".." end
            if r_dim[i] then
				T(x + indent, ry + ty, lab, 148, 175, 157, 255)
			else
				T(x + indent, ry + ty, lab, 255, 255, 255, 255)
			end
		elseif i == sel then
			R(x, ry, w, rh - 1, 255, 255, 255, 40, 1)
			R(x, ry + 4, 3, rh - 9, ar, ag, ab, 255, 1.5)
			text_right(x + w - 8, ry + ty, r_value[i], ar, ag, ab)
		else
			text_right(x + w - 8, ry + ty, r_value[i], 200, 200, 205)
		end
		if card == nil then
			icon(r_icon[i], x + 10, ry + (rh - 24) / 2)
			local lab = wrap(r_label[i], math.max(1, (w - 48) // CW - #pt_ascii(r_value[i]) - 1))
			if r_dim[i] then
				T(x + 40, ry + ty, lab, 150, 150, 158, 255)
			else
				T(x + 40, ry + ty, lab, 255, 255, 255, 255)
			end
		end
		ry += rh
	end
	return ry
end

-- The kitchen's menu and the Plug's: a panel on the left, under its name.
local function draw_panel()
	local a = kind * 3 - 2
	R(0, 0, 440, height - 6, 9, 16, 26, 245, 9)
	R(0, 0, 440, 3, ACCENT[a], ACCENT[a + 1], ACCENT[a + 2], 255, 1)
	icon(kind == 2 and AT.pot or AT.plug, 12, 7)
	T(42, 12, kind == 2 and "LABORATORIO" or "O FORNECEDOR", 255, 255, 255, 255)
	R(8, 33, 424, 1, 255, 255, 255, 30, 0)
	T(14, 40, note1, 255, 255, 255, 255)
	T(14, 58, note2, 200, 200, 205, 255)
	local ry = draw_rows(6, 76, 428, 26)
	T(14, ry + 8, foot, 200, 200, 205, 255)
end

-- A phone of the mod's own (only with real_phone off, or where the game does not say whether
-- its phone is out): a dark case.
local function draw_case()
	R(0, 0, PW, PH, 16, 17, 19, 255, 26)
	R(1.5, 1.5, PW - 3, PH - 3, 54, 56, 60, 255, 25)
	R(3.5, 3.5, PW - 7, PH - 7, 30, 31, 34, 255, 23)
	R(PW / 2 - 20, 12, 30, 5, 0, 0, 0, 255, 2.5)
	R(PW / 2 + 16, 10.5, 8, 8, 0, 0, 0, 255, 4)
	R(PW / 2 - 10, PH - 18, 20, 7, 70, 72, 76, 255, 3.5)
	R(PW / 2 - 8.5, PH - 16.5, 17, 4, 0, 0, 0, 255, 2)
	R(9, 27, PW - 18, PH - 54, 9, 16, 26, 255, 5)
end

-- "TRAP" and the button that opens it, one row above the game's own phone prompts at the
-- bottom right, in their size (buttons 0.0501 of the screen's height from the right edge).
local function draw_prompt()
	local k = scr_h / 2160
	local s = math.max(1, math.floor(5 * k + 0.5))
	local y = scr_h * CONFIG.prompt_y
	local name = pt_ascii(CONFIG.app_name)
	set_scale(s, 0, 0)
	local tx = (scr_w - scr_h * CONFIG.prompt_x) / S - #name * CW
	T(tx + 0.5, y / S - 6, name, 0, 0, 0, 170)
	T(tx, y / S - 6.5, name, 255, 255, 255, 255)
	local cx = scr_w - scr_h * 0.0501
	set_scale(2.64 * k, 0, 0)
	if ps or use_pad then
		icon(ps and AT.tri or AT.ybtn, cx / S - 11, y / S - 11)
		return
	end
	-- No controller in use: the keyboard's key, in a button of the same size.
	local key = CONFIG.key_menu
	local name = ((key >= 48 and key <= 57) or (key >= 65 and key <= 90)) and string.char(key) or "?"
	R(cx / S - 10, y / S - 10, 20, 20, 255, 255, 255, 255, 10)
	R(cx / S - 8.5, y / S - 8.5, 17, 17, 24, 24, 28, 255, 8.5)
	set_scale(math.max(1, math.floor(4 * k + 0.5)), 0, 0)
	T(cx / S - 2.5, y / S - 6.5, name, 255, 255, 255, 255)
end

-- The same prompt as one of the game's own (its letters, its button), of the kind that
-- shows while the phone is up (type 18). It takes only a text of the game's: "Greet" is
-- given the app's name while the prompt copies it. gp: its number; gp_bad: failed tries
-- (3: given up, drawn instead); gp_at: when to try again.
local gp, gp_bad, gp_at = nil, 0, 0
local function U(name, sig, ...)
	return pcall(vise.native.call, "HUD::_UI_PROMPT_" .. name, sig, ...)
end
local function game_prompt(on)
	if gp then
		if on and tick % 60 ~= 0 then
			return
		end
		local ok, valid = U("IS_VALID", "i32->b", gp)
		valid = ok and valid == true
		if on and valid then
			return
		end
		if valid then
			U("DELETE", "i32->", gp)
		end
		pcall(vise.native.call, "VISE::_CLEAR_TEXT_LABEL", "u32->b", vise.joaat("INTERACT_GREET"))
		gp = nil     -- deleted, or dropped by the game with the script it was made under
	end
	if not on or gp_bad > 2 or tick < gp_at then
		return
	end
	gp_at = tick + 60
	local N, label, name = vise.native.call, vise.joaat("INTERACT_GREET"), CONFIG.app_name
	local words = buffer.create(#name + 1)
	buffer.writestring(words, 0, name)
	local ok, set = pcall(N, "VISE::_SET_TEXT_LABEL", "u32,buf->b", label, words)
	if not ok or set ~= true then
		gp_bad = 3
		return
	end
	local ok2, id = U("REGISTER_BEGIN", "->i32")
	if ok2 and type(id) == "number" and id ~= 0 then
		U("SET_CONTROL_ACTION", "i32,u32->i32", id, vise.joaat("input_frontend_y"))
		pcall(N, "HUD::UI_PROMPT_SET_TEXT", "i32,u32->", id, label)
		U("SET_STANDARD_MODE", "i32,i32->", id, 1)
		for _, a in { 14, 17, 18 } do     -- beside other prompts, no group needed
			U("SET_ATTRIBUTE", "i32,i32,b->", id, a, true)
		end
		U("SET_TYPE", "i32,i32->", id, 18)
		U("SET_VISIBLE", "i32,b->", id, true)
		U("SET_ENABLED", "i32,b->", id, true)
		U("END_REGISTRATION", "i32->", id)
		gp, gp_bad = id, 0
		if veh then
			vise.log(TAG .. "the TRAP prompt made in a vehicle (" .. id .. ")")
		end
	else
		gp_bad += 1
		vise.log(TAG .. "the game made no TRAP prompt" .. (veh and " in a vehicle" or ""))
		pcall(N, "VISE::_CLEAR_TEXT_LABEL", "u32->b", label)
	end
	-- set 114 ("says a different app"): the words stay lent while the prompt is up; the game
	-- reads them again when it redraws (keyboard / pad), and found its own once given back
end
-- Puts a surface on a phone's display. Gives the display back: the game's own surface on
-- the phone again (without it the phone shows its lock screen), then ours released.
local function rt_put(e, id)
	pcall(vise.native.call, "GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", e, 0, id)
end
local function real_end()
	if rt < 0 then
		return
	end
	-- (gfx() is defined further down, so it is not known here: calling it stopped this script the
	-- first time the app was closed, 2026-12-16. The same two ways, written out.)
	local okk, ev = pcall(vise.input.is_key_down, 0x5E)
	if not (okk and ev == true and pcall(vise.events.emit, "drug_gfx", "X")) then
		vise.log(TAG .. "GFX X")
	end
	if inbox.attached and rt_was > 0 and rt_ent and vise.native.handle_valid(rt_ent) then
		rt_put(rt_ent, rt_was)
	end
	pcall(vise.native.call, "GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", rt)
	inbox.attached, inbox.frameReady = false, false
	rt, rt_ent, q_at, q_wait, q_live = -1, nil, 9999, 0, false
end
pcall(vise.on_unload, function(why)
    if inbox.office then
        pcall(inbox.office.biz.police.clear)
    end
    if inbox.panel and inbox.panel.personal then pcall(inbox.panel.personal.clear) end
    if inbox.presence then pcall(inbox.presence.clear) end
    if inbox.office and inbox.office.decor then pcall(inbox.office.decor.clear) end
	if why ~= "shutdown" then
		if inbox.sl then
			pcall(inbox.sl.off)     -- set 233: the phone's Select back to the game
		end
		game_prompt(false)
		real_end()
	end
end)

-- Fills a box while warped: strips across, which follow the slant better than one box, and
-- a line down each side, for a clean edge.
local function cover(x, y, w, h, r, g, b)
	local step = h / 32
	for i = 0, 31 do
		R(x + 2, y + i * step, w - 4, step + 0.4, r, g, b, 255, 0)
	end
	R(x, y, 5, h, r, g, b, 255, 0)
	R(x + w - 5, y, 5, h, r, g, b, 255, 0)
end

-- Set 222: a slice of a card of the phone's page, from y0 to y1: `part` 1 its top (the corners
-- cut), 2 between, 3 its bottom. On the phone's own display each slice is a band of its own.
local function bub(y0, y1, part)
	if not REAL then
		R(13, y0, PW - 26, y1 - y0, 16, 28, 40, 255, 0)
		return
	end
	cut(y0)
	if part == 1 then
		R(16, y0, PW - 32, 1, 16, 28, 40, 255, 0)
		R(14, y0 + 1, PW - 28, 2, 16, 28, 40, 255, 0)
		R(13, y0 + 3, PW - 26, y1 - y0 - 3, 16, 28, 40, 255, 0)
	elseif part == 3 then
		R(13, y0, PW - 26, y1 - y0 - 3, 16, 28, 40, 255, 0)
		R(14, y1 - 3, PW - 28, 2, 16, 28, 40, 255, 0)
		R(16, y1 - 1, PW - 32, 1, 16, 28, 40, 255, 0)
	else
		R(13, y0, PW - 26, y1 - y0, 16, 28, 40, 255, 0)
	end
end

-- Set 222 ("i want to do an app redesign to make it look more sleek and clean"): one ground,
-- three cards on it (how you stand and the heat; the text or the order; the rows), the pages as
-- a row of pills, one accent. What the page says and what its rows do is as it was.
local function draw_phone()
	local ph = PH
	if REAL then
		ph = PHR
		cut(27)
	elseif WARP then
		-- The display, covered: black a hair past its edge, then the app's ground.
		ph = PHR
		cover(7, 24.5, 234, ph - 49, 4, 4, 6)
		cover(9, 27, 230, ph - 54, 9, 16, 26)
	else
		draw_case()
	end
	local ui=CONFIG.ui
    local color,mark=inbox.team.badge()
    R(16,35,16,16,color[1],color[2],color[3],255,4)
    if mark=="F" then
    R(20,38,9,2,10,30,20,255,0)
    R(20,39,2,9,10,30,20,255,0)
    R(21,42,6,2,10,30,20,255,0)
    else T(20,36,mark,10,30,20,255) end
    T(38,REAL and 32 or 36,CONFIG.app_name,240,248,242,255,true)
    local pendingOrder=offer_on and (inbox.quick or page~=1)
    local dot=pendingOrder and {255,201,105} or dealing and {94,240,199} or {163,184,205}
    R(108,40,5,5,dot[1],dot[2],dot[3],255,2)
    T(117,36,CONFIG.fitText(dealing and ui.active or ui.idle,math.floor((PW-139)/CW)-#pt_ascii(clock)),187,211,230,255)
    text_right(PW-17,36,clock,235,244,251)
    cut(55)
    local current=CONFIG.pageIndex(page)
    if inbox.quick then
        T(19,57,"Atalhos",94,240,199,255)
        text_right(PW-19,57,offer_on and "Novo pedido" or job_on and "Em entrega" or "Home",offer_on and 255 or 183,208,offer_on and 110 or 225)
        R(14,74,PW-28,1,42,67,82,255,0)
    else
        local index=string.format("%02d / %02d",current,#PAGES)
        T(16,57,"<",157,195,217,255)
        T(29,57,CONFIG.fitText(PAGES[current],math.floor((PW-62)/CW)-#index),94,240,199,255)
        text_right(PW-30,57,index,173,203,224)
        text_right(PW-16,57,">",157,195,217)
        local span=(PW-28)/#PAGES
        for i=1,#PAGES do
            local active=i==current
            R(14+(i-1)*span,73,span-2,2,active and 94 or 40,active and 240 or 64,active and 199 or 83,255,0)
        end
    end
    -- How you stand, and the heat.
	local n = (PW - 42) // CW
	bub(76, 92, 1)
	T(21, 79, CONFIG.fitText(note1, math.max(2, n - #pt_ascii(note1r) - 1)), 255, 255, 255, 255)
	text_right(PW - 21, 79, CONFIG.fitText(note1r,n-3), 245, 251, 255)
	bub(92, frac >= 0 and 118 or 108, 2)
	T(21, 93, CONFIG.fitText(note2, math.max(2, n - #pt_ascii(note2r) - 1)), 177, 199, 218, 255)
	local loss=tostring(note2r):match("^%s*%-[%d$]")
    text_right(PW - 21, 93, CONFIG.fitText(note2r,n-3), loss and 255 or 177, loss and 147 or 199, loss and 123 or 218)
	local y = 108
	if frac >= 0 then
		R(21, 110, PW - 42, 3, 49, 72, 58, 255, 1.5)
		if frac > 0 then
			local c=page==8 and inbox.qualityColor(math.floor(frac*100+0.5)) or {94,240,199}
            R(21,110,(PW-42)*frac,3,c[1],c[2],c[3],255,1.5)
		end
		y = 118
	end
    if inbox.quick then
        bub(y,y+19,3)
        T(21,y+2,CONFIG.fitText(inbox.teamSummary or "Vendedores",n),143,211,249,255)
        y+=24
    elseif page==6 and inbox.panel.view then
        local v=inbox.panel.view
        local line
        if v:find("|layout",1,true) then
            line=inbox.office.decor.editing() and "Previa   |   Voltar cancela" or "Decoracao   |   Objetos visuais"
        elseif v:find("|upgrades",1,true) or v:find("|benefit|",1,true) then
            line="Melhorias   |   Efeito na operacao"
        elseif #v==1 then line="Imoveis   /   Minha boca" end
        if line then
            bub(y,y+19,3)
            T(21,y+2,CONFIG.fitText(line,n),143,211,249,255)
            y+=24
        else y+=5 end
    else
    -- Set 63: the heat, on every page ("H|<0-100>|<1-4>|<name>" from drug_dealer.luau).
	local h = string.split(inbox.H or "H|0|1|FRIO", "|")
	local hr, hg, hb = 177, 199, 218
	if h[3] == "2" then
		hr, hg, hb = 255, 194, 91
	elseif h[3] ~= "1" then
		hr, hg, hb = 235, 70, 80
	end
	bub(y, y + 19, 3)
    local heatValue=CONFIG.fitText((h[4] or "").." "..(h[2] or 0),13)
    local heatLabel=CONFIG.fitText(ui.heat,10)
    local left=27+#heatLabel*CW
    local span=math.max(10,PW-29-#heatValue*CW-left)
    T(21,y+2,heatLabel,176,201,217,255)
    R(left,y+7,span,4,43,65,81,255,2)
    local pct=math.clamp(tonumber(h[2]) or 0,0,100)
    if pct>0 then R(left,y+7,span*pct/100,4,hr,hg,hb,255,2) end
    text_right(PW-21,y+2,heatValue,hr,hg,hb)
	y += 24
    end
	if not inbox.quick and page == 1 and (offer_on or job_on) then
		-- The customer's text, or the order, as a message.
		bub(y,y+19,1)
        T(21,y+3,offer_on and ui.offer or ui.job,94,240,199,255)
        y+=19
        bub(y,y+19,2)
		T(21, y + 4, wrap(m_who, math.max(1, n - #pt_ascii(m_right) - 1)), 69, 218, 143, 255)
		text_right(PW - 21, y + 4, m_right, 255, 255, 255)
		bub(y + 19, y + 33, 2)
		T(21, y + 19, wrap(m1, math.max(1, n)), 255, 255, 255, 255)
		bub(y + 33, y + 47, 2)
		T(21, y + 33, wrap(m2, math.max(1, n)), 177, 199, 218, 255)
		bub(y + 47, y + 66, 3)
		T(21, y + 47, wrap(m3, math.max(1, n)), 177, 199, 218, 255)
		y += 71
	end
	if rows > 0 then
		local fit = math.max(1, (ph - 83 - y) // 27)
		bub(y, y + 3, 1)
		y = draw_rows(13, y + 3, PW - 26, 27, fit, bub)
		bub(y, y + 3, 3)
		y += 3
	end
    local bottom=ph-70
    if y<bottom then cut(y) end
    cut(bottom)
    R(13,bottom,PW-26,1,45,68,88,255,0)
    if rows>0 then
        local count=sel.."/"..rows
        local full=pt_ascii(r_label[sel])
        if page==2 and sel>=3 and inbox.units.us then
            local j=sel-2
            if NAMES[j] and inbox.units.qty(grams[j],NAMES[j])==inbox.units.mass(grams[j]) then
                full=full.."  "..grams[j].." g"
            end
        end
        local width=math.floor((PW-36)/CW)-#count-1
        local value=pt_ascii(tostring(r_value[sel] or ""))
        if #value>15 and #value<=width and #full<=15 then full=value end
        full=CONFIG.fitText(full,width)
        T(17,bottom+4,full,217,237,223,255)
        text_right(PW-17,bottom+4,count,94,240,199)
    end
    cut(bottom+21)
    local action=r_cmd[sel] or ""
    local help
    if page==6 then
        if action:find("|decor|new|",1,true) then help="Enter: previa  Backspace: voltar"
        elseif action:find("|decor|move|",1,true) then help="Enter: mover  Backspace: cancelar"
        elseif action:find("|view|benefit|",1,true) then help="Enter: detalhes  Backspace: voltar"
        elseif action:find("|view|layout",1,true) then help="Enter: abrir catalogo de moveis"
        elseif action:find("|view|upgrades",1,true) then help="Enter: ver precos e beneficios"
        elseif action:find("|decor|inspect",1,true) then help="Enter e guarde o celular"
        elseif action:find("|decor|save",1,true) then help="Enter: salvar  Backspace: cancelar"
        end
    end
    if inbox.quick then help="Enter: abrir   Backspace: voltar"
    elseif not inbox.panel.view and not help and not (page==1 and (offer_on or job_on)) then
        help="Home: atalhos   Enter: usar   Esc"
    end
    if not r_cmd[sel] and rows>0 and inbox.panel.view then help="Informacao   Backspace: voltar" end
    local ft=pt_ascii(inbox.panel.message or (not use_pad and help) or (inbox.panel.view and (use_pad and P("B voltar   A usar") or "Voltar: Backspace   Usar: Enter")) or foot)
    ft=CONFIG.fitText(ft,math.floor((PW-34)/CW))
    local alert=inbox.panel.ask or inbox.panel.message
    if alert then R(13,bottom+21,PW-26,19,48,47,41,255,3) end
    T((PW-#ft*CW)/2,bottom+23,ft,alert and 255 or 178,alert and 209 or 199,alert and 136 or 217,255)
end

local draw_failed = false
pcall(vise.ui.on_hud, function()
    if not open and not phone_out and not inbox.desk.active and not inbox.editingCamera and not inbox.shelf.active then inbox.living.draw(scr_w,scr_h) end
    if inbox.desk.remaining then inbox.desk.drawFight(scr_w,scr_h) end
    if inbox.shelf.active and not open and not phone_out then inbox.shelf.draw();return end
    if inbox.desk.active and not open and not phone_out then inbox.desk.draw(scr_w,scr_h);return end
	if not open then
		if not phone_out and inbox.visits and inbox.visits.hud then pcall(inbox.visits.hud) end
		if phone_out and scr_h > 0 and real() and not gp then
			pcall(draw_prompt)
		end
		return
	end
	if kind == 1 and (rt >= 0 or (CONFIG.real_screen == true and rt_fail < 2 and face_tries < 20 and real())) then
		return     -- in the phone's own display, or about to be
	end
	place()
	local ok, why = pcall(kind == 1 and draw_phone or draw_panel)
	if not ok and not draw_failed then
		draw_failed = true
		vise.log(TAG .. "drawing failed: " .. tostring(why))
	end
end)

-- ---- The phone's own display ----
-- Set 196d ("is there anyway to make the app faster and smoother"): the helper plugin (drug-inv.asi
-- 0.57.0 on; key code 0x5E is "down" while it listens) takes these as one "drug_gfx" event, lines
-- parted by line feeds, where VISE hands a script's events on to plugins. A line in vise.log costs
-- one of this script's 16 a tick and reaches the plugin through the file; that way stays for an
-- older plugin.
-- Set 223: an event's text holds 4096 bytes here (VISE 0.6.2), and the STASH page has a list of
-- 4500: the event was refused, the whole list went to the log in one tick (30 lines, 14 dropped)
-- and never ended. gfx() now sends the queue's next list in parts of at most 14 lines and 3000
-- bytes: by event one part after the other, through the log one part a tick.
local function gfx()
	local okk, ev = pcall(vise.input.is_key_down, 0x5E)
	local by_event = okk and ev == true
	while q_at <= #queue do
		local first, size, done = q_at, 0, false
		while q_at <= #queue and q_at - first < 14 do
			local s = queue[q_at]
			if size + #s + 1 > 3000 and q_at > first then
				break
			end
			size += #s + 1
			q_at += 1
			if s == "E" then
				done = true
				break
			end
		end
		local sent = by_event and pcall(vise.events.emit, "drug_gfx", table.concat(queue, "\n", first, q_at - 1))
		if not sent then
			for i = first, q_at - 1 do
				vise.log(TAG .. "GFX " .. queue[i])
			end
		end
		if done then
			q_wait, q_live = 2, true
            -- A page has multiple lists. Only the final E completes the target.
            if q_at>#queue then inbox.frameReady=true end
		end
		if done or not sent then
			break
		end
	end
end

-- Notes the page and queues the bands that changed, in lists ("B" to "E") of at most 330 boxes
-- (the game takes 400 a frame). A band is never split: its ground is drawn with it.
local row = {}
function CONFIG.prepareFont()
    if CONFIG.sans or not vise.gameui or not vise.gameui.picture_load or not vise.joaat then return end
    if (CONFIG.nextFont or 0)>tick then return end
    CONFIG.nextFont=tick+180
    local name="firma_sans_v1"
    local ok,key=pcall(vise.gameui.picture_load,"firma_sans.png",name)
    if not ok or type(key)~="string" then return end
    local id=key:gsub("^0[xX]","")
    if #id>16 or not id:match("^%x+$") then return end
    local hash=vise.joaat(name)
    local tested,found=pcall(vise.native.call,"GRAPHICS::_IS_TEXTURE_IN_DICT","u64,u32->b",key,hash)
    vise.log("Firma Sans "..key.." texture="..tostring(found))
    if tested and found==false then return end
    CONFIG.sans=string.format("F %s%s %08X",string.rep("0",16-#id),id,hash%4294967296)
    painted={}
end
local function real_paint()
    CONFIG.prepareFont()
	REAL, WARP, BANDS = true, false, {}
	S, OX, OY, FP, ADV, TY, CW = 1, 0, 0, 1, 6, 3, 6
	local ok, why = pcall(draw_phone)
	REAL = false
	if not ok then
		if not draw_failed then
			draw_failed = true
			vise.log(TAG .. "drawing failed: " .. tostring(why))
		end
		return
	end
	local fresh = not inbox.frameReady and not painted[1]
	local n = 0
	for i, b in BANDS do
		local y1 = BANDS[i + 1] and BANDS[i + 1][1] or PHR - 27
		local sig = table.concat(b, "\n") .. y1
		if painted[i] ~= sig then
			painted[i] = sig
			local m = 1
			for j = 2, #b do
				local s = b[j]
				if string.byte(s) == 84 then
					for p = 25, #s do
						m += CONFIG.sans and 1 or (GN[string.byte(s, p) - 31] or 0)
					end
				else
					m += 1
				end
			end
			if n == 0 or n + m > 330 then
				if n > 0 then
					queue[#queue + 1] = "E"
				end
				queue[#queue + 1] = "B " .. rt .. " 0 -1 -1 1"
				if CONFIG.sans then queue[#queue+1]=CONFIG.sans end
                queue[#queue + 1] = "P 0 FEE7DFDA875924C4 0000000082079169 0.5 0.5 0.5 0.5"
				n = 0
			end
			n += m
			-- Its ground, then what is on it: boxes ten to a line, each text a line.
			band = row
			table.clear(row)
			row[1] = "R "
			-- On a newly allocated target cover the whole screen first. Later
            -- bands replace the blank area as their own lists arrive.
            bx(9, b[1], 230, (fresh and i==1 and PHR-27 or y1) - b[1], "09101AFF")
			for j = 2, #b do
				local s = b[j]
				local text = string.byte(s) == 84
				if (text or #row > 11) and #row > 1 then      -- (set 222: eleven boxes a line: a log line holds 256 characters)
					queue[#queue + 1] = table.concat(row)
					table.clear(row)
					row[1] = "R "
				end
				if text then
					queue[#queue + 1] = "T " .. string.sub(s, 2)
				else
					row[#row + 1] = s
				end
			end
			if #row > 1 then
				queue[#queue + 1] = table.concat(row)
			end
		end
	end
	if n > 0 then
		queue[#queue + 1] = "E"
	end
	for i = #BANDS + 1, #painted do
		painted[i] = nil
	end
end

-- Every tick. App open on the game's phone: a surface, as the game's scripts get one, put on
-- the phone's display, and the page on it. App closed or phone away: given back (real_end).
local function real_step(warming)
	local N = vise.native.call
	if not ((open or warming) and kind == 1 and CONFIG.real_screen == true and rt_fail < 2 and phone_ent ~= nil and real()) then
		real_end()
		return
	end
	-- Restore the old display if a different phone is now in hand.
	if rt_ent and rt_ent ~= phone_ent then real_end() end
	if rt < 0 then
		local ok, id = pcall(N, "GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32", 690, 1206, 28, false)
		if not ok or type(id) ~= "number" or id < 0 then
			rt_fail += 1
			vise.log(TAG .. "no surface for the phone's display: the app is drawn over it")
			return
		end
		rt = id
	end
	if rt_ent ~= phone_ent then
		rt_ent, painted, p_gen = phone_ent, {}, -1
		inbox.attached = false
	end
	-- Keep the original phone display while the plugin receives the first
	-- complete drawing list. Only replace it after an E and one tick.
	if open and not inbox.attached and inbox.frameReady then
		local ok, was = pcall(N, "HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", phone_ent, 0)
		rt_was = ok and type(was) == "number" and was ~= rt and was or -1
		rt_put(phone_ent, rt)
		inbox.attached = true
        inbox.touchTop=tick+4
        if inbox.openTick and (inbox.traceCount or 0)<12 then
            inbox.traceCount=(inbox.traceCount or 0)+1
            vise.log(TAG.."Firma attach after "..(tick-inbox.openTick).." ticks, original surface "..rt_was..", preloaded "..tostring(inbox.hotStart))
        end
    end
    -- When idle, finish just one offscreen page. The game keeps its own
    -- display and input; no more drawing until the tile is selected.
    if warming and inbox.frameReady and q_at>#queue and not q_live then return end
	-- Set 196d: a change took six ticks to show and the next could not start before (a tick to
	-- note the page, two to send it at twelve lines a tick, two of waiting, one for "X"). Now the
	-- page is noted and sent in the same tick, the next may start after ONE tick (the plugin
	-- draws a list every frame from its "E" until the next list's "E", so each is drawn at
	-- least twice), and "X" is only sent once nothing has changed for two ticks.
	if tick % 60 == 0 then
		pcall(vise.events.emit, "drug_gfx", "K")     -- "still here": the plugin says 0x5E once one of these has reached it
	end
	if q_wait >= 2 then
		q_wait = 1       -- the tick after a list's "E": it is drawn before anything else is asked
		return
	end
	if inbox.attached and inbox.touchTop and tick>=inbox.touchTop and q_at>#queue then
        -- Refresh just the header after the phone swaps surfaces.
        for i=1,math.min(3,#painted) do painted[i]="" end
        p_gen=-1
        inbox.touchTop=nil
    end
    if q_at > #queue and not (warming and inbox.frameReady) and (gen ~= p_gen or sel ~= p_sel or clock ~= p_clock or tick % 900 == 0) then
		if tick % 900 == 0 then
			painted = {}     -- now and then all of it again, should a list have been lost
		end
		p_gen, p_sel, p_clock = gen, sel, clock
		table.clear(queue)
		q_at = 1
		real_paint()
	end
	if q_at <= #queue then
		-- One list (to its "E") a tick. By event: all of it, in parts. Through the log: fourteen
		-- lines a tick (the log takes sixteen), so a long list takes more ticks. (Set 223: gfx().)
		gfx()
	elseif q_live then
		if q_wait > 0 then
			q_wait -= 1
		else
			local okk, ev = pcall(vise.input.is_key_down, 0x5E)
			if not (okk and ev == true and pcall(vise.events.emit, "drug_gfx", "X")) then
				vise.log(TAG .. "GFX X")
			end
			q_live = false
		end
	end
end

-- ---- Keys ----
local function down(key)
	local ok, value = pcall(vise.input.is_key_down, key)
	return ok and value == true
end

-- True on the tick a key goes down. `slot` keeps its last state: 1 menu, 2 left, 3 right,
-- 4 use, and for the controller 5 left, 6 right, 7 A, 8 B, 9 open, 10 the stove's.
local function pressed(key, slot)
	local now = down(key)
	local hit = now and not was[slot]
	was[slot] = now
	return hit
end

-- Opens one of the three, on the row you most likely want.
local function open_as(k)
	if k > 1 and lists then
		pcall(vise.events.emit, "drug_list", tostring(k))
		return
	end
	if k > 1 and not inbox.lw.told then
		-- Not told yet whether the game's list can be had (the first moments, or this file was
		-- just reloaded): asked, and the menu waits a moment for the answer.
		if inbox.lw.want == 0 then
			inbox.lw.till = tick + 45
		end
		inbox.lw.want = k
		pcall(vise.events.emit, "drug_lists_ask", "")
		return
	end
	if k > 1 and inbox.lw.said ~= inbox.lw.why then
		inbox.lw.said = inbox.lw.why
		vise.log(TAG .. (k == 3 and "the Plug's" or "the kitchen's") .. " menu is drawn here, not as the game's list: " .. inbox.lw.why)
	end
	open, kind, pick, dirty = true, k, 0, true
    inbox.quick=nil
	-- Do not reuse the key that opened the tile on its first row.
	was[4] = down(CONFIG.key_use)
	was[2], was[3] = down(CONFIG.key_left), down(CONFIG.key_right)
	sel = 1
	if k == 1 then
		face_tries, inbox.firstProbe = 0, true
        inbox.openTick, inbox.hotStart=tick, inbox.frameReady==true
        read_clock()
		-- Start event negotiation now instead of waiting up to 60 ticks.
		pcall(vise.events.emit, "drug_gfx", "K")
		page,sel=inbox.panel.home(offer_on or job_on)
        if offer_on or job_on then sel=3 end
        inbox.panel.sync()
        local pending=inbox.office and inbox.office.decor and inbox.office.decor.resume()
        if pending then
            page,sel,inbox.panel.view=6,1,pending
            inbox.panel.notice("Previa retomada. Salve ou cancele",tick)
        elseif inbox.chosen then inbox.employeePage()
        else inbox.startDashboard()
        end
	elseif k == 2 then
		for i = #NAMES, 1, -1 do
			if carried[i] > 0 then
				sel = i + 2
			end
		end
	else
		many = 1
		sel = p_count > 0 and 2 or 1
	end
end

-- Choosing how much to stash or take out: J / L (d-pad left / right) by one, faster when
-- held; I / K (d-pad up / down) by ten. Past either end it comes round again.
local function choose(pad, up, dn, go)
	local max = mode == 4 and grams[pick] or kept[pick]
	local less, more = down(CONFIG.key_left), down(CONFIG.key_right)
	was[2], was[3] = less, more        -- so letting go afterwards does not turn the page
	less, more = less or (pad and down(CONFIG.pad_left)), more or (pad and down(CONFIG.pad_right))
	local step = 0
	if less or more or up or dn then
		turn += 1
		if turn == 1 or (turn > 14 and turn % 3 == 0) then
			step = (up or dn) and (turn > 150 and max >= 100000 and 10000 or turn > 90 and max >= 10000 and 1000 or turn > 45 and max >= 1000 and 100 or 10) or (turn > 70 and 5 or 1)
			if less or dn then
				step = -step
			end
		end
	else
		turn = 0
	end
	if step ~= 0 and max > 0 then
		local n = amount + step
		if n < 1 then
			n = amount > 1 and 1 or max
		elseif n > max then
			n = amount < max and max or 1
		end
		amount, dirty = n, true
	end
	if go then
		use(sel)
	end
end

local function keys()
	-- The controller's buttons are Windows' gamepad key codes, which the plugin answers;
	-- without it (or with CONFIG.pad off) they are never down.
	local pad = CONFIG.pad == true
	local hold = pad and down(CONFIG.pad_hold)
	local p_up, p_dn = pad and down(CONFIG.pad_up), pad and down(CONFIG.pad_down)
	local p_left, p_right = pad and pressed(CONFIG.pad_left, 5), pad and pressed(CONFIG.pad_right, 6)
	local p_a, p_b = pad and pressed(CONFIG.pad_yes, 7), pad and pressed(CONFIG.pad_no, 8)
	-- Set 238: how long A had been up before this press (the clock is read only when A goes
	-- down or up).
	local a_gap = 0
	if pad and was[7] then
		a_gap = was.a_up ~= nil and inbox.secs() - was.a_up or 0
		was.a_up = nil
	elseif pad and was.a_up == nil then
		was.a_up = inbox.secs()
	end
	local p_menu = p_right
	if CONFIG.pad_menu ~= CONFIG.pad_right then
		p_menu = pad and pressed(CONFIG.pad_menu, 9)
	end
	local k_use = pressed(CONFIG.key_use, 4)
	local legacy_plug = pressed(0x55, 12)
	if not open then k_use = not phone_out and (k_use or legacy_plug) end
	-- With the Plug, with nothing open, left trigger held + Y / Triangle opens his menu, and so
	-- does U (see also ask_plug). A kitchen's opens only from its stove's prompt (ask_kitchen).
	local spot = plug_near and 3 or 0
	local p_y = pad and CONFIG.pad_stove ~= 0 and pressed(CONFIG.pad_stove, 10) and not open
	local aim = p_y and down(CONFIG.pad_aim)
	local p_spot = aim and spot == 3 and not plug_lock
	-- Without a tile: Y / Triangle alone, phone out (set 59: in a vehicle with L2 too), or the prompt.
	local p_app = p_y and (veh or not aim) and phone_out and real() and not CONFIG.tile
	if not p_app and gp and phone_out and not open and real() then
		local okj, j = U("IS_JUST_PRESSED", "i32->b", gp)
		p_app = okj and j == true
	end
	if (p_y or p_app) and veh and (was.vlog or 0) < 12 then
		was.vlog = (was.vlog or 0) + 1
		vise.log(TAG .. "Triangle in a vehicle: phone " .. (phone_out and "out" or "away") .. (aim and ", L2 held" or "")
			.. (gp and ", prompt up" or ", no prompt") .. (p_app and ": the app opens" or ": nothing opens"))
	end
	local with_pad = use_pad
	if hold or p_up or p_dn or p_left or p_right or p_a or p_b or p_y or pad and (down(0xC9) or down(0xCA)) then
		with_pad = true
	end
	-- Set 189z11 ("excepting a order on mouse and keyboard you dont need to press l1"): the hints
	-- stayed the controller's for good once a controller had been touched, so on the keyboard
	-- the order's prompts still said "hold L1". Moving with W A S D (or a mouse button) is the
	-- keyboard in use: the hints name keys again, and drug_ui's prompts need no L1.
	for _, key in CONFIG.kb_move do
		if down(key) then
			with_pad = false
			break
		end
	end

	local toggle = false
	if pressed(CONFIG.key_menu, 1) then
		local modifier = false
		for _, key in MODIFIERS do
			modifier = modifier or down(key)
		end
		if not modifier then
			toggle, with_pad, kb = true, false, true
		end
	elseif (hold and p_menu) or (open and p_b) then
		toggle = true
	end
	local escape, backspace = pressed(0x1B, 13), pressed(0x08, 14)
    local homeKey=pressed(0x24,15)
    if open and kind==1 and not inbox.panel.view and (homeKey or (inbox.quick and (backspace or p_b or escape))) then
        inbox.shortcuts()
        return
    end
    if open and kind==1 and (backspace or p_b) and inbox.panel.view then
        sel,dirty=(page==11 and inbox.team.back(sel) or page==6 and inbox.office.active() and inbox.office.back(sel) or page==6 and inbox.panel.book and inbox.panel.book.active() and inbox.panel.book.back() or page==6 and inbox.panel.mail and inbox.panel.mail.back(sel) or inbox.panel.detail(nil,sel)),true
        return
    end
    if open and kind==1 and escape then open,dirty=false,true;return end
    if open and kind ~= 1 then
        if escape or (toggle and was[1]) or (backspace and pick == 0) then
            open, pick, turn, dirty = false, 0, 0, true
            return
        elseif backspace and pick > 0 then
            pick, turn, dirty = 0, 0, true
            return
        end
    end
	if toggle and open and pick > 0 then
		toggle, pick, dirty = false, 0, true     -- O / B while choosing an amount: back to the list
	end
	-- O and LB + D-pad right close whatever is open, and without a tile open the app (phone out).
	if toggle and open then
		open, dirty = false, true
	elseif (toggle or p_app) and (p_app or phone_out or not real()) and not CONFIG.tile then
		open_as(1)
		read_clock()
		toggle = true
	elseif toggle then
		toggle = false
		if tick - nag > 200 then
			nag = tick
			pcall(vise.events.emit, "drug_state", "M|Pegue o celular: o " .. CONFIG.app_name .. " está " .. (CONFIG.tile and "na tela inicial." or "nele."))
		end
	elseif not open and spot > 0 and (p_spot or k_use) then
		if not p_spot then
			with_pad = false
		end
		open_as(spot)
		toggle = true
	end
	if open and (down(CONFIG.key_up) or down(CONFIG.key_down) or down(CONFIG.key_left) or down(CONFIG.key_right) or k_use) then
		with_pad = false
	end
	if with_pad ~= use_pad then
		use_pad, dirty = with_pad, true
	end
	if toggle then
		return
	end
	if not open then
		was[2], was[3] = false, false
		-- Answering without the phone: LB + A / LB + B, and LB + X books the text for later.
		-- Set 238: A alone takes a text (see CONFIG.take_lone); the order under way stays LB + A.
		if p_a and not hold and offer_on and CONFIG.take_lone ~= false then
			if a_gap >= CONFIG.take_gap and inbox.secs() - (was.o_at or 0) >= CONFIG.take_wait and tick - (was.busy or -999) > 120 then
				send("o|yes")
			elseif (was.alog or 0) < 6 then
				was.alog = (was.alog or 0) + 1
				vise.log(TAG .. "A alone did not take the text: " .. (tick - (was.busy or -999) <= 120 and "the cook or a piece being put down has A"
					or a_gap < CONFIG.take_gap and "A was pressed again too soon (sprinting?)" or "the text only just came"))
			end
		elseif hold and (p_a or p_b) and (offer_on or job_on) then
			send(offer_on and (p_a and "o|yes" or "o|no") or (p_a and "d|quick" or "d|cancel"))
		elseif pressed(CONFIG.pad_later, 11) and hold and offer_on then
			send("o|later|" .. (inbox.lh or 2))
		end
		return
	end
	local up, dn = down(CONFIG.key_up) or p_up, down(CONFIG.key_down) or p_dn
	if pick > 0 then
		if down(CONFIG.key_left) and down(CONFIG.key_right) then
			was[2], was[3], pick, dirty = true, true, 0, true
			return
		end
		choose(pad, up, dn, k_use or p_a)
		return
	end
	if kind == 1 and inbox.sl then     -- set 233: or the phone's own Select; a press seen both ways counts once
		p_a = inbox.sl.take(k_use or p_a, was[4] == true or was[7] == true, tick)
		k_use = false
	end
	if up or dn then
        if inbox.panel.ask then inbox.panel.ask,inbox.panel.message,dirty=nil,nil,true end
        held += 1
		if held == 1 or (held > 14 and held % 4 == 0) then
			sel = up and (sel - 2) % math.max(1, rows) + 1 or sel % math.max(1, rows) + 1
		end
	else
		held = 0
	end
	-- (Only the phone has pages.)
	local keyboard_left = pressed(CONFIG.key_left, 2)
	if kind==1 and inbox.quick then
        if keyboard_left or p_left then inbox.shortcuts()
        elseif k_use or p_a or pressed(CONFIG.key_right,3) or p_right then use(sel) end
        return
    elseif keyboard_left and kind==1 and inbox.panel.view then
        sel,dirty=(page==11 and inbox.team.back(sel) or page==6 and inbox.office.active() and inbox.office.back(sel) or page==6 and inbox.panel.book and inbox.panel.book.active() and inbox.panel.book.back() or page==6 and inbox.panel.mail and inbox.panel.mail.back(sel) or inbox.panel.detail(nil,sel)),true
    elseif keyboard_left and kind ~= 1 then
		open, dirty = false, true
		return
	elseif keyboard_left or (p_left and not hold) then
		if kind == 1 then
			page,sel=inbox.panel.move(page,sel,CONFIG.adjacent(page,-1))
            dirty=true
		end
	elseif pressed(CONFIG.key_right, 3) or (p_right and not hold) then
		if kind==1 and page==6 and inbox.office and inbox.office.decor and inbox.office.decor.editing() then
            inbox.panel.notice("Salve ou cancele a previa",tick)
            return
        end
        if kind == 1 then
            page,sel=inbox.panel.move(page,sel,CONFIG.adjacent(page,1))
            dirty=true
		end
	elseif k_use or p_a then
		use(sel)
	end
end

pcall(vise.events.on, "drug_menu_open", function(text)
	if inbox.editingCamera and (text=="app" or text=="kitchen" or text=="plug") then return end
    if text == "kitchen" then
		ask_kitchen = true
	elseif text == "app" then     -- set 118: the phone's own tile (drug_tile.luau)
		if not open then
			if not phone_out then       -- set 196f: the pick itself says the phone is out (see phone_look)
				CONFIG.picked = tick
				phone_out, dirty = true, true
			end
			open_as(1)
		end
	elseif text == "tile" or text == "notile" then
		-- set 120: with the tile there, only it opens the app
		CONFIG.tile = text == "tile"
	else
		ask_plug = true
	end
end)
-- "1" the game's list can be had, "o" one is open, "c" closed (the key that closed it is not
-- this file's), "2" / "3" it could not be shown: that menu is drawn.
pcall(vise.events.on, "drug_lists", function(s)
	if s == "o" or s == "c" then
		if listk then
			was[1], was[4], was[7] = true, true, true      -- set 238: nor A (it may have picked the row)
		end
		listk = s == "o"
	else
		lists = s == "1"
		inbox.lw.told = true
		if s == "2" or s == "3" then
			inbox.lw.why = "the game would not show it (drug_dealer.luau's line in vise.log says more)"
		elseif s == "0" and string.sub(inbox.lw.why, 1, 8) ~= "the game" then
			inbox.lw.why = "drug_dealer.luau says the list cannot be had (its \"list:\" line at the start of vise.log says why)"
		end
		if s == "2" or s == "3" then
			open_as(tonumber(s))
		end
	end
end)

-- Set 238: drug_cook.luau's cook bar ("drug_cook_at", every tick it runs) and a piece being put
-- down ("drug_busy", drug_cook / drug_grow) want A: A alone does not take a text then.
pcall(vise.events.on, "drug_cook_at", function()
	was.busy = tick
end)
pcall(vise.events.on, "drug_busy", function()
	was.busy = tick
end)
-- (scripts have no os library: the game's own timer, in seconds)
inbox.secs = function()
	local ok, ms = pcall(vise.native.call, "MISC::GET_GAME_TIMER", "->i32")
	return (ok and type(ms) == "number" and ms > 0) and ms / 1000 or tick / 43
end

-- Camera placement runs only after the phone has released its display and controls.
function inbox.cameraTip(text)
    if not text or (text==inbox.lastTip and tick<inbox.nextTip) then return end
    inbox.lastTip,inbox.nextTip=text,tick+100
    if inbox.panel.tr then text=inbox.panel.tr(text) end
    if vise.gameui then
        if inbox.tipId then pcall(vise.gameui.cancel,inbox.tipId) end
        local ok,id=pcall(vise.gameui.notice,"tip","",text,nil,3)
        if ok and type(id)=="number" then inbox.tipId=id;return end
    end
    pcall(vise.events.emit,"drug_state","M|"..text)
end
function inbox.cameraFrame()
    local editor=inbox.office.decor
    if not inbox.editingCamera then
        if not editor.world() then return false end
        inbox.editingCamera=tick
        if inbox.desk then inbox.desk.active=false end
        inbox.lastTip=nil
        open,dirty,height=false,true,0
        ask_plug,ask_kitchen=false,false
        inbox.lw.want=0
        CONFIG.picked=nil
        if inbox.sl then pcall(inbox.sl.off) end
        game_prompt(false)
        real_end()
        pcall(vise.events.emit,"drug_menu","0|0")
        vise.log(TAG.."Editor Firma: waiting for phone")
    end
    if tick%3==0 then phone_look() end
    local ready=me~=nil and not veh and not phone_out and (phone_state==-1 or not CONFIG.real_phone)
    if not ready and (tick-inbox.editingCamera>600 or down(0x2E) and tick-inbox.editingCamera>15) then
        editor.back()
    end
    local ok,msg=pcall(editor.worldStep,tick,down,ready)
    if not ok then
        vise.log(TAG.."Editor Firma: "..tostring(msg))
        editor.back()
        msg="Falha na previa. Edicao cancelada"
    end
    if not editor.world() then
        inbox.editingCamera=nil
        inbox.panel.view,inbox.panel.ask,inbox.panel.message=nil,nil,nil
        dirty=true
        was[4],was[13]=down(CONFIG.key_use),down(0x1B)
        msg=msg or "Edicao encerrada"
        vise.log(TAG.."Editor Firma: "..msg)
    end
    inbox.cameraTip(msg)
    return true
end

rebuild()
vise.log(TAG .. "loaded")

-- Every tick. (Set 233: kept in `inbox`, no local is left, and run from the handler below.)
inbox.tick = function()
	if not CONFIG.enabled then
		return
	end
	tick += 1
    if tick==60 or tick%600==0 then pcall(vise.events.emit,"firma_language",CONFIG.language.code) end
    inbox.panel.step(tick)
    inbox.office.step(tick)
    if inbox.panel.personal then inbox.panel.personal.step(inbox.secs(),tick) end
    if tick%60==0 then inbox.panel.chronicle.flush() end
    inbox.office.biz.police.step(tick,inbox.office.biz.get,inbox.office.biz.resolvePolice)
    if open and tick%86==0 and (inbox.quick or page==6 or page==11) then dirty=true end
    inbox.office.regions.step(tick)
    inbox.office.routes.step(tick)
    inbox.office.decor.step(tick,inbox.desk.active or (open and kind==1 and page==6))
    if inbox.cameraFrame() then return end
    local post,id=inbox.presence.step(tick,open or inbox.shelf.active or inbox.desk.active or listk or not me)
    if post then
        inbox.chosen={k=post,id=id,untilTick=tick+1200}

    end
    inbox.team.step(open or inbox.shelf.active or inbox.desk.active or phone_out or listk or not me,inbox.career and tonumber(inbox.career.rank),tick)
    if news then
		read_notes()
	end
	if tick % 1800 == 100 and scr_tries < 6 then
		screen()
	end
	if CONFIG.real_phone and phone_fails < 5 and tick % 6 == 0 then
		phone_look()
	end
	-- Prime the detached target only with the native phone up, while no
    -- menu owns input. This moves the initial render batches before the click.
    local warming = CONFIG.preload_screen and CONFIG.tile and CONFIG.real_screen
        and real() and phone_out and phone_state==9 and not open and not listk
        and not inbox.attached and rt_fail<2 and not ask_kitchen and not ask_plug
    if warming and not inbox.priming then
        inbox.firstProbe, face_tries=true,0
        kind,dirty=1,true
        page,sel=inbox.panel.home(offer_on or job_on)
        if offer_on or job_on then sel=3 end
        inbox.startDashboard()
        read_clock()
        pcall(vise.events.emit,"drug_gfx","K")
    end
    inbox.priming=warming
    if warming then
        if not phone_ent or not vise.native.handle_valid(phone_ent) then
            if me and (inbox.firstProbe or tick%10==0) and face_tries<20 then
                inbox.firstProbe=false
                phone_find()
            else
                phone_ent=nil
            end
        end
    elseif phone_out and (open and kind == 1) then
        phone_track()
	elseif face_ok or phone_ent ~= nil then
		face_ok, phone_ent = false, nil
	end
	if tick == 2 then
		pcall(vise.events.emit, "drug_lists_ask", "")
	end
	if inbox.lw.want > 0 and (inbox.lw.told or tick > inbox.lw.till) then
		-- set 209: the answer came (or none in 1.5 s): the menu that waited
		local k = inbox.lw.want
		inbox.lw.want, inbox.lw.told = 0, true
		if not open and not listk then
			open_as(k)
		end
	end
	if ask_plug then
		-- You locked on to the Plug and pressed: his menu, on the first drug.
		ask_plug = false
		open_as(3)
	elseif ask_kitchen then
		ask_kitchen = false
		if not open and not listk then
			open_as(2)
		end
	elseif open and tick % 43 == 0 and ((kind == 3 and not plug_near) or (kind == 2 and not in_kitchen)) then
		open, dirty = false, true      -- you walked away from him, or out of the kitchen
	elseif open and kind == 1 and real() and not phone_out then
		open, dirty = false, true      -- you put the phone away
	elseif open and kind == 1 and tick % 43 == 7 then
		read_clock()
	end
    inbox.interactionBlocked=open or phone_out or listk or inbox.desk.active or not me or inbox.office.decor.editing()
    inbox.living.step(tick,inbox.interactionBlocked,down)
    inbox.atSafe=inbox.visits.safeStep(tick,inbox.interactionBlocked or inbox.shelf.active,down)
    if inbox.shelf.step(inbox.visits.shelfKey(),inbox.interactionBlocked,down) or inbox.atSafe then
        -- Both track key release even when the nearest object changes.
    elseif inbox.desk.step(tick,open or phone_out or listk,down) then
        if scr_w==0 then screen() end
    elseif not listk then
		keys()
	end
    if inbox.office.decor.world() then inbox.cameraFrame();return end
	if inbox.sl then     -- set 233: the phone's Select, only while the app is up on the game's phone
		pcall(inbox.sl.hold, CONFIG.select == true and open and kind == 1 and phone_out and real(), CONFIG.select_hash, tick)
	end
	if veh ~= was.vv then     -- set 59: into or out of a vehicle: the prompt is made again there
		was.vv = veh
		if gp then
			U("DELETE", "i32->", gp)
			gp, gp_at = nil, 0
		end
	end
	-- set 114 ("if i dont have a controller the trap app has a weird font"): the game's own
	-- prompt with the keyboard too (its key opens the app as O does)
	game_prompt(CONFIG.game_prompt == true and phone_out and not open and real() and not CONFIG.tile)
	if not ps and (use_pad or tick % 30 == 0) and down(CONFIG.pad_ps) then
		ps, dirty = true, true
	end
	if open and use_pad and CONFIG.pad_block ~= 0 then
		down(CONFIG.pad_block + (veh and 1 or 0))
	elseif veh and phone_out and CONFIG.pad == true and CONFIG.pad_block ~= 0 and CONFIG.pad_stove ~= 0 and not CONFIG.tile then
		down(CONFIG.pad_block + 2)     -- Y / Triangle opens the app: it must not get you out as well
	end
	if dirty then
		rebuild()
		gen += 1
	end
    if open and kind==1 and not inbox.quick and not inbox.panel.view then
        inbox.panel.last=page
        inbox.panel.indexes[page]=sel
    end
    real_step(warming and not open and not listk)
	-- Tell drug_ui.luau the room taken on the left (plus 0.5 for a controller, 0.75 for a
	-- PlayStation one) and what is open (0 nothing, 1 the app, 2 the kitchen's menu, 3 the
	-- Plug's). When it changes, and now and then.
	local v = height + (listk and 1 or 0) + (use_pad and (ps and 0.75 or 0.5) or 0) + (open and kind or 0) * 10000
	if v ~= said or tick % 45 == 0 then
		said = v
		pcall(vise.events.emit, "drug_menu", v % 10000 .. "|" .. v // 10000)
	end
end
-- Set 233: an error in the tick, or a tick VISE cuts short (its execution budget; pcall does
-- not see that one), stops the tick for good, and VISE calls no on_unload then: the phone's
-- Select would stay taken and no tile of the home screen would open. An error gives it back
-- at once; a second handler, which VISE goes on calling, gives it back when the tick above
-- no longer counts.
vise.on_tick(function()
	if not inbox.sl then
		return inbox.tick()
	end
	local ok, why = pcall(inbox.tick)
	if not ok then
		pcall(inbox.sl.off, "the tick stopped with an error")
		error(why, 0)
	end
end)
vise.on_tick(function()
	if inbox.sl and CONFIG.enabled then
		if inbox.beat == tick then
			pcall(inbox.sl.off, "the tick no longer runs")
		end
		inbox.beat = tick
	end
end)
