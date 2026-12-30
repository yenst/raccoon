-- End-to-end smoke test for Raccoon against a mocked WoW Forever 16001 API.
-- Exercises TOC load order, EllesmereUI adaptation, LoadOnDemand AtlasLoot
-- loading, target changes, Secret Values during combat, lazy item resolution,
-- and slash commands. Run from the repository root:
--   lua5.1 tests/smoke.lua

unpack = unpack or table.unpack

local Frame = {}
local function newFrame(kind)
    return setmetatable({
        scripts = {},
        shown = false,
        text = "",
        kind = kind,
        width = 316,
        height = 100,
    }, Frame)
end

Frame.__index = function(self, key)
    if key == "GetObjectType" then
        return function() return rawget(self, "kind") or "Frame" end
    end
    return rawget(Frame, key) or function() end
end

function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...)
        if old then old(...) end
        fn(...)
    end
end
function Frame:Fire(name, ...) if self.scripts[name] then self.scripts[name](self, ...) end end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false end
function Frame:SetShown(v) self.shown = v and true or false end
function Frame:IsShown() return self.shown end
function Frame:SetText(t) self.text = t end
function Frame:GetText() return self.text end
function Frame:SetSize(w, h) self.width, self.height = w, h end
function Frame:SetWidth(w) self.width = w end
function Frame:GetWidth() return self.width end
function Frame:SetHeight(h) self.height = h end
function Frame:GetHeight() return self.height end
function Frame:GetCenter() return 900, 500 end
function Frame:GetLeft() return 700 end
function Frame:GetBottom() return 200 end
function Frame:GetTop() return 400 end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetFont() return "Fonts\\FRIZQT__.TTF" end
function Frame:SetPoint(point, rel, relPoint, x, y)
    rawset(self, "anchor", { point, rel, relPoint or point, x or 0, y or 0 })
end
function Frame:GetPoint()
    local a = rawget(self, "anchor")
    if a then return a[1], a[2], a[3], a[4], a[5] end
    return "RIGHT", nil, "RIGHT", 0, 31
end
function Frame:CreateTexture() return newFrame("Texture") end
function Frame:CreateLine() return newFrame("Line") end
function Frame:CreateFontString() return newFrame("FontString") end
function Frame:RegisterEvent(e)
    if e == "UNIT_DIED" then
        error("Attempt to register unknown event: " .. tostring(e))
    end
    local ev = rawget(self, "events") or {}
    rawset(self, "events", ev)
    ev[e] = true
end
function Frame:RegisterUnitEvent(e)
    self:RegisterEvent(e)
end

local allFrames = {}
function CreateFrame(kind, name, parent)
    local f = newFrame(kind)
    rawset(f, "parent", parent)
    allFrames[#allFrames + 1] = f
    if name then _G[name] = f end
    return f
end

UIParent = newFrame("Frame")
UIParent:SetWidth(1920)
UIParent:SetHeight(1080)
local cursorX, cursorY = 800, 500
function GetCursorPosition() return cursorX, cursorY end
GameTooltip = newFrame("GameTooltip")
function GameTooltip:SetItemByID(id) self.lastItemID = id end

local chat = {}
DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, msg)
        chat[#chat + 1] = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    end,
}
SlashCmdList = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"

-- Mock WoW Forever 16001 globals + Secret Values ----------------------------

local inCombat = false
local instanceState = { name = "Eastern Kingdoms", instType = "none", id = 0 }
local targetState = { exists = false, guid = nil, name = nil, isPlayer = false, dead = false }
local mouseoverState = { exists = false, guid = nil, name = nil, dead = false }
local lootSlots = {}
INSTANCE_RESET_SUCCESS = "%s has been reset."
local secretSet = {}
local cachedItems = {
    [14149] = { "Subterranean Cape", "|cff0070dd[Subterranean Cape]|r", 3, 20, 15, "Armor", "Cloth", 1, "INVTYPE_CLOAK", 133768 },
    [13937] = { "Headmaster's Charge", "|cffa335ee[Headmaster's Charge]|r", 4, 62, 57, "Weapon", "Staves", 1, "INVTYPE_2HWEAPON", 135145 },
    [13956] = { "Clutch of Andros", "|cff0070dd[Clutch of Andros]|r", 3, 60, 55, "Armor", "Cloth", 1, "INVTYPE_WAIST", 132494 },
}
local requestedItems = {}
local registeredEllesmereElem = nil
local registeredUnlockListener = nil
local registeredSettingsCat = false

local subZoneText = "Headmaster's Study"
local uiMapID = nil
function issecretvalue(v) return secretSet[v] == true end
function GetBuildInfo() return "1.60.1", "60123", "Nov 28 2026", 16001 end
function InCombatLockdown() return inCombat end
function GetInstanceInfo() return instanceState.name, instanceState.instType, 1, "Normal", 5, 0, false, instanceState.id end
function GetSubZoneText() return subZoneText end
function GetMinimapZoneText() return subZoneText end
C_Map = {
    GetBestMapForUnit = function() return uiMapID end,
}
function UnitExists(u)
    if u == "target" then return targetState.exists end
    if u == "mouseover" then return mouseoverState.exists end
    return false
end
function UnitGUID(u)
    if u == "target" then return targetState.guid end
    if u == "mouseover" then return mouseoverState.guid end
    return nil
end
function UnitName(u)
    if u == "target" then return targetState.name end
    if u == "mouseover" then return mouseoverState.name end
    return nil
end
function UnitIsPlayer(u) return u == "target" and targetState.isPlayer or false end
function UnitIsDead(u)
    if u == "target" then return targetState.dead == true end
    if u == "mouseover" then return mouseoverState.dead == true end
    return false
end
function GetNumLootItems() return #lootSlots end
function GetLootSourceInfo(slot) return lootSlots[slot] and lootSlots[slot].guid or nil end
function GetLootSlotLink(slot) return lootSlots[slot] and lootSlots[slot].link or nil end
function SetPortraitTextureFromCreatureDisplayID() end

C_Secrets = {
    ShouldUnitIdentityBeSecret = function() return secretSet[targetState.guid] == true end,
}

C_Item = {
    GetItemInfo = function(id)
        local d = cachedItems[id]
        if d then return unpack(d) end
    end,
    GetItemInfoInstant = function(id)
        return id, "Armor", "Cloth", "INVTYPE_WRIST", 132606
    end,
    RequestLoadItemDataByID = function(id)
        requestedItems[id] = true
    end,
}

C_AddOns = {
    IsAddOnLoaded = function(name) return name == "EllesmereUI" end,
}

Settings = {
    RegisterCanvasLayoutCategory = function(panel, name)
        return { panel = panel, name = name, GetID = function() return 42 end }
    end,
    RegisterAddOnCategory = function()
        registeredSettingsCat = true
    end,
}

EllesmereUI = {
    ELLESMERE_GREEN = { r = 0.12, g = 0.85, b = 0.65 },
    DARK_BG = { r = 0.04, g = 0.05, b = 0.07 },
    GetFontPath = function() return "Fonts\\FRIZQT__.TTF" end,
    MakeUnlockElement = function(opts)
        return {
            key = opts.key,
            label = opts.label,
            getFrame = opts.getFrame,
            getSize = opts.getSize,
            setWidth = opts.setWidth,
            setHeight = opts.setHeight,
            savePosition = opts.savePos,
            loadPosition = opts.loadPos,
            clearPosition = opts.clearPos,
            applyPosition = opts.applyPos,
        }
    end,
    RegisterUnlockElements = function(_, elems)
        registeredEllesmereElem = elems and elems[1] or nil
    end,
    RegisterUnlockModeListener = function(_, _, fn)
        registeredUnlockListener = fn
    end,
}

-- Mock ForeverDungeonJournal + LoadOnDemand AtlasLootClassic ----------------

ForeverDungeonJournal_NS = {
    DB = {
        ["Hall of Thanes"] = {
            bosses = {
                {
                    name = "Faldrim Anvilmar",
                    npcID = 261306,
                    loot = {
                        { 270227, "Ephemeral Choker", "Neck", 3 },
                    },
                },
            },
        },
        ["Scholomance"] = {
            bosses = {
                {
                    name = "Kirtonos the Herald",
                    npcID = 10506,
                    loot = {
                        { 13956, "Clutch of Andros", "Waist, Cloth", 3 },
                    },
                },
                {
                    name = "Darkmaster Gandling",
                    npcID = 1853,
                    rare = true,
                    loot = {
                        { 13937, "Headmaster's Charge", "Two-Hand, Staff", 4 },
                    },
                },
            },
        },
        ["Scarlet Monastery: Graveyard"] = {
            bosses = {
                { name = "Bloodmage Thalnos", npcID = 4543, loot = { { 14149, "Subterranean Cape", "Back", 3 } } },
            },
        },
        ["Scarlet Monastery: Library"] = {
            bosses = {
                { name = "Arcanist Doan", npcID = 6487, loot = { { 13956, "Clutch of Andros", "Waist, Cloth", 3 } } },
                { name = "Trash Drops", trash = true, loot = { { 14149, "Subterranean Cape", "Back", 3 } } },
            },
        },
    },
    STATIC_DISPLAY_IDS = {
        [10506] = 11069,
        [1853] = 11073,
    },
    RUNLOG_ENCOUNTERS = {
        [2801] = { "Scholomance", "Darkmaster Gandling" },
        [2805] = { "Scholomance", "Kirtonos the Herald" },
    },
}

local atlasStorage = {}
AtlasLoot = {
    ItemDB = { Storage = atlasStorage },
    Data = {
        Droprate = {
            GetData = function(_, npcID, itemID)
                if npcID == 11520 and itemID == 14149 then return 33.4 end
            end,
        },
    },
    Loader = {
        LoadModule = function(_, modName, cb)
            if modName == "AtlasLootClassic_DungeonsAndRaids" then
                atlasStorage[modName] = {
                    Ragefire = {
                        name = "Ragefire Chasm",
                        LoadDifficulty = 1,
                        items = {
                            {
                                name = "Taragaman the Hungerer",
                                npcID = 11520,
                                [1] = {
                                    { 1, 14149 },
                                    { 2, 14148 },
                                },
                            },
                        },
                    },
                }
                if cb then cb(modName) end
            end
        end,
    },
}

-- Load addon files in TOC order ---------------------------------------------

local ns = {}
local toc = assert(io.open("Raccoon.toc", "r"))
for line in toc:lines() do
    local file = line:match("^([^#%s]+%.lua)%s*$")
    if file then
        file = file:gsub("\\", "/")
        local chunk, err = loadfile(file)
        assert(chunk, err)
        chunk("Raccoon", ns)
    end
end
toc:close()

local function fireEvent(event, ...)
    for _, f in ipairs(allFrames) do
        local ev = rawget(f, "events")
        if ev and ev[event] then
            f:Fire("OnEvent", event, ...)
        end
    end
end

-- Exercise lifecycle --------------------------------------------------------

fireEvent("ADDON_LOADED", "Raccoon")
fireEvent("PLAYER_LOGIN")

assert(registeredEllesmereElem and registeredEllesmereElem.setWidth and registeredEllesmereElem.setHeight, "registered resizable element with EllesmereUI unlock mode")
assert(registeredUnlockListener, "registered EllesmereUI unlock mode listener")
assert(registeredSettingsCat, "registered Blizzard Options -> AddOns -> Raccoon category")
assert(ns.index and #ns.index.bosses == 6, "indexed both FDJ and LoadOnDemand AtlasLoot bosses")

-- 1. Target known boss out of combat -> card auto-shows & requests uncached item
targetState = { exists = true, guid = "Creature-0-1-389-0-11520-001", name = "Taragaman the Hungerer", isPlayer = false }
fireEvent("PLAYER_TARGET_CHANGED")
assert(ns.Card.IsShown(), "card shown for known boss target")
assert(ns.Card.CurrentBoss().name == "Taragaman the Hungerer")
assert(requestedItems[14148], "requested uncached item 14148")

-- 2. Lazy item load updates visible card without errors
cachedItems[14148] = { "Crystalline Cuffs", "|cff0070dd[Crystalline Cuffs]|r", 3, 20, 15, "Armor", "Cloth", 1, "INVTYPE_WRIST", 132606 }
fireEvent("GET_ITEM_INFO_RECEIVED", 14148, true)
assert(ns.Card.IsShown())

-- 3. Enter combat with secret UnitGUID -> card stays visible without erroring!
inCombat = true
local secretGuid = {}
secretSet[secretGuid] = true
targetState = { exists = true, guid = secretGuid, name = secretGuid, isPlayer = false }
fireEvent("PLAYER_TARGET_CHANGED")
assert(ns.Card.IsShown(), "pre-pull boss card stays visible when combat target GUID is secret")

-- 4. Leave combat and target a player -> card hides
inCombat = false
targetState = { exists = true, guid = "Player-4455-1234", name = "Dan", isPlayer = true }
fireEvent("PLAYER_TARGET_CHANGED")
assert(not ns.Card.IsShown(), "card hides on player target")

-- 5. Slash commands, right-click lock, and hold-right-click resize
SlashCmdList.RACCOON("test faldrim")
assert(ns.Card.IsShown() and ns.Card.CurrentBoss().name == "Faldrim Anvilmar", "/rac test previews boss")

-- Hold right-click + drag resizes width and maxHeight without toggling lock
local cardFrame = _G.RaccoonCardFrame
cursorX, cursorY = 800, 500
cardFrame:Fire("OnMouseDown", "RightButton")
cursorX, cursorY = 884, 396
cardFrame:Fire("OnUpdate", 0.016)
cardFrame:Fire("OnMouseUp", "RightButton")
assert(RaccoonDB.locked == false, "right-drag resize does not lock card")
assert(RaccoonDB.width == 432, "width updated by right-drag resize")
assert(RaccoonDB.maxHeight == 504, "maxHeight updated by right-drag resize")

-- Short right-click (no drag) toggles lock
cardFrame:Fire("OnMouseDown", "RightButton")
cardFrame:Fire("OnMouseUp", "RightButton")
assert(RaccoonDB.locked == true, "short right-click locks card")
cardFrame:Fire("OnMouseDown", "RightButton")
cardFrame:Fire("OnMouseUp", "RightButton")
assert(RaccoonDB.locked == false, "short right-click unlocks card")

SlashCmdList.RACCOON("reset")
assert(RaccoonDB.width == nil and RaccoonDB.maxHeight == nil, "/rac reset clears custom size")
SlashCmdList.RACCOON("test")
assert(not ns.Card.IsShown(), "/rac test toggles preview off")
SlashCmdList.RACCOON("lock")
assert(RaccoonDB.locked == true)
SlashCmdList.RACCOON("shared")
assert(RaccoonDB.includeShared == true)
SlashCmdList.RACCOON("combat")
assert(RaccoonDB.hideInCombat == true)
SlashCmdList.RACCOON("combat")
assert(RaccoonDB.hideInCombat == false)
SlashCmdList.RACCOON("probe")

-- 6. Entering Scholomance auto-opens the compact dungeon companion with portrait bar
instanceState = { name = "Scholomance", instType = "party", id = 289 }
targetState = { exists = false }
fireEvent("PLAYER_ENTERING_WORLD")
assert(ns.Card.IsShown() and ns.Card.CurrentBoss().name == "Kirtonos the Herald", "entering dungeon opens first boss")

-- Clicking Gandling's portrait tile switches the displayed drops
local gandlingTile
for _, f in ipairs(allFrames) do
    local b = rawget(f, "bossRecord")
    if type(b) == "table" and b.name == "Darkmaster Gandling" then
        gandlingTile = f
        break
    end
end
assert(gandlingTile, "rendered portrait tile for Darkmaster Gandling")
assert(gandlingTile.rareBadge and gandlingTile.rareBadge:IsShown(), "rare portrait tile shows rare badge")
gandlingTile:Fire("OnClick")
assert(ns.Card.CurrentBoss().name == "Darkmaster Gandling", "clicking portrait tile selects Gandling")

-- Minimizing from a centered/RIGHT anchor converts to TOPLEFT so it collapses upwards
cardFrame:SetPoint("RIGHT", UIParent, "RIGHT", 0, 31)
local expandedH = cardFrame:GetHeight()
SlashCmdList.RACCOON("min")
assert(ns.Card.IsMinimized() and cardFrame:GetHeight() < expandedH, "/rac min collapses card to compact header")
assert(RaccoonDB.pos and RaccoonDB.pos.point == "TOPLEFT", "collapse anchors top edge so it folds upwards")
SlashCmdList.RACCOON("min")
assert(not ns.Card.IsMinimized() and cardFrame:GetHeight() == expandedH, "/rac min expands card back")

-- EllesmereUI Unlock Mode resizes width/maxHeight and preserves top-pinned anchor
registeredUnlockListener(true)
registeredEllesmereElem.setWidth("Raccoon_Card", 380)
registeredEllesmereElem.setHeight("Raccoon_Card", 280)
assert(RaccoonDB.width == 380 and RaccoonDB.maxHeight == 280, "EllesmereUI unlock mode adjusts width and maxHeight")
assert(cardFrame:GetHeight() == 280, "unlock mode outlines full maxHeight area")
registeredUnlockListener(false)
assert(RaccoonDB.pos and RaccoonDB.pos.point == "TOPLEFT", "exiting unlock mode pins TOPLEFT for upward collapse")

-- /rac settings toggles settings window
SlashCmdList.RACCOON("settings")
assert(_G.RaccoonSettingsFrame and _G.RaccoonSettingsFrame:IsShown(), "/rac settings opens settings window")
SlashCmdList.RACCOON("settings")
assert(not _G.RaccoonSettingsFrame:IsShown(), "/rac settings closes settings window")

-- Pulling Kirtonos fires ENCOUNTER_START -> snaps to Kirtonos; BOSS_KILL marks defeated with cross
-- (and never mutates RaccoonCardFrame's anchor during combat lockdown)
inCombat = true
cardFrame:SetPoint("RIGHT", UIParent, "RIGHT", 0, 31)
fireEvent("ENCOUNTER_START", 2805, "Kirtonos the Herald")
assert(ns.Card.CurrentBoss().name == "Kirtonos the Herald", "ENCOUNTER_START snaps to Kirtonos")
fireEvent("BOSS_KILL", 2805, "Kirtonos the Herald")
assert(ns.Card.IsShown() and ns.Card.CurrentBoss().name == "Kirtonos the Herald", "BOSS_KILL keeps card visible")
assert(cardFrame:GetPoint() == "RIGHT", "combat BOSS_KILL does not re-anchor RaccoonCardFrame")
local kirtonosTile
for _, f in ipairs(allFrames) do
    local b = rawget(f, "bossRecord")
    if type(b) == "table" and b.name == "Kirtonos the Herald" then
        kirtonosTile = f
        break
    end
end
assert(kirtonosTile and kirtonosTile.killCross and kirtonosTile.killCross:IsShown(), "defeated boss portrait shows kill cross")

-- Non-encounter/rare dungeon boss death via CHAT_MSG_COMBAT_HOSTILE_DEATH also marks defeated
fireEvent("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Darkmaster Gandling dies.")
assert(gandlingTile.killCross and gandlingTile.killCross:IsShown(), "CHAT_MSG_COMBAT_HOSTILE_DEATH marks boss defeated with kill cross")
inCombat = false

-- Entering Scarlet Monastery at entrance (no subzone/uiMap yet) defaults to first wing
-- (Graveyard) with clickable wing tabs so you never see all 4 wings dumped together
instanceState = { name = "Scarlet Monastery", instType = "party", id = 189 }
uiMapID = nil
subZoneText = ""
fireEvent("PLAYER_ENTERING_WORLD")
assert(ns.Card.IsShown() and ns.Card.CurrentBoss().name == "Bloodmage Thalnos", "defaults to Graveyard wing instead of all wings")

local libTab
for _, f in ipairs(allFrames) do
    local w = rawget(f, "wingRecord")
    if type(w) == "table" and w.label == "Library" then
        libTab = f
        break
    end
end
assert(libTab, "renders clickable Library wing tab")
libTab:Fire("OnClick")
assert(ns.Card.CurrentBoss().name == "Arcanist Doan", "clicking Library wing tab switches to Library bosses")

local trashTile
for _, f in ipairs(allFrames) do
    local b = rawget(f, "bossRecord")
    if type(b) == "table" and b.trash == true then
        trashTile = f
        break
    end
end
assert(trashTile, "renders Trash Drops tile in portrait bar")
trashTile:Fire("OnClick")
assert(ns.Card.CurrentBoss().name == "Trash Drops", "clicking Trash Drops tile shows trash drops")

-- Looting Arcanist Doan marks him killed via LOOT_OPENED + GetLootSourceInfo
lootSlots = { { guid = "Creature-0-1-189-0-6487-001", link = "|cff0070dd|Hitem:13956::::::::60:::::::|h[Clutch of Andros]|h|r" } }
fireEvent("LOOT_OPENED")
local doanTile
for _, f in ipairs(allFrames) do
    local b = rawget(f, "bossRecord")
    if type(b) == "table" and b.name == "Arcanist Doan" then
        doanTile = f
        break
    end
end
assert(doanTile and doanTile.killCross:IsShown(), "LOOT_OPENED + GetLootSourceInfo marks boss defeated")

-- Instance reset clears defeated boss crosses
fireEvent("CHAT_MSG_SYSTEM", "Scarlet Monastery has been reset.")
assert(not doanTile.killCross:IsShown(), "INSTANCE_RESET_SUCCESS clears kill cross")

-- Mousing over dead boss corpse also marks defeated
mouseoverState = { exists = true, guid = "Creature-0-1-189-0-6487-001", name = "Arcanist Doan", dead = true }
fireEvent("UPDATE_MOUSEOVER_UNIT")
assert(doanTile.killCross:IsShown(), "UPDATE_MOUSEOVER_UNIT on dead boss marks defeated")
mouseoverState = { exists = false }
lootSlots = {}
uiMapID = nil
subZoneText = ""

-- Leaving the dungeon hides the dungeon card
instanceState = { name = "Eastern Kingdoms", instType = "none", id = 0 }
fireEvent("PLAYER_ENTERING_WORLD")
assert(not ns.Card.IsShown(), "leaving dungeon hides dungeon card")

-- 7. External addon registers a custom provider at runtime via RaccoonAPI
assert(type(RaccoonAPI) == "table" and type(RaccoonAPI.RegisterProvider) == "function", "exposes global RaccoonAPI")
assert(RaccoonAPI.RegisterProvider({
    id = "CustomAddon",
    priority = 60,
    isAvailable = function() return true end,
    load = function(idx)
        ns.Index.AddBoss(idx, {
            name = "Custom World Boss",
            instance = "Silithus",
            source = "CustomAddon",
            npcIDs = 999001,
            items = { { itemID = 14149, name = "Subterranean Cape" } },
        })
    end,
}))
assert(ns.Index.Lookup(ns.index, 999001, nil, nil), "RaccoonAPI.RegisterProvider triggers immediate index rebuild")
assert(RaccoonAPI.UnregisterProvider("CustomAddon"))

SlashCmdList.RACCOON("toggle")
assert(RaccoonDB.enabled == false)

-- Load a separate UI with both optional addons present. Daylight can register
-- its skin before or after this addon, but must never double-dress a control.
do
    local addon = "Raccoon"
    local oldEUI, oldDUI = _G.EllesmereUI, _G.DaylightUI
    local events, calls, view = {}, {}, {}
    local accent, font = 0.6, "DaylightFont"
    local skin
    function view.RegisterSkin(name, fn)
        assert(name == addon and skin == nil)
        skin = fn
        return true
    end
    _G.DaylightUI = { API = {
        major = 1,
        For = function(name) assert(name == addon); return view end,
        On = function(key, fn, name)
            assert(name == addon and not events[key], "Duplicate Daylight listener")
            events[key] = fn
        end,
        Font = function() return font end,
        Accent = function() return accent, 0.7, 0.8 end,
        GetSetting = function(scope, key)
            assert(scope == "general")
            if key == "textOutline" then return "OUTLINE" end
            return false
        end,
        Colors = function() return { TEXT = {0.91, 0.9, 0.89}, LABEL = {0.75, 0.65, 0.55} } end,
        CardColors = function() return { card = {0.10, 0.11, 0.12}, line = {1, 1, 1, 0.07} } end,
        Skin = function(frame, opts)
            assert(opts.window)
            calls[frame] = (calls[frame] or 0) + 1
        end,
    } }
    _G.EllesmereUI = { RegisterSkin = function() error("Two skins registered") end }
    local ui = setmetatable({}, { __index = ns })
    assert(loadfile("Theme.lua"))(addon, ui)
    assert(loadfile("Widgets.lua"))(addon, ui)
    events.Login()
    ui.Theme.Load()
    assert(ui.Theme.font == font and ui.Theme.fontFlags == "OUTLINE" and not ui.Theme.fontShadow)
    assert(ui.Theme.accent[1] == accent and ui.Theme.text[4] == 1 and ui.Theme.muted[3] == 0.55)
    assert(ui.Theme.bgRaised[3] == 0.12 and ui.Theme.hairline[4] == 0.07)
    assert(ui.Theme.skin == nil, "Do not style controls before the Daylight skin is enabled")
    skin({
        Button = function(_, host)
            assert(host == nil, "Ellesmere icon keys leaked to Daylight")
            calls.buttons = (calls.buttons or 0) + 1
        end,
        Inset = function() calls.inset = true end,
        Panel = function() calls.panel = true end,
        Close = function() calls.close = true end,
    })
    local win = ui.W.Window(addon .. "DaylightTest", 300, 180, "Test")
    local area = ui.W.Panel(win, "inset")
    ui.W.Panel(area, "raised")
    local button = ui.W.Button(area, "Go", 75, 22, function() calls.clicked = true end)
    button:Fire("OnClick")
    assert(calls.clicked and calls.close and calls.inset and calls.panel)
    assert(calls[win] == 1)
    win:Fire("OnSizeChanged")
    assert(calls[win] == 2, "Window shell follows resizing")
    assert(calls.buttons == 1)
    font, accent = "SecondFont", 0.25
    events.StyleChanged()
    assert(ui.Theme.font == font and win.title:GetText():find("|cff40b3cc", 1, true))

    local anchor, default, unlocked, saved, reset = nil, nil, false, 0, 0
    _G.DaylightUI.API.IsUnlocked = function() return unlocked end
    function view.RegisterMover(frame, key, label, base)
        assert(not anchor and key == "card" and label == ns.TITLE)
        anchor, default = frame, base
        anchor:SetPoint("TOPLEFT", UIParent, "CENTER", 300, 200)
        return true
    end
    function view.SaveMover(key)
        assert(key == "card" and not inCombat)
        saved = saved + 1
    end
    function view.ResetMover(key)
        assert(key == "card" and not inCombat)
        reset = reset + 1
    end
    local oldCard = _G.RaccoonCardFrame
    ui.db = { width = 324, pos = {point = "TOPLEFT", relPoint = "TOPLEFT", x = 861, y = -71} }
    assert(loadfile("Card.lua"))(addon, ui)
    local frame = ui.Card.Init()
    assert(ui.Card.Init() == frame and default[4] == 861 and default[5] == -71)
    assert(anchor:GetWidth() == 324 and anchor:GetHeight() == 400)
    assert(frame.parent == anchor and select(2, frame:GetPoint()) == anchor)
    unlocked = true
    events.UnlockChanged()
    events.UnlockChanged()
    assert(frame:IsShown() and frame:GetHeight() == 400)
    unlocked = false
    events.UnlockChanged()
    assert(not frame:IsShown() and ui.db.pos.x == 861, "Unlock preview restores hidden state")
    ui.Card.SetWidth(380)
    ui.Card.SetMaxHeight(280)
    assert(anchor:GetWidth() == 380 and anchor:GetHeight() == 280 and saved == 2)
    local sample = ui.index.bosses[1]
    ui.Card.ShowBoss(sample, ui.Index.VisibleItems(sample, false), false, {collapsible = true})
    ui.Card.SetMinimized(true)
    assert(frame:GetHeight() < 280 and anchor:GetHeight() == 280 and frame:GetPoint() == "TOPLEFT")
    unlocked = true
    events.UnlockChanged()
    assert(frame:GetHeight() == 280)
    unlocked = false
    events.UnlockChanged()
    assert(frame:IsShown() and ui.Card.IsMinimized(), "Restore an existing minimized card")
    function anchor:GetEffectiveScale() return 0.75 end
    frame:Fire("OnDragStart")
    frame:Fire("OnDragStop")
    assert(saved == 3 and ui.db.pos.x == 525 and ui.db.pos.y == -780)
    assert(default[4] == 525 and default[5] == -780, "Direct drag respects Daylight scaling")
    inCombat = true
    ui.Card.ResetLayout()
    assert(reset == 0)
    inCombat = false
    anchor:Fire("OnEvent", "PLAYER_REGEN_ENABLED")
    assert(reset == 1 and default[1] == "TOP" and default[4] == 240)
    assert(anchor:GetWidth() == 348 and anchor:GetHeight() == 400)
    _G.RaccoonCardFrame = oldCard
    _G.DaylightUI.API.major = 2
    _G.EllesmereUI = nil
    local fallback = {}
    assert(loadfile("Theme.lua"))(addon, fallback)
    fallback.Theme.Load()
    assert(not fallback.Theme.daylight and not fallback.Theme.skin, "Unsupported API keeps standalone UI")
    _G.EllesmereUI, _G.DaylightUI = oldEUI, oldDUI
end

print(string.format("OK (smoke passed, %d chat lines)", #chat))
