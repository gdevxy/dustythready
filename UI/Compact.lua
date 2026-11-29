-- DustyThready: compact view - a slim window with just the next craft per profession.
-- Same pick / crafts logic as the Today tab. No secure buttons in here.
local _, ns = ...
local L = ns.L
local UI, C = ns.UI, ns.C

local Compact = {}
ns.Compact = Compact

local NAME = "DustyThreadyCompact"
local WIDTH = 340
local ROW_H = 34
local ROWS = {
    { prof = "tailoring",  icon = 136249, color = "gold",   label = "Tailoring" },
    { prof = "enchanting", icon = 136244, color = "violet", label = "Enchanting" },
}

local function savePosition(f)
    local point, _, rel, x, y = f:GetPoint()
    ns.db.compactPos = { point, rel, x, y }
end

local function makeRow(parent, def)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(ROW_H)
    r.def = def
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(22, 22)
    r.icon:SetPoint("TOPLEFT", 0, -2)
    r.icon:SetTexture(def.icon)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.craft = UI.CraftControl(r, false)
    r.craft:SetPoint("TOPRIGHT", 0, -1)
    r.count = UI.Text(r, 12, C.gold, "RIGHT")
    r.count:SetPoint("TOPRIGHT", r.craft, "TOPLEFT", -6, -4)
    r.name = UI.Text(r, 12, C.text)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, -4)
    r.name:SetPoint("RIGHT", r.count, "LEFT", -4, 0)
    r.name:SetWordWrap(false)
    r.note = UI.Text(r, 10, C.muted)
    r.note:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, -4)
    r.note:SetPoint("RIGHT", r, "RIGHT")
    r.note:SetWordWrap(false)
    return r
end

-- Fills a row; returns its height.
local function fillRow(r, snap)
    local prof = r.def.prof
    local p = snap[prof]
    r.name:SetText("")
    r.count:SetText("")
    r.note:SetText("")
    r.craft:Hide()
    local h = ROW_H

    local train = ns.TrainingNeed(prof, snap)
    local choice = ns.ChooseStep(prof, p.skill)
    local pick = choice and choice.step
    if not pick then
        -- At 300 (or nothing left to craft): just the number, quietly.
        r.name:SetText(ns.Color("muted", tostring(p.skill)))
        return h
    end

    local crafts = choice.crafts or ns.RemainingCrafts(pick, p.skill)
    r.name:SetText(ns.RecipeText(pick, choice.color))
    r.count:SetText("×" .. crafts)
    r.craft:Show()
    r.craft:Update(prof, pick, crafts, snap)
    if train and not train.notLearned and train.rank then
        local msg = train.ready and L["Train %s now"]:format(L[train.rank.name])
            or L["Train %s at level %d"]:format(L[train.rank.name], train.levelNeeded or 0)
        r.note:ClearAllPoints()
        r.note:SetPoint("TOPLEFT", r.icon, "BOTTOMLEFT", 0, -2)
        r.note:SetPoint("RIGHT", r, "RIGHT")
        r.note:SetText(msg)
        h = h + 14
    end
    return h
end

function Compact:Build()
    local f = CreateFrame("Frame", NAME, UIParent, "BackdropTemplate")
    self.frame = f
    f:SetWidth(WIDTH)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() f:StartMoving() end)
    f:SetScript("OnDragStop", function() f:StopMovingOrSizing() savePosition(f) end)
    UI.Backdrop(f, C.bg, C.edge, 0.95)
    local p = ns.db.compactPos
    if p then
        f:SetPoint(p[1], UIParent, p[2] or p[1], p[3], p[4])
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
    end
    tinsert(UISpecialFrames, NAME)
    f:Hide()

    f.title = UI.Text(f, 13, C.text)
    f.title:SetPoint("TOPLEFT", 10, -9)
    f.title:SetText(ns.Color("violet", "Dusty") .. ns.Color("gold", "Thready"))

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButtonNoScripts")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -3, -3)
    close:SetScript("OnClick", function() f:Hide() end)

    local expand = UI.Button(f, L["Expand"], 60, 20, function() Compact:Expand() end, "ghost")
    expand:SetPoint("RIGHT", close, "LEFT", -4, 0)
    expand.tip = L["Back to the full window"]

    f.rows = {}
    for i, def in ipairs(ROWS) do f.rows[i] = makeRow(f, def) end
    f.empty = UI.Text(f, 11, C.muted)
    f.empty:SetPoint("TOPLEFT", 12, -34)
    f.empty:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    f.empty:SetText(L["Learn Tailoring or Enchanting to see your next crafts here."])

    f:SetScript("OnShow", function() Compact:Refresh() end)
end

function Compact:Expand()
    ns.db.compact = false
    self:Hide()
    if ns.Main then ns.Main:Toggle() end
end

function Compact:Show()
    if not self.frame then self:Build() end
    ns.db.compact = true
    self.frame:Show()
    self:Refresh()
end

function Compact:Hide()
    if self.frame then self.frame:Hide() end
end

function Compact:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function Compact:Refresh()
    local f = self.frame
    if not (f and f:IsShown()) then return end
    local snap = ns.Snapshot()
    local y = 34
    local any = false
    for _, r in ipairs(f.rows) do
        if snap[r.def.prof] then
            any = true
            r:Show()
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -y)
            r:SetPoint("RIGHT", f, "RIGHT", -12, 0)
            local h = fillRow(r, snap)
            r:SetHeight(h)
            y = y + h + 6
        else
            r:Hide()
        end
    end
    f.empty:SetShown(not any)
    if not any then y = y + 20 end
    f:SetHeight(y + 6)
end

ns:On("DT_REFRESH", function() Compact:Refresh() end)
