# CLAUDE.md

"SpaceRace Koop" is a two-player split-screen cooperative rocket building game in Godot 4.7 (GDScript, GL Compatibility renderer). Player 1 uses the keyboard, player 2 a gamepad (with fallback keys). Both play one team with one account. A run lasts twelve weeks with three launches per person each and should fit into one evening (about 3 hours, 70 flights). The style is Kerbal / Space Flight Simulator physics with an incremental economy.

It started as a copy of the competitive game "Bau und Start" and is a separate game: own save folder, never merged back into that game's `develop` or `main`.

Player-facing rules and controls are in `PLAYTEST.md`. Update it when either changes.

## Working on the co-op issues

The plan is in `docs/koop-plan.md`. The work is cut into issues, the pinned issue 89 on GitHub shows their order. Several agents work at the same time, so follow these rules:

1. **Pick** an open issue with the label `ready`, lowest stage first. Skip `needs-human`, those are for people.
2. **Claim** it by creating its branch on GitHub. All agents share one account, so assigning does not work as a claim. This call fails with "Reference already exists" if somebody else was faster, then take another issue:

   ```bash
   gh api repos/Leko1101/SpaceRace-Extreme/git/refs -f ref=refs/heads/feature/koop-NUMBER -f sha=$(git ls-remote origin refs/heads/koop | cut -f1)
   ```

   Do not claim with `git push`, it reports success even if the branch already exists. Then replace the label `ready` by `in-progress`.
3. **Work** in your own git worktree from that branch, one per issue. Give every test run its own `XDG_DATA_HOME=$(mktemp -d)`, otherwise it writes into the players' saves.
4. **Stay in your files.** The issue lists the files it owns, and issues that can run at the same time never share one. If another file has to change, write it into the pull request or open an issue.
5. **Do not edit** `CLAUDE.md` and `PLAYTEST.md` unless your issue owns them. Help for players goes into `docs/spielhilfe/`, notes for agents into the pull request.
6. **Open a pull request into `koop`**, never into `develop` or `main`, and name the issue in it. No force push. Run the tests locally first and push finished work instead of small steps, because every push costs Actions minutes.
7. **Merging is up to the owner.** GitHub closes issues by itself only for the default branch, and `koop` is not that. So whoever merges closes the issue and gives every issue that no longer waits for anything the label `ready` instead of `blocked`.
8. **Stopping halfway?** Push what you have, write a comment that says what is done and what is missing, and set the label back to `ready`. Whoever continues uses the same branch.

## Commands

Run from the project root.

```bash
./playtest.sh                     # fullscreen game, then prints the telemetry report
godot --path .                    # just the game
godot --headless --path . --import # once after a fresh clone, creates .godot/
XDG_DATA_HOME=$(mktemp -d) tests/check.sh   # parse check of scripts/*.gd
tests/bots.sh                     # all bots in parallel, about 30 s, exits 1 on failure
tests/bots.sh ORDNER regeln "schirm 0"   # only some, output in ORDNER
godot --headless --path . -s tests/wirtschaft.gd -- partie  # economy simulation: perfekt, partie or mensch
godot --headless --path . -s tests/meldungen.gd            # message queue, exits 1 on failure
python3 tools/auswertung.py       # report on the latest session, --alle for all of them
```

UI tests drive the real scene, so they need a display and open windows. `tests/alle.sh` runs several side by side, each with its own data folder, and exits 1 on failure:

```bash
tests/alle.sh ORDNER "hangar klicks0" "hangar klicks1" "hangar klicks2" "hangar wege" "hangar wild" "hangar team" "hangar plaetze" "hangar texte"
tests/alle.sh ORDNER "hoehepunkte summen" "hoehepunkte viele" "hoehepunkte verfliegen" "hoehepunkte haelften zufall" "hoehepunkte eingaben" "hoehepunkte woche"
tests/alle.sh ORDNER "menues wege" "menues neu" "menues versionen" "menues rest" "menues verteilung"
tests/alle.sh ORDNER "station besprechung" "station bauplatz" "station besatzung" "station andocken"   # people, editor, crew, both docking at once
tests/alle.sh ORDNER "ui hangar" "ui flug" "ui menue" "ui vergabe"        # screenshots into ORDNER
```

Photograph every important screen and flight state, always with the same campaign, to compare before and after a visual change. This opens several windows for about two minutes:

```bash
tests/fotos.sh ZIELORDNER 1280x720            # third argument "ohnepad" for the fallback keys
GRUPPEN="heim mond" tests/fotos.sh ZIELORDNER # only some groups, see tests/fotos.gd
```

**Protect the real save.** The game and `tests/ui.gd` write to `user://` (`~/.local/share/godot/app_userdata/SpaceRace Koop Werkstatt/`), which holds a campaign, save slots and playtest recordings. The folder `SpaceRace Koop` next to it belongs to the version of the players' evening: the game copies its saves once at the first start and never writes there. Set `XDG_DATA_HOME` to a temporary folder for any automated run that loads the main scene.

## Reading test results

- `check.sh` always exits 0. No output means no errors. It does not cover `tests/`.
- `regeln`, `programm`, `gleichzeitig`, `speichern`, `startrakete` and `einzel` in `bots.gd` assert and exit 1. The other bots, `ui.gd`, `fotos.gd` and the economy only print, so exit code 0 proves little there. Read the output (`angedockt true`, `recovered`, `gleich geladen true`) and look at the screenshots.
- "ObjectDB instances were leaked" and "resources still in use at exit" also appear in good runs.
- Scenarios in `bots.gd` are the `t_*` functions, called by name without the prefix. Some take a second argument, such as `lotse mond`.
- Scenarios are independent and can run in parallel. Give parallel UI runs separate `XDG_DATA_HOME` folders.

## Architecture

`scenes/main.tscn` is only a root node with `main.gd`. All other nodes are created in code, and all graphics (`_draw`) and sounds are generated in code. There are no asset files.

| Script | Role |
|---|---|
| `main.gd` | Split screen, state machine (`titel, spiel, bericht, auswahl, bilanz, pause`), save and load |
| `player_view.gd` | One screen half, switches between `hangar`, `flug` and `ergebnis`, starts and settles flights |
| `hangar.gd` / `flight.gd` | Tab bar, calendar, messages and key help between flights / flight view, map and camera |
| `tabs/` | One file per hangar tab with `step`, `draw`, `help` and `hint`, listed in `tabs/index.gd`. `sites.gd` holds all building sites and switches between them. `hangar.tabs["lab"]` reaches a tab |
| `world.gd` / `craft.gd` | Sky, horizon, ground, moon and re-entry glow of the close view / pictures of station modules, wreck and rescue ship. Both draw on `flight`, before the rocket |
| `bodies.gd` | Table of celestial bodies. The views ask it (`has_air()`, `is_home()`, `"craters"`), never for a body number. Mars, asteroid and Sun are data only so far |
| `textures.gd` | Clouds, craters, earth and moon map, computed once in a background thread. `biome()` gives the ground colour for the map and the flight |
| `effects.gd` | Smoke, moon dust, explosion, second life ring, flag, landing title. Reads the flight, never changes it |
| `scenes/` | One file per place in flight (station with docking, moon base, ...): drawing, camera, instruments, keys and answers to `ship.events`. The rules are in `challenges/` |
| `hud.gd` | Flight display: instruments, contracts, messages, key help per flight phase. Draws on `flight.panel`, its own layer above the world |
| `result.gd` / `report.gd` / `summary.gd` | Settlement after a flight / weekly report / team summary after week 12. The last two draw on `main.overlay` |
| `messages.gd` | Queue of messages in flight and hangar: own successes first, waiting ones do not expire, news about the partner merged. Plain logic |
| `draft.gd` / `menu.gd` | Monday planning meeting on one shared board / title, pause menu, save slots and controls page |
| `ship.gd` | Flight simulation: orbits, staging, heat, docking, autopilot, trajectory prediction |
| `mission.gd` | Checks contract conditions during a flight |
| `campaign.gd` | Rules of a run: shared calendar, world time, contracts, market, forge, lab, week end, save format |
| `team.gd` | What belongs to both: money, science, research, special parts, satellites, station |
| `progress.gd` | One player's blueprints, pins and statistics. Passes the shared values through from `team` |
| `station.gd` | Module grid of the team's station: placing rules, `measure()` for power, neighbours, balance and yields, building projects, approach side of a module |
| `crew.gd` | The eight people: strengths, quirks, jobs, absences, experience |
| `docking.gd` | Last metres to the station by hand, own small simulation around the core. `ship.docking` holds it while it runs |
| `yard.gd` / `roster.gd` | Building editor for every project, `yard.site` says which one / hangar tab "Besatzung", lists the jobs of all projects |
| `views/` | How one building site looks in the editor: background, modules, listed numbers and words. One file per project over `view.gd` |
| `kickoff.gd` / `choices/` | Shows the open question of the Monday meeting, draws on `draft` / one file per question, `choice.gd` is the common screen, `index.gd` maps `plan["stage"]` to the file |
| `parts.gd` | Data: parts catalogue, research costs, milestones, stage maths |
| `market.gd` | Special parts with rarity tiers and traits |
| `advisor.gd` | Estimates from Δv whether the team's tech can do a contract |
| `style.gd` / `widgets.gd` / `symbols.gd` | Colours, font steps and spacing / drawing blocks shared by all views / fixed symbols for values and contract types |
| `controls.gd` | Input map for both players and the key labels shown in the UI |
| `art.gd`, `sfx.gd`, `telemetry.gd` | Rocket drawing, generated sounds, playtest log (JSON lines) |

`ship`, `mission`, `campaign`, `team`, `progress`, `parts`, `market`, `advisor`, `station`, `crew` and `docking` are plain `RefCounted` logic with no nodes or drawing. Keep them that way, because the bots and the economy simulation run on them headless.

## Things that are easy to break

- **Station layout.** `Station.measure(list, staff, crew)` is the only place that knows what a layout does. Without `crew` it counts an average worker everywhere, that is what the project goals use. The preview in `yard.gd` calls it with a changed list, so nothing may be computed elsewhere.
- **Module states.** `plan` → `bereit` (built, registered in `Parts.special` under its uid with base `modul`, flies as payload) → `gebaut` (docked). All changes go through `campaign.gd`, because the partner may be approaching a module: `move_problem()` protects that approach.
- **Station attitude.** It is `phase + spin * world time`. Every change of the built modules must keep the attitude with `hold_turn()`, otherwise the station jumps for the player who is docking. A running approach asks `berth` again four times per second.
- **Docking by hand.** `docking.gd` works in metres around the core with y up. While `ship.docking` is set, orbits, autopilot, skip and map are off and `up_angle()` stands still. Computer levels and Bo only show, they never steer. `t_andocken` and `t_lieferung` fly it with the same three inputs a player has.
- **Monday stages.** `plan["stage"]` goes `leute`, `projekt`, `planung`, `fertig`. Tests that need a running week call `Campaign.decide()` before `agree()`.

- **One world clock.** `campaign.time` is world time in seconds. A flight gets `ship.epoch` at launch, `ship.now()` is its world time, `ship.t` only the time since launch. Positions of the moon, the station and everything else in space come from `now()`, never from `t` alone. Flights run side by side and move the clock forward when they land (the later one wins). Joint manoeuvres on a shared clock do not exist yet, they would only need both ships to have the same `now()`.
- **Things that exist only once** go through `campaign.claim(player, what)`, which the flight reaches as `ship.claim`. The first to arrive holds it until landing, the other gets `false`. After a crash it is free again. `bots.gd -- welt` checks it.
- **One calendar.** Every launch by anyone moves it one day, storm days are skipped (`Campaign.day()`). `launch()` must run before `Mission.new()`, because the mission takes its day from `aloft`. The week ends when both are out of launches or declared ready, never while someone flies or reads the settlement (`main._busy`).
- **First arrival counts.** Both may fly for the same contract, `complete()` pays once. A special part exists once: both may plan it, `item_aloft()` blocks the second launch, the forge refuses it in flight.
- **Research in flight.** A ship gets a copy of the levels at launch, so what the partner buys never changes a flying rocket.
- **World time** (`Campaign.time`, seconds) only moves forward. A flight starts at it and pushes it on landing.
- **The moon landing is a milestone.** It needs `s_probe` and never counts in the same flight. The run ends after week 12 (`over`), and the save then opens the summary. Early milestones must not give legs or Luna as special parts, the legs come with the start of the moon base.
- **Per-step checks.** Mission checks hang on `ship.on_step`, so they also run during time skip. Do not move them to `_process`.
- **Precision.** `ship.gd` keeps position and velocity in separate floats (64-bit) because `Vector2` is 32-bit and jitters at moon distance.
- **Saves are JSON**, so every number loads as a float. Convert to `int` in `from_dict`, give new fields a default, and handle old saves. Rule changes that break saves go through `"rules"` and `_upgrade()` in `campaign.gd`.
- **Special parts** have their own uid and live in `Parts.special`. Use `Parts.part(id)` and `Parts.base_of(id)`, not `Parts.PARTS[id]`, for anything in a player's stack.
- **Circular loading.** `hangar`, `flight`, `menu` and `draft` hold `view` or `main` untyped on purpose.
- **Hangar layout.** Each view adds its hit areas to `hits` while drawing, and `lab_layout()` in `tabs/lab.gd` is the one source for picture, mouse and movement in the lab. Messages, hold bars and hints share the strip above the key help, so nothing covers content.
- **Contract names.** The board always shows the full name, `Widgets.slim()` narrows only the longest. The fullest board has four weekly contracts, thirteen milestones and the moon. `tests/hangar.gd` checks every name, the gaps and overlaps on it.
- **Settlement sum.** `view.earned` adds up the lines of this flight, because the shared account also moves through the partner. Every credit needs a line, `tests/hoehepunkte.gd` checks that both settlements together equal the change of the account.
- **Weekly report.** `next_week()` returns `own` and one entry in `shares` per project. `Report.rows()` turns them into lines whose sum is the real change of the account, also when a project is finished by a freight line at the weekend. Never add money in `week()` without a line, `hoehepunkte projekte` checks it.
- **Effects.** They use their own random generator, stay in their half and never hold input. Shaking moves only `flight`, not `flight.panel`.
- **World layers.** Every layer follows one perspective (`LENS / distance`) and its patterns hang on fixed cells around the body, never on the frame, a random number or the zoom. Fast layers fade out through `_calm()`. The whole rim of the earth map is land, because every landing is on land. Check changes with consecutive frames (`GRUPPEN="folge bahnen"`).
- **Menus.** The pause page covers everything. "Neues Spiel" never overwrites a save without the question, and the cursor starts on "Abbrechen". `tests/menues.gd` checks both. Desktops send mouse events for a resting pointer when a window opens or closes, so only real movement (`NUDGE`) or a click may move the cursor.
- **Saves of other versions.** A save with a higher `"rules"` number is refused and stays as it is, one with a lower number is kept as `kampagne_regeln_N.json` before the upgrade. Whatever would replace a save with other rules goes through `Menu._ask()`. `tests/menues.gd -- versionen` checks it.
- **Controls page.** `Menu.CONTROLS` lists actions, the key names come from `Controls.names()`, so they follow the real bindings. The short names in hangar, flight and result come from the same place through `Controls.labels()`, `Controls.SHORT` only lists the actions. Pass `Controls.on_pad(player)` when drawing a key: only pad buttons are round. `tests/menues.gd` checks both.
- **Input.** Read it through `Controls` or `view.pressed()`, which ignores the key press that caused a view change. New actions need keys for both players, a pad binding and labels.
- **Balance.** After changing costs, rewards or parts, run `wirtschaft.gd` for all three skills and compare. Baseline (40 runs, medians, 72 flights, at most two project flights per person and week): "partie" station week 4, first base module week 5, moon base done week 7. "mensch" station week 7, base started week 9 in 30 of 40 runs, done in 12 of 40. "perfekt" base done week 5. Before the tuning "partie" needed until week 5 and 8, and "mensch" started the base in 25 of 40 runs. Module prices hardly change the pace, the size of the first station goal, freight from the start and the free landing legs do. The only real measurement is 44 flights in 122 minutes of the competitive game.

## Conventions

- Colours come from `Style`, never as new hex values in a view. Orange means player 1, blue player 2, gold a reward. `style.gd` holds only data, so the logic scripts may load it.
- UI text, comments and domain names are German with real umlauts in text (`wissen`, `kapsel`, `trenner`). Keep it that way. Address the players as "ihr" or "du".
- Tabs for indentation, typed GDScript, `##` doc comments. Scripts load each other with `preload` constants, not `class_name`.
- Units: tonnes, kilonewtons, metres, seconds.
- Commit the `.uid` files next to the scripts. `.godot/` is ignored.
