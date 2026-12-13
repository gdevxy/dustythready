-- DustyThready: "Endgame" - what now, once Tailoring or Enchanting reaches
-- 250+: Mooncloth cooldowns for all your tailors, the crafts that pay at the
-- top, and the famous patterns / formulas with where they come from.
-- Only shown in the tab bar when one of the two professions is 250 or more.
local _, ns = ...
local L = ns.L
local UI, C = ns.UI, ns.C

local WHITE = "Interface\\Buttons\\WHITE8x8"
local SEP = "  \194\183  "          -- "  .  " (middle dot, Latin-1 U+00B7) between alts / prices

-- Layout (pixels)
local ROW_H, ROW_GAP = 20, 2        -- table rows
local ICON = 16                     -- row / Used by icons
local COL_GAP = 12                  -- between table columns
local PROFIT_W, SKILL_W = 140, 96   -- Crafts columns
local STATUS_W, SRC_W = 96, 70      -- Patterns columns
local LINE_H, LINE_GAP = 20, 4      -- Mooncloth tile lines
local STATE_W = 170                 -- Mooncloth state, right of the title

local function makeCard(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Backdrop(f, C.panel, C.edge, 0.9)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(24, 24)
    f.icon:SetPoint("TOPLEFT", 12, -10)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.title = UI.Text(f, 14, C.gold)
    f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -1)
    f.lead = UI.Text(f, 11, C.muted)
    f.lead:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
    f.body = UI.Text(f, 12, C.text)
    f.body:SetSpacing(4)
    ns.EnableNpcLinks(f)
    return f
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
local CLASS_TEX = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"

local function classIcon(class, size)
    local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if c then
        return ("|T%s:%d:%d:0:0:256:256:%d:%d:%d:%d|t"):format(CLASS_TEX, size, size,
            math.floor(c[1] * 256 + 0.5), math.floor(c[2] * 256 + 0.5), math.floor(c[3] * 256 + 0.5), math.floor(c[4] * 256 + 0.5))
    end
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local letter = class:sub(1, 1)
    return (cc and cc.colorStr) and ("|c" .. cc.colorStr .. letter .. "|r") or letter
end

local function className(class)
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
    return (cc and cc.colorStr) and ("|c" .. cc.colorStr .. name .. "|r") or name
end

local function muted(tip, text)
    tip:AddLine(text, C.muted[1], C.muted[2], C.muted[3], true)
end

local function hasCoords(npc)
    return npc and ns.NPC_COORDS and ns.NPC_COORDS[npc] and true or false
end

-- The enchant tooltip used across this tab: the spell, who wants it, where the
-- formula comes from. anchor defaults to the cursor.
function ns.ShowEnchantTooltip(owner, spell, anchor)
    if not spell then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_CURSOR")
    local f = ns.BEST_FORMULAS and ns.BEST_FORMULAS[spell] or {}
    if not pcall(GameTooltip.SetSpellByID, GameTooltip, spell) then
        GameTooltip:AddLine(ns.SpellName(spell, f.name), 1, 1, 1)
    end
    local who = ns.BestClassesFor(spell)
    if #who > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Best for:"], C.gold[1], C.gold[2], C.gold[3])
    end
    for _, w in ipairs(who) do
        local specs = {}
        for i, s in ipairs(w.specs) do specs[i] = L[s] end
        GameTooltip:AddLine(classIcon(w.class, 14) .. " " .. className(w.class) .. ns.Color("muted", ": " .. table.concat(specs, ", ")))
    end
    if f.src then
        GameTooltip:AddLine(" ")
        local where = f.where and L[f.where] or ""
        if f.npc then where = where ~= "" and (f.npc .. ", " .. where) or f.npc end
        GameTooltip:AddLine(ns.Color("gold", L[f.src] .. ":") .. " " .. where, 1, 1, 1, true)
        if f.rep then
            local _, name, need, have = ns.RepCheck(f.rep)
            GameTooltip:AddLine(L["Needs %s %s: you're %s."]:format(name, need, have), C.text[1], C.text[2], C.text[3], true)
        end
        if f.skill then muted(GameTooltip, L["skill %d"]:format(f.skill)) end
    end
    if hasCoords(f.npc) then muted(GameTooltip, L["Click to show on your map."]) end
    muted(GameTooltip, L["Shift-click: link the recipe."])
    GameTooltip:Show()
end

-- Item buttons (icons, table rows): self.item = item ID; self.tipExtra(tip, self)
-- adds lines under the item; self.npc = NPC pinned on a plain click.
local function itemEnter(self)
    if self.hl then self.hl:Show() end
    if not self.item then return end
    GameTooltip:SetOwner(self, self.tipAnchor or "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, self.item) then
        GameTooltip:AddLine(ns.ItemName(self.item), 1, 1, 1)
    end
    if self.tipExtra then self.tipExtra(GameTooltip, self) end
    if hasCoords(self.npc) then muted(GameTooltip, L["Click to show on your map."]) end
    muted(GameTooltip, L["Shift-click: link the item."])
    GameTooltip:Show()
end

local function itemLeave(self)
    if self.hl then self.hl:Hide() end
    GameTooltip:Hide()
end

local function itemClick(self)
    if not self.item then return end
    if IsShiftKeyDown() then
        local info = ns.ItemInfo(self.item)
        ns.InsertLink(info and info.link)
        return
    end
    if hasCoords(self.npc) then ns.ShowNpcOnMap(self.npc) end
end

local function setItemScripts(b)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", itemEnter)
    b:SetScript("OnLeave", itemLeave)
    b:SetScript("OnClick", itemClick)
end

-- "Vendor: Qia, Everlook, Winterspring" for a pattern row (p.src, p.npc, p.where).
local function sourceLine(tip, p)
    if not p.src then return end
    local where = p.where and L[p.where] or ""
    if p.npc then where = where ~= "" and (p.npc .. ", " .. where) or p.npc end
    tip:AddLine(" ")
    tip:AddLine(ns.Color("gold", L[p.src] .. ":") .. " " .. where, 1, 1, 1, true)
end

---------------------------------------------------------------------------
-- Frames (plain Frames / Buttons, pooled in each card's container)
---------------------------------------------------------------------------
local function makeIcon(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    setItemScripts(b)
    return b
end

-- Table row: icon + name | colA (right-aligned) | colB (right-aligned).
local function makeRow(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(ROW_H)
    b.tipAnchor = "ANCHOR_CURSOR"
    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetAllPoints()
    b.hl:SetTexture(WHITE)
    b.hl:SetVertexColor(C.violet[1], C.violet[2], C.violet[3], 0.08)
    b.hl:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("LEFT", 4, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.name = UI.Text(b, 12, C.text)
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.name:SetWordWrap(false)
    b.colB = UI.Text(b, 12, C.text, "RIGHT")
    b.colB:SetWordWrap(false)
    b.colA = UI.Text(b, 12, C.text, "RIGHT")
    b.colA:SetWordWrap(false)
    setItemScripts(b)
    return b
end

-- Fixed column widths: colB at the right edge, colA left of it, the name gets the rest.
local function layoutRow(b, width, aW, bW)
    b:SetWidth(width)
    b.colB:ClearAllPoints()
    b.colB:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.colB:SetWidth(bW)
    b.colA:ClearAllPoints()
    b.colA:SetPoint("RIGHT", b, "RIGHT", -(4 + bW + COL_GAP), 0)
    b.colA:SetWidth(aW)
    b.name:SetWidth(math.max(40, width - 4 - ICON - 6 - aW - bW - 2 * COL_GAP - 4))
end

local function setRowItem(b, id)
    b.item = id
    b.icon:SetTexture(ns.ItemIcon(id))
    b.name:SetText(ns.ItemText(id))
end

local function tableSetup(c)
    if c.rows then return end
    c.rows = UI.Pool(function() return makeRow(c) end)
end

---------------------------------------------------------------------------
-- Mooncloth tile
---------------------------------------------------------------------------
-- Tooltip under the Mooncloth item: why it matters + your Felcloth.
local function moonclothTip(tip)
    local craft = ns.ENDGAME_CRAFTS[1]
    if craft and craft.why then muted(tip, L[craft.why]) end
    local felcloth = ns.Count(ns.MOONCLOTH.felcloth)
    local col = felcloth >= 2 and C.muted or C.warn
    tip:AddLine(L["you have %d Felcloth"]:format(felcloth), col[1], col[2], col[3])
end

local function patternTip(tip)
    sourceLine(tip, { src = "Vendor", npc = ns.MOONCLOTH.vendor, where = ns.MOONCLOTH.where })
end

local function moonSetup(c)
    if c.icons then return end
    c.icons = UI.Pool(function() return makeIcon(c, ICON) end)
    -- Hover area over the card's own icon + title (the card is the container's parent).
    c.nameHit = CreateFrame("Button", nil, c)
    setItemScripts(c.nameHit)
    c.nameHit.tipExtra = moonclothTip
    c.state = UI.Text(c, 16, C.text, "RIGHT")
    c.state:SetWordWrap(false)
    c.state:SetWidth(STATE_W)
    c.cd = UI.Text(c, 11, C.muted, "RIGHT")
    c.cd:SetWordWrap(false)
    c.cd:SetWidth(STATE_W)
    c.usedLabel = UI.Text(c, 11, C.muted)
    c.usedLabel:SetWordWrap(false)
    c.learnLabel = UI.Text(c, 11, C.muted)
    c.learnLabel:SetWordWrap(false)
    c.pattern = makeRow(c)
    c.pattern.tipExtra = patternTip
    c.npcLine = CreateFrame("Frame", nil, c)
    ns.EnableNpcLinks(c.npcLine)
    c.npcLine.text = UI.Text(c.npcLine, 12, C.text)
    c.npcLine.text:SetPoint("LEFT")
    c.npcLine.text:SetWordWrap(false)
    c.alts = UI.Text(c, 12, C.text)
    c.alts:SetSpacing(3)
end

local function moonReset(c)
    c.icons:Release()
    for _, o in ipairs({ c.nameHit, c.state, c.cd, c.usedLabel, c.learnLabel, c.pattern, c.npcLine, c.alts }) do
        o:Hide()
        o:ClearAllPoints()
    end
end

-- info = { known, tailoring (snap.tailoring or nil), tailors }
local function drawMooncloth(c, width, info)
    local M, E = ns.MOONCLOTH, ns.Endgame
    moonSetup(c)
    moonReset(c)
    local card = c:GetParent()

    -- Header: hover the icon / name for the item; the state on the right.
    c.nameHit.item = M.item
    c.nameHit:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -10)
    c.nameHit:SetSize(24 + 8 + math.max(20, card.title:GetStringWidth()), 24)
    c.nameHit:Show()
    if info.known then
        local mine
        for _, e in ipairs(info.tailors) do if e.me then mine = e end end
        local left = mine and mine.left or 0
        c.state:SetText(left <= 0 and ns.Color("good", L["READY"]) or E.FormatLeft(left))
        c.state:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -9)
        c.state:Show()
        c.cd:SetText(L["4-day cooldown"])
        c.cd:SetPoint("TOPRIGHT", c.state, "BOTTOMRIGHT", 0, -1)
        c.cd:Show()
    end

    local y = 0
    local function nextLine(h)
        if y > 0 then y = y + LINE_GAP end
        local top = y
        y = y + h
        return top
    end

    local t = info.tailoring
    if t and not info.known then
        -- Learn: [pattern]  [map] Qia  (Tailoring 250)
        local top = nextLine(LINE_H)
        c.learnLabel:SetText(L["Learn:"])
        c.learnLabel:SetPoint("LEFT", c, "TOPLEFT", 0, -(top + LINE_H / 2))
        c.learnLabel:Show()
        local p = c.pattern
        setRowItem(p, M.pattern)
        p.npc = M.vendor
        p.colA:SetText("")
        p.colB:SetText("")
        p.name:SetWidth(0)
        local nameW = math.min(260, p.name:GetStringWidth() + 2)
        p.name:SetWidth(nameW)
        p:SetWidth(4 + ICON + 6 + nameW + 4)
        p:SetPoint("TOPLEFT", c, "TOPLEFT", c.learnLabel:GetStringWidth() + 4, -top)
        p:Show()
        local s = ns.NpcLink(M.vendor, M.vendor, "text")
        if t.skill < M.skill then s = s .. "  " .. ns.Color("muted", "(" .. L["Tailoring"] .. " " .. M.skill .. ")") end
        c.npcLine.text:SetText(s)
        c.npcLine:SetSize(c.npcLine.text:GetStringWidth() + 2, LINE_H)
        c.npcLine:SetPoint("LEFT", p, "RIGHT", 6, 0)
        c.npcLine:Show()
    else
        -- Used by: the icons of the patterns that need Mooncloth.
        local top = nextLine(LINE_H)
        c.usedLabel:SetText(L["Used by:"])
        c.usedLabel:SetPoint("LEFT", c, "TOPLEFT", 0, -(top + LINE_H / 2))
        c.usedLabel:Show()
        local x = c.usedLabel:GetStringWidth() + 8
        for _, pat in ipairs(ns.ENDGAME_PATTERNS.tailoring) do
            if pat.mooncloth then
                local b = c.icons:Get()
                b.item = pat.out
                b.npc = nil
                b.icon:SetTexture(ns.ItemIcon(pat.out))
                b:SetPoint("TOPLEFT", c, "TOPLEFT", x, -(top + (LINE_H - ICON) / 2))
                x = x + ICON + 4
            end
        end
    end

    -- Alts and their state, then the prices (each part only when known).
    local parts, alts = {}, 0
    local realm = (GetRealmName and GetRealmName()) or ""
    for _, e in ipairs(info.tailors) do
        if not e.me then
            alts = alts + 1
            local who = E.ClassName(e) .. ((e.realm ~= "" and e.realm ~= realm) and ns.Color("muted", " - " .. e.realm) or "")
            table.insert(parts, who .. " " .. E.FormatLeft(e.left))
        end
    end
    if info.known or alts > 0 then
        local r = ns.CraftProfit(ns.ENDGAME_CRAFTS[1])
        local prices = {}
        if r.sale then table.insert(prices, L["Sells %s"]:format(ns.Money(r.sale, true))) end
        if r.cost then table.insert(prices, L["2 Felcloth %s"]:format(ns.Money(r.cost, true))) end
        if #prices > 0 then table.insert(parts, ns.Color("muted", table.concat(prices, SEP))) end
    end
    if #parts > 0 then
        c.alts:SetWidth(width)
        c.alts:SetText(table.concat(parts, SEP))
        local top = nextLine(math.max(14, c.alts:GetStringHeight()))
        c.alts:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -top)
        c.alts:Show()
    end
    return y
end

local function moonclothCard(snap)
    local E = ns.Endgame
    E.UpdateMooncloth()
    local tailors = E.Tailors()
    local t = snap.tailoring
    if not t and #tailors == 0 then return nil end
    local info = { known = t and E.KnowsMooncloth() or false, tailoring = t, tailors = tailors }
    local M = ns.MOONCLOTH
    return { key = "mooncloth", icon = ns.ItemIcon(M.item), title = ns.ItemName(M.item),
             headerRight = info.known and (STATE_W + 8) or nil,
             custom = function(c, width) return drawMooncloth(c, width, info) end }
end

---------------------------------------------------------------------------
-- Crafts that pay at the top: icon + name | profit | skill
---------------------------------------------------------------------------
local function craftTip(tip, self)
    if self.why then
        tip:AddLine(" ")
        muted(tip, L[self.why])
    end
    if self.noAH then muted(tip, L["no AH data yet"]) end
end

local function profitCell(craft)
    local r = ns.CraftProfit(craft)
    if r.profit then
        if r.profit > 0 then return ns.Color("good", "+" .. ns.Money(r.profit, true)) end
        return ns.Color("bad", ns.Money(r.profit, true))
    elseif r.sale then
        return ns.Color("muted", L["sells ~%s"]:format(ns.Money(r.sale, true)))
    end
    return ns.Color("muted", "--"), true
end

local function drawCrafts(c, width, rows)
    tableSetup(c)
    c.rows:Release()
    local y = 0
    for _, row in ipairs(rows) do
        local craft = row.craft
        local b = c.rows:Get()
        layoutRow(b, width, PROFIT_W, SKILL_W)
        b:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
        setRowItem(b, craft.out)
        b.npc = nil
        b.why = craft.why
        b.tipExtra = craftTip
        local text, noAH = profitCell(craft)
        b.noAH = noAH
        b.colA:SetText(text)
        b.colB:SetText(ns.Color(craft.skill > row.skill and "muted" or "text", L["skill %d"]:format(craft.skill)))
        y = y + ROW_H + ROW_GAP
    end
    if y == 0 then return 0 end
    return y - ROW_GAP
end

local function craftsCard(snap)
    local rows = {}
    for _, craft in ipairs(ns.ENDGAME_CRAFTS) do
        local p = snap[craft.prof]
        if p then table.insert(rows, { craft = craft, skill = p.skill or 0 }) end
    end
    if #rows == 0 then return nil end
    return { key = "crafts", icon = 133784, title = L["Crafts that pay at the top"],
             lead = L["Profit after AH cut and mats"],
             custom = function(c, width) return drawCrafts(c, width, rows) end }
end

---------------------------------------------------------------------------
-- Patterns worth chasing: icon + name | Known or skill | source
---------------------------------------------------------------------------
local function patternRowTip(tip, self)
    if self.p then sourceLine(tip, self.p) end
end

local function drawPatterns(c, width)
    tableSetup(c)
    c.rows:Release()
    local y = 0
    for _, p in ipairs(ns.ENDGAME_PATTERNS.tailoring) do
        local b = c.rows:Get()
        layoutRow(b, width, STATUS_W, SRC_W)
        b:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
        setRowItem(b, p.out)
        b.p = p
        b.npc = p.npc
        b.tipExtra = patternRowTip
        b.colA:SetText(ns.KnowsSpell(p.spell) and ns.Color("good", L["Learned"]) or ns.Color("muted", L["skill %d"]:format(p.skill)))
        b.colB:SetText(ns.Color("gold", L[p.src]))
        y = y + ROW_H + ROW_GAP
    end
    if y == 0 then return 0 end
    return y - ROW_GAP
end

local function patternsCard(snap)
    if not snap.tailoring then return nil end
    return { key = "patterns", icon = ns.ItemIcon(14152), title = L["Patterns worth chasing"],
             custom = drawPatterns }
end

---------------------------------------------------------------------------
local function build(page)
    page.scroll = UI.Scroll(page)
    page.scroll:SetPoint("TOPLEFT")
    page.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    page.cards = UI.Pool(function() return makeCard(page.scroll.child) end)
    -- One container frame per custom card type (keyed by d.key), reused across refreshes.
    page.customs = {}
end

-- Card descriptors: { icon, title, lead?, body? } for a text card, or
-- { key, icon, title, lead?, headerRight?, custom = function(frame, width) -> height }
-- for a card built from frames. `frame` is that card type's container (its parent is
-- the card, top-left under the header); `headerRight` reserves pixels to the right
-- of the title for a header widget the custom function anchors to the card.
local function customFrame(page, d)
    local k = d.key or d.custom
    local c = page.customs[k]
    if not c then
        c = CreateFrame("Frame", nil, page.scroll.child)
        page.customs[k] = c
    end
    return c
end

local function refresh(page, snap)
    page.cards:Release()
    for _, c in pairs(page.customs) do c:Hide() end
    local w = page.scroll:GetWidth()
    if w < 50 then w = 660 end
    local list = {}
    local best = function(s) return ns.EndgameBestCard and ns.EndgameBestCard(s) end
    for _, fn in ipairs({ moonclothCard, craftsCard, patternsCard, best }) do
        local ok, d = pcall(fn, snap)
        if ok and d then table.insert(list, d)
        elseif not ok then geterrorhandler()(d) end
    end
    local y = 0
    for _, d in ipairs(list) do
        local f = page.cards:Get()
        f:SetPoint("TOPLEFT", 0, -y)
        f:SetWidth(w)
        f.icon:SetTexture(d.icon)
        local tw = w - 12 - 24 - 8 - 12
        f.title:SetWidth(tw - (d.headerRight or 0))
        f.lead:SetWidth(tw - (d.headerRight or 0))
        f.title:SetText(d.title or "")
        f.lead:SetText(d.lead or "")
        local top = math.max(34, 12 + f.title:GetStringHeight() + 3 + f.lead:GetStringHeight())
        local bodyH
        f.body:ClearAllPoints()
        f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(top + 10))
        f.body:SetWidth(w - 24)
        if d.custom then
            f.body:SetText("")
            local c = customFrame(page, d)
            c:SetParent(f)
            c:SetFrameLevel(f:GetFrameLevel() + 2)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(top + 10))
            c:SetWidth(w - 24)
            c:Show()
            f.custom = c
            local ok, ch = pcall(d.custom, c, w - 24)
            if not ok then geterrorhandler()(ch) end
            bodyH = (ok and type(ch) == "number") and ch or 0
            c:SetHeight(math.max(1, bodyH))
        else
            f.custom = nil
            f.body:SetText(d.body or "")
            bodyH = f.body:GetStringHeight()
        end
        local h = top + 10 + bodyH + 14
        f:SetHeight(h)
        y = y + h + 8
    end
    page.scroll:SetContentHeight(y)
end

local function visible(snap)
    local t, e = snap.tailoring, snap.enchanting
    return (t and t.skill >= 250) or (e and e.skill >= 250) or false
end

ns.RegisterTab("endgame", { label = "Endgame", icon = "Interface\\Icons\\INV_Fabric_Moonrag_01",
    build = build, refresh = refresh, visible = visible })
