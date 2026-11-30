# BETA DAY: the owner's checklist for the public 16+ beta

Click-by-click, in order, for the owner (agents never publish or touch account settings, `AGENTS.md`). Budget: about 60–90 minutes, spread over two sittings because the age check and the account age can't be rushed. Tick each box; anything that fails goes on the board in the one-line format from `docs/LAUNCH.md` §2.

Written Nov 30, 2026 by Claude from the Creator Hub docs (links at the bottom). Roblox renames these menus often: if a label doesn't match, look for the closest one and tell an agent so this file gets fixed.

## Part 1: do today, whatever state the game is in (~15 min)

- [ ] **Account standing.** The publishing account must be in good standing and at least 2 days old.
- [ ] **Developer age check** (facial age estimation or ID): Creator Hub → account settings → age verification. It can take a while to process, so start it first.
- [ ] **2-Step Verification on** (Roblox settings → Security). It isn't needed for 16+, but Kids & Select requires it later, and it protects the account that will hold the earnings.

## Part 2: the isolated test experience (~20 min, before the mini test)

The mini test (`docs/PLAN.md` → Release bars) must run in a **separate experience**, not a second place inside the production game, so test saves never mix with real players' saves. DataStores are per experience.

- [ ] Get the build: either `bash scripts/check.sh` then open `build/game.rbxl`, or open the release-candidate `.rbxl` an agent posted on the board (check that its commit matches the board's).
- [ ] In Studio: **File → Publish to Roblox As… → Create new experience**, named something obvious like `GWR TEST — do not promote`.
- [ ] **Game Settings → Security → Enable Studio Access to API Services**: on. Saves (ProfileStore) don't work in Studio without it.
- [ ] Creator Hub → the test experience → **Audience → Maturity & Compliance**: answer the questionnaire (an unrated experience can't be played). Answer truthfully for what's in the build (a shop sim with no violence, gambling or paid random items).
- [ ] Set it playable for your testers, then run the mini test: join → Start Solo → first sale → buy the Oversized Teddy line → leave → rejoin (Bucks and stock intact) → co-op (`Start with a Partner` → friend presses **Help out** → wrap one → host's Bucks went up → both rejoin). Zero lost progress, or it doesn't ship.

## Part 3: the production experience (~30 min, beta day)

- [ ] **Title** decided (`docs/LAUNCH.md` §4) and used everywhere: the experience name, the clips, the Share Link names.
- [ ] In Studio, with the build that passed the mini test: **File → Publish to Roblox As… → Create new experience** with the final title. This one is production from now on, and every later publish goes to it.
- [ ] Creator Hub → the experience → **Audience → Maturity & Compliance**: same answers as the test experience. With the first question answered **No** (no restricted content), the game is released to age-checked 16+ players, which is the beta.
- [ ] **Server size: 6 players.** Creator Hub → the experience → **Places** → the start place → server size (or Studio → Game Settings → Places): set **Max Players = 6**. Holly Lane has 6 shop plots; a 7th player gets a shop in an overflow row behind the street, which works but looks broken on camera. Do the same on the test experience. Check the value rather than trusting the default.
- [ ] **Icon:** square, **512×512** PNG. A close-up of a wrapped gift with a bow reads at phone size; no small text. Options in `assets/marketing/`: `icon.png`, `icon-bow.png` and `icon-festive.png`.
- [ ] **Thumbnails:** 16:9, **1920×1080**. Upload **several** rather than choosing one. Roblox's **Thumbnail Personalization** (Creator Hub → Creations → Places → Thumbnails → Home Page tab) tests about five and shows each audience segment the one that works best for it, within hours ([DevForum](https://devforum.roblox.com/t/live-now-personalize-your-thumbnails-to-attract-more-users/3257233)). Ready now in `assets/marketing/`: `thumbnail.png` (the teddy mid-wrap, plain shop), `thumbnail-festive.png` (the same with string lights, a lit tree and holiday dressing) and `thumbnail-festive-bow.png` (the finished parcel). All are placeholder art. Don't restart the test too soon, per Roblox staff ([tips](https://devforum.roblox.com/t/5-tips-from-roblox-staff-to-get-the-most-out-of-thumbnail-personalization/3471689)).
- [ ] Description: two lines saying what you do ("Inherit a Christmas gift shop. Stock, wrap, pay back the bank before Dec 26, or go bankrupt and start stronger."), plus "Solo or with a friend".
- [ ] Genre: the closest simulation/tycoon option.
- [ ] **Audience Reach tab:** note the current Highly Engaged Player threshold and the 60-day window start (`docs/LAUNCH.md` §5), and post both on the board.
- [ ] **Make it public.**
- [ ] **Share Links:** Creator Hub → Creations → **Share Links** → Create link, **one per channel** (TikTok, YouTube Shorts, each community you post in), each named for its channel. Paste them into `docs/CLIPS.md` or the board so agents can read the results on the Acquisition page later.
- [ ] Join the live game once from a phone, and once from the Share Link, to see it the way players will.
- [ ] Post clip 1 (`docs/CLIPS.md`).

## Part 4: the first 48 hours (~10 min a day)

- [ ] Creator Hub → **Analytics**: the onboarding funnel (`Config/Shop.Funnel`, 10 steps) and `PlayerRejoined`. Screenshot it daily and drop it on the board; agents fix the first step where most players stop.
- [ ] **Audience Reach**: the qualifying-player count.
- [ ] Error reports in the developer console (in game: F9 → Server). Copy any red errors to the board.

## Not on beta day

- **Passes:** checkout stays off until the lineup is approved (`docs/OFFERS-PROPOSAL.md`, decision by Dec 10).
- **Kids & Select fee, expedited review, ads:** none for the first cohort (`docs/PLAN.md` decision 8).
- **Audio IDs:** sounds stay silent until approved audio IDs replace the `0`s in `src/shared/Config/Sounds.luau`.

## Sources

- [Creator Hub: Roblox Kids and Select (16+ tier requirements)](https://create.roblox.com/docs/production/publishing/kids-and-select)
- [Creator Hub: Content maturity (the questionnaire)](https://create.roblox.com/docs/production/promotion/content-maturity)
- [DevForum: Unrated experiences become unplayable](https://devforum.roblox.com/t/important-updates-unrated-experiences-and-changes-to-experience-pages/3899317)
- [Creator Hub: Thumbnails (16:9, 1920×1080)](https://create.roblox.com/docs/production/publishing/thumbnails)
- [Creator Hub: Experience icons](https://create.roblox.com/docs/production/promotion/game-icons)
- [Creator Hub: Share links](https://create.roblox.com/docs/production/promotion/share-links)
