--!strict

local PluginRegistry = require("../../core/src/SDK/PluginRegistry")

local SdkTests = {}

function SdkTests.register(Harness: any)
	Harness.test(
		"PluginRegistry: registration, minCoreVersion enforcement, and LIFO cleanup",
		function()
			PluginRegistry.clear()

			local badVersionOk, badVersionErr = PluginRegistry.register({
				id = "test.future",
				minCoreVersion = "9.9.9",
				mount = function(_ctx) end,
			})
			Harness.assertTrue(
				not badVersionOk and badVersionErr ~= nil,
				"rejects unsupported minCoreVersion"
			)

			local ok1 = PluginRegistry.register({
				id = "test.plugin-a",
				minCoreVersion = "0.6.0",
				mount = function(_ctx) end,
			})
			Harness.assertTrue(ok1, "accepts compatible minCoreVersion")

			local dupOk, dupErr = PluginRegistry.register({
				id = "test.plugin-a",
				minCoreVersion = "0.6.0",
				mount = function(_ctx) end,
			})
			Harness.assertTrue(not dupOk and dupErr ~= nil, "rejects duplicate plugin id")
			Harness.assertEqual(#PluginRegistry.getAll(), 1, "exactly one plugin registered")

			local order: { number } = {}
			local cleanup = PluginRegistry.createCleanup()
			cleanup:add(function()
				table.insert(order, 1)
			end)
			cleanup:add(function()
				table.insert(order, 2)
			end)
			cleanup:clean()
			Harness.assertEqual(#order, 2, "cleanup ran both callbacks")
			Harness.assertEqual(order[1], 2, "cleanup executes LIFO")
			Harness.assertEqual(order[2], 1, "cleanup executes first added last")

			PluginRegistry.clear()
			Harness.assertEqual(#PluginRegistry.getAll(), 0, "clear removes registered plugins")
		end
	)

	Harness.test("PluginRegistry: PhysicsModifiers NaN and magnitude clamping", function()
		local mods = {
			torqueMultiplier = 99.0,
			brakeBiasOffset = -2.5,
			rideHeightOffsetMeters = 0 / 0,
			extraForceWorld = vector.create(30000, 40000, 0),
		}
		PluginRegistry.clampModifiers(mods, 5000)
		Harness.assertNear(mods.torqueMultiplier, 2.0, 1e-6, "torqueMultiplier clamped to 2.0")
		Harness.assertNear(mods.brakeBiasOffset, -0.25, 1e-6, "brakeBiasOffset clamped to -0.25")
		Harness.assertNear(mods.rideHeightOffsetMeters, 0, 1e-6, "NaN rideHeight reset to 0")
		local extra = mods.extraForceWorld :: vector
		local mag = math.sqrt(extra.x * extra.x + extra.y * extra.y + extra.z * extra.z)
		Harness.assertNear(mag, 5000, 1e-3, "extraForceWorld clamped to maxExtraForceN")
	end)
end

return table.freeze(SdkTests)
