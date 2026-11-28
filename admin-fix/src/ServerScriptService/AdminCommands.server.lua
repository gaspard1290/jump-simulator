local ADMINS = {
	"gaspard21093",
}

local BossSpawner = require(game.ServerScriptService:FindFirstChild("BossSpawner") or game.ServerScriptService.Modules.BossSpawner)

local function isAdmin(player)
	if game.CreatorId == player.UserId then return true end
	for _, name in ipairs(ADMINS) do
		if name == player.Name then return true end
	end
	return false
end

game:GetService("Players").PlayerAdded:Connect(function(player)
	player.Chatted:Connect(function(msg)
		if not isAdmin(player) then return end
		local cmd, arg = msg:lower():match("^/(%S+)%s*(%S*)")
		if cmd == "spawnboss" then
			local names = {dragon="Dragon", demon="Demon", golem="Golem", cloud="CloudKing"}
			local bossName = names[arg]
			if bossName then
				BossSpawner.spawnBoss(bossName)
			else
				player:FindFirstChild("PlayerGui") -- no-op
			end
		elseif cmd == "clearboss" then
			BossSpawner.clearBoss()
		end
	end)
end)
