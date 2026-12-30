--!strict
-- Priority action router specs: LIFO, priority, context stack, TextBox &
-- gameProcessed gating, lazy InputBegan connect/disconnect, error isolation,
-- and clean teardown.
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Gate = require("../Harness/Gate")
local Loader = require("../Harness/Loader")
local MockInput = require("../Harness/MockInput")

local Enum = roblox.Enum

local warnings: { string } = {}
local Premere = Loader.new({
	task = task,
	warn = function(...: any)
		local parts = {}
		for i = 1, select("#", ...) do
			parts[i] = tostring(select(i, ...))
		end
		table.insert(warnings, table.concat(parts, " "))
	end,
}):require("src/init.luau")

-- 1. Lazy InputBegan connect / auto-disconnect lifecycle
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })

	assert(input.InputBegan:Count() == 0, "must not connect before first Bind")
	assert(input.InputBegan.TotalConnects == 0, "zero connects initially")
	assert(router:BindingCount() == 0, "binding count 0")

	local fired = 0
	local b1 = router:Bind("Ctrl+S", function()
		fired += 1
	end)
	assert(input.InputBegan:Count() == 1, "connects lazily on first Bind")
	assert(input.InputBegan.TotalConnects == 1, "one connect")
	assert(router:BindingCount() == 1, "binding count 1")

	local b2 = router:Bind("Ctrl+Z", function() end)
	assert(input.InputBegan:Count() == 1, "reuses single InputBegan connection")
	assert(input.InputBegan.TotalConnects == 1, "still one connect")
	assert(router:BindingCount() == 2, "binding count 2")

	input:SetKeyDown(Enum.KeyCode.LeftControl, true)
	input:PressKey(Enum.KeyCode.S)
	assert(fired == 1, "Ctrl+S fired")

	b1:Destroy()
	b1:Destroy() -- idempotent
	assert(not b1:IsEnabled(), "destroyed binding IsEnabled is false")
	assert(input.InputBegan:Count() == 1, "stays connected while b2 remains")
	assert(router:BindingCount() == 1, "binding count 1")

	b2:Destroy()
	assert(input.InputBegan:Count() == 0, "auto-disconnects when last binding is removed")
	assert(input.InputBegan.TotalDisconnects == 1, "one disconnect")
	assert(router:BindingCount() == 0, "binding count 0")

	-- Re-binding reconnects cleanly
	local b3 = router:Bind("Ctrl+S", function()
		fired += 10
	end)
	assert(input.InputBegan:Count() == 1, "reconnects on new Bind")
	assert(input.InputBegan.TotalConnects == 2, "two total connects")
	input:PressKey(Enum.KeyCode.S)
	assert(fired == 11, "reconnected binding fired")

	router:Destroy()
	router:Destroy() -- idempotent
	assert(router:IsDestroyed(), "router reports destroyed")
	assert(input.InputBegan:Count() == 0, "Destroy disconnects InputBegan")
	assert(not b3:IsEnabled(), "router Destroy disables all bindings")
	b3:Destroy() -- safe after router Destroy
end

-- 2. Priority wins over registration order; equal priority uses LIFO
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local log: { string } = {}

	local bFirst = router:Bind("K", function() table.insert(log, "first") end)
	local bSecond = router:Bind("K", function() table.insert(log, "second") end)
	local bLow = router:Bind("K", function() table.insert(log, "low") end, { priority = -5 })
	local bHigh = router:Bind("K", function() table.insert(log, "high") end, { priority = 10 })

	input:PressKey(Enum.KeyCode.K)
	Gate.expectLog(log, "high", "highest priority wins")

	bHigh:SetEnabled(false)
	assert(not bHigh:IsEnabled(), "SetEnabled(false)")
	input:PressKey(Enum.KeyCode.K)
	Gate.expectLog(log, "second", "equal priority falls back to most-recently bound (LIFO)")

	bSecond:Destroy()
	input:PressKey(Enum.KeyCode.K)
	Gate.expectLog(log, "first", "after LIFO winner destroyed, earlier equal-priority runs")

	bFirst:SetEnabled(false)
	input:PressKey(Enum.KeyCode.K)
	Gate.expectLog(log, "low", "falls back to negative priority when higher ones disabled")

	bHigh:SetEnabled(true)
	input:PressKey(Enum.KeyCode.K)
	Gate.expectLog(log, "high", "re-enabled high priority wins again")

	bLow:Destroy()
	router:Destroy()
end

-- 3. Context stack (PushContext, PopContext top & named, HasContext, GetContext)
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local log: { string } = {}

	router:Bind("Esc", function() table.insert(log, "global") end, { priority = 0 })
	router:Bind("Esc", function() table.insert(log, "inventory") end, { context = "inventory", priority = 5 })
	router:Bind("Esc", function() table.insert(log, "modal") end, { context = "modal", priority = 10 })

	assert(not router:HasContext("inventory"), "no inventory context initially")
	assert(router:GetContext() == nil, "no top context initially")

	input:PressKey(Enum.KeyCode.Escape)
	Gate.expectLog(log, "global", "only global matches when no context active")

	router:PushContext("inventory")
	assert(router:HasContext("inventory") and router:GetContext() == "inventory", "inventory active")
	input:PressKey(Enum.KeyCode.Escape)
	Gate.expectLog(log, "inventory", "inventory context wins")

	router:PushContext("modal")
	assert(router:HasContext("modal") and router:HasContext("inventory"), "both contexts active")
	assert(router:GetContext() == "modal", "modal is top")
	input:PressKey(Enum.KeyCode.Escape)
	Gate.expectLog(log, "modal", "modal context wins")

	-- Duplicate push requires matching pops
	router:PushContext("modal")
	assert(router:PopContext() == "modal", "pop top duplicate modal")
	assert(router:HasContext("modal"), "still has one modal on stack")

	-- Named out-of-order pop removes inventory while modal remains
	assert(router:PopContext("inventory") == "inventory", "named pop removes inventory")
	assert(not router:HasContext("inventory"), "inventory removed")
	assert(router:HasContext("modal"), "modal still active")
	assert(router:PopContext("nonexistent") == nil, "popping absent context returns nil")

	assert(router:PopContext() == "modal", "pop remaining modal")
	assert(not router:HasContext("modal"), "modal cleared")
	assert(router:PopContext() == nil, "pop on empty stack returns nil")

	input:PressKey(Enum.KeyCode.Escape)
	Gate.expectLog(log, "global", "back to global after popping all contexts")

	router:Destroy()
end

-- 4. Dynamic `enabled` predicate, TextBox gating, and gameProcessed gating
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local log: { string } = {}

	local allowDynamic = false
	router:Bind("Enter", function() table.insert(log, "dynamic") end, {
		priority = 10,
		enabled = function()
			return allowDynamic
		end,
	})
	router:Bind("Enter", function() table.insert(log, "fallback") end, { priority = 0 })

	input:PressKey(Enum.KeyCode.Return)
	Gate.expectLog(log, "fallback", "false enabled predicate skips to fallback")

	allowDynamic = true
	input:PressKey(Enum.KeyCode.Return)
	Gate.expectLog(log, "dynamic", "true enabled predicate wins")

	-- TextBox gating
	local fakeTextBox = { Name = "ChatBox" }
	input:SetFocusedTextBox(fakeTextBox)
	input:PressKey(Enum.KeyCode.Return)
	Gate.expectLog(log, "", "ignored while TextBox focused by default")

	router:Bind("Enter", function() table.insert(log, "textbox-ok") end, {
		allowInTextBox = true,
	})
	input:PressKey(Enum.KeyCode.Return)
	Gate.expectLog(log, "textbox-ok", "allowInTextBox fires while TextBox focused")
	input:SetFocusedTextBox(nil)

	-- gameProcessed gating
	input:PressKey(Enum.KeyCode.Return, true)
	Gate.expectLog(log, "", "ignored when gameProcessed is true by default")

	router:Bind("Enter", function() table.insert(log, "processed-ok") end, {
		allowProcessed = true,
	})
	input:PressKey(Enum.KeyCode.Return, true)
	Gate.expectLog(log, "processed-ok", "allowProcessed fires when gameProcessed is true")

	-- Non-keyboard events are ignored by Router
	input:PressMouse(Enum.UserInputType.MouseButton1, 10, 20, false)
	Gate.expectLog(log, "", "mouse events ignored by Router")

	router:Destroy()
end

-- 5. Modifier exact matching via Right/Left modifier keys
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local log: { string } = {}

	router:Bind("Ctrl+Shift+Alt+Z", function() table.insert(log, "csa-z") end)
	router:Bind("Ctrl+Z", function() table.insert(log, "c-z") end)

	input:SetKeyDown(Enum.KeyCode.RightControl, true)
	input:PressKey(Enum.KeyCode.Z)
	Gate.expectLog(log, "c-z", "RightControl satisfies Ctrl")

	input:SetKeyDown(Enum.KeyCode.RightShift, true)
	input:SetKeyDown(Enum.KeyCode.RightAlt, true)
	input:PressKey(Enum.KeyCode.Z)
	Gate.expectLog(log, "csa-z", "RightShift + RightAlt + RightControl matches Ctrl+Shift+Alt")

	input:ClearKeys()
	router:Destroy()
end

-- 5b. A modifier key bound by itself, and predicates that change the bucket
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local log: { any } = {}
	router:Bind("LeftShift", function()
		table.insert(log, "sprint")
	end)
	router:Bind("Ctrl+LeftShift", function()
		table.insert(log, "ctrl-sprint")
	end)

	-- Roblox reports the key as down by the time InputBegan fires.
	input:SetKeyDown(Enum.KeyCode.LeftShift, true)
	input:PressKey(Enum.KeyCode.LeftShift)
	Gate.expectLog(log, "sprint", "LeftShift alone")
	input:SetKeyDown(Enum.KeyCode.LeftControl, true)
	input:PressKey(Enum.KeyCode.LeftShift)
	Gate.expectLog(log, "ctrl-sprint", "Ctrl held, then LeftShift")
	input:ClearKeys()

	local low = 0
	router:Bind("K", function()
		low += 1
	end, { priority = 1 })
	local high: any
	router:Bind("K", function() end, {
		priority = 2,
		enabled = function()
			high:Destroy()
			return false
		end,
	})
	high = router:Bind("K", function() end, {
		priority = 3,
		enabled = function()
			return false
		end,
	})
	assert(router:Dispatch(Enum.KeyCode.K), "a binding after the shifted one still wins")
	assert(low == 1, "low-priority binding ran")
	router:Destroy()
end

-- 6. Error isolation via xpcall + warn (in callback and in enabled predicate)
do
	table.clear(warnings)
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local log: { string } = {}

	router:Bind("F1", function()
		error("boom in callback")
	end, { priority = 10 })

	-- Throwing predicate must warn and fall through to next binding!
	router:Bind("F2", function()
		table.insert(log, "never")
	end, {
		priority = 10,
		enabled = function()
			error("boom in predicate")
		end,
	})
	router:Bind("F2", function()
		table.insert(log, "recovered")
	end, { priority = 0 })

	input:PressKey(Enum.KeyCode.F1)
	assert(#warnings == 1 and string.find(warnings[1], "boom in callback", 1, true) ~= nil, "callback error warned")

	input:PressKey(Enum.KeyCode.F2)
	Gate.expectLog(log, "recovered", "throwing predicate falls through cleanly")
	assert(#warnings == 2 and string.find(warnings[2], "boom in predicate", 1, true) ~= nil, "predicate error warned")

	-- Direct Dispatch API
	assert(router:Dispatch(Enum.KeyCode.F2, nil, false, false) == true, "Dispatch returns true on match")
	Gate.expectLog(log, "recovered", "Dispatch invokes matching binding")
	assert(router:Dispatch(Enum.KeyCode.F9) == false, "Dispatch returns false on miss")

	router:Destroy()

	-- Binding on a destroyed router raises clearly
	local ok = pcall(function()
		router:Bind("A", function() end)
	end)
	assert(not ok, "Bind on destroyed Router must error")
end

do
	local router = Premere.newRouter({ Input = MockInput.new() })
	local winner = ""
	router:Bind("K", function() winner = "fallback" end)
	for _, mode in { "disable", "pop" } do
		router:PushContext("menu")
		local binding: any
		binding = router:Bind("K", function() winner = "stale" end, {
			context = "menu",
			enabled = function()
				if mode == "disable" then binding:SetEnabled(false) else router:PopContext() end
				return true
			end,
		})
		winner = ""
		assert(router:Dispatch(Enum.KeyCode.K) and winner == "fallback", mode)
		binding:Destroy()
		router:PopContext()
	end
	router:Destroy()
end

-- 7. Reentrancy: callbacks and predicates that unbind, push context, destroy router, or throw
do
	table.clear(warnings)
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local log: { string } = {}

	-- Callback unbinds itself and pushes a context
	local selfBind: any
	selfBind = router:Bind("A", function()
		table.insert(log, "self")
		selfBind:Destroy()
		router:PushContext("after")
	end)
	router:Bind("A", function()
		table.insert(log, "after-ctx")
	end, { context = "after", priority = 5 })
	input:PressKey(Enum.KeyCode.A)
	Gate.expectLog(log, "self", "callback unbinds self and pushes context")
	assert(not selfBind:IsEnabled() and router:HasContext("after"), "state updated after self-unbind callback")
	input:PressKey(Enum.KeyCode.A)
	Gate.expectLog(log, "after-ctx", "new context binding handles next press")

	-- Callback destroys router and throws afterward
	router:Bind("B", function()
		router:Destroy()
		error("post-destroy boom")
	end)
	input:PressKey(Enum.KeyCode.B)
	assert(router:IsDestroyed(), "router destroyed inside callback")
	assert(#warnings == 1 and string.find(warnings[1], "post-destroy boom", 1, true) ~= nil, "post-destroy throw warned")
	assert(input.InputBegan:Count() == 0, "InputBegan disconnected after callback Destroy")

	-- Predicate destroys router while evaluating
	local r2 = Premere.newRouter({ Input = input })
	local ranAfterDestroy = false
	r2:Bind("C", function()
		ranAfterDestroy = true
	end, { priority = 1 })
	r2:Bind("C", function()
		ranAfterDestroy = true
	end, {
		priority = 2,
		enabled = function()
			r2:Destroy()
			return false
		end,
	})
	assert(not r2:Dispatch(Enum.KeyCode.C), "predicate destroying router aborts dispatch")
	assert(not ranAfterDestroy and r2:IsDestroyed(), "no fallback runs after predicate destroys router")

	-- Predicate removes a higher-priority binding ahead of current one; remaining binding still runs
	local r3 = Premere.newRouter({ Input = input })
	local hitLow = false
	local topBind: any
	local midBind: any
	r3:Bind("D", function() hitLow = true end, { priority = 1 })
	midBind = r3:Bind("D", function() end, {
		priority = 2,
		enabled = function()
			topBind:Destroy()
			return false
		end,
	})
	topBind = r3:Bind("D", function() end, {
		priority = 3,
		enabled = function()
			return false
		end,
	})
	assert(r3:Dispatch(Enum.KeyCode.D) and hitLow, "bucket mutation ahead of current binding handled cleanly")
	midBind:Destroy()
	r3:Destroy()

	-- Callback calling Dispatch reentrantly
	local r4 = Premere.newRouter({ Input = input })
	local depth = 0
	r4:Bind("E", function()
		depth += 1
		if depth == 1 then
			r4:Dispatch(Enum.KeyCode.E)
		end
	end)
	assert(r4:Dispatch(Enum.KeyCode.E) and depth == 2, "reentrant Dispatch from callback works")
	r4:Destroy()
end

-- A custom adapter's Connect may call back into the router.
do
	local function reentrant(during: (any, () -> ()) -> ())
		local input = MockInput.new()
		local signal: any = input.InputBegan
		local connect = signal.Connect
		local router = Premere.newRouter({ Input = input })
		local depth = 0
		signal.Connect = function(self: any, fn: any)
			local conn = connect(self, fn)
			depth += 1
			if depth == 1 then
				during(router, function()
					input:PressKey(Enum.KeyCode.K)
				end)
			end
			return conn
		end
		return input, router
	end

	local hits, inner = 0, 0
	local input, router = reentrant(function(r)
		r:Bind("K", function()
			inner += 1
		end)
	end)
	router:Bind("K", function()
		hits += 1
	end)
	assert(input.InputBegan:Count() == 1, "Bind during Connect must leave one connection")
	input:PressKey(Enum.KeyCode.K)
	assert(hits + inner == 1, "one binding runs per key press")
	router:Destroy()
	assert(input.InputBegan:Count() == 0, "Destroy after a nested Bind must disconnect")

	input, router = reentrant(function(r)
		r:Destroy()
	end)
	local binding = router:Bind("K", function() end)
	assert(not binding:IsEnabled() and router:BindingCount() == 0, "a router destroyed during Connect keeps no binding")
	assert(input.InputBegan:Count() == 0, "a router destroyed during Connect must disconnect")

	hits = 0
	input, router = reentrant(function(_, press)
		press()
	end)
	router:Bind("K", function()
		hits += 1
	end)
	assert(hits == 1, "a key pressed during Connect reaches the new binding")
	router:Destroy()
end

-- A predicate that destroys its own binding and one ahead of it leaves the rest in line.
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local fired = 0
	router:Bind("G", function()
		fired += 1
	end)
	local first = router:Bind("G", function() end, { priority = 9 })
	first:SetEnabled(false)
	local second: any
	second = router:Bind("G", function() end, {
		priority = 5,
		enabled = function()
			first:Destroy()
			second:Destroy()
			return true
		end,
	})
	assert(router:Dispatch(Enum.KeyCode.G) and fired == 1, "the next binding in line still fires")
	router:Destroy()
end

-- The other key of a pair still counts as a modifier when one of them is pressed.
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	local log = {}
	for _, chord in { "LeftShift", "Shift+LeftShift" } do
		router:Bind(chord, function()
			table.insert(log, chord)
		end)
	end
	input:SetKeyDown(Enum.KeyCode.LeftShift, true)
	input:PressKey(Enum.KeyCode.LeftShift)
	input:SetKeyDown(Enum.KeyCode.RightShift, true)
	input:PressKey(Enum.KeyCode.LeftShift)
	assert(table.concat(log, ",") == "LeftShift,Shift+LeftShift", table.concat(log, ","))
	router:Destroy()
end

for _, priority in { math.huge, -math.huge, 0 / 0 } do
	local router = Premere.newRouter({ Input = MockInput.new() })
	assert(not pcall(router.Bind, router, "K", function() end, { priority = priority }), `priority {priority}`)
	router:Destroy()
end

print("router spec passed")
