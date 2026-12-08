--!strict

local Types = require(script.Parent.Shared.Types)

export type CollisionMode = Types.CollisionMode
export type PhysicsModifiers = Types.PhysicsModifiers
export type TelemetrySnapshot = Types.TelemetrySnapshot
export type PluginCleanup = Types.PluginCleanup
export type PluginContext = Types.PluginContext
export type VehiclePlugin = Types.VehiclePlugin

local SDK = {}

return table.freeze(SDK)
