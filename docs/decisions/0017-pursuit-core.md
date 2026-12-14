# ADR-0017: New core — "Persecución" (fast, real-time pursuit)

- **Status:** Superseded by ADR-0019 — 2026-12-13 (accepted 2026-12-07)

## Context
Owner's verdict after playing: the game is not fun. Asked what bores them, they ticked every option: too much text to read, no tension, guessing is either trivial or luck, everything repeats. Targets they chose: casual teens/adults, **2–4 minute cases**, portrait one-thumb play, geography as half of the fun (recognising clues fast) and half action, rebuild the core (the current detective loop is replaced), hooks: records and stars, daily case, collection, endless mode. Fugitive mode stays as it is for now and is rebuilt on this engine later.

Diagnosis of the old loop: 10–30 minute cases built on reading paragraphs; the key decision was trivia (obvious if you know, a coin flip among four countries if you don't); time was abstract "hours"; the thief was text; mini-games were chores repeated every city; the corkboard was bookkeeping; nothing rewarded skill or brought you back.

## Decision
A case is a **real-time chase** through 3–10 cities, then an **arrest**. Little text: clues are cards of one to three words or pictures.

### A round (one city → the next)
- **Clue cards appear over time**: t = 0 the street photo of the destination, **pixelated, sharpening** over 10 s; t = 2.5 s an info card (language, currency or continent — whichever tells the options apart best without giving it away); t = 5 s the **flag**; t = 7.5 s the **landmark** (the give-away).
- **Four destinations** (city + country) in a 2×2 grid at the thumb. Tap one at any time.
  - Right: flight to that city (≈1 s). The faster, the bigger the jump towards the thief and the score.
  - Wrong: shake, the option is struck out, the thief gains ground, the combo resets. The round goes on with the rest (no dead ends).
- **Distractors** get closer as the campaign goes on: level 1 other continents, level 2 some on the same continent, level 3 same continent and similar language/currency.

### The thief's distance (the tension)
- `d` from 0 (caught) to 100 (escaped), shown as two figures on a road at the top. The thief **pulls away in real time** while you look at clues: `d += v·dt` (only while a round is running; paused during flights, mini-games and the pause menu).
- Right answer at time t: `d -= clamp(30 − 2.2·t, 8, 30)`. Wrong: `d += 12`.
- `d ≥ 100`: the thief escaped, case lost. `d ≤ 0`: caught early: straight to the arrest with every feature in sight, +400 per city skipped (what a fast answer earns).
- Start `d0 = 40` (30 in cases 1–3). Speed `v = 2.2 + 0.13·(case − 1)` per second (2.6 → 4.0); the first three cases teach the game: 1.7, 1.9, 2.1.
- Balance target: answering at ~4 s closes ~10 per city, ~6 s holds level, ~8 s loses ~11 per city.

### Score
- Right answer: `(100 + round(300·max(0, 1 − t/8))) × combo`, combo = 1, 1.5, 2, 2.5, 3 (cap) for consecutive right answers; "¡Perfecto!" under 2.5 s.
- Sighting won +150; arrest +300 + 30 per second left.
- Stars: 1 = caught, 2 = score ≥ 250 per city, 3 = score ≥ 500 per city.
- Calibrated with bots (`tests/pursuit_tests.gd`): a fast player (answers at 3 s) wins all 15 cases with 3 stars; an average one (5.5 s, a mistake every third city) wins 13 of 15, mostly with 2 stars, and loses the last two; a slow, careless one (8.5 s, a mistake every other city, loses sightings) wins the first three and loses all of cases 7–15. Endless: an average player lasts about 18 cities.

### Who is it (replaces the corkboard)
- Suspects have **visible features**: mark (glasses, scar, red scarf, tattoo, gold ring — now drawn as a hand with a big ring), hat, hair colour, long hair / bald, coat colour. Only colours that are easy to tell apart are ever named (blonde, grey, red hair; green, orange, light-blue, pink coat). Every suspect has at least two.
- At the start a witness gives one feature. In ⅓ and ⅔ of the route the thief is **sighted** (the window mini-game: tap them three times): winning reveals another feature and closes `d` by 10.
- **Arrest**: six suspects; tap the one with the features you know, against a clock of `clamp(12 − d/12, 5, 12)` s. Wrong tap: −2 s. Generated so that all three features point to exactly one suspect, and the first feature alone fits two or three (sightings matter).

### Modes and hooks
- **Campaign**: the 15 cases (same routes, gangs and culprits), unlocked in order, best score and stars per case.
- **Daily case**: seeded by the date, 6 cities, same for everyone; streak of consecutive days won.
- **Endless**: random cities, the thief speeds up each city (`v = 2.4 + 0.1·n`), distractors get closer; a sighting every 4 cities; score until the thief escapes; best score.
- **Collection**: a postcard (street photo) for each city reached; a card for each thief arrested.
- **Juice**: count-ups, combo badge, shake and red flash on mistakes, haptics on phones, whoosh flights, siren when the thief is about to escape, confetti on arrest.

### Onboarding
First case with three one-line hints (look at the clues → tap the destination, faster = closer → tap the thief with what you saw); the clock waits on the first hint. *How to play* becomes three pictures.

### Layout
Portrait, one thumb: score/combo bar, the road with both figures, the clue cards, the 2×2 destinations at the bottom. PC: the same column next to a globe that follows the chase. Every screen fits without scrolling (ADR-0016).

## Consequences
- The old detective loop (sources, travel by globe, corkboard, gear, events) is no longer reachable from the menu; its code stays until the fugitive mode moves to the new engine, then it is removed.
- Logic in `core/pursuit.gd` (engine-agnostic, testable with bots); visible features in `core/looks.gd`, shared with the portraits.
