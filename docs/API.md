# Premere API

- [Module](#module)
- [Chords](#chords)
- [Priority action router](#priority-action-router)
- [Keybind capture](#keybind-capture)
- [Drag recognizer](#drag-recognizer)
- [Input adapter](#input-adapter)
- [Exported types](#exported-types)

## Module

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Premere = require(ReplicatedStorage.Premere)
```

| Member | Meaning |
| --- | --- |
| `Premere.VERSION` | Version string (e.g. `"0.1.1"`). |
| `Premere.parseChord(chord)` | Parses a chord string into a frozen `ParsedChord`. |
| `Premere.formatChord(parsed)` | Formats a `ParsedChord` into its canonical display string. |
| `Premere.matchesChord(chord, keyCode, modifiers)` | Checks whether `keyCode` and `modifiers` exactly match `chord`. |
| `Premere.newRouter(options?)` | Creates a priority action `Router`. |
| `Premere.newCapture(options)` | Creates a single-shot keybind `Capture`. |
| `Premere.newDrag(options?)` | Creates a unified mouse & touch `DragRecognizer`. |

## Chords

### `Premere.parseChord(chord: string): ParsedChord`

Parses a keyboard chord string with grammar `[Modifier+]*Key`:

- **Whitespace-tolerant & case-insensitive:** `"  shift + ctrl + s "` parses identically to `"Ctrl+Shift+S"`.
- **Modifiers (any order, no duplicates):**
  - `Ctrl`: `ctrl`, `control`, `ctl`
  - `Shift`: `shift`
  - `Alt`: `alt`, `option`, `opt`
  - `Meta`: `meta`, `cmd`, `command`, `super`, `win`, `windows`
- **Keys:** every `Enum.KeyCode` item name (except `None`, once called `Unknown`), plus aliases:
  - Digits `"0"`–`"9"` (`Zero`–`Nine`)
  - Punctuation `","`, `"."`, `"/"`, `"-"`, `"="`, `";"`, `"'"`, `"["`, `"]"`, `"\\"`, `` "`" ``, `"plus"`
  - Short names `"esc"`, `"enter"`, `"ret"`, `"del"`, `"ins"`, `"bs"`, `"bksp"`, `"pgup"`, `"pgdn"`, `"pgdown"`, `"spc"`, `"spacebar"`, `"arrowleft"`, `"arrowright"`, `"arrowup"`, `"arrowdown"`
- **Modifier keys as the key:** use the physical key name, such as `"LeftShift"` or `"Ctrl+LeftAlt"`. A router does not count that key as its own modifier, so `"LeftShift"` fires when Shift is pressed alone.
- **Validation:** raises immediately on empty strings, missing keys (`"Ctrl"`, `"Ctrl+"`), empty tokens (`"+S"`, `"Ctrl++S"`), duplicate modifiers (`"Ctrl+Control+S"`), invalid modifiers or multiple keys (`"Foo+S"`, `"A+B"`, `"S+Ctrl"`), or unknown keys (`"None"`, `"Unknown"`, `"NotAKey"`).

Returns a frozen `ParsedChord`:

```lua
{
	key: Enum.KeyCode,
	ctrl: boolean,
	shift: boolean,
	alt: boolean,
	meta: boolean,
	mask: number,      -- bitmask: Ctrl=1, Shift=2, Alt=4, Meta=8
	canonical: string, -- e.g. "Ctrl+Shift+S"
}
```

### `Premere.formatChord(parsed: ParsedChord): string`

Returns the canonical display string with modifier order `Ctrl+Shift+Alt+Meta+<Key>` and human-friendly key names (`"Esc"`, `"Enter"`, `"Del"`, `"Ins"`, `"0"`–`"9"`, punctuation symbols, `"Space"`, etc.). Every formatted string round-trips through `Premere.parseChord`.

### `Premere.matchesChord(chord: string | ParsedChord, keyCode: Enum.KeyCode, modifiers: Modifiers): boolean`

Returns `true` if `keyCode == parsed.key` and all four modifier flags (`ctrl`, `shift`, `alt`, `meta`; omitted fields default to `false`) match exactly. Passing a pre-parsed `ParsedChord` performs zero allocations.

## Priority action router

### `Premere.newRouter(options?: RouterOptions): Router`

Creates a router bound to `options.Input` or `UserInputService` by default. Does **not** connect to `InputBegan` until at least one binding is active.

| Method | Meaning |
| --- | --- |
| `router:Bind(chord, callback, options?)` | Registers `callback` for `chord` (`string \| ParsedChord`) and returns a `Binding`. Lazily connects `InputBegan` when the first binding is added. |
| `router:PushContext(name)` | Pushes a non-empty context name onto the active context stack. Duplicate pushes are reference-counted. |
| `router:PopContext(name?)` | Pops the top context when `name` is omitted, or removes the most-recently pushed occurrence of `name`. Returns the popped name or `nil`. |
| `router:HasContext(name)` | Returns `true` if `name` is currently active on the context stack. |
| `router:GetContext()` | Returns the top context name on the stack, or `nil` if empty. |
| `router:Dispatch(keyCode, modifiers?, gameProcessed?, inTextBox?)` | Programmatically dispatches a key event through the router. Returns `true` if a binding matched and ran. |
| `router:BindingCount()` | Returns the number of live bindings on the router. |
| `router:IsDestroyed()` | Returns `true` after `router:Destroy()`. |
| `router:Destroy()` | Disconnects `InputBegan`, disables and clears all bindings, and seals the router (idempotent). |

### `BindOptions`

| Field | Default | Meaning |
| --- | --- | --- |
| `priority` | `0` | Numeric priority. Higher wins over lower; ties break by most-recently bound (LIFO). |
| `context` | `nil` | When set, binding is eligible only while `router:HasContext(context)` is `true`. |
| `enabled` | `nil` | Optional `() -> boolean` predicate evaluated during dispatch (isolated with `xpcall`). |
| `allowInTextBox` | `false` | When `false`, skipped while `Input:GetFocusedTextBox() ~= nil`. |
| `allowProcessed` | `false` | When `false`, skipped while `gameProcessed == true`. |

### `Binding`

| Member | Meaning |
| --- | --- |
| `binding.Chord` | The frozen `ParsedChord` for this binding. |
| `binding:SetEnabled(enabled)` | Enables or disables the binding without removing it. |
| `binding:IsEnabled()` | Returns `true` if alive and enabled. |
| `binding:Destroy()` | Unbinds from the router (idempotent, Purgare-compatible). Automatically disconnects the router's `InputBegan` listener when the last binding is removed. |

### Dispatch rules

1. Only `Enum.UserInputType.Keyboard` events are considered.
2. Bindings are evaluated in descending `priority`, then descending registration order (LIFO).
3. A binding is eligible only if it is alive, `IsEnabled()`, matches the exact modifier bitmask, passes `gameProcessed` and `TextBox` gating, has its `context` active (if set), and its `enabled()` predicate returns truthy (if set).
4. Only the **first** eligible binding fires per key press. Both `enabled()` predicates and action callbacks are isolated via `xpcall` and report errors via `warn` with tracebacks.

## Keybind capture

### `Premere.newCapture(options: CaptureOptions): Capture`

Single-shot listener that captures the next keyboard key (or mouse button when `allowMouse = true`).

A capture does not hide the key from routers, so a shortcut already bound to it still runs. Turn those bindings off with `:SetEnabled(false)` or a context while the player is choosing a key.

| Option | Default | Meaning |
| --- | --- | --- |
| `onCapture` | *(required)* | `(key: Enum.KeyCode \| Enum.UserInputType) -> ()` called once on capture (error-isolated). |
| `onCancel` | `nil` | `() -> ()` called when cancelled via `cancelKey` or `:Cancel()` while capturing. |
| `cancelKey` | `Enum.KeyCode.Escape` | Key that cancels capture. Set to `Enum.KeyCode.None` to disable key cancellation. |
| `allowMouse` | `false` | When `true`, also accepts `MouseButton1`, `MouseButton2`, and `MouseButton3`. |
| `allowProcessed` | `false` | When `false`, ignores `gameProcessed == true` inputs (except `cancelKey`). |
| `filter` | `nil` | `(key, input) -> boolean` predicate; returning `false` rejects the input and keeps capturing. |
| `Input` | `UserInputService` | Optional injectable input adapter. |

| Method | Meaning |
| --- | --- |
| `capture:Start()` | Begins listening on `InputBegan` (idempotent while capturing). |
| `capture:Cancel()` | Stops listening and fires `onCancel` if currently capturing (no-op when idle). |
| `capture:IsCapturing()` | Returns `true` while actively waiting for input. |
| `capture:Destroy()` | Stops listening and tears down silently without firing `onCancel` (idempotent). |

## Drag recognizer

### `Premere.newDrag<T>(options?: DragOptions<T>): DragRecognizer<T>`

Unified drag recognizer for `MouseButton1` and `Touch`. Connects input listeners lazily on `:Press()` and disconnects all of them when the press ends, cancels, or is destroyed.

| Option | Default | Meaning |
| --- | --- | --- |
| `onStart` | `nil` | `(state: DragState<T>) -> ()` called once when drag activates. |
| `onMove` | `nil` | `(state: DragState<T>) -> ()` called on each subsequent pointer move. |
| `onEnd` | `nil` | `(state: DragState<T>) -> ()` called when the tracked pointer releases while dragging. |
| `onCancel` | `nil` | `(state: DragState<T>) -> ()` called when an active drag is cancelled (`:Cancel()`, `cancelKey`, or `WindowFocusReleased`). |
| `mouseSlop` | `5` | Travel threshold in logical pixels before a `MouseButton1` press starts dragging. |
| `touchSlop` | `10` | Movement threshold in logical pixels that cancels a pending `Touch` hold so scrolling still works. |
| `touchHold` | `0.4` | Hold duration in seconds before a stationary `Touch` starts dragging. |
| `scale` | `nil` | `() -> number` scale multiplier (e.g. `UIScale.Scale`, default `1`). Scales effective screen-pixel slop by `scale` and divides `state.delta` / `state.totalDelta` by `scale`. |
| `cancelKey` | `Enum.KeyCode.Escape` | Key that cancels an active drag. |
| `Input` | `UserInputService` | Optional injectable input adapter. |

### `DragState<T>`

| Field | Type | Meaning |
| --- | --- | --- |
| `input` | `any` | The `InputObject` passed to `:Press()`. |
| `inputType` | `Enum.UserInputType` | `MouseButton1` or `Touch`. |
| `payload` | `T` | The payload passed to `:Press(input, payload)`. |
| `startPosition` | `Vector2` | Initial pointer position in screen pixels. |
| `position` | `Vector2` | Current pointer position in screen pixels. |
| `delta` | `Vector2` | Incremental movement since previous callback, divided by `scale`. Often a fraction of a pixel: `UDim2` offsets are whole pixels, so position objects from `position` or `totalDelta` instead of adding `delta` to an offset. |
| `totalDelta` | `Vector2` | Total movement since `startPosition`, divided by `scale`. |
| `scale` | `number` | Active scale value sampled for this event. |

### `DragRecognizer<T>`

| Method | Meaning |
| --- | --- |
| `drag:Press(input, payload?)` | Begins tracking a `MouseButton1` or `Touch` press. Returns `true` if accepted, `false` if busy or unsupported input type. Resets `WasDragged()` to `false`. |
| `drag:Cancel()` | Cancels a pending press (silently) or active drag (fires `onCancel` and keeps `WasDragged() == true`). |
| `drag:IsDragging()` | Returns `true` while an active drag is in progress. |
| `drag:IsPending()` | Returns `true` while waiting for mouse slop or touch hold. |
| `drag:WasDragged()` | Returns `true` if the current or most recent press became a drag. |
| `drag:Suppressed(input?)` | Helper for `GuiButton.Activated` / click handlers: returns `true` when `WasDragged()` is true and `input` (if provided) matches the dragged pointer. |
| `drag:Destroy()` | Cancels timers, disconnects all listeners, clears references, and seals the recognizer (idempotent). |

## Input adapter

`RouterOptions`, `CaptureOptions`, and `DragOptions` accept `Input?: UserInputService | InputAdapter`. Any table implementing the subset of `UserInputService` signals/methods needed (`InputBegan`, `InputChanged`, `InputEnded`, `WindowFocusReleased`, `IsKeyDown`, `GetFocusedTextBox`) can be injected for deterministic offline testing.

## Exported types

- `Modifiers`
- `ParsedChord`
- `InputConnection`
- `InputSignal`
- `InputAdapter`
- `BindOptions`
- `Binding`
- `RouterOptions`
- `Router`
- `CaptureKey`
- `CaptureOptions`
- `Capture`
- `DragState<T = any>`
- `DragOptions<T = any>`
- `DragRecognizer<T = any>`
- `Premere`
