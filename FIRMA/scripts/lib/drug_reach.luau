-- drug_reach: set 237, "reach" instead of levels.
--
-- drug_orders.luau keeps its reputation tier (1 to 4) and every script that reads it ("drug_rep")
-- works as before. What changes is how you get there and how you hear of it:
--   * the tier rises from the people you deal with as well as from the dollars earned: the plugs
--     you paid, the debts to a plug you paid back in time, the regulars on your line who are
--     loyal, the gang people who bought from you (CONFIG.need);
--   * nobody says "level": the Plug, a regular, the blocks say in their own words what opens up;
--   * the app shows how people talk about you ("Y|<standing>|<what they ask for>" on
--     "drug_state"; drug_menu.luau and drug_ui.luau show it instead of the dollars to the next).
-- A tier once reached is kept (saved as "reach"); a save from before starts at the tier its
-- dollars gave it. With CONFIG.on = false nothing here is used and the scripts are as before.
--
-- The module is a table: CONFIG, words (what the other scripts say at a closed door), and
-- make(api) for drug_orders.luau. api: log, say, on (vise.events.on), emit, get, set (the save),
-- tps, line (the customers), look (drug index, name -> model, kind), drugs.

local M = {}

local CONFIG = {
	on = true,
	money = true,           -- dollars earned alone still open things, as before (false: only people do)
	-- What it takes to get to tier 2, 3 and 4 without the dollars. buys: times you paid a plug;
	-- fronts: debts to a plug paid off before his time ran out; loyal: customers on your line at
	-- loyalty `loy` or more; gang: sales to gang people. All of a row must be there.
	need = {
		[2] = { buys = 4, fronts = 0, loyal = 3, loy = 5, gang = 0 },
		[3] = { buys = 8, fronts = 3, loyal = 6, loy = 6, gang = 5 },
		[4] = { buys = 15, fronts = 8, loyal = 10, loy = 8, gang = 20 },
	},
	check_seconds = 2,      -- how often the people are counted
	first_seconds = 3,      -- after a rise, the first word comes this much later
	gap_seconds = 10,       -- and the next people's this far apart
	-- The app's line, by tier, and what people ask you for.
	standing = { "Cara nova na área", "Já sabem seu nome", "Dizem que você move peso", "A cidade passa por você" },
	asks = { "querem gramas", "querem onças", "querem libras", "querem quilos" },
	-- Who says what when a tier is reached (%s: the name). plug: the Plug; reg: a regular;
	-- gang: the blocks; know: whoever "knows somebody" (the Plug, or the regular).
	lines = {
		[2] = {
			plug = "%s: você volta e você paga. Daqui pra frente eu trago mais pra você. Faltou grana um dia? Posso deixar um pouco no fiado.",
			reg = "%s: todo mundo perguntando quem é o meu fornecedor. Você consegue onças?",
		},
		[3] = {
			plug = "%s: você sempre honrou meu dinheiro. Agora vou trabalhar com mais peso com você.",
			reg = "%s: meu pessoal quer comprar libras de você.",
			gang = "Recado dos quarteirões: o pessoal deles compra de você. O chefe vai te ouvir. Fala com os capangas dele.",
			know = "%s: conheço uma pessoa. Tem gente procurando trabalho: segurança, cozinheiro, uns moleques que fariam esquina pra você.",
		},
		[4] = {
			plug = "%s: ninguém faz girar como você. O que você precisar, eu vou ter.",
			reg = "%s: tem gente me pedindo quilos. Gente séria.",
			know = "%s: tem mais moleques querendo fazer esquina pra você.",
		},
	},
}
M.CONFIG = CONFIG

-- What the other scripts say at a door that is still closed (they fall back on their own words
-- when this file is missing or switched off). Row names: 28 letters at most, no ":" or "|".
M.words = {
	corner = "Ninguém vai fazer esquina pra você ainda. Alguém precisa falar bem de você primeiro.",
	corner_row = "Ninguém pra segurar esquina",
	front_no = "%s não vende no fiado pra quem mal conhece. Volta pagando à vista mais algumas vezes.",
	front_cap = "%s confia em você até $%d por enquanto, e %s custa $%d.",
	work = "Você ainda não conhece ninguém que trabalharia pra você.",
	supply = "A gangue %s não sabe seu nome. O pessoal deles precisa comprar de você antes do chefe ouvir falar.",
	supply_boss = "%s A gangue %s ainda não sabe seu nome. Até lá, você paga a taxa deles pra poder trabalhar.",
	supply_row = "Chefe ainda não te recebe",
	tut = "seu nome cresce com as pessoas que confiam em você: pague o Fornecedor, mantenha seus clientes fiéis, venda pro pessoal das gangues. "
		.. "O dinheiro também fala. Vêm pedidos maiores e mais portas se abrem. Firma, PEDIDOS mostra onde você está.",
	tut_end = "Tutorial concluído. Pague o Fornecedor e mantenha seus clientes fiéis: as portas se abrem conforme as pessoas confiam em você (Firma, PEDIDOS mostra onde você está).",
}

function M.make(api)
	local R = { on = CONFIG.on == true }
	local floor = nil                       -- the tier you reached, kept; nil: nothing saved yet
	local buys, fronts, gang = 0, 0, 0
	local spent, f_note, s_note = 0, nil, nil       -- kept for the step: handlers only store
	local owed, left = nil, 0               -- the debt as last heard, and the minutes it had left
	local plug_name = "O Fornecedor"
	local why, last_who = "sale", nil       -- what happened last, and the last buyer
	local queue, next_say, next_check = {}, 0, 0
	local now = 0

	local function save()
		pcall(api.set, "reach", string.format("%d|%d|%d|%d", floor or 1, buys, fronts, gang))
	end
	do
		local ok, v = pcall(api.get, "reach")
		local a, b, c, d = string.match(type(v) == "string" and v or "", "^(%d+)|(%d+)|(%d+)|(%d+)$")
		if ok and a ~= nil then
			floor, buys, fronts, gang = math.clamp(tonumber(a), 1, 4), tonumber(b), tonumber(c), tonumber(d)
		end
	end
	pcall(api.on, "drug_plug_spent", function()
		spent += 1
	end)
	pcall(api.on, "drug_state", function(text)
		if type(text) == "string" then
			local k = string.sub(text, 1, 2)
			if k == "F|" then
				f_note = text
			elseif k == "S|" and string.sub(text, 3, 3) == "@" then
				s_note = text
			end
		end
	end)

	-- The tier for these dollars' tier `t`: never below what you reached.
	function R.of(t)
		if floor == nil then
			floor = t                       -- a save from before: it keeps what its dollars gave it
			save()
		end
		return math.max(floor, CONFIG.money and t or 1)
	end

	local function loyal(at)
		local n, best = 0, nil
		for _, c in api.line do
			if type(c) == "table" and type(c.loy) == "number" then
				n += c.loy >= at and 1 or 0
				if best == nil or c.loy > best.loy then
					best = c
				end
			end
		end
		return n, best
	end

	-- A sale went through: to whom, and "drug=grams".
	function R.sold(who, what)
		why, last_who = "sale", who
		local name = string.match(tostring(what), "^(.-)=")
		for i, d in api.drugs do
			if d.name == name then
				local ok, _, kind = pcall(api.look, i, tostring(who))
				if ok and kind == "gang" then
					gang += 1
					save()
				end
				break
			end
		end
	end

	-- Tier `t` was reached: the people say so, one after the other. True: said here.
	function R.rise(t)
		local L = CONFIG.lines[t]
		if not R.on or L == nil then
			return false
		end
		if floor == nil or t > floor then
			floor = t
			save()
		end
		local _, best = loyal(0)
		local reg = best ~= nil and best.who or (last_who ~= nil and last_who ~= "" and last_who) or "Um cliente"
		for _, c in api.line do
			if type(c) == "table" and c.who == last_who and best ~= nil and c.loy >= best.loy then
				reg = c.who                 -- the one you just served, if he is as loyal as any
			end
		end
		local order = why == "plug" and { "plug", "know", "reg", "gang" } or { "reg", "know", "plug", "gang" }
		local at = now + math.floor(CONFIG.first_seconds * api.tps)
		for _, k in order do
			if L[k] ~= nil then
				local who = (k == "plug" or (k == "know" and why == "plug")) and plug_name or reg
				table.insert(queue, { at = math.max(at, next_say), text = string.format(L[k], who) })
				at = math.max(at, next_say) + math.floor(CONFIG.gap_seconds * api.tps)
				next_say = at
			end
		end
		api.log("reach: " .. t .. " now, by " .. why .. " (" .. buys .. " buys, " .. fronts .. " debts paid in time, "
			.. (loyal((CONFIG.need[t] or {}).loy or 5)) .. " loyal, " .. gang .. " gang sales)")
		return true
	end

	-- The admin page moved you to tier `t`: what you reached is that, and the count starts again.
	function R.set(t)
		floor, buys, fronts, gang = t, 0, 0, 0
		queue = {}
		save()
	end

	-- The app's line.
	function R.tell(t)
		pcall(api.emit, "drug_state", "Y|" .. (CONFIG.standing[t] or "") .. "|" .. (CONFIG.asks[t] or ""))
	end

	-- Every tick, with the tier as it is. A number: the tier the people have taken you to.
	function R.step(tick, t)
		now = tick
		if spent > 0 then
			buys += spent
			spent, why = 0, "plug"
			save()
		end
		if s_note ~= nil then
			plug_name = string.match(s_note, "^S|@([^,|]+)") or plug_name
			s_note = nil
		end
		if f_note ~= nil then
			local o, m = string.match(f_note, "^F|%d|(%d+)|%d|(%d+)")
			f_note = nil
			o, m = tonumber(o), tonumber(m)
			if o ~= nil then
				if o == 0 and owed ~= nil and owed > 0 and left > 0 then
					fronts += 1             -- paid off with time to spare
					why = "plug"
					save()
				end
				owed, left = o, m or 0
			end
		end
		if queue[1] ~= nil and tick >= queue[1].at then
			api.say(table.remove(queue, 1).text)
		end
		if tick < next_check then
			return nil
		end
		next_check = tick + math.floor(CONFIG.check_seconds * api.tps)
		if floor ~= nil and t > floor then
			floor = t
			save()
		end
		local need = CONFIG.need[t + 1]
		if need ~= nil and buys >= need.buys and fronts >= need.fronts and gang >= need.gang
			and (loyal(need.loy)) >= need.loyal then
			return t + 1
		end
		return nil
	end

	return R
end

return M
