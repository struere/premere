# Premere Design & Performance

Premere is a single-file, zero-dependency Luau input module (`src/init.luau`)
built for [Struere](https://github.com/struere) to pair cleanly with
[Purgare](https://github.com/struere/purgare),
[Nuntiare](https://github.com/struere/nuntiare), and
[Indicare](https://github.com/struere/indicare).

## Architecture

### 1. Zero-Table Chord Parsing & Bitmask Matching
- `parseChord` scans the chord string with `string.find(chord, "+", pos, true)`
  and byte-level ASCII whitespace trimming (`string.byte <= 32`) instead of
  `string.split` or regex captures, avoiding intermediate token array
  allocations.
- Modifiers are packed into a 4-bit integer mask (`Ctrl = 1`, `Shift = 2`,
  `Alt = 4`, `Meta = 8`) and checked for duplicates via `bit32.band`.
- Returned `ParsedChord` tables are frozen via `table.freeze` with their
  pre-computed `canonical` string, so `formatChord` returns in O(1) without
  allocating on frozen chords.
- All `Enum.KeyCode` lookups use integer `EnumItem.Value` keys for
  `CANONICAL_KEY_NAME` and router buckets. Every `Enum.KeyCode` item has a
  unique integer `Value` (262 distinct values), avoiding userdata hash overhead
  and working identically across Roblox Studio and Lune's `@lune/roblox`
  runtime (where boxed `EnumItem` userdata are equal via `__eq` but do not
  share table-key identity).

### 2. Pre-Sorted Key-Bucket Priority Router
- `Router` stores bindings in `_byKey[keyCode.Value]`, with each bucket kept in
  strictly sorted descending `(priority, registrationOrder)` order on `:Bind()`.
- On `InputBegan`:
  1. Non-keyboard inputs exit immediately.
  2. Unbound keys miss `_byKey[keyCode.Value]` in a single integer table lookup
     before calling `IsKeyDown` or `GetFocusedTextBox`, keeping typing and
     movement overhead near zero.
  3. Bound keys read the modifier bitmask and `GetFocusedTextBox()` once, then
     scan the small per-key bucket from index `1`. The first eligible binding
     is guaranteed to be the highest-priority / most-recently-bound winner, so
     dispatch performs zero allocations and zero sorting.
- Context membership uses both `_contextStack` (preserving exact push order for
  unnamed `:PopContext()` and `:GetContext()`) and `_contextCounts` (O(1)
  reference-counted `:HasContext()` checks during dispatch).
- `InputBegan` is connected lazily when `_bindingCount` transitions `0 -> 1`
  and disconnected immediately on `1 -> 0` or `:Destroy()`.

### 3. Single-Shot Capture & Drag State Machine
- `Capture` disconnects `InputBegan` **before** invoking `onCapture` or
  `onCancel`, allowing callbacks to re-arm `:Start()` safely and preventing
  double-delivery even if a callback throws.
- `DragRecognizer` uses a 3-state machine (`IDLE = 0`, `PENDING = 1`,
  `DRAGGING = 2`) with a monotonic `_session` guard:
  - **Mouse (`MouseButton1`):** transitions `PENDING -> DRAGGING` once squared
    pointer displacement reaches `(mouseSlop * scale)^2` (avoiding `math.sqrt`
    on every move).
  - **Touch (`Touch`):** starts a `task.delay(touchHold, ...)` timer while
    `PENDING`. If the tracked finger's squared displacement exceeds
    `(touchSlop * scale)^2` before the timer completes, the press resets
    silently to `IDLE` and cancels the timer, letting `ScrollingFrame` swipes
    work seamlessly. Other simultaneous touch fingers are ignored because
    tracking matches the exact touch `InputObject`.
  - **Session guard:** incrementing `_session` on every press, end, cancel, and
    destroy guarantees stale `task.delay` threads can never promote an old or
    cancelled press.
  - **Click suppression:** `_wasDragged` and `_suppressedInput` remain set
    after drag end or cancellation until the next `:Press()`, letting
    `GuiButton.Activated` listeners suppress accidental clicks via
    `drag:Suppressed(input)`.

### 4. Error Isolation & Purgare Compatibility
- Every user callback and predicate (`Bind` callback, `Bind` `enabled`
  predicate, `Capture` `onCapture`/`onCancel`/`filter`, `DragRecognizer`
  `onStart`/`onMove`/`onEnd`/`onCancel`/`scale`) executes inside `xpcall` with
  a traceback handler and reports failures via `warn` without stranding
  connections or internal state.
- `Binding`, `Router`, `Capture`, and `DragRecognizer` all expose idempotent
  `:Destroy()` methods so they drop directly into `Purgare:Add(...)`.

### Native code & rejected experiments

- The compiler skips none of Premere's 62 functions and reports no lowering errors. The module body uses compact name-pair strings and a single `GetEnumItems()` pass, which keeps its native code at 35.3 KB instead of 89.9 KB with inlined `pcall` closures.
- Intermediate table-literal alias/canonical refactor (`p_table`): rejected in favour of the compact pair strings (`p_str`) because it left `[top level]` at 44.3 KB (native total import 24.61 ms, +113 KiB heap vs 22.07 ms, +108 KiB).
- Native speedup gate (`Native.check`): not added because Premere's hot paths are string parsing, table lookups, and callbacks (~1.3×–2.0× native speedup), too small for a non-flaky threshold.

## Benchmarks

Measured with [benchmarks/bench.luau](../benchmarks/bench.luau) under Lune
`0.10.4` (interpreted mode, median of 11 rounds, 2 warmup rounds, 32 bindings
registered on the router including stacked priorities and an inactive modal
context):

| Benchmark | Median ns/op | Throughput |
| --- | ---: | ---: |
| `parseChord (8 chords rotating)` | 2511.4 ns | 398,181 ops/s |
| `matchesChord (ParsedChord, hit)` | 439.4 ns | 2,275,763 ops/s |
| `matchesChord (ParsedChord, miss)` | 420.8 ns | 2,376,223 ops/s |
| `router:Dispatch (32 binds, hit)` | 782.9 ns | 1,277,244 ops/s |
| `router:Dispatch (32 binds, miss)` | 348.5 ns | 2,869,375 ops/s |
| `router InputBegan (32 binds, hit)` | 3564.9 ns | 280,512 ops/s |
| `router InputBegan (32 binds, miss)` | 574.1 ns | 1,741,924 ops/s |

*Note:* `router InputBegan (hit)` includes Lune's mock `IsKeyDown` checks across
modifier keys; `router InputBegan (miss)` short-circuits before reading any
modifier state or `GetFocusedTextBox()`.
