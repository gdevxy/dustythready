-- DustyThready: small celebrations when a profession moves on.
-- Watches Tailoring / Enchanting skill changes and, per change, shows ONE short line near the top of the
-- screen (fades by itself, never takes clicks) + a light sound + one chat line, then fires
-- "DT_CELEBRATE" (prof, kind) so the Today bars can glow.
-- kind: "step" (next recipe on the path), "cap" (at the trainer cap), "rank" (new rank trained), "max" (300).
-- Never celebrates on login / reload: the first read is only a baseline.
local _, ns = ...
local L = ns.L

local Celebrate = {}
ns.Celebrate = Celebrate

local PROFS = { "tailoring", "enchanting" }
local NAMES = { tailoring = "Tailoring", enchanting = "Enchanting" }
local COLORS = { tailoring = "gold", enchanting = "violet" }

local ready = false
local prev = {}   -- profession key -> { skill, max, step }

---------------------------------------------------------------------------
-- The banner (built on first use)
---------------------------------------------------------------------------
local banner

local function build()
    if banner then return banner end
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(false)
    f:SetSize(100, 36)
    f:SetPoint("TOP", UIParent, "TOP", 0, -140)
    f:Hide()
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(28, 28)
    f.icon:SetTexture(ns.ICON)
    f.icon:SetPoint("LEFT", 0, 0)
    f.text = ns.UI.Text(f, 22, ns.C.gold, "LEFT", "OUTLINE")
    f.text:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
    f.text:SetWordWrap(false)

    local ag = f:CreateAnimationGroup()
    local fadeIn = ag:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0) fadeIn:SetToAlpha(1) fadeIn:SetDuration(0.2) fadeIn:SetOrder(1)
    local hold = ag:CreateAnimation("Alpha")
    hold:SetFromAlpha(1) hold:SetToAlpha(1) hold:SetDuration(2.5) hold:SetOrder(2)
    local fadeOut = ag:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1) fadeOut:SetToAlpha(0) fadeOut:SetDuration(0.6) fadeOut:SetOrder(3)
    ag:SetScript("OnFinished", function() f:Hide() end)
    f.ag = ag
    banner = f
    return f
end

local function show(prof, msg)
    local f = build()
    local c = ns.C[COLORS[prof] or "gold"]
    f.text:SetTextColor(c[1], c[2], c[3])
    f.text:SetText(msg)
    f:SetWidth(28 + 8 + math.max(40, f.text:GetStringWidth()) + 4)
    if f.ag:IsPlaying() then f.ag:Stop() end
    f:Show()
    f.ag:Play()
end

local function hide()
    if not banner then return end
    if banner.ag:IsPlaying() then banner.ag:Stop() end
    banner:Hide()
end

ns:On("PLAYER_REGEN_DISABLED", hide)

---------------------------------------------------------------------------
-- Sound (never in combat)
---------------------------------------------------------------------------
local function sound(kind)
    if InCombatLockdown and InCombatLockdown() then return end
    local kit = SOUNDKIT or {}
    local id
    if kind == "max" then id = kit.LEVELUPSOUND or 888
    elseif kind == "step" then id = kit.IG_QUEST_LOG_OPEN or 844
    else id = kit.IG_QUEST_LIST_COMPLETE or 878 end
    pcall(PlaySound, id)
end

---------------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------------
local function rankForMax(max)
    for _, r in ipairs(ns.RANKS or {}) do
        if r.cap == max then return r end
    end
    return nil
end

local function message(prof, kind, skill, max, step)
    local name = L[NAMES[prof]]
    if kind == "max" then
        return L["%s %d! Fully trained."]:format(name, skill)
    elseif kind == "rank" then
        local r = rankForMax(max)
        return L["%s: %s! Skill cap now %d."]:format(name, r and L[r.name] or "", max)
    elseif kind == "cap" then
        local snap = ns.Snapshot and ns.Snapshot()
        local train = snap and ns.TrainingNeed and ns.TrainingNeed(prof, snap)
        if train and train.rank then
            local rname = L[train.rank.name]
            if train.ready then
                local t = ns.TrainersFor and ns.TrainersFor(prof, train.rank.key, snap.faction)[1]
                if t then
                    return L["%s %d! Train %s next: %s, %s."]:format(name, skill, rname, t[1], ns.ZoneName(t[2]))
                end
                return L["%s %d! Train %s next."]:format(name, skill, rname)
            elseif train.levelNeeded then
                return L["%s %d! Next rank at level %d."]:format(name, skill, train.levelNeeded)
            end
        end
        return L["%s %d! Skill cap reached."]:format(name, skill)
    else
        if step then
            return L["%s %d! Next up: %s."]:format(name, skill, ns.SpellName(step.spell, step.name))
        end
        return L["%s %d!"]:format(name, skill)
    end
end

local function celebrate(prof, kind, skill, max, step)
    local msg = message(prof, kind, skill, max, step)
    show(prof, msg)
    sound(kind)
    if ns.Say then ns.Say(msg) else print(msg) end
    ns:Fire("DT_CELEBRATE", prof, kind)
end

---------------------------------------------------------------------------
-- Watching skills
---------------------------------------------------------------------------
local function read(prof)
    local p = ns.ProfessionSkill and ns.ProfessionSkill(prof:upper())
    -- max < 1 means the skill data is still loading: treat as no read
    if p and p.skill and p.max and p.max >= 1 then return p.skill, p.max end
    return nil
end

local function check()
    if not ready then return end
    for _, prof in ipairs(PROFS) do
        local skill, max = read(prof)
        local old = prev[prof]
        if not skill then
            prev[prof] = nil   -- not learned (or unlearned): the next read is a new baseline
        else
            local step = ns.CurrentStep and ns.CurrentStep(prof, skill) or nil
            if old and skill == old.skill and max == old.max then
                -- nothing changed (this runs on every DT_REFRESH)
            elseif old then
                local kind
                if skill >= 300 and old.skill < 300 then kind = "max"
                elseif old.max > 0 and max > old.max then kind = "rank"
                elseif skill > old.skill and skill >= max and max < 300 then kind = "cap"
                elseif skill > old.skill and step and old.step and step ~= old.step then kind = "step" end
                prev[prof] = { skill = skill, max = max, step = step }
                if kind then celebrate(prof, kind, skill, max, step) end
            else
                prev[prof] = { skill = skill, max = max, step = step }
            end
        end
    end
end

local function baseline()
    for _, prof in ipairs(PROFS) do
        local skill, max = read(prof)
        if skill then
            prev[prof] = { skill = skill, max = max, step = ns.CurrentStep and ns.CurrentStep(prof, skill) or nil }
        end
    end
    ready = true
end

ns:On("PLAYER_LOGIN", function() C_Timer.After(4, baseline) end)
ns:On("SKILL_LINES_CHANGED", check)
ns:On("CHAT_MSG_SKILL", function() if ready then C_Timer.After(0.3, check) end end)
ns:On("DT_REFRESH", check)

---------------------------------------------------------------------------
-- Debug: /dump DustyThready.Celebrate.Test("tailoring", "cap")
---------------------------------------------------------------------------
function Celebrate.Test(prof, kind)
    prof = (prof == "enchanting") and "enchanting" or "tailoring"
    kind = kind or "step"
    local skill, max = read(prof)
    skill = skill or 100
    max = max or 150
    local step = ns.CurrentStep and ns.CurrentStep(prof, skill) or nil
    celebrate(prof, kind, skill, max, step)
    return kind
end
