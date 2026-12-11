# Dust wider picture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. No Lua interpreter on this
> machine: "verify" = careful read for Lua 5.1 syntax + in-game `/reload` by the owner.

**Goal:** Judge every dust the Enchanting path still needs in itself, with the bags counted as one pile.

**Architecture:** A cached `ns.DustPlan(snap)` in `UI/TabDisenchant.lua` allocates bag items to the
dust needs; `ns.DESellChoice` reads it instead of the per-item `pathNeed`. Tooltip and quest rewards
stop converting a needed dust into today's reagent.

**Spec:** `docs/superpowers/specs/2026-12-11-dust-wider-picture-design.md`

## Global Constraints
- Lua 5.1, no `goto`; only Latin-1 in UI strings; new strings translated in `Locales/deDE.lua`, `Locales/frFR.lua`.
- Reason strings: `"%d %s needed now."`, `"%d %s needed at %d."` (replace `"Your Enchanting still needs %d %s."`).
- An outcome counts toward a dust only at chance >= 0.15 (as today).

## Review Focus
- Bag item whose sale beats disenchanting: must not count toward the pile (else the others say Vendor and nobody gives the dust).
- Same green in two bag slots, only one needed: Disenchant tab shows one Disenchant, one Sell/Vendor.
- Tooltip on a bag item (no slot known): uses the link's claim, agrees with the tab for at least one copy.
- No Auctionator / old prices: plan still allocates by yield; advice falls back to Disenchant as today.
- Enchanting 300 or no Disenchant spell: plan is nil, advice unchanged.

---

### Task 1: DustPlan + DESellChoice
**Files:** Modify `UI/TabDisenchant.lua` (pathNeed, DESellChoice, DEReason, DEQueue)
**Produces:**
- `ns.DustPlan(snap) -> nil | { need = {[dustID]=missing after bags count}, pile = {[dustID]=expected from claimed bag items}, slot = {["bag:slot"]=dustID}, link = {[link]=dustID} }`; cache dropped on `BAG_UPDATE_DELAYED`, `AUCTION_HOUSE_CLOSED`, skill change, or after 10 s.
- `ns.DustNeedWhen(id, skill) -> number|nil` (`from` of the first remaining step using it when above skill; nil = now).
- `ns.DESellChoice(id, link, pred, bound, snap, slotKey)`; `v.need = { id, need, at }`.
- [ ] Allocation: dusts in path order; candidates by expected yield desc; skip items whose sale buys more of the dust (fresh prices); a claimed item adds all its outcomes to `pile`.
- [ ] Need rule: claimed slot/link -> that dust; else outcome with the largest `need - pile > 0`.
- [ ] DEQueue passes `bag..":"..slot`. DEReason uses the new strings.

### Task 2: Tooltip and quest rewards
**Files:** `UI/Tooltip.lua:146`, `Oracle.lua` (`evaluate`)
- [ ] Tooltip: no "Vendor price buys" line when `v.need`.
- [ ] Quest reward with `v.need` and its dust priced: `inPathReagent` with `{ id = v.need.id, price = AHPrice }`.

### Task 3: Strings, docs, changelog
- [ ] de/fr translations for the two strings, drop the old key; Latin-1 check; `docs/ARCHITECTURE.md` mention of `ns.DustPlan`; `CHANGELOG.md` via the changelog skill.
</content>
</invoke>
<invoke name="mcp__ccd_turn__update_plan">
<parameter name="advance">true