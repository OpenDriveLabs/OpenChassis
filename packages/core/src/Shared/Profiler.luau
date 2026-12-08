--!strict

local Types = require("./Types")

export type ScopeSummary = Types.ScopeSummary
export type EngineStatsSnapshot = Types.EngineStatsSnapshot
export type PerformanceBudgets = Types.PerformanceBudgets
export type BudgetCheckResult = Types.BudgetCheckResult

local Profiler = {}

Profiler.DEFAULT_BUDGETS = table.freeze({
	localFrameP95Ms = 0.30,
	localFrameP99Ms = 0.60,
	remoteFrameP95Ms = 0.05,
	networkKbpsPerVehicle = 32.0,
	pureStepP95Ms = 0.05,
}) :: PerformanceBudgets

local enabled = false
local microProfilerEnabled = false
local samplesByLabel: { [string]: { number } } = {}
local activeStarts: { [string]: { number } } = {}

local function nearestRank(sortedValues: { number }, percentile: number): number
	local count = #sortedValues
	if count == 0 then
		return 0
	end
	local rank = math.ceil((percentile / 100) * count)
	local clamped = math.clamp(rank, 1, count)
	return sortedValues[clamped]
end

function Profiler.setEnabled(isEnabled: boolean)
	enabled = isEnabled
end

function Profiler.isEnabled(): boolean
	return enabled
end

function Profiler.setMicroProfilerEnabled(isEnabled: boolean)
	microProfilerEnabled = isEnabled
end

function Profiler.isMicroProfilerEnabled(): boolean
	return microProfilerEnabled
end

function Profiler.reset()
	table.clear(samplesByLabel)
	table.clear(activeStarts)
end

function Profiler.beginScope(label: string)
	if microProfilerEnabled then
		debug.profilebegin("OpenChassis:" .. label)
	end
	if not enabled then
		return
	end

	local stack = activeStarts[label]
	if stack == nil then
		stack = {}
		activeStarts[label] = stack
	end
	table.insert(stack, os.clock())
end

function Profiler.endScope(label: string)
	if enabled then
		local endClock = os.clock()
		local stack = activeStarts[label]
		if stack ~= nil and #stack > 0 then
			local startClock = table.remove(stack) :: number
			local elapsedMs = (endClock - startClock) * 1000
			local list = samplesByLabel[label]
			if list == nil then
				list = {}
				samplesByLabel[label] = list
			end
			table.insert(list, elapsedMs)
		end
	end
	if microProfilerEnabled then
		debug.profileend()
	end
end

function Profiler.summarize(label: string): ScopeSummary
	local raw = samplesByLabel[label]
	if raw == nil or #raw == 0 then
		return {
			count = 0,
			meanMs = 0,
			p50Ms = 0,
			p95Ms = 0,
			p99Ms = 0,
			maxMs = 0,
		}
	end

	local sorted = table.clone(raw)
	table.sort(sorted)

	local count = #sorted
	local total = 0
	for _, value in sorted do
		total += value
	end

	return {
		count = count,
		meanMs = total / count,
		p50Ms = nearestRank(sorted, 50),
		p95Ms = nearestRank(sorted, 95),
		p99Ms = nearestRank(sorted, 99),
		maxMs = sorted[count],
	}
end

function Profiler.summarizeAll(): { [string]: ScopeSummary }
	local result: { [string]: ScopeSummary } = {}
	for label, _ in samplesByLabel do
		result[label] = Profiler.summarize(label)
	end
	return result
end

function Profiler.sampleEngineStats(): EngineStatsSnapshot
	local statsService = game:GetService("Stats")
	return {
		physicsStepTimeSec = statsService.PhysicsStepTime,
		heartbeatTimeSec = statsService.HeartbeatTime,
		frameTimeSec = statsService.FrameTime,
		dataSendKbps = statsService.DataSendKbps,
		dataReceiveKbps = statsService.DataReceiveKbps,
		contactsCount = statsService.ContactsCount,
		primitivesCount = statsService.PrimitivesCount,
		movingPrimitivesCount = statsService.MovingPrimitivesCount,
		totalMemoryMb = statsService:GetTotalMemoryUsageMb(),
		scriptMemoryMb = statsService:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.Script),
		physicsCollisionMemoryMb = statsService:GetMemoryUsageMbForTag(
			Enum.DeveloperMemoryTag.PhysicsCollision
		),
		basePartsMemoryMb = statsService:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.BaseParts),
		luaHeapMb = statsService:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.LuaHeap),
		gcInfoKb = gcinfo(),
	}
end

function Profiler.checkBudgets(
	summaries: { [string]: ScopeSummary },
	customBudgets: PerformanceBudgets?
): BudgetCheckResult
	local budgets = customBudgets or Profiler.DEFAULT_BUDGETS
	local violations: { string } = {}

	local localSummary = summaries["LocalVehicleStep"]
	if localSummary ~= nil and localSummary.count > 0 then
		if localSummary.p95Ms > budgets.localFrameP95Ms then
			table.insert(
				violations,
				string.format(
					"LocalVehicleStep p95 %.4f ms exceeded budget %.4f ms",
					localSummary.p95Ms,
					budgets.localFrameP95Ms
				)
			)
		end
		if localSummary.p99Ms > budgets.localFrameP99Ms then
			table.insert(
				violations,
				string.format(
					"LocalVehicleStep p99 %.4f ms exceeded budget %.4f ms",
					localSummary.p99Ms,
					budgets.localFrameP99Ms
				)
			)
		end
	end

	local remoteSummary = summaries["RemoteVehicleStep"]
	if remoteSummary ~= nil and remoteSummary.count > 0 then
		if remoteSummary.p95Ms > budgets.remoteFrameP95Ms then
			table.insert(
				violations,
				string.format(
					"RemoteVehicleStep p95 %.4f ms exceeded budget %.4f ms",
					remoteSummary.p95Ms,
					budgets.remoteFrameP95Ms
				)
			)
		end
	end

	local pureSummary = summaries["PureStep"]
	if pureSummary ~= nil and pureSummary.count > 0 then
		if pureSummary.p95Ms > budgets.pureStepP95Ms then
			table.insert(
				violations,
				string.format(
					"PureStep p95 %.4f ms exceeded budget %.4f ms",
					pureSummary.p95Ms,
					budgets.pureStepP95Ms
				)
			)
		end
	end

	return {
		passed = #violations == 0,
		violations = violations,
	}
end

return table.freeze(Profiler)
