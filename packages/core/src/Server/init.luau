--!strict

local Server = {}
local running = false

function Server.start()
	if running then
		return
	end
	running = true
end

function Server.stop()
	if not running then
		return
	end
	running = false
end

function Server.isRunning(): boolean
	return running
end

return table.freeze(Server)
