--!strict
-- Small Trove-style cleanup bag. Everything a run (or a character, or a held item) owns goes in one of these,
-- and `Destroy` releases it all in reverse order: connections disconnect, instances destroy, threads cancel,
-- callbacks run. Safe to call `Destroy` more than once; anything added after destruction is released at once.

export type Cleaner = {
	Add: <T>(self: Cleaner, item: T) -> T,
	Connect: (self: Cleaner, signal: any, callback: (...any) -> ()) -> RBXScriptConnection,
	Destroy: (self: Cleaner) -> (),
	IsDestroyed: (self: Cleaner) -> boolean,
}

local Cleaner = {}
Cleaner.__index = Cleaner

local function release(item: any)
	local kind = typeof(item)
	if kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	elseif kind == "function" then
		item()
	elseif kind == "thread" then
		if coroutine.status(item) ~= "dead" then
			pcall(task.cancel, item)
		end
	elseif kind == "table" then
		if type(item.Destroy) == "function" then
			item:Destroy()
		elseif type(item.Disconnect) == "function" then
			item:Disconnect()
		end
	end
end

function Cleaner.new(): Cleaner
	local self = setmetatable({ _items = {} :: { any }, _destroyed = false }, Cleaner)
	return (self :: any) :: Cleaner
end

function Cleaner.Add(self: any, item: any): any
	if self._destroyed then
		local ok, message = pcall(function()
			release(item)
		end)
		if not ok then
			warn(`[Cleaner] late release failed: {message}`)
		end
		return item
	end
	table.insert(self._items, item)
	return item
end

function Cleaner.Connect(self: any, signal: any, callback: (...any) -> ()): RBXScriptConnection
	local connection = signal:Connect(callback)
	Cleaner.Add(self, connection)
	return connection
end

function Cleaner.IsDestroyed(self: any): boolean
	return self._destroyed
end

function Cleaner.Destroy(self: any)
	if self._destroyed then
		return
	end
	self._destroyed = true
	local items = self._items
	self._items = {}
	for index = #items, 1, -1 do
		local ok, message = pcall(function()
			release(items[index])
		end)
		if not ok then
			warn(`[Cleaner] release failed: {message}`)
		end
	end
end

return Cleaner
