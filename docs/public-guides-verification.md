# Public guides — 29 October 2026

Release: `7.9.0-public-guides.1`.
Build: `a656cc4ff359`.
Cloudflare Worker version: `040ef895-773a-4caf-a827-b99714182d94`.

The owner's AdSense screenshot reports low-value content. It does not identify
a particular element as the cause, and it is not evidence of a Search Console
manual action. These changes improve real visitor information and access;
they do not promise AdSense approval or a search ranking.

## Published content

- Three original documents: `/about`, `/guide`, `/odds`.
- Complete Ukrainian, English, Polish, Spanish and German versions (15 URLs).
- Static HTML headings, explanations, examples, language links, canonicals and
  hreflang. No login, game acknowledgement or JavaScript required for reading.
- Actual guest-interface screenshots of the catalogue and Case Battle basket.
  No case was opened and no room was created for these images.
- Upgrade calculator matches the existing 90% formula with the existing
  0.5–80% bounds. Repeated attempts are explicitly independent examples, not
  guaranteed rewards. No account, storage, RNG or gameplay API access.
- The initial simulator notice and footer link to all three documents; mobile
  navigation links to the guide and odds. The acknowledgement remains intact.

The existing game layout, server, economy, item pools, drop odds, save format
and Steam identity flow are unchanged. Android's API origin is unchanged.

## Advertising

Website-only desktop rails additionally require a populated regular-case
catalogue or Case Battle lobby. They are hidden on personal/service screens,
in an active battle and behind dialogs. A scoped observer tracks only catalogue
children, lobby visibility and dialog class changes. There is no animation-frame
observer, interval or ad refresh. Returning to a catalogue reuses initialized
units; unfilled units stay hidden. Google's CMP still owns advertising choices,
including refusal. The explicit privacy-revocation link continues to work.

Public documents contain no ad loader or ad slots. They include only the public
account-verification meta tag. Nothing has been resubmitted to AdSense.

## Verification

- `npm run check`: all existing gameplay, save, Steam, reward, inventory,
  performance, accessibility, locale and Android packaging regressions passed.
- `node scripts/test-public-guides.mjs --built`: all 15 pages, genuine image
  format, static content, calculator parity, invalid inputs and display rounding.
- `node scripts/test-web-ads.mjs`: populated/empty contexts, routes, dialogs,
  battle arena, CMP, refusal-compatible gating, revocation and two-request limit.
  The test makes no Google ad requests.
- `node scripts/test-search-visibility.mjs --built`: all final sitemap URLs,
  static canonicals, root brand identity, admin exclusion and old Android origin.
- Browser: calculator changed from 60% to 45% when target changed from 67.5 to
  90 PC; target below input showed an error. At 320 px, controls are 48 px high
  and the document has no horizontal overflow. German overview was checked at
  320 px. Initial notice links are 44 px high inside the existing scrollable panel.

No live-player wager, sale, login, inventory mutation or reward claim was used
to test these changes. Legal-address completion remains separately tracked in
`docs/legal-review-open.md`; these guides are not a legal compliance certificate.

Post-deploy: `node scripts/verify-public-guides.mjs` passed on the custom and
workers.dev domains. All 15 static documents and 8 assets matched the build;
Cloudflare's recognized managed detection footer was excluded from the HTML
comparison without disabling that protection. The live calculator responded
to edits. Existing Case Battle catalogue returned 18 cases (4 mixed), and the
public `/api/steam/avatar?steamId=…` relay returned HTTP 200 image/jpeg.

Policy references consulted:

- https://support.google.com/adsense/answer/10015918
- https://support.google.com/adsense/answer/10502938
- https://support.google.com/publisherpolicies/answer/11035931
- https://support.google.com/webmasters/answer/9044175
