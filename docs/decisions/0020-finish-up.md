# ADR-0020: Finishing the investigation update — magnifier, daily case, endless run, collection, fugitive on the evidence engine, Windows build

- **Status:** Accepted — 2026-12-19
- **Builds on:** ADR-0019 (investigation core). Brings back the three "return tomorrow" features that ADR-0019 removed together with the pursuit, rebuilt on the investigation loop.

## Context
After the investigation update the owner asked: "Todo lo que te quedó por mejorar, hacelo." The leftovers listed at the time were:
- the cameras were the only source still handing out a clue with no work (the magnifier was postponed);
- the fugitive mode still ran on the old map-and-pin loop;
- the daily case, the endless mode and the collection had gone away with the pursuit;
- a WebGL 2 error in English when the browser has the graphics card disabled (the owner hit it on an old notebook), and no build that does not depend on the browser.

The constraint from the owner's last feedback still holds: no speed or reflex mechanics. Everything below is turn-based; the only clock is the case budget in hours.

## Decision

### 1. Cameras: the magnifier
The camera photo arrives **degraded** (pixelated). You drag a magnifier over it: inside the lens the photo is sharp. Once you have looked at enough of it (45% of the photo) the sighting is confirmed and the photo turns fully sharp. A small detail is hidden somewhere in the photo; finding it with the lens (a gold ring pulses when you pass over it) is the bonus (the clue costs one hour less), instead of the old "be fast" bonus. There is no timer bar. The cash-sorting variant also dropped its clock: its bonus is now "no mistakes".

### 2. Daily case
- One case per day, **the same for everyone**: the route, culprit, evidence and board are seeded from the date.
- Its difficulty follows the weekday (Monday = case 4 template … Sunday = case 12 template), so it is never a tutorial-level case.
- It is generated from the template case of that number (gang, twists, gear rules, budget adjusted to the new route's flights) with a random route of the same length and a culprit that is unique by traits.
- Results count a **streak of consecutive days**. Opens after solving case 3.

### 3. Endless run
Generated cases one after the other: level 1 uses the case 3 template, each solved case moves one template up (capped at 15). The run ends at the first failed case; the record is the number of cases solved in a row. No time pressure is added: the difficulty is the case's own (more flights on the board, ambiguous evidence, gang tricks).

### 4. Collection
- **Postcards**: one for every city you reach on the trail (all 42 cities), shown with the city photo; missing ones are blank cards.
- **Thieves**: every suspect you arrested, shown as a portrait; missing ones are silhouettes.
- Filled by campaign, daily and endless cases.

### 5. Fugitive on the evidence engine
The fugitive mode keeps its idea (you are the thief, the inspector follows the trail you leave) and now uses the same evidence as the detective:
- **"The gang's package"** (2 h) replaces the coded message and the map: physical evidence about your next safe house (banknote, newspaper, travel guide, car rental…), shown with the same drawn cards the detective reads.
- You fly from a **departures board** with the same almanac. You must deduce which flight leads to the safe house; a wrong flight costs hours and lead.
- The package is also a **trace**: if you leave without cleaning the room, the inspector arrives 4 h sooner.
- The old actions (clean the room, lay a decoy) stay.

### 6. When WebGL 2 is off
- The web build checks for WebGL 2 before the engine starts. If it is missing, it shows a full-page notice (Spanish or English, by the browser language) with the steps that fix it: quit the browser completely, turn on hardware acceleration, choose the high-performance graphics card, update the driver, check chrome://gpu. The notice also links the Windows download.
- **Windows build**: CI exports a single-file `GeoDetective.exe` (the game data is embedded) and publishes it zipped next to the web build (`GeoDetective-Windows.zip`) and as a workflow artifact. It uses the same compatibility renderer: OpenGL 3.3, with Godot's fallback to Direct3D 11 through ANGLE. A very old graphics card may still not run it.

### 7. Old "pin" texts removed
The briefing chip "pin margin", "your pin was X km off" and "average precision" belonged to the old globe-pin travel. Stars and the summary now talk about wrong flights.

## Tests
- `run_tests.gd`: magnifier variant; generated cases are fair and winnable (60 daily cases + 3 endless runs × 15 levels, a bot that reads the evidence wins all of them); the daily case is the same for everyone on the same date; daily streak and collection persistence; the fugitive board, the package and its trace; an evidence-reading fugitive escapes every case.
- `evidence_tests.gd`: the fairness rules of ADR-0019 also run on 28 consecutive daily cases and two endless runs (levels 1–13).
- `ui_flows.gd`: plays the daily case, two endless levels and the collection tabs through the real UI, and the new fugitive flow (package, clean, board), in the three layouts; on PC every screen still fits 1280×720.
- `pc_fit.gd`: adds the collection and the fugitive package and board.
- `tests/finish_tour.gd`: screenshots of the new screens for visual review.
- The WebGL notice was checked in an exported web build in Chromium with WebGL disabled (Spanish and English) and with WebGL on (no notice). The Windows executable was checked by loading its embedded game pack with the Linux engine; it was not run on Windows.

## Not done
- The "points 8 and 10" of the earlier monotony review are noted in the plan, but their content was not written down anywhere in the repository, so they could not be implemented.
