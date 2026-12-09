--!strict

local EngineAudioPlugin = require("@self/OfficialPlugins/EngineAudioPlugin")
local NitrousBoostPlugin = require("@self/OfficialPlugins/NitrousBoostPlugin")
local PluginHost = require("@self/PluginHost")
local PluginRegistry = require("@self/PluginRegistry")
local Types = require(script.Parent.Shared.Types)

export type CollisionMode = Types.CollisionMode
export type AudioChannel = Types.AudioChannel
export type PhysicsModifiers = Types.PhysicsModifiers
export type TelemetrySnapshot = Types.TelemetrySnapshot
export type PluginCleanup = Types.PluginCleanup
export type PluginContext = Types.PluginContext
export type VehiclePlugin = Types.VehiclePlugin
export type PluginHostHandle = PluginHost.PluginHostHandle

local SDK = {}

SDK.registerPlugin = PluginRegistry.register
SDK.unregisterPlugin = PluginRegistry.unregister
SDK.getPlugins = PluginRegistry.getAll
SDK.clearPlugins = PluginRegistry.clear
SDK.createCleanup = PluginRegistry.createCleanup
SDK.resetModifiers = PluginRegistry.resetModifiers
SDK.clampModifiers = PluginRegistry.clampModifiers
SDK.PluginHost = PluginHost
SDK.OfficialPlugins = table.freeze({
	EngineAudioPlugin = EngineAudioPlugin,
	NitrousBoostPlugin = NitrousBoostPlugin,
})

return table.freeze(SDK)
