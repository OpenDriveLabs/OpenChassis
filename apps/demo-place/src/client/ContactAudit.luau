--!strict
-- Client-side contact evidence for the obstacle scenarios (spec wheel-contact-edge-force §5.3):
-- per-corner contact states and loads on a named obstacle, and the drive torque, sampled after
-- every physics frame from the active drive session.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)
local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local WheelContact = Physics.WheelContact

export type ContactReport = {
	frames: number,
	supportedSteps: number,
	blockedSteps: number,
	airborneSteps: number,
	peakObstacleLoadN: number,
	minGroundedLoadN: number,
	positiveDriveImpulseNms: number,
	peakDriveTorqueNm: number,
}

local ContactAudit = {}

function ContactAudit.start(obstacleName: string): () -> ContactReport
	local report: ContactReport = {
		frames = 0,
		supportedSteps = 0,
		blockedSteps = 0,
		airborneSteps = 0,
		peakObstacleLoadN = 0,
		minGroundedLoadN = math.huge,
		positiveDriveImpulseNms = 0,
		peakDriveTorqueNm = 0,
	}
	local conn = RunService.Heartbeat:Connect(function(dt: number)
		local session = OpenChassisCore.Client.getActiveSession()
		if session == nil then
			return
		end
		report.frames += 1
		local driveNm = session.getState().outTorque
		report.positiveDriveImpulseNms += math.max(0, driveNm) * dt
		report.peakDriveTorqueNm = math.max(report.peakDriveTorqueNm, driveNm)
		for _, corner in session.getSuspension().corners do
			local contact = corner.contact
			if contact.state == WheelContact.AIRBORNE then
				report.airborneSteps += 1
			elseif contact.state == WheelContact.SUPPORTED then
				report.minGroundedLoadN =
					math.min(report.minGroundedLoadN, corner.output.normalForceN)
			end
			for j = 1, contact.count do
				local res = contact.results[j]
				if res ~= nil and res.Instance.Name == obstacleName then
					local candState = contact.candidates[j].state
					if candState == WheelContact.SUPPORTED then
						report.supportedSteps += 1
						report.peakObstacleLoadN =
							math.max(report.peakObstacleLoadN, corner.output.normalForceN)
					elseif candState == WheelContact.BLOCKED then
						report.blockedSteps += 1
					end
				end
			end
		end
	end)
	return function(): ContactReport
		conn:Disconnect()
		if report.minGroundedLoadN == math.huge then
			report.minGroundedLoadN = 0
		end
		return report
	end
end

return table.freeze(ContactAudit)
