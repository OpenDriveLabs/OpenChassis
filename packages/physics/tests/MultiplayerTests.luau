--!strict

local SnapshotBuffer = require("../../core/src/Shared/SnapshotBuffer")
local SnapshotCodec = require("../../core/src/Shared/SnapshotCodec")

local MultiplayerTests = {}

function MultiplayerTests.register(Harness: any)
	Harness.test("SnapshotCodec: 44-byte buffer round-trip fuzz and clamping guards", function()
		Harness.assertEqual(SnapshotCodec.PACKET_SIZE, 44, "44-byte snapshot wire size")
		Harness.assertTrue(
			SnapshotCodec.BANDWIDTH_KBPS < 32.0 and SnapshotCodec.BANDWIDTH_KBPS > 5.0,
			"20 Hz bandwidth well below 32 Kbps budget"
		)

		local buf = buffer.create(SnapshotCodec.PACKET_SIZE)
		local src = SnapshotCodec.createSnapshot()
		local dst = SnapshotCodec.createSnapshot()
		local rng = Harness.createRng(20261209)

		for i = 1, 1000 do
			local yaw = rng:nextRange(-math.pi, math.pi)
			local pitch = rng:nextRange(-0.5, 0.5)
			local roll = rng:nextRange(-0.5, 0.5)
			local cy, sy = math.cos(yaw * 0.5), math.sin(yaw * 0.5)
			local cp, sp = math.cos(pitch * 0.5), math.sin(pitch * 0.5)
			local cr, sr = math.cos(roll * 0.5), math.sin(roll * 0.5)

			src.netId = (i % 65000) + 1
			src.serverTime = 100 + i * 0.05
			src.px = rng:nextRange(-2000, 2000)
			src.py = rng:nextRange(-50, 500)
			src.pz = rng:nextRange(-2000, 2000)
			src.qx = sr * cp * cy - cr * sp * sy
			src.qy = cr * sp * cy + sr * cp * sy
			src.qz = cr * cp * sy - sr * sp * cy
			src.qw = cr * cp * cy + sr * sp * sy
			src.vx = rng:nextRange(-400, 400)
			src.vy = rng:nextRange(-100, 100)
			src.vz = rng:nextRange(-400, 400)
			src.steerRad = rng:nextRange(-0.7, 0.7)
			src.wheelOmegaRadSec = rng:nextRange(-250, 250)
			src.travel0 = rng:nextRange(0, 1)
			src.travel1 = rng:nextRange(0, 1)
			src.travel2 = rng:nextRange(0, 1)
			src.travel3 = rng:nextRange(0, 1)

			SnapshotCodec.encodeInto(buf, 0, src)
			local ok = SnapshotCodec.decodeInto(buf, 0, dst)
			Harness.assertTrue(ok, string.format("decode ok #%d", i))
			Harness.assertEqual(dst.netId, src.netId, "netId round-trip")
			Harness.assertNear(dst.serverTime, src.serverTime, 1e-9, "serverTime round-trip")
			Harness.assertNear(dst.px, src.px, 1e-3, "px round-trip")
			Harness.assertNear(dst.py, src.py, 1e-3, "py round-trip")
			Harness.assertNear(dst.pz, src.pz, 1e-3, "pz round-trip")
			local qDot =
				math.abs(dst.qx * src.qx + dst.qy * src.qy + dst.qz * src.qz + dst.qw * src.qw)
			Harness.assertTrue(qDot >= 0.9999, "quaternion dot >= 0.9999")
			Harness.assertNear(dst.vx, src.vx, 0.03, "vx quantized")
			Harness.assertNear(dst.vy, src.vy, 0.03, "vy quantized")
			Harness.assertNear(dst.vz, src.vz, 0.03, "vz quantized")
			Harness.assertNear(dst.steerRad, src.steerRad, 0.0002, "steerRad quantized")
			Harness.assertNear(dst.wheelOmegaRadSec, src.wheelOmegaRadSec, 0.02, "omega quantized")
			Harness.assertNear(dst.travel0, src.travel0, 0.005, "travel0 quantized")
			Harness.assertNear(dst.travel3, src.travel3, 0.005, "travel3 quantized")
		end

		local tinyBuf = buffer.create(12)
		Harness.assertTrue(not SnapshotCodec.decodeInto(tinyBuf, 0, dst), "reject short buffer")

		src.px = 0 / 0
		src.qw = 0
		src.travel1 = 3.5
		SnapshotCodec.encodeInto(buf, 0, src)
		Harness.assertTrue(SnapshotCodec.decodeInto(buf, 0, dst), "NaN guarded on encode")
		Harness.assertEqual(dst.travel1, 1.0, "travel clamped to 1.0")
	end)

	Harness.test(
		"SnapshotBuffer: 100 ms interpolation, shortest-path slerp, and extrapolation cap",
		function()
			local pb = SnapshotBuffer.create(0.10)
			local s = SnapshotCodec.createSnapshot()
			local out = SnapshotCodec.createSnapshot()

			s.netId = 1
			s.serverTime = 10.00
			s.px, s.py, s.pz = 0, 2, 0
			s.qx, s.qy, s.qz, s.qw = 0, 0, 0, 1
			s.vx, s.vy, s.vz = 20, 0, 0
			s.steerRad = 0.1
			s.travel0 = 0.2
			Harness.assertTrue(SnapshotBuffer.push(pb, s), "push t=10.00")

			-- Stale packet rejected
			s.serverTime = 9.95
			Harness.assertTrue(not SnapshotBuffer.push(pb, s), "reject stale packet")

			-- Antipodal second quaternion at t=10.05 (should slerp shortest path cleanly)
			s.serverTime = 10.05
			s.px = 1.0
			s.qx, s.qy, s.qz, s.qw = 0, -math.sin(0.25), 0, -math.cos(0.25)
			s.steerRad = 0.3
			s.travel0 = 0.8
			Harness.assertTrue(SnapshotBuffer.push(pb, s), "push t=10.05")

			-- Sample at renderTime = 10.125 -> delayed targetTime = 10.025 (alpha = 0.5)
			Harness.assertTrue(SnapshotBuffer.sampleInto(pb, 10.125, out), "sample mid-interval")
			Harness.assertNear(out.px, 0.5, 1e-6, "interpolated px at 50%")
			Harness.assertNear(out.steerRad, 0.2, 1e-6, "interpolated steerRad at 50%")
			Harness.assertNear(out.travel0, 0.5, 1e-6, "interpolated travel0 at 50%")
			Harness.assertTrue(out.qw < -0.99 or out.qw > 0.96, "shortest-path slerp stayed valid")

			-- Extrapolation beyond newest capped at 0.15s -> renderTime = 10.50 -> targetTime = 10.40 -> cap at +0.15s * vx(20) = 4.0
			Harness.assertTrue(SnapshotBuffer.sampleInto(pb, 10.50, out), "sample extrapolated")
			Harness.assertNear(
				out.px,
				1.0 + 20 * 0.15,
				1e-6,
				"extrapolation strictly capped at 150ms"
			)
		end
	)

	Harness.test(
		"HotPath Perf: 5,000 snapshot encode + decode + sample within p95 <= 0.05 ms",
		function()
			local buf = buffer.create(SnapshotCodec.PACKET_SIZE)
			local tx = SnapshotCodec.createSnapshot()
			local rx = SnapshotCodec.createSnapshot()
			local out = SnapshotCodec.createSnapshot()
			local pb = SnapshotBuffer.create(0.10)
			tx.netId = 7
			tx.serverTime = 1.0
			tx.vx = 30
			SnapshotBuffer.push(pb, tx)
			tx.serverTime = 1.05
			tx.px = 1.5
			SnapshotBuffer.push(pb, tx)

			local sink = 0
			local bench = Harness.benchmarkHotPath("SnapshotPipeline", 5000, function(i)
				tx.serverTime = 1.10 + (i % 10) * 0.05
				tx.px = 2.0 + (i % 10) * 0.5
				SnapshotCodec.encodeInto(buf, 0, tx)
				SnapshotCodec.decodeInto(buf, 0, rx)
				SnapshotBuffer.sampleInto(pb, 1.125, out)
				sink += out.px
			end, 0.05, 128)
			Harness.assertFinite(sink, "snapshot benchmark sink")
			print(
				string.format(
					"[BENCH] %s: mean=%.5f ms p95=%.5f ms max=%.5f ms gcDelta=%.2f KB",
					bench.label,
					bench.meanMs,
					bench.p95Ms,
					bench.maxMs,
					bench.gcDeltaKb
				)
			)
		end
	)
end

return table.freeze(MultiplayerTests)
