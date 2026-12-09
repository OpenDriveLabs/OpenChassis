--!strict

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local TuneTypes = require("../Shared/TuneTypes")

type VehicleTune = TuneTypes.VehicleTune

export type InputActionRigHandle = {
	getContext: () -> InputContext,
	getAction: (name: string) -> InputAction?,
	addAction: (
		name: string,
		actionType: Enum.InputActionType,
		keyCode: Enum.KeyCode?
	) -> InputAction,
	rebind: (actionName: string, keyCode: Enum.KeyCode) -> boolean,
	setEnabled: (enabled: boolean) -> (),
	readAxes: () -> (number, number, number),
	destroy: () -> (),
}

local InputActionRig = {}

local function resolveParent(parentOverride: Instance?): Instance
	if parentOverride ~= nil then
		return parentOverride
	end
	local localPlayer = Players.LocalPlayer
	return if localPlayer ~= nil then localPlayer else Workspace
end

local function isKeyCode(item: any): boolean
	return typeof(item) == "EnumItem" and (item :: EnumItem).EnumType == Enum.KeyCode
end

local function createKeyBinding(
	action: InputAction,
	name: string,
	keyCode: any,
	deadzoneMin: number?
): InputBinding?
	if not isKeyCode(keyCode) then
		return nil
	end
	local binding = Instance.new("InputBinding")
	binding.Name = name
	binding.KeyCode = keyCode :: Enum.KeyCode
	if deadzoneMin ~= nil and deadzoneMin > 0 then
		binding.Deadzone = NumberRange.new(deadzoneMin, 1)
	end
	binding.Parent = action
	return binding
end

local function createAxis1DBinding(
	action: InputAction,
	name: string,
	upKey: any,
	downKey: any
): InputBinding
	local binding = Instance.new("InputBinding")
	binding.Name = name
	if isKeyCode(upKey) then
		binding.Up = upKey :: Enum.KeyCode
	end
	if isKeyCode(downKey) then
		binding.Down = downKey :: Enum.KeyCode
	end
	binding.Parent = action
	return binding
end

function InputActionRig.create(tune: VehicleTune, parentOverride: Instance?): InputActionRigHandle
	local ctrl = tune.Controls
	local context = Instance.new("InputContext")
	context.Name = "OpenChassisDriving"
	context.Priority = 1000
	context.Enabled = true
	context.Parent = resolveParent(parentOverride)

	local actions: { [string]: InputAction } = {}

	local function addActionInternal(
		name: string,
		actionType: Enum.InputActionType,
		defaultKey: Enum.KeyCode?
	): InputAction
		local existing: InputAction? = actions[name]
		if existing ~= nil then
			return existing
		end
		local action = Instance.new("InputAction")
		action.Name = name
		action.Type = actionType
		action.Enabled = true
		action.Parent = context
		actions[name] = action
		if defaultKey ~= nil then
			createKeyBinding(action, "Primary", defaultKey, nil)
		end
		return action
	end

	local throttle = addActionInternal("Throttle", Enum.InputActionType.Direction1D, nil)
	createKeyBinding(throttle, "Key1", ctrl.Throttle, nil)
	createKeyBinding(throttle, "Key2", ctrl.Throttle2, nil)
	createKeyBinding(throttle, "Gamepad", ctrl.ContlrThrottle, tune.Peripherals.ControlRDZone / 100)

	local brake = addActionInternal("Brake", Enum.InputActionType.Direction1D, nil)
	createKeyBinding(brake, "Key1", ctrl.Brake, nil)
	createKeyBinding(brake, "Key2", ctrl.Brake2, nil)
	createKeyBinding(brake, "Gamepad", ctrl.ContlrBrake, tune.Peripherals.ControlLDZone / 100)

	local steer = addActionInternal("Steer", Enum.InputActionType.Direction1D, nil)
	createAxis1DBinding(steer, "Arrows", ctrl.SteerRight, ctrl.SteerLeft)
	createAxis1DBinding(steer, "WASD", ctrl.SteerRight2, ctrl.SteerLeft2)
	createKeyBinding(steer, "Gamepad", ctrl.ContlrSteer, tune.Peripherals.ControlLDZone / 100)

	local boolBindings: { { name: string, keys: { any } } } = {
		{ name = "ShiftUp", keys = { ctrl.ShiftUp, ctrl.ContlrShiftUp } },
		{ name = "ShiftDown", keys = { ctrl.ShiftDown, ctrl.ContlrShiftDown } },
		{ name = "Clutch", keys = { ctrl.Clutch, ctrl.ContlrClutch } },
		{ name = "PBrake", keys = { ctrl.PBrake, ctrl.ContlrPBrake } },
		{ name = "ToggleTransMode", keys = { ctrl.ToggleTransMode, ctrl.ContlrToggleTMode } },
		{ name = "ToggleTCS", keys = { ctrl.ToggleTCS, ctrl.ContlrToggleTCS } },
		{ name = "ToggleABS", keys = { ctrl.ToggleABS, ctrl.ContlrToggleABS } },
		{ name = "ToggleCS", keys = { ctrl.ToggleCS, ctrl.ContlrToggleCS } },
		{ name = "ToggleMouseDrive", keys = { ctrl.ToggleMouseDrive } },
	}
	for _, spec in boolBindings do
		local act = addActionInternal(spec.name, Enum.InputActionType.Bool, nil)
		for idx, key in spec.keys do
			createKeyBinding(act, "Key" .. tostring(idx), key, nil)
		end
	end

	local destroyed = false
	return {
		getContext = function(): InputContext
			return context
		end,
		getAction = function(name: string): InputAction?
			return actions[name]
		end,
		addAction = addActionInternal,
		rebind = function(actionName: string, keyCode: Enum.KeyCode): boolean
			local action: InputAction? = actions[actionName]
			if action == nil or destroyed then
				return false
			end
			for _, child in action:GetChildren() do
				if child:IsA("InputBinding") then
					child.KeyCode = keyCode
					return true
				end
			end
			createKeyBinding(action, "Primary", keyCode, nil)
			return true
		end,
		setEnabled = function(enabled: boolean)
			if not destroyed then
				context.Enabled = enabled
			end
		end,
		readAxes = function(): (number, number, number)
			local tVal = throttle:GetState()
			local bVal = brake:GetState()
			local sVal = steer:GetState()
			local t = if typeof(tVal) == "number" then math.clamp(tVal, 0, 1) else 0
			local b = if typeof(bVal) == "number" then math.clamp(bVal, 0, 1) else 0
			local s = if typeof(sVal) == "number" then math.clamp(sVal, -1, 1) else 0
			return t, b, s
		end,
		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			table.clear(actions)
			context:Destroy()
		end,
	}
end

return table.freeze(InputActionRig)
