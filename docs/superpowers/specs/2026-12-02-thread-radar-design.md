# Thread Radar (design)

## Why

The killer feature: while questing, the player sees at a glance which mobs feed their Tailoring path.
Every pull becomes a decision, and the addon is visibly at work outside the crafting window. No menu,
nothing to learn.

## What the player sees

- **Bright spool** on the nameplate of a mob that drops a cloth your path still needs (up to your
  trainer cap, same scope as the Vendor / Bank panels).
- **Dim gold spool** on a mob whose cloth you no longer need: it still sells.
- No icon on mobs that drop no cloth (or drop it too rarely to matter).
- **Target tooltip line**: `Mageweave Cloth 77% - your path needs 34 more` (or `- sells, you have enough`).
- **Footer session line** gains `+N cloth` next to the dust count.
- **Settings** popover: a `Thread Radar` checkbox (on by default) turns all of the above off.

Icon (my call): the cloth's own item icon, small (about 16 px) to the left of the nameplate's name.
Needed = full colour; not needed = desaturated with a gold vertex tint and lower alpha.

## Goals / non-goals / anti-goals

- Goals: real data from minute one; works for every character with Tailoring; zero settings beyond on/off.
- Non-goals: filters, thresholds or size options; marking non-cloth loot; characters without Tailoring
  (no icons; my call, since "your path" means nothing to them).
- Anti-goals: an icon on a mob that drops nothing (kills trust); taint or errors in combat.

## Approaches considered

- A. Level bands by mob level: rejected. Wrong on overlaps, and Wowhead shows non-humanoids
  (undead, demons...) drop cloth too.
- B. QuestieDB's drop table: about 200 mobs per cloth cut-off, and GPL / all-rights-reserved, so
  it can't be copied into this MIT addon.
- **C. Wowhead Forever data, plus learning from your own loot (picked).** Wowhead's item pages hold
  the real Forever *Dropped by* list (NPC ID, levels, drop %, kills recorded): 248 Linen, 211 Wool,
  214 Silk, 230 Mageweave, 297 Runecloth mobs. Mobs Wowhead doesn't list are learned when you loot
  cloth from them.

## How it is built

- `tools/extract-cloth-drops.ps1` generates `Data/ClothDrops.lua`:
  `ns.CLOTH_DROPS[npcID] = { [clothID] = percent, ... }` for the five cloths, keeping entries with
  at least 20 recorded kills and at least 5% (my call). The listview JSON is inline in the item page
  HTML (`id: 'dropped-by'` ... `data: [...]`). If a plain web request is blocked, the script
  documents the browser fallback (run a snippet on the page, paste the JSON).
- `Radar.lua` (logic + nameplate UI, one file, my call):
  - `NAME_PLATE_UNIT_ADDED` / `REMOVED`: read `UnitGUID(unit)` (through `ns.clean`, values may be
    secret in combat), NPC ID = 6th field of a `Creature-` / `Vignette-` GUID; look up
    `CLOTH_DROPS`, then the learned table. Pick the best cloth for that mob: a needed one first,
    else the highest %. Attach one texture per plate (created lazily, kept in a weak table).
  - Need = `ns.CapMissing` for the cloth, plus missing bolts times `ns.BOLTS[n]` turned back into cloth.
    Recomputed on `DT_REFRESH`; visible plates update.
  - Learning: `LOOT_OPENED`, for each slot that is one of the five cloths, `GetLootSourceInfo(slot)`
    gives the source GUID; an NPC not in `CLOTH_DROPS` is stored in
    `DustyThreadyDB.clothLearned[npcID][clothID] = true` (account-wide; shown as "seen" with no %).
  - Tooltip: `TooltipDataProcessor` on units adds the line for the mouseover/target mob.
- `Session.lua`: count cloth gained like reagents (same bag-diff logic), shown as `+N cloth`.
- `UI/Main.lua`: the `Thread Radar` checkbox (`ns.db.radar ~= false`); the settings popover grows by
  one row.
- Locales: new strings in deDE / frFR. Latin-1 only.

## Constraints and risks

- Lua 5.1, no interpreter on this machine: review syntax by hand.
- Nameplates off (V key): only the tooltip line shows. Fine.
- Must be checked in game: a texture parented to an enemy nameplate in the open world works and
  doesn't taint; `UnitGUID` on nameplates in combat may be secret (then the plate keeps no icon,
  no error); `GetLootSourceInfo` exists on this client.

## Left to the builder

Exact icon offset on the nameplate, wording of the tooltip line, generator details.
