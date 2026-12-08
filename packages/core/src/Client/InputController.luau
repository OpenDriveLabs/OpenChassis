--!strict

local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local DriveTypes = require("./DriveTypes")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune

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

local function handleToggleKeys(input: InputObject, state: DriveState, tune: VehicleTune)
	local ctrl = tune.Controls
	local key = input.KeyCode
	local isBegin = input.UserInputState == Enum.UserInputState.Begin
	local isEnd = input.UserInputState == Enum.UserInputState.End
	local inp = state.input

	if
		(
			key == ctrl.ContlrShiftDown
			or (inp.mouseSteerActive and key == ctrl.MouseShiftDown)
			or ((not inp.mouseSteerActive) and key == ctrl.ShiftDown)
		)
		and ((state.isOn and ((state.transMode == "Auto" and state.gear <= 1) and tune.AutoShiftVers == "New") or state.transMode == "Semi") or state.transMode == "Manual")
		and isBegin
	then
		inp.shiftDownQueued = true
	elseif
		(
			key == ctrl.ContlrShiftUp
			or (inp.mouseSteerActive and key == ctrl.MouseShiftUp)
			or ((not inp.mouseSteerActive) and key == ctrl.ShiftUp)
		)
		and ((state.isOn and ((state.transMode == "Auto" and state.gear < 1) and tune.AutoShiftVers == "New") or state.transMode == "Semi") or state.transMode == "Manual")
		and isBegin
	then
		inp.shiftUpQueued = true
	elseif
		(
			key == ctrl.ContlrClutch
			or (inp.mouseSteerActive and key == ctrl.MouseClutch)
			or ((not inp.mouseSteerActive) and key == ctrl.Clutch)
		) and state.transMode == "Manual"
	then
		if isBegin then
			state.clutchPressing = true
			state.playerClutch = true
			inp.clutchHeld = true
		elseif isEnd then
			state.clutchPressing = false
			state.playerClutch = false
			inp.clutchHeld = false
		end
	elseif
		key == ctrl.ContlrPBrake
		or (inp.mouseSteerActive and key == ctrl.MousePBrake)
		or ((not inp.mouseSteerActive) and key == ctrl.PBrake)
	then
		if isBegin then
			state.pBrake = not state.pBrake
		elseif isEnd and state.velocity.Magnitude > 5 then
			state.pBrake = false
		end
	elseif (key == ctrl.ContlrToggleTMode or key == ctrl.ToggleTransMode) and isBegin then
		local idx = table.find(tune.TransModes, state.transMode) or 1
		idx = (idx % #tune.TransModes) + 1
		state.transMode = tune.TransModes[idx]
	elseif key == ctrl.ToggleMouseDrive and isEnd then
		inp.mouseSteerActive = not inp.mouseSteerActive
		inp.rawThrottle = 0
		inp.rawBrake = 0
		inp.steerTarget = 0
	elseif
		tune.TCSEnabled
		and state.isOn
		and (key == ctrl.ToggleTCS or key == ctrl.ContlrToggleTCS)
		and isEnd
	then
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
	elseif
		tune.ABSEnabled
		and state.isOn
		and (key == ctrl.ToggleABS or key == ctrl.ContlrToggleABS)
		and isEnd
	then
		state.absEnabled = not state.absEnabled
	elseif
		tune.CSEnabled
		and state.isOn
		and (key == ctrl.ToggleCS or key == ctrl.ContlrToggleCS)
		and isEnd
	then
		state.csEnabled = not state.csEnabled
	end
end

local function handleDrivingAxes(input: InputObject, state: DriveState, tune: VehicleTune)
	local ctrl = tune.Controls
	local key = input.KeyCode
	local isBegin = input.UserInputState == Enum.UserInputState.Begin
	local inp = state.input

	local throttleMatch = (
		not inp.mouseSteerActive and (key == ctrl.Throttle or key == ctrl.Throttle2)
	) or (inp.mouseSteerActive and isMouseBindingMatch(input, ctrl.MouseThrottle))
	local brakeMatch = ((not inp.mouseSteerActive) and (key == ctrl.Brake or key == ctrl.Brake2))
		or (inp.mouseSteerActive and isMouseBindingMatch(input, ctrl.MouseBrake))

	if throttleMatch then
		inp.rawThrottle = if isBegin then 1 else 0
	elseif brakeMatch then
		inp.rawBrake = if isBegin then 1 else 0
	elseif (not inp.mouseSteerActive) and (key == ctrl.SteerLeft or key == ctrl.SteerLeft2) then
		if isBegin then
			inp.steerTarget = -1
			inp.steerLeftHeld = true
		else
			inp.steerTarget = if inp.steerRightHeld then 1 else 0
			inp.steerLeftHeld = false
		end
	elseif (not inp.mouseSteerActive) and (key == ctrl.SteerRight or key == ctrl.SteerRight2) then
		if isBegin then
			inp.steerTarget = 1
			inp.steerRightHeld = true
		else
			inp.steerTarget = if inp.steerLeftHeld then -1 else 0
			inp.steerRightHeld = false
		end
	end

	if string.find(input.UserInputType.Name, "Gamepad") ~= nil then
		if key == ctrl.ContlrSteer then
			if input.Position.X >= 0 then
				local dz = math.min(0.99, tune.Peripherals.ControlRDZone / 100)
				inp.steerTarget = if math.abs(input.Position.X) > dz
					then (input.Position.X - dz) / (1 - dz)
					else 0
			else
				local dz = math.min(0.99, tune.Peripherals.ControlLDZone / 100)
				inp.steerTarget = if math.abs(input.Position.X) > dz
					then (input.Position.X + dz) / (1 - dz)
					else 0
			end
		elseif key == ctrl.ContlrThrottle then
			inp.rawThrottle = math.max(0, input.Position.Z)
		elseif key == ctrl.ContlrBrake then
			inp.rawBrake = math.max(0, input.Position.Z)
		end
	end
end

function InputController.connect(state: DriveState, tune: VehicleTune): () -> ()
	local connections: { RBXScriptConnection } = {}
	local chatConfig = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")

	local function onInput(input: InputObject, _gameProcessed: boolean)
		local chatFocused = chatConfig ~= nil and chatConfig.IsFocused
		if chatFocused or UserInputService:GetFocusedTextBox() ~= nil then
			state.input.rawThrottle = 0
			state.input.rawBrake = 0
			state.input.steerTarget = 0
			return
		end

		handleToggleKeys(input, state, tune)
		handleDrivingAxes(input, state, tune)
	end

	local function onLastInputChanged(inputType: Enum.UserInputType)
		state.input.lastInputGamepad = string.find(inputType.Name, "Gamepad") ~= nil
		state.input.lastInputMobile = inputType == Enum.UserInputType.Touch
	end

	onLastInputChanged(UserInputService:GetLastInputType())
	table.insert(connections, UserInputService.InputBegan:Connect(onInput))
	table.insert(connections, UserInputService.InputChanged:Connect(onInput))
	table.insert(connections, UserInputService.InputEnded:Connect(onInput))
	table.insert(connections, UserInputService.LastInputTypeChanged:Connect(onLastInputChanged))

	return function()
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
	end
end

return table.freeze(InputController)
