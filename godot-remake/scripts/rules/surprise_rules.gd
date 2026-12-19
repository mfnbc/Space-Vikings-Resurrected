extends RefCounted
## The surprise layer, layer 0: two clocks and the gap between them. One is how long a raid needs on target,
## the approach in, the dwell and the way out; the other is how long the defender needs to answer it, the light
## lag from the sensor that would see the raid, its decision, and -- where no force stands ready -- the run out
## from help and the time to get moving. Their difference is the window: what is left of the raid's time on
## target after the defender has answered. Plain numbers, no actors, no screen, no autoload;
## tests/check_surprise_rules.gd holds the figures. Every number in the table below is a first guess to be
## tuned by play.

const NavigatorRules = preload("res://scripts/rules/navigator_rules.gd")
const NewsRules = preload("res://scripts/rules/news_rules.gd")

## A planet radius in metres.
const R_M := 6.371e6
## The speed of light in metres per second.
const C_MS := 299792458.0

## What a raid on each place faces, one row per target: the core planet; an outlier colony far from its sponsor;
## a moon colony 50 radii out; a yard at the L2 saddle; a belt station about 1.5 AU from help; an outer-planet
## outpost about 5 AU from help. Each row is {"help_R": distance in planet radii from the nearest defended place
## that can send help, "sensor_R": distance in planet radii from the target to the sensor that would see a raid,
## "on_spot": whether a standing force is already there, "decision_h": hours to decide, "mobilize_h": hours to get
## a force moving when none is on the spot, "approach_R": planet radii a raider must cover from where it arrives to
## where it acts, "dwell_h": hours the raid needs on target, "kind": the String "SETTLEMENT" or "DEPLOYMENT",
## "prize": an Array of Strings -- for a settlement ["LAND", "PEOPLE", "CAPITAL", "CHARTS", "STANDING"], for a
## deployment ["FUEL", "GOODS", "HULLS"], "sponsor_ly": distance in light-years to the sponsor that must answer
## (0.0 where help is in the same system), "rotation_h": hours between reliefs of a deployment crew
## (0.0 for a settlement), "force": the standing force on the spot relative to a core planet garrison of 1.0}.
const TARGETS := {
	"CORE": {"help_R": 0.0, "sensor_R": 1.0, "on_spot": true, "decision_h": 0.5, "mobilize_h": 0.0, \
		"approach_R": 24.0, "dwell_h": 6.0, "kind": "SETTLEMENT", \
		"prize": ["LAND", "PEOPLE", "CAPITAL", "CHARTS", "STANDING"], \
		"sponsor_ly": 0.0, "rotation_h": 0.0, "force": 1.0},
	"OUTLIER": {"help_R": 0.0, "sensor_R": 1.0, "on_spot": false, "decision_h": 12.0, "mobilize_h": 24.0, \
		"approach_R": 24.0, "dwell_h": 6.0, "kind": "SETTLEMENT", \
		"prize": ["LAND", "PEOPLE", "CAPITAL", "CHARTS", "STANDING"], \
		"sponsor_ly": 1.7, "rotation_h": 0.0, "force": 0.2},
	"MOON": {"help_R": 50.0, "sensor_R": 50.0, "on_spot": false, "decision_h": 2.0, "mobilize_h": 6.0, \
		"approach_R": 0.2, "dwell_h": 6.0, "kind": "DEPLOYMENT", \
		"prize": ["FUEL", "GOODS", "HULLS"], "sponsor_ly": 0.0, "rotation_h": 720.0, "force": 0.1},
	"YARD": {"help_R": 235.0, "sensor_R": 235.0, "on_spot": false, "decision_h": 2.0, "mobilize_h": 6.0, \
		"approach_R": 0.2, "dwell_h": 4.0, "kind": "DEPLOYMENT", \
		"prize": ["FUEL", "GOODS", "HULLS"], "sponsor_ly": 0.0, "rotation_h": 1440.0, "force": 0.1},
	"BELT": {"help_R": 35000.0, "sensor_R": 35000.0, "on_spot": false, "decision_h": 12.0, "mobilize_h": 12.0, \
		"approach_R": 0.05, "dwell_h": 4.0, "kind": "DEPLOYMENT", \
		"prize": ["FUEL", "GOODS", "HULLS"], "sponsor_ly": 0.0, "rotation_h": 2160.0, "force": 0.1},
	"OUTER": {"help_R": 117000.0, "sensor_R": 117000.0, "on_spot": false, "decision_h": 24.0, \
		"mobilize_h": 24.0, "approach_R": 0.5, "dwell_h": 8.0, "kind": "DEPLOYMENT", \
		"prize": ["FUEL", "GOODS", "HULLS"], "sponsor_ly": 0.0, "rotation_h": 4320.0, "force": 0.1},
}


## The acceleration in metres per second squared: the drive's own at `accel_g` below zero, otherwise `accel_g` g.
static func accel_ms2(accel_g: float = -1.0) -> float:
	return NavigatorRules.G_MS2 * (NavigatorRules.accel() if accel_g < 0.0 else accel_g)


## How long light takes to cross `distance_r` planet radii, in hours.
static func light_lag_hours(distance_r: float) -> float:
	return distance_r * R_M / C_MS / 3600.0


## The time to cover `distance_r` planet radii from rest to rest at constant thrust, half the way accelerating
## and half braking, in hours. It ignores the gravity of any well and the ship getting lighter.
static func travel_hours(distance_r: float, accel_g: float = -1.0) -> float:
	return 2.0 * sqrt(distance_r * R_M / accel_ms2(accel_g)) / 3600.0


## How long the defender needs to answer a raid on `target`, in hours: the light lag from its sensor and its
## decision, plus -- where no force is on the spot -- the run out from help and the time to get moving.
static func response_hours(target: Dictionary, accel_g: float = -1.0) -> float:
	var hours: float = light_lag_hours(target.sensor_R) + target.decision_h
	if not target.on_spot:
		hours += travel_hours(target.help_R, accel_g) + target.mobilize_h \
			+ 2.0 * NewsRules.courier_days(target.sponsor_ly) * 24.0
	return hours


## How long a raid on `target` needs on target, in hours: the approach in, the dwell, and the way out.
static func on_target_hours(target: Dictionary, accel_g: float = -1.0) -> float:
	return travel_hours(target.approach_R, accel_g) * 2.0 + target.dwell_h


## The window a raid on `target` has: how long it needs on target less how long the defender needs to answer.
static func window_hours(target: Dictionary, accel_g: float = -1.0) -> float:
	return response_hours(target, accel_g) - on_target_hours(target, accel_g)


## Whether a raid on `target` can be got in before the defender answers it.
static func raidable(target: Dictionary, accel_g: float = -1.0) -> bool:
	return window_hours(target, accel_g) > 0.0


## Whether `target` is a settlement (a habitable planet with land and people).
static func is_settlement(target: Dictionary) -> bool:
	return target.kind == "SETTLEMENT"


## The crew factor at `hour`: 2.0 at the handover (old and new crews overlap), 0.5 just before relief (the old
## crew is going and the new one has not come), 1.0 otherwise. Returns 1.0 for a target with no rotation schedule.
static func crew_factor(target: Dictionary, hour: float) -> float:
	var rotation_h: float = target.rotation_h
	if rotation_h <= 0.0:
		return 1.0
	var phase: float = fposmod(hour, rotation_h) / rotation_h
	if phase < 0.05:
		return 2.0
	if phase >= 0.9:
		return 0.5
	return 1.0
