--!strict
-- Seasonal content ported from js/app.js: Target Arena, the always-on
-- "Signal" campaign, the ICEWIRE winter event and profile cosmetics.
-- Event dates follow Kyiv time (UTC+2 in winter), as on the web.

local Events = {}

-- Target Arena -------------------------------------------------------------------

Events.ARENA = {
	stakes = { 25, 100, 250 },
	duration = 15,
	maxBonus = 5,
	dailyLimit = 10,
	minHitGap = 0.09,
	targetCount = 160,
}

Events.ARENA_DEPTHS = {
	{ key = "near", label = "БЛИЖНЯ ЛІНІЯ", points = 1, bonus = 0.19, scale = 0.78, minX = 0.06, maxX = 0.32, minY = 0.36, maxY = 0.63, next = 1.05 },
	{ key = "mid", label = "СЕРЕДНЯ ЛІНІЯ", points = 2, bonus = 0.22, scale = 0.57, minX = 0.34, maxX = 0.59, minY = 0.28, maxY = 0.59, next = 0.85 },
	{ key = "far", label = "ДАЛЬНЯ ЛІНІЯ", points = 3, bonus = 0.29, scale = 0.40, minX = 0.64, maxX = 0.88, minY = 0.17, maxY = 0.53, next = 0.68 },
}

Events.ARENA_TARGETS = {
	standard = { key = "standard", label = "ТАКТИЧНА МІШЕНЬ", scoreBonus = 0, bonus = 0 },
	elite = { key = "elite", label = "ЕЛІТНИЙ МАЯК", scoreBonus = 1, bonus = 0.1 },
	decoy = { key = "decoy", label = "ХИБНИЙ СИГНАЛ", scoreBonus = 0, bonus = 0 },
}

Events.ARENA_PAYOUTS = {
	{ minimumScore = 21, multiplier = 1.50, label = "ЕЛІТА · 150%" },
	{ minimumScore = 17, multiplier = 1.25, label = "МАЙСТЕР · 125%" },
	{ minimumScore = 13, multiplier = 1.00, label = "ВНЕСОК ПОВЕРНУТО · 100%" },
	{ minimumScore = 9, multiplier = 0.30, label = "ЧАСТКОВО · 30%" },
	{ minimumScore = 5, multiplier = 0.10, label = "РОЗІГРІВ · 10%" },
	{ minimumScore = 0, multiplier = 0, label = "ПРОМАХ · 0%" },
}

function Events.arenaPayout(score: number)
	for _, tier in Events.ARENA_PAYOUTS do
		if score >= tier.minimumScore then
			return tier
		end
	end
	return Events.ARENA_PAYOUTS[#Events.ARENA_PAYOUTS]
end

export type ArenaTarget = { kind: string, depth: number, x: number, y: number, points: number, bonus: number }

-- The server draws the whole target sequence; the client only shows it.
function Events.arenaTargets(rng: Random): { ArenaTarget }
	local list = {}
	for _ = 1, Events.ARENA.targetCount do
		local depthRoll = rng:NextNumber()
		local depthIndex = if depthRoll < 0.42 then 1 elseif depthRoll < 0.79 then 2 else 3
		local depth = Events.ARENA_DEPTHS[depthIndex]
		local kindRoll = rng:NextNumber()
		local kind = if kindRoll < 0.09 then "decoy" elseif kindRoll > 0.82 then "elite" else "standard"
		local target = Events.ARENA_TARGETS[kind]
		local decoy = kind == "decoy"
		table.insert(list, {
			kind = kind,
			depth = depthIndex,
			x = depth.minX + rng:NextNumber() * (depth.maxX - depth.minX),
			y = depth.minY + rng:NextNumber() * (depth.maxY - depth.minY),
			points = if decoy then 0 else depth.points + target.scoreBonus,
			bonus = if decoy then 0 else depth.bonus + target.bonus,
		})
	end
	return list
end

-- Event calendar -----------------------------------------------------------------

function Events.kyivDate(): string
	return os.date("!%Y-%m-%d", os.time() + 2 * 3600) :: string
end

Events.HALLOWEEN = { id = "halloween-2026", title = "NIGHTFALL DROP · THE 13TH SIGNAL", startDate = "2026-10-18", endDate = "2026-11-03" }
Events.WINTER = {
	id = "icewire-2026",
	title = "ICEWIRE · ZERO HOUR",
	startDate = "2026-12-12",
	endDate = "2027-01-17",
	dailyCaps = { case = 2, battle = 1, arena = 1 },
	routeSeconds = 20,
	routeRuns = 3,
	reactorMax = 2500,
}

export type EventStatus = { date: string, active: boolean, upcoming: boolean, ended: boolean }

function Events.status(event: { startDate: string, endDate: string }): EventStatus
	local date = Events.kyivDate()
	return {
		date = date,
		active = date >= event.startDate and date <= event.endDate,
		upcoming = date < event.startDate,
		ended = date > event.endDate,
	}
end

-- Cosmetics --------------------------------------------------------------------------

Events.COSMETICS = {
	night_hunter_2026 = { id = "night_hunter_2026", kind = "title", title = "Нічний мисливець", note = "Постійний титул Halloween 2026" },
	midnight_keeper_2026 = { id = "midnight_keeper_2026", kind = "title", title = "Сторож опівночі", note = "Постійний титул за ритуал" },
	rift_breaker_2026 = { id = "rift_breaker_2026", kind = "title", title = "Руйнівник Розлому", note = "Постійний титул за майстерний удар у Розломі" },
	halloween_night_2026 = { id = "halloween_night_2026", kind = "frame", title = "Гарбузова ніч", note = "Постійна рамка профілю" },
	aurora_conductor_2026 = { id = "aurora_conductor_2026", kind = "title", title = "Провідник сяйва", note = "Постійний титул за майстерний маршрут крізь заметіль" },
	icewire_survivor_2026 = { id = "icewire_survivor_2026", kind = "title", title = "Той, хто пережив заметіль", note = "Постійний титул за сезонний прогрес" },
	aurora_frame_2026 = { id = "aurora_frame_2026", kind = "frame", title = "Aurora", note = "Постійна рамка профілю" },
	signal_pathfinder_2026 = { id = "signal_pathfinder_2026", kind = "title", title = "Провідник Сигналу", note = "Постійний титул за 4 вузли кампанії" },
	signal_resonance_2026 = { id = "signal_resonance_2026", kind = "frame", title = "Резонанс", note = "Постійна рамка за завершення маршруту" },
	vip_title = { id = "vip_title", kind = "title", title = "VIP", note = "Титул власника VIP" },
	vip_frame = { id = "vip_frame", kind = "frame", title = "VIP Gold", note = "Золота рамка власника VIP" },
	supporter_title = { id = "supporter_title", kind = "title", title = "Меценат ПОТУЖНО", note = "Дякуємо за підтримку гри" },
	community_title = { id = "community_title", kind = "title", title = "Своя людина", note = "Учасник групи гри" },
}

Events.FRAME_COLORS = {
	halloween_night_2026 = Color3.fromHex("#f97316"),
	aurora_frame_2026 = Color3.fromHex("#67e8f9"),
	signal_resonance_2026 = Color3.fromHex("#a78bfa"),
	vip_frame = Color3.fromHex("#f6c64a"),
}

-- Signal campaign ------------------------------------------------------------------------

export type SignalInput = { rounds: number, cases: number, inventory: number, achievements: number, showcase: number, level: number, collections: number }

Events.SIGNAL_NODES = {
	{ id = "first-signal", title = "Перший імпульс", note = "Зіграй раунд або відкрий кейс", done = function(s: SignalInput)
		return s.rounds + s.cases >= 1
	end },
	{ id = "three-drops", title = "Своя колекція", note = "Май 3 предмети в інвентарі", done = function(s: SignalInput)
		return s.inventory >= 3
	end },
	{ id = "tempo", title = "Тримай темп", note = "Зіграй 10 раундів", done = function(s: SignalInput)
		return s.rounds >= 10
	end },
	{ id = "marks", title = "Знак майстерності", note = "Відкрий 3 досягнення", done = function(s: SignalInput)
		return s.achievements >= 3
	end },
	{ id = "showcase", title = "Вітрина", note = "Обери 3 предмети для показу", done = function(s: SignalInput)
		return s.showcase >= 3
	end },
	{ id = "rise", title = "Високий сигнал", note = "Досягни LVL 5 або заверши колекцію", done = function(s: SignalInput)
		return s.level >= 5 or s.collections >= 1
	end },
}

Events.SIGNAL_REWARDS = {
	{ step = 2, title = "Відбиток Сигналу", note = "Знак у твоєму профілі" },
	{ step = 4, title = "Провідник Сигналу", note = "Титул для профілю", cosmetic = "signal_pathfinder_2026" },
	{ step = 6, title = "Резонанс", note = "Рамка профілю", cosmetic = "signal_resonance_2026" },
}

function Events.signalCompleted(input: SignalInput): number
	local count = 0
	for _, node in Events.SIGNAL_NODES do
		if node.done(input) then
			count += 1
		end
	end
	return count
end

Events.SHOWCASE_SIZE = 3

return Events
