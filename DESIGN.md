# Design record

## The user's decisions (December 30, 2026)

- The loop: pick regrowing berries into cartons; 24 cartons to a shallow box; boxes stacked 4 high, 12 stacks on
  a full cart; a horse pulls it several miles to market; stock the stall, sell to customers; do it all again.
- The box games' 3D look. One kind of berry. No ending, only running totals.
- One press is one handful, 4 to a carton at first, down to 1 with upgrades.
- The box is set on the ground near the bushes, filled there, and moved as they run bare.
- The cart must be full to leave. It starts at 3 stacks and grows by a row of 3, up to 12.
- The drive is in real time at a horse's real speed, both ways.
- Every order is handed over by the player at a fixed price. Market lasts until sold out.
- Money buys upkeep (cartons, boxes, feed, rent) and upgrades (bushes and picking, horse and cart, helpers, the
  stall). The player cannot go broke.
- Bushes grow and helpers work even with the page closed.

## Provisional (the agent's choices, December 30, 2026)

- Road 5 miles; walk 4 and trot 8 mph, up to 7 and 14 with better horses. The cart does not move while the page
  is closed.
- 12 bushes, up to 36. A ripe bush fills 3 cartons; one carton's worth grows back in 60 s (13 s with all compost).
- Boxes come from the shed with their 24 empty cartons in them. Putting a full carton in takes out the next empty.
- $3 a carton. A box and its cartons $5 ($1 and $4); feed $5 and rent $10 a cart row, charged on leaving and
  arriving. The farm starts with a full load of supplies and $20.
- **Never stuck:** `reserve()` is what the next load still costs; the shop refuses any purchase that would leave
  less. A test buys at random 400 times over to check it.
- **Never shut in (December 31, 2026, from the user's finding):** a box cannot be set down where it would cut the
  open ground in two (`blocks_way()`), such as the lane between the bushes. Checked for the longest cart too.
- Orders are 1 to 4 cartons, up to 3 to 6; an armful is 6. Nobody loses patience.
- Helpers are paid once. Pickers use the farm's own bushes and boxes and leave full boxes on the PACKED pile; the
  loader moves those to the cart; the stall hand unpacks and serves.
- An absence counts for at most 7 days.
- Upgrade prices, colours, sounds, the look of everything.
