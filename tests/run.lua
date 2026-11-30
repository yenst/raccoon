-- Pure Lua 5.1 unit tests for Raccoon (Init, Index, Providers).
-- Run from the repository root:
--   lua5.1 tests/run.lua

local ns = {}
local function loadModule(path)
    local chunk, err = loadfile(path)
    assert(chunk, err)
    chunk("Raccoon", ns)
end

loadModule("Init.lua")
loadModule("Index.lua")
loadModule("Providers.lua")
loadModule("Providers/FDJ.lua")
loadModule("Providers/DungeonQuestAtlas.lua")
loadModule("Providers/Lootified.lua")
loadModule("Providers/AtlasLoot.lua")
loadModule("Providers/EncounterJournal.lua")
loadModule("Providers/AllTheThings.lua")
loadModule("Providers/LoonBestInSlot.lua")

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write("FAIL: " .. name .. "\n  " .. tostring(err) .. "\n")
    end
end

local function eq(actual, expected, msg)
    if actual ~= expected then
        error((msg or "mismatch") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

-- Init helpers --------------------------------------------------------------

test("ParseNpcID handles creatures, vehicles, players, and secrets", function()
    eq(ns.ParseNpcID("Creature-0-4455-389-12-11520-0000123ABC"), 11520)
    eq(ns.ParseNpcID("Vehicle-0-4455-389-12-261319-0000123ABC"), 261319)
    eq(ns.ParseNpcID("Player-4455-01234567"), nil)
    eq(ns.ParseNpcID(nil), nil)

    local secretToken = {}
    _G.issecretvalue = function(v) return v == secretToken end
    eq(ns.ParseNpcID(secretToken), nil)
    _G.issecretvalue = nil
end)

test("CleanText and NormalizeName strip escapes and normalize apostrophes", function()
    local raw = "Hall of Thanes|cffffffff|TInterface\\AddOns\\AtlasLootClassic\\ltn4.tga:18:18:2:0|t|r"
    eq(ns.CleanText(raw), "Hall of Thanes")
    eq(ns.NormalizeName("Rath\226\128\153mael"), "rath'mael")
    eq(ns.NormalizeName("Rath'mael"), "rath'mael")
    eq(ns.NormalizeName("|cffC0C0C0Ring of Law:|r  Gorosh"), "ring of law: gorosh")
end)

test("FormatDropRate formats percentages cleanly", function()
    eq(ns.FormatDropRate(56.07), "56%")
    eq(ns.FormatDropRate(10.0), "10%")
    eq(ns.FormatDropRate(4.33), "4.3%")
    eq(ns.FormatDropRate(0.9), "0.9%")
    eq(ns.FormatDropRate(0), "")
    eq(ns.FormatDropRate(nil), "")
end)

test("FormatSlotType and CompactSlotHint produce compact labels", function()
    eq(ns.FormatSlotType("INVTYPE_CHEST", "Armor", "Cloth"), "Chest · Cloth")
    eq(ns.FormatSlotType("INVTYPE_NECK", "Armor", "Miscellaneous"), "Neck")
    eq(ns.FormatSlotType("INVTYPE_WEAPON", "Weapon", "One-Handed Swords"), "1H Sword")
    eq(ns.FormatSlotType("INVTYPE_2HWEAPON", "Weapon", "Staves"), "2H Staff")
    eq(ns.FormatSlotType("", "Recipe", "Blacksmithing"), "Blacksmithing")
    eq(ns.CompactSlotHint("Two-Hand, Staff"), "2H Staff")
    eq(ns.CompactSlotHint("Chest, Mail"), "Chest · Mail")
end)

-- Index & Providers ---------------------------------------------------------

test("Providers merge FDJ + AtlasLoot bosses, skip junk, and enrich drop rates", function()
    local fakeFDJ = {
        DB = {
            ["Hall of Thanes"] = {
                bosses = {
                    {
                        name = "Faldrim Anvilmar",
                        npcID = 261306,
                        aliases = { "Faldrim Anvilmar" },
                        loot = {
                            { 270227, "Ephemeral Choker", "Neck", 3 },
                            { 271096, "Aetherwisp Bracers", "Wrist, Cloth", 3 },
                        },
                    },
                    {
                        name = "Trash Drops",
                        trash = true,
                        loot = { { 99999, "Trash Item", "Back", 3 } },
                    },
                },
            },
            ["Ragefire Chasm"] = {
                bosses = {
                    {
                        name = "Taragaman the Hungerer",
                        npcID = 11520,
                        loot = {
                            { 14149, "Subterranean Cape", "Back", 3 },
                        },
                    },
                },
            },
        },
        GetBossSharedLoot = function(dungeonName, boss)
            if dungeonName == "Ragefire Chasm" and boss.name == "Taragaman the Hungerer" then
                return { { 252512, "Brawler's Leather Helm", "Head, Leather", 3 } }
            end
        end,
    }

    local fakeStorage = {
        __atlaslootdata = { addonName = "AtlasLootClassic_DungeonsAndRaids" },
        GetItemTableType = function(_, id)
            if id == 2 then return { "Set", "Item" } end
            return { "Item", "Item" }
        end,
        Ragefire = {
            name = "Ragefire Chasm|cffffffff|Ticon|t|r",
            LoadDifficulty = 1,
            items = {
                {
                    name = "Taragaman the Hungerer",
                    npcID = 11520,
                    [1] = {
                        { 1, 14149 },
                        { 2, 14148 },
                        { 16, "INV_Box_01", nil, "Forever", nil },
                        { 17, 251361 },
                    },
                },
                {
                    name = "Keys",
                    ExtraList = true,
                    [1] = { { 1, 12344 } },
                },
                {
                    name = "Tier 1",
                    TableType = 2,
                    [1] = { { 1, 203 } },
                },
            },
        },
        Shadowfang = {
            name = "Shadowfang Keep",
            LoadDifficulty = 1,
            items = {
                {
                    name = "Razorclaw / Butcher",
                    npcID = { 3865, 3864 },
                    [1] = {
                        { 1, 1292 },
                    },
                },
            },
        },
        ShapersTerrace = {
            name = "Shaper's Terrace",
            LoadDifficulty = 1,
            items = {
                {
                    name = "Loot will be updated asap!",
                    [1] = {},
                },
            },
        },
    }

    local fakeAtlasLoot = {
        ItemDB = { Storage = { AtlasLootClassic_DungeonsAndRaids = fakeStorage } },
        Data = {
            Droprate = {
                GetData = function(_, npcID, itemID)
                    if npcID == 11520 and itemID == 14149 then return 32.5 end
                    if npcID == 11520 and itemID == 14148 then return 18.2 end
                end,
            },
        },
    }

    local idx = ns.Providers.BuildIndex({ fdj = fakeFDJ, atlasLoot = fakeAtlasLoot })
    eq(#idx.bosses, 3, "only real non-empty bosses indexed")

    -- Merged boss: FDJ + AtlasLoot items, enriched with drop rates, shared optional.
    local tara = ns.Index.Lookup(idx, 11520, "Taragaman the Hungerer", "Ragefire Chasm")
    assert(tara, "lookup by npcID")
    local noShared = ns.Index.VisibleItems(tara, false)
    eq(#noShared, 3, "3 boss drops excluding shared helm")
    eq(noShared[1].itemID, 14149)
    eq(noShared[1].slotType, "Back", "FDJ slot preserved")
    eq(noShared[1].dropRate, 32.5, "AtlasLoot drop rate merged onto FDJ item")
    eq(noShared[2].itemID, 14148)
    eq(noShared[2].dropRate, 18.2)
    eq(noShared[3].itemID, 251361)

    local withShared = ns.Index.VisibleItems(tara, true)
    eq(#withShared, 4, "shared helm included when enabled")

    -- Multi-npcID boss lookup works for either ID.
    local sfk1 = ns.Index.Lookup(idx, 3865, nil, nil)
    local sfk2 = ns.Index.Lookup(idx, 3864, nil, nil)
    assert(sfk1 and sfk1 == sfk2, "both npcIDs resolve to same multi-boss record")

    -- Name fallback when npcID is unknown.
    local faldrim = ns.Index.Lookup(idx, nil, "Faldrim Anvilmar", "Hall of Thanes")
    assert(faldrim and faldrim.npcIDs[1] == 261306)

    -- Query search for /rac test.
    eq(ns.Index.FindByQuery(idx, "11520"), tara)
    eq(ns.Index.FindByQuery(idx, "faldrim"), faldrim)

    -- FDJ trash drops are indexed separately per instance without polluting boss lookups
    local hotTrash = ns.Index.TrashForInstance(idx, "Hall of Thanes", nil)
    assert(hotTrash and hotTrash.trash == true and #hotTrash.items == 1 and hotTrash.items[1].itemID == 99999)
    eq(ns.Index.Lookup(idx, nil, "Trash Drops", "Hall of Thanes"), nil, "trash never matches target lookup")
end)

test("Index.Lookup disambiguates duplicate boss names by instance", function()
    local idx = ns.Index.New()
    ns.Index.AddBoss(idx, {
        name = "The Baron",
        instance = "Ruins of Lordaeron",
        source = "FDJ",
        npcIDs = 250660,
        items = { { itemID = 271204, name = "Meathook Slicer" } },
    })
    ns.Index.AddBoss(idx, {
        name = "The Baron",
        instance = "Stratholme",
        source = "AtlasLoot",
        npcIDs = 10440,
        items = { { itemID = 13505, name = "Runeblade of Baron Rivendare" } },
    })

    local a = ns.Index.Lookup(idx, nil, "The Baron", "Ruins of Lordaeron")
    local b = ns.Index.Lookup(idx, nil, "The Baron", "Stratholme")
    eq(a.items[1].itemID, 271204)
    eq(b.items[1].itemID, 13505)
end)

test("Index resolves instance boss lists and ENCOUNTER_START lookups", function()
    local fakeFDJ = {
        DB = {
            ["Scholomance"] = {
                bosses = {
                    { name = "Kirtonos the Herald", npcID = 10506, customIcon = "Interface\\Icons\\INV_Misc_Head_Undead_01", loot = { { 13956, "Clutch of Andros", "Waist, Cloth", 3 } } },
                    { name = "Darkmaster Gandling", npcID = 1853, loot = { { 13937, "Headmaster's Charge", "Two-Hand, Staff", 4 } } },
                },
            },
            ["Scarlet Monastery: Graveyard"] = {
                bosses = {
                    { name = "Bloodmage Thalnos", npcID = 4543, loot = { { 7685, "Orb of the Forgotten Seer", "Off Hand", 3 } } },
                },
            },
            ["Scarlet Monastery: Library"] = {
                bosses = {
                    { name = "Arcanist Doan", npcID = 6487, loot = { { 7714, "Hypnotic Blade", "Main Hand, Dagger", 3 } } },
                },
            },
        },
        STATIC_DISPLAY_IDS = {
            [1853] = 11073,
        },
        RUNLOG_ENCOUNTERS = {
            [2801] = { "Scholomance", "Darkmaster Gandling" },
            [2805] = { "Scholomance", "Kirtonos the Herald" },
        },
    }
    local fakeAtlasLoot = {
        ItemDB = {
            Storage = {
                AtlasLootClassic_DungeonsAndRaids = {
                    Scholomance = {
                        name = "Scholomance",
                        InstanceID = 289,
                        LoadDifficulty = 1,
                        items = {
                            { name = "Kirtonos the Herald", npcID = 10506, DisplayIDs = { { 11069 } }, [1] = { { 1, 13956 } } },
                            { name = "Darkmaster Gandling", npcID = 1853, [1] = { { 1, 13937 } } },
                        },
                    },
                },
            },
        },
    }

    local idx = ns.Providers.BuildIndex({ fdj = fakeFDJ, atlasLoot = fakeAtlasLoot })
    local scholoByID = ns.Index.BossesForInstance(idx, "Scholomance", 289)
    eq(#scholoByID, 2, "Scholomance lists 2 bosses")
    eq(scholoByID[1].name, "Kirtonos the Herald")
    eq(scholoByID[1].displayID, 11069, "AtlasLoot DisplayIDs merged onto boss")
    eq(scholoByID[1].icon, "Interface\\Icons\\INV_Misc_Head_Undead_01", "FDJ customIcon preserved")
    eq(scholoByID[2].name, "Darkmaster Gandling")
    eq(scholoByID[2].displayID, 11073, "FDJ STATIC_DISPLAY_IDS resolved")

    local smWings = ns.Index.BossesForInstance(idx, "Scarlet Monastery", nil)
    eq(#smWings, 2, "wing prefix match returns both Scarlet Monastery bosses")

    local gandling = ns.Index.LookupEncounter(idx, 2801, "Something Else", "Scholomance", 289)
    assert(gandling and gandling.name == "Darkmaster Gandling", "encounterID resolves Gandling")

    local byName = ns.Index.LookupEncounter(idx, 99999, "Arcanist Doan", "Scarlet Monastery", nil)
    assert(byName and byName.name == "Arcanist Doan", "encounter name fallback resolves Doan")
end)

test("DungeonQuestAtlas provider indexes Forever dungeons, raids, members, and drop chances", function()
    local fakeDQA = {
        Dungeons = {
            { key = "ALCAZ", name = "Alcaz Prison", instanceID = 2994 },
        },
        Bosses = {
            ALCAZ = {
                {
                    name = "The Questioner",
                    npcID = 256236,
                    display = 140092,
                    loot = { { 276742, 33.3 }, { 276743 } },
                },
                {
                    name = "Council of Trolls",
                    kind = "rare",
                    members = { { npcID = 5712 }, { npcID = 5713 } },
                    loot = { { 10795, 25 } },
                },
                { name = "Trash mobs", kind = "trash", loot = { { 287021 } } },
                { name = "Recipes", kind = "recipes", loot = { { 287022 } } },
            },
        },
        Raids = {
            {
                key = "ONYXIA",
                name = "Onyxia's Lair",
                instanceID = 249,
                bosses = {
                    { name = "Onyxia", npcID = 10184, display = 8570, loot = { { 16921, 23.4 }, { 17078, 25 } } },
                },
            },
        },
    }

    local idx = ns.Providers.BuildIndex({ dqa = fakeDQA })
    eq(#idx.bosses, 3, "skips trash/recipes and indexes dungeon + raid bosses")
    local q = ns.Index.Lookup(idx, 256236, nil, nil)
    assert(q and q.displayID == 140092 and q.instanceID == 2994 and not q.rare)
    eq(q.items[1].dropRate, 33.3, "DQA drop chance captured")
    local trollA = ns.Index.Lookup(idx, 5712, nil, nil)
    local trollB = ns.Index.Lookup(idx, 5713, nil, nil)
    assert(trollA and trollA == trollB and trollA.rare == true, "multi-member rare boss resolves and preserves rare flag")
    local ony = ns.Index.Lookup(idx, 10184, nil, nil)
    assert(ony and ony.instance == "Onyxia's Lair" and ony.items[1].dropRate == 23.4)
    local alcazTrash = ns.Index.TrashForInstance(idx, "Alcaz Prison", 2994)
    assert(alcazTrash and #alcazTrash.items == 1 and alcazTrash.items[1].itemID == 287021, "DQA trash indexed")
end)

test("Lootified provider indexes bosses, drop chances, and packed item metadata", function()
    local fakeLootified = {
        Data = {
            Items = {
                [872] = "Rockslicer|Two-Hand Axe|S",
                [5187] = "Rhahk'Zor's Hammer||S",
            },
            Instances = {
                {
                    key = "DM",
                    name = "The Deadmines",
                    instanceIDs = { 36 },
                    trash = { 8492 },
                    bosses = {
                        {
                            name = "Rhahk'Zor",
                            npc = 644,
                            display = 14403,
                            rare = true,
                            loot = { 872, 5187 },
                            chance = { 5, 95 },
                        },
                    },
                },
            },
        },
    }

    local idx = ns.Providers.BuildIndex({ lootified = fakeLootified })
    eq(#idx.bosses, 1, "indexes Lootified boss without trash")
    local rz = ns.Index.Lookup(idx, 644, nil, nil)
    assert(rz and rz.displayID == 14403 and rz.instanceID == 36 and rz.rare == true)
    eq(rz.items[1].name, "Rockslicer", "packed fallback item name parsed")
    eq(rz.items[1].slotType, "2H Axe", "packed slot text compacted")
    eq(rz.items[1].dropRate, 5)
    eq(rz.items[2].dropRate, 95)
    local dmTrash = ns.Index.TrashForInstance(idx, "The Deadmines", 36)
    assert(dmTrash and #dmTrash.items == 1 and dmTrash.items[1].itemID == 8492, "Lootified trash indexed")
end)

test("AtlasLoot supports multiple dungeon/raid expansion modules and skips non-dungeon modules", function()
    local fakeAtlasLoot = {
        ItemDB = {
            Storage = {
                AtlasLootClassic_DungeonsAndRaids = {
                    MoltenCore = {
                        name = "Molten Core",
                        InstanceID = 409,
                        LoadDifficulty = 1,
                        items = {
                            { name = "Ragnaros", npcID = 11502, [1] = { { 1, 18814 } } },
                        },
                    },
                },
                AtlasLoot_BurningCrusade = {
                    Karazhan = {
                        name = "Karazhan",
                        InstanceID = 532,
                        LoadDifficulty = 1,
                        items = {
                            { name = "Prince Malchezaar", npcID = 15690, [1] = { { 1, 28770 } } },
                        },
                    },
                },
                AtlasLootClassic_Crafting = {
                    Blacksmithing = {
                        name = "Blacksmithing",
                        LoadDifficulty = 1,
                        items = {
                            { name = "Plans", [1] = { { 1, 12345 } } },
                        },
                    },
                },
            },
        },
    }

    local idx = ns.Providers.BuildIndex({ atlasLoot = fakeAtlasLoot })
    eq(#idx.bosses, 2, "only dungeon/raid AtlasLoot modules indexed")
    assert(ns.Index.Lookup(idx, 11502, nil, nil), "Classic module indexed")
    assert(ns.Index.Lookup(idx, 15690, nil, nil), "Burning Crusade module indexed")
    assert(ns.Providers.IsWatchedAddon("AtlasLoot_BurningCrusade"), "watches expansion AtlasLoot modules")
end)

test("EncounterJournal provider indexes bosses, encounters, creatures, and restores EJ state", function()
    local state = { tier = 2, diff = 14, filterClass = 8, filterSpec = 63, inst = nil, enc = nil }
    local fakeEJ = {
        GetNumTiers = function() return 1 end,
        GetCurrentTier = function() return state.tier end,
        SelectTier = function(t) state.tier = t end,
        GetDifficulty = function() return state.diff end,
        SetDifficulty = function(d) state.diff = d end,
        GetLootFilter = function() return state.filterClass, state.filterSpec end,
        SetLootFilter = function(c, s) state.filterClass, state.filterSpec = c, s end,
        ResetLootFilter = function() state.filterClass, state.filterSpec = 0, 0 end,
        GetInstanceByIndex = function(i, isRaid)
            if not isRaid and i == 1 then
                return 226, "Ragefire Chasm", "", 0, 0, 0, 0, 0, "", false, 389
            end
        end,
        SelectInstance = function(id) state.inst = id end,
        GetEncounterInfoByIndex = function(i, instID)
            if instID == 226 and i == 1 then
                return "Oggleflint", "", 4001, 0, "", 226, 1443
            end
        end,
        SelectEncounter = function(id) state.enc = id end,
        GetCreatureInfo = function(c, encID)
            if encID == 4001 and c == 1 then
                return 11517, "Oggleflint", "", 10841, 134400
            end
        end,
        GetNumLoot = function() return state.enc == 4001 and 2 or 0 end,
        GetLootInfoByIndex = function(i)
            if i == 1 then
                return { itemID = 14145, name = "Cursed Felblade", slot = "One-Hand", armorType = "Sword", itemQuality = 3 }
            elseif i == 2 then
                return { itemID = 14149, name = "Subterranean Cape", slot = "Back", itemQuality = 3 }
            end
        end,
    }

    local idx = ns.Providers.BuildIndex({ ej = fakeEJ })
    local ogg = ns.Index.Lookup(idx, 11517, nil, nil)
    assert(ogg and ogg.name == "Oggleflint", "EJ boss indexed by creature ID")
    eq(ogg.displayID, 10841, "EJ creature displayID captured")
    eq(ogg.icon, 134400, "EJ numeric creature icon captured")
    eq(#ogg.items, 2, "EJ items extracted")
    eq(ogg.items[1].slotType, "1H Sword", "EJ slot + armorType formatted")
    eq(ns.Index.LookupEncounter(idx, 1443, nil, "Ragefire Chasm", 389), ogg, "EJ dungeonEncounterID registered")
    eq(state.tier, 2, "EJ tier restored")
    eq(state.diff, 14, "EJ difficulty restored")
    eq(state.filterClass, 8, "EJ class filter restored")
    eq(state.filterSpec, 63, "EJ spec filter restored")
end)

test("AllTheThings provider walks instance/boss groups safely and skips quests", function()
    local cyclicNode = { name = "Loop" }
    cyclicNode.g = { cyclicNode }
    local fakeATT = {
        GetDatabaseRoot = function()
            return {
                g = {
                    {
                        instanceID = 469,
                        name = "Blackwing Lair",
                        g = {
                            {
                                encounterID = 617,
                                name = "|cffffd100Nefarian|r",
                                crs = { 11583, 10162 },
                                g = {
                                    { itemID = 19379, name = "Neltharion's Tear", q = 4 },
                                    {
                                        name = "Heroic",
                                        g = {
                                            { itemID = 19364, name = "Ashkandi", q = 4 },
                                        },
                                    },
                                    { questID = 7781, g = { { itemID = 19002 } } },
                                    cyclicNode,
                                },
                            },
                        },
                    },
                },
            }
        end,
    }

    local idx = ns.Providers.BuildIndex({ att = fakeATT })
    local nef = ns.Index.Lookup(idx, 11583, nil, nil)
    assert(nef and nef.name == "Nefarian", "ATT boss indexed and color codes stripped")
    eq(ns.Index.Lookup(idx, 10162, nil, nil), nef, "ATT secondary crs npcID indexed")
    eq(ns.Index.LookupEncounter(idx, 617, nil, "Blackwing Lair", 469), nef, "ATT encounterID indexed")
    eq(#nef.items, 2, "ATT skips quest subtrees and handles cycles")
end)

test("LoonBestInSlot provider groups boss drops and ignores non-boss sources", function()
    local fakeLBIS = {
        ItemSources = {
            [18814] = { SourceType = "Drop", Source = "Ragnaros", SourceLocation = "Molten Core", Name = "Choker of the Fire Lord" },
            [17103] = {
                { SourceType = "Raid", Source = "Ragnaros", SourceLocation = "Molten Core", Name = "Azuresong Mageblade" },
                { SourceType = "Quest", Source = "Duke Hydraxis", SourceLocation = "Azshara" },
            },
            [19145] = { SourceType = "Drop", Source = "Trash Mobs", SourceLocation = "Molten Core" },
            [12640] = { SourceType = "Profession", Source = "Blacksmithing", SourceLocation = "" },
        },
    }

    local idx = ns.Providers.BuildIndex({ lbis = fakeLBIS })
    eq(#idx.bosses, 1, "only real boss drops indexed from LBIS")
    local rag = ns.Index.Lookup(idx, nil, "Ragnaros", "Molten Core")
    assert(rag and #rag.items == 2, "both Ragnaros drops grouped")
    eq(rag.items[1].itemID, 17103)
    eq(rag.items[2].itemID, 18814)
end)

test("Provider registry isolates errors, respects priority, and supports RaccoonAPI", function()
    assert(RaccoonAPI.RegisterProvider({
        id = "BrokenProvider",
        priority = 5,
        isAvailable = function() error("boom") end,
        load = function() error("load failure") end,
    }))
    assert(RaccoonAPI.RegisterProvider({
        id = "CustomTest",
        priority = 15,
        addons = { "MyCustomLootAddon" },
        isAvailable = function() return true end,
        load = function(idx)
            ns.Index.AddBoss(idx, {
                name = "Custom Boss",
                instance = "Custom Wing",
                source = "CustomTest",
                npcIDs = 88888,
                items = { { itemID = 12345, name = "Custom Drop" } },
            })
        end,
    }))

    assert(ns.Providers.IsWatchedAddon("MyCustomLootAddon"), "watched addons updated dynamically")
    local idx = ns.Providers.BuildIndex({})
    local boss = ns.Index.Lookup(idx, 88888, nil, nil)
    assert(boss and boss.name == "Custom Boss", "healthy providers still succeed when another throws")

    local statuses = ns.Providers.Status({})
    local foundBroken, foundCustom = false, false
    for _, st in ipairs(statuses) do
        if st.id == "BrokenProvider" then
            eq(st.available, false, "throwing isAvailable degrades to false")
            foundBroken = true
        elseif st.id == "CustomTest" then
            eq(st.available, true)
            foundCustom = true
        end
    end
    assert(foundBroken and foundCustom, "Status reports all registered providers")

    assert(RaccoonAPI.UnregisterProvider("BrokenProvider"))
    assert(RaccoonAPI.UnregisterProvider("CustomTest"))
    assert(not ns.Providers.IsWatchedAddon("MyCustomLootAddon"), "unregistered provider addons cleaned up")
end)

test("Rare flag merges across FDJ and AtlasLoot specialType", function()
    local fakeFDJ = {
        DB = {
            ["The Deadmines"] = {
                bosses = {
                    { name = "Miner Johnson", npcID = 3586, rare = true, loot = { { 5443, "Gold-plated Buckler", "Shield", 3 } } },
                },
            },
        },
    }
    local fakeAtlas = {
        ItemDB = {
            Storage = {
                AtlasLootClassic_DungeonsAndRaids = {
                    BlackrockDepths = {
                        name = "Blackrock Depths",
                        LoadDifficulty = 1,
                        items = {
                            { name = "Panzor the Invincible", npcID = 8923, specialType = "rare", [1] = { { 1, 11782 } } },
                        },
                    },
                },
            },
        },
    }
    local idx = ns.Providers.BuildIndex({ fdj = fakeFDJ, atlasLoot = fakeAtlas })
    assert(ns.Index.Lookup(idx, 3586, nil, nil).rare == true, "FDJ boss.rare flagged")
    assert(ns.Index.Lookup(idx, 8923, nil, nil).rare == true, "AtlasLoot specialType='rare' flagged")
end)

test("Multi-wing dungeons normalize separators and isolate each wing despite shared instanceID", function()
    local fakeFDJ = {
        DB = {
            ["Scarlet Monastery: Graveyard"] = {
                bosses = {
                    { name = "Bloodmage Thalnos", npcID = 4543, loot = { { 7685, "Orb of the Forgotten Seer", "Off Hand", 3 } } },
                },
            },
            ["Scarlet Monastery: Library"] = {
                bosses = {
                    { name = "Arcanist Doan", npcID = 6487, loot = { { 7714, "Hypnotic Blade", "Main Hand, Dagger", 3 } } },
                },
            },
        },
    }
    local fakeAtlas = {
        ItemDB = {
            Storage = {
                AtlasLootClassic_DungeonsAndRaids = {
                    ScarletMonasteryGraveyard = {
                        name = "Scarlet Monastery - Graveyard",
                        InstanceID = 189,
                        LoadDifficulty = 1,
                        items = {
                            { name = "Bloodmage Thalnos", npcID = 4543, [1] = { { 1, 7685 } } },
                        },
                    },
                    ScarletMonasteryLibrary = {
                        name = "Scarlet Monastery - Library",
                        InstanceID = 189,
                        LoadDifficulty = 1,
                        items = {
                            { name = "Houndmaster Loksey", npcID = 3974, [1] = { { 1, 7710 } } },
                            { name = "Arcanist Doan", npcID = 6487, [1] = { { 1, 7714 } } },
                            { name = "Trash Mobs", ExtraList = true, [1] = { { 1, 7727 } } },
                        },
                    },
                },
            },
        },
    }

    local idx = ns.Providers.BuildIndex({ fdj = fakeFDJ, atlasLoot = fakeAtlas })
    local lib = ns.Index.BossesForInstance(idx, "Scarlet Monastery: Library", 189)
    eq(#lib, 2, "Library wing only returns Library bosses (not Graveyard)")
    eq(lib[1].name, "Arcanist Doan")
    eq(lib[2].name, "Houndmaster Loksey")

    local gy = ns.Index.BossesForInstance(idx, "Scarlet Monastery - Graveyard", 189)
    eq(#gy, 1, "Graveyard wing only returns Graveyard bosses regardless of dash vs colon")
    eq(gy[1].name, "Bloodmage Thalnos")

    -- WingsForInstance groups shared-ID wings cleanly in progression order
    local wings = ns.Index.WingsForInstance(idx, "Scarlet Monastery", 189)
    eq(#wings, 2, "returns Graveyard and Library wings")
    eq(wings[1].label, "Graveyard")
    eq(#wings[1].bosses, 1)
    eq(wings[2].label, "Library")
    eq(#wings[2].bosses, 2)
    local libTrash = ns.Index.TrashForInstance(idx, "Scarlet Monastery: Library", 189)
    assert(libTrash and #libTrash.items == 1 and libTrash.items[1].itemID == 7727, "AtlasLoot Trash Mobs ExtraList indexed per wing")

    -- Wing resolution from uiMapID, subzone, and mapName
    eq(ns.Index.ResolveWing("Scarlet Monastery", 189, 303, "", "", ""), "Scarlet Monastery: Library")
    eq(ns.Index.ResolveWing("Scarlet Monastery", 189, nil, "Forlorn Cloister", "", ""), "Scarlet Monastery: Graveyard")
    eq(ns.Index.ResolveWing("Scarlet Monastery", 189, nil, "", "Hall of Champions", ""), "Scarlet Monastery: Armory")
    eq(ns.Index.ResolveWing("Scarlet Monastery", 189, nil, "", "", "Scarlet Monastery Cathedral"), "Scarlet Monastery: Cathedral")
    eq(ns.Index.ResolveWing("Dire Maul", 429, 234, "", "", ""), "Dire Maul: East")
    eq(ns.Index.ResolveWing("Blackrock Spire", 229, nil, "The Rookery", "", ""), "Upper Blackrock Spire")
end)

if failed > 0 then
    os.exit(1)
end
print(string.format("OK (%d unit tests passed)", passed))
