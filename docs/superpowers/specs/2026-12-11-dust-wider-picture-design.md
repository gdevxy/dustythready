# Disenchant advice: the wider picture (short design)

## Intent
The keep / disenchant / sell / vendor advice should see the whole Enchanting path. A dust needed
later (Illusion Dust while the path is on Vision Dust) is valued against its own need and price,
never converted into today's reagent.

## Goals
- A dust the path still needs (now or later) is judged in that dust. "Sell it and buy the dust"
  still wins when the sale buys more of it at the last Auctionator price (the owner's call);
  otherwise keep (disenchant).
- Bags count as one pile: the need of each dust is reduced by what you hold and by what the
  other bag items will give. Items giving the most of that dust per disenchant claim the need
  first; the rest are judged like dust you no longer need.
- Tooltip, Disenchant tab, Today, Gold and quest rewards read the same plan and agree.
- Reason text: "40 Illusion Dust needed at 285." / "40 Vision Dust needed now."

## Non-goals
Discounting later needs by distance; changing the AH cut, old-price handling or the sell-and-buy check.

## Approaches
- Always keep later dust: rejected by the owner (buy at today's price when it's worth it).
- Discount later needs: more complex, harder to explain.
- Picked: judge each path dust in itself, plus a shared bag-pile plan.

## Design
- `ns.DustPlan(snap)` (UI/TabDisenchant.lua, cached until bags/prices refresh): bag candidates
  (disenchantable, not ignored), per dust need = RemainingNeed - Count, allocation by yield.
  Items whose sale beats disenchanting (same comparison as the advice) don't count toward the pile.
  Per bag slot: claimed dust or nil. Per dust: what the whole pile will give.
- `DESellChoice` gains an optional bag/slot; bag items use their slot claim, others (tooltip on a
  bag item without slot uses its link; AH/quest items) need what the pile leaves uncovered.
- Tooltip: no "Vendor price buys ~N [current dust]" line on an item whose dust the path needs.
- Quest rewards: a reward feeding a path dust is counted in that dust at its own price.
- `ns.DustNeedWhen(id, skill)`: the `from` of the first remaining step using it, or "now".
</content>
</invoke>
<invoke name="Skill">
<parameter name="skill">superpowers:writing-plans