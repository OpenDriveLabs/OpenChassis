--!strict

local process = require("@lune/process")

export type Rng = {
	state: number,
	nextU32: (self: Rng) -> number,
	nextFloat: (self: Rng) -> number,
	nextRange: (self: Rng, minVal: number, maxVal: number) -> number,
}

export type BenchmarkResult = {
	label: string,
	iterations: number,
	meanMs: number,
	p95Ms: number,
	maxMs: number,
	gcDeltaKb: number,
}

type TestCase = {
	name: string,
	fn: () -> (),
}

local Harness = {}
local registeredTests: { TestCase } = {}

function Harness.test(name: string, fn: () -> ())
	table.insert(registeredTests, {
		name = name,
		fn = fn,
	})
end

function Harness.assertTrue(condition: boolean, label: string)
	if not condition then
		error(string.format("%s: expected true, got false", label), 2)
	end
end

function Harness.assertEqual<T>(actual: T, expected: T, label: string)
	if actual ~= expected then
		error(
			string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)),
			2
		)
	end
end

function Harness.assertFinite(value: number, label: string)
	if value ~= value or value == math.huge or value == -math.huge then
		error(string.format("%s: expected finite number, got %s", label, tostring(value)), 2)
	end
end

function Harness.assertNear(actual: number, expected: number, tolerance: number, label: string)
	Harness.assertFinite(actual, label)
	if math.abs(actual - expected) > tolerance then
		error(
			string.format(
				"%s: expected %.8f, got %.8f (tol %.8f)",
				label,
				expected,
				actual,
				tolerance
			),
			2
		)
	end
end

function Harness.createRng(seed: number): Rng
	local initialState = bit32.band(seed, 0xFFFFFFFF)
	if initialState == 0 then
		initialState = 0x6D2B79F5
	end

	local rng = {} :: Rng
	rng.state = initialState

	function rng.nextU32(self: Rng): number
		local x = self.state
		x = bit32.bxor(x, bit32.lshift(x, 13))
		x = bit32.bxor(x, bit32.rshift(x, 17))
		x = bit32.bxor(x, bit32.lshift(x, 5))
		x = bit32.band(x, 0xFFFFFFFF)
		self.state = x
		return x
	end

	function rng.nextFloat(self: Rng): number
		return self:nextU32() / 4294967296
	end

	function rng.nextRange(self: Rng, minVal: number, maxVal: number): number
		return minVal + (maxVal - minVal) * self:nextFloat()
	end

	return rng
end

function Harness.runFixedTimestep(
	stepSec: number,
	maxFrameDt: number,
	maxSubsteps: number,
	frameDts: { number },
	stepFn: (dt: number) -> ()
): number
	local accumulator = 0
	local totalSteps = 0

	for _, rawDt in frameDts do
		local clampedDt = math.min(rawDt, maxFrameDt)
		accumulator += clampedDt
		local substeps = 0
		while accumulator >= stepSec and substeps < maxSubsteps do
			stepFn(stepSec)
			accumulator -= stepSec
			substeps += 1
			totalSteps += 1
		end
	end

	return totalSteps
end

function Harness.buildFrameSequence(
	fps: number,
	durationSec: number,
	stutterAtFrame: number?,
	stutterDt: number?
): { number }
	local dt = 1 / fps
	local frameCount = math.floor(durationSec * fps + 0.5)
	local sequence = table.create(frameCount)
	for i = 1, frameCount do
		if stutterAtFrame ~= nil and i == stutterAtFrame and stutterDt ~= nil then
			table.insert(sequence, stutterDt)
		else
			table.insert(sequence, dt)
		end
	end
	return sequence
end

function Harness.benchmarkHotPath(
	label: string,
	iterations: number,
	fn: (index: number) -> (),
	maxP95Ms: number,
	maxGcDeltaKb: number
): BenchmarkResult
	for i = 1, math.min(200, iterations) do
		fn(i)
	end

	local durationsMs = table.create(iterations)
	local startGcKb = gcinfo()
	local totalMs = 0

	for i = 1, iterations do
		local t0 = os.clock()
		fn(i)
		local dtMs = (os.clock() - t0) * 1000
		durationsMs[i] = dtMs
		totalMs += dtMs
	end

	local endGcKb = gcinfo()
	local gcDeltaKb = math.max(0, endGcKb - startGcKb)

	table.sort(durationsMs)
	local p95Index = math.clamp(math.ceil(0.95 * iterations), 1, iterations)
	local p95Ms = durationsMs[p95Index]
	local maxMs = durationsMs[iterations]
	local meanMs = totalMs / iterations

	if p95Ms > maxP95Ms then
		error(
			string.format(
				"%s benchmark p95 %.5f ms exceeded budget %.5f ms",
				label,
				p95Ms,
				maxP95Ms
			),
			2
		)
	end
	if gcDeltaKb > maxGcDeltaKb then
		error(
			string.format(
				"%s benchmark GC delta %.2f KB exceeded budget %.2f KB",
				label,
				gcDeltaKb,
				maxGcDeltaKb
			),
			2
		)
	end

	return {
		label = label,
		iterations = iterations,
		meanMs = meanMs,
		p95Ms = p95Ms,
		maxMs = maxMs,
		gcDeltaKb = gcDeltaKb,
	}
end

function Harness.runAll()
	local passed = 0
	local failed = 0

	for _, item in registeredTests do
		local ok, err = (pcall :: any)(item.fn)
		if ok then
			passed += 1
			print(string.format("[PASS] %s", item.name))
		else
			failed += 1
			print(string.format("[FAIL] %s -> %s", item.name, tostring(err)))
		end
	end

	print(string.format("Summary: %d passed, %d failed", passed, failed))
	if failed > 0 then
		process.exit(1)
	end
end

return table.freeze(Harness)
