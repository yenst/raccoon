local _, ns = ...

-- Flat-dark Settings window (/rac settings) and Blizzard Options -> AddOns ->
-- Raccoon integration for max height, width, and behavior toggles.
local Theme, W = ns.Theme, ns.W

local Settings = {}
ns.Settings = Settings

local PANEL_WIDTH = 340
local PANEL_HEIGHT = 318
local PAD = 16

local win
local controls = {}
local categoryID = nil

local function makeCheckbox(parent, label, getVal, onToggle)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(24)
    row:RegisterForClicks("LeftButtonUp")

    local box = W.Panel(row, Theme.bgRaised, Theme.border)
    box:SetSize(16, 16)
    box:SetPoint("LEFT", row, "LEFT", 0, 0)

    local fill = box:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    fill:SetColorTexture(unpack(Theme.accent))

    local text = W.Text(row, 12, Theme.text, "LEFT")
    text:SetPoint("LEFT", box, "RIGHT", 8, 0)
    text:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    text:SetText(label)

    local function sync()
        local on = getVal() == true
        if on then
            fill:Show()
            box:SetBackdropBorderColor(unpack(Theme.accent))
        else
            fill:Hide()
            box:SetBackdropBorderColor(unpack(Theme.border))
        end
    end

    row:SetScript("OnEnter", function() box:SetBackdropBorderColor(unpack(Theme.accent)) end)
    row:SetScript("OnLeave", sync)
    row:SetScript("OnClick", function()
        onToggle(not (getVal() == true))
        Settings.Refresh()
    end)

    controls[#controls + 1] = sync
    sync()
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

    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetHeight(12)
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -20)
    slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -20)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    W.Skin(slider, Theme.bgRaised, Theme.border)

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
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, 24)
    btn:RegisterForClicks("LeftButtonUp")
    W.Skin(btn, Theme.bgRaised, Theme.border)
    local text = W.Text(btn, 12, Theme.text, "CENTER")
    text:SetPoint("CENTER", btn, "CENTER", 0, 0)
    text:SetText(label)
    btn:SetScript("OnEnter", function()
        btn:SetBackdropBorderColor(unpack(Theme.accent))
        text:SetTextColor(unpack(Theme.accent))
    end)
    btn:SetScript("OnLeave", function()
        btn:SetBackdropBorderColor(unpack(Theme.border))
        text:SetTextColor(unpack(Theme.text))
    end)
    btn:SetScript("OnClick", onClick)
    return btn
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
    win = CreateFrame("Frame", "RaccoonSettingsFrame", UIParent, "BackdropTemplate")
    win:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    W.Skin(win, Theme.bg, Theme.border)

    local accent = win:CreateTexture(nil, "OVERLAY")
    accent:SetHeight(2)
    accent:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, -1)
    accent:SetColorTexture(unpack(Theme.accent))

    local title = W.Text(win, 13, Theme.text, "LEFT")
    title:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -11)
    title:SetText(ns.TITLE .. " Settings")

    local close = CreateFrame("Button", nil, win)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -8, -8)
    close:RegisterForClicks("LeftButtonUp")
    local closeTxt = W.Text(close, 12, Theme.muted, "CENTER")
    closeTxt:SetPoint("CENTER", close, "CENTER", 0, 0)
    closeTxt:SetText("x")
    close:SetScript("OnEnter", function() closeTxt:SetTextColor(unpack(Theme.accent)) end)
    close:SetScript("OnLeave", function() closeTxt:SetTextColor(unpack(Theme.muted)) end)
    close:SetScript("OnClick", function() win:Hide() end)

    local divider = W.Line(win, Theme.border)
    divider:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -34)
    divider:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, -34)

    populateBody(win, 46, PANEL_WIDTH - PAD * 2)
    win:Hide()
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
    sub:SetText("Adjust max height, width, and behavior. Position & size are also adjustable in EllesmereUI Unlock Mode.")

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
