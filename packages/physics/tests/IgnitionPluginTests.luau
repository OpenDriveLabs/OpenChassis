--!strict

local IgnitionLogic = require("../../plugins/ignition/src/IgnitionLogic")

type IgnitionInput = IgnitionLogic.IgnitionInput

local IgnitionPluginTests = {}

local function makeInput(
	crankHeld: boolean,
	togglePressed: boolean,
	accessoryPressed: boolean?,
	engineRpm: number?,
	forceStall: boolean?
): IgnitionInput
	return {
		crankHeld = crankHeld,
		togglePressed = togglePressed,
		accessoryPressed = accessoryPressed,
		engineRpm = engineRpm,
		forceStall = forceStall,
	}
end

function IgnitionPluginTests.register(Harness: any)
	Harness.test("IgnitionLogic: Off -> Cranking -> Running -> Off & torque gating", function()
		local cfg = IgnitionLogic.DEFAULT_CONFIG
		local state = IgnitionLogic.createState()

		Harness.assertEqual(state.phase, "Off", "initial phase")
		Harness.assertEqual(state.torqueMultiplier, 0, "torque gated when Off")
		Harness.assertEqual(IgnitionLogic.getTorqueMultiplier(state), 0, "helper torque Off")
		Harness.assertTrue(not IgnitionLogic.isRunning(state), "not running when Off")
		Harness.assertNear(IgnitionLogic.crankProgress(state), 0, 1e-9, "initial crank progress")

		IgnitionLogic.step(state, makeInput(true, false), 0.4)
		Harness.assertEqual(state.phase, "Cranking", "mid-crank phase")
		Harness.assertEqual(state.torqueMultiplier, 0, "torque gated while Cranking")
		Harness.assertNear(IgnitionLogic.crankProgress(state), 0.5, 1e-9, "50% crank progress")
		Harness.assertNear(
			state.battery,
			1 - 0.4 * cfg.batteryDrainPerSec,
			1e-9,
			"battery drains during crank"
		)

		IgnitionLogic.step(state, makeInput(true, false), 0.4)
		Harness.assertEqual(state.phase, "Running", "running after crankDurationSec")
		Harness.assertEqual(state.torqueMultiplier, 1, "torque ungated when Running")
		Harness.assertEqual(IgnitionLogic.getTorqueMultiplier(state), 1, "helper torque Running")
		Harness.assertTrue(IgnitionLogic.isRunning(state), "isRunning true")
		Harness.assertNear(IgnitionLogic.crankProgress(state), 1, 1e-9, "full progress Running")

		local batteryAtStart = state.battery
		IgnitionLogic.step(state, makeInput(false, false, false, 900), 0.5)
		Harness.assertEqual(state.phase, "Running", "stays Running with healthy RPM")
		Harness.assertTrue(state.battery > batteryAtStart, "alternator recharges battery")

		IgnitionLogic.step(state, makeInput(false, true, false, 900), 0.05)
		Harness.assertEqual(state.phase, "Off", "toggle shuts engine Off")
		Harness.assertEqual(state.torqueMultiplier, 0, "torque gated again when Off")
	end)

	Harness.test("IgnitionLogic: Accessory mode transitions and accessory battery drain", function()
		local state = IgnitionLogic.createState()

		IgnitionLogic.step(state, makeInput(false, false, true), 0.05)
		Harness.assertEqual(state.phase, "Accessory", "Off -> Accessory via accessoryPressed")
		Harness.assertEqual(state.torqueMultiplier, 0, "torque gated in Accessory")

		local beforeDrain = state.battery
		IgnitionLogic.step(state, makeInput(false, false, false), 1.0)
		Harness.assertEqual(state.phase, "Accessory", "remains Accessory")
		Harness.assertTrue(state.battery < beforeDrain, "Accessory slowly drains battery")

		IgnitionLogic.step(state, makeInput(false, false, true), 0.05)
		Harness.assertEqual(state.phase, "Off", "Accessory -> Off via accessoryPressed")

		IgnitionLogic.step(state, makeInput(false, true, false), 0.05)
		Harness.assertEqual(state.phase, "Accessory", "Off -> Accessory via togglePressed")

		IgnitionLogic.step(state, makeInput(true, false, false), 0.8)
		Harness.assertEqual(state.phase, "Running", "Accessory -> Cranking -> Running")
		Harness.assertEqual(state.torqueMultiplier, 1, "torque ungated from Accessory start")

		IgnitionLogic.step(state, makeInput(false, false, true, 900), 0.05)
		Harness.assertEqual(state.phase, "Accessory", "Running -> Accessory via accessoryPressed")
		Harness.assertEqual(state.torqueMultiplier, 0, "torque gated after Running -> Accessory")

		local lowState = IgnitionLogic.createState("Accessory", 0.001)
		IgnitionLogic.step(lowState, makeInput(false, false, false), 1.0)
		Harness.assertEqual(lowState.phase, "Off", "drained battery drops Accessory to Off")
		Harness.assertEqual(lowState.lastFault, "LowBattery", "records LowBattery fault")
	end)

	Harness.test("IgnitionLogic: aborted crank triggers starter cooldown", function()
		local cfg = IgnitionLogic.DEFAULT_CONFIG
		local state = IgnitionLogic.createState("Off")

		IgnitionLogic.step(state, makeInput(true, false), 0.3)
		Harness.assertEqual(state.phase, "Cranking", "entered Cranking")

		IgnitionLogic.step(state, makeInput(false, false), 0.05)
		Harness.assertEqual(state.phase, "Off", "aborted crank returns to Off")
		Harness.assertEqual(state.torqueMultiplier, 0, "torque gated after abort")
		Harness.assertEqual(state.lastFault, "CrankAborted", "records CrankAborted fault")
		Harness.assertNear(
			state.cooldownRemainingSec,
			cfg.starterCooldownSec,
			1e-9,
			"cooldown initialized"
		)
		Harness.assertTrue(not IgnitionLogic.canCrank(state), "cannot crank during cooldown")

		IgnitionLogic.step(state, makeInput(true, false), 0.5)
		Harness.assertEqual(state.phase, "Off", "crank blocked while cooling down")
		Harness.assertEqual(state.lastFault, "Cooldown", "records Cooldown fault")
		Harness.assertNear(
			state.cooldownRemainingSec,
			cfg.starterCooldownSec - 0.5,
			1e-9,
			"cooldown counts down while blocked"
		)

		IgnitionLogic.step(state, makeInput(false, false), cfg.starterCooldownSec)
		Harness.assertNear(state.cooldownRemainingSec, 0, 1e-9, "cooldown cleared")
		Harness.assertTrue(IgnitionLogic.canCrank(state), "can crank after cooldown")

		IgnitionLogic.step(state, makeInput(true, false), cfg.crankDurationSec)
		Harness.assertEqual(state.phase, "Running", "starts cleanly once cooldown expires")

		local accState = IgnitionLogic.createState("Accessory")
		IgnitionLogic.step(accState, makeInput(true, false), 0.2)
		IgnitionLogic.step(accState, makeInput(false, false), 0.05)
		Harness.assertEqual(accState.phase, "Accessory", "aborted crank returns to Accessory")

		local killState = IgnitionLogic.createState("Accessory")
		IgnitionLogic.step(killState, makeInput(true, false), 0.2)
		IgnitionLogic.step(killState, makeInput(false, true), 0.05)
		Harness.assertEqual(killState.phase, "Off", "toggle during crank release shuts to Off")
	end)

	Harness.test("IgnitionLogic: low-RPM stall, forceStall, and restart from Stalled", function()
		local cfg = IgnitionLogic.DEFAULT_CONFIG
		local state = IgnitionLogic.createState("Running")

		IgnitionLogic.step(state, makeInput(false, false, false, 200), 0.2)
		Harness.assertEqual(state.phase, "Running", "brief low RPM does not immediately stall")
		IgnitionLogic.step(state, makeInput(false, false, false, 900), 0.05)
		Harness.assertNear(state.stallTimerSec, 0, 1e-9, "healthy RPM resets stall timer")

		IgnitionLogic.step(state, makeInput(false, false, false, 200), 0.25)
		Harness.assertEqual(state.phase, "Running", "still below stallHoldSec")
		IgnitionLogic.step(state, makeInput(false, false, false, 200), 0.25)
		Harness.assertEqual(state.phase, "Stalled", "sustained low RPM stalls engine")
		Harness.assertEqual(state.torqueMultiplier, 0, "torque gated while Stalled")
		Harness.assertEqual(state.lastFault, "Stalled", "records Stalled fault")

		IgnitionLogic.step(state, makeInput(true, false), 0.2)
		Harness.assertEqual(state.phase, "Cranking", "Stalled -> Cranking")
		IgnitionLogic.step(state, makeInput(false, false), 0.05)
		Harness.assertEqual(state.phase, "Stalled", "aborted restart returns to Stalled")

		IgnitionLogic.step(state, makeInput(false, false), cfg.starterCooldownSec)
		IgnitionLogic.step(state, makeInput(true, false), cfg.crankDurationSec)
		Harness.assertEqual(state.phase, "Running", "restarts from Stalled to Running")
		Harness.assertEqual(state.torqueMultiplier, 1, "torque restored after restart")

		IgnitionLogic.step(state, makeInput(false, false, false, 1200, true), 0.05)
		Harness.assertEqual(state.phase, "Stalled", "forceStall transitions Running -> Stalled")
		IgnitionLogic.step(state, makeInput(false, true), 0.05)
		Harness.assertEqual(state.phase, "Off", "toggle from Stalled goes to Off")

		IgnitionLogic.resetState(state, "Stalled", 1)
		IgnitionLogic.step(state, makeInput(false, false, true), 0.05)
		Harness.assertEqual(state.phase, "Accessory", "accessory from Stalled goes to Accessory")
	end)

	Harness.test("IgnitionLogic: battery limits and starter overheat protection", function()
		local low = IgnitionLogic.createState("Off", 0.05)
		Harness.assertTrue(not IgnitionLogic.canCrank(low), "low battery blocks canCrank")
		IgnitionLogic.step(low, makeInput(true, false), 0.2)
		Harness.assertEqual(low.phase, "Off", "low battery refuses to crank")
		Harness.assertEqual(low.lastFault, "LowBattery", "low battery fault recorded")

		local drainCfg = table.clone(IgnitionLogic.DEFAULT_CONFIG)
		drainCfg.batteryDrainPerSec = 0.5
		local midDrain = IgnitionLogic.createState("Off", 0.15)
		IgnitionLogic.step(midDrain, makeInput(true, false), 0.5, drainCfg)
		Harness.assertEqual(midDrain.phase, "Off", "mid-crank battery death aborts to Off")
		Harness.assertNear(midDrain.battery, 0, 1e-9, "battery clamped to 0")
		Harness.assertEqual(midDrain.lastFault, "LowBattery", "mid-crank LowBattery fault")

		local hotCfg = table.clone(IgnitionLogic.DEFAULT_CONFIG)
		hotCfg.crankDurationSec = 2.0
		hotCfg.maxCrankTimeSec = 0.5
		local hot = IgnitionLogic.createState("Off", 1.0)
		IgnitionLogic.step(hot, makeInput(true, false), 0.6, hotCfg)
		Harness.assertEqual(hot.phase, "Off", "starter overheat aborts crank")
		Harness.assertEqual(hot.lastFault, "StarterOverheat", "records StarterOverheat fault")
	end)

	Harness.test("IgnitionLogic: frame-rate invariance across 20 / 60 / 120 / 240 Hz", function()
		local cfg = IgnitionLogic.DEFAULT_CONFIG
		local expectedBattery = 1 - cfg.crankDurationSec * cfg.batteryDrainPerSec

		for _, fps in { 20, 60, 120, 240 } do
			local dt = 1 / fps
			local state = IgnitionLogic.createState("Off", 1.0)
			local crankSteps = math.round(cfg.crankDurationSec * fps)
			for _ = 1, crankSteps do
				IgnitionLogic.step(state, makeInput(true, false), dt)
			end
			Harness.assertEqual(
				state.phase,
				"Running",
				string.format("%d FPS reaches Running at exact crankDurationSec", fps)
			)
			Harness.assertNear(
				state.battery,
				expectedBattery,
				1e-9,
				string.format("%d FPS battery matches exact analytical drain", fps)
			)

			local cooldownState = IgnitionLogic.createState("Off", 1.0)
			IgnitionLogic.step(cooldownState, makeInput(true, false), dt)
			IgnitionLogic.step(cooldownState, makeInput(false, false), dt)
			local waitSteps = math.round(cfg.starterCooldownSec * fps)
			for _ = 1, waitSteps do
				IgnitionLogic.step(cooldownState, makeInput(false, false), dt)
			end
			Harness.assertTrue(
				IgnitionLogic.canCrank(cooldownState),
				string.format("%d FPS cooldown expires at exact starterCooldownSec", fps)
			)
		end
	end)

	Harness.test("IgnitionLogic: NaN, Inf, zero, and negative dt safety", function()
		local badDts = { 0, -0.1, -10, 0 / 0, math.huge, -math.huge }

		local state = IgnitionLogic.createState("Off", 0 / 0)
		Harness.assertNear(state.battery, 1, 1e-9, "NaN initial battery sanitized to 1")

		for _, badDt in badDts do
			IgnitionLogic.step(state, makeInput(true, true, true, 0 / 0, true), badDt)
			Harness.assertEqual(state.phase, "Off", "bad dt leaves Off state unchanged")
			Harness.assertEqual(state.torqueMultiplier, 0, "torque stays 0")
			Harness.assertFinite(state.battery, "battery stays finite")
			Harness.assertFinite(state.crankElapsedSec, "crankElapsedSec stays finite")
			Harness.assertFinite(state.cooldownRemainingSec, "cooldownRemainingSec stays finite")
			Harness.assertFinite(state.stallTimerSec, "stallTimerSec stays finite")
		end

		IgnitionLogic.resetState(state, "Running", 0.8)
		for _, badDt in badDts do
			IgnitionLogic.step(state, makeInput(false, true, false, 0 / 0, true), badDt)
			Harness.assertEqual(state.phase, "Running", "bad dt leaves Running state unchanged")
			Harness.assertEqual(state.torqueMultiplier, 1, "torque stays 1")
		end

		IgnitionLogic.step(state, makeInput(false, false, false, 0 / 0), 0.5)
		IgnitionLogic.step(state, makeInput(false, false, false, math.huge), 0.5)
		Harness.assertEqual(state.phase, "Running", "non-finite RPM does not falsely stall")
		Harness.assertFinite(state.stallTimerSec, "stallTimerSec finite after non-finite RPM")
	end)
end

return table.freeze(IgnitionPluginTests)
