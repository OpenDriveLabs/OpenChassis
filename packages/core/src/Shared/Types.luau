--!strict

export type CollisionMode = "None" | "KinematicSolid"
export type AudioChannel = "Engine" | "Tires" | "Effects"

export type PhysicsModifiers = {
	torqueMultiplier: number,
	brakeBiasOffset: number,
	rideHeightOffsetMeters: number,
	extraForceWorld: vector?,
}

export type TelemetrySnapshot = {
	speedMs: number,
	engineRpm: number,
	gear: number,
	throttle: number,
	brake: number,
	steerAngleRad: number,
	absActive: boolean,
	tcsActive: boolean,
	escActive: boolean,
}

export type PluginCleanup = {
	add: (self: PluginCleanup, taskItem: (() -> ()) | RBXScriptConnection) -> (),
	clean: (self: PluginCleanup) -> (),
}

export type PhysicsHookFn = (
	telemetry: TelemetrySnapshot,
	dt: number,
	outModifiers: PhysicsModifiers
) -> ()

export type PluginInputApi = {
	addAction: (
		name: string,
		actionType: Enum.InputActionType,
		keyCode: Enum.KeyCode?
	) -> InputAction,
	rebind: (actionName: string, keyCode: Enum.KeyCode) -> boolean,
	getState: (actionName: string) -> any,
}

export type PluginAudioApi = {
	createPlayer: (channel: AudioChannel, assetId: string, looping: boolean?) -> AudioPlayer,
	setChannelVolume: (channel: AudioChannel, volume: number) -> (),
}

export type PluginNetworkApi = {
	send: (channel: string, payload: unknown) -> (),
	onReceive: (channel: string, handler: (payload: unknown) -> ()) -> RBXScriptConnection,
}

export type PluginHooksApi = {
	onPhysicsStep: (fn: PhysicsHookFn) -> () -> (),
}

export type PluginContext = {
	vehicleId: string,
	tuneId: string,
	model: Model,
	telemetry: TelemetrySnapshot,
	input: PluginInputApi,
	audio: PluginAudioApi,
	network: PluginNetworkApi,
	hooks: PluginHooksApi,
	cleanup: PluginCleanup,
}

export type VehiclePlugin = {
	id: string,
	minCoreVersion: string,
	mount: (context: PluginContext) -> (),
}

export type ScopeSummary = {
	count: number,
	meanMs: number,
	p50Ms: number,
	p95Ms: number,
	p99Ms: number,
	maxMs: number,
}

export type EngineStatsSnapshot = {
	physicsStepTimeSec: number,
	heartbeatTimeSec: number,
	frameTimeSec: number,
	dataSendKbps: number,
	dataReceiveKbps: number,
	contactsCount: number,
	primitivesCount: number,
	movingPrimitivesCount: number,
	totalMemoryMb: number,
	scriptMemoryMb: number,
	physicsCollisionMemoryMb: number,
	basePartsMemoryMb: number,
	luaHeapMb: number,
	gcInfoKb: number,
}

export type PerformanceBudgets = {
	localFrameP95Ms: number,
	localFrameP99Ms: number,
	remoteFrameP95Ms: number,
	networkKbpsPerVehicle: number,
	pureStepP95Ms: number,
}

export type BudgetCheckResult = {
	passed: boolean,
	violations: { string },
}

return table.freeze({})
