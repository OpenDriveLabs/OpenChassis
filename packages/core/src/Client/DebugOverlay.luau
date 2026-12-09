--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local SuspensionRuntime = require("../Shared/SuspensionRuntime")

type SuspensionState = SuspensionRuntime.SuspensionState

export type DebugOverlayHandle = {
	update: (susState: SuspensionState) -> (),
	destroy: () -> (),
}

local COLOR_HULL = Color3.fromRGB(0, 210, 255)
local COLOR_GROUNDED = Color3.fromRGB(60, 235, 110)
local COLOR_BOTTOMED = Color3.fromRGB(255, 210, 40)
local COLOR_AIR = Color3.fromRGB(255, 65, 65)
local LINE_DOWN_ROT = CFrame.Angles(-math.pi * 0.5, 0, 0)

local DebugOverlay = {}

function DebugOverlay.create(model: Model, cornerCount: number): DebugOverlayHandle
	local enabled = model:GetAttribute("OpenChassisDebug") == true
	local folder: Folder? = nil
	local hullBox: BoxHandleAdornment? = nil
	local hullPart: BasePart? = nil
	local spheres: { SphereHandleAdornment } = {}
	local lines: { LineHandleAdornment } = {}
	local destroyed = false

	local function clearVisuals()
		if folder ~= nil then
			folder:Destroy()
			folder = nil
		end
		hullBox = nil
		hullPart = nil
		table.clear(spheres)
		table.clear(lines)
	end

	local function ensureVisuals(weightBrick: BasePart)
		if folder ~= nil then
			return
		end
		local newFolder = Instance.new("Folder")
		newFolder.Name = "OpenChassisDebugOverlay"
		newFolder.Parent = Workspace.Terrain
		folder = newFolder

		local hull = model:FindFirstChild("#CollisionHull", true)
		if hull ~= nil and hull:IsA("BasePart") then
			local box = Instance.new("BoxHandleAdornment")
			box.Name = "HullBox"
			box.Adornee = hull
			box.Size = hull.Size
			box.Color3 = COLOR_HULL
			box.Transparency = 0.72
			box.AlwaysOnTop = false
			box.ZIndex = 1
			box.Parent = newFolder
			hullBox = box
			hullPart = hull
		end

		for i = 1, cornerCount do
			local sph = Instance.new("SphereHandleAdornment")
			sph.Name = "Contact_" .. tostring(i)
			sph.Adornee = weightBrick
			sph.Radius = 0.35
			sph.Color3 = COLOR_GROUNDED
			sph.Transparency = 0.25
			sph.AlwaysOnTop = true
			sph.ZIndex = 2
			sph.Parent = newFolder
			table.insert(spheres, sph)

			local line = Instance.new("LineHandleAdornment")
			line.Name = "Cast_" .. tostring(i)
			line.Adornee = weightBrick
			line.Thickness = 2
			line.Color3 = COLOR_GROUNDED
			line.AlwaysOnTop = true
			line.ZIndex = 2
			line.Parent = newFolder
			table.insert(lines, line)
		end
	end

	local inputConn = UserInputService.InputBegan:Connect(function(input: InputObject, gpe: boolean)
		if gpe then
			return
		end
		if input.KeyCode == Enum.KeyCode.F8 then
			enabled = not enabled
			if not enabled then
				clearVisuals()
			end
		end
	end)

	local attrConn = model:GetAttributeChangedSignal("OpenChassisDebug"):Connect(function()
		local attr = model:GetAttribute("OpenChassisDebug")
		enabled = attr == true
		if not enabled then
			clearVisuals()
		end
	end)

	return {
		update = function(susState: SuspensionState)
			if destroyed or not enabled then
				return
			end
			local weightBrick = susState.weightBrick
			ensureVisuals(weightBrick)

			local marginStuds = Units.metersToStuds(susState.castStartMarginMeters)

			if hullBox ~= nil and hullPart ~= nil then
				hullBox.Size = hullPart.Size
			end

			for i, corner in susState.corners do
				local sph: SphereHandleAdornment? = spheres[i]
				local line: LineHandleAdornment? = lines[i]
				if sph == nil or line == nil then
					continue
				end
				if sph.Adornee ~= weightBrick then
					sph.Adornee = weightBrick
				end
				if line.Adornee ~= weightBrick then
					line.Adornee = weightBrick
				end

				local color = if not corner.output.grounded
					then COLOR_AIR
					elseif corner.output.bottomedOut then COLOR_BOTTOMED
					else COLOR_GROUNDED

				local mountLocal = corner.mountLocalPos
				local originLocal = mountLocal + Vector3.new(0, marginStuds, 0)
				local travelStuds = Units.metersToStuds(corner.visualTravelMeters)
				local wheelBottomLocal = mountLocal
					- Vector3.new(0, travelStuds + corner.wheelRadiusStuds, 0)

				sph.Color3 = color
				sph.CFrame = CFrame.new(wheelBottomLocal)

				local len = originLocal.Y - wheelBottomLocal.Y
				line.Color3 = color
				if len > 1e-3 then
					line.CFrame = CFrame.new(originLocal) * LINE_DOWN_ROT
					line.Length = len
				else
					line.Length = 0
				end
			end
		end,
		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			inputConn:Disconnect()
			attrConn:Disconnect()
			clearVisuals()
		end,
	}
end

return table.freeze(DebugOverlay)
