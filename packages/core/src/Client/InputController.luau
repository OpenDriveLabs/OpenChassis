--!strict

local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local DriveTypes = require("./DriveTypes")
local InputActionRig = require("./InputActionRig")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune
type InputActionRigHandle = InputActionRig.InputActionRigHandle

local InputController = {}

local function isMouseBindingMatch(
	input: InputObject,
	binding: Enum.UserInputType | Enum.KeyCode
): boolean
	if
		(binding :: EnumItem) == Enum.UserInputType.MouseButton1
		or (binding :: EnumItem) == Enum.UserInputType.MouseButton2
	then
		return (input.UserInputType :: EnumItem) == (binding :: EnumItem)
	end
	return (input.KeyCode :: EnumItem) == (binding :: EnumItem)
end

local function connectActionSignals(
	rig: InputActionRigHandle,
	state: DriveState,
	tune: VehicleTune,
	connections: { RBXScriptConnection }
)
	local function hookAction(
		name: string,
		onPressed: (() -> ())?,
		onReleased: (() -> ())?,
		onChanged: ((val: any) -> ())?
	)
		local action = rig.getAction(name)
		if action == nil then
			return
		end
		if onPressed ~= nil then
			table.insert(connections, action.Pressed:Connect(onPressed))
		end
		if onReleased ~= nil then
			table.insert(connections, action.Released:Connect(onReleased))
		end
		if onChanged ~= nil then
			table.insert(connections, action.StateChanged:Connect(onChanged))
		end
	end

	hookAction("Throttle", nil, nil, function(val: any)
		if not state.input.mouseSteerActive and typeof(val) == "number" then
			state.input.rawThrottle = math.clamp(val, 0, 1)
		end
	end)

	hookAction("Brake", nil, nil, function(val: any)
		if not state.input.mouseSteerActive and typeof(val) == "number" then
			state.input.rawBrake = math.clamp(val, 0, 1)
		end
	end)

	hookAction("Steer", nil, nil, function(val: any)
		if not state.input.mouseSteerActive and typeof(val) == "number" then
			state.input.steerTarget = math.clamp(val, -1, 1)
		end
	end)

	hookAction("ShiftUp", function()
		if
			(
				state.isOn
					and ((state.transMode == "Auto" and state.gear < 1) and tune.AutoShiftVers == "New")
				or state.transMode == "Semi"
			) or state.transMode == "Manual"
		then
			state.input.shiftUpQueued = true
		end
	end)

	hookAction("ShiftDown", function()
		if
			(
				state.isOn
					and ((state.transMode == "Auto" and state.gear <= 1) and tune.AutoShiftVers == "New")
				or state.transMode == "Semi"
			) or state.transMode == "Manual"
		then
			state.input.shiftDownQueued = true
		end
	end)

	hookAction("Clutch", function()
		if state.transMode == "Manual" then
			state.clutchPressing = true
			state.playerClutch = true
			state.input.clutchHeld = true
		end
	end, function()
		state.clutchPressing = false
		state.playerClutch = false
		state.input.clutchHeld = false
	end)

	hookAction("PBrake", function()
		state.pBrake = not state.pBrake
	end, function()
		if state.velocity.Magnitude > 5 then
			state.pBrake = false
		end
	end)

	hookAction("ToggleTransMode", function()
		local idx = table.find(tune.TransModes, state.transMode) or 1
		idx = (idx % #tune.TransModes) + 1
		state.transMode = tune.TransModes[idx]
	end)

	hookAction("ToggleMouseDrive", nil, function()
		state.input.mouseSteerActive = not state.input.mouseSteerActive
		state.input.rawThrottle = 0
		state.input.rawBrake = 0
		state.input.steerTarget = 0
	end)

	hookAction("ToggleTCS", nil, function()
		if not (tune.TCSEnabled and state.isOn) then
			return
		end
		if tune.ESCEnabled then
			if state.tcsEnabled and state.escEnabled then
				state.escEnabled = false
			elseif state.tcsEnabled and not state.escEnabled then
				state.tcsEnabled = false
			else
				state.tcsEnabled = true
				state.escEnabled = true
			end
		else
			state.tcsEnabled = not state.tcsEnabled
		end
	end)

	hookAction("ToggleABS", nil, function()
		if tune.ABSEnabled and state.isOn then
			state.absEnabled = not state.absEnabled
		end
	end)

	hookAction("ToggleCS", nil, function()
		if tune.CSEnabled and state.isOn then
			state.csEnabled = not state.csEnabled
		end
	end)
end

function InputController.connect(
	state: DriveState,
	tune: VehicleTune
): (() -> (), InputActionRigHandle)
	local connections: { RBXScriptConnection } = {}
	local rig = InputActionRig.create(tune, nil)
	local chatConfig = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")

	local function refreshFocusGate()
		local chatFocused = chatConfig ~= nil and chatConfig.IsFocused
		local blocked = chatFocused or UserInputService:GetFocusedTextBox() ~= nil
		rig.setEnabled(not blocked)
		if blocked then
			state.input.rawThrottle = 0
			state.input.rawBrake = 0
			state.input.steerTarget = 0
		end
	end

	connectActionSignals(rig, state, tune, connections)

	local function onMouseInput(input: InputObject)
		if not state.input.mouseSteerActive then
			return
		end
		local isBegin = input.UserInputState == Enum.UserInputState.Begin
		if isMouseBindingMatch(input, tune.Controls.MouseThrottle) then
			state.input.rawThrottle = if isBegin then 1 else 0
		elseif isMouseBindingMatch(input, tune.Controls.MouseBrake) then
			state.input.rawBrake = if isBegin then 1 else 0
		end
	end

	local function onLastInputChanged(inputType: Enum.UserInputType)
		state.input.lastInputGamepad = string.find(inputType.Name, "Gamepad") ~= nil
		state.input.lastInputMobile = inputType == Enum.UserInputType.Touch
	end

	onLastInputChanged(UserInputService:GetLastInputType())
	table.insert(connections, UserInputService.TextBoxFocused:Connect(refreshFocusGate))
	table.insert(connections, UserInputService.TextBoxFocusReleased:Connect(refreshFocusGate))
	if chatConfig ~= nil then
		table.insert(
			connections,
			chatConfig:GetPropertyChangedSignal("IsFocused"):Connect(refreshFocusGate)
		)
	end
	table.insert(connections, UserInputService.InputBegan:Connect(onMouseInput))
	table.insert(connections, UserInputService.InputEnded:Connect(onMouseInput))
	table.insert(connections, UserInputService.LastInputTypeChanged:Connect(onLastInputChanged))

	local function disconnect()
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
		rig.destroy()
	end

	return disconnect, rig
end

return table.freeze(InputController)
