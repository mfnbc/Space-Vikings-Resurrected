# Space Vikings Resurrected: the game

A Godot 4 game in GDScript, grown from a faithful remake of *Space Vikings* (Apple II, 1982). README.md tells the remake. The
project root is this directory (`res://`). This file is a digest of what is decided; do not reopen it in a patch.

## What the game is

- Everybody keeps a book and goes by it. News and orders move only by ship, so books differ, and the game is over whose book
  counts. The world runs with or without the player.
- No plot armour: one set of rules for the person and for rivals. A rule that only the person meets is a fault.
- Every way of playing needs a check. No number is tuned to get a wished history; a rule stays only if it mends a measured fault.
- Keep it cheap and simple; replace a rule rather than add one. Backstory a brief gives is not a feature.
- Quarrels are never made by a rule. They may come of two honest books.
- No manual flight: no joystick or mouse flying. The player chooses from menus by key, then watches.

## Layout

- `scripts/core/`: the headless game. RefCounted, no nodes, no screen, no autoload; all chance from one seeded generator, so the
  same seed and the same choices give the same history.
- `scripts/rules/*_rules.gd`: static functions on plain values. No nodes, no clock; chance comes in as a seed or a Callable.
- `scripts/flight/`, `scripts/world/`, `scripts/ui/`: screens. They call rules and hold none. Console programs are coroutines:
  `await console.menu(title, items, said)`, `ask_yes_no`, `ask_number`, `say`.
- `autoload/game_state.gd` (`GameState`): state shared by screens. The core never reaches into it.
- `tests/check_<x>.gd` + `.tscn` hold code to known answers (`_is`, `_near`, a line `WRONG ...`, exit 1); `tests/drive_<x>` play a
  screen by keys; `*_run`, `*_habits`, `*_measures` measure and breed; `*_play` are terminal games.
- `data/`: star chart (sources and licence in `data/STARS.md`), bred styles written by the `_run` scenes. Never edit styles by hand.

Run one check: `godot --headless --fixed-fps 60 --path . res://tests/check_career.tscn`. Run all: `nu tools/run_checks.nu`; some:
`nu tools/run_checks.nu career settlers`. A script error does not change the exit code: look for `SCRIPT ERROR`.
Lines are at most 160 characters and a file at most 1000 lines (gdlint).

## The career (scripts/core), the game being built

Money is in seasons of the best land's yield; a season is about half a year; a game is 200 seasons, a life is judged over 60.

- `career.gd`: bands set out from home (Sol), sail, raid, settle. As many set out as the loot brought home would fit out, and one if
  home's book knows of nobody abroad. A band's number is its name.
- `career_bots.gd`: one way of playing with a few dials; the dials are bred by `tests/career_run.gd`. What the raided do has no
  dials: the cheapest to them over 20 seasons (bear it, pay, show empty land, share their own, raid back).
- `lands.gd`: a planet is endless and no band is a match for one. Places are drawn when seen; the country round a place is the four
  cells beside it. Land is never taken by force: a fight would ruin it.
- `land.gd`: a place yields its LIVING times its PEOPLE. People are born slowly or brought for money. Under one person is empty.
- `settlers.gd`: people a full holding cannot feed look for land: the best empty place in their book, else they go and look, else they
  ask to be let in for a share. If a place is taken they put their book right and go on. Guests may leave.
- `books.gd`: every holding, ship, group and home has its own book: the newest word on each place. A book changes only by seeing a
  place or by meeting. No rule may use what is not in the actor's book or before his eyes. `deeds` and `history` are for tests.
- `outlook.gd`: what anybody expects of land, guests and raiding. Raiding counts what space does to the crew; without that, bands
  run away in number.
- Fitness: a season in space wears a crew, a season under gravity mends most of it. It is what ties ships to land.
- `voyages.gd`, `star_chart.gd`: real stars within 20 light-years. A voyage is at most 4 jumps of 8 light-years and one season. Nobody
  sails where he could not come home from.
- `life.gd`: the person is one band among others. `tests/check_life.gd` holds that a person playing a rival's style gives the same
  history, deed for deed. `tests/life_play.gd` is the terminal game.

Not decided, so do not build: governments, votes, whose book is gone by, money as a promise, common watches, claims to land.

Apart from it: `small_court*.gd` and `court_*.gd` (a ruler and rivals sharing revenue) are games of their own and no part of the
career. `game_core.gd` and the band, region, realm, government, fiscal and news rules are earlier studies.

## The orbital game (scripts/flight, scripts/rules)

- Units are scale-free (`orbit_rules.gd`, header): length in planet radii, speed in the surface circular speed v0, acceleration in
  surface gravity. No kilometres or seconds in rules. `ApproachRules.MINUTES` turns time into minutes.
- Energy is propellant: one point is one unit of mass, a full tank 62. The drive is deuterium fusion, exhaust speed 40 v0.
- A pass at the planet is a choice among cards the navigator computes (`approach_rules.gd`): fly-bys, which are never held, and stops
  (L2, geosync, low orbit). Landing is the one-way door. Leaving means being 25 radii out, then jump.
- Everything is drawn true size. What is too small to see gets an icon on the map and a bracket in the window, never a bigger body.
- The gravity well is told in numbers, not drawn.
- The planet's fighters are off (`CombatRules.fighters_enabled`) until the tower defence. Do not remove their code.
- Console: arrows and Enter, a letter for each item, Escape goes back one menu.
