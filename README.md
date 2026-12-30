# Premere

*Premere*, Latin "to press". Fast, strictly typed keyboard chords, priority
action routing, keybind capture, and mouse/touch drag-gesture recognizers for
Roblox and Luau.

Part of [Struere](https://github.com/struere), built to pair cleanly with
[Purgare](https://github.com/struere/purgare),
[Nuntiare](https://github.com/struere/nuntiare), and
[Indicare](https://github.com/struere/indicare). Zero dependencies.

Release: [v0.1.3](https://github.com/struere/premere/releases/tag/v0.1.3) · [Documentation & live demo](https://struere.github.io/premere/)

## Quick start

### Chords & priority action routing

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Premere = require(ReplicatedStorage.Premere)

local router = Premere.newRouter()

-- Higher priority wins; equal priority uses strict LIFO (most-recently bound).
local save = router:Bind("Ctrl+Shift+S", function()
	saveDocument()
end, { priority = 10 })

-- Context-scoped binding: active only while "modal" is on the context stack.
local closeModal = router:Bind("Esc", function()
	closeActiveModal()
end, { context = "modal", priority = 20 })

router:PushContext("modal")
-- ...later:
router:PopContext("modal")

-- Bindings, Routers, Captures, and DragRecognizers all implement :Destroy(),
-- so they pair directly with Purgare scopes.
save:Destroy()
closeModal:Destroy()
router:Destroy()
```

### Pairing with Purgare

```lua
local Premere = require(ReplicatedStorage.Premere)
local Purgare = require(ReplicatedStorage.Purgare)

local router = Premere.newRouter()
local modalScope = Purgare.new()

router:PushContext("modal")
modalScope:Add(function()
	router:PopContext("modal")
end)
modalScope:Add(router:Bind("Esc", function()
	modalScope:Destroy()
end, { context = "modal", priority = 20 }))
```

### Single-shot keybind capture

```lua
local capture = Premere.newCapture({
	allowMouse = true,
	cancelKey = Enum.KeyCode.Escape,
	filter = function(key)
		return key ~= Enum.KeyCode.LeftShift and key ~= Enum.KeyCode.RightShift
	end,
	onCapture = function(key)
		print("Rebound action to:", key)
	end,
	onCancel = function()
		print("Rebind cancelled")
	end,
})

capture:Start()
```

### Unified mouse & touch drag recognizer

```lua
local function follow(state)
	ghost.Position = UDim2.fromOffset(state.position.X / state.scale, state.position.Y / state.scale)
end

local drag = Premere.newDrag({
	mouseSlop = 5,
	touchSlop = 10,
	touchHold = 0.4,
	scale = function()
		return uiScale.Scale
	end,
	onStart = function(state)
		ghost.Visible = true
		follow(state)
	end,
	onMove = follow,
	onEnd = function(state)
		ghost.Visible = false
		dropPayload(state.payload, state.position)
	end,
	onCancel = function()
		ghost.Visible = false
	end,
})

button.InputBegan:Connect(function(input)
	drag:Press(input, itemData)
end)

button.Activated:Connect(function(input)
	if drag:Suppressed(input) then
		return
	end
	selectItem(itemData)
end)
```

## Why Premere

- **Strict chord parsing & canonical formatting.** `parseChord` handles
  `"Ctrl+Shift+S"`, `"Alt+Left"`, `"Esc"`, `"Enter"`, `"Del"`, `"Ins"`,
  `"0"`–`"9"`, punctuation (`","`, `"."`, `"/"`, `"-"`, `"="`), and `"Space"`
  with whitespace tolerance and case-insensitivity, while failing fast on
  duplicate/invalid modifiers or missing keys. `formatChord` always produces a
  round-trippable canonical string.
- **Zero idle overhead.** `Router` connects to `UserInputService.InputBegan`
  lazily on the first `:Bind()` and automatically disconnects when the last
  binding is destroyed. `Capture` connects only while capturing, and
  `DragRecognizer` connects only while a press or drag is active.
- **Deterministic priority + LIFO routing.** Buckets bindings by integer
  `Enum.KeyCode.Value` in pre-sorted descending `(priority, registrationOrder)`
  order, so unbound keys exit in one table lookup and matching keys resolve the
  single winner with zero per-event allocations or sorting.
- **Safe by default.** Ignores keys while a `TextBox` is focused (unless
  `allowInTextBox = true`), ignores `gameProcessed` inputs (unless
  `allowProcessed = true`), and isolates every user callback and predicate with
  `xpcall` + `warn` tracebacks.
- **Touch scroll-friendly drag gestures.** Mouse drags trigger after crossing
  `mouseSlop` (default `5 px`); touch drags wait for `touchHold` (default
  `0.4 s`) and cancel silently if the finger moves past `touchSlop` (default
  `10 px`) before the hold finishes, so `ScrollingFrame` swipes keep working
  naturally. Supports `UIScale` via `scale`, cancels cleanly on `Escape` or
  `WindowFocusReleased`, and exposes click suppression via `:WasDragged()` and
  `:Suppressed(input?)`.
- **Offline testable & strictly typed.** Every stateful constructor accepts an
  injectable `Input` adapter (defaulting to `UserInputService`), compiled with
  `--!native` and `--!optimize 2`, and verified against `luau-lsp 1.70.1`.

## Install

Download `Premere.rbxm` from [the latest release](https://github.com/struere/premere/releases/latest),
or build it yourself with the tools pinned in `rokit.toml`:

```sh
rokit install
lune run tools/verify.luau   # checks everything, then writes both models to build/
```

This produces:
- `build/Premere.rbxm`: minified, with `--!native` and the Luau types kept.
- `build/Premere-source.rbxm`: readable source.

Put it in `ReplicatedStorage` (or anywhere your client code requires it) under
the name `Premere`.

## Documentation

- [docs/API.md](docs/API.md) — full API reference, chord syntax, dispatch rules, and exported types.
- [docs/DESIGN.md](docs/DESIGN.md) — internal layout, dispatch mechanics, drag state machine, and benchmarks.
- [CHANGELOG.md](CHANGELOG.md) — release history.

## Development

The tools are pinned in `rokit.toml` (`rokit install`). Run the same release
gate CI runs:

```sh
lune run tools/verify.luau
```

### Benchmarks

```sh
lune run benchmarks/bench.luau
```

On Windows, pin to performance cores with:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File benchmarks/pinned.ps1 lune run benchmarks/bench.luau
```

### Documentation site

Built with Astro Starlight from the Markdown docs in this repository:

```sh
cd tools/site
npm ci
npm run dev      # live preview
npm run build    # sync docs, build, check links
```

## Licence

MIT. See [LICENSE](LICENSE).
