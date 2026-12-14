local Players = game:GetService("Players")
local Player = Players.LocalPlayer
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")

local function safeRequire(inst)
	if inst and inst:IsA("ModuleScript") then
		local ok, mod = pcall(require, inst)
		if ok then
			return mod
		end
	end
	return nil
end

local client = ReplicatedStorage:WaitForChild("Client")
local data = ReplicatedStorage:WaitForChild("Data")
local packages = ReplicatedStorage:WaitForChild("Packages")
local shared = ReplicatedStorage:WaitForChild("Shared")
local util = shared:WaitForChild("Util")
local networking = packages:WaitForChild("Networking")
local flags = shared:WaitForChild("Flags")
local eggs = shared:WaitForChild("Eggs")
local bountyHuntShared = shared:FindFirstChild("BountyHunt")
local christmasShared = shared:FindFirstChild("ChristmasEvents")
local sharedTypes = shared:FindFirstChild("Types")
local controllersGame = ReplicatedStorage:FindFirstChild("Controllers")
	and ReplicatedStorage.Controllers:FindFirstChild("Game")
local bountyHuntCtrl = controllersGame and controllersGame:FindFirstChild("BountyHuntController")
local bountyBunkerCtrl = controllersGame and controllersGame:FindFirstChild("BountyBunkerController")
local christmasCtrl = controllersGame and controllersGame:FindFirstChild("ChristmasEventsController")

local Services = {
	Players = Players,
	Player = Player,
	ReplicatedStorage = ReplicatedStorage,
	HttpService = HttpService,
	RunService = RunService,
	Lighting = Lighting,
	MaterialService = MaterialService,
	CollectionService = CollectionService,
	PathfindingService = PathfindingService,

	Remotes = {
		upgradeHome = networking:WaitForChild("RE/Homestead/AskBaseTierRaise"),
		upgradeTreadmill = networking:WaitForChild("RF/Treadmill/AskTierRaise"),
		steal = networking:WaitForChild("RF/EggWorld/AskFieldEggCarry"),
		exitTreadmill = networking:WaitForChild("RF/Treadmill/AskDoff"),
		beltShifted = networking:WaitForChild("RE/Treadmill/AssignedBeltShifted"),
		sellSelection = networking:WaitForChild("RE/PetSatchel/SellSelection"),
		wearBest = networking:WaitForChild("RF/Haul/WearBest"),
		buyTrail = networking:WaitForChild("RF/Trailwear/AskPurchase"),
		equipTrail = networking:WaitForChild("RF/Trailwear/AskChoose"),
		redeemCodexAll = networking:FindFirstChild("RF/Codex/AskRedeemAll"),
		collectAwayEarnings = networking:FindFirstChild("RF/AwayEarnings/AskCollect"),
		redeemGroupPerk = networking:FindFirstChild("RF/GroupPerk/RedeemPerk"),
		claimBattlepass = networking:FindFirstChild("RF/Battlepass/AskClaim"),
		claimOnboardingQuest = networking:FindFirstChild("RF/OnboardingQuestline/AskClaim"),
		bountyHuntAct = networking:FindFirstChild("RE/BountyHunt/Act"),
		bountyHuntAskState = networking:FindFirstChild("RF/BountyHunt/AskState"),
		bountyBunkerAct = networking:FindFirstChild("RE/BountyBunker/Act"),
		bountyBunkerAskState = networking:FindFirstChild("RF/BountyBunker/AskState"),
		christmasEventsAct = networking:FindFirstChild("RE/ChristmasEvents/Act"),
		christmasEventsAskState = networking:FindFirstChild("RF/ChristmasEvents/AskState"),
		claimAdventCalendar = networking:FindFirstChild("RF/AdventCalendar/AskClaim"),
	},

	Modules = {
		plot = require(client:WaitForChild("PlotState")),
		eggState = require(client:WaitForChild("EggState")),
		assets = require(data:WaitForChild("Assets")),
		areasData = require(data:WaitForChild("Areas")),
		guardsData = require(data:WaitForChild("Guards")),
		eggRecords = require(util:WaitForChild("EggRecords")),
		areaEggSlotIdentity = util:FindFirstChild("AreaEggSlotIdentity") and require(util.AreaEggSlotIdentity) or nil,
		gameplayBalance = require(flags:WaitForChild("GameplayBalance")),
		speedProjection = require(client:WaitForChild("SpeedPowerProjection")),
		treadmillUtil = require(util:WaitForChild("TreadmillUtil")),
		placedEggRenderer = require(eggs:WaitForChild("PlacedEggRenderer")),
		saveData = require(shared:WaitForChild("Save")),
		basesData = require(data:WaitForChild("Bases")),
		treadmillsData = require(data:WaitForChild("Treadmills")),
		trailsData = require(data:WaitForChild("Trails")),
		battlepassesData = data:FindFirstChild("Battlepasses") and require(data.Battlepasses) or nil,
		onboardingData = data:FindFirstChild("OnboardingQuestline") and require(data.OnboardingQuestline) or nil,
		bountyStorm = safeRequire(bountyHuntShared and bountyHuntShared:FindFirstChild("Storm")),
		bountyContract = safeRequire(sharedTypes and sharedTypes:FindFirstChild("BountyContract")),
		bountyHuntFlags = safeRequire(flags:FindFirstChild("BountyHuntFlags")),
		bountyBunkerFlags = safeRequire(flags:FindFirstChild("BountyBunkerFlags")),
		bountyHuntState = safeRequire(bountyHuntCtrl and bountyHuntCtrl:FindFirstChild("State")),
		bountyHuntEntry = safeRequire(bountyHuntCtrl and bountyHuntCtrl:FindFirstChild("Entry")),
		bountyBunkerDial = safeRequire(bountyBunkerCtrl and bountyBunkerCtrl:FindFirstChild("Dial")),
		winterBiome = safeRequire(util:FindFirstChild("WinterBiome")),
		christmasConfig = safeRequire(christmasShared and christmasShared:FindFirstChild("Config")),
		christmasFlags = safeRequire(flags:FindFirstChild("ChristmasEventsFlags")),
		christmasMonsters = safeRequire(christmasCtrl and christmasCtrl:FindFirstChild("Monsters")),
		christmasKit = safeRequire(christmasCtrl and christmasCtrl:FindFirstChild("Kit")),
		adventCalendarData = safeRequire(data:FindFirstChild("AdventCalendar")),
	},

	State = {
		onTreadmill = false,
		inSnowStorm = false,
		inChristmas = false,
		currentTask = "Idle",
		taskDetail = "",
	},

	Constants = {
		SUFFIX = {
			K = 1e3,
			M = 1e6,
			B = 1e9,
			T = 1e12,
			Q = 1e15,
		},
		RANK = {
			"Common",
			"Uncommon",
			"Rare",
			"Epic",
			"Legendary",
			"Mythic",
			"Cosmic",
			"Secret",
			"Eternal",
			"Divine",
		},
	},
}

function Services.isEventActive()
	return Services.State.inSnowStorm == true or Services.State.inChristmas == true
end

Services.Remotes.beltShifted.OnClientEvent:Connect(function(beltId)
	Services.State.onTreadmill = beltId ~= nil
end)

function Services.parseNumber(str)
	if type(str) == "number" then
		return str
	end
	if type(str) ~= "string" then
		return 0
	end
	local clean = str:gsub("[^%d%.%a]", "")
	local num, suf = clean:match("^([%d%.]+)(%a?)$")
	if not num then
		return 0
	end
	return (tonumber(num) or 0) * (Services.Constants.SUFFIX[suf:upper()] or 1)
end

function Services.setTask(taskName, detail)
	Services.State.currentTask = tostring(taskName or "Idle")
	Services.State.taskDetail = tostring(detail or "")
end

function Services.formatNumber(n)
	if type(n) ~= "number" then
		return "0"
	end
	local abs = math.abs(n)
	local tiers = {
		{ 1e15, "Q" },
		{ 1e12, "T" },
		{ 1e9, "B" },
		{ 1e6, "M" },
		{ 1e3, "K" },
	}
	for _, tier in ipairs(tiers) do
		if abs >= tier[1] then
			local formatted = string.format("%.2f", n / tier[1]):gsub("%.?0+$", "")
			return formatted .. tier[2]
		end
	end
	return tostring(math.floor(n))
end

return Services
