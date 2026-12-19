--!strict

local PluginRegistry = require("../../core/src/SDK/PluginRegistry")
local StarterPlugin = require("../../plugins/starter-template/src/StarterPlugin")
local Version = require("../../core/src/Shared/Version")

local StarterPluginTests = {}

local EPS = 1e-9

local function makeMockSdk()
	local store: { any } = {}
	return store,
		{
			registerPlugin = function(p: any): (boolean, string?)
				for _, existing in store do
					if existing.id == p.id then
						return false, "duplicate"
					end
				end
				table.insert(store, p)
				return true, nil
			end,
			unregisterPlugin = function(pluginId: string): boolean
				for idx, existing in store do
					if existing.id == pluginId then
						table.remove(store, idx)
						return true
					end
				end
				return false
			end,
			getPlugins = function(): { any }
				return table.clone(store)
			end,
		}
end

function StarterPluginTests.register(Harness: any)
	Harness.test("StarterPlugin: metadata contract and SemVer compatibility", function()
		local plugin = StarterPlugin.plugin
		Harness.assertEqual(plugin.id, StarterPlugin.ID, "plugin.id matches ID")
		Harness.assertTrue(
			typeof(plugin.id) == "string" and string.match(plugin.id, "^[%w%-]+%.[%w%-]+$") ~= nil,
			"plugin.id uses namespace.feature format"
		)
		Harness.assertEqual(StarterPlugin.MIN_CORE_VERSION, "0.9.0", "minCoreVersion is 0.9.0")
		Harness.assertEqual(plugin.minCoreVersion, "0.9.0", "plugin.minCoreVersion matches")
		Harness.assertEqual(typeof(plugin.mount), "function", "plugin.mount is function")
		Harness.assertEqual(typeof(StarterPlugin.install), "function", "install is function")
		Harness.assertEqual(typeof(StarterPlugin.uninstall), "function", "uninstall is function")
		Harness.assertEqual(
			typeof(StarterPlugin.computeSpeedLimiterScale),
			"function",
			"computeSpeedLimiterScale is function"
		)

		local minVer = Version.parse(StarterPlugin.MIN_CORE_VERSION)
		local v100 = Version.parse("1.0.0")
		Harness.assertTrue(minVer ~= nil and v100 ~= nil, "SemVer strings parse")
		if minVer ~= nil and v100 ~= nil then
			Harness.assertEqual(minVer.major, 0, "min major")
			Harness.assertEqual(minVer.minor, 9, "min minor")
			Harness.assertEqual(minVer.patch, 0, "min patch")
			Harness.assertEqual(minVer.channel, "stable", "min channel")
			Harness.assertTrue(Version.compare(v100, minVer) >= 0, "compatible with v1.0.0")
		end
	end)

	Harness.test(
		"StarterPlugin: PluginRegistry.register, version gate, duplicates, and install",
		function()
			PluginRegistry.clear()

			local coreSatisfiesMin = Version.satisfiesMinVersion(StarterPlugin.MIN_CORE_VERSION)
			local regOk, regErr = PluginRegistry.register(StarterPlugin.plugin)
			Harness.assertEqual(regOk, coreSatisfiesMin, "registration matches SemVer gate")

			if coreSatisfiesMin then
				Harness.assertEqual(regErr, nil, "compatible core returns nil error")
				Harness.assertEqual(#PluginRegistry.getAll(), 1, "starter plugin registered")
				local dupOk, dupErr = PluginRegistry.register(StarterPlugin.plugin)
				Harness.assertTrue(not dupOk and dupErr ~= nil, "rejects duplicate id")
				Harness.assertTrue(PluginRegistry.unregister(StarterPlugin.ID), "unregisters")
				Harness.assertEqual(#PluginRegistry.getAll(), 0, "registry empty")
			else
				-- Prerelease cores (e.g. 0.9.0-beta.1) compare below stable 0.9.0 in SemVer 2.0.
				Harness.assertTrue(
					regErr ~= nil and string.find(regErr, "0.9.0", 1, true) ~= nil,
					"error cites required minCoreVersion"
				)
				Harness.assertEqual(#PluginRegistry.getAll(), 0, "rejected plugin not added")

				local compat = {
					id = StarterPlugin.ID,
					minCoreVersion = "0.8.0",
					mount = StarterPlugin.plugin.mount,
				}
				local okCompat, errCompat = PluginRegistry.register(compat)
				Harness.assertTrue(okCompat and errCompat == nil, "compatible plugin registers")
				local dupOk, dupErr = PluginRegistry.register(compat)
				Harness.assertTrue(not dupOk and dupErr ~= nil, "rejects duplicate id")
				Harness.assertEqual(#PluginRegistry.getAll(), 1, "one plugin registered")
				Harness.assertTrue(PluginRegistry.unregister(StarterPlugin.ID), "unregisters")
			end

			local futureOk, futureErr = PluginRegistry.register({
				id = "example.future-starter",
				minCoreVersion = "99.0.0",
				mount = function(_ctx) end,
			})
			Harness.assertTrue(not futureOk and futureErr ~= nil, "rejects future minCoreVersion")

			local nilOk, nilErr = StarterPlugin.install(nil)
			Harness.assertTrue(not nilOk and nilErr ~= nil, "install rejects nil SDK")
			local emptyOk, emptyErr = StarterPlugin.install({})
			Harness.assertTrue(not emptyOk and emptyErr ~= nil, "install rejects empty SDK")

			local mockStore, mockSdk = makeMockSdk()
			local instOk, instErr = StarterPlugin.install(mockSdk)
			Harness.assertTrue(instOk and instErr == nil, "install succeeds on mock SDK")
			Harness.assertEqual(#mockStore, 1, "mock SDK holds one plugin")
			local dupInstOk, dupInstErr = StarterPlugin.install(mockSdk)
			Harness.assertTrue(not dupInstOk and dupInstErr ~= nil, "install rejects duplicate")
			StarterPlugin.uninstall()
			Harness.assertEqual(#mockStore, 0, "uninstall removes plugin")

			PluginRegistry.clear()
		end
	)

	Harness.test("StarterPlugin: computeSpeedLimiterScale boundaries and monotonicity", function()
		local limit = StarterPlugin.DEFAULT_LIMIT_SPEED_MS
		local band = StarterPlugin.DEFAULT_FADE_BAND_MS
		local minScale = StarterPlugin.DEFAULT_MIN_SCALE
		local scaleFn = StarterPlugin.computeSpeedLimiterScale

		Harness.assertNear(scaleFn(0, limit, band, minScale), 1, EPS, "rest")
		Harness.assertNear(scaleFn(limit * 0.5, limit, band, minScale), 1, EPS, "below limit")
		Harness.assertNear(scaleFn(limit, limit, band, minScale), 1, EPS, "exact limit")
		Harness.assertNear(
			scaleFn(limit + band * 0.5, limit, band, minScale),
			0.5 * (1 + minScale),
			EPS,
			"fade midpoint"
		)
		Harness.assertNear(scaleFn(limit + band, limit, band, minScale), minScale, EPS, "fade top")
		Harness.assertNear(scaleFn(limit + 50, limit, band, minScale), minScale, EPS, "over limit")

		-- Symmetric magnitude handling in reverse.
		Harness.assertNear(scaleFn(-10, limit, band, minScale), 1, EPS, "slow reverse")
		Harness.assertNear(
			scaleFn(-(limit + band * 0.5), limit, band, minScale),
			0.5 * (1 + minScale),
			EPS,
			"fast reverse tapers"
		)

		-- Non-positive fade band acts as a step cutoff; extreme minScale clamps to [0.1, 1].
		Harness.assertNear(scaleFn(limit + 0.01, limit, 0, minScale), minScale, EPS, "zero band")
		Harness.assertNear(scaleFn(limit + 0.01, limit, -2, minScale), minScale, EPS, "neg band")
		Harness.assertNear(scaleFn(50, limit, band, -5), 0.1, EPS, "neg minScale floored at 0.1")
		Harness.assertNear(scaleFn(50, limit, band, 0), 0.1, EPS, "zero minScale floored at 0.1")
		Harness.assertNear(scaleFn(50, limit, band, 2.5), 1.0, EPS, "high minScale capped at 1")

		local prev = 1.0
		for step = 0, 100 do
			local s = scaleFn(step * 0.5, limit, band, minScale)
			Harness.assertFinite(s, "sweep finite")
			Harness.assertTrue(s >= minScale - EPS and s <= 1 + EPS, "sweep in bounds")
			Harness.assertTrue(s <= prev + EPS, "monotonically non-increasing")
			prev = s
		end
	end)

	Harness.test("StarterPlugin: computeSpeedLimiterScale NaN and Inf safety", function()
		local limit = StarterPlugin.DEFAULT_LIMIT_SPEED_MS
		local scaleFn = StarterPlugin.computeSpeedLimiterScale
		local badNumbers = { 0 / 0, math.huge, -math.huge }

		for _, badSpeed in badNumbers do
			Harness.assertNear(scaleFn(badSpeed, limit), 1, EPS, "non-finite speed -> 1")
		end
		for _, badLimit in { 0, -15, 0 / 0, math.huge, -math.huge } do
			Harness.assertNear(scaleFn(40, badLimit), 1, EPS, "invalid limit -> 1")
		end
		for _, badOpt in badNumbers do
			Harness.assertNear(
				scaleFn(limit + 1.5, limit, badOpt, 0.2),
				0.6,
				EPS,
				"non-finite fadeBand uses default"
			)
			Harness.assertNear(
				scaleFn(limit + 10, limit, 3.0, badOpt),
				StarterPlugin.DEFAULT_MIN_SCALE,
				EPS,
				"non-finite minScale uses default"
			)
		end
	end)

	Harness.test("StarterPlugin: PhysicsModifiers composition and clampModifiers", function()
		local mods = {
			torqueMultiplier = 0,
			brakeBiasOffset = 99,
			rideHeightOffsetMeters = -99,
			extraForceWorld = vector.create(1, 2, 3) :: vector?,
		}
		PluginRegistry.resetModifiers(mods)
		Harness.assertEqual(mods.torqueMultiplier, 1, "reset torque")
		Harness.assertEqual(mods.brakeBiasOffset, 0, "reset brakeBias")
		Harness.assertEqual(mods.rideHeightOffsetMeters, 0, "reset rideHeight")
		Harness.assertEqual(mods.extraForceWorld, nil, "reset extraForceWorld")

		local scale = StarterPlugin.computeSpeedLimiterScale(23.72, 22.22, 3.0, 0.15)
		mods.torqueMultiplier *= 1.35
		mods.torqueMultiplier *= scale
		PluginRegistry.clampModifiers(mods, 12000)
		Harness.assertNear(mods.torqueMultiplier, 1.35 * scale, 1e-6, "composed torque")

		local extreme = {
			torqueMultiplier = 0.01,
			brakeBiasOffset = 1.5,
			rideHeightOffsetMeters = -0.9,
			extraForceWorld = vector.create(18000, 24000, 0) :: vector?,
		}
		PluginRegistry.clampModifiers(extreme, 12000)
		Harness.assertNear(extreme.torqueMultiplier, 0.1, 1e-6, "torque floored at 0.1")
		Harness.assertNear(extreme.brakeBiasOffset, 0.25, 1e-6, "brakeBias capped at 0.25")
		Harness.assertNear(extreme.rideHeightOffsetMeters, -0.12, 1e-6, "rideHeight floored")
		local extra = extreme.extraForceWorld :: vector
		local mag = math.sqrt(extra.x * extra.x + extra.y * extra.y + extra.z * extra.z)
		Harness.assertNear(mag, 12000, 1e-3, "extraForceWorld magnitude capped at 12000 N")

		local nanMods = {
			torqueMultiplier = 0 / 0,
			brakeBiasOffset = math.huge,
			rideHeightOffsetMeters = -math.huge,
			extraForceWorld = vector.create(0 / 0, math.huge, -500) :: vector?,
		}
		PluginRegistry.clampModifiers(nanMods, 12000)
		Harness.assertNear(nanMods.torqueMultiplier, 1, 1e-6, "NaN torque -> 1")
		Harness.assertNear(nanMods.brakeBiasOffset, 0, 1e-6, "Inf brakeBias -> 0")
		Harness.assertNear(nanMods.rideHeightOffsetMeters, 0, 1e-6, "Inf rideHeight -> 0")
		local cleanExtra = nanMods.extraForceWorld :: vector
		Harness.assertNear(cleanExtra.x, 0, 1e-6, "NaN force X -> 0")
		Harness.assertNear(cleanExtra.y, 0, 1e-6, "Inf force Y -> 0")
		Harness.assertNear(cleanExtra.z, -500, 1e-6, "finite force Z preserved")
	end)

	Harness.test("StarterPlugin: LIFO cleanup order, error isolation, and idempotence", function()
		local order: { string } = {}
		local cleanup = PluginRegistry.createCleanup()

		cleanup:add(function()
			table.insert(order, "state-reset")
		end)
		cleanup:add(function()
			table.insert(order, "input-disconnect")
			error("simulated teardown error")
		end)
		cleanup:add(function()
			table.insert(order, "physics-hook-remove")
		end)

		cleanup:clean()
		Harness.assertEqual(#order, 3, "all callbacks ran despite middle error")
		Harness.assertEqual(order[1], "physics-hook-remove", "last-added runs first")
		Harness.assertEqual(order[2], "input-disconnect", "middle runs second")
		Harness.assertEqual(order[3], "state-reset", "first-added runs last")

		cleanup:clean()
		Harness.assertEqual(#order, 3, "second clean() is an idempotent no-op")
	end)
end

return table.freeze(StarterPluginTests)
