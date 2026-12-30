# Changelog

All notable changes to Premere are documented here.

## 0.1.4 - 29 December 2026

### Changed
- A key press that matches a binding is about 1.4 times as fast as in 0.1.3 native and 1.25 times interpreted, in Lune with a mock input. The fix there for twin modifier keys compared the pressed key with every modifier; now only held ones are compared.

## 0.1.3 - 29 December 2026

### Fixed
- When an `enabled` predicate destroyed its own binding and one ahead of it, the key press skipped the next eligible binding.
- Pressing one Shift, Ctrl, Alt or Meta key while its twin was held ignored the twin, so `"LeftShift"` fired in place of `"Shift+LeftShift"`.
- `Bind` accepted an infinite `priority`, though its error asks for a finite number.

## 0.1.2 - 29 December 2026

### Fixed
- Roblox renamed `Enum.KeyCode.Unknown` to `None`, which Premere did not recognise. `Capture` could save an unidentified key as a binding, `parseChord("None")` was accepted, and setting `cancelKey` to the unknown key let an unidentified key cancel a capture or drag. Premere now finds the key by its value, so it works under either name.

### Changed
- Tests run on Lune 0.11.2, whose Luau is much closer to Roblox's. The shared test files come from [Discere](https://github.com/struere/discere) and are pinned in `discere.json`.

## 0.1.1 - 29 December 2026

### Changed
- **Smaller module load (`src/init.luau`):** one `GetEnumItems()` pass and compact name-pair strings replace 91 load-time `pcall` closures. Native code for the module body dropped from 89.9 KB to 35.3 KB, and for the whole module from 335 KB to 293 KB. Native import is 9-14% faster and interpreted import about 5% (two sets of fresh processes). The key tables are identical.
- **Error locations (`src/init.luau`):** every public validation error names the caller's file and line, including bad chord strings passed to `Router:Bind` and `matchesChord`, which used to name a line inside Premere. Messages are unchanged.
- **Native benchmark & faster gate:** `benchmarks/bench.luau` passes globals as parameters in native mode so Lune enables codegen instead of silently falling back to the interpreter when `environment` is set. `Gate.watchdog()` uses a cancellable `task.wait(0.05)` loop instead of `task.delay(5, ...)`.
- **Tests:** added `tests/Spec/errors.spec.luau` (caller file and line checks in both modes, plus `Bind`/`Start` failure atomicity), router callback/predicate reentrancy specs, reentrant `scale()` specs, and a mocked stale `task.delay` session-guard spec.

### Fixed
- A binding whose predicate disables it, or leaves its context, no longer fires for that press. A `Capture` restarted from its own filter ignores the earlier run.
- `Router:Bind` undoes the binding if `InputBegan` is missing or `Connect` throws, and handles a custom adapter whose `Connect` binds, destroys the router or fires at once. This adds about 0.2 µs to a router's first `Bind`.
- `Capture:Start` no longer stays capturing if `Connect` throws, and disconnects if the capture finished, was cancelled or was restarted during `Connect`.
- A `scale()` callback that cancels, destroys or restarts the drag can no longer start, move, end or cancel it with stale state. Before, a touch drag could get stuck and refuse every later press.
- `Press` no longer leaves the drag pending when it fails because `task.delay` is unavailable.

## 0.1.0 - 26 December 2026

Initial release of Premere, part of [Struere](https://github.com/struere).

### Highlights
- **Zero-dependency single-file module (`src/init.luau`):** `--!native` and `--!optimize 2`, strictly typed public exports checked by `luau-lsp 1.70.1`.
- **Keyboard chords:** `parseChord`, `formatChord`, and `matchesChord` with whitespace tolerance, case-insensitivity, full `Enum.KeyCode` + digit/punctuation/short-name aliases, canonical round-trippable formatting, bitmask matching, and fail-fast rejection of malformed or duplicate modifiers and missing keys.
- **Priority action router:** `newRouter` with injectable `Input` adapter, pre-sorted integer `KeyCode.Value` buckets, priority + LIFO tie-breaking, reference-counted context stack (`PushContext`, `PopContext`, `HasContext`, `GetContext`), `TextBox` and `gameProcessed` gating, dynamic `enabled` predicates, `xpcall` + `warn` error isolation, lazy `InputBegan` connect/auto-disconnect, and Purgare-compatible `:Destroy()` handles.
- **Keybind capture:** `newCapture` single-shot key and optional mouse button capture with `cancelKey` (default `Escape`), custom `filter`, `allowProcessed`, lazy connection lifecycle, and error isolation.
- **Unified mouse & touch drag recognizer:** `newDrag` supporting `MouseButton1` travel slop (`mouseSlop` default `5 px`), `Touch` hold-to-drag (`touchSlop` default `10 px`, `touchHold` default `0.4 s`, silently yielding to scroll on early swipe), `UIScale`-aware `scale` multiplier, `Escape` and `WindowFocusReleased` cancellation, click suppression (`WasDragged` / `Suppressed`), and clean teardown.
- **Release verification & benchmarks:** full specs (`chords`, `router`, `capture_and_drag`), strict type fixtures (`0` errors on valid, `17/17` on invalid), Darklua minification, Argon `.rbxm` models, and microbenchmarks (`benchmarks/bench.luau`).
