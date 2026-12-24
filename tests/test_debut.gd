extends Node
## Fenêtre de la première partie (sans affichage) : godot --headless --path . res://tests/test_debut.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func entrer(c: Dictionary) -> RpgScreen:
	var s: RpgScreen = load("res://scripts/rpg/rpg_screen.gd").new()
	s.solo_save_dir = "user://test_debut"   # jamais les vraies sauvegardes
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(s)
	await get_tree().process_frame
	s.remote = false
	if s.select_root == null:
		s.select_root = Control.new()
		s.add_child(s.select_root)
	s._start(c)
	s.set_process(false)
	for i in 3:
		await get_tree().process_frame
	return s


func _ready() -> void:
	await get_tree().process_frame
	var s := await entrer(RpgWorld.new_character("p", "a", "Pim", "#ff0000", {}))
	var f := s.win_debut
	check(f.visible, "nouveau personnage : la fenêtre s'affiche")
	var textes := f.find_children("*", "Label", true, false).map(func(l: Label) -> String: return Langue.lire(l.text))
	print("       ", textes)
	check(textes.any(func(t: String) -> bool: return t.contains("Sage Plouf")) and not textes.any(func(t: String) -> bool: return t.contains("⟦") or t.contains("{")), "elle parle du Sage Plouf")
	var ecart := (f.get_global_rect().get_center() - s.get_global_rect().get_center()).abs()
	check(ecart.x < 2.0 and ecart.y < 2.0 and f.size.y < 300.0, "au milieu de l'écran, petite (%s, écart %s)" % [f.size, ecart])
	(f.find_children("*", "Button", true, false)[-1] as Button).pressed.emit()
	s._refresh()
	check(not f.visible, "« Compris » la ferme, elle ne revient pas")
	f.visible = true
	s.world.chars["p"]["quetes"] = {"q_bienvenue": {"etat": "en_cours", "n": 0}}
	s._refresh()
	check(not f.visible, "elle part dès que j'ai une quête")
	s.queue_free()
	var vieux := RpgWorld.new_character("v", "a", "Ancien", "#ff0000", {})
	vieux["niveau"] = 12
	s = await entrer(vieux)
	check(not s.win_debut.visible, "personnage de niveau 12 : pas de fenêtre")
	print("RESULTAT : %d echec(s)" % fails)
	get_tree().quit(fails)
