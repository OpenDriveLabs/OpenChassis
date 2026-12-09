--!strict

local Players = game:GetService("Players")

local DashboardFormat = require("./DashboardFormat")

export type TelemetryLike = {
	speedMs: number,
	engineRpm: number,
	gear: number,
}

export type DashboardView = {
	update: (telemetry: TelemetryLike) -> (),
	destroy: () -> (),
}

local GUI_NAME = "OpenChassisTelemetryDashboard"
local TEXT_COLOR = Color3.fromRGB(240, 244, 248)
local PANEL_COLOR = Color3.fromRGB(14, 18, 24)

local DashboardView = {}

local function createLabel(parent: Frame, name: string, order: number, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, size + 4)
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = TEXT_COLOR
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.Text = ""
	label.Parent = parent
	return label
end

--- Builds the HUD in the local player's PlayerGui. Returns nil when there is no local player
--- (for example in a server or test harness).
function DashboardView.create(): DashboardView?
	local player = Players.LocalPlayer
	if player == nil then
		return nil
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		playerGui = player:WaitForChild("PlayerGui", 10) :: PlayerGui?
	end
	if playerGui == nil then
		return nil
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.IgnoreGuiInset = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, -24, 1, -24)
	panel.Size = UDim2.fromOffset(190, 118)
	panel.BackgroundColor3 = PANEL_COLOR
	panel.BackgroundTransparency = 0.25
	panel.BorderSizePixel = 0
	panel.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = panel

	local speedLabel = createLabel(panel, "Speed", 1, 34)
	local rpmLabel = createLabel(panel, "Rpm", 2, 20)
	local gearLabel = createLabel(panel, "Gear", 3, 20)
	gui.Parent = playerGui

	local lastSpeed, lastRpm, lastGear = "", "", ""
	return {
		update = function(telemetry: TelemetryLike)
			local speed = DashboardFormat.speedText(telemetry.speedMs)
			if speed ~= lastSpeed then
				lastSpeed = speed
				speedLabel.Text = speed
			end
			local rpm = DashboardFormat.rpmText(telemetry.engineRpm)
			if rpm ~= lastRpm then
				lastRpm = rpm
				rpmLabel.Text = rpm
			end
			local gear = "Gear " .. DashboardFormat.gearText(telemetry.gear)
			if gear ~= lastGear then
				lastGear = gear
				gearLabel.Text = gear
			end
		end,
		destroy = function()
			gui:Destroy()
		end,
	}
end

return table.freeze(DashboardView)
