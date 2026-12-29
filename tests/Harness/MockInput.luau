--!strict
-- Deterministic offline mock of Roblox's UserInputService for Premere specs.

local roblox = require("@lune/roblox")
local Enum = roblox.Enum
local Vector3 = roblox.Vector3

export type MockSignal = {
	Connect: (self: MockSignal, fn: (...any) -> ()) -> { Connected: boolean, Disconnect: (self: any) -> () },
	Fire: (self: MockSignal, ...any) -> (),
	Count: (self: MockSignal) -> number,
	TotalConnects: number,
	TotalDisconnects: number,
}

export type MockInput = {
	InputBegan: MockSignal,
	InputChanged: MockSignal,
	InputEnded: MockSignal,
	WindowFocusReleased: MockSignal,
	IsKeyDown: (self: MockInput, keyCode: any) -> boolean,
	GetFocusedTextBox: (self: MockInput) -> any,
	SetKeyDown: (self: MockInput, keyCode: any, down: boolean) -> (),
	ClearKeys: (self: MockInput) -> (),
	SetFocusedTextBox: (self: MockInput, box: any) -> (),
	PressKey: (self: MockInput, keyCode: any, gameProcessed: boolean?) -> any,
	PressMouse: (self: MockInput, button: any, x: number?, y: number?, gameProcessed: boolean?) -> any,
	MoveMouse: (self: MockInput, x: number, y: number) -> any,
	ReleaseMouse: (self: MockInput, button: any?, x: number?, y: number?) -> any,
	MakeInput: (inputType: any, keyCode: any?, x: number?, y: number?) -> any,
}

local function newSignal(): MockSignal
	local listeners: { (...any) -> () } = {}
	local sig: any = {
		TotalConnects = 0,
		TotalDisconnects = 0,
	}

	function sig:Connect(fn: (...any) -> ())
		sig.TotalConnects += 1
		table.insert(listeners, fn)
		local conn = { Connected = true }
		function conn:Disconnect()
			if not self.Connected then
				return
			end
			self.Connected = false
			sig.TotalDisconnects += 1
			for i = #listeners, 1, -1 do
				if listeners[i] == fn then
					table.remove(listeners, i)
					break
				end
			end
		end
		return conn
	end

	function sig:Fire(...: any)
		-- Snapshot so listeners disconnecting during dispatch don't skip siblings.
		local snapshot = table.clone(listeners)
		for i = 1, #snapshot do
			snapshot[i](...)
		end
	end

	function sig:Count(): number
		return #listeners
	end

	return sig
end

-- What Roblox reports for a key it cannot identify.
local UNKNOWN_KEY = Enum.KeyCode.None

local MockInput = {}

function MockInput.makeInput(inputType: any, keyCode: any?, x: number?, y: number?): any
	return {
		UserInputType = inputType,
		KeyCode = keyCode or UNKNOWN_KEY,
		Position = Vector3.new(x or 0, y or 0, 0),
	}
end

function MockInput.new(): MockInput
	local downKeys: { [any]: boolean } = {}
	local focusedTextBox: any = nil

	local adapter: any = {
		InputBegan = newSignal(),
		InputChanged = newSignal(),
		InputEnded = newSignal(),
		WindowFocusReleased = newSignal(),
		MakeInput = MockInput.makeInput,
	}

	function adapter:IsKeyDown(keyCode: any): boolean
		return downKeys[keyCode.Value] == true
	end

	function adapter:GetFocusedTextBox(): any
		return focusedTextBox
	end

	function adapter:SetKeyDown(keyCode: any, down: boolean)
		downKeys[keyCode.Value] = if down then true else nil
	end

	function adapter:ClearKeys()
		table.clear(downKeys)
	end

	function adapter:SetFocusedTextBox(box: any)
		focusedTextBox = box
	end

	function adapter:PressKey(keyCode: any, gameProcessed: boolean?): any
		local obj = MockInput.makeInput(Enum.UserInputType.Keyboard, keyCode, 0, 0)
		adapter.InputBegan:Fire(obj, gameProcessed == true)
		return obj
	end

	function adapter:PressMouse(button: any, x: number?, y: number?, gameProcessed: boolean?): any
		local obj = MockInput.makeInput(button, UNKNOWN_KEY, x or 0, y or 0)
		adapter.InputBegan:Fire(obj, gameProcessed == true)
		return obj
	end

	function adapter:MoveMouse(x: number, y: number): any
		local obj = MockInput.makeInput(Enum.UserInputType.MouseMovement, UNKNOWN_KEY, x, y)
		adapter.InputChanged:Fire(obj, false)
		return obj
	end

	function adapter:ReleaseMouse(button: any?, x: number?, y: number?): any
		local obj = MockInput.makeInput(button or Enum.UserInputType.MouseButton1, UNKNOWN_KEY, x or 0, y or 0)
		adapter.InputEnded:Fire(obj, false)
		return obj
	end

	return adapter
end

return MockInput
