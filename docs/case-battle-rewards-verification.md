# Case Battle rewards — 2026-10-25

Release: `7.9.0-battle-rewards.1`.

- Settlement awards each participant 30 XP per own opened case, including
  losses. The existing prestige multiplier applies. The current PASS receives
  the same gain up to its existing cap. Credit and the completion receipt are
  in one storage transaction; retries and concurrent settlement cannot reissue
  XP. Waiting/cancelled rooms receive none. Past completed battles are unchanged.
- Four Battle-only mixed cases use the existing real skin catalogue: Urban Mix,
  Blade Signal, Glove Signal and Elite Mix. Category sampling retains weapons,
  knives and/or gloves. All artwork paths resolve to existing assets. Admin
  visibility controls include the new IDs. Original normal-case definitions
  and drop probabilities are unchanged.
- Existing Battle case prices still use their original calibration. Battle
  weights move from `[58,25,12,3.5,1,.5]` to `[56,25,13,4,1.3,.7]` across the
  existing price bands, with a blend limiting all-wear expected return to 96%
  where the existing admin price permits it. The actual weights are published
  by the same API that supplies the server draw pool. Existing rooms retain
  their own pool and odds, including in preview requests.
- Sell-all appears in both inventory surfaces. It ignores inventory filters,
  skips protected/ineligible/unpriced items and confirms the exact total at
  the existing 90% sale rate. All snapshots are revalidated before mutation;
  cancellation, new locks, changed prices or active rounds prevent a sale.
  Quotes and validation use ID maps. Large confirmations preview 40 items,
  explicitly identifying the complete count and total being sold.

Verification:

- Full `npm run check`, including existing game/economy/save regressions.
- Additional fixtures cover prestige/PASS caps, winning and losing XP,
  concurrent settlement, forged client XP, refunds, snapshot odds, all mixed
  categories, normalized probabilities and matching published draw weights.
- Inventory fixtures cover filter-independent sell-all, cancellation, new
  locks, double confirmation, a 1,000-item quote and an active Battle lock.
- Isolated browser QA uses `scripts/serve-case-battle-rewards-qa.mjs` and a public
  catalogue JSON. No live account, battle, sale or balance is changed. A losing
  fixture player received 30 XP in the profile and battle history. Selling
  three fixture items credited 103.95 virtual coins locally and retained the
  protected item. The 320 px dialog and mixed case cards had no page overflow.
- The public 960-skin catalogue produced 18 Battle cases; all 14 previous
  prices matched the pre-release public catalogue. The four new cases had
  positive knife/glove probabilities and totals of 100% within float tolerance.

Browser evidence lives in the task visualization directory:
`case-battle-xp-qa.png`, `inventory-sell-all-mobile-qa.png`,
`case-battle-mixed-mobile-qa.png`.
