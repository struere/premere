--!strict
-- Chord parsing, canonical formatting, matching, and rejection specs.
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Loader = require("../Harness/Loader")

local Enum = roblox.Enum
local Premere = Loader.new({ task = task }):require("src/init.luau")

local function expectError(fn: () -> (), needle: string, label: string)
	local ok, err = pcall(fn)
	assert(not ok, `{label}: expected error containing "{needle}", but succeeded`)
	assert(
		string.find(tostring(err), needle, 1, true) ~= nil,
		`{label}: expected error containing "{needle}", got "{err}"`
	)
end

-- Version
assert(type(Premere.VERSION) == "string" and #Premere.VERSION > 0, "VERSION must be non-empty string")

-- 1. Basic & multi-modifier chords, case-insensitivity, whitespace tolerance
do
	local c = Premere.parseChord("Ctrl+Shift+S")
	assert(c.key == Enum.KeyCode.S, "key S")
	assert(c.ctrl and c.shift and not c.alt and not c.meta, "ctrl+shift flags")
	assert(c.mask == 3, "ctrl+shift mask")
	assert(c.canonical == "Ctrl+Shift+S", "canonical string")
	assert(Premere.formatChord(c) == "Ctrl+Shift+S", "formatChord")
	assert(table.isfrozen(c), "ParsedChord should be frozen")

	local ws = Premere.parseChord("  shift +  CONTROL +   s \t ")
	assert(ws.key == Enum.KeyCode.S, "whitespace-tolerant key")
	assert(ws.ctrl and ws.shift and not ws.alt and not ws.meta, "case-insensitive modifiers")
	assert(Premere.formatChord(ws) == "Ctrl+Shift+S", "canonical modifier ordering")

	local allMods = Premere.parseChord("cmd + opt + shift + ctl + f12")
	assert(allMods.key == Enum.KeyCode.F12, "F12 key")
	assert(allMods.ctrl and allMods.shift and allMods.alt and allMods.meta, "all four modifiers")
	assert(allMods.mask == 15, "all modifiers mask")
	assert(Premere.formatChord(allMods) == "Ctrl+Shift+Alt+Meta+F12", "all modifiers canonical order")
end

-- 2. Aliases, navigation, digits, punctuation, and Space
do
	local cases: { { input: string, key: any, canonical: string } } = {
		{ input = "Alt+Left", key = Enum.KeyCode.Left, canonical = "Alt+Left" },
		{ input = "Esc", key = Enum.KeyCode.Escape, canonical = "Esc" },
		{ input = "escape", key = Enum.KeyCode.Escape, canonical = "Esc" },
		{ input = "Enter", key = Enum.KeyCode.Return, canonical = "Enter" },
		{ input = "Return", key = Enum.KeyCode.Return, canonical = "Enter" },
		{ input = "Del", key = Enum.KeyCode.Delete, canonical = "Del" },
		{ input = "Delete", key = Enum.KeyCode.Delete, canonical = "Del" },
		{ input = "Ins", key = Enum.KeyCode.Insert, canonical = "Ins" },
		{ input = "Insert", key = Enum.KeyCode.Insert, canonical = "Ins" },
		{ input = "Space", key = Enum.KeyCode.Space, canonical = "Space" },
		{ input = "Ctrl+Space", key = Enum.KeyCode.Space, canonical = "Ctrl+Space" },
		{ input = "0", key = Enum.KeyCode.Zero, canonical = "0" },
		{ input = "1", key = Enum.KeyCode.One, canonical = "1" },
		{ input = "2", key = Enum.KeyCode.Two, canonical = "2" },
		{ input = "3", key = Enum.KeyCode.Three, canonical = "3" },
		{ input = "4", key = Enum.KeyCode.Four, canonical = "4" },
		{ input = "5", key = Enum.KeyCode.Five, canonical = "5" },
		{ input = "6", key = Enum.KeyCode.Six, canonical = "6" },
		{ input = "7", key = Enum.KeyCode.Seven, canonical = "7" },
		{ input = "8", key = Enum.KeyCode.Eight, canonical = "8" },
		{ input = "9", key = Enum.KeyCode.Nine, canonical = "9" },
		{ input = "Ctrl+0", key = Enum.KeyCode.Zero, canonical = "Ctrl+0" },
		{ input = ",", key = Enum.KeyCode.Comma, canonical = "," },
		{ input = ".", key = Enum.KeyCode.Period, canonical = "." },
		{ input = "/", key = Enum.KeyCode.Slash, canonical = "/" },
		{ input = "-", key = Enum.KeyCode.Minus, canonical = "-" },
		{ input = "=", key = Enum.KeyCode.Equals, canonical = "=" },
		{ input = "Ctrl+,", key = Enum.KeyCode.Comma, canonical = "Ctrl+," },
		{ input = "Ctrl+.", key = Enum.KeyCode.Period, canonical = "Ctrl+." },
		{ input = "Ctrl+/", key = Enum.KeyCode.Slash, canonical = "Ctrl+/" },
		{ input = "Ctrl+-", key = Enum.KeyCode.Minus, canonical = "Ctrl+-" },
		{ input = "Ctrl+=", key = Enum.KeyCode.Equals, canonical = "Ctrl+=" },
		{ input = "Shift+Tab", key = Enum.KeyCode.Tab, canonical = "Shift+Tab" },
		{ input = "Meta+Right", key = Enum.KeyCode.Right, canonical = "Meta+Right" },
		{ input = "Win+Up", key = Enum.KeyCode.Up, canonical = "Meta+Up" },
		{ input = "Option+Down", key = Enum.KeyCode.Down, canonical = "Alt+Down" },
	}

	for _, case in cases do
		local parsed = Premere.parseChord(case.input)
		assert(parsed.key == case.key, `expected key {case.key} for "{case.input}", got {parsed.key}`)
		local formatted = Premere.formatChord(parsed)
		assert(formatted == case.canonical, `expected canonical "{case.canonical}" for "{case.input}", got "{formatted}"`)
		-- Round-trip guarantee
		local reparsed = Premere.parseChord(formatted)
		assert(reparsed.key == parsed.key and reparsed.mask == parsed.mask, `round-trip failed for "{case.input}"`)
	end
end

-- 3. formatChord on manually built non-frozen table
do
	local manual = {
		key = Enum.KeyCode.K,
		ctrl = true,
		shift = false,
		alt = true,
		meta = false,
		mask = 5,
		canonical = "",
	}
	assert(Premere.formatChord(manual) == "Ctrl+Alt+K", "formatChord computes canonical for unfrozen table")
end

-- 4. matchesChord with both string and ParsedChord
do
	local parsed = Premere.parseChord("Ctrl+Shift+S")
	assert(Premere.matchesChord(parsed, Enum.KeyCode.S, { ctrl = true, shift = true }), "exact match ParsedChord")
	assert(Premere.matchesChord("ctrl+shift+s", Enum.KeyCode.S, { ctrl = true, shift = true }), "exact match string")
	assert(not Premere.matchesChord(parsed, Enum.KeyCode.S, { ctrl = true }), "missing shift must not match")
	assert(
		not Premere.matchesChord(parsed, Enum.KeyCode.S, { ctrl = true, shift = true, alt = true }),
		"extra alt must not match"
	)
	assert(not Premere.matchesChord(parsed, Enum.KeyCode.A, { ctrl = true, shift = true }), "wrong key must not match")
	assert(Premere.matchesChord("Esc", Enum.KeyCode.Escape, {}), "unmodified Esc matches empty modifiers")
	assert(not Premere.matchesChord("Esc", Enum.KeyCode.Escape, { shift = true }), "Esc rejects shift")
end

-- 5. Rejection of malformed chords
do
	expectError(function() Premere.parseChord("") end, "empty", "empty string")
	expectError(function() Premere.parseChord("   ") end, "empty", "whitespace only")
	expectError(function() Premere.parseChord("Ctrl") end, "missing key", "modifier only")
	expectError(function() Premere.parseChord("Ctrl+Shift") end, "missing key", "two modifiers only")
	expectError(function() Premere.parseChord("Ctrl+") end, "missing key", "trailing plus")
	expectError(function() Premere.parseChord("+S") end, "empty token", "leading plus")
	expectError(function() Premere.parseChord("Ctrl++S") end, "empty token", "double plus")
	expectError(function() Premere.parseChord("Ctrl+Ctrl+S") end, "duplicate modifier", "duplicate Ctrl")
	expectError(function() Premere.parseChord("Ctrl+Control+S") end, "duplicate modifier", "duplicate alias Ctrl/Control")
	expectError(function() Premere.parseChord("Alt+Option+A") end, "duplicate modifier", "duplicate alias Alt/Option")
	expectError(function() Premere.parseChord("Cmd+Meta+Z") end, "duplicate modifier", "duplicate alias Cmd/Meta")
	expectError(function() Premere.parseChord("Bogus+S") end, "invalid modifier", "invalid modifier")
	expectError(function() Premere.parseChord("A+B") end, "invalid modifier", "two keys")
	expectError(function() Premere.parseChord("S+Ctrl") end, "invalid modifier", "key before modifier")
	expectError(function() Premere.parseChord("Ctrl+NotARealKey") end, "unknown key", "unknown key")
	expectError(function() Premere.parseChord("Unknown") end, "unknown key", "Enum.KeyCode.Unknown rejected")
	expectError(function() Premere.parseChord("None") end, "unknown key", "Enum.KeyCode.None rejected")
	expectError(function() (Premere.parseChord :: any)(123) end, "expected string", "non-string chord")
end

print("chords spec passed")
