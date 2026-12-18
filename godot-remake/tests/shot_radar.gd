extends SceneTree
## Saves a screenshot of the orbital map (the radar) with a defender present.
## Run with:
##   WLR_BACKENDS=headless WLR_RENDERER=pixman cage -- godot --display-driver wayland --path . --script res://tests/shot_radar.gd -- /tmp/radar.png
## A real picture needs a display; headless gives no image.

const FLIGHT := "res://scenes/native_flight.tscn"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else "/tmp/radar.png"

	var state: Node = root.get_node("GameState")
	state.start_new_game()

	var packed := load(FLIGHT)
	var scene: Node = packed.instantiate()
	root.add_child(scene)

	await create_timer(1.0).timeout

	state.orbital_defender_tier = 2
	state.gf_planet_surrendered = false

	var radar: Control = scene.get("_radar")
	radar.open()

	await create_timer(1.0).timeout

	var image := root.get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		print("no image (headless)")
		quit()
		return

	image.save_png(path)
	print("saved %s" % path)
	quit()