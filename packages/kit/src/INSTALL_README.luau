--!strict
--[[
	OpenChassis Plug-and-Play Installation Kit
	==========================================
	Move each folder into the matching Roblox service, then DELETE this module
	and the empty numbered wrapper folders:

	  1_PutIn_ReplicatedStorage/OpenChassis     -> ReplicatedStorage
	  2_PutIn_ServerScriptService/OpenChassisServer -> ServerScriptService
	  3_PutIn_StarterPlayerScripts/OpenChassisClient -> StarterPlayer/StarterPlayerScripts
	  4_Optional_Workspace_ExampleCar/DemoCar   -> Workspace/Vehicles (optional sample car)

	Workspace & Place Checklist:
	  - Workspace.PhysicsSteppingMethod = Fixed
	  - Every vehicle Model must have CollectionService tag "Vehicle"
	  - Every vehicle Model must have string attribute TuneId = "Default" (or your Tune id)
	  - ZERO scripts inside vehicle Models (all cars share the centralized runtime)
	  - Gravity: keep default Workspace.Gravity or match your Tune GravComp value

	Full documentation: https://github.com/OpenDriveLabs/OpenChassis/blob/main/docs/guides/installation.md
]]

return true
