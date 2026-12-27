--!strict
-- Each marked line must be reported by the type checker.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Premere = require(ReplicatedStorage.Premere)

local router = Premere.newRouter()
local parsed = Premere.parseChord("Ctrl+S")

local function wrong()
	Premere.parseChord(123) -- error: parseChord expects string
	Premere.formatChord("Ctrl+S") -- error: formatChord expects ParsedChord
	Premere.matchesChord(parsed, "S", {}) -- error: keyCode must be Enum.KeyCode
	Premere.matchesChord(parsed, Enum.KeyCode.S, { ctrl = "yes" }) -- error: modifier flag must be boolean?
	router:Bind(123, function() end) -- error: chord must be string | ParsedChord
	router:Bind("Ctrl+S", "not-a-function") -- error: callback must be function
	router:Bind("Ctrl+S", function() end, { priority = "high" }) -- error: priority must be number
	router:Bind("Ctrl+S", function() end, { enabled = true }) -- error: enabled must be () -> boolean
	router:PushContext(42) -- error: context name must be string
	local badHas: number = router:HasContext("modal") -- error: HasContext returns boolean
	local b = router:Bind("A", function() end)
	b:SetEnabled("yes") -- error: SetEnabled expects boolean
	local badEnabled: string = b:IsEnabled() -- error: IsEnabled returns boolean
	Premere.newCapture({}) -- error: onCapture is required
	Premere.newCapture({ onCapture = function() end, cancelKey = "Esc" }) -- error: cancelKey must be Enum.KeyCode
	local drag = Premere.newDrag({ mouseSlop = "5" }) -- error: mouseSlop must be number
	local badDragging: number = drag:IsDragging() -- error: IsDragging returns boolean
	router:NonExistent() -- error: unknown method on Router
	print(badHas, badEnabled, badDragging)
end

return wrong
