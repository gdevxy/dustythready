-- DustyThready: Thread Radar UI. A cloth icon next to the name on enemy
-- nameplates (bright when your Tailoring path needs that cloth, dim gold when
-- you have enough but it sells), and one line on the unit tooltip.
-- The logic is in Radar.lua (ns.Radar); this file only draws.
local _, ns = ...
local L = ns.L
local Radar = ns.Radar

local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

-- clothID -> icon file (fetched once).
local iconCache = {}
local function clothIcon(id)
    local icon = iconCache[id]
    if icon then return icon end
    if C_Item and C_Item.GetItemIconByID then
        local ok, v = pcall(C_Item.GetItemIconByID, id)
        v = ok and ns.clean(v) or nil
        if v then icon = v end
    end
    if icon then iconCache[id] = icon end
    return icon or QUESTION
end

-- What the Radar says about a unit's mob, or nil.
local function infoForGuid(guid)
    if not Radar then return nil end
    local npcID = Radar.NpcID(guid)
    if not npcID then return nil end
    return Radar.ForNpc(npcID)
end

---------------------------------------------------------------------------
-- Nameplates
---------------------------------------------------------------------------
local icons = setmetatable({}, { __mode = "k" })   -- plate -> texture

local function hideIcon(plate)
    local tex = plate and icons[plate]
    if tex then tex:Hide() end
end

local function isForbidden(plate)
    return plate.IsForbidden and plate:IsForbidden()
end

-- Right of the name text when the plate has one, else under the plate.
-- tex.dtOnName: already sits on the name (no more anchoring needed).
local function anchor(tex, plate)
    local uf = plate.UnitFrame
    local name = uf and uf.name
    if name then
        tex:ClearAllPoints()
        tex:SetPoint("LEFT", name, "RIGHT", 2, 0)
        tex.dtOnName = true
    elseif not tex.dtAnchored then
        tex:SetPoint("TOP", plate, "BOTTOM", 0, 0)
    end
    tex.dtAnchored = true
end

-- The texture for a plate, created once and kept with it (plates are recycled).
-- A plate anchored with the fallback moves to the name once the name exists.
local function iconFor(plate)
    local tex = icons[plate]
    if tex then
        if not tex.dtOnName then anchor(tex, plate) end
        return tex
    end
    tex = (plate.UnitFrame or plate):CreateTexture(nil, "OVERLAY")
    tex:SetSize(16, 16)
    anchor(tex, plate)
    tex:Hide()
    icons[plate] = tex
    return tex
end

local function apply(plate, unit)
    if not plate or isForbidden(plate) then return end
    hideIcon(plate)
    local info = unit and infoForGuid(ns.clean(UnitGUID(unit)))
    if not info then return end
    local tex = iconFor(plate)
    tex:SetTexture(clothIcon(info.cloth))
    if info.state == "need" then
        tex:SetDesaturated(false)
        tex:SetVertexColor(1, 1, 1)
        tex:SetAlpha(1)
    else
        tex:SetDesaturated(true)
        tex:SetVertexColor(1, 0.82, 0.4)
        tex:SetAlpha(0.7)
    end
    tex:Show()
end

local function plateFor(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    return C_NamePlate.GetNamePlateForUnit(unit)
end

-- plate -> its unit token, from NAME_PLATE_UNIT_ADDED: last resort only.
-- Forever's plates leave namePlateUnitToken nil; UnitFrame.unit is kept right
-- by the game, while our own map can go stale when plates are recycled.
local units = setmetatable({}, { __mode = "k" })

local function unitOf(plate)
    return (plate.UnitFrame and plate.UnitFrame.unit) or plate.namePlateUnitToken or units[plate]
end

local function applyUnit(unit)
    local plate = plateFor(unit)
    if plate then units[plate] = unit end
    apply(plate, unit)
end

ns:On("NAME_PLATE_UNIT_ADDED", function(unit)
    pcall(applyUnit, unit)
end)

ns:On("NAME_PLATE_UNIT_REMOVED", function(unit)
    pcall(function()
        local plate = plateFor(unit)
        if plate then units[plate] = nil end
        if plate and not isForbidden(plate) then hideIcon(plate) end
    end)
end)

-- Debug: /run DustyThready.RadarDebug() prints, per plate, what the radar
-- decided and whether its icon is really drawn (and on which frame).
function ns.RadarDebug()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        local u = unitOf(plate)
        local okG, g = pcall(UnitGUID, u)
        local info = okG and infoForGuid(ns.clean(g))
        local tex = icons[plate]
        local uf = plate.UnitFrame
        local okN, nm = pcall(UnitName, u)
        nm = okN and ns.clean(nm) or "?"
        print(u, "(map", tostring(units[plate]), "token", tostring(plate.namePlateUnitToken),
            "uf", tostring(uf and uf.unit) .. ")", tostring(nm), info and info.state or "no info",
            "tex", tex and "yes" or "no",
            "shown", tex and tex:IsShown() and "y" or "n",
            "visible", tex and tex:IsVisible() and "y" or "n",
            "onUF", tex and uf and tex:GetParent() == uf and "y" or "n",
            "ufVisible", uf and uf:IsVisible() and "y" or "n",
            "onName", tex and tex.dtOnName and "y" or "n")
    end
end

-- Bags, money, setting or a learned mob changed: redo every visible plate.
ns:On("DT_RADAR", function()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return end
    for _, plate in ipairs(plates) do
        pcall(apply, plate, unitOf(plate))
    end
end)

---------------------------------------------------------------------------
-- Unit tooltip: one line
---------------------------------------------------------------------------
-- The step's crafted item like a chat link: icon + [Name] in its quality colour.
-- Falls back to the recipe name when the item isn't cached yet.
local function stepText(info)
    local id = info.stepItem
    local item = id and ns.ItemInfo(id)
    if not item then return info.step end
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality or 1]
    local text = "[" .. item.name .. "]"
    -- Reopen the line's gold after the link: |r would end it for the rest
    -- of the sentence (German and French go on after the item).
    if color and color.hex then text = color.hex .. text .. "|r|cff" .. (ns.HEX.gold or "ffffff") end
    if item.icon then text = "|T" .. tostring(item.icon) .. ":14|t " .. text end
    return text
end

local function radarLine(info)
    local name = ns.ItemName(info.cloth)
    local text, color
    if info.state == "need" then
        color = "gold"
        if info.alt and info.pct then
            text = L["%s %d%% - %d more if you make %s"]:format(name, math.floor(info.pct + 0.5),
                info.need, stepText(info))
        elseif info.alt then
            text = L["%s (seen) - %d more if you make %s"]:format(name, info.need, stepText(info))
        elseif info.pct then
            text = L["%s %d%% - your path needs %d more"]:format(name, math.floor(info.pct + 0.5), info.need)
        else
            text = L["%s (seen) - your path needs %d more"]:format(name, info.need)
        end
    else
        color = "muted"
        if info.pct then
            text = L["%s %d%% - sells, you have enough"]:format(name, math.floor(info.pct + 0.5))
        else
            text = L["%s (seen) - sells, you have enough"]:format(name)
        end
    end
    return "|T" .. tostring(clothIcon(info.cloth)) .. ":14|t " .. ns.Color(color, text)
end

local function addRadarLine(tooltip, data)
    local guid = data and ns.clean(data.guid)
    if guid == nil and tooltip.GetUnit then
        local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
        unit = ok and ns.clean(unit) or nil
        if unit then
            local okG, g = pcall(UnitGUID, unit)
            if okG then guid = g end
        end
    end
    local info = infoForGuid(guid)
    if not info then return end
    local key = info.cloth .. ":" .. info.state
    if tooltip.dtRadarDone == key then return end
    tooltip.dtRadarDone = key
    tooltip:AddLine(radarLine(info))
end

local function onUnit(tooltip, data)
    if tooltip ~= GameTooltip then return end
    pcall(addRadarLine, tooltip, data)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, onUnit)
else
    pcall(function()
        GameTooltip:HookScript("OnTooltipSetUnit", function(self) onUnit(self) end)
    end)
end

GameTooltip:HookScript("OnTooltipCleared", function(self) self.dtRadarDone = nil end)
