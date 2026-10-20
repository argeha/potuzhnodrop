# Assurance release QA — 20 October 2026

Scope: approved checklist items 3 (privacy/legal), 5 (navigation), 6 (save reliability), 7 (mobile/accessibility). No age, reward, odds or game-rule changes.

## Verified

- Full `npm run check`, including existing inventory/royale/Case Battle/arena/pass/reward regression suites and new save-race, accessibility and privacy-disclosure checks.
- Real Worker with disposable storage: concurrent Steam saves against one revision accept one write and reject the stale write; reload sees the accepted value. No production game transactions used.
- Actual client background pull: delayed reply is ignored after a new local edit, a completed autosave version change, an identity change or an active game round.
- Browser QA at widths 320, 375 and 430: cases, upgrader and profile have no outer horizontal overflow. Populated synthetic inventory checked separately; all three footer actions remain in their cards and measure at least 44×44 px. Below 360 px the inventory uses one column; wider phones keep two.
- Mobile menu scrolls above the bottom dock. Menus close on same-page navigation and Escape, with focus returned on Escape. Existing modal focus containment remains in place.
- 320 px settings modal stays inside the viewport; inner content scrolls with the close control accessible. Preference survives reload. Reduced motion + Full still displays the 14-item live-feed policy; it does not force Lite.
- German settings and privacy text checked; operator name and email remain unchanged. All new static text is covered in five language catalogs.
- 1440 px desktop grouped navigation fits between branding and account controls without overlap. All original routes remain reachable, plus a direct statistics entry.
- No browser JavaScript errors observed in the isolated preview.
- Local AdSense tests: unknown consent does not initialise slots, normal refusal remains delegated to Google without invented acceptance, revocation uses the documented callback queue, ads remain excluded from native/phone previews, and failure leaves the game usable. No live ad impressions or consent choices generated for QA.

## Limits / still open

This is targeted regression testing, not a penetration test, real-device Android benchmark or legal certification. Real regional CMP delivery/account configuration was not verified by consenting on the live site. See `legal-review-open.md` for missing Impressum/address information, contractual transfer/log settings and remaining retention/attribution review.
