--!strict
-- Checks that every public validation error reports the caller's file and line
-- under both interpreted and native execution, plus exception safety on Bind/Start.
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Gate = require("../Harness/Gate")
local Loader = require("../Harness/Loader")
local MockInput = require("../Harness/MockInput")

local Enum = roblox.Enum
local finished = Gate.watchdog()

local Premere = Loader.new({
	task = task,
	warn = function() end,
}):require("src/init.luau")

local function expectErrorAt(needle: string, expectedLine: number, fn: () -> ())
	local ok, err = pcall(fn)
	assert(not ok, `expected error containing "{needle}" at line {expectedLine}, but succeeded`)
	local msg = tostring(err)
	assert(string.find(msg, needle, 1, true) ~= nil, `expected "{needle}", got "{msg}"`)
	assert(
		string.find(msg, `errors.spec:{expectedLine}: `, 1, true) ~= nil
			or string.find(msg, `errors.spec.luau:{expectedLine}: `, 1, true) ~= nil,
		`expected caller location errors.spec:{expectedLine}: in "{msg}"`
	)
end

local function nextLine(): number
	return (debug.info(2, "l") :: number) + 1
end

-- resolveInput (previously error(..., 3) in helper)
expectErrorAt("no Input adapter provided and UserInputService is unavailable", nextLine(), function()
	Premere.newRouter()
end)
expectErrorAt("no Input adapter provided and UserInputService is unavailable", nextLine(), function()
	Premere.newCapture({ onCapture = function() end })
end)
expectErrorAt("no Input adapter provided and UserInputService is unavailable", nextLine(), function()
	Premere.newDrag()
end)

-- ensureRouterConnected (previously error(..., 3) in helper) + atomic rollback on Bind failure
do
	local badInput = {}
	local router = Premere.newRouter({ Input = badInput :: any })
	expectErrorAt("Input adapter is missing InputBegan signal", nextLine(), function()
		router:Bind("K", function() end)
	end)
	assert(router:BindingCount() == 0, "failed Bind must not leak binding count")
	assert(not router:Dispatch(Enum.KeyCode.K), "failed Bind must not leave binding in bucket")
	router:Destroy()
end

-- Bind throwing during signal:Connect leaves router clean
do
	local throwingInput = {
		InputBegan = {
			Connect = function()
				error("connect boom")
			end,
		},
	}
	local router = Premere.newRouter({ Input = throwingInput :: any })
	local ok, err = pcall(function()
		router:Bind("K", function() end)
	end)
	assert(not ok and string.find(tostring(err), "connect boom", 1, true) ~= nil)
	assert(router:BindingCount() == 0, "throwing Connect must not leave binding count > 0")
	assert(not router:Dispatch(Enum.KeyCode.K), "throwing Connect must not leave binding in bucket")
	router:Destroy()
end

-- Capture:Start throwing during signal:Connect leaves IsCapturing() false
do
	local throwingInput = {
		InputBegan = {
			Connect = function()
				error("capture connect boom")
			end,
		},
	}
	local cap = Premere.newCapture({ Input = throwingInput :: any, onCapture = function() end })
	local ok, err = pcall(function()
		cap:Start()
	end)
	assert(not ok and string.find(tostring(err), "capture connect boom", 1, true) ~= nil)
	assert(not cap:IsCapturing(), "throwing Connect must not leave Capture marked capturing")
	cap:Destroy()
end

-- Chord validation error lines
expectErrorAt("expected string", nextLine(), function()
	Premere.parseChord(123 :: any)
end)
expectErrorAt("chord string is empty", nextLine(), function()
	Premere.parseChord("")
end)
expectErrorAt("invalid modifier", nextLine(), function()
	Premere.parseChord("Bogus+S")
end)
expectErrorAt("duplicate modifier", nextLine(), function()
	Premere.parseChord("Ctrl+Ctrl+S")
end)
expectErrorAt("unknown key", nextLine(), function()
	Premere.parseChord("Ctrl+NotARealKey")
end)
expectErrorAt("expected ParsedChord", nextLine(), function()
	Premere.formatChord("bad" :: any)
end)

-- Bind and matchesChord parse chord strings too, and must blame their own caller.
expectErrorAt("invalid modifier", nextLine(), function()
	Premere.matchesChord("Bogus+S", Enum.KeyCode.S, {})
end)

-- Router validation error lines
do
	local input = MockInput.new()
	local router = Premere.newRouter({ Input = input })
	expectErrorAt("invalid modifier", nextLine(), function()
		router:Bind("Bogus+K", function() end)
	end)
	expectErrorAt("Bind callback must be a function", nextLine(), function()
		router:Bind("K", "nope" :: any)
	end)
	expectErrorAt("Bind chord must be a chord string or ParsedChord", nextLine(), function()
		router:Bind(123 :: any, function() end)
	end)
	expectErrorAt("options.priority must be a finite number", nextLine(), function()
		router:Bind("K", function() end, { priority = 0 / 0 })
	end)
	expectErrorAt("options.enabled must be a function", nextLine(), function()
		router:Bind("K", function() end, { enabled = true :: any })
	end)
	expectErrorAt("options.context must be a string", nextLine(), function()
		router:Bind("K", function() end, { context = 42 :: any })
	end)
	expectErrorAt("context name must be a non-empty string", nextLine(), function()
		router:PushContext("")
	end)
	router:Destroy()
	expectErrorAt("cannot Bind on a destroyed Router", nextLine(), function()
		router:Bind("K", function() end)
	end)
	expectErrorAt("cannot PushContext on a destroyed Router", nextLine(), function()
		router:PushContext("x")
	end)
end

-- Capture validation error lines
expectErrorAt("options table is required", nextLine(), function()
	Premere.newCapture("bad" :: any)
end)
expectErrorAt("options.onCapture must be a function", nextLine(), function()
	Premere.newCapture({ onCapture = "bad" :: any, Input = MockInput.new() })
end)
expectErrorAt("options.onCancel must be a function", nextLine(), function()
	Premere.newCapture({ onCapture = function() end, onCancel = 1 :: any, Input = MockInput.new() })
end)
expectErrorAt("options.filter must be a function", nextLine(), function()
	Premere.newCapture({ onCapture = function() end, filter = 1 :: any, Input = MockInput.new() })
end)
do
	local cap = Premere.newCapture({ onCapture = function() end, Input = {} :: any })
	expectErrorAt("Input adapter is missing InputBegan signal", nextLine(), function()
		cap:Start()
	end)
	cap:Destroy()
	expectErrorAt("cannot Start a destroyed Capture", nextLine(), function()
		cap:Start()
	end)
end

-- Drag validation error lines
expectErrorAt("options must be a table or nil", nextLine(), function()
	Premere.newDrag("bad" :: any)
end)
expectErrorAt("options.mouseSlop must be a non-negative number", nextLine(), function()
	Premere.newDrag({ mouseSlop = -1, Input = MockInput.new() })
end)
expectErrorAt("options.touchSlop must be a non-negative number", nextLine(), function()
	Premere.newDrag({ touchSlop = 0 / 0, Input = MockInput.new() })
end)
expectErrorAt("options.touchHold must be a non-negative number", nextLine(), function()
	Premere.newDrag({ touchHold = -0.1, Input = MockInput.new() })
end)
do
	local drag = Premere.newDrag({ Input = MockInput.new() })
	drag:Destroy()
	expectErrorAt("cannot Press on a destroyed DragRecognizer", nextLine(), function()
		drag:Press(MockInput.makeInput(Enum.UserInputType.MouseButton1))
	end)
end

-- Touch hold without task.delay reports caller line
do
	local NoTask = Loader.new({ warn = function() end }):require("src/init.luau")
	local input = MockInput.new()
	local drag = NoTask.newDrag({ Input = input })
	expectErrorAt("task.delay is unavailable for touch hold-to-drag", nextLine(), function()
		drag:Press(MockInput.makeInput(Enum.UserInputType.Touch, nil, 0, 0))
	end)
	assert(not drag:IsPending() and input.InputChanged:Count() == 0, "a failed Press must not stay pending")
	drag:Destroy()
end

finished()
print("errors.spec: all error level tests passed")
