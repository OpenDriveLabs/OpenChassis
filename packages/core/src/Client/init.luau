--!strict

local Client = {}
local running = false

function Client.start()
	if running then
		return
	end
	running = true
end

function Client.stop()
	if not running then
		return
	end
	running = false
end

function Client.isRunning(): boolean
	return running
end

return table.freeze(Client)
