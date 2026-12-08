--!strict

export type ResolvedRig = {
	model: Model,
	tuneId: string,
	driveSeat: VehicleSeat,
	body: Model,
	wheelsFolder: Instance,
	wheels: { BasePart },
	misc: Instance?,
}

local VALID_WHEEL_NAMES: { [string]: boolean } = {
	FL = true,
	FR = true,
	F = true,
	RL = true,
	RR = true,
	R = true,
}

local VehicleRig = {}

function VehicleRig.isFrontWheelName(name: string): boolean
	return name == "FL" or name == "FR" or name == "F"
end

function VehicleRig.hasZeroScripts(model: Instance): boolean
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			return false
		end
	end
	return true
end

function VehicleRig.computeCenter(wheels: { BasePart }): CFrame
	local centerF = Vector3.zero
	local centerR = Vector3.zero
	local countF = 0
	local countR = 0

	for _, wheel in wheels do
		if VehicleRig.isFrontWheelName(wheel.Name) then
			centerF += wheel.Position
			countF += 1
		else
			centerR += wheel.Position
			countR += 1
		end
	end

	if countF == 0 or countR == 0 then
		return CFrame.identity
	end

	local frontAvg = centerF / countF
	local rearAvg = centerR / countR
	local midpoint = rearAvg:Lerp(frontAvg, 0.5)
	return CFrame.lookAt(midpoint, frontAvg)
end

function VehicleRig.resolve(model: Instance): (ResolvedRig?, string?)
	if not model:IsA("Model") then
		return nil, "Vehicle instance must be a Model"
	end

	local tuneIdAttr = model:GetAttribute("TuneId")
	if typeof(tuneIdAttr) ~= "string" or tuneIdAttr == "" then
		return nil,
			string.format("Vehicle '%s' missing non-empty string TuneId attribute", model.Name)
	end

	local driveSeatInst = model:FindFirstChild("DriveSeat")
	if driveSeatInst == nil or not driveSeatInst:IsA("VehicleSeat") then
		return nil, string.format("Vehicle '%s' missing DriveSeat (VehicleSeat)", model.Name)
	end

	local bodyInst = model:FindFirstChild("Body")
	if bodyInst == nil or not bodyInst:IsA("Model") then
		return nil, string.format("Vehicle '%s' missing Body (Model)", model.Name)
	end

	local wheelsFolder = model:FindFirstChild("Wheels")
	if wheelsFolder == nil then
		return nil, string.format("Vehicle '%s' missing Wheels folder/model", model.Name)
	end

	local wheels: { BasePart } = {}
	for _, child in wheelsFolder:GetChildren() do
		if child:IsA("BasePart") and VALID_WHEEL_NAMES[child.Name] then
			table.insert(wheels, child)
		end
	end

	if #wheels == 0 then
		return nil,
			string.format("Vehicle '%s' has no valid wheel BaseParts (FL/FR/RL/RR/F/R)", model.Name)
	end

	if not VehicleRig.hasZeroScripts(model) then
		return nil, string.format("Vehicle '%s' violates zero-script boundary", model.Name)
	end

	return {
		model = model,
		tuneId = tuneIdAttr,
		driveSeat = driveSeatInst,
		body = bodyInst,
		wheelsFolder = wheelsFolder,
		wheels = wheels,
		misc = model:FindFirstChild("Misc"),
	},
		nil
end

return table.freeze(VehicleRig)
