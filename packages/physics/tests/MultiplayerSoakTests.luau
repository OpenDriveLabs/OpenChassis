--!strict
--!native
--!optimize 2

local IgnitionLogic = require("../../plugins/ignition/src/IgnitionLogic")
local Powertrain = require("../src/Powertrain")
local SnapshotBuffer = require("../../core/src/Shared/SnapshotBuffer")
local SnapshotCodec = require("../../core/src/Shared/SnapshotCodec")
local Units = require("../src/Units")

type PB = SnapshotBuffer.PlaybackBuffer
type Wire = { n: number, due: { number? }, bufs: { buffer } }
type Truth = { px: number, vx: number, omega: number, wheelRpm: number, gear: number }
type Link = { pb: PB, q: Wire, st: number, x: number, y: number, z: number }

local POOL, WHEEL_R, MASS_KG, MIN_RELAY_DT = 8, 0.34, 1440, 0.035
local MAX_TRACT_N = 1.2 * MASS_KG * Units.GRAVITY_EARTH_MS2
local enc, dec = SnapshotCodec.encodeInto, SnapshotCodec.decodeInto
local newSnap = SnapshotCodec.createSnapshot
local pushBuf, sampleBuf = SnapshotBuffer.push, SnapshotBuffer.sampleInto

local function makePtTune(): Powertrain.BasicPowertrainTune
	local t: any = {}
	t.idleRpm, t.peakTorqueRpm, t.redlineRpm, t.shiftUpRpm = 900, 3500, 7500, 7000
	t.shiftDownRpm, t.revBounceRpm, t.idleTorqueNm, t.peakTorqueNm = 3200, 200, 260, 460
	t.redlineTorqueNm, t.finalDrive, t.reverseRatio, t.driveBias = 310, 3.621, 3.20, 0.45
	t.gearRatios = { 3.927, 2.454, 1.785, 1.413, 1.101, 0.893 }
	t.drivetrainEfficiency, t.shiftDurationSec, t.aeroDragFactor = 0.88, 0.15, 0.42
	t.maxBrakeTorqueNm, t.brakeBias, t.maxPBrakeTorqueNm, t.pBrakeBias = 5800, 0.65, 3500, 0
	t.engineBrakeTorqueNm, t.reverseSpeedLimitMs, t.rpmResponseRate = 180, 11.5, 14.0
	t.clutchEngageSpeedMs, t.throttleRiseRate, t.throttleFallRate = 3.0, 4, 10
	t.brakeRiseRate, t.brakeFallRate = 8, 12
	return table.freeze(t :: Powertrain.BasicPowertrainTune)
end

local PT_TUNE = makePtTune()
local MultiplayerSoakTests = {}

local function isSnapValid(s: SnapshotCodec.VehicleSnapshot): boolean
	local a = math.abs
	local u = a(s.serverTime) + a(s.px) + a(s.py) + a(s.pz) + a(s.qx) + a(s.qy) + a(s.qz) + a(s.qw)
	local v = a(s.vx) + a(s.vy) + a(s.vz) + a(s.steerRad) + a(s.wheelOmegaRadSec)
	local w = u + v + a(s.travel0) + a(s.travel1) + a(s.travel2) + a(s.travel3)
	local q = s.qx * s.qx + s.qy * s.qy + s.qz * s.qz + s.qw * s.qw
	return w == w and w < math.huge and q >= 0.99 and q <= 1.01
end

local function newWire(): Wire
	local bufs = table.create(POOL)
	for i = 1, POOL do
		bufs[i] = buffer.create(SnapshotCodec.PACKET_SIZE)
	end
	return { n = 0, due = table.create(POOL), bufs = bufs }
end

local function pushWire(q: Wire, dueAt: number, src: buffer): boolean
	for i = 1, POOL do
		if q.due[i] == nil then
			q.due[i], q.n = dueAt, q.n + 1
			buffer.copy(q.bufs[i], 0, src, 0, SnapshotCodec.PACKET_SIZE)
			return true
		end
	end
	return false
end

local function popWire(q: Wire, now: number): buffer?
	if q.n > 0 then
		local due, bestI, bestT = q.due, 0, math.huge
		for i = 1, POOL do
			local t = due[i]
			if t ~= nil and t <= now and t < bestT then
				bestT, bestI = t, i
			end
		end
		if bestI > 0 then
			due[bestI], q.n = nil, q.n - 1
			return q.bufs[bestI]
		end
	end
	return nil
end

local function testTwoClientHandoff(Harness: any)
	local dt, totalTicks, handoffTick = 1 / 60, 480, 240
	local rng = Harness.createRng(20261219)
	local ptA, ptB = Powertrain.createState(PT_TUNE), Powertrain.createState(PT_TUNE)
	local ignA, ignB = IgnitionLogic.createState("Off", 1), IgnitionLogic.createState("Off", 1)
	local ptIn: any = { rawThrottle = 0, rawBrake = 0, forwardSpeedMs = 0, driveWheelAvgRadSec = 0 }
	ptIn.autoMode, ptIn.pBrake, ptIn.clutchHeld, ptIn.isOn = true, false, false, true
	ptIn.shiftUpQueued, ptIn.shiftDownQueued, ptIn.torqueMultiplier = false, false, 0
	local ptOut = Powertrain.step(ptA, PT_TUNE, ptIn, 0)
	local ignIn: IgnitionLogic.IgnitionInput = { crankHeld = false, togglePressed = false }
	local pbA, pbB = SnapshotBuffer.create(0.10), SnapshotBuffer.create(0.10)
	local qA, qB, txBuf = newWire(), newWire(), buffer.create(SnapshotCodec.PACKET_SIZE)
	local tx, rx, sm = newSnap(), newSnap(), newSnap()
	local posM, speedMs, driver, lastRelay, peakGear = 0, 0, 1, -1, 1
	local sent, rxA, rxB, oooRej, handoffPx = 0, 0, 0, 0, 0
	local repPhase: IgnitionLogic.IgnitionPhase, repBat, ignTx = "Off", 1, 0
	local prevObsPx: number?, checkedPost = nil, false
	local truth = table.create(totalTicks) :: { Truth }
	for tick = 1, totalTicks do
		local t = tick * dt
		if tick == handoffTick then
			repPhase, repBat = ignA.phase, ignA.battery
			ignB = IgnitionLogic.createState(repPhase, repBat)
			ptB = table.clone(ptA)
			ptB.forcedInduction = table.clone(ptA.forcedInduction)
			driver, handoffPx, prevObsPx = 2, Units.metersToStuds(posM), nil
			SnapshotBuffer.clear(pbA)
			SnapshotBuffer.clear(pbB)
			qB.n = 0
			table.clear(qB.due)
			local batOk = math.abs(ignB.battery - ignA.battery) <= 1e-9
			local ignOk = ignB.phase == "Running" and ignB.torqueMultiplier == 1 and batOk
			local ptOk = ptB.gear == ptA.gear and ptB.gear >= 2 and ptB.rpm > PT_TUNE.idleRpm
			Harness.assertTrue(ignOk and ptOk and ignTx == 2, "handoff engine-state parity")
		end
		local pt, ign = if driver == 1 then ptA else ptB, if driver == 1 then ignA else ignB
		local prevPhase = ign.phase
		ignIn.crankHeld = driver == 1 and t <= 0.85
		ignIn.engineRpm = if ign.phase == "Running" then pt.rpm else nil
		IgnitionLogic.step(ign, ignIn, dt)
		if ign.phase ~= prevPhase then
			repPhase, repBat, ignTx = ign.phase, ign.battery, ignTx + 1
		end
		Harness.assertEqual(repPhase, ign.phase, "replicated ignition phase parity")
		ptIn.rawThrottle = if ign.phase == "Running" and t < 6.0 then 1.0 else 0.0
		ptIn.rawBrake, ptIn.torqueMultiplier =
			if ign.phase == "Running" and t >= 6.0 then 0.45 else 0.0, ign.torqueMultiplier
		ptIn.forwardSpeedMs, ptIn.driveWheelAvgRadSec = speedMs, speedMs / WHEEL_R
		Powertrain.step(pt, PT_TUNE, ptIn, dt, ptOut)
		local dr = ptOut.wheelDriveTorqueNm
		local br = ptOut.serviceBrakeTorqueNm + ptOut.engineBrakeTorqueNm
		local tireN = math.clamp((dr - br) / WHEEL_R, -MAX_TRACT_N, MAX_TRACT_N)
		speedMs = math.max(0, speedMs + ((tireN + ptOut.aeroDragN) / MASS_KG) * dt)
		posM += speedMs * dt
		local omega = speedMs / WHEEL_R
		local px, vx = Units.metersToStuds(posM), Units.metersToStuds(speedMs)
		peakGear = math.max(peakGear, ptOut.gear)
		local wRpm = (omega * math.abs(ptOut.currentRatio) * PT_TUNE.finalDrive * 60) / Units.TWO_PI
		truth[tick] = { px = px, vx = vx, omega = omega, wheelRpm = wRpm, gear = ptOut.gear }
		if tick % 3 == 0 and t - lastRelay >= MIN_RELAY_DT then
			sent, lastRelay = sent + 1, t
			tx.netId, tx.serverTime, tx.px, tx.py, tx.pz = 42, t, px, 2, 0
			tx.qx, tx.qy, tx.qz, tx.qw, tx.vx, tx.vy, tx.vz = 0, 0, 0, 1, vx, 0, 0
			tx.steerRad, tx.wheelOmegaRadSec = 0.12 * math.sin(t), omega
			tx.travel0, tx.travel1, tx.travel2, tx.travel3 = 0.45, 0.45, 0.55, 0.55
			enc(txBuf, 0, tx)
			local dly = rng:nextRange(0.05, 0.15) + (if sent % 7 == 0 then 0.12 else 0)
			Harness.assertTrue(pushWire(if driver == 1 then qB else qA, t + dly, txBuf), "wire")
		end
		local obsQ, obsBuf = if driver == 1 then qB else qA, if driver == 1 then pbB else pbA
		local pkt = popWire(obsQ, t)
		while pkt ~= nil do
			Harness.assertTrue(dec(pkt, 0, rx) and isSnapValid(rx), "handoff decode valid")
			rxB, rxA = rxB + (if driver == 1 then 1 else 0), rxA + (if driver == 2 then 1 else 0)
			local tr = truth[math.clamp(math.round(rx.serverTime / dt), 1, tick)]
			local kRpm = (PT_TUNE.gearRatios[tr.gear] or 0) * PT_TUNE.finalDrive * 60 / Units.TWO_PI
			Harness.assertNear(rx.px, tr.px, 0.01, "wire px parity")
			Harness.assertNear(rx.vx, tr.vx, 0.055, "wire vx quantization parity")
			Harness.assertNear(rx.wheelOmegaRadSec, tr.omega, 0.025, "wire omega parity")
			Harness.assertNear(rx.wheelOmegaRadSec * kRpm, tr.wheelRpm, 0.025 * kRpm + 0.5, "RPM")
			oooRej += if pushBuf(obsBuf, rx) then 0 else 1
			pkt = popWire(obsQ, t)
		end
		if sampleBuf(obsBuf, t, sm) then
			Harness.assertTrue(isSnapValid(sm), "sampled handoff pose valid")
			local refPx = prevObsPx or (if driver == 2 and not checkedPost then handoffPx else nil)
			if refPx ~= nil then
				local dx, lim = sm.px - refPx, if prevObsPx ~= nil then 12.0 else 25.0
				Harness.assertTrue(dx >= -1e-3 and dx <= lim, "pose continuity bounded")
				checkedPost = checkedPost or prevObsPx == nil
			end
			prevObsPx = sm.px
		end
	end
	local runOk = ignB.phase == "Running" and repPhase == "Running" and ignTx == 2
	Harness.assertTrue(peakGear >= 2 and rxB >= 60 and rxA >= 60, "upshift & bidirectional stream")
	Harness.assertTrue(oooRej >= 2 and checkedPost and runOk, "OOO & Running parity")
end

local function testThirtyMinuteFourClientSoak(Harness: any)
	local totalTicks, dt, nVeh, handoffEvery = 36000, 1 / SnapshotCodec.SEND_HZ, 4, 1440
	local rng = Harness.createRng(20261220)
	local owners, lastRelay = { 1, 2, 3, 4 }, { -1, -1, -1, -1 }
	local angle, radius = { 0, math.pi * 0.5, math.pi, math.pi * 1.5 }, { 700, 760, 820, 880 }
	local vehPx, vehPz = { 700, 0, -820, 0 }, { 0, 760, 0, -880 }
	local links: { Link } = table.create(16)
	for i = 1, 16 do
		links[i] = { pb = SnapshotBuffer.create(0.10), q = newWire(), st = 0, x = 0, y = 2, z = 0 }
	end
	local txBuf = buffer.create(SnapshotCodec.PACKET_SIZE)
	local tx, relay, rx, sm = newSnap(), newSnap(), newSnap(), newSnap()
	local handoffs, decoded, decodeFails, dropped, oooRej = 0, 0, 0, 0, 0
	local maxNormJump, maxHandoffJump, gcStartKb, wallStart = 0, 0, 0, os.clock()
	for tick = 1, totalTicks do
		local t = tick * dt
		gcStartKb = if tick == 300 then gcinfo() else gcStartKb
		if tick % handoffEvery == 0 and tick < totalTicks then
			handoffs += 1
			for v = 1, nVeh do
				local prevO, nextO = owners[v], (owners[v] % nVeh) + 1
				owners[v] = nextO
				local nL, pL = links[(nextO - 1) * 4 + v], links[(prevO - 1) * 4 + v]
				SnapshotBuffer.clear(nL.pb)
				nL.q.n = 0
				table.clear(nL.q.due)
				SnapshotBuffer.clear(pL.pb)
				nL.st, pL.st, pL.x, pL.y, pL.z = 0, 2, vehPx[v], 2, vehPz[v]
			end
		end
		for v = 1, nVeh do
			local speed, r = 68 + 18 * math.sin(t * 0.13 + v * 1.1), radius[v]
			angle[v] += (speed / r) * dt
			local th = angle[v]
			local cT, sT, hy = math.cos(th), math.sin(th), (th + math.pi * 0.5) * 0.5
			local px, pz, sgn = r * cT, r * sT, if tick % 2 == 0 then -1 else 1
			local roll = 0.08 * math.sin(t * 0.4 + v)
			vehPx[v], vehPz[v] = px, pz
			tx.netId, tx.serverTime, tx.px, tx.py, tx.pz = v, t, px, 2, pz
			tx.qx, tx.qy, tx.qz, tx.qw = 0, sgn * math.sin(hy), 0, sgn * math.cos(hy)
			tx.vx, tx.vy, tx.vz = -speed * sT, 0, speed * cT
			tx.steerRad, tx.wheelOmegaRadSec = math.clamp(10 / r, -0.5, 0.5), speed * 0.28 / WHEEL_R
			tx.travel0, tx.travel1, tx.travel2, tx.travel3 = 0.5 + roll, 0.5 - roll, 0.5, 0.5
			enc(txBuf, 0, tx)
			local ok = dec(txBuf, 0, relay) and t - lastRelay[v] >= MIN_RELAY_DT
			if ok and math.abs(relay.serverTime - t) <= 2 then
				lastRelay[v] = t
				for c = 1, nVeh do
					if c ~= owners[v] then
						if rng:nextFloat() < 0.05 then
							dropped += 1
						else
							local ooo = if rng:nextFloat() < 0.02 then 0.13 else 0
							local dly = rng:nextRange(0.03, 0.18) + ooo
							pushWire(links[(c - 1) * 4 + v].q, t + dly, txBuf)
						end
					end
				end
			else
				decodeFails += 1
			end
		end
		for c = 1, nVeh do
			local base = (c - 1) * 4
			for v = 1, nVeh do
				if c ~= owners[v] then
					local lk = links[base + v]
					local pb, pkt = lk.pb, popWire(lk.q, t)
					while pkt ~= nil do
						local okRx = dec(pkt, 0, rx)
						decoded += if okRx then 1 else 0
						decodeFails += if okRx then 0 else 1
						oooRej += if okRx and not pushBuf(pb, rx) then 1 else 0
						pkt = popWire(lk.q, t)
					end
					if sampleBuf(pb, t, sm) then
						assert(isSnapValid(sm), "invalid soak sample")
						if lk.st > 0 then
							local dx, dy, dz = sm.px - lk.x, sm.py - lk.y, sm.pz - lk.z
							local j = math.sqrt(dx * dx + dy * dy + dz * dz)
							maxHandoffJump = math.max(maxHandoffJump, if lk.st == 2 then j else 0)
							maxNormJump = math.max(maxNormJump, if lk.st == 1 then j else 0)
						end
						lk.x, lk.y, lk.z, lk.st = sm.px, sm.py, sm.pz, 1
					end
				end
			end
		end
	end
	local elapsed, gcDelta = os.clock() - wallStart, math.max(0, gcinfo() - gcStartKb)
	local cap, ms = SnapshotBuffer.CAPACITY, math.round(elapsed * 1000)
	for i = 1, 16 do
		Harness.assertTrue(links[i].pb.count <= cap and #links[i].pb.slots == cap, "ring bounded")
	end
	Harness.assertTrue(handoffs == 24 and decodeFails == 0, "24 handoffs and zero decode fails")
	Harness.assertTrue(decoded > 380000 and dropped > 15000 and oooRej > 4000, "traffic profile")
	Harness.assertTrue(gcDelta <= 256 and maxNormJump <= 32 and maxHandoffJump <= 32, "soak bounds")
	Harness.assertTrue(SnapshotCodec.BANDWIDTH_KBPS <= 32.0 and elapsed < 1.5, "budgets")
	local j1, j2 = math.round(maxNormJump * 100) / 100, math.round(maxHandoffJump * 100) / 100
	print(
		`[SOAK] {ms}ms ho={handoffs} rx={decoded} drop={dropped} ooo={oooRej} j={j1}/{j2} gc={gcDelta}K`
	)
end

function MultiplayerSoakTests.register(Harness: any)
	Harness.test("Issue #56: two-client driver handoff engine-state & pose parity", function()
		testTwoClientHandoff(Harness)
	end)
	Harness.test("Issue #60: 30-minute 4-client multiplayer soak (36k ticks)", function()
		testThirtyMinuteFourClientSoak(Harness)
	end)
end

return table.freeze(MultiplayerSoakTests)
