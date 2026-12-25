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
- scripts/core/career.gd and career_bots.gd: the raider's career: bands from home, the planets of the real stars, holdings on them, raids and land; bands evolved by tests/career_run.gd (within six minutes; small populations and games of 120 seasons, for time). A planet is huge: no band is a match for one, its good land does not run out and nothing done there wears it. Only places somebody has dealt with are kept (`places`). A raid hits one holding and mostly slips through (SLIP times the crew's fitness). The raided do what is cheapest to them over 20 seasons (Bots.choices: bear it, pay, show empty land, share their own, raid back); taking a holding by force is left out as it ruins the land. What a raider without land would be content with counts what space does to his crew. No dials for them: one population evolves. Money is in seasons of the best land's yield, a season is about half a year. Most numbers are those of exercises/land_and_ruin.py.
- scripts/core/land.gd, a place on a planet: land yields by its people. A place has the most it can yield (LIVING) and its people as a part of those it can feed (PEOPLE); it yields the product. Who settles comes with his crew, a tenth of what the best land feeds; more come for money (`bring`, PEOPLE_PRICE, one dial BRING) or are born (GROWTH). Places drawn with somebody on them are full, a shared part comes with its people, and who leaves or dies leaves behind whom he brought and who was born there; a place with less than one person on it is empty (the best land feeds FEEDS). Places are weighed by `prospect`, what they would leave a season over 20 seasons with his crew and money; raids and news go by what is yielded now. Who lives on land moves to empty land he knows if it promises more.
- scripts/core/lands.gd, the base of career.gd: the places of every planet and who knows what of them. A planet is endless: each landing is a plain of its own, drawn cell by cell when somebody sees it, and the country round a place is the four cells beside it, so neighbours have the places between them in common.
- scripts/core/outlook.gd: what anybody expects over HORIZON seasons of land, of guests and of raiding. Raiding counts what space takes from a crew and what home gives back, by the game's own wear and the best round of raids and rest (`sound`): 9.86 of 20 seasons of a fit crew, one voyage from home. Without it bands bred at the holdings run away in number.
- scripts/core/settlers.gd, need for land: the people a full holding cannot feed leave it, a crew at a time, with its book. They do what promises most: go to the best empty land in it, go on and look (4 steps a season), or ask a holding with room to let them in. Hosts are nearly always folk: a band with land fills it with people for its money. If somebody lives there already they hear it there, their book is put right, and they try the next: no quarrel is made. Guests and holder part equally what both gain over what each has without the other; guests leave, or are given more, when something better is known. Who finds raiding better than any land buys a ship at the full price, if the holding has the money; by the arithmetic above nobody does so now. A band without land may be let in on the same terms (`lodging`).
- Fitness (career.gd `fit`, `best`): a season in space takes WEAR of it, a season at home or on land of one's own mends MEND of what is missing, a part of each loss never returns. It multiplies the chance to slip through and what is left of a crew that is caught, and nothing else.
- scripts/core/life.gd: one raider's life among the bands of career.gd, by the same rules all through. The court (small_court.gd) is no part of it. tests/life_play.gd is the terminal game, tests/life_habits.gd plays simple habits, tests/talk.gd holds the questions and answers all terminal games share, tests/court_talk.gd the small court's text. His own surplus people set out by themselves; he is asked (`lets`) when a group wants to live on his land or a guest wants more, and may answer once for all, for his own people and for strangers apart; without land he may ask to be let in.
- No plot armour: the person is one band among others in career.gd, and answers who raids him with the choices a rival has; tests/check_life.gd holds that a person playing a rival's style gives the same history, deed for deed, all his life.
- Own books (scripts/core/books.gd): every holding, every ship, every group on its way and home has a book of its own: for each place the newest word it has heard (when, holder, what the place can yield, people), for each band whether it roams. Books are only changed by seeing a place and by meeting: when two meet both have the newer word of each. A ship calls at one holding of a planet, raider and raided meet, holdings visit each other (every season one step off, one in n seasons n steps off, up to 4), and planets a voyage apart do, one holding of each, the less the more jumps. A book can be wrong and nobody is told so. No rule may use knowledge that is not in the actor's book or before his eyes. `deeds` and `history` are for tellers and tests.
- career.gd has no fixed number of bands: each season as many set out as the loot brought home since would fit out, and one if home's book knows of nobody abroad (who has land is not). With own books half as many bands set out as when each planet had one ledger (measured). News of land draws nobody: counted as it once was it sends thousands. A game runs 200 seasons, a life is judged over 60. A band's number is its name. The person sets out in a season he chooses.
- `scripts/core/star_chart.gd` reads `data/stars.json`: the 80 real star systems within 20 light-years, worlds marked known or projected (one multiplier for optimism). Data only. Made by `tools/make_star_chart.py`; sources, licence (CC BY-SA 4.0) and doubts in `data/STARS.md`.
- `scripts/core/voyages.gd` is the career's map, worked out once: Sol is home, the planets are the 12 other systems with a world that voyages join to it. A voyage is at most 4 jumps of at most 8 light-years and one season; a yard at every world makes the drive good again. A ship leaves every place with its tank filled as far as its loot pays, at one price, and a band (or the person) sails only where it could still come home from without another gain (Voyages.reach, on Bots.filled): from Sol a tank reaches 7 of the 12, the other five are reached with loot from those. Ordinary ships go between all places one voyage apart, the less the more jumps.
