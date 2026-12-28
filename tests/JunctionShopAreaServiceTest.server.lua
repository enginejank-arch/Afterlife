--!strict
-- Server-side Junction storefront placement safety contract.
local ServerScriptService = game:GetService("ServerScriptService")
local Service = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("JunctionShopAreaService"))

local function newCollectionService()
	local tags: {[string]: {[Instance]: boolean}} = {}
	local mock: any = {}
	function mock:GetTagged(tag: string)
		local result = {}
		for instance in pairs(tags[tag] or {}) do table.insert(result, instance) end
		return result
	end
	function mock:HasTag(instance: Instance, tag: string)
		return tags[tag] ~= nil and tags[tag][instance] == true
	end
	function mock:AddTag(instance: Instance, tag: string)
		tags[tag] = tags[tag] or {}
		tags[tag][instance] = true
	end
	function mock:RemoveTag(instance: Instance, tag: string)
		if tags[tag] then tags[tag][instance] = nil end
	end
	return mock
end

local world = Instance.new("Folder")
world.Name = "JunctionShopPlacementTestWorld"
local collection = newCollectionService()

local deferred = Service.new({ Workspace = world, CollectionService = collection })
local started, reason = deferred:Start()
assert(started == true, "Missing placement should not crash lobby startup")
assert(reason == "PlacementAnchorRequired", "Missing placement must be explicit")
assert(world:FindFirstChild("JunctionShopArea") == nil, "Storefront must not be generated at world origin")
deferred:Destroy()

local anchor = Instance.new("Part")
anchor.Name = "ShopAreaTestAnchor"
anchor.Anchored = true
anchor.Parent = world
collection:AddTag(anchor, "JunctionShopAreaAnchor")

local placed = Service.new({ Workspace = world, CollectionService = collection })
local placedStarted, placedReason = placed:Start()
assert(placedStarted == true and placedReason == "GreyboxCreated", "Explicit anchor should permit greybox generation")
local area = world:FindFirstChild("JunctionShopArea")
assert(area ~= nil and area:IsA("Model"), "Generated storefront model missing")
assert(area:GetAttribute("PlacementContract") == "JunctionShopAreaAnchor", "Explicit placement contract missing")
local counter = area:FindFirstChild("OutfitterCounter", true)
assert(counter ~= nil and counter:IsA("BasePart"), "Outfitter counter missing")
assert(collection:HasTag(counter, "JunctionShopCounter"), "Generated counter must use the ShopService tag")

placed:Destroy()
assert(world:FindFirstChild("JunctionShopArea") == nil, "Service teardown must remove only its generated area")
assert(not collection:HasTag(counter, "JunctionShopCounter"), "Generated counter tag must be removed")
world:Destroy()
print("JunctionShopAreaService placement self-test: passed")
