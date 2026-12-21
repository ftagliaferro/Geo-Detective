# Geo Detective *(working title)*

> An original 3D-arcade geography detective game with **two modes**: chase gangs around the world as a detective — or switch sides and escape an AI inspector as the thief.
> Built with **Godot 4** for **PC, Android, iOS and Web**. Free with ads, one-time purchase to remove them.

**Status:** 🟡 Alpha — two full modes playable (15 cases + 5 escapes), modern UI, interactive clues, cutscenes and sound. New: the *investigation update* — search the suspect's room, read physical evidence, question a witness and catch their lies, then deduce the flight on a departures board ([ADR-0019](docs/decisions/0019-investigation-core.md)). Builds on the *depth update* ([ADR-0015](docs/decisions/0015-depth-update.md)).

## Screenshots
| | |
|---|---|
| ![Menu](docs/screenshots/01_menu.png) | ![City](docs/screenshots/11_city_done.png) |
| ![Wiretap tuning](docs/screenshots/07_wiretap_locked.png) | ![Globe](docs/screenshots/14_globe_highlight.png) |
| ![Cutscene](docs/screenshots/04_cutscene_heist.png) | ![Fugitive](docs/screenshots/26_esc_city.png) |
| ![CCTV](docs/screenshots/08_cctv.png) | ![Board](docs/screenshots/20_board.png) |
| ![All 15 cases](docs/screenshots/02_cases.png) | ![Results](docs/screenshots/22_results.png) |

**Investigation update** — search the room (rub the notepad, find what the thief left behind), question the witness and object when the story doesn't add up, then match your evidence against the departures board and the almanac:

| | |
|---|---|
| ![Rubbing the notepad](docs/screenshots/inv_room_rubbing.png) | ![Evidence found in the room](docs/screenshots/inv_room_done.png) |
| ![Objection](docs/screenshots/inv_witness_objection_pick.png) | ![Departures board and almanac](docs/screenshots/inv_board_almanac.png) |

| | | |
|---|---|---|
| ![Room on phone](docs/screenshots/phone_inv_room_done.png) | ![Witness confesses](docs/screenshots/phone_inv_witness_confess.png) | ![Board on phone](docs/screenshots/phone_inv_board_almanac.png) |

**Room update** — the thief sleeps somewhere different in every city (a hotel, a night train, a boat, a hostel or a rented flat), each drawn in full with names for every object, and each with its own way to read the hidden message: rub the notepad, put a torn note back together, sweep invisible ink with a UV torch or unlock a phone from its smudges:

| | |
|---|---|
| ![Hotel room with names](docs/screenshots/room_hotel_names.png) | ![Torn note on the night train](docs/screenshots/room_train_pieces.png) |
| ![UV torch in the boat cabin](docs/screenshots/room_boat_uv.png) | ![Phone pattern in the hostel](docs/screenshots/room_hostel_phone.png) |

| | | |
|---|---|---|
| ![Flat on phone](docs/screenshots/phone_room_apartment_names.png) | ![Torn note on phone](docs/screenshots/phone_room_train_pieces.png) | ![Phone unlocked](docs/screenshots/phone_room_hostel_read.png) |

**Sources update** — the witness, the picture of the next city and the money trail change from city to city too: a café waiter, a taxi driver on chat or a wary newsstand seller you must win over; a CCTV photo to sweep, scrambled metro footage to piece back or the suspect's postcard to find by its stamp's flag; receipts to sort, a pawnshop shelf to search or a forwarded parcel to peel:

| | | |
|---|---|---|
| ![Taxi driver on chat](docs/screenshots/src_witness_taxi.png) | ![Wary newsstand seller](docs/screenshots/src_witness_kiosk.png) | ![Scrambled metro camera](docs/screenshots/src_cctv_tiles.png) |
| ![Postcard by its stamp](docs/screenshots/src_cctv_post.png) | ![Pawnshop shelf](docs/screenshots/src_money_pawn.png) | ![Forwarded parcel](docs/screenshots/src_money_courier.png) |

| | | |
|---|---|---|
| ![Postcards on phone](docs/screenshots/phone_src_cctv_post.png) | ![Taxi chat on phone](docs/screenshots/phone_src_witness_taxi.png) | ![Pawnshop on phone](docs/screenshots/phone_src_money_pawn.png) |

**Finishing update** — a magnifier on the camera photos, the fugitive deducing their own safe house from the gang's package and the departures board, a daily case, an endless run and a collection of postcards and caught thieves:

| | |
|---|---|
| ![Magnifier](docs/screenshots/fin_lens_looking.png) | ![More modes](docs/screenshots/fin_menu.png) |
| ![The gang's package](docs/screenshots/fin_esc_package.png) | ![Fugitive departures board](docs/screenshots/fin_esc_board.png) |
| ![Collection](docs/screenshots/fin_collection.png) | ![Daily case](docs/screenshots/fin_daily_briefing.png) |

| | | |
|---|---|---|
| ![Magnifier on phone](docs/screenshots/phone_fin_lens_looking.png) | ![Package on phone](docs/screenshots/phone_fin_esc_package.png) | ![Collection on phone](docs/screenshots/phone_fin_collection.png) |

**Depth update** — gear before each case, surprise events, the hideout raid, body doubles spotted by the forensic lens, two thieves who split up, and a story told between cases:

| | |
|---|---|
| ![Gear](docs/screenshots/depth_briefing_gear.png) | ![Surprise event](docs/screenshots/depth_event_card.png) |
| ![Raid map](docs/screenshots/depth_raid_map.png) | ![Body double](docs/screenshots/depth_double_lens.png) |
| ![Split](docs/screenshots/depth_split_city.png) | ![Story](docs/screenshots/depth_story_outro.png) |

**On a phone** (same build, single-column touch layout):

| | | | | |
|---|---|---|---|---|
| ![City on phone](docs/screenshots/phone_05_city.png) | ![The thief reacts](docs/screenshots/phone_depth_reaction.png) | ![Raid on phone](docs/screenshots/phone_depth_raid_map.png) | ![Travel on phone](docs/screenshots/phone_14_globe_highlight.png) | ![Chase on phone](docs/screenshots/phone_21_chase.png) |

*Rendered automatically by `game/tests/screenshot_tour.gd`, `game/tests/depth_tour.gd`, `game/tests/investigation_tour.gd`, `game/tests/finish_tour.gd` and `game/tests/room_tour.gd` (xvfb + OpenGL).*

## Why this project
A portfolio project documented end to end: design, technical decisions, development log, testing and store release. Every significant decision is recorded in [`docs/decisions/`](docs/decisions/) and every work session in [`docs/devlog/`](docs/devlog/).

## Features (v1)
- **Two modes:** *Detective* (15 cases) and *Fugitive* (5 escapes against an AI inspector who closes in as you spend time). As the fugitive you open the gang's package, read the evidence about your next safe house and pick your flight on the same departures board — and the package is a trace the inspector can follow if you don't clean up
- **Daily case** (the same for everyone, harder as the week goes on, with a streak of days), an **endless run** of generated cases, and a **collection** of postcards of every city reached and every thief caught
- 15 hand-crafted cases across 5 gangs, routes of 4–11 cities, saved progress and detective ranks
- Stylized low-poly 3D globe + arcade/retro UI
- **Search where the suspect slept** — a different place in each city (hotel room, night-train compartment, boat cabin, hostel dorm or rented flat), drawn in full, with each object named on hover, tap or the *Names* button: ten places, five looks. The hidden message is read by hand: rub a notepad, reassemble a torn note, sweep invisible ink with a UV torch or trace a phone's unlock pattern from its smudges. Rub the notepad with the pencil to read what the thief wrote; find physical evidence about the destination — banknotes, a newspaper in its own script, a travel guide, a car-rental contract, a shop receipt, a torn boarding pass — and, from case 4, local things that are traps
- **Question the witness:** three questions, you may ask two. Some witnesses were paid to lie: present the piece of evidence that contradicts them (**Objection!**) and they confess
- **Departures board + almanac:** the destination is deduced, not guessed. Each piece of evidence alone fits several flights; all of it together fits only one. Cross out flights and compare with each country's card (flag, language and script, currency symbol, continent, driving side, season)
- **Four places per city** on a drawn **city map** (streets, coast or river, landmark): the room, CCTV street photos, the witness and the money trail
- **Choose what to investigate:** two places per city before the trail goes cold; each clue says how clear it is, so every visit is a decision
- **Surprise events** (informants, strikes, storms, pickpockets…) with a choice to make, and a **thief who reacts** when you get close: intercepted messages, ambushes, false leads
- **Gang tricks + gear:** each gang has its own twist (forged clues, sea legs with no flight data, jammed wiretaps, body doubles); unlock 8 gadgets with stars and bring up to 3 per case
- **Three objectives:** arrest the thief, *recover the loot* (raid one of six hideouts on the map) or *rescue a hostage* (escape chase); two cases where the gang **splits up** and you pick who to follow
- **Combined clues:** in later cases each source gives half a fact; put two together to find the place
- **A story across the 15 cases** told in short scenes before and after each case
- **Corkboard** deduction: cross out suspects, issue the arrest order
- **Arrest finales**: car chase, canal boat chase or rooftop foot chase (keyboard, swipe or tap)
- **Interactive evidence** with mini-games and no clocks: explore the degraded camera photo with a **magnifier** (find the hidden detail for a bonus), tune a radio, match a voiceprint, order transactions…
- **Cutscenes** with a recurring thief character and **action events** (sightings, passport control, ambushes)
- Original synthesized **sound effects**; modern light UI (Outfit / Inter)
- Built-in guidance: *How to play*, a *Next step* box and a notebook split into *Where?* / *Who?*
- Spanish & English
- Ads banner (AdMob) + "Remove ads" in-app purchase
- Targets: Web, Windows (downloadable build from CI), Linux, Android, iOS

## Repository layout
| Path | Content |
|---|---|
| `game/` | Godot 4 project |
| `tools/` | Python tooling (case/level validation, build scripts) |
| `docs/design/` | Game Design Document |
| `docs/decisions/` | Architecture Decision Records (ADRs) |
| `docs/devlog/` | Development diary |
| `task_plan.md`, `progress.md`, `findings.md` | Live project plan & progress |

## Originality & IP
This is an original work. It belongs to the *geography/detective* genre, but its name, characters, story, art, music, text and levels are created from scratch for this project. See [ADR-0003](docs/decisions/0003-originality-policy.md).

---

## 🇪🇸 Resumen en español
Juego original de detectives y geografía, con gráficos 3D estilo arcade, hecho en **Godot 4** para PC, Android, iOS y web. Tiene **dos modos**: como detective perseguís a redes criminales por el mundo; como **fugitivo** sos el ladrón y escapás de una inspectora controlada por el juego. En modo detective revisás escuchas, rastros de dinero y cámaras de seguridad, deducís a dónde fue el ladrón, tachás sospechosos en un pizarrón de corcho y terminás con una persecución arcade. La v1 tiene 15 casos (niveles), español e inglés, anuncios y una compra única para quitarlos. Con la *actualización de investigación* revisás la habitación del sospechoso (calcás la libreta, encontrás billetes, diarios en su idioma, boletos rotos), interrogás a testigos y los agarrás mintiendo con una prueba (¡Objeción!), y deducís el vuelo en un tablero de salidas con un almanaque: ninguna prueba sola alcanza, todas juntas sí. Con la *actualización de profundidad* cada ciudad es un mapa donde elegís qué investigar antes de que se enfríe el rastro, hay eventos sorpresa, el ladrón reacciona cuando te acercás, cada banda tiene su truco, llevás equipo (8 gadgets), hay casos de recuperar el botín, rescatar rehenes y bandas que se separan, pistas combinadas y una historia que atraviesa los 15 casos. Con la *actualización final* las cámaras se exploran con una lupa, el fugitivo deduce su escondite con el paquete de la banda y el tablero de salidas, y vuelven el **caso del día** (igual para todos, con racha), el **modo sin fin** y la **colección** de postales y ladrones atrapados. Hay versión descargable para Windows. Con la *actualización de lugares* el ladrón duerme en un sitio distinto en cada ciudad (hotel, tren nocturno, barco, hostel o departamento), todos dibujados de nuevo con el nombre de cada cosa, y la pista escondida se lee de cuatro formas: frotando una libreta, armando una nota rota, con una linterna UV o desbloqueando un celular por las marcas de grasa. Con la *actualización de fuentes* también cambian el testigo (mozo de café, taxista por chat o una vendedora de diarios desconfiada a la que hay que saber hablarle), la imagen del próximo destino (cámara con lupa, cámara del subte rota para armar, o la postal del sospechoso que se encuentra por la bandera de su estampilla) y el rastro de dinero (recibos para ordenar, el estante de una casa de empeño o un paquete reenviado con etiquetas para despegar). Todo el desarrollo queda documentado (decisiones, diario y plan) como proyecto de portfolio.

## Play the latest build
▶️ **https://ftagliaferro.github.io/Geo-Detective/** — built and deployed automatically by GitHub Actions on every push to `main`. Works on desktop and phone browsers: on PC every screen fits the window with no scrolling ([ADR-0016](docs/decisions/0016-pc-one-screen.md)); on phones the UI switches to a single-column touch layout (portrait or landscape) — see [ADR-0013](docs/decisions/0013-phone-layout.md). New players get a step-by-step guide in their first case and first escape ([ADR-0014](docs/decisions/0014-guided-tutorial.md)). If the browser has WebGL 2 turned off, the page explains how to turn it back on.

💾 **Windows:** [GeoDetective-Windows.zip](https://ftagliaferro.github.io/Geo-Detective/GeoDetective-Windows.zip) — a single `GeoDetective.exe`, no installer, built by the same CI run ([ADR-0020](docs/decisions/0020-finish-up.md)).

## Development
```bash
# Validate content (Python 3.10+)
python3 tools/validate_data.py
python3 -m unittest discover -s tools/tests

# Game logic tests (Godot 4.4.1)
godot --headless --path game --import
godot --headless --path game --script res://tests/run_tests.gd
# Evidence fairness: every leg of every case is solvable from its evidence alone, and no single piece gives it away
godot --headless --path game --script res://tests/evidence_tests.gd

# UI tests: smoke test of every screen, then every chip/city/case played through the real UI
godot --headless --path game --script res://tests/smoke_ui.gd
godot --headless --path game --script res://tests/ui_flows.gd
godot --headless --path game --script res://tests/ui_flows.gd -- --phone      # 360x740
godot --headless --path game --script res://tests/ui_flows.gd -- --landscape  # 844x390

# Guided tutorial: a newcomer who only follows the guide must win (any layout)
godot --headless --path game --script res://tests/tutorial_flow.gd [-- --phone|--landscape]

# Rooms: each place where the thief slept, played with real taps and drags
godot --headless --path game --script res://tests/room_gestures.gd [-- --phone]

# Sources: each witness, picture and money-trail setting, played with real taps and drags
godot --headless --path game --script res://tests/source_gestures.gd [-- --phone]

# City maps: no pin, label or landmark covers another, for every city and screen size
godot --headless --path game --script res://tests/city_map_check.gd

# PC layout: every screen fits 1280x720 with no scrolling. Needs real text rendering
# (headless Godot measures text about twice as tall), e.g. under xvfb:
xvfb-run -s "-screen 0 1280x720x24" godot --path game --rendering-driver opengl3 --script res://tests/pc_fit.gd

# Builds
godot --headless --path game --export-release "Web" ../build/web/index.html
godot --headless --path game --export-release "Windows" ../build/windows/GeoDetective.exe
```
