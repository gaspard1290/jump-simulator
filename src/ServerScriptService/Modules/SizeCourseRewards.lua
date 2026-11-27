--[[
	SizeCourseRewards.lua  (ModuleScript serveur)

	Coffres au bout des Parcours de géants (construits par
	Modules/Map/SizeCourses.lua, tag "SizeCourseChest").

	Toucher un coffre donne Config.SizeCourses.Courses[i].RewardMinutes
	minutes de revenu estimé, une fois toutes les RewardCooldown secondes
	par joueur et par parcours (le délai est sauvegardé).

	Anti-triche : le serveur revérifie le niveau du joueur (donc sa
	taille). Un joueur trop petit qui arriverait quand même au coffre
	(exploit, ou barrière contournée) ne gagne rien.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SizeCourseReward: RemoteEvent = Remotes:WaitForChild("SizeCourseReward")

local SizeCourseRewards = {}

-- Dernier message "reviens plus tard" envoyé (évite d'en spammer un à chaque Touched).
local lastNotice: { [Player]: number } = {}

local hooks = nil

local function onTouched(chest: BasePart, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	local data = PlayerData.Get(player)
	if not data then
		return
	end

	local course = Config.SizeCourses.Courses[chest:GetAttribute("CourseIndex")]
	if not course then
		return
	end

	-- Taille vérifiée par le serveur
	if hooks.getLevel(player) < course.RequiredLevel then
		return
	end

	local now = os.time()
	local last = data.SizeCourseClaims[course.Name] or 0
	local waitLeft = course.RewardCooldown - (now - last)
	if waitLeft > 0 then
		if os.clock() - (lastNotice[player] or 0) > 3 then
			lastNotice[player] = os.clock()
			SizeCourseReward:FireClient(player, course.Name, 0, waitLeft)
		end
		return
	end

	data.SizeCourseClaims[course.Name] = now
	hooks.onReward(player, course, course.RewardMinutes)
end

-- callbacks = { getLevel(player) -> number, onReward(player, course, minutes) }
function SizeCourseRewards.Start(callbacks)
	hooks = callbacks

	local function watch(chest: Instance)
		if chest:IsA("BasePart") then
			chest.Touched:Connect(function(hit)
				onTouched(chest, hit)
			end)
		end
	end
	CollectionService:GetInstanceAddedSignal("SizeCourseChest"):Connect(watch)
	for _, chest in CollectionService:GetTagged("SizeCourseChest") do
		watch(chest)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastNotice[player] = nil
	end)
end

return SizeCourseRewards
