extends Node
## Captures d'ecran (avec fenetre) :  godot --path . res://tests/screenshots.tscn -- --out=DOSSIER [--eleve]

var out_dir := "user://captures"
var net: Node
var main: Control


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("capture ", name)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _prog_race() -> Array:
	var rep := BlockDefs.make("until", {"cond": {"w": "mur", "z": 0}})
	var a := BlockDefs.make("if_else", {"cond": {"w": "obstacle", "z": 0}})
	a["c"].append(BlockDefs.make("jump"))
	var b := BlockDefs.make("if_else", {"cond": {"w": "trou", "z": 0}})
	b["c"].append(BlockDefs.make("jump"))
	b["e"].append(BlockDefs.make("move", {"n": "10"}))
	a["e"].append(b)
	rep["c"].append(a)
	return [rep]


func _prog_combat() -> Array:
	var f := BlockDefs.make("forever")
	var c := BlockDefs.make("if_else", {"cond": {"w": "ennemi", "z": 1}})
	c["c"].append(BlockDefs.make("shoot"))
	c["e"].append(BlockDefs.make("move", {"n": "40"}))
	c["e"].append(BlockDefs.make("turn_r", {"n": "30"}))
	f["c"].append(c)
	return [BlockDefs.make("shield_on"), f]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	net = get_node("/root/Net")
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await wait(0.8)
	await shot("1_menu")
	main.name_edit.text = "Capture"
	main._offline()
	await wait(0.5)
	var scr: StudentScreen = main.screen
	scr.map_select.select(0)
	scr._select_map(0)
	scr.editor.set_program(_prog_race())
	scr._on_program_edited()
	scr._flush_program()
	scr._on_test()
	await wait(1.6)
	Input.warp_mouse(Vector2(1060, 330))
	await wait(0.3)
	await shot("2_eleve_course")
	if OS.get_cmdline_user_args().has("--eleve"):
		get_tree().quit()   # seulement l'ecran eleve (verifier un affichage)
		return
	var combat_index := Maps.ids().find("combat_1")
	scr.map_select.select(combat_index)
	scr._select_map(combat_index)
	scr.editor.set_program(_prog_combat())
	scr._on_program_edited()
	scr._flush_program()
	scr._on_test()
	await wait(6.0)
	await shot("3_eleve_combat")
	main._quit_to_menu()
	await wait(0.3)
	net.host("prof", true)
	await wait(0.5)
	var names := ["Léa", "Tom", "Inès", "Noah", "Jade", "Hugo"]
	var i := 0
	for n in names:
		var k: String = n.to_lower()
		var prog := _prog_race() if i % 2 == 0 else _prog_combat()
		net._students[k] = {"name": n, "peer": 1000 + i, "online": true, "group": "", "program": prog,
			"ui": {"m": Vector2(200 + i * 120, 150 + i * 70), "ws": 0, "pal": 0, "drag": "avancer de (50) pas" if i == 1 else ""}}
		net.programs[k] = prog
		net.ui_states[k] = net._students[k]["ui"]
		i += 1
	net.m_groups_auto(3)
	await wait(0.4)
	net.m_create_matches({"map": "combat_1", "format": "groups", "groups": net.lobby["groups"].keys(),
		"pair_groups": true, "duration": 60, "prep": 0})
	await wait(0.4)
	net.m_go(-1)
	await wait(4.0)
	await shot("4_maitre_ecrans")
	var ms: MasterScreen = main.screen
	ms._open_zoom("tom")
	await wait(1.0)
	await shot("5_maitre_zoom")
	ms._close_zoom()
	ms.tabs.current_tab = 2
	await wait(0.5)
	await shot("6_maitre_matchs")
	ms.tabs.current_tab = 3
	await wait(1.5)
	await shot("7_maitre_arene")
	net.reset()
	get_tree().quit()
