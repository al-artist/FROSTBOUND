--!strict
-- Single source of truth for remote names and the folder that holds them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetSchema = {}

NetSchema.FolderName = "Remotes"

NetSchema.Remotes = {
	RequestInteract = "RemoteEvent", -- client -> server: (action, targetId)
	RequestCraft = "RemoteEvent", -- client -> server: (recipeId)
	RequestUse = "RemoteEvent", -- client -> server: (itemId)
	RequestEquip = "RemoteEvent", -- client -> server: (itemId, slot) - equip item or unequip slot
	RequestSprint = "RemoteEvent", -- client -> server: (enabled: boolean) - sprint intent (stamina/sprint authority stays on the server)
	PlayerState = "RemoteEvent", -- server -> owner: survival snapshot
	InventoryState = "RemoteEvent", -- server -> owner: inventory snapshot
	WeatherState = "RemoteEvent", -- server -> all: weather snapshot
	Notification = "RemoteEvent", -- server -> client: readable feedback toast
}

function NetSchema.EnsureFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(NetSchema.FolderName)
	if not folder then
		local created = Instance.new("Folder")
		created.Name = NetSchema.FolderName
		created.Parent = ReplicatedStorage
		folder = created
	end
	return folder :: Folder
end

function NetSchema.EnsureAll(): Folder
	local folder = NetSchema.EnsureFolder()
	for name, className in pairs(NetSchema.Remotes) do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new(className)
			remote.Name = name
			remote.Parent = folder
		end
	end
	return folder
end

function NetSchema.Get(name: string): RemoteEvent
	local folder = NetSchema.EnsureFolder()
	local remote = folder:WaitForChild(name, 15)
	assert(remote and remote:IsA("RemoteEvent"), "FROSTBOUND: missing remote " .. tostring(name))
	return remote :: RemoteEvent
end

return NetSchema
