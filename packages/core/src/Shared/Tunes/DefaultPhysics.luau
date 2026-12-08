--!strict

local PhysicsTuneTypes = require("../PhysicsTuneTypes")

export type DefaultPhysicsBundle = {
	ShapecastSuspension: PhysicsTuneTypes.ShapecastSuspensionTune,
	BasicTire: PhysicsTuneTypes.BasicTireTune,
	BasicSteering: PhysicsTuneTypes.BasicSteeringTune,
	BasicPowertrain: PhysicsTuneTypes.BasicPowertrainTune,
}

local DefaultPhysics: DefaultPhysicsBundle = {
	ShapecastSuspension = {
		FrontFrequencyHz = 2.0,
		RearFrequencyHz = 2.1,
		FrontDampingBump = 0.45,
		FrontDampingRebound = 0.65,
		RearDampingBump = 0.45,
		RearDampingRebound = 0.65,
		FrontRestLengthMeters = 0.42,
		RearRestLengthMeters = 0.42,
		BumpStopRatio = 0.82,
		BumpStopStiffnessRatio = 6.0,
		CastStartMarginMeters = 0.25,
		VisualGripMu = 1.15,
	},
	BasicTire = {
		gripMu = 1.20,
		corneringStiffnessNorm = 18.0,
		rollingResistanceCoeff = 0.015,
		lowSpeedThresholdMs = 1.5,
		lowSpeedLatDampingRate = 14.0,
		restLongDampingRate = 10.0,
	},
	BasicSteering = {
		maxSteerDeg = 24,
		ackermannFactor = 1.0,
		steerDecaySpeedMs = 40,
		minSteerRatio = 0.25,
		steerRatePerSec = 5.0,
		returnRatePerSec = 10.0,
		steerSpeedDecayMs = 50,
		minSteerSpeedRatio = 0.55,
	},
	BasicPowertrain = {
		idleRpm = 900,
		peakTorqueRpm = 3500,
		redlineRpm = 7500,
		shiftUpRpm = 7000,
		shiftDownRpm = 3200,
		revBounceRpm = 200,
		idleTorqueNm = 260,
		peakTorqueNm = 460,
		redlineTorqueNm = 310,
		finalDrive = 3.621,
		gearRatios = { 3.927, 2.454, 1.785, 1.413, 1.101, 0.893 },
		reverseRatio = 3.20,
		drivetrainEfficiency = 0.88,
		shiftDurationSec = 0.15,
		driveBias = 0.45,
		maxBrakeTorqueNm = 7000,
		brakeBias = 0.65,
		maxPBrakeTorqueNm = 3500,
		pBrakeBias = 0,
		engineBrakeTorqueNm = 180,
		aeroDragFactor = 0.42,
		reverseSpeedLimitMs = 11.5,
		rpmResponseRate = 14.0,
		clutchEngageSpeedMs = 3.0,
		throttleRiseRate = 4.0,
		throttleFallRate = 10.0,
		brakeRiseRate = 8.0,
		brakeFallRate = 12.0,
	},
}

return table.freeze(DefaultPhysics)
