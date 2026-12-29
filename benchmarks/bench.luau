--!strict
-- Microbenchmarks for Premere: chord parsing, chord matching, and priority
-- router dispatch across 32 bindings.
--
-- Usage:
--   lune run benchmarks/bench.luau
--   powershell -NoProfile -ExecutionPolicy Bypass -File benchmarks/pinned.ps1 lune run benchmarks/bench.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local MockInput = require("../tests/Harness/MockInput")

local Enum = roblox.Enum
local mode = "interpreted"
local rounds = 11
local warmup = 2

do
	local args = process.args
	local i = 1
	while i <= #args do
		local a = args[i]
		if a == "--mode" then
			i += 1
			mode = args[i]
		elseif a == "--rounds" then
			i += 1
			rounds = assert(tonumber(args[i]), "bad --rounds")
		elseif a == "--warmup" then
			i += 1
			warmup = assert(tonumber(args[i]), "bad --warmup")
		else
			error(`unknown arg: {a}`)
		end
		i += 1
	end
end

assert(mode == "interpreted" or mode == "native", `--mode must be interpreted or native, got {mode}`)
local isNative = mode == "native"

local function loadPremere(native: boolean): any
	local source = fs.readFile("src/init.luau")
	local env: { [string]: any } = {}
	for k, v in roblox :: any do
		env[k] = v
	end
	env.task = task
	env.warn = function() end
	if not native then
		return luau.load(source, { debugName = "src/init.luau", environment = env })()
	end
	-- Lune leaves a chunk interpreted when `environment` is set, so pass globals as parameters.
	local names, values = {}, {}
	for name in env do
		if string.find(source, `%f[%w_]{name}%f[^%w_]`) then
			table.insert(names, name)
		end
	end
	table.sort(names)
	for index, name in names do
		values[index] = env[name]
	end
	local start = 1
	while string.sub(source, start, start + 2) == "--!" do
		start = (string.find(source, "\n", start, true) or #source) + 1
	end
	local wrapped = string.sub(source, 1, start - 1)
		.. `return function({table.concat(names, ", ")}) `
		.. string.sub(source, start)
		.. "\nend"
	return luau.load(wrapped, { debugName = "src/init.luau", codegenEnabled = true })()(
		table.unpack(values, 1, #names)
	)
end

local Premere = loadPremere(isNative)

local function median(values: { number }): number
	table.sort(values)
	local mid = (#values + 1) // 2
	return values[mid]
end

local function bench(name: string, opsPerRound: number, fn: () -> number, expectedCount: number)
	for _ = 1, warmup do
		local got = fn()
		assert(got == expectedCount, `{name}: warmup count {got} ~= {expectedCount}`)
	end

	local samples = table.create(rounds)
	for r = 1, rounds do
		local t0 = os.clock()
		local got = fn()
		local dt = os.clock() - t0
		assert(got == expectedCount, `{name}: round {r} count {got} ~= {expectedCount}`)
		samples[r] = dt
	end

	local medSec = median(samples)
	local nsPerOp = (medSec * 1e9) / opsPerRound
	local opsPerSec = opsPerRound / medSec
	print(
		string.format(
			"%-36s  %8.1f ns/op  %10.0f ops/s  (median %.3f ms, %d ops)",
			name,
			nsPerOp,
			opsPerSec,
			medSec * 1000,
			opsPerRound
		)
	)
end

-- Prepare chord fixtures
local chordStrings = {
	"Ctrl+Shift+S",
	"Alt+Left",
	"Esc",
	"Enter",
	"Ctrl+Alt+Del",
	"Shift+Space",
	"Ctrl+0",
	"Ctrl+=",
}
local parsedCtrlShiftS = Premere.parseChord("Ctrl+Shift+S")
local modCtrlShift = { ctrl = true, shift = true }
local modCtrlOnly = { ctrl = true }

-- Prepare 32-binding router (distinct chords + stacked priority chords on KeyCode.S)
local mockInput = MockInput.new()
local router = Premere.newRouter({ Input = mockInput })
local dispatchHits = 0
local function onAction()
	dispatchHits += 1
end

local thirtyTwoChords = {
	"Ctrl+A", "Ctrl+B", "Ctrl+C", "Ctrl+D", "Ctrl+E", "Ctrl+F", "Ctrl+G", "Ctrl+H",
	"Ctrl+I", "Ctrl+J", "Ctrl+K", "Ctrl+L", "Ctrl+M", "Ctrl+N", "Ctrl+O", "Ctrl+P",
	"Ctrl+Q", "Ctrl+R", "Ctrl+T", "Ctrl+U", "Ctrl+V", "Ctrl+W", "Ctrl+X", "Ctrl+Y",
	"Ctrl+Z", "Alt+Left", "Alt+Right", "Esc", "Enter",
	-- Three stacked bindings on Ctrl+Shift+S with priorities to exercise priority + LIFO
	"Ctrl+Shift+S",
	"Ctrl+Shift+S",
	"Ctrl+Shift+S",
}
assert(#thirtyTwoChords == 32, "expected 32 chords")

for i = 1, 29 do
	router:Bind(thirtyTwoChords[i], onAction, { priority = i % 5 })
end
router:Bind("Ctrl+Shift+S", onAction, { priority = 1 })
router:Bind("Ctrl+Shift+S", onAction, { priority = 10, context = "modal" }) -- inactive context skipped
router:Bind("Ctrl+Shift+S", onAction, { priority = 5 }) -- active winner

assert(router:BindingCount() == 32, "router must hold 32 bindings")

mockInput:SetKeyDown(Enum.KeyCode.LeftControl, true)
mockInput:SetKeyDown(Enum.KeyCode.LeftShift, true)
local KEY_S = Enum.KeyCode.S
local KEY_F11 = Enum.KeyCode.F11
local hitInputObj = MockInput.makeInput(Enum.UserInputType.Keyboard, KEY_S, 0, 0)
local missInputObj = MockInput.makeInput(Enum.UserInputType.Keyboard, KEY_F11, 0, 0)

local pinMask = process.env.CELER_PINNED or "unpinned"
print(string.format("Premere v%s benchmark (mode=%s, rounds=%d, affinity=%s)", Premere.VERSION, mode, rounds, pinMask))
print(string.rep("-", 92))

local N_PARSE = 20000
bench("parseChord (8 chords rotating)", N_PARSE, function()
	local n = 0
	for i = 1, N_PARSE do
		local c = Premere.parseChord(chordStrings[((i - 1) % 8) + 1])
		if c.key ~= nil then
			n += 1
		end
	end
	return n
end, N_PARSE)

local N_MATCH = 100000
bench("matchesChord (ParsedChord, hit)", N_MATCH, function()
	local n = 0
	for _ = 1, N_MATCH do
		if Premere.matchesChord(parsedCtrlShiftS, KEY_S, modCtrlShift) then
			n += 1
		end
	end
	return n
end, N_MATCH)

bench("matchesChord (ParsedChord, miss)", N_MATCH, function()
	local n = 0
	for _ = 1, N_MATCH do
		if not Premere.matchesChord(parsedCtrlShiftS, KEY_S, modCtrlOnly) then
			n += 1
		end
	end
	return n
end, N_MATCH)

local N_DISPATCH = 50000
bench("router:Dispatch (32 binds, hit)", N_DISPATCH, function()
	dispatchHits = 0
	for _ = 1, N_DISPATCH do
		router:Dispatch(KEY_S, modCtrlShift, false, false)
	end
	return dispatchHits
end, N_DISPATCH)

bench("router:Dispatch (32 binds, miss)", N_DISPATCH, function()
	local misses = 0
	for _ = 1, N_DISPATCH do
		if not router:Dispatch(KEY_F11, modCtrlShift, false, false) then
			misses += 1
		end
	end
	return misses
end, N_DISPATCH)

bench("router InputBegan (32 binds, hit)", N_DISPATCH, function()
	dispatchHits = 0
	for _ = 1, N_DISPATCH do
		mockInput.InputBegan:Fire(hitInputObj, false)
	end
	return dispatchHits
end, N_DISPATCH)

bench("router InputBegan (32 binds, miss)", N_DISPATCH, function()
	dispatchHits = 0
	for _ = 1, N_DISPATCH do
		mockInput.InputBegan:Fire(missInputObj, false)
	end
	return dispatchHits
end, 0)

router:Destroy()
