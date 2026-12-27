--!strict
-- Must type-check with no errors.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Premere = require(ReplicatedStorage.Premere)

local mod: Premere.Premere = Premere
local version: string = mod.VERSION

-- Chords & Modifiers
local mods: Premere.Modifiers = { ctrl = true, shift = true }
local parsed: Premere.ParsedChord = Premere.parseChord("Ctrl+Shift+S")
local formatted: string = Premere.formatChord(parsed)
local matchedParsed: boolean = Premere.matchesChord(parsed, Enum.KeyCode.S, mods)
local matchedStr: boolean = Premere.matchesChord("Alt+Left", Enum.KeyCode.Left, { alt = true })
print(version, formatted, matchedParsed, matchedStr)

-- Router with default UserInputService, explicit UserInputService, and custom InputAdapter
local defaultRouter: Premere.Router = Premere.newRouter()
local uisOpts: Premere.RouterOptions = { Input = UserInputService }
local uisRouter: Premere.Router = Premere.newRouter(uisOpts)

local customAdapter: Premere.InputAdapter = {
	InputBegan = {
		Connect = function(_self, _fn)
			return { Disconnect = function() end }
		end,
	},
	IsKeyDown = function(_self, _keyCode: Enum.KeyCode): boolean
		return false
	end,
	GetFocusedTextBox = function(_self)
		return nil
	end,
}
local mockRouter: Premere.Router = Premere.newRouter({ Input = customAdapter })

local bindOpts: Premere.BindOptions = {
	enabled = function(): boolean
		return true
	end,
	context = "editor",
	priority = 10,
	allowInTextBox = false,
	allowProcessed = false,
}
local binding: Premere.Binding = defaultRouter:Bind("Ctrl+Shift+S", function() end, bindOpts)
local bindingFromParsed: Premere.Binding = uisRouter:Bind(parsed, function() end)
binding:SetEnabled(false)
local enabled: boolean = binding:IsEnabled()
local chordKey: Enum.KeyCode = binding.Chord.key
binding:Destroy()
bindingFromParsed:Destroy()

defaultRouter:PushContext("editor")
local hasCtx: boolean = defaultRouter:HasContext("editor")
local curCtx: string? = defaultRouter:GetContext()
local poppedCtx: string? = defaultRouter:PopContext("editor")
local dispatched: boolean = defaultRouter:Dispatch(Enum.KeyCode.S, mods, false, false)
local count: number = defaultRouter:BindingCount()
local destroyed: boolean = defaultRouter:IsDestroyed()
defaultRouter:Destroy()
uisRouter:Destroy()
mockRouter:Destroy()
print(enabled, chordKey, hasCtx, curCtx, poppedCtx, dispatched, count, destroyed)

-- Capture
local captureOpts: Premere.CaptureOptions = {
	onCapture = function(key: Premere.CaptureKey)
		print(key)
	end,
	onCancel = function() end,
	cancelKey = Enum.KeyCode.Escape,
	allowMouse = true,
	filter = function(key: Premere.CaptureKey, _input: any): boolean
		return key ~= Enum.KeyCode.LeftShift
	end,
	Input = UserInputService,
}
local capture: Premere.Capture = Premere.newCapture(captureOpts)
capture:Start()
local capturing: boolean = capture:IsCapturing()
capture:Cancel()
capture:Destroy()
print(capturing)

-- DragRecognizer (generic payload T)
type ItemPayload = { id: string }
local dragOpts: Premere.DragOptions<ItemPayload> = {
	onStart = function(state: Premere.DragState<ItemPayload>)
		local id: string = state.payload.id
		local delta: Vector2 = state.totalDelta
		print(id, delta.X, state.scale)
	end,
	onMove = function(state: Premere.DragState<ItemPayload>)
		print(state.delta.Y)
	end,
	onEnd = function(state: Premere.DragState<ItemPayload>)
		print(state.position)
	end,
	onCancel = function(state: Premere.DragState<ItemPayload>)
		print(state.startPosition)
	end,
	mouseSlop = 5,
	touchSlop = 10,
	touchHold = 0.4,
	scale = function(): number
		return 1
	end,
	Input = UserInputService,
}
local drag: Premere.DragRecognizer<ItemPayload> = Premere.newDrag(dragOpts)
local accepted: boolean = drag:Press({}, { id = "sword" })
local dragging: boolean = drag:IsDragging()
local pending: boolean = drag:IsPending()
local wasDragged: boolean = drag:WasDragged()
local suppressed: boolean = drag:Suppressed()
drag:Cancel()
drag:Destroy()
print(accepted, dragging, pending, wasDragged, suppressed)

return Premere
