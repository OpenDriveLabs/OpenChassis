--!strict

local Client = require("@self/Client")
local Profiler = require("@self/Shared/Profiler")
local SDK = require("@self/SDK")
local Server = require("@self/Server")
local TuneTypes = require("@self/Shared/TuneTypes")
local Tunes = require("@self/Shared/Tunes")
local Types = require("@self/Shared/Types")
local VehicleRegistry = require("@self/Shared/VehicleRegistry")
local VehicleRig = require("@self/Shared/VehicleRig")
local Version = require("@self/Shared/Version")

export type CollisionMode = Types.CollisionMode
export type PhysicsModifiers = Types.PhysicsModifiers
export type TelemetrySnapshot = Types.TelemetrySnapshot
export type PluginCleanup = Types.PluginCleanup
export type PluginContext = Types.PluginContext
export type VehiclePlugin = Types.VehiclePlugin
export type ScopeSummary = Types.ScopeSummary
export type EngineStatsSnapshot = Types.EngineStatsSnapshot
export type PerformanceBudgets = Types.PerformanceBudgets
export type BudgetCheckResult = Types.BudgetCheckResult
export type VehicleTune = TuneTypes.VehicleTune
export type ResolvedRig = VehicleRig.ResolvedRig
export type RegisteredVehicle = VehicleRegistry.RegisteredVehicle

local OpenChassisCore = {}
OpenChassisCore.Version = Version
OpenChassisCore.Profiler = Profiler
OpenChassisCore.Tunes = Tunes
OpenChassisCore.VehicleRig = VehicleRig
OpenChassisCore.VehicleRegistry = VehicleRegistry
OpenChassisCore.Server = Server
OpenChassisCore.Client = Client
OpenChassisCore.SDK = SDK

return table.freeze(OpenChassisCore)
