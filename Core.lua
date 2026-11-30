local ADDON, ns = ...

-- Addon lifecycle: SavedVariables init, provider index loading, compact
-- dungeon companion (portrait picker + ENCOUNTER_START/BOSS_KILL sync),
-- open-world target auto-pop, and /rac (/raccoon) slash commands.
local previewing = false
local pendingProviderLoad = false
local inDungeon = false
local dungeonKey = nil
local dungeonInstID = nil
local detectedWing = nil
local dungeonWings = nil
local selectedWing = nil
local manualWing = false
local dungeonBosses = nil
local selectedBoss = nil
local activeEncounterBoss = nil
local killedBosses = {}
local dungeonHidden = false

local function initDB()
    RaccoonDB = RaccoonDB or {}
    if RaccoonDB.enabled == nil then RaccoonDB.enabled = true end
    if RaccoonDB.locked == nil then RaccoonDB.locked = false end
    if RaccoonDB.includeShared == nil then RaccoonDB.includeShared = false end
    if RaccoonDB.hideInCombat == nil then RaccoonDB.hideInCombat = false end
    if RaccoonDB.minimized == nil then RaccoonDB.minimized = false end
    ns.db = RaccoonDB
end

local function currentInstance()
    if not GetInstanceInfo then
        return "", nil, nil
    end
    local name, instType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local safeID = (not ns.IsSecret(instanceID) and type(instanceID) == "number") and instanceID or nil
    return ns.SafeString(name) or "", ns.SafeString(instType), safeID
end

local function currentWingName(instName, instID)
    local uiMapID, mapName
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local ok, id = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and not ns.IsSecret(id) and type(id) == "number" and id > 0 then
            uiMapID = id
            if type(C_Map.GetMapInfo) == "function" then
                local okInfo, info = pcall(C_Map.GetMapInfo, id)
                if okInfo and type(info) == "table" then
                    mapName = ns.SafeString(info.name)
                end
            end
        end
    end
    local subZone = GetSubZoneText and ns.SafeString(GetSubZoneText()) or nil
    local minimapZone = GetMinimapZoneText and ns.SafeString(GetMinimapZoneText()) or nil
    local wing = ns.Index.ResolveWing(instName, instID, uiMapID, subZone, minimapZone, mapName)
    if wing then
        return wing
    end
    local fdj = _G.ForeverDungeonJournal_NS
    if instID == 189 and type(fdj) == "table" and type(fdj.ResolveScarletWing) == "function" then
        local ok, fdjWing, _, certain = pcall(fdj.ResolveScarletWing)
        if ok and certain and type(fdjWing) == "string" and fdjWing ~= "" then
            return fdjWing
        end
    end
    return nil
end

local function rebuildIndex()
    ns.index = ns.Providers.BuildIndex()
end

local function safeUnitIsPlayer(unit)
    if not UnitIsPlayer then
        return false
    end
    local ok, isPlayer = pcall(UnitIsPlayer, unit)
    if not ok or ns.IsSecret(isPlayer) then
        return false
    end
    return isPlayer == true
end

local function safeUnitIsRare(unit)
    if not UnitClassification then
        return false
    end
    local ok, classif = pcall(UnitClassification, unit)
    local safe = ok and ns.SafeString(classif) or nil
    return safe == "rare" or safe == "rareelite"
end

local function safeUnitIsDead(unit)
    if not UnitIsDead then
        return false
    end
    local ok, dead = pcall(UnitIsDead, unit)
    return ok and not ns.IsSecret(dead) and dead == true
end

local function firstUnkilledBoss(bosses)
    for _, boss in ipairs(bosses) do
        if not boss.trash and not killedBosses[boss] then
            return boss
        end
    end
    for _, boss in ipairs(bosses) do
        if not boss.trash then
            return boss
        end
    end
    return bosses[1]
end

local function withTrashTile(bosses, instanceName, instanceID)
    local out = {}
    for i = 1, #(bosses or {}) do
        out[i] = bosses[i]
    end
    local trash = ns.Index.TrashForInstance(ns.index, instanceName, instanceID)
    if trash and #ns.Index.VisibleItems(trash, ns.db and ns.db.includeShared) > 0 then
        out[#out + 1] = trash
    end
    return out
end

local function findSameBoss(bosses, target)
    if not (bosses and target) then
        return nil
    end
    local want = ns.NormalizeName(target.name)
    for _, boss in ipairs(bosses) do
        if boss == target or ns.NormalizeName(boss.name) == want then
            return boss
        end
    end
    return nil
end

local function findWingByName(wings, name)
    if not (wings and name and name ~= "") then
        return nil
    end
    local want = ns.Index.InstanceKey(name)
    for _, wing in ipairs(wings) do
        if wing.key == want then
            return wing
        end
    end
    return nil
end

local showDungeonBoss

local function selectDungeonWing(wing)
    if not (wing and wing.bosses and #wing.bosses > 0) then
        return
    end
    previewing = false
    dungeonHidden = false
    selectedWing = wing
    detectedWing = wing.name
    manualWing = true
    dungeonBosses = withTrashTile(wing.bosses, wing.name, dungeonInstID)
    selectedBoss = findSameBoss(dungeonBosses, selectedBoss) or firstUnkilledBoss(dungeonBosses)
    showDungeonBoss(selectedBoss)
end

local function selectDungeonBoss(boss)
    if not boss then
        return
    end
    previewing = false
    dungeonHidden = false
    selectedBoss = boss
    showDungeonBoss(boss)
end

showDungeonBoss = function(boss)
    if not (boss and ns.db and ns.db.enabled) then
        return
    end
    if ns.db.hideInCombat and InCombatLockdown and InCombatLockdown() then
        ns.Card.Hide()
        return
    end
    local items = ns.Index.VisibleItems(boss, ns.db.includeShared)
    if #items == 0 then
        return
    end
    ns.Card.ShowBoss(boss, items, false, {
        bosses = dungeonBosses,
        wings = dungeonWings and #dungeonWings > 1 and dungeonWings or nil,
        activeWing = selectedWing,
        killed = killedBosses,
        collapsible = true,
        onSelectBoss = selectDungeonBoss,
        onSelectWing = selectDungeonWing,
    })
end

local function resetDungeonState()
    inDungeon = false
    dungeonKey = nil
    dungeonInstID = nil
    detectedWing = nil
    dungeonWings = nil
    selectedWing = nil
    manualWing = false
    dungeonBosses = nil
    selectedBoss = nil
    activeEncounterBoss = nil
    killedBosses = {}
    dungeonHidden = false
end

local function narrowWingFromBoss(boss)
    if not (inDungeon and boss and boss.instance and boss.instance ~= "") then
        return
    end
    if dungeonWings and #dungeonWings > 1 then
        local match = findWingByName(dungeonWings, boss.instance)
        if match and match ~= selectedWing then
            selectedWing = match
            detectedWing = match.name
            dungeonBosses = withTrashTile(match.bosses, match.name, dungeonInstID)
            dungeonKey = match.name .. ":" .. tostring(dungeonInstID or 0)
        end
        return
    end
    local wingBosses = ns.Index.BossesForInstance(ns.index, boss.instance, nil)
    if #wingBosses > 0 and dungeonBosses and #wingBosses < #dungeonBosses then
        detectedWing = boss.instance
        dungeonBosses = withTrashTile(wingBosses, boss.instance, dungeonInstID)
        dungeonKey = boss.instance .. ":" .. tostring(dungeonInstID or 0)
    end
end

local function syncInstance()
    local instName, instType, instID = currentInstance()
    local isInst = instType == "party" or instType == "raid"
    if not isInst then
        if inDungeon then
            resetDungeonState()
            if not previewing then
                ns.Card.Hide()
            end
        end
        ns.UpdateTarget()
        return
    end

    local sameInstance = inDungeon and dungeonInstID == instID and instID ~= nil
    if not sameInstance then
        detectedWing = nil
        selectedWing = nil
        manualWing = false
    end

    local wings = ns.Index.WingsForInstance(ns.index, instName, instID)
    local bosses, lookupName
    if #wings > 1 then
        dungeonWings = wings
        local autoName = not manualWing and currentWingName(instName, instID) or nil
        if autoName then
            detectedWing = autoName
        end
        local active = findWingByName(wings, manualWing and (selectedWing and selectedWing.name) or detectedWing)
            or (selectedWing and findWingByName(wings, selectedWing.name))
            or wings[1]
        selectedWing = active
        detectedWing = active.name
        lookupName = active.name
        bosses = active.bosses
    else
        dungeonWings = nil
        selectedWing = nil
        local wing = currentWingName(instName, instID)
        if wing then
            detectedWing = wing
        end
        lookupName = detectedWing or instName
        bosses = ns.Index.BossesForInstance(ns.index, lookupName, instID)
    end

    if #bosses > 0 then
        local list = withTrashTile(bosses, lookupName, instID)
        local key = lookupName .. ":" .. tostring(instID or 0)
        if not sameInstance and key ~= dungeonKey then
            killedBosses = {}
            selectedBoss = firstUnkilledBoss(list)
            dungeonHidden = false
        else
            selectedBoss = findSameBoss(list, selectedBoss) or firstUnkilledBoss(list)
        end
        dungeonKey = key
        dungeonInstID = instID
        inDungeon = true
        dungeonBosses = list
        if ns.db and ns.db.enabled and not dungeonHidden and not previewing then
            showDungeonBoss(selectedBoss)
        elseif not previewing then
            ns.Card.Hide()
        end
        return
    end

    if inDungeon then
        resetDungeonState()
        if not previewing then
            ns.Card.Hide()
        end
    end
    ns.UpdateTarget()
end

function ns.UpdateTarget()
    if not (ns.db and ns.db.enabled) then
        if not previewing then
            ns.Card.Hide()
        end
        return
    end
    if ns.db.hideInCombat and InCombatLockdown and InCombatLockdown() then
        if not previewing then
            ns.Card.Hide()
        end
        return
    end
    if not (UnitExists and UnitExists("target")) then
        if not previewing and not inDungeon then
            ns.Card.Hide()
        end
        return
    end

    local guid = UnitGUID and UnitGUID("target") or nil
    local rawName = UnitName and UnitName("target") or nil
    local npcID = ns.ParseNpcID(guid)
    local safeName = ns.SafeString(rawName)
    if not npcID and not safeName then
        return
    end

    if safeUnitIsPlayer("target") then
        if not inDungeon and not previewing then
            ns.Card.Hide()
        end
        return
    end

    local instName = currentInstance()
    local boss = ns.Index.Lookup(ns.index, npcID, safeName, instName)
    if not boss then
        if not inDungeon and not previewing then
            ns.Card.Hide()
        end
        return
    end
    if not boss.rare and safeUnitIsRare("target") then
        boss.rare = true
    end

    previewing = false
    if inDungeon then
        narrowWingFromBoss(boss)
        selectedBoss = findSameBoss(dungeonBosses, boss) or boss
        if not dungeonHidden then
            showDungeonBoss(selectedBoss)
        end
        return
    end

    local items = ns.Index.VisibleItems(boss, ns.db.includeShared)
    if #items == 0 then
        ns.Card.Hide()
        return
    end
    ns.Card.ShowBoss(boss, items, false, { collapsible = true })
end

local function markBossKilled(boss)
    if not boss then
        return
    end
    boss = findSameBoss(dungeonBosses, boss) or boss
    killedBosses[boss] = true
    activeEncounterBoss = nil
    if not selectedBoss then
        selectedBoss = boss
    end
    if inDungeon and not dungeonHidden and not previewing then
        showDungeonBoss(selectedBoss)
    end
end

local function handleEncounter(event, rawID, rawName, _, _, rawSuccess)
    local encID = (not ns.IsSecret(rawID)) and tonumber(rawID) or nil
    local encName = ns.SafeString(rawName)
    local instName, _, instID = currentInstance()
    local boss = ns.Index.LookupEncounter(ns.index, encID, encName, instName, instID)

    if event == "ENCOUNTER_START" then
        if not boss then
            return
        end
        narrowWingFromBoss(boss)
        boss = findSameBoss(dungeonBosses, boss) or boss
        activeEncounterBoss = boss
        selectedBoss = boss
        previewing = false
        dungeonHidden = false
        showDungeonBoss(boss)
        return
    end

    if event == "ENCOUNTER_END" then
        local okSuccess = (not ns.IsSecret(rawSuccess)) and (rawSuccess == 1 or rawSuccess == true)
        if not okSuccess then
            activeEncounterBoss = nil
            return
        end
    end

    boss = boss or activeEncounterBoss
    if not boss then
        return
    end
    boss = findSameBoss(dungeonBosses, boss) or boss
    selectedBoss = boss
    previewing = false
    dungeonHidden = false
    markBossKilled(boss)
end

local function extractSlainName(msg)
    if type(msg) ~= "string" or msg == "" then
        return nil
    end
    return msg:match("^(.+) dies[!%.]?$") or msg:match("^(.+) is slain[!%.]?$")
end

local function handleHostileDeath(rawMsg)
    if not (inDungeon and dungeonBosses) then
        return
    end
    local name = extractSlainName(ns.SafeString(rawMsg))
    if not name then
        return
    end
    local instName, _, instID = currentInstance()
    local boss = ns.Index.LookupEncounter(ns.index, nil, name, instName, instID)
    local match = findSameBoss(dungeonBosses, boss)
    if match and not killedBosses[match] then
        markBossKilled(match)
    end
end

local function findBossInDungeon(boss)
    if not boss then
        return nil
    end
    local match = findSameBoss(dungeonBosses, boss)
    if match then
        return match
    end
    if dungeonWings then
        for _, wing in ipairs(dungeonWings) do
            match = findSameBoss(wing.bosses, boss)
            if match then
                narrowWingFromBoss(match)
                return findSameBoss(dungeonBosses, match) or match
            end
        end
    end
    return nil
end

local function handleUnitDeath(rawGUID)
    if not (inDungeon and dungeonBosses) then
        return
    end
    local npcID = ns.ParseNpcID(rawGUID)
    if not npcID then
        return
    end
    local instName = currentInstance()
    local boss = ns.Index.Lookup(ns.index, npcID, nil, instName)
    local match = findBossInDungeon(boss)
    if match and not killedBosses[match] then
        markBossKilled(match)
    end
end

local function observeDeadUnit(unit)
    if not (inDungeon and dungeonBosses and type(unit) == "string") then
        return
    end
    if not (UnitExists and UnitExists(unit)) or not safeUnitIsDead(unit) then
        return
    end
    local npcID = UnitGUID and ns.ParseNpcID(UnitGUID(unit)) or nil
    local safeName = UnitName and ns.SafeString(UnitName(unit)) or nil
    if not npcID and not safeName then
        return
    end
    local instName = currentInstance()
    local boss = ns.Index.Lookup(ns.index, npcID, safeName, instName)
    local match = findBossInDungeon(boss)
    if match and not killedBosses[match] then
        markBossKilled(match)
    end
end

local function bossOwningUniqueDrop(itemID)
    if not (dungeonBosses and itemID) then
        return nil
    end
    local owner = nil
    for _, boss in ipairs(dungeonBosses) do
        if not boss.trash then
            local entry = boss.itemsByID and boss.itemsByID[itemID]
            if entry and not entry.shared then
                if owner and owner ~= boss then
                    return nil
                end
                owner = boss
            end
        end
    end
    return owner
end

local function handleLootOpened()
    if not (inDungeon and dungeonBosses and type(GetNumLootItems) == "function") then
        return
    end
    local okCount, count = pcall(GetNumLootItems)
    if not okCount or ns.IsSecret(count) or type(count) ~= "number" or count <= 0 then
        return
    end
    local instName = currentInstance()
    local matchedAny = false
    local droppedIDs = {}

    for slot = 1, count do
        if type(GetLootSourceInfo) == "function" then
            local okSrc, srcGUID = pcall(GetLootSourceInfo, slot)
            local npcID = okSrc and ns.ParseNpcID(srcGUID) or nil
            if npcID then
                local boss = ns.Index.Lookup(ns.index, npcID, nil, instName)
                local match = findBossInDungeon(boss)
                if match then
                    matchedAny = true
                    if not killedBosses[match] then
                        markBossKilled(match)
                    end
                end
            end
        end
        if type(GetLootSlotLink) == "function" then
            local okLink, rawLink = pcall(GetLootSlotLink, slot)
            local link = okLink and ns.SafeString(rawLink) or nil
            local itemID = link and tonumber(link:match("item:(%d+)")) or nil
            if itemID and itemID > 0 then
                droppedIDs[#droppedIDs + 1] = itemID
            end
        end
    end

    if not matchedAny then
        for _, itemID in ipairs(droppedIDs) do
            local owner = bossOwningUniqueDrop(itemID)
            if owner and not killedBosses[owner] then
                markBossKilled(owner)
                break
            end
        end
    end
end

local resetPattern = type(_G.INSTANCE_RESET_SUCCESS) == "string"
    and ("^" .. _G.INSTANCE_RESET_SUCCESS:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", ".+"))
    or "has been reset"

local function handleSystemMessage(rawMsg)
    local msg = ns.SafeString(rawMsg)
    if not msg or not msg:match(resetPattern) then
        return
    end
    killedBosses = {}
    activeEncounterBoss = nil
    if inDungeon and selectedBoss and not dungeonHidden and not previewing then
        showDungeonBoss(selectedBoss)
    end
end

local function ensureProvidersAndRefresh()
    rebuildIndex()
    local allReady = ns.Providers.EnsureAllLoaded(function()
        pendingProviderLoad = false
        rebuildIndex()
        syncInstance()
    end)
    pendingProviderLoad = not allReady
    syncInstance()
end

ns.OnProvidersChanged = function()
    rebuildIndex()
    syncInstance()
end

-- Events --------------------------------------------------------------------

local EVENTS = {
    "ADDON_LOADED",
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA",
    "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS",
    "PLAYER_TARGET_CHANGED",
    "UPDATE_MOUSEOVER_UNIT",
    "NAME_PLATE_UNIT_ADDED",
    "ENCOUNTER_START",
    "ENCOUNTER_END",
    "BOSS_KILL",
    "UNIT_DIED",
    "PARTY_KILL",
    "LOOT_OPENED",
    "CHAT_MSG_COMBAT_HOSTILE_DEATH",
    "CHAT_MSG_SYSTEM",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "GET_ITEM_INFO_RECEIVED",
}

local frame = CreateFrame("Frame")
for _, eventName in ipairs(EVENTS) do
    pcall(frame.RegisterEvent, frame, eventName)
end
if type(frame.RegisterUnitEvent) == "function" then
    pcall(frame.RegisterUnitEvent, frame, "UNIT_HEALTH", "target")
end

frame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            initDB()
        elseif ns.Providers.IsWatchedAddon(arg1) then
            pendingProviderLoad = false
            rebuildIndex()
            syncInstance()
        end
    elseif event == "PLAYER_LOGIN" then
        ns.Theme.Load()
        ns.Card.Init()
        if ns.Settings and ns.Settings.Init then
            ns.Settings.Init()
        end
        ensureProvidersAndRefresh()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        if pendingProviderLoad then
            ensureProvidersAndRefresh()
        else
            syncInstance()
        end
    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        if inDungeon then
            syncInstance()
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        ns.UpdateTarget()
        observeDeadUnit("target")
    elseif event == "UNIT_HEALTH" then
        observeDeadUnit(arg1 or "target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        observeDeadUnit("mouseover")
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        observeDeadUnit(arg1)
    elseif event == "ENCOUNTER_START" or event == "ENCOUNTER_END" or event == "BOSS_KILL" then
        handleEncounter(event, arg1, arg2, arg3, arg4, arg5)
    elseif event == "UNIT_DIED" then
        handleUnitDeath(arg1)
    elseif event == "PARTY_KILL" then
        handleUnitDeath(arg2)
    elseif event == "LOOT_OPENED" then
        handleLootOpened()
    elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
        handleHostileDeath(arg1)
    elseif event == "CHAT_MSG_SYSTEM" then
        handleSystemMessage(arg1)
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.db and ns.db.hideInCombat and not previewing then
            ns.Card.Hide()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingProviderLoad then
            ensureProvidersAndRefresh()
        elseif inDungeon and selectedBoss and not dungeonHidden and not previewing then
            showDungeonBoss(selectedBoss)
        else
            ns.UpdateTarget()
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if arg2 ~= false and type(arg1) == "number" then
            ns.Card.OnItemLoaded(arg1)
        end
    end
end)

-- Slash commands ------------------------------------------------------------

local function showPreviewBoss(boss, bosses, wings, activeWing)
    local items = ns.Index.VisibleItems(boss, ns.db.includeShared)
    if #items == 0 then
        return
    end
    previewing = true
    ns.Card.ShowBoss(boss, items, true, {
        bosses = bosses and #bosses > 1 and bosses or nil,
        wings = wings and #wings > 1 and wings or nil,
        activeWing = activeWing,
        killed = killedBosses,
        collapsible = true,
        onSelectBoss = function(nextBoss)
            showPreviewBoss(nextBoss, bosses, wings, activeWing)
        end,
        onSelectWing = function(nextWing)
            if nextWing and nextWing.bosses and #nextWing.bosses > 0 then
                local nextList = withTrashTile(nextWing.bosses, nextWing.name, boss.instanceID)
                showPreviewBoss(nextList[1], nextList, wings, nextWing)
            end
        end,
    })
end

local function previewWithWings(boss)
    local wings = ns.Index.WingsForInstance(ns.index, boss.instance, boss.instanceID)
    if #wings > 1 then
        local active = findWingByName(wings, boss.instance) or wings[1]
        local list = withTrashTile(active.bosses, active.name, boss.instanceID)
        showPreviewBoss(boss, list, wings, active)
        return
    end
    local bosses = withTrashTile(ns.Index.BossesForInstance(ns.index, boss.instance, boss.instanceID), boss.instance, boss.instanceID)
    showPreviewBoss(boss, bosses, nil, nil)
end

local function handleTest(query)
    if query == "" and previewing then
        previewing = false
        if inDungeon and selectedBoss and not dungeonHidden and ns.db.enabled then
            showDungeonBoss(selectedBoss)
        else
            ns.Card.Hide()
        end
        ns.Print("preview closed")
        return
    end
    if not ns.index or #ns.index.bosses == 0 then
        ensureProvidersAndRefresh()
    end
    local boss = ns.Index.FindByQuery(ns.index, query)
    if not boss then
        ns.Print(query ~= "" and ("no indexed boss matching '" .. query .. "'") or "no bosses indexed (install a supported loot addon such as ForeverDungeonJournal, AtlasLootClassic, AllTheThings, or LoonBestInSlot)")
        return
    end
    previewWithWings(boss)
    ns.Print(string.format("previewing %s (%d drops) — drag header to move, /rac test to close", boss.name, #ns.Index.VisibleItems(boss, ns.db.includeShared)))
end

local function refreshCurrentDisplay()
    if not (ns.db and ns.db.enabled) then
        if not previewing then
            ns.Card.Hide()
        end
        return
    end
    if previewing and ns.Card.CurrentBoss() then
        previewWithWings(ns.Card.CurrentBoss())
    elseif inDungeon and selectedBoss and not dungeonHidden then
        showDungeonBoss(selectedBoss)
    else
        syncInstance()
    end
end

ns.OnSettingsChanged = refreshCurrentDisplay

local function handleSlash(msg)
    local trimmed = (msg or ""):match("^%s*(.-)%s*$") or ""
    local cmd, rest = trimmed:match("^(%S+)%s*(.-)$")
    cmd = (cmd or ""):lower()

    if cmd == "test" or cmd == "preview" then
        handleTest(rest or "")
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        ns.Settings.Toggle()
    elseif cmd == "min" or cmd == "collapse" then
        ns.Card.ToggleMinimized()
        ns.Print(ns.db.minimized and "minimized" or "expanded")
    elseif cmd == "show" or cmd == "bosses" or cmd == "dungeon" then
        dungeonHidden = false
        if inDungeon and selectedBoss then
            showDungeonBoss(selectedBoss)
        else
            syncInstance()
            if not inDungeon then
                ns.Print("not inside an indexed dungeon or raid (use /rac test [boss] to preview)")
            end
        end
    elseif cmd == "hide" then
        previewing = false
        dungeonHidden = true
        ns.Card.Hide()
    elseif cmd == "kill" then
        local boss = ns.Card.CurrentBoss() or selectedBoss
        if boss and not boss.trash then
            killedBosses[boss] = not killedBosses[boss] or nil
            refreshCurrentDisplay()
            ns.Print(boss.name .. (killedBosses[boss] and " marked defeated" or " marked alive"))
        end
    elseif cmd == "lock" then
        ns.Card.ToggleLock()
        ns.Settings.Refresh()
    elseif cmd == "reset" then
        ns.Card.ResetLayout()
        ns.Print("position and size reset")
    elseif cmd == "shared" then
        ns.db.includeShared = not ns.db.includeShared
        ns.Print("shared dungeon drops: " .. (ns.db.includeShared and "on" or "off"))
        refreshCurrentDisplay()
        ns.Settings.Refresh()
    elseif cmd == "combat" then
        ns.db.hideInCombat = not ns.db.hideInCombat
        ns.Print("hide in combat: " .. (ns.db.hideInCombat and "on" or "off"))
        refreshCurrentDisplay()
        ns.Settings.Refresh()
    elseif cmd == "toggle" then
        ns.db.enabled = not ns.db.enabled
        ns.Print(ns.db.enabled and "auto-show enabled" or "auto-show disabled")
        if ns.db.enabled then
            dungeonHidden = false
            syncInstance()
        elseif not previewing then
            ns.Card.Hide()
        end
        ns.Settings.Refresh()
    elseif cmd == "probe" then
        ns.Probe.Run()
    else
        local count = ns.index and #ns.index.bosses or 0
        ns.Print(string.format("v%s (%d bosses indexed)", ns.VERSION, count))
        ns.Print("/rac settings · show · hide · min · test [boss] · lock · reset · shared · combat · toggle · probe")
    end
end

SLASH_RACCOON1 = "/rac"
SLASH_RACCOON2 = "/raccoon"
SlashCmdList.RACCOON = handleSlash
