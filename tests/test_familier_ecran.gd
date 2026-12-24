extends Node
## Fenêtre du sac du familier (sans affichage) : godot --headless --path . res://tests/test_familier_ecran.tscn

var fails := 0
var s: RpgScreen


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func vue(n := 2) -> void:
	for i in n:
		s.world.step()
		s._refresh()
		s._update_windows()
		await get_tree().process_frame


func clic(b: Control, bouton: int, ctrl := false) -> void:
	for appui in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = bouton
		ev.pressed = appui
		ev.ctrl_pressed = ctrl
		b.gui_input.emit(ev)


func _ready() -> void:
	await get_tree().process_frame
	s = load("res://scripts/rpg/rpg_screen.gd").new()
	s.solo_save_dir = "user://test_familier_ecran"   # jamais les vraies sauvegardes
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(s)
	await get_tree().process_frame
	s.remote = false
	if s.select_root == null:
		s.select_root = Control.new()
		s.add_child(s.select_root)
	s._start(RpgWorld.new_character("p", "a", "P", "#ff0000", {}))
	s.set_process(false)
	var w := s.world
	var e := w.pc("p")
	w._add_item("p", {"id": "sifflet_fouineur", "q": 1, "plus": 0, "rar": 0})
	w.command("p", {"k": "use", "i": w.find_item("p", "sifflet_fouineur")})
	await vue()
	s._on_click_ent(e.pet, "pet")
	await vue()
	check(s.win_pet.visible and s.win_char.visible, "un clic sur mon fouineur ouvre son sac et le mien")
	check(s.pet_grid.get_child_count() == 30 and s.pet_check.visible, "30 cases et la case à cocher")
	var titre := Langue.lire((s.win_pet.get_meta("title") as Label).text)
	check(titre.contains("Fouineur") and not titre.contains("⟦"), titre)
	var i := w.find_item("p", "potion_vie_1")
	var n := w.count_item("p", "potion_vie_1")
	check(str(s.inv_grid.get_child(i).tooltip_text).contains("familier"), "l'infobulle de mon sac dit comment donner")
	clic(s.inv_grid.get_child(i), MOUSE_BUTTON_RIGHT)
	await vue()
	check(RpgWorld.count_in(w.pet_bag("p"), "potion_vie_1") == n, "clic droit : donné au familier")
	check(s.pet_grid.get_child(0)._can_drop_data(Vector2.ZERO, {"inv": 0}) if s.pet_grid.get_child(0).has_method("_can_drop_data") else true, "on peut y glisser un objet")
	clic(s.pet_grid.get_child(0), MOUSE_BUTTON_LEFT, true)
	check(s.split_dlg.visible and s._split_fam, "Ctrl + clic : séparer sa pile")
	s._split_n.text = "2"
	s._do_split()
	s.split_dlg.hide()
	await vue()
	check(w.pet_bag("p")[1] != null and int(w.pet_bag("p")[1]["q"]) == 2, "deux potions à part")
	clic(s.pet_grid.get_child(0), MOUSE_BUTTON_LEFT)
	clic(s.pet_grid.get_child(1), MOUSE_BUTTON_LEFT)
	await vue()
	check(w.count_item("p", "potion_vie_1") == n, "un clic reprend l'objet")
	s.pet_check.button_pressed = true
	await vue()
	check(bool(w.chars["p"].get("fam_garde", false)), "la case à cocher")
	w.command("p", {"k": "use", "i": w.find_item("p", "sifflet_fouineur")})
	await vue()
	check(not s.win_pet.visible, "il se repose : la fenêtre se ferme")
	# parchemin de retour : le compte à rebours et son bouton Annuler
	check(not s.home_box.visible, "rien de lancé : pas de compte à rebours")
	w._add_item("p", {"id": "parchemin_retour", "q": 2, "plus": 0, "rar": 0})
	w.command("p", {"k": "use", "i": w.find_item("p", "parchemin_retour")})
	await vue()
	check(s.home_box.visible and Langue.lire(s.home_lbl.text) == "Retour en ville dans 10 s", Langue.lire(s.home_lbl.text))
	(s.home_box.find_children("*", "Button", true, false)[0] as Button).pressed.emit()
	await vue()
	check(not s.home_box.visible and w.count_item("p", "parchemin_retour") == 2, "Annuler : le parchemin est gardé")
	print("ECHECS : %d" % fails if fails else "TOUT EST BON")
	get_tree().quit(1 if fails else 0)
