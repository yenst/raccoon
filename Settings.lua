local _, ns = ...

-- Flat-dark Settings window (/rac settings) and Blizzard Options -> AddOns ->
-- Raccoon integration for max height, width, and behavior toggles.
local Theme, W = ns.Theme, ns.W

local Settings = {}
ns.Settings = Settings

local PANEL_WIDTH = 340
local PANEL_HEIGHT = 312
local PAD = 16

local win
local controls = {}
local categoryID = nil

local function makeCheckbox(parent, label, getVal, onToggle)
    local row = W.Toggle(parent, label, getVal, function(v)
        onToggle(v)
        Settings.Refresh()
    end)
    controls[#controls + 1] = function() row:Update() end
    return row
end

local function makeSlider(parent, label, minVal, maxVal, step, getVal, onChange)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(42)

    local title = W.Text(holder, 12, Theme.text, "LEFT")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(label)

    local valText = W.Text(holder, 11, Theme.muted, "RIGHT")
    valText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)

    local slider = CreateFrame("Slider", nil, holder)
    slider:SetHeight(10)
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -21)
    slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -21)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end

    local trackBg = slider:CreateTexture(nil, "BACKGROUND")
    trackBg:SetAllPoints()
    trackBg:SetColorTexture(unpack(Theme.input))
    W.Border(slider, Theme.borderControl, "BORDER")

    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(10, 14)
    thumb:SetColorTexture(unpack(Theme.accent))
    slider:SetThumbTexture(thumb)

    local syncing = false
    local function sync()
        syncing = true
        local v = getVal()
        slider:SetValue(v)
        valText:SetText(tostring(v) .. " px")
        thumb:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 1)
        syncing = false
    end

    slider:SetScript("OnValueChanged", function(_, raw)
        if syncing then
            return
        end
        local snapped = math.floor(raw / step + 0.5) * step
        snapped = math.max(minVal, math.min(maxVal, snapped))
        valText:SetText(tostring(snapped) .. " px")
        onChange(snapped)
    end)

    controls[#controls + 1] = sync
    sync()
    return holder
end

local function makeButton(parent, label, width, onClick)
    return W.Button(parent, label, width, 24, onClick)
end

local function notifyChange()
    if type(ns.OnSettingsChanged) == "function" then
        ns.OnSettingsChanged()
    end
end

local function populateBody(parent, topOffset, contentWidth)
    local minW, maxW, minH, maxH = ns.Card.SizeRange()
    local y = topOffset

    local heightSlider = makeSlider(parent, "Max Height", minH, maxH, 10,
        function() return ns.Card.GetMaxHeight() end,
        function(v) ns.Card.SetMaxHeight(v) end)
    heightSlider:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, -y)
    heightSlider:SetWidth(contentWidth)
    y = y + 48

    local widthSlider = makeSlider(parent, "Card Width", minW, maxW, 8,
        function() return ns.Card.GetWidth() end,
        function(v) ns.Card.SetWidth(v) end)
    widthSlider:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, -y)
    widthSlider:SetWidth(contentWidth)
    y = y + 52

    local toggles = {
        { "Enable Raccoon", function() return ns.db and ns.db.enabled end, function(v) ns.db.enabled = v; notifyChange() end },
        { "Minimized bar", function() return ns.db and ns.db.minimized end, function(v) ns.Card.SetMinimized(v) end },
        { "Show shared dungeon drops", function() return ns.db and ns.db.includeShared end, function(v) ns.db.includeShared = v; notifyChange() end },
        { "Hide in combat", function() return ns.db and ns.db.hideInCombat end, function(v) ns.db.hideInCombat = v; notifyChange() end },
        { "Lock dragging", function() return ns.db and ns.db.locked end, function(v) ns.db.locked = v end },
    }
    for _, spec in ipairs(toggles) do
        local cb = makeCheckbox(parent, spec[1], spec[2], spec[3])
        cb:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, -y)
        cb:SetWidth(contentWidth)
        y = y + 26
    end

    y = y + 8
    local previewBtn = makeButton(parent, "Preview", 92, function()
        if SlashCmdList and SlashCmdList.RACCOON then
            SlashCmdList.RACCOON("test")
        end
    end)
    previewBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, -y)

    local resetBtn = makeButton(parent, "Reset Layout", 104, function()
        ns.Card.ResetLayout()
        ns.Print("position and size reset")
    end)
    resetBtn:SetPoint("LEFT", previewBtn, "RIGHT", 8, 0)
end

local function buildWindow()
    if win then
        return win
    end
    win = W.Window("RaccoonSettingsFrame", PANEL_WIDTH, PANEL_HEIGHT, "Settings")
    populateBody(win, W.TITLE_BAR_HEIGHT + 16, PANEL_WIDTH - PAD * 2)
    return win
end

local function registerBlizzardOptions()
    local panel = CreateFrame("Frame")
    panel.name = ns.TITLE

    local heading = W.Text(panel, 16, Theme.text, "LEFT")
    heading:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -16)
    heading:SetText(ns.TITLE)

    local sub = W.Text(panel, 11, Theme.muted, "LEFT")
    sub:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)
    if ns.Card.HasDaylightMover() then
        sub:SetText("Move or scale the card with /dui unlock. Adjust width and max height here.")
    elseif Theme.ellesmere then
        sub:SetText("Adjust width and max height here or use EllesmereUI Unlock Mode.")
    else
        sub:SetText("Drag the card to move it. Hold right-click and drag to resize it.")
    end

    populateBody(panel, 64, 320)

    if _G.Settings and type(_G.Settings.RegisterCanvasLayoutCategory) == "function" then
        local ok, cat = pcall(_G.Settings.RegisterCanvasLayoutCategory, panel, ns.TITLE)
        if ok and cat then
            pcall(_G.Settings.RegisterAddOnCategory, cat)
            categoryID = cat.GetID and cat:GetID() or nil
        end
    elseif type(_G.InterfaceOptions_AddCategory) == "function" then
        pcall(_G.InterfaceOptions_AddCategory, panel)
    end
end

function Settings.Init()
    registerBlizzardOptions()
end

function Settings.Refresh()
    for i = 1, #controls do
        controls[i]()
    end
end

function Settings.Open()
    buildWindow()
    Settings.Refresh()
    win:Show()
end

function Settings.Toggle()
    buildWindow()
    if win:IsShown() then
        win:Hide()
    else
        Settings.Refresh()
        win:Show()
    end
end

function Settings.CategoryID()
    return categoryID
end

Theme.OnChange(function()
    Settings.Refresh()
end)
