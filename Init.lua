local ADDON, ns = ...

-- Shared namespace, secret-value guards, GUID/name normalization, and compact
-- item slot/drop-rate formatters. Kept free of WoW UI calls for pure Lua tests.
ns.name = ADDON
ns.TITLE = "Raccoon"
ns.VERSION = "0.1.1"
ns.ICON = "Interface\\AddOns\\Raccoon\\Media\\icon"
ns.LOGO = "Interface\\AddOns\\Raccoon\\Media\\logo"

local EQUIP_LABELS = {
    INVTYPE_HEAD = "Head",
    INVTYPE_NECK = "Neck",
    INVTYPE_SHOULDER = "Shoulder",
    INVTYPE_BODY = "Shirt",
    INVTYPE_CHEST = "Chest",
    INVTYPE_ROBE = "Chest",
    INVTYPE_WAIST = "Waist",
    INVTYPE_LEGS = "Legs",
    INVTYPE_FEET = "Feet",
    INVTYPE_WRIST = "Wrist",
    INVTYPE_HAND = "Hands",
    INVTYPE_FINGER = "Finger",
    INVTYPE_TRINKET = "Trinket",
    INVTYPE_CLOAK = "Back",
    INVTYPE_WEAPON = "1H",
    INVTYPE_SHIELD = "Shield",
    INVTYPE_2HWEAPON = "2H",
    INVTYPE_WEAPONMAINHAND = "MH",
    INVTYPE_WEAPONOFFHAND = "OH",
    INVTYPE_HOLDABLE = "Off-Hand",
    INVTYPE_RANGED = "Ranged",
    INVTYPE_RANGEDRIGHT = "Ranged",
    INVTYPE_THROWN = "Thrown",
    INVTYPE_RELIC = "Relic",
    INVTYPE_BAG = "Bag",
    INVTYPE_TABARD = "Tabard",
    INVTYPE_QUIVER = "Quiver",
    INVTYPE_AMMO = "Ammo",
}

local ARMOR_SLOTS = {
    INVTYPE_HEAD = true,
    INVTYPE_SHOULDER = true,
    INVTYPE_CHEST = true,
    INVTYPE_ROBE = true,
    INVTYPE_WAIST = true,
    INVTYPE_LEGS = true,
    INVTYPE_FEET = true,
    INVTYPE_WRIST = true,
    INVTYPE_HAND = true,
}

local WEAPON_SLOTS = {
    INVTYPE_WEAPON = true,
    INVTYPE_2HWEAPON = true,
    INVTYPE_WEAPONMAINHAND = true,
    INVTYPE_WEAPONOFFHAND = true,
    INVTYPE_RANGED = true,
    INVTYPE_RANGEDRIGHT = true,
}

local SHORT_SUBTYPE = {
    ["One-Handed Swords"] = "Sword",
    ["Two-Handed Swords"] = "Sword",
    ["One-Handed Axes"] = "Axe",
    ["Two-Handed Axes"] = "Axe",
    ["One-Handed Maces"] = "Mace",
    ["Two-Handed Maces"] = "Mace",
    ["Daggers"] = "Dagger",
    ["Fist Weapons"] = "Fist",
    ["Staves"] = "Staff",
    ["Polearms"] = "Polearm",
    ["Bows"] = "Bow",
    ["Crossbows"] = "Crossbow",
    ["Guns"] = "Gun",
    ["Wands"] = "Wand",
    ["Shields"] = "Shield",
    ["Miscellaneous"] = "",
}

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        local hex = ns.Theme and ns.Theme.Hex and ns.Theme.Hex(ns.Theme.accent) or "|cff5cc8ff"
        DEFAULT_CHAT_FRAME:AddMessage("|T" .. ns.ICON .. ":14:14|t " .. hex .. ns.TITLE .. "|r " .. tostring(msg))
    end
end

-- Guards against WoW Forever / 12.0 secret values before any Lua inspection.
function ns.IsSecret(value)
    if type(_G.issecretvalue) ~= "function" then
        return false
    end
    local ok, secret = pcall(_G.issecretvalue, value)
    return ok and secret == true
end

function ns.SafeString(value)
    if ns.IsSecret(value) or type(value) ~= "string" then
        return nil
    end
    return value
end

-- Extracts the numeric creature NPC ID from a WoW GUID like
-- "Creature-0-1234-389-5678-11520-0000123456". Returns nil for players/secrets.
function ns.ParseNpcID(guid)
    local raw = ns.SafeString(guid)
    if not raw then
        return nil
    end
    local unitType, _, _, _, _, npcID = raw:match("^([^%-]+)%-([^%-]+)%-([^%-]+)%-([^%-]+)%-([^%-]+)%-(%d+)")
    if unitType ~= "Creature" and unitType ~= "Vehicle" then
        return nil
    end
    return tonumber(npcID)
end

-- Strips WoW color codes, texture/atlas escapes, and leading/trailing spaces.
function ns.CleanText(text)
    if type(text) ~= "string" then
        return ""
    end
    local clean = text
    clean = clean:gsub("|c%x%x%x%x%x%x%x%x", "")
    clean = clean:gsub("|r", "")
    clean = clean:gsub("|T.-|t", "")
    clean = clean:gsub("|A.-|a", "")
    clean = clean:gsub("%s+", " ")
    return clean:match("^%s*(.-)%s*$") or ""
end

-- Normalizes boss and instance names for reliable fallback matching across
-- curly apostrophes, color tags, and minor punctuation differences.
function ns.NormalizeName(text)
    local clean = ns.CleanText(text)
    if clean == "" then
        return ""
    end
    clean = clean:gsub("\226\128\153", "'")
    clean = clean:gsub("\226\128\152", "'")
    clean = clean:gsub("`", "'")
    return clean:lower()
end

-- Formats a percentage (e.g. 56.07 -> "56%", 4.33 -> "4.3%", 0.9 -> "0.9%").
function ns.FormatDropRate(rate)
    if type(rate) ~= "number" or rate <= 0 then
        return ""
    end
    if rate >= 10 then
        return string.format("%.0f%%", rate)
    end
    return string.format("%.1f%%", rate)
end

-- Produces a compact right-column label from GetItemInfo fields, e.g.
-- "Chest · Cloth", "1H Sword", "Neck", "Recipe".
function ns.FormatSlotType(equipLoc, itemType, itemSubType)
    local slot = equipLoc and EQUIP_LABELS[equipLoc]
    if slot then
        if ARMOR_SLOTS[equipLoc] and type(itemSubType) == "string" and itemSubType ~= "" and itemSubType ~= "Miscellaneous" then
            return slot .. " · " .. itemSubType
        end
        if WEAPON_SLOTS[equipLoc] and type(itemSubType) == "string" and itemSubType ~= "" then
            local sub = SHORT_SUBTYPE[itemSubType]
            if sub == nil then
                sub = itemSubType
            end
            if sub ~= "" then
                return slot .. " " .. sub
            end
        end
        return slot
    end
    if type(itemSubType) == "string" and itemSubType ~= "" and itemSubType ~= "Miscellaneous" and itemSubType ~= "Other" then
        return itemSubType
    end
    if type(itemType) == "string" and itemType ~= "" then
        return itemType
    end
    return ""
end

-- Compact formatting for pre-baked FDJ slot strings like "Chest, Cloth" -> "Chest · Cloth".
function ns.CompactSlotHint(hint)
    if type(hint) ~= "string" or hint == "" then
        return ""
    end
    local compact = hint:gsub(",%s*", " · ")
    compact = compact:gsub("^One%-Hand · ", "1H ")
    compact = compact:gsub("^Two%-Hand · ", "2H ")
    compact = compact:gsub("^Main Hand · ", "MH ")
    compact = compact:gsub("^Off Hand · ", "OH ")
    return compact
end
