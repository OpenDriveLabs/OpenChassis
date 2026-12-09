--!strict
-- Seeded case runner, value pickers and finite checks for the physics property tests.

local Harness = require("./Harness")

export type Rng = Harness.Rng

local PropertyKit = {}

PropertyKit.CASES = 200

local function describe(value: any): string
	if type(value) == "number" then
		return string.format("%.17g", value)
	elseif type(value) ~= "table" then
		return tostring(value)
	end
	local keys: { any } = {}
	for key in value do
		table.insert(keys, key)
	end
	table.sort(keys, function(a: any, b: any): boolean
		return tostring(a) < tostring(b)
	end)
	local parts: { string } = {}
	for _, key in keys do
		table.insert(parts, tostring(key) .. "=" .. describe(value[key]))
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

-- Registers a property. Each case draws its own seed, so a failure replays from the printed seed
-- alone: `generate(Harness.createRng(seed))`.
function PropertyKit.forAll<T>(
	name: string,
	baseSeed: number,
	generate: (rng: Rng) -> T,
	check: (input: T) -> ()
)
	Harness.test(string.format("Property: %s (%d cases)", name, PropertyKit.CASES), function()
		local seeds = Harness.createRng(baseSeed)
		for case = 1, PropertyKit.CASES do
			local seed = seeds:nextU32()
			local input = generate(Harness.createRng(seed))
			local ok, err = (pcall :: any)(check, input)
			if not ok then
				error(
					string.format(
						"property %q failed at case %d, seed %d: %s\ninput: %s",
						name,
						case,
						seed,
						tostring(err),
						describe(input)
					),
					0
				)
			end
		end
	end)
end

function PropertyKit.chance(rng: Rng, probability: number): boolean
	return rng:nextFloat() < probability
end

function PropertyKit.oneOf<T>(rng: Rng, list: { T }): T
	return list[rng:nextU32() % #list + 1]
end

-- Uniform in [lo, hi], biased towards the end points, zero and near-zero values.
function PropertyKit.pick(rng: Rng, lo: number, hi: number): number
	local roll = rng:nextFloat()
	if roll < 0.07 then
		return lo
	elseif roll < 0.14 then
		return hi
	elseif roll < 0.2 then
		return math.clamp(0, lo, hi)
	elseif roll < 0.26 then
		return math.clamp(rng:nextRange(-1e-3, 1e-3), lo, hi)
	end
	return rng:nextRange(lo, hi)
end

function PropertyKit.assertAllFinite(value: any, label: string)
	if type(value) == "number" then
		Harness.assertFinite(value, label)
	elseif type(value) == "table" then
		for key, child in value do
			PropertyKit.assertAllFinite(child, label .. "." .. tostring(key))
		end
	end
end

return table.freeze(PropertyKit)
