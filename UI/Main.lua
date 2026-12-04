-- DustyThready: the main window (header, tab bar, content, footer).
local _, ns = ...
local L = ns.L
local UI, C = ns.UI, ns.C

ns.Tabs = {}      -- key -> { label, icon, build(content), refresh(content, snap), visible(snap)? }
                  -- visible: optional; the tab is only in the bar while it returns true
ns.TabOrder = {}

function ns.RegisterTab(key, def)
    ns.Tabs[key] = def
    table.insert(ns.TabOrder, key)
end

local W, H = 700, 520
local Main = {}
ns.Main = Main

local function savePosition(f)
    local point, _, rel, x, y = f:GetPoint()
    ns.db.window = { point, rel, x, y }
end

function Main:ResetPosition()
    if not self.frame then return end
    self.frame:ClearAllPoints()
    self.frame:SetPoint("CENTER")
end

local function greeting(snap)
    local hour = tonumber(date("%H")) or 12
    local hello = hour < 12 and L["Good morning"] or (hour < 18 and L["Good afternoon"] or L["Good evening"])
    local name = UnitName("player") or L["friend"]
    return L["%s, %s  ·  level %d  ·  %s"]:format(hello, name, snap.level, ns.Money(snap.money, true))
end

function Main:Build()
    local f = CreateFrame("Frame", "DustyThreadyFrame", UIParent, "BackdropTemplate")
    self.frame = f
    f:SetSize(W, H)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    UI.Backdrop(f, C.bg, C.edge, 0.97)
    if ns.db.window then
        local p = ns.db.window
        f:SetPoint(p[1], UIParent, p[2] or p[1], p[3], p[4])
    else
        f:SetPoint("CENTER")
    end
    tinsert(UISpecialFrames, "DustyThreadyFrame")
    f:Hide()

    -- Header (drag handle)
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(58)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f:StartMoving() end)
    header:SetScript("OnDragStop", function() f:StopMovingOrSizing() savePosition(f) end)
    local hbg = header:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetTexture("Interface\\Buttons\\WHITE8x8")
    hbg:SetGradient("HORIZONTAL", CreateColor(0.22, 0.13, 0.36, 1), CreateColor(0.10, 0.08, 0.15, 1))

    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetSize(44, 44)
    logo:SetPoint("LEFT", 10, 0)
    logo:SetTexture(ns.ICON)
    pcall(logo.SetMask, logo, "Interface\\CharacterFrame\\TempPortraitAlphaMask")
    local ring = header:CreateTexture(nil, "OVERLAY")
    ring:SetSize(50, 50)
    ring:SetPoint("CENTER", logo)
    ring:SetAtlas("auctionhouse-itemicon-border-artifact", false)
    if not ring:GetAtlas() then ring:Hide() end

    local title = UI.Text(header, 20, C.text)
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -3)
    title:SetText(ns.Color("violet", "Dusty") .. ns.Color("gold", "Thready"))
    self.subtitle = UI.Text(header, 11, C.muted)
    self.subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)

    local close = CreateFrame("Button", nil, header, "UIPanelCloseButtonNoScripts")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() f:Hide() end)

    -- Small icon buttons: tooltip carries the label.
    local function iconButton(normal, pushed, tip, onClick)
        local b = CreateFrame("Button", nil, header)
        b:SetSize(20, 20)
        b:SetNormalTexture(normal)
        if pushed then b:SetPushedTexture(pushed) end
        b:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
        b.tip = tip
        b:SetScript("OnClick", onClick)
        b:SetScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_TOP")
            GameTooltip:AddLine(s.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    local gear = iconButton("Interface\\Buttons\\UI-OptionsButton", nil, L["Settings"],
        function() self:ToggleSettings() end)
    gear:SetPoint("RIGHT", close, "LEFT", -4, 0)
    local compact = iconButton("Interface\\Buttons\\UI-Panel-SmallerButton-Up",
        "Interface\\Buttons\\UI-Panel-SmallerButton-Down", L["Compact view: just your next crafts"],
        function() self:EnterCompact() end)
    compact:SetPoint("RIGHT", gear, "LEFT", -4, 0)

    -- Tab bar
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 10, -8)
    bar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -10, -8)
    bar:SetHeight(28)
    self.tabBar = bar
    self.tabButtons = {}
    for _, key in ipairs(ns.TabOrder) do
        local def = ns.Tabs[key]
        local b = CreateFrame("Button", nil, bar)
        b:SetHeight(28)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 8, 0)
        b.icon:SetTexture(def.icon)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.text = UI.Text(b, 13, C.muted)
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
        b.text:SetText(L[def.label])
        b:SetWidth(b.text:GetStringWidth() + 40)
        b.line = b:CreateTexture(nil, "OVERLAY")
        b.line:SetTexture("Interface\\Buttons\\WHITE8x8")
        b.line:SetHeight(2)
        b.line:SetPoint("BOTTOMLEFT", 4, 0)
        b.line:SetPoint("BOTTOMRIGHT", -4, 0)
        b.line:SetVertexColor(C.violet[1], C.violet[2], C.violet[3])
        b.badge = UI.Pill(b, C.warn)
        b.badge:SetPoint("TOPRIGHT", 4, 4)
        b.badge:Hide()
        b:SetScript("OnClick", function() self:Select(key) PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB or 841) end)
        b:SetScript("OnEnter", function(s) if self.current ~= key then s.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end end)
        b:SetScript("OnLeave", function(s) if self.current ~= key then s.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end end)
        self.tabButtons[key] = b
    end
    self:LayoutTabs(ns.Snapshot())
    local sep = UI.Divider(f)
    sep:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", -10, 0)
    sep:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 10, 0)

    -- Content area
    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -10)
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 30)
    self.content = content
    self.pages = {}

    -- Footer
    self.footer = UI.Text(f, 10, C.muted)
    self.footer:SetPoint("BOTTOMLEFT", 12, 10)
    self.footer:SetPoint("BOTTOMRIGHT", -12, 10)
    self.footer:SetWordWrap(false)

    f:SetScript("OnShow", function()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_SPELLBOOK_OPEN or 829)
        self:Refresh()
    end)
    f:SetScript("OnHide", function()
        if self.settings then self.settings:Hide() end
        if ns.DEOverlay then ns.DEOverlay:Detach() end
    end)

    self:BuildSettings()
end

function Main:Page(key)
    local page = self.pages[key]
    if not page then
        page = CreateFrame("Frame", nil, self.content)
        page:SetAllPoints()
        page:Hide()
        ns.Tabs[key].build(page)
        self.pages[key] = page
    end
    return page
end

-- Tabs with a visible(snap) function only show while it returns true.
function Main:IsTabVisible(key, snap)
    local def = ns.Tabs[key]
    if not def then return false end
    if not def.visible then return true end
    local ok, v = pcall(def.visible, snap or ns.Snapshot())
    return ok and v and true or false
end

-- Places the visible tab buttons left to right.
function Main:LayoutTabs(snap)
    if not self.tabButtons then return end
    local x = 0
    for _, key in ipairs(ns.TabOrder) do
        local b = self.tabButtons[key]
        if b then
            if self:IsTabVisible(key, snap) then
                b:ClearAllPoints()
                b:SetPoint("LEFT", x, 0)
                b:Show()
                x = x + b:GetWidth() + 4
            else
                b:Hide()
            end
        end
    end
end

function Main:Select(key)
    if not ns.Tabs[key] or not self:IsTabVisible(key) then key = "today" end
    self.current = key
    ns.db.tab = key
    for k, b in pairs(self.tabButtons) do
        local on = k == key
        b.line:SetShown(on)
        local c = on and C.text or C.muted
        b.text:SetTextColor(c[1], c[2], c[3])
        b.icon:SetDesaturated(not on)
        b.icon:SetAlpha(on and 1 or 0.7)
    end
    for k, p in pairs(self.pages) do p:SetShown(k == key) end
    self:Page(key):Show()
    self:Refresh()
end

function Main:Refresh()
    if not (self.frame and self.frame:IsShown()) then return end
    local snap = ns.Snapshot()
    self.subtitle:SetText(greeting(snap))
    self:LayoutTabs(snap)
    if self.current and not self:IsTabVisible(self.current, snap) then
        self:Select("today") -- refreshes again
        return
    end
    local page = self:Page(self.current or "today")
    local def = ns.Tabs[self.current or "today"]
    if def.refresh then def.refresh(page, snap) end

    -- Badge on the Disenchant tab: how many items are waiting, coloured by what's waiting
    -- (violet: Enchanting needs the dust; green: worth disenchanting for gold; else quiet).
    local deBtn = self.tabButtons.disenchant
    if deBtn then
        local n = #ns.ScanBags()
        if n > 0 then
            local progress, gold = false, false
            local list = ns.DEQueue and ns.DEQueue() or ns.ScanBags()
            for _, e in ipairs(list) do
                local b = e.value and e.value.best
                if b == "progress" then progress = true elseif b == "gold" then gold = true end
            end
            local col = progress and C.violet or (gold and C.good or C.muted)
            deBtn.badge:SetLabel(tostring(n), col)
            deBtn.badge:Show()
            if self.lastDECount and n > self.lastDECount and deBtn.badge.Pop then deBtn.badge:Pop() end
        else
            deBtn.badge:Hide()
        end
        self.lastDECount = n
    end

    -- Prices older than 2 days: say how old, in the warn colour.
    local age, weeks
    if ns.HasAuctionator() then age, weeks = ns.PricesAge() end
    local oldShort
    if age and age > ns.PRICE_OLD_DAYS then
        if weeks then
            oldShort = ns.Color("warn", L["Prices: weeks old"])
        else
            oldShort = ns.Color("warn", L["Prices: %d days old"]:format(age))
        end
    end

    -- Footer: session progress and an old-price warning; else one quiet line about prices.
    local session = ns.Session and ns.Session.FooterText()
    local parts = {}
    if session then table.insert(parts, session) end
    if oldShort then table.insert(parts, oldShort) end
    if #parts == 0 then
        table.insert(parts, ns.HasAuctionator() and L["Prices: Auctionator's last AH scan"]
            or L["Tip: install Auctionator for live AH prices and profit estimates."])
    end
    self.footer:SetText(table.concat(parts, "  ·  "))
end

-- Compact view: hide this window, show the slim one (UI/Compact.lua).
function Main:EnterCompact()
    if not ns.Compact then return end
    ns.db.compact = true
    if self.frame then self.frame:Hide() end
    ns.Compact:Show()
end

function Main:Toggle(tab)
    local compact = ns.Compact
    if compact and compact:IsShown() then
        compact:Hide()
        if not tab then return end
    elseif not tab and ns.db.compact and compact and not (self.frame and self.frame:IsShown()) then
        compact:Show()
        return
    end
    if tab then ns.db.compact = false end -- asking for a tab means the full window
    if not self.frame then self:Build() end
    if self.frame:IsShown() and (not tab or tab == self.current) then
        self.frame:Hide()
        return
    end
    self.frame:Show()
    self:Select(tab or self.current or ns.db.tab or "today")
end

---------------------------------------------------------------------------
-- Settings popover (deliberately tiny)
---------------------------------------------------------------------------
function Main:BuildSettings()
    local s = UI.Panel(self.frame, C.panel, C.violet, 0.98)
    s:SetSize(260, 212)
    s:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -10, -52)
    s:SetFrameLevel(self.frame:GetFrameLevel() + 30)
    s:Hide()
    self.settings = s
    local t = UI.Text(s, 13, C.gold)
    t:SetPoint("TOPLEFT", 12, -10)
    t:SetText(L["Settings"])

    local function check(label, y, get, set)
        local cb = CreateFrame("CheckButton", nil, s, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", 8, y)
        local txt = UI.Text(s, 12, C.text)
        txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        txt:SetText(label)
        cb:SetScript("OnShow", function(self) self:SetChecked(get()) end)
        cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
        return cb
    end
    check(L["Minimap button"], -32, function() return not ns.db.minimap.hide end,
        function(v) ns.db.minimap.hide = not v ns:Fire("DT_MINIMAP") end)
    check(L["Disenchant info in item tooltips"], -58, function() return ns.db.tooltip end,
        function(v) ns.db.tooltip = v end)
    check(L["Cloth farm hints in chat"], -84, function() return ns.db.zoneHints ~= false end,
        function(v) ns.db.zoneHints = v end)
    check(L["Thread Radar (cloth on nameplates)"], -110, function() return ns.db.radar ~= false end,
        function(v) ns.db.radar = v ns:Fire("DT_RADAR") end)
    local reset = UI.Button(s, L["Re-center window"], 120, 20, function() ns.db.window = nil self:ResetPosition() end, "ghost")
    reset:SetPoint("BOTTOMLEFT", 12, 10)
    local h1 = UI.Text(s, 10, C.muted)
    h1:SetPoint("TOPLEFT", 12, -144)
    h1:SetWidth(236)
    h1:SetWordWrap(false)
    h1:SetText(L["/dusty opens this window"])
    local h2 = UI.Text(s, 10, C.muted)
    h2:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -3)
    h2:SetWidth(236)
    h2:SetWordWrap(false)
    h2:SetText(L["Shift-click any icon to link it"])
end

function Main:ToggleSettings()
    self.settings:SetShown(not self.settings:IsShown())
end

ns:On("DT_REFRESH", function() Main:Refresh() end)
