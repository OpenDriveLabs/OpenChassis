--!strict

local Units = require("../src/Units")
local process = require("@lune/process")

type TestCase = {
	name: string,
	fn: () -> (),
}

local EPSILON = 1e-6
local passed = 0
local failed = 0
local tests: { TestCase } = {}

local function assertNear(actual: number, expected: number, tolerance: number, label: string)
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

local function test(name: string, fn: () -> ())
	table.insert(tests, {
		name = name,
		fn = fn,
	})
end

test("Units: meters <-> studs round-trip", function()
	local meters = 2.5
	local studs = Units.metersToStuds(meters)
	assertNear(studs, 2.5 / 0.28, EPSILON, "metersToStuds")
	assertNear(Units.studsToMeters(studs), meters, EPSILON, "studsToMeters")
end)

test("Units: km/h <-> m/s round-trip", function()
	local kmh = 108
	local ms = Units.kmhToMs(kmh)
	assertNear(ms, 30, EPSILON, "kmhToMs")
	assertNear(Units.msToKmh(ms), kmh, EPSILON, "msToKmh")
end)

test("Units: RPM <-> rad/s round-trip", function()
	local rpm = 6000
	local radPerSec = Units.rpmToRadPerSec(rpm)
	assertNear(radPerSec, 200 * math.pi, EPSILON, "rpmToRadPerSec")
	assertNear(Units.radPerSecToRpm(radPerSec), rpm, EPSILON, "radPerSecToRpm")
end)

for _, item in tests do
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
