local _, ns = ...

-- AtlasLootClassic & multi-expansion AtlasLoot adapter.
-- Scans all loaded dungeon/raid storage modules (Classic, Forever, TBC, Wrath,
-- Cataclysm, and retail expansion modules), triggers LoadOnDemand out of
-- combat, and enriches the unified index with AtlasLoot drop percentages.
local DUNGEON_MODULES = {
    "AtlasLootClassic_DungeonsAndRaids",
    "AtlasLoot_DungeonsAndRaids",
    "AtlasLoot_Classic",
    "AtlasLoot_BurningCrusade",
    "AtlasLoot_WrathoftheLichKing",
    "AtlasLoot_Cataclysm",
    "AtlasLoot_MistsofPandaria",
    "AtlasLoot_WarlordsofDraenor",
    "AtlasLoot_Legion",
    "AtlasLoot_BattleforAzeroth",
    "AtlasLoot_Shadowlands",
    "AtlasLoot_Dragonflight",
    "AtlasLoot_TheWarWithin",
}

local DUNGEON_MODULE_SET = {}
local WATCHED_ADDONS = { "AtlasLootClassic", "AtlasLoot" }
for _, name in ipairs(DUNGEON_MODULES) do
    DUNGEON_MODULE_SET[name] = true
    WATCHED_ADDONS[#WATCHED_ADDONS + 1] = name
end

local function getAtlasLoot(env)
    if env and env.atlasLoot ~= nil then
        return env.atlasLoot or nil
    end
    return _G.AtlasLoot
end

local function isDungeonModule(name)
    if type(name) ~= "string" then
        return false
    end
    if DUNGEON_MODULE_SET[name] then
        return true
    end
    return name:find("DungeonsAndRaids", 1, true) ~= nil
end

local function collectDiffItems(boss, diffID, out, seen, visited)
    if not diffID or visited[diffID] then
        return
    end
    visited[diffID] = true
    local diffTab = boss[diffID]
    if type(diffTab) == "number" then
        collectDiffItems(boss, diffTab, out, seen, visited)
        return
    end
    if type(diffTab) ~= "table" then
        return
    end
    for _, row in ipairs(diffTab) do
        if type(row) == "table" and type(row[2]) == "number" and row[2] > 0 then
            local itemID = row[2]
            if not seen[itemID] then
                seen[itemID] = true
                out[#out + 1] = { itemID = itemID }
            end
        end
    end
    if type(diffTab.GetItemsFromDiff) == "number" then
        collectDiffItems(boss, diffTab.GetItemsFromDiff, out, seen, visited)
    end
end

local function extractBossItems(inst, boss)
    local out, seen, visited = {}, {}, {}
    local preferred = boss.LoadDifficulty or inst.LoadDifficulty
    if type(preferred) == "number" and boss[preferred] then
        collectDiffItems(boss, preferred, out, seen, visited)
    end
    if #out == 0 then
        local diffKeys = {}
        for k, v in pairs(boss) do
            if type(k) == "number" and (type(v) == "table" or type(v) == "number") then
                diffKeys[#diffKeys + 1] = k
            end
        end
        table.sort(diffKeys)
        for _, k in ipairs(diffKeys) do
            collectDiffItems(boss, k, out, seen, visited)
            if #out > 0 then
                break
            end
        end
    end
    return out
end

local function isSetTable(storage, inst, boss)
    local tableType = boss.TableType or inst.TableType
    if not tableType or type(storage.GetItemTableType) ~= "function" then
        return false
    end
    local ok, info = pcall(storage.GetItemTableType, storage, tableType)
    return ok and type(info) == "table" and info[1] == "Set"
end

local function resolveBossName(inst, boss, bossIndex)
    if type(inst.GetNameForItemTable) == "function" then
        local ok, raw = pcall(inst.GetNameForItemTable, inst, bossIndex, true)
        if ok and type(raw) == "string" and raw ~= "" then
            return raw
        end
    end
    return boss.name
end

local function resolveInstName(inst, instKey)
    if type(inst.GetName) == "function" then
        local ok, raw = pcall(inst.GetName, inst, true)
        if ok and type(raw) == "string" and raw ~= "" then
            return raw
        end
    end
    return inst.name or instKey
end

local function resolveDisplayID(boss)
    local ids = boss.DisplayIDs
    if type(ids) == "table" and type(ids[1]) == "table" and type(ids[1][1]) == "number" and ids[1][1] > 0 then
        return ids[1][1]
    end
    return nil
end

local function loadedModuleNames(atlasLoot)
    local storage = type(atlasLoot) == "table" and atlasLoot.ItemDB and atlasLoot.ItemDB.Storage or nil
    if type(storage) ~= "table" then
        return {}, nil
    end
    local names = {}
    for modName, modTable in pairs(storage) do
        if type(modTable) == "table" and isDungeonModule(modName) then
            names[#names + 1] = modName
        end
    end
    table.sort(names)
    return names, storage
end

local function isTrashEntry(inst, boss, bossIndex)
    local name = ns.NormalizeName(resolveBossName(inst, boss, bossIndex) or "")
    return name:find("trash", 1, true) ~= nil
end

local function loadStorageModule(idx, storage)
    local count = 0
    for instKey, inst in pairs(storage) do
        if type(instKey) == "string" and instKey ~= "__atlaslootdata" and type(inst) == "table" and type(inst.items) == "table" then
            local instName = resolveInstName(inst, instKey)
            local instID = type(inst.InstanceID) == "number" and inst.InstanceID or nil
            for bossIndex, boss in ipairs(inst.items) do
                if type(boss) == "table" and not isSetTable(storage, inst, boss) then
                    if boss.ExtraList then
                        if isTrashEntry(inst, boss, bossIndex) then
                            local trashItems = extractBossItems(inst, boss)
                            if #trashItems > 0 then
                                ns.Index.AddTrash(idx, {
                                    instance = instName,
                                    instanceID = instID,
                                    source = "AtlasLoot",
                                    items = trashItems,
                                })
                            end
                        end
                    else
                        local items = extractBossItems(inst, boss)
                        if #items > 0 then
                            ns.Index.AddBoss(idx, {
                                name = resolveBossName(inst, boss, bossIndex),
                                instance = instName,
                                instanceID = instID,
                                source = "AtlasLoot",
                                npcIDs = boss.npcID,
                                displayID = resolveDisplayID(boss),
                                rare = boss.specialType == "rare" or boss.rare == true,
                                items = items,
                            })
                            count = count + 1
                        end
                    end
                end
            end
        end
    end
    return count
end

local function loadAtlasLoot(idx, env)
    local atlasLoot = getAtlasLoot(env)
    local names, storage = loadedModuleNames(atlasLoot)
    local count = 0
    for _, modName in ipairs(names) do
        count = count + loadStorageModule(idx, storage[modName])
    end
    return count
end

local function enrichDropRates(idx, env)
    local atlasLoot = getAtlasLoot(env)
    local droprate = type(atlasLoot) == "table" and atlasLoot.Data and atlasLoot.Data.Droprate or nil
    if type(droprate) ~= "table" or type(droprate.GetData) ~= "function" then
        return
    end
    ns.Index.EnrichDropRates(idx, function(npcID, itemID)
        local ok, val = pcall(droprate.GetData, droprate, npcID, itemID)
        if ok and type(val) == "number" and val > 0 then
            return val
        end
        return nil
    end)
end

local function isAddonInstalled(name)
    if C_AddOns and type(C_AddOns.DoesAddOnExist) == "function" then
        local ok, exists = pcall(C_AddOns.DoesAddOnExist, name)
        if ok then
            return exists == true
        end
    end
    local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or _G.GetAddOnInfo
    if type(getInfo) == "function" then
        local ok, info = pcall(getInfo, name)
        if ok then
            return info ~= nil
        end
    end
    return name == "AtlasLootClassic_DungeonsAndRaids"
end

local function tryLoadModule(atlasLoot, modName, onReady)
    if atlasLoot.Loader and type(atlasLoot.Loader.LoadModule) == "function" then
        local ok = pcall(atlasLoot.Loader.LoadModule, atlasLoot.Loader, modName, onReady)
        local storage = atlasLoot.ItemDB and atlasLoot.ItemDB.Storage
        if ok and storage and storage[modName] ~= nil then
            return true
        end
    end
    local loadAddOn = (C_AddOns and C_AddOns.LoadAddOn) or _G.LoadAddOn
    if type(loadAddOn) == "function" then
        local ok, loaded = pcall(loadAddOn, modName)
        if ok and loaded and type(onReady) == "function" then
            onReady()
        end
        return ok and loaded == true
    end
    return false
end

local function ensureAtlasLootLoaded(onReady)
    local atlasLoot = _G.AtlasLoot
    if type(atlasLoot) ~= "table" then
        return nil
    end
    local storage = atlasLoot.ItemDB and atlasLoot.ItemDB.Storage
    local toLoad = {}
    for _, modName in ipairs(DUNGEON_MODULES) do
        if (not storage or not storage[modName]) and isAddonInstalled(modName) then
            toLoad[#toLoad + 1] = modName
        end
    end
    if #toLoad == 0 then
        return true
    end
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    local allReady = true
    for _, modName in ipairs(toLoad) do
        if not tryLoadModule(atlasLoot, modName, onReady) then
            allReady = false
        end
    end
    return allReady
end

local function describeStatus(env)
    local atlasLoot = getAtlasLoot(env)
    if type(atlasLoot) ~= "table" then
        return nil
    end
    local names = loadedModuleNames(atlasLoot)
    local hasRates = atlasLoot.Data and atlasLoot.Data.Droprate ~= nil
    local parts = { tostring(#names) .. (#names == 1 and " mod" or " mods") }
    if hasRates then
        parts[#parts + 1] = "rates"
    end
    return table.concat(parts, ", ")
end

ns.Providers.Register({
    id = "AtlasLoot",
    label = "AtlasLoot",
    priority = 20,
    addons = WATCHED_ADDONS,
    isAvailable = function(env)
        local names = loadedModuleNames(getAtlasLoot(env))
        return #names > 0
    end,
    ensureLoaded = ensureAtlasLootLoaded,
    load = loadAtlasLoot,
    enrich = enrichDropRates,
    status = describeStatus,
})
