local _, ns = ...

-- Blizzard native Encounter Journal adapter (EJ_* / C_EncounterJournal).
-- Works out of the box with zero third-party loot addons whenever the client
-- ships populated Adventure Guide data. Carefully preserves active EJ state.
local function getEJ(env)
    if env and env.ej ~= nil then
        return env.ej or nil
    end
    if type(_G.EJ_GetNumTiers) ~= "function" then
        return nil
    end
    return {
        GetNumTiers = _G.EJ_GetNumTiers,
        GetCurrentTier = _G.EJ_GetCurrentTier,
        SelectTier = _G.EJ_SelectTier,
        GetInstanceByIndex = _G.EJ_GetInstanceByIndex,
        SelectInstance = _G.EJ_SelectInstance,
        GetEncounterInfoByIndex = _G.EJ_GetEncounterInfoByIndex,
        SelectEncounter = _G.EJ_SelectEncounter,
        GetCreatureInfo = _G.EJ_GetCreatureInfo,
        GetNumLoot = _G.EJ_GetNumLoot,
        GetLootInfoByIndex = (_G.C_EncounterJournal and _G.C_EncounterJournal.GetLootInfoByIndex) or _G.EJ_GetLootInfoByIndex,
        GetLootFilter = _G.EJ_GetLootFilter,
        SetLootFilter = _G.EJ_SetLootFilter,
        ResetLootFilter = _G.EJ_ResetLootFilter,
        GetDifficulty = _G.EJ_GetDifficulty,
        SetDifficulty = _G.EJ_SetDifficulty,
    }
end

local function isEJUsable(ej)
    if type(ej) ~= "table" then
        return false
    end
    if type(ej.GetNumTiers) ~= "function"
        or type(ej.SelectTier) ~= "function"
        or type(ej.GetInstanceByIndex) ~= "function"
        or type(ej.SelectInstance) ~= "function"
        or type(ej.GetEncounterInfoByIndex) ~= "function"
        or type(ej.SelectEncounter) ~= "function"
        or type(ej.GetNumLoot) ~= "function"
        or type(ej.GetLootInfoByIndex) ~= "function"
    then
        return false
    end
    local ok, tiers = pcall(ej.GetNumTiers)
    return ok and type(tiers) == "number" and tiers > 0
end

local function isEJFrameShown()
    local frame = _G.EncounterJournal
    return type(frame) == "table" and type(frame.IsShown) == "function" and frame:IsShown() == true
end

local function formatSlotHint(slot, armorType)
    local cleanSlot = type(slot) == "string" and slot ~= "" and slot or nil
    local cleanArmor = type(armorType) == "string" and armorType ~= "" and armorType or nil
    if cleanSlot and cleanArmor and cleanArmor ~= cleanSlot then
        return ns.CompactSlotHint(cleanSlot .. ", " .. cleanArmor)
    end
    return cleanSlot and ns.CompactSlotHint(cleanSlot) or nil
end

local function readLootEntry(ej, index)
    local ok, a, b, c, d, e = pcall(ej.GetLootInfoByIndex, index)
    if not ok or a == nil then
        return nil
    end
    if type(a) == "table" then
        local itemID = tonumber(a.itemID)
        if not itemID or itemID <= 0 then
            return nil
        end
        return {
            itemID = itemID,
            name = type(a.name) == "string" and a.name or nil,
            slotType = formatSlotHint(a.slot, a.armorType),
            quality = type(a.itemQuality) == "number" and a.itemQuality or nil,
        }
    end
    -- Legacy EJ_GetLootInfoByIndex returns: name, icon, slot, armorType, itemID, link, encounterID
    local itemID = tonumber(e)
    if not itemID or itemID <= 0 then
        return nil
    end
    return {
        itemID = itemID,
        name = type(a) == "string" and a or nil,
        slotType = formatSlotHint(c, d),
    }
end

local function collectEncounterCreatures(ej, journalEncounterID)
    local npcIDs, displayID, icon = {}, nil, nil
    if type(ej.GetCreatureInfo) ~= "function" then
        return npcIDs, displayID, icon
    end
    for c = 1, 8 do
        local ok, id, _, _, disp, iconImg = pcall(ej.GetCreatureInfo, c, journalEncounterID)
        if not ok or not id then
            break
        end
        if type(id) == "number" and id > 0 then
            npcIDs[#npcIDs + 1] = id
        end
        if not displayID and type(disp) == "number" and disp > 0 then
            displayID = disp
        end
        if not icon and (type(iconImg) == "string" or type(iconImg) == "number") and iconImg ~= "" and iconImg ~= 0 then
            icon = iconImg
        end
    end
    return npcIDs, displayID, icon
end

local function collectEncounterLoot(ej, journalEncounterID)
    local items, seen = {}, {}
    if not pcall(ej.SelectEncounter, journalEncounterID) then
        return items
    end
    local okCount, numLoot = pcall(ej.GetNumLoot)
    if not okCount or type(numLoot) ~= "number" or numLoot <= 0 then
        return items
    end
    for i = 1, numLoot do
        local item = readLootEntry(ej, i)
        if item and not seen[item.itemID] then
            seen[item.itemID] = true
            items[#items + 1] = item
        end
    end
    return items
end

local function scanInstance(idx, ej, journalInstanceID, instName, mapID)
    if not pcall(ej.SelectInstance, journalInstanceID) then
        return 0
    end
    local count = 0
    for bossIdx = 1, 64 do
        local ok, bossName, _, journalEncID, _, _, _, dungeonEncID = pcall(ej.GetEncounterInfoByIndex, bossIdx, journalInstanceID)
        if not ok or not bossName or not journalEncID then
            break
        end
        local items = collectEncounterLoot(ej, journalEncID)
        if #items > 0 then
            local npcIDs, displayID, icon = collectEncounterCreatures(ej, journalEncID)
            ns.Index.AddBoss(idx, {
                name = bossName,
                instance = instName,
                instanceID = type(mapID) == "number" and mapID > 0 and mapID or nil,
                source = "EncounterJournal",
                npcIDs = #npcIDs > 0 and npcIDs or nil,
                encounterIDs = type(dungeonEncID) == "number" and dungeonEncID > 0 and dungeonEncID or nil,
                displayID = displayID,
                icon = icon,
                items = items,
            })
            count = count + 1
        end
    end
    return count
end

local function loadEncounterJournal(idx, env)
    local injected = env and env.ej ~= nil
    if not injected then
        -- Avoid mutating Blizzard's EJ state when another loot provider already
        -- populated the index or during combat, preventing BossBanner/EJ taint.
        if #idx.bosses > 0 or (InCombatLockdown and InCombatLockdown()) or isEJFrameShown() then
            return 0
        end
    end
    local ej = getEJ(env)
    if not isEJUsable(ej) then
        return 0
    end

    local prevTier = type(ej.GetCurrentTier) == "function" and select(2, pcall(ej.GetCurrentTier)) or nil
    local prevDiff = type(ej.GetDifficulty) == "function" and select(2, pcall(ej.GetDifficulty)) or nil
    local prevClass, prevSpec
    if type(ej.GetLootFilter) == "function" then
        local ok, c, s = pcall(ej.GetLootFilter)
        if ok then
            prevClass, prevSpec = c, s
        end
    end
    if type(ej.ResetLootFilter) == "function" then
        pcall(ej.ResetLootFilter)
    end

    local okTiers, numTiers = pcall(ej.GetNumTiers)
    local count = 0
    if okTiers and type(numTiers) == "number" then
        for tier = 1, numTiers do
            if pcall(ej.SelectTier, tier) then
                for _, isRaid in ipairs({ false, true }) do
                    for instIdx = 1, 64 do
                        local ok, jInstID, instName, _, _, _, _, _, _, _, _, mapID = pcall(ej.GetInstanceByIndex, instIdx, isRaid)
                        if not ok or not jInstID then
                            break
                        end
                        count = count + scanInstance(idx, ej, jInstID, instName, mapID)
                    end
                end
            end
        end
    end

    if prevTier and type(ej.SelectTier) == "function" then
        pcall(ej.SelectTier, prevTier)
    end
    if prevDiff and type(ej.SetDifficulty) == "function" then
        pcall(ej.SetDifficulty, prevDiff)
    end
    if prevClass and type(ej.SetLootFilter) == "function" then
        pcall(ej.SetLootFilter, prevClass, prevSpec or 0)
    end
    return count
end

ns.Providers.Register({
    id = "EncounterJournal",
    label = "EJ",
    priority = 90,
    addons = { "Blizzard_EncounterJournal" },
    isAvailable = function(env)
        return isEJUsable(getEJ(env))
    end,
    load = loadEncounterJournal,
})
