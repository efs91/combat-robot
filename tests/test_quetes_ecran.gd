extends Node
## Fenêtres des quêtes (sans affichage) : godot --headless --path . res://tests/test_quetes_ecran.tscn

var fails := 0
var s: RpgScreen


func check(ok: bool, what: String) -> bool:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1
	return ok


func vue(n := 2) -> void:
	for i in n:
		s.world.step()
		s._refresh()
		s._update_windows()
		await get_tree().process_frame


## Tout le texte affiché dans une fenêtre, dans la langue du jeu.
func texte(c: Node) -> String:
	var out := ""
	for x in c.find_children("*", "Control", true, false):
		if (x is Label or x is Button) and not x.is_queued_for_deletion():
			out += Langue.lire(str(x.text)) + "\n"
	return out


func clic(c: Node, debut: String) -> bool:
	for x in c.find_children("*", "Button", true, false):
		if not x.is_queued_for_deletion() and Langue.lire(str(x.text)).begins_with(debut):
			x.pressed.emit()
			return true
	return false


func chez(pnj: String) -> void:
	var w := s.world
	var e := w.pc("p")
	e.pos = RpgQuetes.place(w, pnj) + Vector2(0, 24)
	e.task = {"k": "idle"}
	w._regrid(e)
	w._talk(e, w.ents[w.npc_ids[pnj]])
	await vue()


func _ready() -> void:
	await get_tree().process_frame
	s = load("res://scripts/rpg/rpg_screen.gd").new()
	s.solo_save_dir = "user://test_quetes_ecran"   # jamais les vraies sauvegardes
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(s)
	await get_tree().process_frame
	s.remote = false
	if s.select_root == null:
		s.select_root = Control.new()
		s.add_child(s.select_root)
	s._start(RpgWorld.new_character("p", "a", "P", "#ff0000", {}))
	s.set_process(false)
	var c: Dictionary = s.world.chars["p"]
	c["niveau"] = 30
	c["quetes"] = {"e1_1": {"etat": "finie"}, "q1_loupiot": {"etat": "finie"}}
	await vue()
	# une question : la proposer, l'accepter, se tromper, trouver
	await chez("flanelle")
	check(s.win_npc.visible and texte(s.npc_box).contains("Quarante-deux Germain"), "Flanelle propose sa quête")
	check(texte(s.npc_box).contains("Objets :") and not texte(s.npc_box).contains("⟦"), "récompense, tout est traduit")
	check(clic(s.npc_box, "Accepter"), "bouton Accepter")
	c["quetes"].get("e1_5", {})["e"] = 0
	await vue()
	check(texte(s.tracker).contains("Temps restant") and texte(s.tracker).contains("0 / 6"), "suivi : compteur et temps")
	s.win_quests.visible = true
	s._inv_sig = ""
	await vue()
	check(texte(s.quests_box).contains("Étape 1 sur 2"), "journal : étape 1 sur 2")
	RpgQuetes.avancer(s.world, s.world.pc("p"), "e1_5", 6)
	await vue()
	check(texte(s.quests_box).contains("Celui qui ronfle") and texte(s.quests_box).contains("très bien élevé"), "journal : la question et son indice")
	check(clic(s.quests_box, "Celui qui brille"), "mauvaise réponse")
	await vue()
	check(s.win_recit.visible and texte(s.recit_box).contains("impatience") and texte(s.recit_box).contains("Celui qui ronfle"), "on me répond, je peux réessayer")
	check(clic(s.recit_box, "Celui qui ronfle"), "bonne réponse")
	await vue()
	check(texte(s.recit_box).contains("Va voir Flanelle"), "retour chez Flanelle")
	await chez("flanelle")
	check(clic(s.npc_box, "Valider"), "bouton Valider")
	await vue()
	check(texte(s.recit_box).contains("laine de Germain") and str(c["quetes"]["e1_5"]["etat"]) == "finie", "la fin de l'histoire")
	# le suivi : les étapes faites, celle en cours avec son compteur, rien sur la suite
	c["quetes"]["e1_6"] = {"etat": "en_cours", "n": 3, "e": 2}
	await vue()
	var suivi := texte(s.tracker)
	check(suivi.contains("Étape 3 sur 4") and suivi.contains("→ Repêcher 8 pavés — le Gué-Luisant  3 / 8"), "suivi : l'étape en cours")
	check(suivi.find("✓ Parler à Tessel") >= 0 and suivi.find("✓ Parler à Tessel") < suivi.find("✓ Battre 10 loupiots"), "suivi : les étapes faites, dans l'ordre")
	check(not suivi.contains("Défendre"), "suivi : rien sur l'étape suivante")
	c["quetes"].erase("e1_6")
	# sept quêtes à étapes : le suivi reste dans l'écran, petit ou grand
	var avant: Dictionary = c["quetes"].duplicate(true)
	for q in ["e1_6", "e1_1", "e1_2", "e1_3", "e1_4", "e1_7", "e5_1"]:
		c["quetes"][q] = {"etat": "en_cours", "n": 0, "e": 2}
	for h: int in [720, 1080]:
		get_window().size = Vector2i(1280 * h / 720, h)
		get_window().content_scale_size = get_window().size
		await vue(4)
		s._inv_sig = ""
		await vue(4)
		var bas := s.tracker.get_global_rect().end.y
		check(bas <= h, "suivi à sept quêtes : bas à %d sur %d, %d cadres" % [bas, h, s.tracker.find_children("*", "PanelContainer", true, false).size()])
	c["quetes"].clear()
	c["quetes"].merge(avant)
	s._inv_sig = ""
	await vue()
	# quête finie : on voit encore ce qu'on a fait, et chez qui aller
	c["quetes"]["e1_6"] = {"etat": "en_cours", "n": 0, "e": 4}
	c["quetes"]["q2_champimoisi"] = {"etat": "en_cours", "n": 50}
	await vue()
	for boite: Control in [s.tracker, s.quests_box]:
		suivi = texte(boite)
		check(suivi.contains("✓ Le Gué-Luisant ne tient plus  (4/4)") and suivi.contains("✓ Défendre le Gué-Luisant") and suivi.contains("→ Va voir Sage Plouf"), "quête à étapes finie")
		check(suivi.contains("✓ Battre 50 champimoisis  50 / 50") and suivi.contains("→ Va voir " + Langue.lire(RpgData.label("v2_quetes"))), "quête simple finie")
	c["quetes"].erase("e1_6")
	c["quetes"].erase("q2_champimoisi")
	# une énigme dans l'ordre
	c["quetes"]["e5_1"] = {"etat": "en_cours", "n": 0, "e": 2}
	s._inv_sig = ""
	await vue()
	for t in ["Celui qui creuse", "Celui qui transporte", "Celui qui trie"]:
		check(clic(s.quests_box, t), t)
		await vue()
	check(texte(s.quests_box).contains("3. Celui qui trie"), "ordre choisi affiché")
	clic(s.quests_box, "Celui qui vend")
	await vue()
	check(int(c["quetes"]["e5_1"]["e"]) == 3, "énigme résolue")
	# réplique d'un PNJ, et suite chez le même
	c["quetes"]["e7_7"] = {"etat": "en_cours", "n": 0, "e": 1, "pris": true}
	s.world._add_item("p", {"id": "qo_e7_7_b", "q": 1, "plus": 0, "rar": 0})
	await chez("marchand_potions")
	check(texte(s.npc_box).contains("Elle retire ses lunettes"), "Mamie Fiole répond")
	check(clic(s.npc_box, "Continuer"), "bouton Continuer")
	for i in 12:
		await vue(1)
	check(texte(s.npc_box).contains("six lignes"), "la suite chez la même personne")
	# l'alchimiste garde sa fenêtre d'alchimie, et montre ses quêtes à côté
	await chez("alchimiste")
	check(s.win_alc.visible and s.win_npc.visible, "alchimiste : ses deux fenêtres")
	# cartes et objets de quête
	s._map_show_town("")
	s.win_map.visible = true
	c["quetes"]["e1_4"] = {"etat": "en_cours", "n": 0, "e": 1}
	await chez("carat_1")
	await vue(8)
	check((s._me["suivi"] as Dictionary)["e1_4"].has("x"), "la quête est placée sur la carte")
	check(s._npc_outside(s.map_layout["pnj"]["flanelle"]) and not s._npc_outside(s.map_layout["pnj"]["v5_quetes"]), "PNJ des villes et d'ailleurs")
	for i in 5:
		s.view.queue_redraw()
		s.big_dot.queue_redraw()
		s.mini_dot.queue_redraw()
		await vue(1)
	for d: String in ["persos", ""]:
		var dossier: String = "user://test_quetes_ecran/" + d
		for f in DirAccess.get_files_at(dossier):
			DirAccess.remove_absolute(dossier.path_join(f))
		DirAccess.remove_absolute(dossier.trim_suffix("/"))
	print("TESTS ECRAN DES QUETES: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	get_tree().quit(1 if fails > 0 else 0)
