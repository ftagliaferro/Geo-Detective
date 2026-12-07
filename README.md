# Geo Detective *(working title)*

> An original geography chase game for phones and the web: the thief flees from city to city and you follow them in real time — read the clues fast, pick where they went, catch up and arrest them. Plus a *Fugitive* mode where you are the thief.
> Built with **Godot 4** for **PC, Android, iOS and Web**. Free with ads, one-time purchase to remove them.

**Status:** 🟡 Alpha. New core: **"Persecución"** ([ADR-0017](docs/decisions/0017-pursuit-core.md), [ADR-0018](docs/decisions/0018-pursuit-rhythm.md)) — real-time cases of about 2–3 minutes with sightings, an action chase and an arrest; 15-case campaign, daily case, endless mode and a collection. Fugitive mode: 5 escapes.

## Screenshots
| | |
|---|---|
| ![Home](docs/screenshots/pursuit_home.png) | ![A round](docs/screenshots/pursuit_round.png) |
| ![Sighting](docs/screenshots/pursuit_sighting.png) | ![Arrest](docs/screenshots/pursuit_arrest.png) |
| ![Intercepted message](docs/screenshots/pursuit_message.png) | ![Action chase](docs/screenshots/pursuit_action.png) |
| ![Results](docs/screenshots/pursuit_results.png) | ![All 15 cases](docs/screenshots/pursuit_cases.png) |

**On a phone** (portrait, one thumb):

| | | | | | |
|---|---|---|---|---|---|
| ![Home on phone](docs/screenshots/phone_pursuit_home.png) | ![A round on phone](docs/screenshots/phone_pursuit_round.png) | ![Message on phone](docs/screenshots/phone_pursuit_message.png) | ![Action chase on phone](docs/screenshots/phone_pursuit_action.png) | ![Arrest on phone](docs/screenshots/phone_pursuit_arrest.png) | ![Results on phone](docs/screenshots/phone_pursuit_results.png) |

*Rendered automatically by `game/tests/pursuit_tour.gd` (xvfb + OpenGL).*

## Why this project
A portfolio project documented end to end: design, technical decisions, development log, testing and store release. Every significant decision is recorded in [`docs/decisions/`](docs/decisions/) and every work session in [`docs/devlog/`](docs/devlog/).

## Features
- **Real-time pursuit:** a road at the top shows you and the thief; while you look at the clues they pull away. The faster you answer, the bigger the jump towards them. Catch up completely and you go straight to the arrest.
- **Clues you read at a glance:** the destination's street photo starts pixelated and sharpens, then a word (language, currency or continent), the **flag** and the landmark appear. Four destinations at your thumb.
- **Combos and stars:** answers in a row multiply your points (up to ×3); three stars take speed.
- **Two kinds of rounds:** the street camera and **intercepted messages** (three clues, hardest first); gang twists such as sea legs with no flag or jammed messages.
- **Set pieces on the way:** two sightings and an **action chase** mid-case — rooftops, car or boat, by city. Catch up with the thief and they bolt: bonus points and a better look.
- **Who is it:** a witness gives one visible trait, sightings, action chases and catch-ups give more; the arrest is a six-face line-up against the clock.
- PC keyboard: 1–4 pick a destination, Esc pauses.
- **Campaign:** 15 cases across 5 gangs, unlocked in order, best score and stars per case; the first three teach the game.
- **Daily case** (the same for everyone, keep your streak) and **endless chase** (the thief speeds up every city: how far can you go?).
- **Collection:** a postcard (street photo) for each city you reach and a card for each thief you arrest.
- **Fugitive mode:** you are the thief; decode your boss's messages and stay ahead of Inspector Rivas (5 escapes).
- Feel: count-ups, combo badge, shake and vibration on mistakes, flight transitions, sirens, confetti; original synthesized sound.
- Phones: single-column touch layout (portrait or landscape); PC: every screen fits the window ([ADR-0016](docs/decisions/0016-pc-one-screen.md)).
- Spanish & English; ads banner (AdMob) + "Remove ads" purchase; targets Windows/Linux, Android, iOS, Web.

Earlier designs (pin-drop globe, corkboard, gear, events…) are documented in ADR-0006 to ADR-0015.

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
Juego original de persecución y geografía, para celular y web, hecho en **Godot 4**. El ladrón huye de ciudad en ciudad y vos lo seguís en tiempo real: aparecen pistas (una foto que se aclara, el idioma o la moneda, la bandera y el monumento), tocás a dónde huyó y, cuanto más rápido acertás, más lo alcanzás. Al final lo identificás en una rueda de sospechosos con lo que viste en el camino. Tiene 15 casos, **caso del día** con racha, **modo sin fin**, **colección** de postales y ladrones, y el modo **fugitivo** (vos sos el ladrón). Español e inglés, anuncios y una compra única para quitarlos. Todo el desarrollo queda documentado (decisiones, diario y plan) como proyecto de portfolio.

## Play the latest build
▶️ **https://ftagliaferro.github.io/Geo-Detective/** — built and deployed automatically by GitHub Actions on every push to `main`. Works on desktop and phone browsers: on PC every screen fits the window with no scrolling ([ADR-0016](docs/decisions/0016-pc-one-screen.md)); on phones the UI switches to a single-column touch layout (portrait or landscape) — see [ADR-0013](docs/decisions/0013-phone-layout.md). New players get a step-by-step guide in their first case and first escape ([ADR-0014](docs/decisions/0014-guided-tutorial.md)).

## Development
```bash
# Validate content (Python 3.10+)
python3 tools/validate_data.py
python3 -m unittest discover -s tools/tests

# Game logic tests (Godot 4.4.1)
godot --headless --path game --import
godot --headless --path game --script res://tests/run_tests.gd

# UI tests: smoke test of every screen, then every chip/city/case played through the real UI
godot --headless --path game --script res://tests/smoke_ui.gd
godot --headless --path game --script res://tests/ui_flows.gd
godot --headless --path game --script res://tests/ui_flows.gd -- --phone      # 360x740
godot --headless --path game --script res://tests/ui_flows.gd -- --landscape  # 844x390

# Guided tutorial: a newcomer who only follows the guide must win (any layout)
godot --headless --path game --script res://tests/tutorial_flow.gd [-- --phone|--landscape]

# Pursuit (ADR-0017): rules and difficulty curve with bots, then every case through the UI
godot --headless --path game --script res://tests/pursuit_tests.gd
xvfb-run -s "-screen 0 1280x720x24" godot --path game --rendering-driver opengl3 --script res://tests/pursuit_flows.gd [-- --phone|--landscape]

# City maps: no pin, label or landmark covers another, for every city and screen size
godot --headless --path game --script res://tests/city_map_check.gd

# PC layout: every screen fits 1280x720 with no scrolling. Needs real text rendering
# (headless Godot measures text about twice as tall), e.g. under xvfb:
xvfb-run -s "-screen 0 1280x720x24" godot --path game --rendering-driver opengl3 --script res://tests/pc_fit.gd
```
