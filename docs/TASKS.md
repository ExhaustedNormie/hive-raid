# Tasks

The only backlog. One ticket per Claude Code session. Tick a box and add one line on what changed. Hours are budgets, not targets: when a ticket runs 50% over, stop and cut scope.

Launch: Saturday 2027-01-16. Feature freeze: Wednesday 2027-01-13.

## Week 1 (Dec 14 to 20): logic proven, ugly build live on phones

- [x] W1-0 Core scaffold: level, rules, state, solver, generator, daily seed, tests, placeholder scene. (Done in the planning session; 1179 checks green on Godot 4.7.2.)
- [x] W1-1 (1.0 h) Repo + Pages. Create the repo, push, enable Pages from GitHub Actions, point exhaustednormie.com at it, enforce HTTPS. Exit: the placeholder raid loads at the real URL. 
    - Done: Pages on exhaustednormie.com via Actions; Namecheap A/AAAA/www CNAME, domain verified, HTTPS enforced. Size is 10 MB, content-encoding is gzip.
- [x] W1-2 (1.0 h) Phone smoke test. iPhone Safari, Android Chrome, and the YouTube in-app browser (tap the link from your channel page inside the YouTube app). Record for each: loads yes/no, seconds to first frame on mobile data, taps register, "generate + solve" ms from the footer, same raid on all devices. Confirm in desktop DevTools that `index.wasm` arrives with `content-encoding: gzip`. 
    - Status 14 Dec. 2026 (relevant to both tasks `W1-1` and `W1-2`): Core logic, tests, placeholder scene and web export are in the repo.
    - One commit (976e8ad) is pushed to github.com/ExhaustedNormie/hive-raid, and local and remote are in sync.
    - The site deploys from GitHub Actions to exhaustednormie.github.io/hive-raid/; and after completing W1-1, it runs through the custom domain at exhaustednormie.com. 
    - On https://exhaustednormie.github.io/hive-raid/, index.wasm gives 10'255 kB and `gzip` as `Content-Encoding`. Confirmed for deksktop DevTools on Opera. This is superseeded by the point in W1-1, where we get similar results from the custom domain.
    - Test on computer Opera browser, using developer tools, it comes out to 1.13 seconds. Taps work.
    - Tested on iPhone Safari, and it takes maybe 3-4 seconds to load. Probably wifi connection doesn't help. Taps work. If I reload page, under 2 seconds, but not sure if it is because it connects to my wifi or my cell network.
    - Done 16 Dec: on mobile data, raid #31 on every device, taps OK, gen + solve 11-12 ms (budget 50). iPhone Safari, 5G, private tab: 3.34 s first visit, 2.42 s second. YouTube link on iPhone opens Chrome, not an in-app browser: 15.0 s first, 9.18 s second (both private tabs, so probably both cold). Android untested (Galaxy S4 mini too old, fails TLS), moved to W2-4. gzip confirmed under W1-1.
    - Recheck 16 Dec: iPhone Chrome typed URL, normal tab: 6.0 s, then 7.45 s. From YouTube again: 8.5 s. Chrome on iOS is consistently about 2-3x slower than Safari for the same build; not fixable from our side.
    - Recheck 16 Dec: YouTube app set to open links in Safari (YouTube's own setting). Normal Safari tab, cold cache, 5G: 13.74 s, then 7.37, 6.58, 4.70 s as the cache warmed. First-visit time is mostly the mobile signal; the floor is about 2.4 s (warm Safari).
- [ ] W1-3 (2.0 h) Play 20 generated raids with `tools/daily_tool.gd --verbose` and the placeholder scene. Write down what feels dull or unfair. Tune the constants at the top of `core/raid_generator.gd`, bump `GEN_VERSION`, re-record the golden test.
- [ ] W1-4 (1.5 h) Daily loader: `game/` loads `data/daily/<date>.json` when it exists and falls back to the generator. Bake launch day + 30 days. Test: every baked file validates and its `max_score` matches the solver.
- [ ] W1-5 (1.0 h) Save: first-run-of-the-day result and streak in `user://save.json`, with a pure `core/` function for "what does a finished run do to the streak". Missing or corrupt save = fresh start.
- [ ] W1-6 (1.5 h) Buffer. If unused: start W2-1.
    - Question: add a branded loading screen to the HTML shell (1.0 h)? The 10 MB gzipped engine wasm cannot shrink, so the first load can only be made to feel intentional. Desktop first load is 1.13 s on 250 Mbit; on a phone it felt 1 to 2 s slower than wanted. Decide after the W1-2 mobile-data numbers (first and second visit). If yes, it takes 1.0 h of this buffer.

## Week 2 (Dec 21 to 27): the whole daily loop on placeholder shapes

- [ ] W2-1 (3.0 h) Raid screen: tower view from `RaidLevel.cells`, tap to move with a tween along `RaidState.path_to`, HUD (Power, armor, key), floating number on every Power change.
- [ ] W2-1b (0.75 h) Room readability on placeholders. Enemies and the boss show their number with a "beat >N" marker, pickups show their sign (+15, ×2), traps show theirs (−20, ÷2), DOOR/KEY unchanged. One-line legend under the HUD until the first enemy kill. Tapping a frontier room shows "Power 10 → 15" (or "DIES") from `RaidState.preview` before the Marine moves; a second tap confirms. Exit: someone who has never seen the game gets through raid #-32 without asking which colors are safe, and dies only on purpose.
- [ ] W2-2 (2.5 h) End screen: score %, Share (Web Share API, clipboard fallback), streak, countdown to the next raid, retry marked "unranked".
- [ ] W2-3 (1.5 h) Locked "Endless" button on the end screen that opens the unlock sheet (code field + "Join free on Patreon" link). No unlock logic yet.
- [ ] W2-4 (1.0 h) Phone pass on the real URL. Fix the worst thing.
    - Carried from W1-2: Android Chrome on mobile data, first and second visit (borrow a phone from the last 3-4 years).

## Week 3 (Dec 28 to Jan 3): art, juice, first Shorts

- [ ] W3-1 (0.5 h) Buy or download one isometric asset pack and one SFX pack. Check both licences allow commercial web use.
- [ ] W3-2 (3.0 h) Skin the tower: room, walkway, stairs, one sprite per room kind, the Marine. Layout stays driven by `cells`.
- [ ] W3-3 (1.5 h) Juice: hit-stop on kills, screen shake on boss and death, number pop, six SFX. Audio only after the first tap.
- [ ] W3-4 (3.0 h) Shorts: record raw gameplay of 5 raids, cut 3 Shorts (hook devlog, "the x2 trap", "before / after"), domain burned in for the full length. Schedule, do not post yet.

## Week 4 (Jan 4 to 10): members and soft launch

- [ ] W4-1 (2.0 h) Member unlock: salted SHA-256 code check against `data/members.json`, `?code=` deep link, unlock stored in `user://`. Unlocks Endless.
- [ ] W4-2 (1.5 h) Endless mode (generator with a fresh seed per raid) and Archive (list of baked past days).
- [ ] W4-3 (1.0 h) One cosmetic skin (palette swap) behind the unlock. Vote tally read from `data/vote.json` and shown on the end screen.
- [ ] W4-4 (2.0 h) Patreon page: free tier on, $3 and $10 tiers, first three posts, January code post. Ko-fi link.
- [ ] W4-5 (1.5 h) Soft launch to 10 people. Post Short #1. Log every confusion.

## Week 5 (Jan 11 to 16): harden and launch

- [ ] W5-1 (2.5 h) Fix the top five soft-launch problems. Nothing new after Jan 13.
- [ ] W5-2 (1.5 h) Device matrix again on the real URL. Page title, description, share image, favicon, page counter.
- [ ] W5-3 (1.5 h) Launch Short + two more cut and scheduled. Channel profile link set.
- [ ] W5-4 (1.0 h) Jan 15: bake check for Jan 16 to Feb 15, final deploy, tag `v0.1`.
- [ ] W5-5 (1.5 h) Jan 16: launch posts (Short, Patreon, wherever you already are). Watch the counter, answer comments.

## Cut list, in order, when a week overruns

1. Cosmetic skin (W4-3)
2. Archive (half of W4-2)
3. Stairs and tier art; ship a flat tower (part of W3-2)
4. Armor (set `ARMOR_CHANCE_PCT` to 0)
5. Vote tally on the end screen

## Questions

(Claude Code: add blocked or out-of-scope items here instead of building them.)
