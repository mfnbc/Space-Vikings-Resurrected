extends SceneTree
## Saves a screenshot of the orbital map (the radar) with a defender present.
## Run with:
##   WLR_BACKENDS=headless WLR_RENDERER=pixman cage -- godot --display-driver wayland --path . --script res://tests/shot_radar.gd -- /tmp/radar.png
## A real picture needs a display; headless gives no image.

const FLIGHT := "res://scenes/native_flight.tscn"
const MapRules = preload("res://scripts/rules/map_rules.gd")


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

	# second picture with a transfer from L2 to low orbit, if a second argument is given
	if args.size() > 1:
		var transfer_path := args[1]
		radar.show_transfer(235.0, 6.62, MapRules.SUN_ANGLE + PI - PI)
		radar.pick_transfer(0.5)
		await create_timer(1.0).timeout
		var image2 := root.get_viewport().get_texture().get_image()
		if image2 != null and not image2.is_empty():
			image2.save_png(transfer_path)
			print("saved %s" % transfer_path)

	quit()