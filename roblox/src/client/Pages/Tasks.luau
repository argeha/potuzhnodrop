--!strict
-- Progression hub: daily and weekly tasks, Power Run, the 7-day calendar,
-- the season pass, achievements and collections. Everything shown here
-- comes from Progress.public() on the server and ProgressDefs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Defs = require(Shared.ProgressDefs)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)

local new = UI.new
local colors = UI.colors

local TABS = {
	{ id = "tasks", label = "Завдання" },
	{ id = "pass", label = "Перепустка" },
	{ id = "achievements", label = "Досягнення" },
	{ id = "collections", label = "Колекції" },
}

return function(frame: Frame, context: any)
	local tab = "tasks"
	local render: () -> ()

	local root = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = frame }, { UI.padding(16, 20) })
	local hero = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -8, 0, 104),
		Parent = root,
	}, { UI.corner(18), UI.stroke(colors.border), UI.padding(18, 24) })
	UI.eyebrow("Щодня + щотижня", colors.amber, { Size = UDim2.new(0.6, 0, 0, 12), Parent = hero })
	UI.label("ЗАВДАННЯ Й ЦІЛІ", 52, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(0.6, 0, 0, 54), Parent = hero })
	UI.label(`Щодня {Defs.DAILY_TASK_COUNT} завдань, щотижня {Defs.WEEKLY_TASK_COUNT} місії. Power Run, пропуск і {#Defs.ACHIEVEMENTS} досягнення.`, 12, colors.muted, UI.font, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0.4, 0, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Parent = hero,
	})
	local tabRow = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 118), Size = UDim2.new(1, 0, 0, 38), Parent = root }, { UI.list(Enum.FillDirection.Horizontal, 8) })
	local scroll = UI.scroll({ Position = UDim2.fromOffset(0, 168), Size = UDim2.new(1, 0, 1, -168), Parent = root })
	UI.list(Enum.FillDirection.Vertical, 16).Parent = scroll

	local function call(action: string, payload: any?)
		local result = State.call(action, payload)
		if result.ok then
			if result.message then
				context.toast(result.message, "success")
			end
		else
			context.toast(result.error or "Не вдалося.", "error")
		end
	end

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function section(title: string, subtitle: string?): Frame
		local panel = new("Frame", {
			BackgroundColor3 = colors.panel,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = nextOrder(),
			Parent = scroll,
		}, { UI.corner(18), UI.stroke(colors.border), UI.padding(20, 22), UI.list(Enum.FillDirection.Vertical, 10) })
		local eyebrow, heading = string.match(title, "^(.-) · (.+)$")
		if eyebrow then
			UI.eyebrow(eyebrow, colors.muted, { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 12), Parent = panel })
		end
		UI.label(heading or title, 20, colors.text, UI.fontBold, { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 26), Parent = panel })
		if subtitle then
			UI.label(subtitle, 12, colors.muted, UI.font, {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Parent = panel,
			})
		end
		return panel
	end

	local function taskGrid(parent: Instance): Frame
		return new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 10,
			Parent = parent,
		}, {
			new("UIGridLayout", {
				CellSize = UDim2.new(1 / 3, -8, 0, 66),
				CellPadding = UDim2.fromOffset(12, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
	end

	local function summary(parent: Instance, done: number, total: number, note: string)
		new("Frame", {
			BackgroundColor3 = Color3.fromHex("#1d1a12"),
			Size = UDim2.new(1, 0, 0, 40),
			LayoutOrder = 40,
			Parent = parent,
		}, {
			UI.corner(10),
			UI.stroke(colors.amber, 1, 0.7),
			UI.padding(0, 14),
			UI.label(`☰  Виконано {done} / {total}`, 12, colors.goldSoft, UI.fontBold, { Size = UDim2.fromScale(0.5, 1) }),
			UI.label(note, 11, colors.muted, UI.font, {
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromScale(0.5, 1),
				TextXAlignment = Enum.TextXAlignment.Right,
			}),
		})
	end

	local function progressRow(parent: Instance, index: number, title: string, value: number, goal: number, money: boolean, rewardText: string, claimed: boolean, onClaim: () -> ())
		local done = value >= goal
		local row = new("Frame", {
			BackgroundColor3 = colors.panel2,
			LayoutOrder = index,
			Parent = parent,
		}, { UI.corner(12), UI.stroke(if claimed then colors.green elseif done then colors.amber else colors.border, 1, if claimed or done then 0.4 else 0), UI.padding(10, 12) })
		UI.label(title, 12, colors.text, UI.fontBold, { Size = UDim2.new(1, -110, 0, 16), Parent = row })
		local track = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#1a2433"),
			Position = UDim2.fromOffset(0, 30),
			Size = UDim2.new(1, 0, 0, 4),
			Parent = row,
		}, { UI.corner(2) })
		new("Frame", {
			BackgroundColor3 = if claimed then colors.green else colors.amber,
			Size = UDim2.fromScale(math.clamp(value / goal, 0, 1), 1),
			Parent = track,
		}, { UI.corner(2) })
		local shown = math.min(value, goal)
		UI.label(if money then `{Economy.formatPc(shown)} / {Economy.formatPc(goal)}` else `{math.floor(shown)} / {goal}`, 10, colors.muted, UI.fontBold, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 36),
			Size = UDim2.fromOffset(160, 12),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		})
		if claimed then
			UI.label("✓ Готово", 11, colors.green, UI.fontBlack, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(100, 16),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = row,
			})
		elseif done then
			UI.button(`Забрати {rewardText}`, colors.amber, onClaim, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, -4),
				Size = UDim2.fromOffset(104, 24),
				TextSize = 10,
				Parent = row,
			})
		else
			UI.label(rewardText, 11, colors.amber, UI.fontBlack, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(100, 16),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = row,
			})
		end
	end

	local function dayCards(parent: Instance, labels: { string }, doneCount: number, current: number?)
		local row = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 64),
			LayoutOrder = 5,
			Parent = parent,
		}, { UI.list(Enum.FillDirection.Horizontal, 6) })
		for day, text in labels do
			local done = day <= doneCount
			local isCurrent = day == current
			new("Frame", {
				BackgroundColor3 = if done then colors.green:Lerp(colors.panel2, 0.7) elseif isCurrent then colors.amber:Lerp(colors.panel2, 0.6) else colors.panel2,
				Size = UDim2.new(1 / #labels, -6, 1, 0),
				LayoutOrder = day,
			}, {
				UI.corner(10),
				UI.stroke(if isCurrent then colors.amber else colors.border),
				UI.label(`ДЕНЬ {day}`, 10, colors.muted, UI.fontBlack, { Position = UDim2.fromOffset(0, 8), TextXAlignment = Enum.TextXAlignment.Center }),
				UI.label(if done then "✓" else text, 13, colors.text, UI.fontBlack, {
					Position = UDim2.fromOffset(0, 28),
					TextXAlignment = Enum.TextXAlignment.Center,
				}),
			}).Parent = row
		end
	end

	-- Tabs ---------------------------------------------------------------------

	local function renderTasks(progress: any)
		local profile = State.profile :: State.Profile

		-- Calendar.
		local calendar = progress.calendar
		local claimedToday = calendar.lastDay == progress.today
		local continuing = calendar.lastDay == progress.yesterday
		local cycleDay = if claimedToday then (math.max(1, calendar.current) - 1) % 7 + 1
			elseif continuing then calendar.current % 7 + 1
			else 1
		local calendarPanel = section("Щоденний календар · 7 днів повернення", `Серія: {calendar.current} дн. · найкраща {calendar.best}. Пропустив день — серія починається знову; на 7-й день чекає колекційний скін.`)
		local labels = {}
		for day, amount in Defs.CALENDAR_REWARDS do
			labels[day] = if day == 7 then `+{amount} + скін` else `+{amount}`
		end
		dayCards(calendarPanel, labels, if claimedToday then cycleDay else cycleDay - 1, if claimedToday then nil else cycleDay)
		UI.button(if claimedToday then "Наступна нагорода завтра" else `Забрати день {cycleDay}`, if claimedToday then colors.panel2 else colors.amber, function()
			if not claimedToday then
				call("calendarClaim")
			end
		end, { Size = UDim2.fromOffset(240, 38), TextSize = 13, LayoutOrder = 6, Parent = calendarPanel })

		-- Power Run.
		local run = progress.powerRun
		local runClaimed = run.lastClaimDate == progress.today
		local runNext = if runClaimed then math.max(1, run.streak)
			elseif run.lastClaimDate == progress.yesterday and run.streak < #Defs.POWER_RUN then run.streak + 1
			else 1
		local runDone = if runClaimed then run.streak elseif runNext == 1 then 0 else run.streak
		local runPanel = section("Повернення в гру · POWER RUN", "Забирай одну нагороду щодня. Пропустиш день — серія починається знову. Квиток на 7-й день.")
		local runLabels = {}
		for day, reward in Defs.POWER_RUN do
			runLabels[day] = `+{reward.credits}{if reward.tickets then " 🎟" else ""}`
		end
		dayCards(runPanel, runLabels, runDone, if runClaimed then nil else runNext)
		UI.button(if runClaimed then "Уже забрано сьогодні" else "Забрати Power Run", if runClaimed then colors.panel2 else colors.cyan, function()
			if not runClaimed then
				call("powerRunClaim")
			end
		end, { Size = UDim2.fromOffset(240, 38), TextSize = 13, LayoutOrder = 6, Parent = runPanel })

		-- Daily tasks.
		local daily = progress.daily
		local dailyPanel = section(
			if daily.taskTier == "starter" then "Стартові · Перші кроки" else "Щоденні · Завдання",
			`Оновлюються щодня (UTC). Кожне дає PC і +{Defs.XP_DAILY_TASK} XP.`
		)
		local dailyGrid = taskGrid(dailyPanel)
		local dailyDone = 0
		for index, id in progress.dailyTaskIds do
			local entry = Defs.taskById[id]
			if entry and table.find(daily.claimed, id) then
				dailyDone += 1
			end
			if entry then
				progressRow(dailyGrid, index, entry.title, daily[entry.field] or 0, entry.goal, entry.money == true,
					`+{Economy.formatPc(Defs.taskReward(entry))}`, table.find(daily.claimed, id) ~= nil, function()
						call("taskClaim", { id = id })
					end)
			end
		end

		summary(dailyPanel, dailyDone, #progress.dailyTaskIds, "Скидання щодня о 00:00 UTC")

		-- Weekly tasks.
		local weekly = progress.weekly
		local weeklyPanel = section("Щотижневі · Місії тижня", `Скидання в понеділок · через {progress.daysToMonday} д. Кожна дає PC і +{Defs.XP_WEEKLY_TASK} XP.`)
		local weeklyGrid = taskGrid(weeklyPanel)
		local weeklyDone = 0
		for index, id in progress.weeklyTaskIds do
			local entry = Defs.taskById[id]
			if entry and table.find(weekly.claimed, id) then
				weeklyDone += 1
			end
			if entry then
				progressRow(weeklyGrid, index, entry.title, weekly[entry.field] or 0, entry.goal, entry.money == true,
					`+{Economy.formatPc(Defs.taskReward(entry))}`, table.find(weekly.claimed, id) ~= nil, function()
						call("weeklyClaim", { id = id })
					end)
			end
		end

		summary(weeklyPanel, weeklyDone, #progress.weeklyTaskIds, "Скидання в понеділок")

		-- Level reward and prestige.
		local level = profile.level
		local levelPanel = section("Прогрес · Рівень і престиж", `LVL {level} · престиж P{progress.prestige} (+{progress.prestige * 10}% XP)`)
		local canLevel = level >= 2 and progress.levelClaim < level
		UI.button(if canLevel then `Забрати +{Economy.formatPc(Defs.LEVEL_COIN_REWARD)} за LVL {level}` else "Бонус за рівень уже отримано",
			if canLevel then colors.amber else colors.panel2, function()
				if canLevel then
					call("levelReward")
				end
			end, { Size = UDim2.fromOffset(320, 38), TextSize = 13, LayoutOrder = 5, Parent = levelPanel })
		local canPrestige = level >= Defs.PRESTIGE_LEVEL
		local armed = false
		local prestigeButton: TextButton
		prestigeButton = UI.button(if canPrestige then "Престиж: скинути XP за +10% XP назавжди" else `Престиж відкривається на LVL {Defs.PRESTIGE_LEVEL}`,
			if canPrestige then colors.violet else colors.panel2, function()
				if not canPrestige then
					return
				end
				if not armed then
					armed = true
					prestigeButton.Text = "Точно скинути рівень? Натисни ще раз"
					return
				end
				call("prestige")
			end, { Size = UDim2.fromOffset(380, 38), TextSize = 13, LayoutOrder = 6, Parent = levelPanel })
	end

	local function renderPass(progress: any)
		local pass = progress.pass
		local unlocked = Defs.passUnlocked(pass.xp)
		local inTier = if pass.xp >= Defs.PASS.tiers * Defs.PASS.tierXp then Defs.PASS.tierXp else pass.xp % Defs.PASS.tierXp
		local panel = section(`{Defs.PASS.name} · {Defs.PASS.title}`,
			`Рівень {math.min(Defs.PASS.tiers, unlocked + 1)} / {Defs.PASS.tiers} · {pass.xp} XP · {inTier} / {Defs.PASS.tierXp} XP до наступного. Кожен ігровий XP іде в пропуск. Квитків: {progress.tickets}.`)
		UI.button(if pass.premium then "POTUZHNO PASS АКТИВНИЙ" else `Відкрити POTUZHNO PASS за {Economy.formatPc(Defs.PASS.price)}`,
			if pass.premium then colors.panel2 else colors.amber, function()
				if not pass.premium then
					call("passBuy")
				end
			end, { Size = UDim2.fromOffset(360, 38), TextSize = 13, LayoutOrder = 5, Parent = panel })
		UI.label("Без реальних оплат: пропуск купується лише за ігрові PC.", 11, colors.muted, UI.font, { LayoutOrder = 6, Parent = panel })

		local grid = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 7,
			Parent = panel,
		}, { UI.grid(Vector2.new(150, 116), 8) })

		local function rewardText(reward: Defs.PassReward): string
			if reward.kind == "skin" then
				return reward.skin :: string
			elseif reward.kind == "ticket" then
				return "Потужний квиток"
			end
			return `+{Economy.formatPc(reward.amount)}`
		end

		for _, entry in Defs.PASS_REWARDS do
			for laneIndex, lane in { "free", "premium" } do
				local reward = entry[lane]
				local claimedList = if lane == "free" then pass.claimedFree else pass.claimedPremium
				local claimed = table.find(claimedList, entry.tier) ~= nil
				local locked = lane == "premium" and not pass.premium
				local ready = entry.tier <= unlocked and not claimed and not locked
				local cell = new("TextButton", {
					Text = "",
					AutoButtonColor = ready,
					BackgroundColor3 = if claimed then colors.green:Lerp(colors.panel2, 0.75) elseif ready then colors.amber:Lerp(colors.panel2, 0.6) else colors.panel2,
					LayoutOrder = entry.tier * 2 + laneIndex,
					Parent = grid,
				}, {
					UI.corner(10),
					UI.stroke(if lane == "premium" then colors.violet else colors.border, 1, 0.4),
					UI.padding(8),
					UI.label(`{lane == "premium" and "PASS" or "FREE"} · LVL {entry.tier}`, 10, if lane == "premium" then colors.violet else colors.muted, UI.fontBlack),
					UI.label(rewardText(reward), 13, colors.text, UI.fontBold, {
						Position = UDim2.fromOffset(0, 18),
						Size = UDim2.new(1, 0, 0, 44),
						TextWrapped = true,
						TextYAlignment = Enum.TextYAlignment.Top,
					}),
					UI.label(if claimed then "✓ отримано" elseif locked then "🔒 преміум" elseif ready then "Забрати" else `LVL {entry.tier}`, 11,
						if ready then colors.amber else colors.muted, UI.fontBlack, { Position = UDim2.fromOffset(0, 74) }),
				})
				cell.Activated:Connect(function()
					if ready then
						call("passClaim", { lane = lane, tier = entry.tier })
					elseif locked then
						context.toast(`Відкрий Potuzhno Pass за {Economy.formatPc(Defs.PASS.price)}.`, "info")
					end
				end)
			end
		end
	end

	local function renderAchievements(progress: any)
		local unlocked = 0
		for _ in progress.achievements do
			unlocked += 1
		end
		local panel = section(`Цілі · Досягнення  {unlocked} / {#Defs.ACHIEVEMENTS}`, `Нараховуються автоматично: PC і +{Defs.XP_ACHIEVEMENT} XP.`)
		local grid = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 5,
			Parent = panel,
		}, { UI.grid(Vector2.new(240, 78), 8) })
		for index, achievement in Defs.ACHIEVEMENTS do
			local done = progress.achievements[achievement.id] ~= nil
			new("Frame", {
				BackgroundColor3 = if done then colors.green:Lerp(colors.panel2, 0.8) else colors.panel2,
				LayoutOrder = index,
				Parent = grid,
			}, {
				UI.corner(10),
				UI.stroke(if done then colors.green else colors.border, 1, 0.4),
				UI.padding(8, 10),
				UI.label((if done then "🏆 " else "🔒 ") .. achievement.title, 13, if done then colors.text else colors.muted, UI.fontBlack),
				UI.label(achievement.description, 11, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 20) }),
				UI.label(`+{Economy.formatPc(Defs.economyReward(achievement.reward))}`, 12, colors.amber, UI.fontBold, { Position = UDim2.fromOffset(0, 40) }),
			})
		end
	end

	local function renderCollections(progress: any)
		local profile = State.profile :: State.Profile
		local owned = {}
		for _, item in profile.inventory do
			local skin = Catalog.byId[item.skin]
			if skin then
				owned[skin.name] = true
			end
		end
		for _, collection in Defs.COLLECTIONS do
			local count = 0
			for _, name in collection.items do
				if owned[name] then
					count += 1
				end
			end
			local claimed = progress.collections[collection.id] == true
			local panel = section(`Зібрані предмети · {collection.title}  {count} / {#collection.items}`, collection.description)
			local row = new("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 120),
				LayoutOrder = 5,
				Parent = panel,
			}, { UI.list(Enum.FillDirection.Horizontal, 8) })
			for index, name in collection.items do
				local skin = Defs.skinByName(name)
				if skin then
					local card = UI.itemCard({ skin = skin, footer = if owned[name] then "✓ Є" else "🔒 Не знайдено", size = UDim2.new(0.2, -8, 1, 0) })
					card.LayoutOrder = index
					if not owned[name] then
						card.BackgroundTransparency = 0.5
					end
					card.Parent = row
				end
			end
			if claimed then
				UI.label("✓ Нагороду отримано", 13, colors.green, UI.fontBlack, { LayoutOrder = 6, Parent = panel })
			elseif count >= #collection.items then
				UI.button("Забрати таємничу нагороду", colors.violet, function()
					call("collectionClaim", { id = collection.id })
				end, { Size = UDim2.fromOffset(280, 38), TextSize = 13, LayoutOrder = 6, Parent = panel })
			else
				UI.label("Нагорода: ??? (приховано, поки не збереш усі 5)", 12, colors.violet, UI.fontBold, { LayoutOrder = 6, Parent = panel })
			end
		end
	end

	render = function()
		if not frame.Visible or not State.profile then
			return
		end
		local progress = State.profile.progress
		if not progress then
			return
		end
		UI.clear(tabRow)
		for index, entry in TABS do
			local pill = UI.pill(entry.label, nil, entry.id == tab, function()
				tab = entry.id
				render()
			end)
			pill.LayoutOrder = index
			pill.Parent = tabRow
		end
		UI.clear(scroll)
		order = 0
		if tab == "tasks" then
			renderTasks(progress)
		elseif tab == "pass" then
			renderPass(progress)
		elseif tab == "achievements" then
			renderAchievements(progress)
		else
			renderCollections(progress)
		end
	end

	State.changed:Connect(render)
	return render
end
