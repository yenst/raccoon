local _, ns = ...

-- Flat dark panels, 1px black borders and one accent colour, in the style of
-- EllesmereUI, Marketplace, packRat, planTo60 and Dancouncil. When EllesmereUI
-- is loaded, its accent, font and panel colour are used automatically.
local Theme = {
    bg = { 0.05, 0.07, 0.09, 0.94 },
    bgRaised = { 0.09, 0.11, 0.14, 1 },
    bgHover = { 0.13, 0.16, 0.20, 1 },
    rowHover = { 1, 1, 1, 0.04 },
    border = { 0, 0, 0, 1 },
    hairline = { 1, 1, 1, 0.06 },
    text = { 0.92, 0.93, 0.95, 1 },
    muted = { 0.55, 0.58, 0.63, 1 },
    accent = { 0.36, 0.78, 1.00, 1 },
    rare = { 0.78, 0.85, 0.94, 1 },
    trash = { 0.68, 0.56, 0.34, 1 },
    killed = { 0.88, 0.30, 0.30, 0.90 },
    font = STANDARD_TEXT_FONT,
    ellesmere = false,
}
ns.Theme = Theme

local QUALITY_FALLBACK = {
    [0] = { 0.62, 0.62, 0.62, 1 },
    [1] = { 1.00, 1.00, 1.00, 1 },
    [2] = { 0.12, 1.00, 0.00, 1 },
    [3] = { 0.00, 0.44, 0.87, 1 },
    [4] = { 0.64, 0.21, 0.93, 1 },
    [5] = { 1.00, 0.50, 0.00, 1 },
}

local function readColor(color)
    if type(color) ~= "table" then
        return nil
    end
    local r, g, b = color.r or color[1], color.g or color[2], color.b or color[3]
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return r, g, b
    end
end

function Theme.Load()
    local eui = _G.EllesmereUI
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUI")
    if not (loaded and type(eui) == "table") then
        return
    end
    Theme.ellesmere = true
    local r, g, b = readColor(eui.ELLESMERE_GREEN)
    if r then
        Theme.accent = { r, g, b, 1 }
    end
    r, g, b = readColor(eui.DARK_BG)
    if r then
        Theme.bg = { r, g, b, 0.94 }
    end
    if type(eui.GetFontPath) == "function" then
        local ok, path = pcall(eui.GetFontPath, "Raccoon")
        if ok and type(path) == "string" and path ~= "" then
            Theme.font = path
        end
    end
end

function Theme.Hex(color)
    color = color or Theme.text
    return string.format("|cff%02x%02x%02x",
        math.floor((color[1] or 1) * 255 + 0.5),
        math.floor((color[2] or 1) * 255 + 0.5),
        math.floor((color[3] or 1) * 255 + 0.5))
end

function Theme.QualityColor(quality)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    if c and type(c.r) == "number" then
        return { c.r, c.g, c.b, 1 }
    end
    return QUALITY_FALLBACK[quality or 1] or QUALITY_FALLBACK[1]
end
