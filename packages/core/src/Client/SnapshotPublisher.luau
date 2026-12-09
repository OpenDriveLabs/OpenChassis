--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SnapshotCodec = require("../Shared/SnapshotCodec")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")

type SuspensionState = SuspensionRuntime.SuspensionState

local SnapshotPublisher = {}

local function resolveRemote(): UnreliableRemoteEvent?
	local root = ReplicatedStorage:FindFirstChild("OpenChassis")
	local remotes = if root ~= nil then root:FindFirstChild("Remotes") else nil
	local ev = if remotes ~= nil then remotes:FindFirstChild("VehicleSnapshot") else nil
	return if ev ~= nil and ev:IsA("UnreliableRemoteEvent") then ev else nil
end

local function packRatio(corners: { SuspensionRuntime.WheelCornerState }, index: number): number
	local corner = corners[index]
	if corner == nil then
		return 0
	end
	return math.clamp(corner.currTravelMeters / math.max(corner.tune.restLengthMeters, 0.01), 0, 1)
end

function SnapshotPublisher.create()
	local txBuf = buffer.create(SnapshotCodec.PACKET_SIZE)
	local txSnap = SnapshotCodec.createSnapshot()
	local txRemote = resolveRemote()

	return function(
		model: Model,
		weightBrick: BasePart,
		susState: SuspensionState,
		steerRad: number
	)
		local netIdAttr = model:GetAttribute("OpenChassisNetId")
		local netId = if typeof(netIdAttr) == "number" then math.floor(netIdAttr) else 0
		if txRemote == nil then
			txRemote = resolveRemote()
		end
		if netId <= 0 or txRemote == nil then
			return
		end

		local cf = weightBrick.CFrame
		local vel = weightBrick.AssemblyLinearVelocity
		local px, py, pz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
		local qx, qy, qz, qw =
			SnapshotCodec.matrixToQuat(r00, r01, r02, r10, r11, r12, r20, r21, r22)
		local corners = susState.corners
		local omegaSum = 0
		for _, corner in corners do
			omegaSum += corner.wheelOmegaRadSec
		end

		txSnap.netId = netId
		txSnap.serverTime = Workspace:GetServerTimeNow()
		txSnap.px, txSnap.py, txSnap.pz = px, py, pz
		txSnap.qx, txSnap.qy, txSnap.qz, txSnap.qw = qx, qy, qz, qw
		txSnap.vx, txSnap.vy, txSnap.vz = vel.X, vel.Y, vel.Z
		txSnap.steerRad = steerRad
		txSnap.wheelOmegaRadSec = if #corners > 0 then omegaSum / #corners else 0
		txSnap.travel0 = packRatio(corners, 1)
		txSnap.travel1 = packRatio(corners, 2)
		txSnap.travel2 = packRatio(corners, 3)
		txSnap.travel3 = packRatio(corners, 4)
		SnapshotCodec.encodeInto(txBuf, 0, txSnap)
		txRemote:FireServer(txBuf)
	end
end

return table.freeze(SnapshotPublisher)
