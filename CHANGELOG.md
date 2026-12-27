# Changelog

All notable changes to Premere are documented here.

## 0.1.0 - 26 December 2026

Initial release of Premere, part of [Struere](https://github.com/struere).

### Highlights
- **Zero-dependency single-file module (`src/init.luau`):** `--!native` and `--!optimize 2`, strictly typed public exports checked by `luau-lsp 1.70.1`.
- **Keyboard chords:** `parseChord`, `formatChord`, and `matchesChord` with whitespace tolerance, case-insensitivity, full `Enum.KeyCode` + digit/punctuation/short-name aliases, canonical round-trippable formatting, bitmask matching, and fail-fast rejection of malformed or duplicate modifiers and missing keys.
- **Priority action router:** `newRouter` with injectable `Input` adapter, pre-sorted integer `KeyCode.Value` buckets, priority + LIFO tie-breaking, reference-counted context stack (`PushContext`, `PopContext`, `HasContext`, `GetContext`), `TextBox` and `gameProcessed` gating, dynamic `enabled` predicates, `xpcall` + `warn` error isolation, lazy `InputBegan` connect/auto-disconnect, and Purgare-compatible `:Destroy()` handles.
- **Keybind capture:** `newCapture` single-shot key and optional mouse button capture with `cancelKey` (default `Escape`), custom `filter`, `allowProcessed`, lazy connection lifecycle, and error isolation.
- **Unified mouse & touch drag recognizer:** `newDrag` supporting `MouseButton1` travel slop (`mouseSlop` default `5 px`), `Touch` hold-to-drag (`touchSlop` default `10 px`, `touchHold` default `0.4 s`, silently yielding to scroll on early swipe), `UIScale`-aware `scale` multiplier, `Escape` and `WindowFocusReleased` cancellation, click suppression (`WasDragged` / `Suppressed`), and clean teardown.
- **Release verification & benchmarks:** full specs (`chords`, `router`, `capture_and_drag`), strict type fixtures (`0` errors on valid, `17/17` on invalid), Darklua minification, Argon `.rbxm` models, and microbenchmarks (`benchmarks/bench.luau`).
