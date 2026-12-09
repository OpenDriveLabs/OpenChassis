--!strict

local Types = require("../Shared/Types")

type AudioChannel = Types.AudioChannel

export type AudioRigHandle = {
	createPlayer: (channel: AudioChannel, assetId: string, looping: boolean?) -> AudioPlayer,
	setChannelVolume: (channel: AudioChannel, volume: number) -> (),
	setMasterVolume: (volume: number) -> (),
	getEmitter: () -> AudioEmitter,
	destroy: () -> (),
}

local AudioRig = {}

local function wireNodes(source: Instance, target: Instance, parent: Instance): Wire
	local wire = Instance.new("Wire")
	wire.SourceInstance = source
	wire.TargetInstance = target
	wire.Parent = parent
	return wire
end

function AudioRig.create(hostPart: BasePart): AudioRigHandle
	local folder = Instance.new("Folder")
	folder.Name = "#OpenChassisAudio"
	folder.Parent = hostPart

	local emitter = Instance.new("AudioEmitter")
	emitter.Name = "VehicleEmitter"
	emitter.Parent = hostPart

	local masterFader = Instance.new("AudioFader")
	masterFader.Name = "MasterFader"
	masterFader.Volume = 1
	masterFader.Parent = folder
	wireNodes(masterFader, emitter, folder)

	local channels: { [AudioChannel]: AudioFader } = {}
	local function addChannel(channelName: AudioChannel)
		local fader = Instance.new("AudioFader")
		fader.Name = channelName .. "Fader"
		fader.Volume = 1
		fader.Parent = folder
		wireNodes(fader, masterFader, folder)
		channels[channelName] = fader
	end
	addChannel("Engine")
	addChannel("Tires")
	addChannel("Effects")

	local destroyed = false
	return {
		createPlayer = function(
			channel: AudioChannel,
			assetId: string,
			looping: boolean?
		): AudioPlayer
			local fader = channels[channel] or masterFader
			local player = Instance.new("AudioPlayer")
			player.Name = channel .. "Player"
			player.Asset = assetId
			player.Looping = looping == true
			player.Volume = 1
			player.Parent = folder
			wireNodes(player, fader, player)
			return player
		end,
		setChannelVolume = function(channel: AudioChannel, volume: number)
			local fader: AudioFader? = channels[channel]
			if fader ~= nil and not destroyed then
				fader.Volume = math.clamp(volume, 0, 2)
			end
		end,
		setMasterVolume = function(volume: number)
			if not destroyed then
				masterFader.Volume = math.clamp(volume, 0, 2)
			end
		end,
		getEmitter = function(): AudioEmitter
			return emitter
		end,
		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			table.clear(channels)
			emitter:Destroy()
			folder:Destroy()
		end,
	}
end

return table.freeze(AudioRig)
