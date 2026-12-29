--!strict
-- Keybind capture and unified mouse & touch drag recognizer specs.
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Gate = require("../Harness/Gate")
local Loader = require("../Harness/Loader")
local MockInput = require("../Harness/MockInput")

local Enum = roblox.Enum
local Vector3 = roblox.Vector3

local stopWatchdog = Gate.watchdog()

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

-- ============================================================================
-- Keybind Capture
-- ============================================================================

-- A restarted capture owns only input delivered to its new connection.
do
	local input = MockInput.new()
	local capture: any
	local first = true
	local result: any = nil
	capture = Premere.newCapture({
		Input = input,
		filter = function()
			if first then
				first = false
				capture:Cancel()
				capture:Start()
			end
			return true
		end,
		onCapture = function(key) result = key end,
	})
	capture:Start()
	input:PressKey(Enum.KeyCode.K)
	assert(result == nil and capture:IsCapturing())
	input:PressKey(Enum.KeyCode.L)
	assert(result == Enum.KeyCode.L and not capture:IsCapturing())
	capture:Destroy()
end

-- A key Roblox cannot identify is neither captured nor able to cancel.
do
	local input = MockInput.new()
	local result: any, cancels = nil, 0
	local capture = Premere.newCapture({
		Input = input,
		cancelKey = Enum.KeyCode.None,
		onCapture = function(key)
			result = key
		end,
		onCancel = function()
			cancels += 1
		end,
	})
	capture:Start()
	input:PressKey(Enum.KeyCode.None)
	assert(result == nil and cancels == 0 and capture:IsCapturing(), "an unidentified key is ignored")
	input:PressKey(Enum.KeyCode.Escape)
	assert(result == Enum.KeyCode.Escape and cancels == 0, "no key cancels")
	capture:Destroy()
end

-- 1. Single-shot key capture, lazy connect/disconnect, re-arming
do
	local input = MockInput.new()
	local captured: { any } = {}
	local cancels = 0

	local cap = Premere.newCapture({
		Input = input,
		onCapture = function(key)
			table.insert(captured, key)
		end,
		onCancel = function()
			cancels += 1
		end,
	})

	assert(not cap:IsCapturing(), "idle before Start")
	assert(input.InputBegan:Count() == 0, "no connection before Start")

	-- Cancel when idle is a no-op
	cap:Cancel()
	assert(cancels == 0, "Cancel while idle does not fire onCancel")

	cap:Start()
	cap:Start() -- idempotent while capturing
	assert(cap:IsCapturing(), "capturing after Start")
	assert(input.InputBegan:Count() == 1, "one InputBegan listener while capturing")

	-- Mouse ignored when allowMouse is false (default)
	input:PressMouse(Enum.UserInputType.MouseButton1)
	assert(#captured == 0 and cap:IsCapturing(), "mouse ignored when allowMouse is false")

	-- gameProcessed ignored by default
	input:PressKey(Enum.KeyCode.G, true)
	assert(#captured == 0 and cap:IsCapturing(), "gameProcessed ignored by default")

	-- Next keyboard key captures once and disconnects
	input:PressKey(Enum.KeyCode.Q)
	assert(#captured == 1 and captured[1] == Enum.KeyCode.Q, "captured Q")
	assert(not cap:IsCapturing(), "single-shot ends capture")
	assert(input.InputBegan:Count() == 0, "disconnects after capture")

	-- Subsequent keys ignored until Start() called again
	input:PressKey(Enum.KeyCode.E)
	assert(#captured == 1, "does not capture while stopped")

	-- Escape cancels by default
	cap:Start()
	input:PressKey(Enum.KeyCode.Escape)
	assert(cancels == 1, "Escape triggers onCancel")
	assert(not cap:IsCapturing(), "not capturing after Escape cancel")
	assert(input.InputBegan:Count() == 0, "disconnects on Escape cancel")

	-- Destroy while active tears down silently without calling onCancel
	cap:Start()
	assert(input.InputBegan:Count() == 1, "connected before Destroy")
	cap:Destroy()
	cap:Destroy() -- idempotent
	assert(not cap:IsCapturing(), "not capturing after Destroy")
	assert(input.InputBegan:Count() == 0, "disconnected on Destroy")
	assert(cancels == 1, "Destroy does not fire onCancel")
end

-- 2. allowMouse, custom cancelKey, filter rejection, and error isolation
do
	table.clear(warnings)
	local input = MockInput.new()
	local captured: { any } = {}
	local cancels = 0

	local cap = Premere.newCapture({
		Input = input,
		allowMouse = true,
		cancelKey = Enum.KeyCode.Backspace,
		filter = function(key)
			if key == Enum.KeyCode.LeftShift then
				return false
			end
			if key == Enum.KeyCode.F1 then
				error("filter boom")
			end
			return true
		end,
		onCapture = function(key)
			table.insert(captured, key)
			if key == Enum.KeyCode.F2 then
				error("capture boom")
			end
		end,
		onCancel = function()
			cancels += 1
		end,
	})

	cap:Start()
	-- Escape is NOT cancelKey now -> should be captured!
	input:PressKey(Enum.KeyCode.LeftShift)
	assert(#captured == 0 and cap:IsCapturing(), "filter rejected LeftShift and stayed capturing")

	input:PressKey(Enum.KeyCode.F1)
	assert(#captured == 0 and cap:IsCapturing(), "throwing filter warns and stays capturing")
	assert(#warnings == 1 and string.find(warnings[1], "filter boom", 1, true) ~= nil, "filter error warned")

	-- MouseMovement is NOT a mouse button
	input.InputBegan:Fire(MockInput.makeInput(Enum.UserInputType.MouseMovement, Enum.KeyCode.None, 10, 10), false)
	assert(#captured == 0 and cap:IsCapturing(), "MouseMovement ignored")

	-- MouseButton2 captured!
	input:PressMouse(Enum.UserInputType.MouseButton2)
	assert(#captured == 1 and captured[1] == Enum.UserInputType.MouseButton2, "captured MouseButton2")
	assert(not cap:IsCapturing(), "stopped after mouse capture")

	-- Custom cancelKey cancels
	cap:Start()
	input:PressKey(Enum.KeyCode.Backspace)
	assert(cancels == 1 and not cap:IsCapturing(), "Backspace cancelled")

	-- Throwing onCapture is error-isolated and still disconnects
	cap:Start()
	input:PressKey(Enum.KeyCode.F2)
	assert(not cap:IsCapturing() and input.InputBegan:Count() == 0, "disconnected before throwing onCapture")
	assert(#warnings == 2 and string.find(warnings[2], "capture boom", 1, true) ~= nil, "onCapture error warned")

	cap:Destroy()
end

-- ============================================================================
-- Unified Mouse & Touch Drag Recognizer
-- ============================================================================

-- 3. MouseButton1 travel slop, scale multiplier, move/end deltas, click suppression
do
	local input = MockInput.new()
	local currentScale = 1
	local starts, moves, ends, cancels = 0, 0, 0, 0
	local lastState: any = nil

	local drag = Premere.newDrag({
		Input = input,
		mouseSlop = 5,
		scale = function()
			return currentScale
		end,
		onStart = function(s)
			starts += 1
			lastState = s
		end,
		onMove = function(s)
			moves += 1
			lastState = s
		end,
		onEnd = function(s)
			ends += 1
			lastState = s
		end,
		onCancel = function(s)
			cancels += 1
			lastState = s
		end,
	})

	-- Idle has zero listeners
	assert(input.InputChanged:Count() == 0 and input.InputEnded:Count() == 0, "zero listeners while idle")

	-- Non-MouseButton1/Touch inputs are ignored
	assert(drag:Press(MockInput.makeInput(Enum.UserInputType.MouseButton2, nil, 0, 0)) == false, "ignores MouseButton2")
	assert(drag:Press(MockInput.makeInput(Enum.UserInputType.Keyboard, Enum.KeyCode.A, 0, 0)) == false, "ignores Keyboard")

	-- Click within slop (4px < 5px) -> no drag, no click suppression
	local clickIn = MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 100, 100)
	assert(drag:Press(clickIn, "itemA") == true, "Press returns true")
	assert(drag:IsPending() and not drag:IsDragging(), "pending before slop exceeded")
	assert(input.InputChanged:Count() == 1 and input.InputEnded:Count() == 1, "connected while pending")

	input:MoveMouse(104, 100)
	assert(drag:IsPending() and not drag:IsDragging() and starts == 0, "4px does not exceed 5px slop")

	input:ReleaseMouse(Enum.UserInputType.MouseButton1, 104, 100)
	assert(not drag:IsPending() and not drag:IsDragging(), "idle after release")
	assert(starts == 0 and ends == 0 and cancels == 0, "no drag callbacks fired on simple click")
	assert(not drag:WasDragged() and not drag:Suppressed(clickIn), "click is not suppressed")
	assert(input.InputChanged:Count() == 0 and input.InputEnded:Count() == 0, "all listeners disconnected on release")

	-- Drag exceeding slop with scale = 2 (effective screen slop = 10px!)
	currentScale = 2
	local dragIn = MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 100, 100)
	assert(drag:Press(dragIn, "itemB") == true, "Press with scale=2")

	input:MoveMouse(108, 100) -- 8px < 10px scaled slop
	assert(not drag:IsDragging() and starts == 0, "8px below 2x scaled slop (10px)")

	input:MoveMouse(110, 100) -- 10px >= 10px scaled slop -> starts drag!
	assert(drag:IsDragging() and not drag:IsPending(), "10px starts drag at scale=2")
	assert(starts == 1 and moves == 0, "onStart fired once")
	assert(lastState.payload == "itemB", "payload preserved")
	assert(lastState.scale == 2, "scale reported")
	assert(lastState.totalDelta.X == 5 and lastState.totalDelta.Y == 0, "totalDelta scaled by 1/2")

	-- Subsequent move: +20 screen px in X, +10 in Y -> delta (10, 5), totalDelta (15, 5)
	input:MoveMouse(130, 110)
	assert(moves == 1, "onMove fired")
	assert(lastState.delta.X == 10 and lastState.delta.Y == 5, "frame delta scaled")
	assert(lastState.totalDelta.X == 15 and lastState.totalDelta.Y == 5, "totalDelta scaled")

	-- Release finishes drag and keeps click suppression active
	input:ReleaseMouse(Enum.UserInputType.MouseButton1, 130, 110)
	assert(ends == 1 and not drag:IsDragging(), "onEnd fired")
	assert(drag:WasDragged() == true, "WasDragged true after drag")
	assert(drag:Suppressed() == true, "Suppressed() true after drag")
	assert(drag:Suppressed(dragIn) == true, "Suppressed(input) true for dragged mouse input")
	assert(
		drag:Suppressed(MockInput.makeInput(Enum.UserInputType.Touch, nil, 0, 0)) == false,
		"Suppressed(touch) false for mouse drag"
	)
	assert(input.InputChanged:Count() == 0 and input.InputEnded:Count() == 0, "listeners cleaned up after drag end")

	-- Fresh Press clears previous WasDragged
	local nextClick = MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 0, 0)
	drag:Press(nextClick)
	assert(not drag:WasDragged() and not drag:Suppressed(), "fresh Press resets WasDragged")
	input:ReleaseMouse(Enum.UserInputType.MouseButton1, 0, 0)

	drag:Destroy()
end

-- 4. Touch hold-to-drag vs early swipe scroll disambiguation
do
	local input = MockInput.new()
	local starts, moves, ends, cancels = 0, 0, 0, 0
	local lastState: any = nil

	local drag = Premere.newDrag({
		Input = input,
		touchSlop = 10,
		touchHold = 0.04,
		onStart = function(s)
			starts += 1
			lastState = s
		end,
		onMove = function(s)
			moves += 1
			lastState = s
		end,
		onEnd = function(s)
			ends += 1
			lastState = s
		end,
		onCancel = function()
			cancels += 1
		end,
	})

	-- Case A: Finger swipes > 10px before touchHold (0.04s) completes -> cancels silently so scroll works!
	local swipeTouch = MockInput.makeInput(Enum.UserInputType.Touch, nil, 50, 50)
	assert(drag:Press(swipeTouch, "card1") == true, "touch press accepted")
	assert(drag:IsPending(), "touch is pending hold")

	swipeTouch.Position = Vector3.new(50, 65, 0) -- 15px > 10px touchSlop
	input.InputChanged:Fire(swipeTouch, false)
	assert(not drag:IsPending() and not drag:IsDragging(), "early swipe cancels pending touch")
	assert(starts == 0 and cancels == 0 and not drag:WasDragged(), "silent cancel for scroll")
	assert(input.InputChanged:Count() == 0, "listeners disconnected after early swipe")

	-- Wait past touchHold to confirm cancelled hold timer does NOT fire!
	task.wait(0.07)
	assert(starts == 0 and not drag:IsDragging(), "cancelled hold timer must not start drag later")

	-- Case B: Finger stays within touchSlop for touchHold -> drag starts!
	local holdTouch = MockInput.makeInput(Enum.UserInputType.Touch, nil, 200, 200)
	local otherFinger = MockInput.makeInput(Enum.UserInputType.Touch, nil, 10, 10)
	assert(drag:Press(holdTouch, "card2") == true, "second touch press")

	-- Other finger moving widely must NOT cancel our tracked touch
	otherFinger.Position = Vector3.new(10, 500, 0)
	input.InputChanged:Fire(otherFinger, false)
	assert(drag:IsPending(), "other finger ignored")

	-- Slight jitter within 10px touchSlop is tolerated
	holdTouch.Position = Vector3.new(204, 203, 0) -- 5px <= 10px
	input.InputChanged:Fire(holdTouch, false)
	assert(drag:IsPending(), "jitter within touchSlop stays pending")

	task.wait(0.07)
	assert(drag:IsDragging() and starts == 1, "touch hold elapsed -> drag started")
	assert(lastState.payload == "card2", "touch drag payload")
	assert(drag:Suppressed(holdTouch) == true, "tracked touch is suppressed")
	assert(drag:Suppressed(otherFinger) == false, "other touch finger is NOT suppressed")

	-- Move finger while dragging
	holdTouch.Position = Vector3.new(224, 213, 0)
	input.InputChanged:Fire(holdTouch, false)
	assert(moves == 1, "touch drag onMove")
	assert(lastState.delta.X == 20 and lastState.delta.Y == 10, "touch move delta")

	-- Other finger ending does NOT end our drag
	input.InputEnded:Fire(otherFinger, false)
	assert(drag:IsDragging(), "other finger ending ignored")

	-- Tracked finger ends drag
	input.InputEnded:Fire(holdTouch, false)
	assert(ends == 1 and not drag:IsDragging(), "tracked touch ends drag")

	drag:Destroy()
end

-- 5. Escape cancellation, WindowFocusReleased cancellation, error isolation, and Destroy
do
	table.clear(warnings)
	local input = MockInput.new()
	local cancels = 0

	local drag = Premere.newDrag({
		Input = input,
		mouseSlop = 4,
		onStart = function()
			error("start boom")
		end,
		onCancel = function()
			cancels += 1
		end,
	})

	-- Start drag (even if onStart throws, recognizer remains dragging and Escape cancels cleanly)
	local m1 = MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 0, 0)
	drag:Press(m1)
	input:MoveMouse(10, 0)
	assert(drag:IsDragging(), "remains dragging after isolated onStart error")
	assert(#warnings == 1 and string.find(warnings[1], "start boom", 1, true) ~= nil, "onStart error warned")

	-- Escape cancels active drag
	input:PressKey(Enum.KeyCode.Escape)
	assert(not drag:IsDragging() and cancels == 1, "Escape cancelled active drag")
	assert(drag:WasDragged() == true, "cancelled drag still suppresses subsequent click")
	assert(input.InputChanged:Count() == 0 and input.WindowFocusReleased:Count() == 0, "all listeners disconnected")

	-- WindowFocusReleased cancels active drag
	local m2 = MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 0, 0)
	drag:Press(m2)
	input:MoveMouse(10, 0)
	assert(drag:IsDragging(), "dragging again")
	input.WindowFocusReleased:Fire()
	assert(not drag:IsDragging() and cancels == 2, "WindowFocusReleased cancelled active drag")

	-- Destroy while dragging disconnects silently without firing onCancel
	local m3 = MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 0, 0)
	drag:Press(m3)
	input:MoveMouse(10, 0)
	assert(drag:IsDragging(), "dragging before Destroy")
	drag:Destroy()
	drag:Destroy() -- idempotent
	assert(not drag:IsDragging() and cancels == 2, "Destroy tears down silently")
	assert(
		input.InputChanged:Count() == 0
			and input.InputEnded:Count() == 0
			and input.InputBegan:Count() == 0
			and input.WindowFocusReleased:Count() == 0,
		"zero leaked listeners after Destroy"
	)
end

-- 6. Reentrant scale() cancelling/destroying drag during InputEnded and Cancel
do
	table.clear(warnings)
	for _, via in { "end", "cancel" } do
		local input = MockInput.new()
		local cancelScale = false
		local ends, cancels = 0, 0
		local drag: any
		drag = Premere.newDrag({
			Input = input,
			mouseSlop = 4,
			scale = function()
				if cancelScale then
					cancelScale = false
					drag:Cancel()
				end
				return 1
			end,
			onEnd = function()
				ends += 1
			end,
			onCancel = function()
				cancels += 1
			end,
		})
		local m = MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 0, 0)
		drag:Press(m)
		input:MoveMouse(10, 0)
		assert(drag:IsDragging())
		cancelScale = true
		if via == "end" then
			input:ReleaseMouse(Enum.UserInputType.MouseButton1, 12, 0)
			assert(ends == 0 and cancels == 1, "reentrant Cancel inside scale() prevents onEnd")
		else
			drag:Cancel()
			assert(ends == 0 and cancels == 1, "reentrant Cancel inside scale() prevents double onCancel")
		end
		drag:Destroy()
	end
end

-- 7. Stale task.delay hold callback fired after Cancel + new Press is ignored by session guard
do
	local pendingTimers: { () -> () } = {}
	local fakeTask = {
		delay = function(_t: number, fn: () -> ())
			table.insert(pendingTimers, fn)
			return coroutine.create(function() end)
		end,
		cancel = function() end,
	}
	local StalePremere = Loader.new({ task = fakeTask, warn = function() end }):require("src/init.luau")
	local input = MockInput.new()
	local starts = 0
	local drag = StalePremere.newDrag({
		Input = input,
		touchSlop = 10,
		touchHold = 0.4,
		onStart = function()
			starts += 1
		end,
	})
	local t1 = MockInput.makeInput(Enum.UserInputType.Touch, nil, 0, 0)
	local t2 = MockInput.makeInput(Enum.UserInputType.Touch, nil, 10, 10)
	assert(drag:Press(t1))
	assert(#pendingTimers == 1)
	local staleFn = pendingTimers[1]
	drag:Cancel()
	assert(drag:Press(t2))
	assert(drag:IsPending() and not drag:IsDragging())
	staleFn()
	assert(drag:IsPending() and not drag:IsDragging() and starts == 0, "stale hold timer ignored for new press")
	pendingTimers[2]()
	assert(drag:IsDragging() and starts == 1, "current hold timer starts drag")
	drag:Destroy()
end

-- A scale() that cancels or destroys the drag before it starts must stop it starting.
do
	for _, action in { "Cancel", "Destroy", "Restart" } do
		for _, start in { "touch", "hold", "mouse" } do
			local timers: { () -> () } = {}
			local P = Loader.new({
				task = {
					delay = function(_: number, fn: () -> ())
						table.insert(timers, fn)
						return coroutine.create(function() end)
					end,
					cancel = function() end,
				},
				warn = function() end,
			}):require("src/init.luau")
			local input = MockInput.new()
			local starts, armed = 0, true
			local drag: any
			local second = MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 500, 500)
			drag = P.newDrag({
				Input = input,
				touchHold = if start == "hold" then 0.4 else 0,
				scale = function()
					if armed then
						armed = false
						if action == "Restart" then
							drag:Cancel()
							drag:Press(second)
						else
							drag[action](drag)
						end
					end
					return 1
				end,
				onStart = function()
					starts += 1
				end,
			})
			local label = `{action} from scale() on {start}`
			local kind = if start == "mouse" then Enum.UserInputType.MouseButton1 else Enum.UserInputType.Touch
			drag:Press(MockInput.makeInput(kind, nil, 0, 0))
			if start == "hold" then
				timers[1]()
			elseif start == "mouse" then
				input:MoveMouse(100, 0)
			end
			assert(not armed, `{label}: scale() must run`)
			assert(starts == 0 and not drag:IsDragging(), `{label}: the drag must not start`)
			assert(drag:IsPending() == (action == "Restart"), `{label}: only a new press may be pending`)
			if action ~= "Destroy" then
				drag:Cancel()
				assert(drag:Press(MockInput.makeInput(Enum.UserInputType.MouseButton1, nil, 0, 0)), `{label}: must accept a new press`)
			end
			drag:Destroy()
			assert(input.InputChanged:Count() == 0 and input.InputEnded:Count() == 0, `{label}: no listener left`)
		end
	end
end

-- A capture that finishes, or restarts and then fails, during Connect.
do
	local input = MockInput.new()
	local signal: any = input.InputBegan
	local connect = signal.Connect
	local captured = 0
	signal.Connect = function(self: any, fn: any)
		local conn = connect(self, fn)
		input:PressKey(Enum.KeyCode.K)
		return conn
	end
	local capture = Premere.newCapture({
		Input = input,
		onCapture = function()
			captured += 1
		end,
	})
	capture:Start()
	assert(captured == 1 and not capture:IsCapturing())
	assert(signal:Count() == 0, "a capture finished during Connect must disconnect")

	local calls = 0
	signal.Connect = function(self: any, fn: any)
		calls += 1
		if calls == 1 then
			capture:Cancel()
			capture:Start()
			error("connect boom")
		end
		return connect(self, fn)
	end
	assert(not pcall(capture.Start, capture))
	assert(capture:IsCapturing() and signal:Count() == 1, "the restarted capture must survive")
	capture:Destroy()
	assert(signal:Count() == 0)
end

stopWatchdog()
print("capture_and_drag spec passed")
