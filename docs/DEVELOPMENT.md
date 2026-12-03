# Development

## Local setup

The repository lives at `D:\Development\wow`. The game loads the addon through a **directory
junction**, so edits in the repo are live after `/reload`:

```
F:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\DustyThready
    -> D:\Development\wow
```

To recreate the junction (no admin rights needed), in PowerShell:

```powershell
cmd /c mklink /J "F:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\DustyThready" "D:\Development\wow"
```

Useful in-game helpers (already installed): **BugGrabber + BugSack** to catch Lua errors,
`/reload` after each change, `/dump DustyThready.Snapshot()` to inspect state, `/fstack` to inspect frames,
`/console scriptErrors 1` to see errors immediately.

## Manual test checklist

Run through this before each release:

1. Log in: no Lua errors, welcome line once, minimap button shows, `/dusty` opens the window.
2. **Today**: both cards show the right skill and cap; *Next up* matches your skill; mats show
   have/need; alerts appear when you hit 50 / 125 / 200 (train) or need a formula/pattern.
3. Character without one of the professions: the card shows the "learn it" state, no errors.
4. **Roadmap**: switch professions and routes; current step is highlighted and scrolled into view;
   Shopping list opens; with Auctionator, *Send to Auctionator* creates the list.
   **Craft** (Today card and the highlighted Roadmap row): with the profession window closed, the
   first click opens it (and crafts if it's ready, else "click Craft again"); crafts the remaining
   count, shift-click crafts one. Without mats it says *Need mats*; at your cap *Train first*.
   Enchants: the item chip shows a target; clicking it lists bracers/boots/... in bags and equipped;
   *Enchant* applies it to the picked item.
   Recipe icon (Today and Roadmap): shift-click links the crafted item (enchants: the recipe),
   shift-right-click the pattern/formula, or the recipe if it's trainer-taught. With chat closed,
   chat opens with the link. Shift-click a mat chip still links the item.
   The recipe name on Today and on the current Roadmap row is written in its recipe colour
   (orange / yellow / green / grey, like the profession window; "about N" crafts once it turns
   yellow); the icon border keeps the item quality and the icon tooltip names the colour. It comes
   from `Data/RecipeSkill.lua` (the client reports none).
   Craft a few of the Today recipe: its line shows *Last N crafts: +M skill* (counts each
   successful cast, also from the batch Craft button; +0 in warn colour once it stops paying).
5. **Disenchant**: put greens in bags; rows are grouped by advice (*Disenchant: your Enchanting
   needs these* / *Disenchant and sell* / *Sell on the AH* / *Sell to a vendor*), each with a one-line
   reason; the summary lists the counts. The advised action is the bright button: hover + click
   Disenchant works; on a vendor row, **Sell** is dim until a merchant is open, then sells it; the
   quiet Disenchant button still works. *Hide* hides an item; *Cheat sheet* lists hidden items and
   un-hides them. Today's bag line and the Gold tab's first card show the same counts.
   **Disenchant next key** (Options > Keybindings > AddOns > DustyThready): one press = one
   disenchant of the top advised item; pressing again during the cast does nothing (never equips);
   in combat it only prints a line; it skips sell/vendor items.
6. Enter combat with the window open: you can still move and close it; the Disenchant list says
   it will update after combat; no "action blocked" message.
7. **NPC links** (map icon before a name: Where tab, Roadmap notes, Today alerts): click opens the
   map on the right zone with the DustyThready pin on the NPC; hover shows coordinates; right-click
   the pin removes it. Clicking a link in a Today alert doesn't switch to the Where tab.
   **Where** and **Gold**: faction filter correct; *Write my ad* opens chat with the text (not sent).
8. Tooltips: a green shows *Disenchants into*, AH / DE / vendor values and the advice; a reagent
   shows *still needs N*; a pattern/formula says known / needed at N / not on your path; toggle in
   Settings.
9. `/dusty minimap`, `/dusty reset`, drag the minimap button.
9b. **Vendor**: open a trade supplies vendor with a step that needs thread: the *For your next
    steps* panel docks to the right, counts match the Today chips (minus bags + bank); each row says how many
    are for this step; **Buy for this step** buys only those, **Everything to the cap** the listed
    amounts (check bags), the panel then disappears or shrinks. A pattern
    vendor on your path shows the pattern with its own **Buy**. **x** hides it until the next visit.
    Disenchant tab with greens advised *Sell to a vendor*: **Sell N greens** shows only while a
    vendor is open and sells only those greens.
    **Sew bolts**: Tailoring step that uses bolts, short of them, cloth in bags: Today shows
    *Sew N Bolt of ...* next to Craft (bright if Craft is disabled); the first click may open
    Tailoring, the next sews N; shift-click sews one. No button with the cloth only in the bank.
9c. **Trainer**: open a Tailoring / Enchanting trainer with a rank or path recipe to learn: the
    *For your path* panel docks to the right, lists the rank first then recipes with *used at N-M*;
    **Learn these** learns them in order (check money and the list after), *Later: N more at skill X+*
    shows. No panel at a class trainer.
    **Bank**: with step mats in the bank but not the bags, the bank panel lists them; **Take out for
    this step** moves exactly the Today amounts; full bags say *Bags full*; nothing on a guild bank.
    **Price age**: skip the AH for 3+ days: footer says *Prices: N days old*, the budget line adds
    *(old prices)*, AH-dependent greens move to *Not sure yet*; scan the AH and it all clears.
    **Bind a key** (Disenchant tab, no key bound): click, press Shift-F: the hint shows the key,
    the button hides; Esc cancels; in combat it only prints a line.
10. **Trade** (needs an alt or a friend): open a trade, they put an item in *Will not be traded*;
    the panel next to the trade window lists fitting enchants with mats and a tip; **Enchant**
    applies it (watch for "action blocked"); *Post my menu* opens a whisper (right-click: `/2`).
    **Best enchants** (trade): a Mage partner puts gloves in *Will not be traded*; a known Fire Power row
    comes first, tagged *Best for Fire*. A Paladin's gloves: Healing Power tagged *Best for Holy,
    Protection*; an unknown pick shows in the muted *Their best: ...: you don't know it yet.* line (with
    *(at skill N)* when above your skill). With no partner class (partner walked away): no tag, no
    *Their best* line, no error. A Rogue trades a 2H staff: only enchants that fit a 2H weapon get a tag.
11. **Alts and mail**: an alt with cloth in bags/bank logs in once; back on the main, a short mat chip
    shows *(+N alts)*, its tooltip lists who has it; open the mailbox with mats attached: *(+N mail)*.
    `/dusty forget <name>` removes an alt.
12. **Endgame tab** only at skill 250+; Mooncloth cooldown and alert on a tailor who knows it.
    Footer shows *This session: +N Tailoring...* after a skill-up or a disenchant. Entering a cloth
    zone for your level prints one hint (Settings checkbox turns it off).
    **Endgame cards** (Tailoring or Enchanting 250+; no Lua errors, nothing overlaps, other cards unmoved):
    - *Best enchants* dropdown reads `Name - Class (Spec)` in class colour, you first, alts next
      (*no gear data yet* / *seen Nd ago*), *All classes* last; the arrow icon shows. After `/reload`
      it is back on your character.
    - Rows, one per slot for the spec, one word each: star + *Maxed* (green, best enchant on), *No item*,
      then by the logged-in Enchanting: *Learn it*, *At N* (too early), *Enchant now* (empty slot)
      or *Upgrade now* (any other enchant, e.g. a low-level +3 Stamina). Without Enchanting: *Empty*
      or *Upgrade*. An alt without saved gear shows *Known* / *Learn it* / *At N*. Off-Hand Wisdom
      reads *Maxed* with any enchant. A Rogue has no Off Hand row. Hover = tooltip with *Best for*,
      then *Gear:* and *Formula:* lines; click pins the source NPC; shift-click links.
    - *All classes* grid: class icons across, slots down; known bright, learn-now dimmer,
      too-early dark; your class column highlighted; `+N` where specs disagree; *Most wanted you
      don't know:* icons below (none without Enchanting).
    - Mooncloth tile (Tailoring): READY (green) or *ready in 2d 4h* with *4-day cooldown*; *Used by:*
      recipe icons with tooltips; alt tailors in class colour with their state; prices with
      Auctionator data; a tailor without Mooncloth sees only the *Learn:* line, Qia click pins the map.
    - Crafts and patterns tables: columns line up, profit right-aligned green/red, skill dim above
      yours, hover shows the why line, Known in green; German text still fits.
    - Non-enchanter (Tailoring 250+): card shows gear words only, grid at full brightness, no Most
      wanted line; Mooncloth tile with no alts shows only you.
    - On your own character, *Enchant now* / *Upgrade now* are buttons (mats in bags; else the row
      says *Need mats* and the tooltip lists them). Enchanting closed: first click opens it and says
      *click again*; next click enchants that equipped slot (an upgrade shows the game's replace
      confirmation). The row turns Maxed within ~2 s. In combat: *In combat*, nothing cast. An alt's
      view shows the words as plain text.
    - Data checks in game: `/dump GetInventoryItemLink("player", slot)` on enchanted gear and compare
      the enchant ID in the link with `effect` in `Data/BestEnchants.lua` for 20017 (shield stamina,
      1886), 20020 (boots stamina, 929) and 20023 (boots agility, 1887); whether Robe of the Archmage
      uses Mooncloth on Forever; the 5th return of `/dump GetTalentTabInfo(1)` is points spent (if
      not, specs always read as no talents); `GetSpellInfo` resolves 1219587, 1248640 and 1219579;
      Merchant's Favor quartermaster location, Meilosh's reputation level, the AH-only formulas.
13. **Locale**: `/dusty locale deDE`, `/reload`: German texts, no clipped buttons, binding name in
    German; `/dusty locale auto` to go back.
14. **Thread Radar** (Tailoring learned, a cloth step not yet at the trainer cap):
    - Enemy nameplates of cloth-dropping mobs show a cloth icon: bright while your path needs that cloth
      up to the trainer cap, dim gold when you have enough and it only sells. Critters show none.
    - Plates are recycled while you move through a camp: icons follow the right mob, none stay behind.
    - Pulling and fighting a pack: no Lua error, no taint messages, icons keep working after combat.
    - Without Tailoring: no icons at all.
    - Settings > *Thread Radar* unticked: icons vanish at once; ticked: they come back; it keeps its
      state after `/reload`.
    - Target tooltip has the cloth line (percent, or *seen* for a learned mob).
    - Footer shows `+N cloth` after looting cloth; buying it at the AH or taking it from the mail does
      not count.
    - Loot a mob that wasn't in the data and drops cloth: next to its siblings it now shows the icon.
15. **Quest reward oracle**:
    - Turn in a quest with 2-4 choices: each has a short line under its name, one has a star, and nothing
      overlaps the item name or RXPGuides' icons. The star looks like a star (else switch the texture to
      `Interface\\RAIDFRAME\\ReadyCheck-Ready`).
    - A quest with a single reward shows nothing.
    - The quest log shows no leftover badges.
    - Settings > item tooltips off: no badges at all.
    - `/dusty locale deDE` and `frFR`: the line still fits under the name.
    - `/dusty oracle` plus shift-clicked items: try 3 greens, a green and a potion, and a character
      without Enchanting.

## Updating game data

All game knowledge is in `Data/`. No logic changes needed for most updates.

- **A leveling step changed**: edit `Data/Tailoring.lua` or `Data/Enchanting.lua`. Keep `from`/`to`
  contiguous, `count` = the guide's craft count, `mats` = per-craft amounts.
- **New item**: add its ID and English name to `ns.ITEM_NAMES` in `Data/Items.lua`, and a
  `ns.SOURCES` line if it is a reagent (`vendor = true` for vendor-only supplies).
- **Trainer / vendor**: `Data/Places.lua`. Faction code is `"H"`, `"A"` or `"N"` (both). Then
  regenerate the map positions (needs the QuestieDB addon installed in the game):
  `powershell -ExecutionPolicy Bypass -File tools\extract-npc-coords.ps1`. It rewrites
  `Data/Coords.lua` and lists NPCs it couldn't place. Supply NPCs that only appear in texts go in the
  script's `$extra` list.
- **Disenchant table**: `Data/Disenchant.lua`. Rows are by *required* level.
- **Best enchants** (`Data/BestEnchants.lua`): re-copy Timesaver's table
  (https://timesaver.gg/tools/wow-forever/bis/enchants) into `ns.BEST_ENCHANTS` and update
  `ns.BEST_ENCHANTS_DATE`. For any new spell, add its source to `ns.BEST_FORMULAS` (Wowhead Forever) and
  the slot to `Data/EnchantSlots.lua`. Forever has 7-digit spell IDs: ID checks must allow them.
- IDs: look them up on `https://www.wowhead.com/forever/` (Forever has its own new IDs, e.g.
  Mote of Magic 247786, Runecloth Cuffs 254123). The AtlasLoot data in the game folder
  (`AtlasLootContinued/Data/Profession.lua`) maps recipe spell -> crafted item and is a good
  cross-check.

Source guides: wow-professions.com `/forever/enchanting-leveling-guide`,
`/forever/tailoring-leveling-guide`, `/forever/disenchanting-guide`, `/forever/enchanting-trainers`,
`/forever/tailoring-trainers`.

## Releasing

1. Add the new version's section at the top of `CHANGELOG.md` (it becomes the CurseForge changelog).
2. Commit, then tag and push: `git tag v1.0.1` then `git push origin main --tags`.
3. CurseForge packages and publishes the tag automatically; GitHub Actions attaches the same zip to a
   GitHub Release (see [PUBLISHING.md](PUBLISHING.md)).

The toc's `## Version:` is `@project-version@` and is filled in from the tag: never edit it by hand.

If the game updates its Interface number, change `## Interface:` in the toc (find the current one in
any recently updated Forever addon's `.toc`, or `/dump select(4, GetBuildInfo())` in game).
