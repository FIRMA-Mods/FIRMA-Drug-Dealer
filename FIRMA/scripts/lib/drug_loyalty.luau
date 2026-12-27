-- drug_loyalty: how a customer's standing reads and sounds (script set 237, "loyalty").
--
-- drug_orders.luau keeps a loyalty of 0 to 10 for everyone on your line (c.loy), saved and
-- logged as before. Nothing of that changes here. This lib is only what the player gets to
-- see and hear of it:
--   - the TRAP app's LINE page shows a word for the number (drug_menu.luau: L.row, L.note);
--   - a customer's text is worded by standing (L.text): a new one is wary, a regular is brief,
--     one who is slipping away says so. Someone who has bought before and sits in the middle
--     keeps the texts the mod always had;
--   - at the hand-over they sometimes say a word (L.sold), always when their standing went up;
--   - the first time someone drops to the lowest standing they tell you (L.moved);
--   - a text you did not answer costs nothing when you were plainly busy (L.let): a hand-over
--     going on, orders already waiting for you, or the quiet time of a mission or a load.
--     Before, every unanswered text cost a point.
-- With CONFIG.on = false (or this file missing) both scripts do exactly what they did before.
-- Every number is my pick.

local L = {}

L.CONFIG = {
	on = true,
	-- Standing by loyalty. slip and cool: this or less. regular, solid, family: this or more
	-- (regular = drug_orders.luau's CONFIG.trusted, 5: they never rob you). In between: "new"
	-- with no sale yet, "comes back" after one.
	slip = 1, cool = 2, regular = 5, solid = 7, family = 9,
	words = { "sumindo", "esfriando", "novo", "voltou", "fixo", "firmeza", "família" },
	note = "Clientes fixos nunca te roubam.",        -- the LINE page's second line (was "Loyalty 5+ never robs you.")
	talk = 35,          -- of 100 sales to someone on your line: they say a word at the hand-over
	                    -- (always when their standing went up)
	busy_queue = 1,     -- orders waiting for you (not the one under way) from which a text you
	                    -- left unanswered costs nothing
}
local C = L.CONFIG

-- Their texts: the order ("3 g of Weed") and the dollars go in. No "|" (the screen scripts
-- split on it). Band 4 (comes back) has none: drug_orders.luau's own lines stay.
local TEXTS = {
	{ "última vez que eu peço. %s, $%d", "você ainda tá nessa ou não? %s, $%d", "tô te chamando faz tempo. %s por $%d, sim ou não" },
	{ "você tá difícil de achar. %s, $%d", "tá por aí dessa vez? preciso de %s, $%d" },
	{ "esse número tá certo? procurando %s. tenho $%d", "peguei seu número com um amigo. %s, $%d. onde?",
		"oi. consegue %s? $%d. num lugar aberto" },
	{},
	{ "sou eu de novo. %s, $%d", "%s por $%d. tranquilo", "preciso de %s, $%d na mão. só avisar" },
	{ "%s. $%d. tô indo", "%s, $%d. chega quando der", "você sabe quem é. %s, $%d" },
	{ "parça. %s quando puder. $%d", "sou eu. %s, $%d", "%s. $%d. sem pressa" },
}
-- At the hand-over, by the standing they have after it.
local SOLD = {
	{ "até que enfim.", "finalmente. achei que tinha me esquecido." },
	{ "finalmente. achei que tinha me esquecido.", "beleza. melhorou." },
	{ "tá tudo aí. pode contar se quiser.", "tamo certo? beleza. eu nunca estive aqui." },
	{ "valeu pela força.", "agradeço. te chamo de novo." },
	{ "sempre no horário.", "tranquilo como sempre." },
	{ "você nunca falha.", "nem preciso conferir." },
	{ "meu parceiro.", "tmj, parça." },
}
-- Their standing went up to this.
local UP = {
	nil,
	"beleza. voltamos a conversar.",
	"beleza. tamo de boa de novo.",
	"aí sim. vou guardar esse número.",
	"agora você é meu cara. não ligo pra mais ninguém.",
	"a gente já faz isso faz um tempo. você é firmeza.",
	"a essa altura você é família.",
}
-- Down to the lowest.
local SLIP = {
	"você tá me ignorando. tenho outros números.",
	"mais uma vez e eu paro de ligar.",
	"tô começando a achar que você não quer meu dinheiro.",
}

local st = { hand = false, watched = false }

local function log(text)
	pcall(vise.log, "drug_orders: " .. text)
end

-- 1 slipping, 2 cooling, 3 new, 4 comes back, 5 regular, 6 solid, 7 family.
local function band(loy, n)
	loy, n = tonumber(loy) or 0, tonumber(n) or 0
	if loy <= C.slip then
		return 1
	elseif loy <= C.cool then
		return 2
	elseif loy >= C.family then
		return 7
	elseif loy >= C.solid then
		return 6
	elseif loy >= C.regular then
		return 5
	end
	return n > 0 and 4 or 3
end

local function one(list)
	return list[math.random(#list)]
end

-- The word for a loyalty and a number of sales.
function L.word(loy, n)
	return C.words[band(loy, n)] or ""
end

-- The LINE page: a row's right side, and the page's second line.
function L.row(n, loy)
	return tostring(n) .. (tonumber(n) == 1 and " venda  " or " vendas  ") .. L.word(loy, n)
end
L.note = C.note

-- What customer c writes for `what` at `price`; `was` is drug_orders.luau's own line, kept
-- when there is nothing else to say.
function L.text(c, what, price, was)
	local ok, text = pcall(function()
		local set = TEXTS[band(c.loy, c.n)]
		return #set > 0 and string.format(one(set), what, price) or was
	end)
	return ok and type(text) == "string" and text or was
end

-- A sale to c went well (the point is already added, the sale counted).
function L.sold(c, say)
	pcall(function()
		local now, was = band(c.loy, c.n), band(c.loy - 1, c.n - 1)
		if now > was and UP[now] ~= nil then
			log(c.who .. " is '" .. C.words[now] .. "' now (loyalty " .. c.loy .. ")")
			say(c.who .. ": " .. UP[now])
		elseif math.random(100) <= C.talk then
			say(c.who .. ": " .. one(SOLD[now]))
		end
	end)
end

-- c's loyalty moved by d (already done). Down to the lowest standing: they say so, once.
function L.moved(c, d, say)
	pcall(function()
		if d < 0 and c.loy > 0 and band(c.loy, c.n) == 1 and band(c.loy - d, c.n) > 1 then
			log(c.who .. " is '" .. C.words[1] .. "' now (loyalty " .. c.loy .. ")")
			say(c.who .. ": " .. one(SLIP))
		end
	end)
end

-- drug_dropoff.luau says where the order under way stands ("J|...|<stage>|<paid>", "|w" behind
-- it for a walk-up): a hand-over is going on from the moment you are at the spot (or he is at
-- your car, or walking up) until it is over.
function L.watch()
	if st.watched then
		return
	end
	st.watched = true
	pcall(vise.events.on, "drug_state", function(text)
		if type(text) == "string" and string.sub(text, 1, 2) == "J|" then
			local stage, paid = string.match(text, "|(%d)|(%d)|?w?$")
			st.hand = stage ~= nil and (stage ~= "0" or paid == "1" or string.sub(text, -2) == "|w")
		end
	end)
end

-- A text from `who` was left unanswered. True: you were plainly busy, it costs nothing.
function L.let(who, queued, quiet)
	local why = quiet and "quiet time" or st.hand and "a hand-over was going on"
		or (tonumber(queued) or 0) >= C.busy_queue and (queued .. " waiting for you") or nil
	if why == nil then
		return false
	end
	log(tostring(who) .. "'s text went unanswered while you were busy (" .. why .. "): no loyalty lost")
	return true
end

return L
