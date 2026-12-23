--!strict
--[[
	CameraLockCamera (ModuleScript) - ReplicatedStorage.CameraLockCamera
	Places the lock-on camera for the controller. Third person uses the shoulder boom; first
	person puts the view at the local player's eyes, aimed at the target's head, and hides the
	local character the same way the default first-person camera does.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("CameraLockConfig"))

local CameraLockCamera = {}

local UP = Vector3.new(0, 1, 0)
local hiddenParts: { [BasePart | Decal]: number } = {}

local function isToolPart(part: Instance, character: Model): boolean
	local ancestor = part.Parent
	while ancestor ~= nil and ancestor ~= character do
		if ancestor:IsA("Tool") then
			return true
		end
		ancestor = ancestor.Parent
	end
	return false
end

-- Mirrors the default camera's subject position (BaseCamera:GetSubjectPosition): the rig's
-- head height plus Humanoid.CameraOffset, both in HumanoidRootPart space.
local function getEyePosition(humanoid: Humanoid, root: BasePart): Vector3
	local eyeHeight: number
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		eyeHeight = if humanoid.AutomaticScalingEnabled then 1.5 + (root.Size.Y / 2 - 1) else 2
	else
		eyeHeight = 1.5
	end
	local offset = Vector3.new(0, eyeHeight, 0) + humanoid.CameraOffset
	return root.Position + root.CFrame:VectorToWorldSpace(offset)
end

local function horizontalForward(camera: Camera, from: Vector3, to: Vector3): Vector3
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if flat.Magnitude > 0.05 then
		return flat.Unit
	end
	local look = camera.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	return if flatLook.Magnitude > 0.05 then flatLook.Unit else Vector3.new(0, 0, -1)
end

local function setScriptableCamera(camera: Camera, cameraPos: Vector3, targetHead: Vector3, fallbackLook: Vector3)
	local aimOffset = targetHead - cameraPos
	local lookAtPoint = if aimOffset.Magnitude >= 0.1 then targetHead else cameraPos + fallbackLook
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(cameraPos, lookAtPoint)
	camera.Focus = CFrame.new(targetHead)
end

-- True when locking should use the first-person view: forced first-person camera mode, or
-- the camera is already at the local player's eyes (first person with the classic camera).
function CameraLockCamera.isFirstPerson(player: Player, camera: Camera, humanoid: Humanoid, root: BasePart): boolean
	if player.CameraMode == Enum.CameraMode.LockFirstPerson then
		return true
	end
	local eyePosition = getEyePosition(humanoid, root)
	return (camera.CFrame.Position - eyePosition).Magnitude <= Config.FirstPersonDetectDistance
end

-- Puts the camera at the local player's eyes and aims at the target's head. Returns the
-- horizontal direction toward the target for the character turn.
function CameraLockCamera.applyFirstPerson(camera: Camera, humanoid: Humanoid, root: BasePart, targetHead: Vector3): Vector3
	local cameraPos = getEyePosition(humanoid, root)
	local forward = horizontalForward(camera, cameraPos, targetHead)
	setScriptableCamera(camera, cameraPos, targetHead, camera.CFrame.LookVector)
	return forward
end

-- Frames the local character and the target with the third-person shoulder boom. Returns the
-- horizontal direction toward the target for the character turn.
function CameraLockCamera.applyThirdPerson(camera: Camera, localRoot: BasePart, targetHead: Vector3, worldDistance: number): Vector3
	local pivot = localRoot.Position + Vector3.new(0, Config.PivotHeight, 0)
	local forward = horizontalForward(camera, pivot, targetHead)
	local right = forward:Cross(UP)
	local boom = math.clamp(Config.BaseBoom + worldDistance * Config.BoomPerStud, Config.MinBoom, Config.MaxBoom)
	local cameraPos = pivot - forward * boom + right * Config.ShoulderOffset + Vector3.new(0, Config.CameraLift, 0)
	setScriptableCamera(camera, cameraPos, targetHead, forward)
	return forward
end

-- Hides the local character parts for the first-person view (held Tools stay visible).
function CameraLockCamera.hideCharacter(character: Model): ()
	CameraLockCamera.showCharacter()
	for _, descendant in character:GetDescendants() do
		if (descendant:IsA("BasePart") or descendant:IsA("Decal")) and not isToolPart(descendant, character) then
			local part = descendant :: BasePart | Decal
			hiddenParts[part] = part.LocalTransparencyModifier
			part.LocalTransparencyModifier = 1
		end
	end
end

function CameraLockCamera.showCharacter(): ()
	for part, previous in hiddenParts do
		if part.Parent ~= nil then
			part.LocalTransparencyModifier = previous
		end
	end
	table.clear(hiddenParts)
end

return CameraLockCamera
