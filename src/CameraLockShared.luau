--!strict
--[[
	CameraLockShared (ModuleScript) - ReplicatedStorage.CameraLockShared
	Single source of truth for lobby membership and naming, used by both the GUI list
	(CameraLockGuiClient) and the controller (CameraLockController).

	A lobby member is either another player (always listed, even while loading or defeated)
	or a tagged model when Config.IncludeTaggedTargets is true. A member is "ready"
	when it can currently be locked: alive, with a Humanoid and root part, and (for players)
	not a teammate while teammate avoidance is on.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("CameraLockConfig"))

export type LobbyMember = {
	target: Player | Model, -- what a lobby click sends to the controller
	character: Model?,
	humanoid: Humanoid?,
	root: BasePart?,
	player: Player?,
	displayName: string,
	isTeammate: boolean,
	isReady: boolean,
}

local Shared = {}

function Shared.getHumanoid(character: Model): Humanoid?
	return character:FindFirstChildOfClass("Humanoid")
end

function Shared.getRoot(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	local primary = character.PrimaryPart
	if primary ~= nil and primary:IsA("BasePart") then
		return primary
	end
	return nil
end

function Shared.isTeammate(localPlayer: Player, otherPlayer: Player, excludeTeammates: boolean): boolean
	if not excludeTeammates then
		return false
	end
	local myTeam = localPlayer.Team
	return myTeam ~= nil and myTeam == otherPlayer.Team
end

function Shared.getDisplayName(targetPlayer: Player?, humanoid: Humanoid?, character: Model?): string
	if targetPlayer ~= nil then
		if targetPlayer.DisplayName ~= "" then
			return targetPlayer.DisplayName
		end
		return targetPlayer.Name
	end
	if humanoid ~= nil and humanoid.DisplayName ~= "" then
		return humanoid.DisplayName
	end
	if character ~= nil then
		return character.Name
	end
	return "Target"
end

function Shared.getLobbyMembers(localPlayer: Player, excludeTeammates: boolean?): { LobbyMember }
	local skipTeammates = if excludeTeammates == nil then Config.ExcludeTeammates else excludeTeammates
	local members: { LobbyMember } = {}
	local seen: { [Model]: boolean } = {}

	for _, otherPlayer in Players:GetPlayers() do
		if otherPlayer ~= localPlayer then
			local character = otherPlayer.Character
			if character ~= nil and not character:IsDescendantOf(Workspace) then
				character = nil
			end
			local humanoid = if character ~= nil then Shared.getHumanoid(character) else nil
			local root = if character ~= nil then Shared.getRoot(character) else nil
			local teammate = Shared.isTeammate(localPlayer, otherPlayer, skipTeammates)
			local ready = not teammate and character ~= nil and humanoid ~= nil and root ~= nil and humanoid.Health > 0
			if character ~= nil then
				seen[character] = true
			end
			table.insert(members, {
				target = otherPlayer,
				character = character,
				humanoid = humanoid,
				root = root,
				player = otherPlayer,
				displayName = Shared.getDisplayName(otherPlayer, humanoid, character),
				isTeammate = teammate,
				isReady = ready,
			})
		end
	end

	if Config.IncludeTaggedTargets then
		for _, tagged in CollectionService:GetTagged(Config.TargetTag) do
			if tagged:IsA("Model") and tagged:IsDescendantOf(Workspace) and not seen[tagged] then
				if Players:GetPlayerFromCharacter(tagged) == nil then
					local humanoid = Shared.getHumanoid(tagged)
					if humanoid ~= nil then
						local root = Shared.getRoot(tagged)
						table.insert(members, {
							target = tagged,
							character = tagged,
							humanoid = humanoid,
							root = root,
							player = nil,
							displayName = Shared.getDisplayName(nil, humanoid, tagged),
							isTeammate = false,
							isReady = root ~= nil and humanoid.Health > 0,
						})
					end
				end
			end
		end
	end

	table.sort(members, function(a: LobbyMember, b: LobbyMember): boolean
		local aName = string.lower(a.displayName)
		local bName = string.lower(b.displayName)
		if aName ~= bName then
			return aName < bName
		end
		return a.target:GetFullName() < b.target:GetFullName()
	end)
	return members
end

return Shared
