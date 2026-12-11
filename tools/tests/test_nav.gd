extends Node
## godot --headless res://tools/tests/test_nav.tscn

func _ready() -> void:
	await get_tree().process_frame
	var W := preload("res://scripts/world.gd")
	var w = W.new()
	add_child(w)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	var b = w.bunker
	print("NAV polys: ", b.nav_region.navigation_mesh.get_polygon_count(), " lamps ", b.lamps.size())
	var map: RID = b.nav_region.get_navigation_map()
	NavigationServer3D.map_force_update(map)
	var pairs := [["comm", "corr_e"], ["corr_w", "rest_a"], ["corr_m", "app_a"], ["corr_m", "off_a"], ["corr_m", "guard_a"], ["corr_e", "stairs_a"], ["corr_e", "zone_a"], ["rest_b", "off_b"], ["comm", "guard_b"], ["app_b", "off_b"]]
	var fails := 0
	for p in pairs:
		var from: Vector3 = b.wp(p[0])
		var to: Vector3 = b.wp(p[1])
		var path := NavigationServer3D.map_get_path(map, from, to, true)
		var end_ok := path.size() > 0 and path[path.size() - 1].distance_to(to) < 0.5
		print("PATH ", p[0], "->", p[1], " pts=", path.size(), " ok=", end_ok)
		if not end_ok:
			fails += 1
	print("NAV_FAILS=", fails)
	get_tree().quit(fails)
