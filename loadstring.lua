--[[
	Aim Script - loadstring loader
	Repo: https://github.com/f7nnz/aim-script

	Copy this whole file into an executor (or run it from the executor's script box).
	It downloads the seven scripts in src/ from GitHub, assembles them into one bundle
	in memory, and runs the bundle in the current game. Running it again cleanly
	replaces the previous panel, GUI, and lock.

	Needs an executor that provides loadstring and game:HttpGet.
]]

local REPO_RAW = "https://raw.githubusercontent.com/f7nnz/aim-script/main"

local SOURCE_URLS = {
	CameraLockGuiBuilder = REPO_RAW .. "/src/CameraLockGuiBuilder.luau",
	CameraLockConfig = REPO_RAW .. "/src/CameraLockConfig.luau",
	CameraLockShared = REPO_RAW .. "/src/CameraLockShared.luau",
	CameraLockCamera = REPO_RAW .. "/src/CameraLockCamera.luau",
	CameraLockLiquidGlass = REPO_RAW .. "/src/CameraLockLiquidGlass.luau",
	CameraLockGuiClient = REPO_RAW .. "/src/CameraLockGuiClient.luau",
	CameraLockController = REPO_RAW .. "/src/CameraLockController.luau",
}

local function fetch(url: string): string
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if not ok or type(body) ~= "string" or body == "" then
		error("Aim Script: could not download " .. url .. " (" .. tostring(body) .. ")")
	end
	return body
end

-- Normalizes line endings, drops the leading --!strict header and empty edge lines,
-- and turns `export type` into `type` so the file can live inside a function body.
local function readSource(name: string): string
	local raw = fetch(SOURCE_URLS[name])
	local normalized = string.gsub(raw, "\r\n", "\n")
	local lines = string.split(normalized, "\n")
	local first = 1
	while first <= #lines and lines[first] == "" do
		first += 1
	end
	while #lines >= first and lines[#lines] == "" do
		table.remove(lines)
	end
	if first <= #lines and string.match(lines[first], "^%s*%-%-!strict%s*$") then
		first += 1
	end
	local kept = {}
	for i = first, #lines do
		table.insert(kept, lines[i])
	end
	local text = table.concat(kept, "\n")
	text = string.gsub(text, "export type ", "type ")
	return text
end

local function replaceOnce(name: string, text: string, old: string, new: string): string
	local start, finish = string.find(text, old, 1, true)
	if start == nil then
		error("Aim Script: " .. name .. " is missing the expected line: " .. old)
	end
	if string.find(text, old, finish + 1, true) ~= nil then
		error("Aim Script: " .. name .. " has the expected line more than once: " .. old)
	end
	return text:sub(1, start - 1) .. new .. text:sub(finish + 1)
end

local function indent(text: string): string
	local out = {}
	for _, line in string.split(text, "\n") do
		table.insert(out, if line == "" then "" else "\t" .. line)
	end
	return table.concat(out, "\n")
end

local function moduleFunction(functionName: string, source: string, name: string): string
	local dashed = string.rep("-", math.max(4, 74 - #name))
	return "-- " .. name .. " " .. dashed .. "\nlocal function " .. functionName .. "()\n" .. indent(source) .. "\nend\n"
end

local CONFIG_REQUIRE = 'local Config = require(ReplicatedStorage:WaitForChild("CameraLockConfig"))'
local SHARED_REQUIRE = 'local Shared = require(ReplicatedStorage:WaitForChild("CameraLockShared"))'
local CAMERA_REQUIRE = 'local CameraRig = require(ReplicatedStorage:WaitForChild("CameraLockCamera"))'
local GLASS_REQUIRE = 'local LiquidGlass = require(ReplicatedStorage:WaitForChild("CameraLockLiquidGlass"))'

local HEADER = [==[--[[
	Aim Script - Camera Lock-On (bundled, self-contained)
	Assembled from src/*.luau - https://github.com/f7nnz/aim-script

	Paste this whole script into a LocalScript, an executor, or run it through
	loadstring.lua. It is client-side only: it builds the CameraLockGui in PlayerGui,
	creates the two BindableEvents it needs in ReplicatedStorage, and starts the GUI
	client and the controller (injection is automatic).
]]

local __deps = {}
]==]

local FOOTER = [==[-- Start ------------------------------------------------------------------------
local __Players = game:GetService("Players")
local __ReplicatedStorage = game:GetService("ReplicatedStorage")
local __localPlayer = __Players.LocalPlayer

if __localPlayer ~= nil then
	local __playerGui = __localPlayer:WaitForChild("PlayerGui")

	-- The scripts talk through these two BindableEvents. Reuse them if the place
	-- already has them (for example, the Studio version of this script), otherwise
	-- create local copies (client-side only).
	local function __ensureBindable(name: string): BindableEvent
		local existing = __ReplicatedStorage:FindFirstChild(name)
		if existing ~= nil and existing:IsA("BindableEvent") then
			return existing
		end
		local event = Instance.new("BindableEvent")
		event.Name = name
		event.Parent = __ReplicatedStorage
		return event
	end
	__ensureBindable("CameraLockToggleRequest")
	__ensureBindable("CameraLockTargetRequest")

	-- Running the script again replaces the previous copy: destroying the old ScreenGui
	-- releases any active lock and stops the old controller, and the liquid glass module
	-- clears the old glass panes.
	local __existing = __playerGui:FindFirstChild("CameraLockGui")
	if __existing ~= nil then
		__existing:Destroy()
	end

	local __gui = __deps.CameraLockGuiBuilder.build(__playerGui)
	__deps.Gui = __gui

	__defineGuiClient()
	__defineController()

	-- Start injected right away: the panel opens as "Script Active" and ready to use.
	__gui:SetAttribute("InjectRequested", true)
else
	warn("Aim Script: Players.LocalPlayer is nil. Run this script on the client.")
end
]==]

local function assemble(): string
	local guiBuilder = readSource("CameraLockGuiBuilder")
	local config = readSource("CameraLockConfig")

	local shared = readSource("CameraLockShared")
	shared = replaceOnce("CameraLockShared", shared, CONFIG_REQUIRE, "local Config = __deps.CameraLockConfig")

	local cameraModule = readSource("CameraLockCamera")
	cameraModule = replaceOnce("CameraLockCamera", cameraModule, CONFIG_REQUIRE, "local Config = __deps.CameraLockConfig")

	local glassModule = readSource("CameraLockLiquidGlass")
	glassModule = replaceOnce("CameraLockLiquidGlass", glassModule, CONFIG_REQUIRE, "local Config = __deps.CameraLockConfig")

	local controller = readSource("CameraLockController")
	controller = replaceOnce("CameraLockController", controller, CONFIG_REQUIRE, "local Config = __deps.CameraLockConfig")
	controller = replaceOnce("CameraLockController", controller, SHARED_REQUIRE, "local Shared = __deps.CameraLockShared")
	controller = replaceOnce("CameraLockController", controller, CAMERA_REQUIRE, "local CameraRig = __deps.CameraLockCamera")
	controller = replaceOnce("CameraLockController", controller, GLASS_REQUIRE, "local LiquidGlass = __deps.CameraLockLiquidGlass")
	controller = replaceOnce(
		"CameraLockController",
		controller,
		"script.Destroying:Connect(shutdown)",
		"-- (bundle: [script.Destroying:Connect(shutdown)] is handled by gui.Destroying in the bundle)"
	)

	local guiClient = readSource("CameraLockGuiClient")
	guiClient = replaceOnce("CameraLockGuiClient", guiClient, CONFIG_REQUIRE, "local Config = __deps.CameraLockConfig")
	guiClient = replaceOnce("CameraLockGuiClient", guiClient, SHARED_REQUIRE, "local Shared = __deps.CameraLockShared")
	guiClient = replaceOnce("CameraLockGuiClient", guiClient, GLASS_REQUIRE, "local LiquidGlass = __deps.CameraLockLiquidGlass")
	guiClient = replaceOnce("CameraLockGuiClient", guiClient, "local guiInstance = script.Parent", "local guiInstance = __deps.Gui")

	local parts = {}
	table.insert(parts, HEADER)
	table.insert(parts, moduleFunction("__defineGuiBuilder", guiBuilder, "CameraLockGuiBuilder"))
	table.insert(parts, "__deps.CameraLockGuiBuilder = __defineGuiBuilder()\n")
	table.insert(parts, moduleFunction("__defineConfig", config, "CameraLockConfig"))
	table.insert(parts, "__deps.CameraLockConfig = __defineConfig()\n")
	table.insert(parts, moduleFunction("__defineShared", shared, "CameraLockShared"))
	table.insert(parts, "__deps.CameraLockShared = __defineShared()\n")
	table.insert(parts, moduleFunction("__defineCamera", cameraModule, "CameraLockCamera"))
	table.insert(parts, "__deps.CameraLockCamera = __defineCamera()\n")
	table.insert(parts, moduleFunction("__defineLiquidGlass", glassModule, "CameraLockLiquidGlass"))
	table.insert(parts, "__deps.CameraLockLiquidGlass = __defineLiquidGlass()\n")
	table.insert(parts, moduleFunction("__defineGuiClient", guiClient, "CameraLockGuiClient"))
	table.insert(parts, moduleFunction("__defineController", controller, "CameraLockController"))
	table.insert(parts, FOOTER)
	return table.concat(parts)
end

local assembled = assemble()
local chunk, compileError = loadstring(assembled, "AimScript")
if chunk == nil then
	error("Aim Script: the downloaded scripts did not compile (" .. tostring(compileError) .. ")")
end

chunk()
