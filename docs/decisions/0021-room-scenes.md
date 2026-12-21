# ADR-0021: Where the thief slept changes from city to city

- **Status:** Accepted — 2026-12-21
- **Builds on:** ADR-0019 (the suspect's room).

## Context
Owner's feedback after the finishing update: "Me gusta. Pero es siempre lo mismo, en cada ciudad. Me gusta esto de revisar el hotel, pero que vaya cambiando, porque si no siempre es igual. Mejorá la calidad gráfica: en el hotel no se entiende bien qué es cada cosa."

Two problems:
- **Sameness.** Every city had the same room: the same ten pieces of furniture in the same places, and the hidden message was always read the same way (rubbing a notepad). After a few cities, searching became routine.
- **Legibility.** The room was drawn with flat rectangles. A grey box could be a safe or a bin, a blue shape could be a coat or a curtain, and nothing named the objects.

## Decision

### 1. Five places, chosen city by city
The thief sleeps in a different kind of place in each city:

| Place | Places to search (10 each) | The hidden message |
|---|---|---|
| Hotel room | wardrobe, hanging coat, nightstand, pillow, bed, desk, bathroom, safe, suitcase, bin | a notepad: **rub** it with the pencil |
| Night-train compartment | top and bottom bunk, pillow, luggage rack, folding table, coat, washbasin, door pocket, bin, leather bag | a note torn in four: **put the pieces together** |
| Boat cabin | berth, pillow, shelf, overhead cupboard, galley, chart table, life jacket, ladder and hatch, sea bag, cool box | invisible ink on the chart: sweep it with a **UV torch** |
| Hostel dorm | top and bottom bunk, pillow, shelf with a charger, notice board, towel rail, locker, backpack, bin, laundry bag | a locked phone: trace the **unlock pattern** its grease smudges give away |
| Rented flat | bookcase, picture, sofa, coffee table, rug, plant, fridge, kitchen counter, wall cupboard, bin | a magnetic notepad from the fridge: **rub** it |

Rules (deterministic, so the daily case stays the same for everyone):
- The first city of case 1 is always the hotel (the tutorial is written for it).
- A trail city never repeats the place of either of the two cities before it, so a case visits at least three kinds of places.
- Boats appear only in cities by the sea or a river.
- Cities off the trail (after a wrong flight) and the final city get a fixed place per city.

The city map names the place after the scene: Hotel, Night train, Harbour, Hostel, Flat.

### 2. The four reading gestures
None of them is timed. Each is checked by a test that plays it with real input events.
- **Rub** (unchanged): drag over the page until most of it is grey.
- **Torn note**: four pieces with matching torn edges lie rotated beside a dashed frame. Drag a piece near its place and it snaps in; the note is read when all four are in.
- **UV torch**: the chart looks clean. Wherever the torch passes, the paper turns violet and the ink glows; the message is read when most of the chart has been lit.
- **Phone pattern**: a 3×3 pattern lock. The four dots of the pattern carry grease smudges and a faint trail joins them. Trace them in one stroke, in either direction. A wrong stroke shakes the phone and costs nothing.

### 3. Real illustrations, and names
- Each place is a hand-written SVG illustration (800×600, `game/assets/rooms/`) in the game's flat style, with outlines, light shading and shadows. Every searchable object has its recognisable silhouette. They are imported at 1.6× with mipmaps, so they stay sharp on high-density phone screens; each one weighs about 150 KB.
- The room keeps its 4:3 shape: 533×400 on PC, the full width on phones.
- **Names**: with a mouse, hovering over an object shows its name and a click searches it. With touch, the first tap names the object and outlines it, and a second tap searches it, so a mis-tap never wastes a look. A **Names** button shows every name at once. Names are on by default in cases 1–3 and off afterwards; the choice is remembered for the session.
- Searched places get a round mark: a green tick where something was found, a grey cross where nothing was. The old white veil is gone.
- The "something is here" signs (a corner of paper, plus a glint in early cases) are unchanged.

### Not changed
- Five looks (six with the contact book), the evidence planner and its fairness rules.
- The witness, the cameras and the money trail.
- The fugitive mode does not use the room.

## Tests
- `evidence_tests.gd`: every planned leg has a valid scene; boats only by water; the hidden message is in a place where that scene can hide it. New `test_room_scenes_vary` checks that no city repeats either of the two before it, that each case visits at least three kinds of places, and that case 1 starts in the hotel. Scenes are balanced: 1,200–1,632 of the 6,792 planned legs each.
- `tests/room_gestures.gd` (new, in CI on desktop and phone layouts) opens each scene in the real UI and checks:
  - a touch tap only names an object, and a second tap searches it;
  - a mouse click searches at once;
  - each hidden message is read with its gesture: rubbing, dragging the four pieces, sweeping the torch, and tracing the pattern (a wrong pattern stays locked; the right one backwards opens it).
- `tests/room_tour.gd` (new): screenshots of every scene — fresh, with names, a place picked, something found, the message half-read and read.
