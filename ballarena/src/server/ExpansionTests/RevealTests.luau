local T = {}
local Shared = game.ReplicatedStorage.BallArena
local Economy = require(Shared.Economy)
local Layout = require(Shared.DispenserRevealLayout)
local Settings = require(Shared.DispenserRevealConfig)
local Balls = require(Shared.Config.Balls)
local Service = require(script.Parent.Parent.DispenserService)
local function eq(a, b)
	assert(a == b, tostring(a) .. " != " .. tostring(b))
end
function T.Run()
	local result = {}
	local function test(name, fn)
		local ok, err = pcall(fn)
		table.insert(result, { name = name, passed = ok, error = if ok then nil else tostring(err) })
	end
	test("Exact centring for all pool rewards and responsive widths", function()
		for _, id in Economy.GetPool(Balls) do
			local cards = Layout.Build(id, Balls, Economy, Random.new(17), Settings)
			eq(cards[Settings.WinnerIndex], id)
			for _, width in { 260, 350, 600, 954 } do
				local cw = Layout.CardWidth(width, Settings)
				eq(cw % 2, 0)
				local x = Layout.Offset(Settings.WinnerIndex, cw, Settings.Gap, width)
				assert(
					math.abs(x + (Settings.WinnerIndex - 1) * (cw + Settings.Gap) + cw / 2 - width / 2) < 1e-8
				)
			end
		end
	end)
	test("Strip contains only the actual pool; neighbours use existing weighted odds", function()
		local pool = Economy.GetPool(Balls)
		local odds = Economy.GetOdds(Balls)
		local counts = {}
		local rng = Random.new(991)
		for n = 1, 2000 do
			local cards = Layout.Build(pool[1], Balls, Economy, rng, Settings)
			for _, id in cards do
				assert(table.find(pool, id))
				assert(table.find(pool, id))
			end
			local id = cards[Settings.WinnerIndex - 1]
			counts[id] = (counts[id] or 0) + 1
			if n % 100 == 0 then
				task.wait()
			end
		end
		for id, p in odds do
			assert(math.abs((counts[id] or 0) / 2000 - p) < 0.04, id .. " filler odds diverged")
		end
	end)
	test("Deceleration is monotonic and finishes exactly", function()
		local previous = 0
		local lastDelta = math.huge
		for i = 1, 100 do
			local v = Layout.Ease(i / 100, Settings.EasePower)
			local delta = v - previous
			assert(delta >= 0 and delta <= lastDelta + 1e-8)
			previous = v
			lastDelta = delta
		end
		eq(previous, 1)
		eq(Layout.Ease(0, Settings.EasePower), 0)
	end)
	test("Duplicate and obsolete request numbers never reroll", function()
		local rolls = 0
		local s = Service.new({
			canDispense = function()
				return true
			end,
			roll = function()
				rolls += 1
				return "Default"
			end,
			count = function()
				return rolls
			end,
			saved = function()
				return true
			end,
		})
		local p = {}
		local id, r = s:Request(p, 1)
		eq(id, "Default")
		eq(r.count, 1)
		local again, receipt = s:Request(p, 1)
		eq(again, id)
		eq(receipt, r)
		eq(rolls, 1)
		s:Request(p, 2)
		eq(rolls, 2)
		eq(s:Request(p, 1), nil)
		eq(rolls, 2)
	end)
	test("Overlapping and invalid requests cannot double grant", function()
		local rolls = 0
		local finished = false
		local s = Service.new({
			canDispense = function()
				return true
			end,
			roll = function()
				task.wait(0.05)
				rolls += 1
				return "Default"
			end,
			count = function()
				return rolls
			end,
			saved = function()
				return true
			end,
		})
		local p = {}
		task.spawn(function()
			s:Request(p, 1)
			finished = true
		end)
		task.wait(0.01)
		eq(s:Request(p, 1), nil)
		eq(s:Request(p, 2), nil)
		while not finished do
			task.wait()
		end
		eq(rolls, 1)
		eq(s:Request(p, 999), nil)
		eq(s:Request(p, 0 / 0), nil)
		eq(s:Request(p, "2"), nil)
		eq(rolls, 1)
	end)
	test("Eligibility and failed rolls return no false reward; replay failure is inert", function()
		local calls = 0
		local allowed = false
		local s = Service.new({
			canDispense = function()
				return allowed, "Finish your match first."
			end,
			roll = function()
				calls += 1
				return nil, "Data unavailable."
			end,
			count = function()
				return 0
			end,
			saved = function()
				return false
			end,
		})
		local p = {}
		local id, message = s:Request(p, 1)
		eq(id, nil)
		eq(calls, 0)
		allowed = true
		id, message = s:Request(p, 2)
		eq(id, nil)
		eq(message, "Data unavailable.")
		eq(calls, 1)
		s:Request(p, 2)
		eq(calls, 1)
	end)
	test("Disconnect cleanup does not repeat a committed in-flight grant", function()
		local calls = 0
		local done = false
		local s = Service.new({
			canDispense = function()
				return true
			end,
			roll = function()
				calls += 1
				task.wait(0.04)
				return "Default"
			end,
			count = function()
				return calls
			end,
			saved = function()
				return true
			end,
		})
		local p = {}
		task.spawn(function()
			s:Request(p, 1)
			done = true
		end)
		task.wait(0.01)
		s:Forget(p)
		while not done do
			task.wait()
		end
		eq(calls, 1)
		eq(s.players[p], nil)
	end)
	return result
end
return T
