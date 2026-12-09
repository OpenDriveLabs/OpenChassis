--!strict
--!native
--!optimize 2

export type VehicleSnapshot = {
	netId: number,
	serverTime: number,
	px: number,
	py: number,
	pz: number,
	qx: number,
	qy: number,
	qz: number,
	qw: number,
	vx: number,
	vy: number,
	vz: number,
	steerRad: number,
	wheelOmegaRadSec: number,
	travel0: number,
	travel1: number,
	travel2: number,
	travel3: number,
}

local QUAT_SCALE = 32767
local INV_QUAT_SCALE = 1 / QUAT_SCALE
local VEL_SCALE = 20
local INV_VEL_SCALE = 0.05
local STEER_SCALE = 10000
local INV_STEER_SCALE = 0.0001
local OMEGA_SCALE = 50
local INV_OMEGA_SCALE = 0.02

local SnapshotCodec = {}

SnapshotCodec.PACKET_SIZE = 44
SnapshotCodec.SEND_HZ = 20
SnapshotCodec.BANDWIDTH_KBPS = (SnapshotCodec.PACKET_SIZE * 8 * SnapshotCodec.SEND_HZ) / 1000

local function finiteOr(value: number, fallback: number): number
	if value ~= value or math.abs(value) == math.huge then
		return fallback
	end
	return value
end

local function packI16(value: number, scale: number): number
	local scaled = math.round(finiteOr(value, 0) * scale)
	return math.clamp(scaled, -32767, 32767)
end

local function packU8(ratio: number): number
	return math.round(math.clamp(finiteOr(ratio, 0), 0, 1) * 255)
end

function SnapshotCodec.createSnapshot(): VehicleSnapshot
	return {
		netId = 0,
		serverTime = 0,
		px = 0,
		py = 0,
		pz = 0,
		qx = 0,
		qy = 0,
		qz = 0,
		qw = 1,
		vx = 0,
		vy = 0,
		vz = 0,
		steerRad = 0,
		wheelOmegaRadSec = 0,
		travel0 = 0,
		travel1 = 0,
		travel2 = 0,
		travel3 = 0,
	}
end

function SnapshotCodec.matrixToQuat(
	r00: number,
	r01: number,
	r02: number,
	r10: number,
	r11: number,
	r12: number,
	r20: number,
	r21: number,
	r22: number
): (number, number, number, number)
	local trace = r00 + r11 + r22
	local qx: number
	local qy: number
	local qz: number
	local qw: number
	if trace > 0 then
		local s = math.sqrt(trace + 1) * 2
		qw = 0.25 * s
		qx = (r21 - r12) / s
		qy = (r02 - r20) / s
		qz = (r10 - r01) / s
	elseif r00 > r11 and r00 > r22 then
		local s = math.sqrt(1 + r00 - r11 - r22) * 2
		qw = (r21 - r12) / s
		qx = 0.25 * s
		qy = (r01 + r10) / s
		qz = (r02 + r20) / s
	elseif r11 > r22 then
		local s = math.sqrt(1 + r11 - r00 - r22) * 2
		qw = (r02 - r20) / s
		qx = (r01 + r10) / s
		qy = 0.25 * s
		qz = (r12 + r21) / s
	else
		local s = math.sqrt(1 + r22 - r00 - r11) * 2
		qw = (r10 - r01) / s
		qx = (r02 + r20) / s
		qy = (r12 + r21) / s
		qz = 0.25 * s
	end
	local mag = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
	if mag < 1e-8 or mag ~= mag then
		return 0, 0, 0, 1
	end
	local inv = 1 / mag
	return qx * inv, qy * inv, qz * inv, qw * inv
end

function SnapshotCodec.encodeInto(buf: buffer, offset: number, snap: VehicleSnapshot)
	local qx = finiteOr(snap.qx, 0)
	local qy = finiteOr(snap.qy, 0)
	local qz = finiteOr(snap.qz, 0)
	local qw = finiteOr(snap.qw, 1)
	local qMag = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
	if qMag < 1e-8 then
		qx, qy, qz, qw = 0, 0, 0, 1
	else
		local inv = 1 / qMag
		qx *= inv
		qy *= inv
		qz *= inv
		qw *= inv
	end

	buffer.writeu16(buf, offset, math.clamp(math.round(finiteOr(snap.netId, 0)), 0, 65535))
	buffer.writef64(buf, offset + 2, finiteOr(snap.serverTime, 0))
	buffer.writef32(buf, offset + 10, finiteOr(snap.px, 0))
	buffer.writef32(buf, offset + 14, finiteOr(snap.py, 0))
	buffer.writef32(buf, offset + 18, finiteOr(snap.pz, 0))
	buffer.writei16(buf, offset + 22, packI16(qx, QUAT_SCALE))
	buffer.writei16(buf, offset + 24, packI16(qy, QUAT_SCALE))
	buffer.writei16(buf, offset + 26, packI16(qz, QUAT_SCALE))
	buffer.writei16(buf, offset + 28, packI16(qw, QUAT_SCALE))
	buffer.writei16(buf, offset + 30, packI16(snap.vx, VEL_SCALE))
	buffer.writei16(buf, offset + 32, packI16(snap.vy, VEL_SCALE))
	buffer.writei16(buf, offset + 34, packI16(snap.vz, VEL_SCALE))
	buffer.writei16(buf, offset + 36, packI16(snap.steerRad, STEER_SCALE))
	buffer.writei16(buf, offset + 38, packI16(snap.wheelOmegaRadSec, OMEGA_SCALE))
	buffer.writeu8(buf, offset + 40, packU8(snap.travel0))
	buffer.writeu8(buf, offset + 41, packU8(snap.travel1))
	buffer.writeu8(buf, offset + 42, packU8(snap.travel2))
	buffer.writeu8(buf, offset + 43, packU8(snap.travel3))
end

function SnapshotCodec.decodeInto(buf: buffer, offset: number, out: VehicleSnapshot): boolean
	if offset < 0 or offset + SnapshotCodec.PACKET_SIZE > buffer.len(buf) then
		return false
	end

	local serverTime = buffer.readf64(buf, offset + 2)
	local px = buffer.readf32(buf, offset + 10)
	local py = buffer.readf32(buf, offset + 14)
	local pz = buffer.readf32(buf, offset + 18)
	if serverTime ~= serverTime or px ~= px or py ~= py or pz ~= pz then
		return false
	end

	local qx = buffer.readi16(buf, offset + 22) * INV_QUAT_SCALE
	local qy = buffer.readi16(buf, offset + 24) * INV_QUAT_SCALE
	local qz = buffer.readi16(buf, offset + 26) * INV_QUAT_SCALE
	local qw = buffer.readi16(buf, offset + 28) * INV_QUAT_SCALE
	local qMag = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
	if qMag < 1e-6 then
		qx, qy, qz, qw = 0, 0, 0, 1
	else
		local inv = 1 / qMag
		qx *= inv
		qy *= inv
		qz *= inv
		qw *= inv
	end

	out.netId = buffer.readu16(buf, offset)
	out.serverTime = serverTime
	out.px = px
	out.py = py
	out.pz = pz
	out.qx = qx
	out.qy = qy
	out.qz = qz
	out.qw = qw
	out.vx = buffer.readi16(buf, offset + 30) * INV_VEL_SCALE
	out.vy = buffer.readi16(buf, offset + 32) * INV_VEL_SCALE
	out.vz = buffer.readi16(buf, offset + 34) * INV_VEL_SCALE
	out.steerRad = buffer.readi16(buf, offset + 36) * INV_STEER_SCALE
	out.wheelOmegaRadSec = buffer.readi16(buf, offset + 38) * INV_OMEGA_SCALE
	out.travel0 = buffer.readu8(buf, offset + 40) / 255
	out.travel1 = buffer.readu8(buf, offset + 41) / 255
	out.travel2 = buffer.readu8(buf, offset + 42) / 255
	out.travel3 = buffer.readu8(buf, offset + 43) / 255
	return true
end

return table.freeze(SnapshotCodec)
