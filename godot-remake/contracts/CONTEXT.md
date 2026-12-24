# What the coder needs to know about this game (kept short on purpose; the coach keeps it current)

Give this file to the model with `-f [contracts/CONTEXT.md, ...]`. It is a digest of decisions, not the design notes.

## The game
- A raider ship takes one planet at a time. A pass at the planet is a choice among CARDS the navigator computes
  (scripts/rules/approach_rules.gd `cards`); the player picks, then watches. Decisions are named choices with a few
  readouts; the physics stays under the hood. Only what feeds energy and the fight/economic decisions is modelled.
- Energy is propellant: one point = one unit of propellant mass; `orbit_rules.energy_cost(dv, energy)`. A full tank is 62.
- Units are scale-free (orbit_rules.gd header): length in planet radii, speed in the surface circular speed v0,
  acceleration in surface gravity. Do not put kilometres or seconds in rules.
- One gravity well (the planet) is the only frame. The ship arrives from hyperspace at the edge of flat space.
- The planet answers a pass: INVITE (to stay), TRIBUTE (pay to see the ship go), or SHUT (doors closed).
- Rules are deterministic: no randomness of their own; a seed or a Callable comes in. Any copy can replay a result.

## Decided, so do not reopen
- No manual flight controls in anything new: no joystick or mouse flying. Choices are menus and keys; fights and
  landings are watched, automated.
- The console is a text interface (NetHack/vi): arrows highlight, Enter selects, each item has a mnemonic letter,
  Escape goes one menu back. Arrow keys are assumed present; vi keys are a nicety, not required.
- Y (or H) asks the destination then jumps; N is nav data.
- Everything is drawn true size (planets, defenders). What is too small to see gets an ICON on the map (fixed pixel size, at the
  true position, its true size in the label) and a MARKER (a bracket) in the real window; never a bigger body.
- The well is shown as numbers (energy, delta-v), not as a picture: the map is the near region only, no L-points plotted.
- Backstory is not a feature: do not build the reasons the world is as it is.

## The commitment ladder (decided)
- Leaving is position only: be at the edge of flat space (25 radii) and jump; no escape speed needed.
- Places by exit cost: L2 (nearly free, no time), geosync (about 0.4 energy, about 2 days), low orbit (about 1.5), then
  landing, which is the one-way door (at the 1 g cap take-off needs the daring option). Parking itself is almost free;
  the energy sinks are the arrival brake, take-off, and tribute.
- The tender meets the ship in flat space at the arrival point, not at L2.
- Two kinds of rung: PASSES (hyperbolic fly-bys: a card, an aim trim, a short window, never held) and STOPS (captured
  and held: L2, geosync, low orbit: the places table). A fly-by is the least committed move.

## Not built yet (do not build unless the brief says so)
- Lagrange-point start and a table of places with reach/upkeep/leave energy; the friendly occupation; names.

## Where things are
- Rules: scripts/rules/*_rules.gd (static funcs). Their checks: tests/check_*_rules.gd (+ .tscn).
- Screens and programs: scripts/flight/*.gd. Drivers (play a screen with keys): tests/drive_*.gd (+ .tscn).
- Console programs are coroutines: `await console.menu(title, items, said)`, `ask_yes_no`, `ask_number`, `say`.
- State shared across screens: autoload/game_state.gd (`GameState`).

## The drive and burn times (decided 2026-12-19)

- The in-system drive is a deuterium-deuterium fusion reaction drive. Exhaust speed is fixed (ve = 40 v0, SHIP.ve). The technology dial is the ship's specific power alpha in W per kg: acceleration = 2 * eta * alpha / ve. Proposed alpha is 300 kW/kg with eta 0.5, which is about 0.1 g.
- In the game's units, 1 g is one v0 per unit of time, so a burn of dv takes dv / accel units of time, and ApproachRules.MINUTES converts units to minutes.
- A burn is "instant" only if it is a small share of the local orbit. Near the planet it is not: a 1 v0 burn takes about 2.5 hours at 0.1 g. Burn time and its share of the local orbit belong to every move.
- Not built: finite-burn paths, the arrival brake as a long film. Burns are still treated as instant in the energy and the film.

## The headless core (decided 2026-12-19)

- The game is being rebuilt as a headless core first: scripts/core/game_core.gd, a RefCounted (no Node, no screen, no autoload) that owns all state as one plain Dictionary and one seeded RandomNumberGenerator. `legal_actions()` returns the menu (each an {id, kind, label, energy, days, ...}); `apply(id)` charges it and returns an Array of event dictionaries, the script for a later film. Bots play through the same two calls.
- A rules file stays a set of static functions on plain values; the core calls them. Never reach into the GameState autoload from the core: take values as arguments.
- The core is deterministic: same seed and same action ids give the same events.
- Two modes (2026-12-19): the core is multi-actor. An actor has a role, "raider" or "planet", its own state and its own menu: legal_actions(actor_id) and apply(actor_id, id). A person or a bot can drive any actor; the core steps the rest by their policies. Later, a planet's sent raiders and embedded holdings are actors owned by an actor.

## Layers (2026-12-19)

- Build the game in layers: layer 0 is economy and physics only (plain functions of numbers, no actors' minds): the orbital rules and scripts/rules/fiscal_rules.gd (the cost of paying a soldier in coin or in land). Layer 1 is politics on top (the realm toy's government, owners and bands, which use layer 0's costs). The core then holds actors.
- Layer 0 also has surprise_rules.gd (raid window = response time - time on target; settlements and deployments) and news_rules.gd (couriers are jumps, news is old, a response must be worth three jumps).
- Layer 1 starts with governance_rules.gd: the most a distant sponsor can demand before a governor does better by leaving, and the standing that follows (province, tributary, vassal, ally).
- band_rules.gd (layer 1): when a roaming band does better as a province's paid protector, from the pressure the roaming bands put on unguarded provinces.
- region_rules.gd (layer 1): a seeded region of provinces and bands played round by round (raid, settle, cut, dismiss, leave), with the dials foresight, own_threat and share.
- government_rules.gd (layer 1): one government shared by an office holder and strongmen (shares of force, revenue, appointments; claim; prestige), with the moves assert and usurp and the dials threat, sanction and leads.
- scripts/core/court_core.gd: the shared government as a playable four-seat game. A round is give_orders(orders) (standing payments, public works, one secret deal), apply_round(choices) (one action and whom to back, a seat), then settle(kept) if somebody owes for a deal. Players and bots see only view(seat), legal_actions(seat) and told(events, seat), never the state.
- scripts/core/court_bots.gd: the eight bot styles (orders, choose, keeps), on a view only. tests/court_run.gd is the bot tournament (about 4.5 minutes), tests/court_play.gd the terminal game. Balance rule: every style needs a check that grows with its success.
- scripts/core/small_court.gd and small_court_bots.gd: the smallest court (a ruler splits the revenue, others challenge), with one bot of seven dials. tests/evolve_run.gd evolves 100 of them (about 4.5 minutes). A new rule stays only if it fixes a fault this shows.
- tests/small_court_play.gd: the small court in the terminal, a person against styles from data/small_court_styles.json (written by evolve_run.gd). tests/small_court_habits.gd plays simple human habits against them, to find easy wins.
- scripts/core/career.gd and career_bots.gd: the raider's career (bands from home, the planets of the real stars, raids, tribute, land), bands and governors evolved by tests/career_run.gd (about four minutes). A raid lands in one place and takes at most what is there (scripts/rules/land_rules.gd): each planet is four districts of 0.25, he lands where there is most to take, of like ones in the first, and each regrows alone. A protector who turns, and the tribute asked for, are under the same cap. A payment above 0.18 of a season brings an expedition, as a raid does; a broken word is forgotten slowly. A governor weighs a grant by how often raiders have called by his own ledger (`calls`), so a planet nobody has raided grants nothing; about four planets in 12 have a protector.
- scripts/core/life.gd: one raider's life, joining career.gd (until he has land) to small_court.gd (the planet's government). tests/life_play.gd is the terminal game, tests/life_habits.gd plays simple habits, tests/court_talk.gd holds the shared terminal text.
- No plot armour: the person is one band among others in career.gd (same rule for news, same death, no loans, same governors); tests/check_life.gd holds that a person playing a rival's style gives the same history until he has land. The court at a planet is his alone, a rival's land has none.
- scripts/core/districts.gd: the planet a person has land on, opened: a district a seat of its court, the first the most open. What each makes, has lost and its last raid are read from the planet's own ledger by land_rules.gd, and equal what career.gd holds for a folded planet bit for bit. Opening changes nothing: it is a reading for the person, and the governor weighs him as he does a rival (judging his guard by the ruler's own district was tried and cost him 30% of his first stay). tests/check_districts.gd holds it.
- Ledgers: in career.gd each place writes its own deeds, a line a deed, never changed; a book is how many lines of each ledger a place knows. It changes only when a ship arrives (a band's, or an ordinary one between neighbours, by chance from their outputs). Belief about anybody (opinion) is worked out from the book. No rule may use knowledge no ship brought. An expedition comes back to the planet that asked for it after EXPEDITION_LAG seasons, goes once to where that planet's book last places the band, and rarely finds it; if it does, it strikes with chance WIN. "gone" marks a band leaving home.
- career.gd has no fixed number of bands: each season as many set out as the gains newly heard at home would fit out, and one if nobody known is abroad. A game runs 200 seasons, a life is judged over 60. A band's number is its name. The person sets out in a season he chooses.
- `scripts/core/star_chart.gd` reads `data/stars.json`: the 80 real star systems within 20 light-years, worlds marked known or projected (one multiplier for optimism). Data only. Made by `tools/make_star_chart.py`; sources, licence (CC BY-SA 4.0) and doubts in `data/STARS.md`.
- `scripts/core/voyages.gd` is the career's map, worked out once: Sol is home, the planets are the 12 other systems with a world that voyages join to it. A voyage is at most 4 jumps of at most 8 light-years and one season; a yard at every world makes the drive good again. A ship leaves every place with its tank filled as far as its loot pays, at one price, and a band (or the person) sails only where it could still come home from without another gain (Voyages.reach, on Bots.filled): from Sol a tank reaches 7 of the 12, the other five are reached with loot from those. Ordinary ships go between all places one voyage apart, the less the more jumps.
