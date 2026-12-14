# ADR-0019: Back to investigation — evidence you find, read and argue with

- **Status:** Accepted — 2026-12-13
- **Supersedes:** ADR-0017 and ADR-0018 (the real-time pursuit is removed).

## Context
Owner's verdict on the pursuit: "No me gusta. Que se dificulte más buscar pistas, que sea más interactivo, no tan dinámico de velocidad. Volvé atrás. Tiene que ser un juego bueno, no una porquería descartable a los 3 días."

Why the pursuit failed: it turned a detective game into a reflex quiz. Clues arrived on their own; the only verb was "tap one of four, fast". Nothing was *found*, nothing was *reasoned*, so there was nothing to master after a few days.

Why the old investigation loop (ADR-0015) also bored the owner: investigating a place *handed out* a sentence (the mini-games were decoration around it); the destination was then picked from the analyst's four countries, so the choice was trivia (obvious if you know the riddle, a coin flip if you don't).

## Decision
Go back to the investigation loop (city map, places, events, gear, objectives, corkboard, arrest), and change the two moments that were hollow:

### 1. Finding evidence is work (the "harder, interactive clue search")
- **The thief's hotel room** (replaces the wiretap reveal). A drawn room with ten places to search (bed, pillow, nightstand, desk, bin, suitcase, wardrobe, coat, bathroom, safe). A few hide something; most hide nothing. You have a limited number of **looks** (5; 6 with the Contact book). Places that hide something show small, honest signs (a paper corner out of a drawer, a half-open zip, a crumpled ball in the bin) that get smaller and paler with the case number: observation, not luck. Some finds need hands:
  - the **notepad** keeps the imprint of what the thief wrote: rub it with the pencil (drag) to read it (this is the old wiretap text clue);
  - a **torn boarding pass**: the two halves show a partial departure time and gate (one or two digits missing) to match against the board.
- **Physical evidence** about the destination, drawn, to be *read* rather than told: a banknote (symbol and amount), a newspaper (its headline in the destination's language and script), a travel guide (continent), a car-rental contract (driving side), a shop receipt (winter or summer clothes in July = hemisphere), a flag sticker (early cases only), the boarding pass.
- **Local traps**: from case 4 the room can also hold things from the city you are in (local money, a local paper). They fit nothing on the board — noticing that is part of the job.
- **The witness at the café** (replaces the contact reveal): a portrait and three questions — *Where did they say they were going?*, *How did they pay?*, *What did they look like?* — and you may ask **two** (three with the Contact book). Answers give the old contact clue, a piece of evidence, or a feature of the thief (for the warrant).
- **Objection**: forged clues (Paper Saints, Glass Serpent, the "plant" reaction) are now a lie you can catch. Present a piece of evidence that contradicts the statement: right → the witness breaks and tells the truth (a clear clue) and you get 1 h back; wrong → 1 h lost.
- **Cameras**: unchanged in this version (street photo with the sighting). A degraded photo explored with a magnifier was considered and left for later.

### 2. The destination is deduced, not guessed
- **Departures board** at the airport (replaces the analyst's four countries): 4 flights in cases 1–3, 5 in 4–9, 6 in 10–15 (one more on sea legs: "port"), each with time, gate and destination. The decoys share facts with the real destination (same currency, language or continent), chosen so that **each piece of evidence alone fits two or more flights (from case 4), and all the evidence of the city together fits only the real one**.
- **Almanac**: tap a flight to see its country's card (flag, language with a sample of its script, currency and symbol, continent, driving side, season in July). Cross out flights (✕) as you rule them out. Your **notebook** shows what you found here, side by side.
- The old text riddles still exist (notepad, witness) for players who know geography: a clear riddle can give it away, a vague one needs the evidence. Knowledge makes you faster; reasoning is always enough.
- No real-time pressure anywhere. The only clock is the case budget in hours (as before).

### Fairness rules (asserted by tests for every case, branch and seed)
- The evidence planned for a trail city (room + witness) identifies the destination among the board's flights; from case 4 each piece alone fits ≥ 2 flights.
- Every planned piece of evidence is findable with the looks/questions available if the player reads the signs (contentful places ≤ looks).
- Local traps never fit the destination's flight unless the fact really matches (they are true facts about the current country).
- Eliminations (Interpol contact, events) only remove decoys.

### Removed
The pursuit core, daily case, endless mode and pursuit collection. Visible-feature portraits (looks) and the drawn flags are kept (flags are used by the almanac and stickers).

## Consequences
- New engine module `core/evidence.gd` (board, items, room, witness plans; deterministic per case); `CaseState` gains board/travel-by-flight, searching, questions and objections.
- New UI: `ui/search_room.gd`, `ui/witness.gd`, `ui/evidence_view.gd`, `ui/departures.gd`; the globe remains for the flight animation on PC.
- Fonts: Noto subsets for Chinese, Japanese, Korean, Arabic, Devanagari and Thai, only the glyphs the newspapers use.
