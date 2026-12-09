--!strict

--- Pure text formatting for the telemetry dashboard. No Roblox APIs, runs in Lune.

local MS_TO_KMH = 3.6

local DashboardFormat = {}

DashboardFormat.MS_TO_KMH = MS_TO_KMH

local function finiteOrZero(value: number): number
	if value ~= value or math.abs(value) == math.huge then
		return 0
	end
	return value
end

function DashboardFormat.speedKmh(speedMs: number): number
	return math.abs(finiteOrZero(speedMs)) * MS_TO_KMH
end

function DashboardFormat.speedText(speedMs: number): string
	return string.format("%d km/h", math.floor(DashboardFormat.speedKmh(speedMs) + 0.5))
end

function DashboardFormat.rpmText(rpm: number): string
	return string.format("%d RPM", math.floor(math.max(finiteOrZero(rpm), 0) + 0.5))
end

function DashboardFormat.gearText(gear: number): string
	local value = finiteOrZero(gear)
	if value < 0 then
		return "R"
	elseif value < 1 then
		return "N"
	end
	return tostring(math.floor(value))
end

return table.freeze(DashboardFormat)
