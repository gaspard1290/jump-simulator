--[[
	Alias : ReplicatedStorage.Config -> ReplicatedStorage.Shared.Config
	Les deux chemins renvoient exactement le même module.
]]
return require(script.Parent:WaitForChild("Shared"):WaitForChild("Config"))
