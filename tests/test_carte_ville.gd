extends SceneTree
## Le plan des villes (touche M) : la photo est là et remplit le cadre, le zoom et le glisser restent dedans, un nom se clique.
## godot --headless --path . -s res://tests/test_carte_ville.gd

const PV := preload("res://scripts/rpg/plan_ville.gd")

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


## La photo couvre-t-elle tout le cadre ?
func plein(s: Control) -> bool:
	var r: Rect2 = s._map_photo_rect()
	r.position += s.big_map.position
	return r.grow(1.0).encloses(Rect2(Vector2.ZERO, s.map_frame.size))


func molette(s: Control, sens: int, fois: int) -> void:
	for i in fois:
		var ev := InputEventMouseButton.new()
		ev.button_index = sens
		ev.pressed = true
		ev.position = Vector2(80, 60)
		s._map_input(ev)


func _init() -> void:
	await process_frame
	var s = (load("res://scripts/rpg/rpg_screen.gd") as GDScript).new()
	s.solo_save_dir = "user://test_carte"
	root.add_child(s)
	await process_frame
	s.store = RpgStore.new("user://test_carte")
	var w: RpgWorld = preload("res://scripts/rpg/monde_routes.gd").new()   # le monde principal, celui des photos
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("essai", "a", "Essai", "#ff0000", {}))
	s.cid = "essai"
	s.world = w
	s._build_game()
	s._setup_world_view({"w": w.w, "h": w.h, "tile": w.tile, "sector": w.sector, "grandes_routes": w.atlas_png, "villes_interieurs": true, "villes_quartiers": true})
	s.set_process(false)
	s._me = (w.view("essai")["c"] as Dictionary).duplicate(true)
	s.game_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	s.game_root.size = Vector2(1920, 1080)   # un ecran normal ; sur un ecran bien plus large, les cotes restent sombres
	s.win_map.visible = true
	await process_frame
	print("monde ", w.w, "x", w.h, ", plans d'interieur : ", s.map_layout.has("buildings"))
	for tid: String in s._map_towns():
		s._map_show_town(tid)
		await process_frame
		await process_frame
		var photo: Texture2D = s._map_photo()
		check(photo != null and photo.get_size().x >= 1890, "%s : photo %s" % [tid, photo.get_size() if photo != null else Vector2.ZERO])
		if photo == null:
			continue
		check(plein(s), "elle remplit le cadre %s" % s.map_frame.size)
		var base: float = s._map_zoom
		molette(s, MOUSE_BUTTON_WHEEL_DOWN, 3)
		check(is_equal_approx(s._map_zoom, base) and plein(s), "on ne dezoome pas plus loin que la ville")
		molette(s, MOUSE_BUTTON_WHEEL_UP, 12)
		check(is_equal_approx(s._map_zoom, base * 4.0) and plein(s), "zoom x4 au plus, toujours dans la photo")
		s.big_map.position += Vector2(90000, -90000)
		s._map_clamp()
		check(plein(s), "glisser loin : la photo ne quitte pas le cadre")
	s._map_show_town("")
	check(s._map_photo() == null and s._map_zoom <= 24.0, "retour a la carte du monde")
	print("TOUT EST BON" if fails == 0 else "%d ECHEC(S)" % fails)
	quit(1 if fails > 0 else 0)
