-- DustyThready: Quest Reward Oracle UI. On the Blizzard quest turn-in window,
-- the choice worth most to your professions gets a violet star (the item
-- tooltip says why). We only mark: we never pick the reward for you.
-- The ranking is in Oracle.lua (ns.RankRewards); this file only draws.
local _, ns = ...

local STAR = "Interface\\Common\\ReputationStar"
local THROTTLE = 0.2

local badges = {}        -- reward button -> { frame, star }
local active = false     -- the turn-in window is showing choices we drew for
local hooked = false
local waiting = false    -- a throttled redraw is already scheduled
local lastDraw = 0
local anyPending = false -- the last draw still has uncached items

local function buttonFor(i)
    if not (QuestInfo_GetRewardButton and QuestInfoFrame and QuestInfoFrame.rewardsFrame) then return nil end
    local ok, btn = pcall(QuestInfo_GetRewardButton, QuestInfoFrame.rewardsFrame, i)
    return ok and btn or nil
end

local function badgeFor(btn)
    local b = badges[btn]
    if b then return b end
    local f = CreateFrame("Frame", nil, btn)
    f:SetAllPoints(btn)
    f:SetFrameLevel(btn:GetFrameLevel() + 2)
    -- DustyThready's violet says where the star comes from. A tint can only
    -- darken, so the gold star goes grey first, then a second copy drawn in
    -- ADD mode lights it back up.
    local star = CreateFrame("Frame", nil, f)
    star:SetSize(18, 18)
    star:SetPoint("TOPLEFT", btn, "TOPLEFT", -5, 5)
    for _, mode in ipairs({ "BLEND", "ADD" }) do
        local t = star:CreateTexture(nil, "OVERLAY")
        t:SetAllPoints(star)
        t:SetTexture(STAR)
        t:SetTexCoord(0, 0.5, 0, 0.5)
        t:SetDesaturated(true)
        t:SetVertexColor(unpack(ns.C.violet))
        t:SetBlendMode(mode)
    end
    b = { frame = f, star = star }
    f:Hide()
    badges[btn] = b
    return b
end

local function clear()
    anyPending = false
    for _, b in pairs(badges) do
        b.frame:Hide()
        b.star:Hide()
    end
end

local function draw()
    clear()
    -- An early OnHide may have cleared `active`: the visible window is the truth.
    if not (QuestInfoRewardsFrame and QuestInfoRewardsFrame:IsVisible()) then return end
    active = true
    if not (ns.db and ns.db.tooltip and ns.RankRewards and GetNumQuestChoices) then return end
    local count = GetNumQuestChoices() or 0
    if count < 2 then return end
    local links = {}
    for i = 1, count do links[i] = GetQuestItemLink("choice", i) end
    local ok, list, best = pcall(ns.RankRewards, links, count)
    if not ok then geterrorhandler()(list) return end

    -- A choice still loading could be the best one: no star until all are known.
    anyPending = false
    for i = 1, count do
        if list[i] and list[i].pending then anyPending = true end
    end
    lastDraw = GetTime()
    if anyPending or not best then return end
    local btn = buttonFor(best)
    if btn then
        local b = badgeFor(btn)
        b.frame:Show()
        b.star:Show()
    end
end

local function hookHide()
    if hooked or not QuestInfoRewardsFrame then return end
    hooked = true
    QuestInfoRewardsFrame:HookScript("OnHide", function()
        active = false
        clear()
    end)
end

ns:On("QUEST_COMPLETE", function()
    active = true
    C_Timer.After(0.05, function()
        hookHide()
        draw()
    end)
end)

for _, ev in ipairs({ "QUEST_FINISHED", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_GREETING" }) do
    ns:On(ev, function() active = false; clear() end)
end

-- Uncached rewards load a moment later: redraw, at most once per THROTTLE.
ns:On("GET_ITEM_INFO_RECEIVED", function()
    if not active or waiting or not anyPending then return end
    waiting = true
    local wait = math.max(0, THROTTLE - (GetTime() - lastDraw))
    C_Timer.After(wait, function()
        waiting = false
        draw()
    end)
end)
