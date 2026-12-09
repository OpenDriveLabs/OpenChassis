--!strict
--!native
--!optimize 2

local SnapshotCodec = require("./SnapshotCodec")

export type VehicleSnapshot = SnapshotCodec.VehicleSnapshot

export type PlaybackBuffer = {
	playbackDelaySec: number,
	count: number,
	newestIdx: number,
	slots: { VehicleSnapshot },
}

local CAPACITY = 8
local DEFAULT_PLAYBACK_DELAY_SEC = 0.10
local MAX_EXTRAPOLATION_SEC = 0.15

local SnapshotBuffer = {}
SnapshotBuffer.CAPACITY = CAPACITY
SnapshotBuffer.DEFAULT_PLAYBACK_DELAY_SEC = DEFAULT_PLAYBACK_DELAY_SEC
SnapshotBuffer.MAX_EXTRAPOLATION_SEC = MAX_EXTRAPOLATION_SEC

local function copySnapshot(src: VehicleSnapshot, dst: VehicleSnapshot)
	dst.netId = src.netId
	dst.serverTime = src.serverTime
	dst.px = src.px
	dst.py = src.py
	dst.pz = src.pz
	dst.qx = src.qx
	dst.qy = src.qy
	dst.qz = src.qz
	dst.qw = src.qw
	dst.vx = src.vx
	dst.vy = src.vy
	dst.vz = src.vz
	dst.steerRad = src.steerRad
	dst.wheelOmegaRadSec = src.wheelOmegaRadSec
	dst.travel0 = src.travel0
	dst.travel1 = src.travel1
	dst.travel2 = src.travel2
	dst.travel3 = src.travel3
end

local function slerpQuat(
	ax: number,
	ay: number,
	az: number,
	aw: number,
	bx: number,
	by: number,
	bz: number,
	bw: number,
	alpha: number
): (number, number, number, number)
	local dot = ax * bx + ay * by + az * bz + aw * bw
	if dot < 0 then
		bx, by, bz, bw = -bx, -by, -bz, -bw
		dot = -dot
	end
	local qx: number
	local qy: number
	local qz: number
	local qw: number
	if dot > 0.9995 then
		qx = ax + (bx - ax) * alpha
		qy = ay + (by - ay) * alpha
		qz = az + (bz - az) * alpha
		qw = aw + (bw - aw) * alpha
	else
		local theta = math.acos(math.clamp(dot, -1, 1))
		local sinTheta = math.sin(theta)
		local w0 = math.sin((1 - alpha) * theta) / sinTheta
		local w1 = math.sin(alpha * theta) / sinTheta
		qx = ax * w0 + bx * w1
		qy = ay * w0 + by * w1
		qz = az * w0 + bz * w1
		qw = aw * w0 + bw * w1
	end
	local inv = 1 / math.max(math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw), 1e-8)
	return qx * inv, qy * inv, qz * inv, qw * inv
end

function SnapshotBuffer.create(playbackDelaySec: number?): PlaybackBuffer
	local slots = table.create(CAPACITY)
	for i = 1, CAPACITY do
		slots[i] = SnapshotCodec.createSnapshot()
	end
	return {
		playbackDelaySec = math.max(playbackDelaySec or DEFAULT_PLAYBACK_DELAY_SEC, 0),
		count = 0,
		newestIdx = 0,
		slots = slots,
	}
end

function SnapshotBuffer.clear(buf: PlaybackBuffer)
	buf.count = 0
	buf.newestIdx = 0
end

function SnapshotBuffer.push(buf: PlaybackBuffer, snap: VehicleSnapshot): boolean
	if buf.count > 0 then
		local newest = buf.slots[buf.newestIdx]
		if snap.serverTime <= newest.serverTime then
			if newest.serverTime - snap.serverTime > 1.0 then
				SnapshotBuffer.clear(buf)
			else
				return false
			end
		end
	end

	local nextIdx = (buf.newestIdx % CAPACITY) + 1
	copySnapshot(snap, buf.slots[nextIdx])
	buf.newestIdx = nextIdx
	if buf.count < CAPACITY then
		buf.count += 1
	end
	return true
end

function SnapshotBuffer.sampleInto(
	buf: PlaybackBuffer,
	renderServerTime: number,
	out: VehicleSnapshot
): boolean
	local count = buf.count
	if count == 0 then
		return false
	end

	local targetTime = renderServerTime - buf.playbackDelaySec
	local oldestOffset = count - 1
	local oldestIdx = ((buf.newestIdx - 1 - oldestOffset) % CAPACITY) + 1
	local oldest = buf.slots[oldestIdx]
	local newest = buf.slots[buf.newestIdx]

	if count == 1 or targetTime <= oldest.serverTime then
		copySnapshot(oldest, out)
		return true
	end

	if targetTime >= newest.serverTime then
		copySnapshot(newest, out)
		local dtExtrap = math.min(targetTime - newest.serverTime, MAX_EXTRAPOLATION_SEC)
		if dtExtrap > 0 then
			out.px += newest.vx * dtExtrap
			out.py += newest.vy * dtExtrap
			out.pz += newest.vz * dtExtrap
			out.serverTime = newest.serverTime + dtExtrap
		end
		return true
	end

	local aIdx = oldestIdx
	for _ = 1, count - 1 do
		local bIdx = (aIdx % CAPACITY) + 1
		local a = buf.slots[aIdx]
		local b = buf.slots[bIdx]
		if targetTime <= b.serverTime then
			local span = math.max(b.serverTime - a.serverTime, 1e-6)
			local alpha = math.clamp((targetTime - a.serverTime) / span, 0, 1)
			out.netId = b.netId
			out.serverTime = targetTime
			out.px = a.px + (b.px - a.px) * alpha
			out.py = a.py + (b.py - a.py) * alpha
			out.pz = a.pz + (b.pz - a.pz) * alpha
			out.qx, out.qy, out.qz, out.qw =
				slerpQuat(a.qx, a.qy, a.qz, a.qw, b.qx, b.qy, b.qz, b.qw, alpha)
			out.vx = a.vx + (b.vx - a.vx) * alpha
			out.vy = a.vy + (b.vy - a.vy) * alpha
			out.vz = a.vz + (b.vz - a.vz) * alpha
			out.steerRad = a.steerRad + (b.steerRad - a.steerRad) * alpha
			out.wheelOmegaRadSec = a.wheelOmegaRadSec
				+ (b.wheelOmegaRadSec - a.wheelOmegaRadSec) * alpha
			out.travel0 = a.travel0 + (b.travel0 - a.travel0) * alpha
			out.travel1 = a.travel1 + (b.travel1 - a.travel1) * alpha
			out.travel2 = a.travel2 + (b.travel2 - a.travel2) * alpha
			out.travel3 = a.travel3 + (b.travel3 - a.travel3) * alpha
			return true
		end
		aIdx = bIdx
	end

	copySnapshot(newest, out)
	return true
end

return table.freeze(SnapshotBuffer)
