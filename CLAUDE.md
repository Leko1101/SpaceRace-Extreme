# CLAUDE.md

"Bau und Start" is a two-player split-screen rocket building game in Godot 4.7 (GDScript, GL Compatibility renderer). Player 1 uses the keyboard, player 2 a gamepad (with fallback keys). The first to land safely on the moon with a crewed capsule wins, after two personal steps (`s_probe`, `s_mret`). The style is Kerbal / Space Flight Simulator physics with an incremental economy.

Player-facing rules and controls are in `PLAYTEST.md`. Update it when either changes.

## Commands

Run from the project root.

```bash
./playtest.sh                     # fullscreen game, then prints the telemetry report
godot --path .                    # just the game
godot --headless --path . --import # once after a fresh clone, creates .godot/
tests/check.sh                    # parse check of scripts/*.gd
godot --headless --path . -s tests/bots.gd -- regeln        # one bot scenario
godot --headless --path . -s tests/bots.gd -- programm      # moon programme and old saves, exits 1 on failure
godot --headless --path . -s tests/wirtschaft.gd            # economy simulation, about 20 s
godot --headless --path . -s tests/meldungen.gd            # message queue, exits 1 on failure
python3 tools/auswertung.py       # report on the latest session, --alle for all of them
```

`hangar.gd` (`klicks0` to `klicks2`, `wege`, `wild`, `texte`) and `hoehepunkte.gd` (names of its parts) take parts as arguments, which can run in parallel. UI tests drive the real scene, so they need a display. `tests/hangar.gd` clicks every hit area, walks all key paths, measures texts and exits 1 on failure (about 2 min, `-- texte` for the texts only). `tests/ui.gd` saves screenshots:

```bash
XDG_DATA_HOME=$(mktemp -d) godot --path . -s tests/hoehepunkte.gd   # sums, secret bids, separate halves, inputs, exits 1 on failure
XDG_DATA_HOME=$(mktemp -d) godot --path . -s tests/hangar.gd
XDG_DATA_HOME=$(mktemp -d) godot --path . -s tests/menues.gd        # menu paths, new game question, pause, draft, exits 1 on failure
T=$(mktemp -d); XDG_DATA_HOME=$T SHOTS=$T godot --path . -s tests/ui.gd -- hangar   # or flug, menue, vergabe
```

Photograph every important screen and flight state, always with the same campaign, to compare before and after a visual change. This opens several windows for about two minutes:

```bash
tests/fotos.sh ZIELORDNER 1280x720            # third argument "ohnepad" for the fallback keys
GRUPPEN="heim mond" tests/fotos.sh ZIELORDNER # only some groups, see tests/fotos.gd
```

**Protect the real save.** The game and `tests/ui.gd` write to `user://` (`~/.local/share/godot/app_userdata/Bau und Start/`), which holds the players' campaign, save slots and playtest recordings. Set `XDG_DATA_HOME` to a temporary folder for any automated run that loads the main scene.

## Working in parallel (Gitflow)

Several agents work on this repository at the same time. The remote is `Leko1101/SpaceRace-Extreme` on GitHub.

| Branch | Purpose | Starts from | Merges into |
|---|---|---|---|
| `main` | Released, playable versions, tagged `vX.Y.Z` | | |
| `develop` | Integration, default branch | | |
| `feature/<topic>`, `fix/<topic>` | One task | `develop` | `develop`, squash |
| `release/<version>` | Last fixes before a release | `develop` | `main`, then `main` back into `develop`, both as merge commits |
| `hotfix/<topic>` | Urgent fix to a release | `main` | `main`, then `main` back into `develop`, both as merge commits |

- **One task, one branch, one worktree.** Never edit, commit or switch branches in the main folder: Tom plays from it and other agents read it.

  ```bash
  git fetch origin
  git worktree add --no-track -b feature/<topic> .claude/worktrees/<topic> origin/develop
  cd .claude/worktrees/<topic> && godot --headless --path . --import
  ```

- **Look before you start.** `gh pr list` and `git worktree list` show what others are changing. `campaign.gd`, `hangar.gd` and `flight.gd` are touched by almost everything, so do not have two agents change the same rules at once. Say so in the pull request if yours overlaps another.
- **Never push to `main` or `develop`.** They change only through pull requests with all four checks (`logik`, `hangar`, `hoehepunkte`, `menues`) green. GitHub enforces this for `main`, `develop` and `koop`, also for the owner. The local hook gives the same answer earlier. Install it once per clone, it then covers all worktrees: `install .githooks/pre-push "$(git rev-parse --git-common-dir)/hooks/"`. Do not bypass it with `--no-verify`.
- **Keep pull requests small and current.** Before merging, run `git fetch origin && git merge origin/develop`, resolve conflicts in your own branch and test again. Reviewed pull requests with green checks may be merged into `develop` without asking. `main` changes only for a release.
- **Clean up only your own work.** Remove your worktree and branch after the merge. Leave those of others alone, even if they look finished.
- `tests/ci.sh logik` and `tests/ci.sh oberflaeche` run the same tests as GitHub, without opening windows.
- `.github/rulesets/` holds a copy of the active branch rules. Changing the files does not change the rules on GitHub, that takes `gh api -X PUT repos/Leko1101/SpaceRace-Extreme/rulesets/ID --input FILE`. `main` takes merge commits only. GitHub offers rules only while the repository is public or on the Pro plan.
- `koop` is a separate game with its own rules in its own `CLAUDE.md`. Its single check is `tests`. A pull request that changes only text does not start it, so start it by hand: `gh workflow run Tests --ref BRANCH`.

## Reading test results

- `check.sh` always exits 0. No output means no errors. It does not cover `tests/`.
- The bot, UI and economy scripts print results and mostly assert nothing, so exit code 0 proves little. Read the output (`angedockt true`, `recovered`, `gleich geladen true`) and look at the screenshots.
- "ObjectDB instances were leaked" and "resources still in use at exit" also appear in good runs.
- Scenarios in `bots.gd` are the `t_*` functions, called by name without the prefix. Some take a second argument, such as `lotse mond`.
- Scenarios are independent and can run in parallel. Give parallel UI runs separate `XDG_DATA_HOME` folders.

## Architecture

`scenes/main.tscn` is only a root node with `main.gd`. All other nodes are created in code, and all graphics (`_draw`) and sounds are generated in code. There are no asset files.

| Script | Role |
|---|---|
| `main.gd` | Split screen, state machine (`titel, spiel, bericht, auswahl, sieg, pause`), save and load |
| `player_view.gd` | One screen half, switches between `hangar`, `flug` and `ergebnis`, starts and settles flights |
| `hangar.gd` / `flight.gd` | Workshop, lab, contracts, market and forge tabs / flight view, map and camera |
| `world.gd` / `craft.gd` | Sky, horizon, ground, moon and re-entry glow of the close view / station, wreck and rescue ship. Both draw on `flight`, before the rocket |
| `textures.gd` | Clouds, craters, earth and moon map, computed once in a background thread. `biome()` gives the ground colour for the map and the flight |
| `effects.gd` | Smoke, moon dust, explosion, second life ring, flag, landing title. Reads the flight, never changes it |
| `hud.gd` | Flight display: instruments, contracts, messages, key help per flight phase. Draws on `flight.panel`, its own layer above the world |
| `result.gd` / `report.gd` / `victory.gd` | Settlement after a flight / weekly report with the bid reveal / victory picture. The last two draw on `main.overlay` |
| `messages.gd` | Queue of messages in flight and hangar: own successes first, waiting ones do not expire, rival news merged. Plain logic |
| `draft.gd` / `menu.gd` | Monday contract draft and sealed tender / title, pause menu, save slots and controls page |
| `ship.gd` | Flight simulation: orbits, staging, heat, docking, autopilot, trajectory prediction |
| `mission.gd` | Checks contract conditions during a flight |
| `campaign.gd` | Campaign rules: calendar, contracts, events, duel, bets, auctions, save format |
| `progress.gd` | One player's money, science (`wissen`), research, blueprints, items |
| `parts.gd` | Data: parts catalogue, research costs, milestones, stage maths |
| `market.gd` | Special parts with rarity tiers and traits |
| `advisor.gd` | Estimates from Δv whether a player's tech can do a contract |
| `style.gd` / `widgets.gd` / `symbols.gd` | Colours, font steps and spacing / drawing blocks shared by all views / fixed symbols for values and contract types |
| `controls.gd` | Input map for both players and the key labels shown in the UI |
| `art.gd`, `sfx.gd`, `telemetry.gd` | Rocket drawing, generated sounds, playtest log (JSON lines) |

`ship`, `mission`, `campaign`, `progress`, `parts`, `market` and `advisor` are plain `RefCounted` logic with no nodes or drawing. Keep them that way, because the bots and the economy simulation run on them headless.

## Things that are easy to break

- **Time is calendar time, not real time.** Each player has their own clock in `campaign.clocks`, in days. A launch costs one day, however long it takes to play. Do not add rewards that favour whoever clicks faster.
- **Only the moon landing is a race.** It is settled by calendar time once the rival's clock has passed that point. Milestones can be done by both players, and weekly contracts belong to their `holder`. The header comment in `campaign.gd` still describes the older exclusive contracts.
- **Moon programme.** The landing only counts once `moon_steps()` is empty. The rehearsal and the win never count in the same flight. Early milestones must not give legs or Luna as special parts, that made a win in week 4 possible without the two most expensive researches. `settle()` ends the race as soon as `earliest_landing()` of the rival is too late.
- **Duel flights.** Three per player and week after the last calendar day, equal for both, so nobody gains from clicking faster. They run as `simulation` with `duel_flight` set. `main._duel_over()` holds the weekly report while someone who is behind can still answer.
- **Per-step checks.** Mission checks hang on `ship.on_step`, so they also run during time skip. Do not move them to `_process`.
- **Precision.** `ship.gd` keeps position and velocity in separate floats (64-bit) because `Vector2` is 32-bit and jitters at moon distance.
- **Saves are JSON**, so every number loads as a float. Convert to `int` in `from_dict`, give new fields a default, and handle old saves. Rule changes that break saves go through `"rules"` and `_upgrade()` in `campaign.gd`.
- **Special parts** have their own uid and live in `Parts.special`. Use `Parts.part(id)` and `Parts.base_of(id)`, not `Parts.PARTS[id]`, for anything in a player's stack.
- **Circular loading.** `hangar`, `flight`, `menu` and `draft` hold `view` or `main` untyped on purpose.
- **Hangar layout.** Each view adds its hit areas to `hits` while drawing, and `lab_layout()` is the one source for picture, mouse and movement in the lab. Messages, hold bars and hints share the strip above the key help, so nothing covers content.
- **Sealed bids.** Both players see the whole screen. Nothing in the market, the lab or the bets may show or sound different once someone has bid. The lab marks what the full money can pay (`_in_reach`), only `Campaign.can_buy()` counts the free money. `tests/hangar.gd` checks it.
- **Bid reveal.** Before `Report.TURN` nothing may depend on the bids, neither picture nor sound, and the background is opaque because the hangar behind it shows money. The first press only reveals, the second continues.
- **Contract names.** The board always shows the full name, `Widgets.slim()` narrows only the longest. The fullest board has four weekly contracts (two picked, two from the tender), thirteen milestones and the moon. `tests/hangar.gd` checks every name, the gaps and overlaps on it.
- **Settlement sum.** `view.earned` is the real difference in money and science since launch. Every credit needs a line, `tests/hoehepunkte.gd` checks that the lines add up.
- **Effects.** They use their own random generator, stay in their half and never hold input. Shaking moves only `flight`, not `flight.panel`.
- **World layers.** Every layer follows one perspective (`LENS / distance`) and its patterns hang on fixed cells around the body, never on the frame, a random number or the zoom. Fast layers fade out through `_calm()`. The whole rim of the earth map is land, because every landing is on land. Check changes with consecutive frames (`GRUPPEN="folge bahnen"`).
- **Menus.** The pause page must cover everything, because bids and prices may stand behind it. "Neues Spiel" never overwrites a save without the question, and the cursor starts on "Abbrechen". `tests/menues.gd` checks both. Desktops send mouse events for a resting pointer when a window opens or closes, so only real movement (`NUDGE`) or a click may move the cursor.
- **Controls page.** `Menu.CONTROLS` lists actions, the key names come from `Controls.names()`, so they follow the real bindings. The short names in hangar, flight and result come from the same place through `Controls.labels()`, `Controls.SHORT` only lists the actions. Pass `Controls.on_pad(player)` when drawing a key: only pad buttons are round. `tests/menues.gd` checks both.
- **Input.** Read it through `Controls` or `view.pressed()`, which ignores the key press that caused a view change. New actions need keys for both players, a pad binding and labels.
- **Balance.** After changing costs, rewards or parts, run `wirtschaft.gd` and compare the median win week and flight count before and after. Baseline: "partie" (estimated from the match of 2026-12-24) week 6, 46 flights, "mensch" week 11, 81 flights. What sets the pace is the number of moon flights, not the prices.

## Conventions

- Colours come from `Style`, never as new hex values in a view. Orange means player 1, blue player 2, gold a reward. `style.gd` holds only data, so the logic scripts may load it.
- UI text, comments and domain names are German with real umlauts in text (`wissen`, `kapsel`, `trenner`). Keep it that way. Address the players as "ihr" or "du".
- Tabs for indentation, typed GDScript, `##` doc comments. Scripts load each other with `preload` constants, not `class_name`.
- Units: tonnes, kilonewtons, metres, seconds.
- Commit the `.uid` files next to the scripts. `.godot/` is ignored.
