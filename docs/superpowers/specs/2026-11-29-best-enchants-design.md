# Best enchants per class: design

Date: 2026-11-29. Status: draft, awaiting the owner's approval.

## Intent

When DustyThready players enchant for other players, they should know which formulas are worth
collecting, how to get each one, and, at the trade window, which enchant is best for that
customer's class. The source is Timesaver's pre-raid table of the best enchant for each slot for
all 27 specs (https://timesaver.gg/tools/wow-forever/bis/enchants, data checked 2026-11-23).

Why: enchanting for other players is the addon's way to stay useful at skill 300. Right now it
lists what you know, but not what customers actually want or where to get the missing formulas.

## Goals

1. **Best enchants card** on the Endgame tab: one row per formula in the Timesaver table, with
   its state for this character:
   - **Known**: a check mark, the same as the existing cards.
   - **Learn now** (skill >= required): source and where, the NPC name as a map link when we
     have coordinates.
   - **Too early** (skill < required): not listed one by one. They fold into one greyed line at
     the end of the card: *Later: 18 more formulas, next at skill 265: Boots - Greater Stamina*
     (the lowest required skill above yours). Rows move up into "Learn now" by themselves as your
     skill rises. No line when nothing is left.
   Known and Learn now rows are sorted by how many specs want the enchant ("Best for 15
   specs"), then by required skill.
2. **Trade panel** (`UI/Trade.lua`): read the customer's class (`UnitClass("NPC")`). For the item
   in the "Will not be traded" slot:
   - Enchants you know that are best for that class go first in the list, tagged
     *Best for Mages*. When specs disagree, the tag names the specs (*Best for Holy, Prot*).
   - If their best enchant for that slot is one you don't know, one quiet line under the status
     says so: *Their best: Crusader (you don't know it yet)*.

## Non-goals

- No guessing the customer's spec (the client can't tell us). Show per-spec picks instead.
- No enchants for your own gear (separate backlog idea).
- No settings, no new tab, no class picker.
- No stat-weight scoring in the game: the data is Timesaver's picks, copied.

## Anti-goals (failure even if it works)

- A wall of 35 rows nobody reads: the card must stay scannable (one line per formula plus a
  short source line, the same layout as "Enchants people pay for").
- Advice that contradicts Timesaver or the trade panel's own list.
- Wrong sources stated as fact: an unconfirmed source is marked like today's `UNSURE` entries and
  shown as *check the AH*.

## Constraints

- Lua 5.1, no interpreter on this machine, Latin-1 only in UI strings.
- Game data only in `Data/`, logic in `Logic.lua` / `Service.lua`, UI in `UI/`.
- Strings go through `L[...]` with deDE/frFR entries.
- The Endgame tab only appears at skill 250 (`UI/TabEndgame.lua` `visible`). Every formula in the
  table is in that range or higher, so the card lives there and the tab rule stays.
- Forever differs from vanilla (moved skills, new enchants like *Spellblasting*,
  *Bracer - Greater Spellpower*): skill and source per formula come from Wowhead Forever
  (`wowhead.com/forever/spell=<id>`, read in the built-in browser), not from vanilla memory.

## Approaches

1. **New data file shaped like the Timesaver table** (picked). `Data/BestEnchants.lua` holds
   (a) class -> spec -> slot -> enchant spell ID, copied from the page, and (b) one row per
   formula: required skill, `src` (Vendor / Drop / Rep / Trainer / Quest), `where`, optional
   `npc` (a key in `ns.NPC_COORDS`), optional `rep` (faction and standing), optional `unsure`.
   "Best for N specs" is counted from (a), so it can't drift. A Timesaver refresh means
   re-copying (a).
2. Extend the existing files: spec tags on `Data/EnchantService.lua`, sources in
   `ns.ENDGAME_PATTERNS.enchanting`. Fewer files, but spec data is spread over two lists with
   different jobs, and refreshes become manual edits in both.
3. Score enchants in the game from stat weights. Dropped: more code and data, and it would
   disagree with the site players read.

Picked 1 (the owner asked for a recommendation and accepted it).

## Decided by the owner

- The feature is for enchanting other players.
- Formulas show by your Enchanting skill, with a clear "too early" state for later ones.
- Trade panel: lead with the customer's best pick for their class (option A, no class-aware
  ads).
- Data: approach 1.
- "Too early" formulas fold into one line on the card (not listed one by one).

## Claude's calls (owner to check)

- The card replaces today's "Enchants people pay for" card. Its 5 entries move into
  `Data/BestEnchants.lua` (Crusader, Greater Stats, Spell Power and Healing Power are in the
  table. *Weapon - Agility* probably is too, as the Hunter pick).
- The existing trade-panel order (`ns.SERVICE_ENCHANTS`) stays as the tie-break.
- Credit Timesaver in the README's "Data sources", with the date of the data.
- **Hands:** Timesaver gives dual-wield specs (Rogue, Fury, Enhancement) no off-hand pick
  ("—"), so the main-hand pick applies to any weapon that spec trades you. No separate MH/OH
  data. A pick that fits both 1H and 2H (Crusader) is tagged with every spec that wants it.
- **Off Hand column:** it's mostly shields (Greater Stamina, Superior Spirit), but casters show
  *Wisdom*, which is not a vanilla shield enchant. The builder looks it up on Wowhead Forever and
  maps it to whatever it actually fits. If it isn't an item enchant we can cast in a trade, it's
  dropped from the trade logic and kept on the card.
- **Enchants outside the Timesaver table** (Fiery Weapon, Boots - Minor Speed...): they stay in
  the trade panel's list (`ns.SERVICE_ENCHANTS` is unchanged), but not on the Best enchants card.
- **"Their best" line when specs disagree:** one line, listing each missing pick with its specs,
  e.g. *Their best: Healing Power (Holy), Superior Strength (Ret): you don't know them yet*.
  A pick above your skill says *at skill N* instead.

## Builder's calls

- Exact Lua shape of the tables, and where the "best for class X, slot Y" helper lives
  (`Service.lua` next to `ns.EnchantsFor` is the natural place).
- Mapping Timesaver's slot names (Back, Chest, Wrist, Hands, Feet, Main Hand, Off Hand) to the
  existing slot keys in `Data/EnchantSlots.lua` / `Craft.lua`. "Main Hand" enchants can be
  "Weapon" or "2H Weapon": resolve by spell ID. "Off Hand" in the table means shield enchants.
- Short effect text per enchant (the existing `short` field style).
- Adding missing spell IDs to `Data/EnchantSlots.lua`.

## To check in game

- `UnitClass("NPC")` returns the trade partner's class on Forever (`UnitName("NPC")` already
  works in `ns.TradePartner`). If it doesn't, the trade part falls back to today's behaviour.
- Spot-check 3 sources (a vendor, a rep vendor, a drop) against Wowhead Forever before release.
