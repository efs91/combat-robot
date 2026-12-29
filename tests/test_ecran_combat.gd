extends SceneTree
## Sac et equipement pendant un combat (les cases survivent aux vues du serveur), fenetre du serveur, version du jeu :
## godot --headless --path . -s res://tests/test_ecran_combat.gd

const ServerLost := preload("res://scripts/ui/server_lost.gd")

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	await process_frame
	var net: Node = root.get_node("Net")
	var s = (load("res://scripts/rpg/rpg_screen.gd") as GDScript).new()
	s.solo_save_dir = "user://test_ecran"
	root.add_child(s)
	await process_frame
	var c: Dictionary = RpgWorld.new_character("essai", "a", "Essai", "#ff0000", {})
	s.store = RpgStore.new("user://test_ecran")
	var w := RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(c)
	s.cid = "essai"
	s.world = w
	s._build_game()
	s.set_process(false)
	s._me = (w.view("essai")["c"] as Dictionary).duplicate(true)
	s._me["eq"]["arme"] = {"id": "epee_5", "q": 1, "dur": 90.0, "uid": 7}
	s._me["inv"][0] = {"id": "epee_5", "q": 1, "dur": 80.0, "uid": 8}
	s._me["inv"][1] = {"id": "potion_vie_1", "q": 5}
	s._me["barre"] = [{"t": "item", "id": "potion_vie_1"}]
	for win in [s.win_char, s.win_quests, s.win_skills]:
		win.visible = true
	s._inv_sig = ""
	s._update_windows()
	s._update_quick()
	await process_frame
	var bag: Array = s.inv_grid.get_children()
	var eq: Array = s.eq_grid.get_children()
	var skills: Array = s.skills_box.get_children()
	var bar: Array = s.quick.get_children()
	check(bag.size() == RpgWorld.bag_places() and s.poche_grid.get_child_count() == RpgWorld.POCHE.size(), "toutes les cases du sac")
	# un coup : l'arme s'use, l'XP et l'or bougent, une potion est bue
	s._me = s._me.duplicate(true)
	s._me["eq"]["arme"]["dur"] = 89.0
	s._me["or"] = 999
	s._me["inv"][1]["q"] = 4
	s._update_windows()
	s._update_quick()
	await process_frame
	check(s.inv_grid.get_children() == bag and s.eq_grid.get_children() == eq, "les cases restent en place pendant le combat")
	check(s.skills_box.get_children() == skills, "la fenetre des competences aussi")
	check(s.quick.get_children() == bar and s.quick.get_child(0).tooltip_text.contains("(4)"), "la barre du bas aussi, avec la bonne quantite")
	# boire une potion : toutes les potions de la barre se grisent, puis se degrisent peu a peu ; un sort aussi
	var hero: RpgWorld.Ent = w.pc("essai")
	var sid := str(RpgData.section("competences").keys().filter(func(k): return float(RpgData.skill(k)["recharge"]) >= 5.0)[0])
	w.chars["essai"]["inv"][1] = {"id": "potion_vie_1", "q": 5}
	check(w.command("essai", {"k": "use", "i": 1}) == "", "une potion bue")
	check(w.command("essai", {"k": "use", "i": 1}) != "", "pas deux coup sur coup")
	hero.skill_cd[sid] = w.time + float(RpgData.skill(sid)["recharge"])
	s._me["recharges"] = (w.view("essai")["c"] as Dictionary)["recharges"]
	s._me["barre"] = [{"t": "item", "id": "potion_vie_1"}, {"t": "item", "id": "potion_mana_1"}, {"t": "skill", "id": sid}, {"t": "item", "id": "parchemin_retour"}]
	s._update_quick()
	var veils: Array = [0, 1, 2].map(func(k): return s.quick.get_child(k).get_meta("recharge"))
	check(veils.all(func(v): return v.visible and v.left / v.total > 0.95), "potions et sort grises")
	check(veils[0].number.text == "" and veils[2].number.text != "", "le chiffre reste sur le sort")
	check(not s.quick.get_child(3).has_meta("recharge"), "pas de voile sur un parchemin")
	veils[0]._process(0.5)
	check(absf(veils[0].left / veils[0].total - 0.5) < 0.05, "a moitie degrisee apres 0,5 s")
	s._sync_recharges()   # une vue en retard de 0,5 s remet a l'heure du serveur
	check(veils[0].left > 0.9, "remise a l'heure du serveur")
	for i in 11:
		w.step()
	s._me["recharges"] = (w.view("essai")["c"] as Dictionary)["recharges"]
	s._update_quick()
	check(not veils[0].visible and not veils[1].visible and veils[2].visible, "potions pretes apres 1 s, le sort attend encore")
	check(w.command("essai", {"k": "use", "i": 1}) == "", "et on peut vraiment reboire")
	var slots: Array = RpgData.rules()["emplacements"]
	var arme: Button = eq[slots.find("arme")].get_meta("case")
	check(arme.item["dur"] == 89.0 and arme.tooltip_text.contains("89"), "l'usure est a jour dans l'infobulle")
	check(bag[1].item["q"] == 4, "la quantite est a jour dans le sac")
	# un objet change de case : seules ces deux cases sont refaites
	s._me = s._me.duplicate(true)
	s._me["inv"][3] = s._me["inv"][0]
	s._me["inv"][0] = null
	s._update_windows()
	var now: Array = s.inv_grid.get_children()
	check(now.size() == bag.size() and now[0] != bag[0] and now[3] != bag[3] and now[1] == bag[1], "objet deplace")
	check(now[3].item["uid"] == 8 and now[0].item.is_empty(), "le bon objet dans la bonne case")
	# carte : en ville, le plan avec les commerces ; retour a la carte du monde
	s.view.w = w.w
	s.view.h = w.h
	s.view.tile = w.tile
	for tid in s._map_towns():
		s._map_show_town(str(tid))
		var npcs: Dictionary = s._map_npcs()
		var here: Array = npcs.keys().filter(func(n: Variant) -> bool: return str(npcs[n].get("ville", "")) == str(tid))
		var listed: int = s.map_side.get_children().filter(func(n: Node) -> bool: return n is Button and not n.is_queued_for_deletion()).size()
		check(listed == here.size() and s.map_back.visible, "%s : %d commerces et personnages" % [s.map_title.text, listed])
	s.win_map.visible = true
	await process_frame
	await process_frame
	s._map_show_town("")
	check(s._map_town == "" and not s.map_back.visible, "retour a la carte du monde")
	# hors d'une ville : la carte s'ouvre zoomee autour de moi ; ensuite je la bouge et la zoome librement
	var me := Vector2(1700, 1500)
	s.view.w = 4800   # le monde en ligne (les Grandes Routes)
	s.view.h = 4480
	s.view.me_id = 1
	s.view.rows = [[1, "pc", "", me.x * w.tile, me.y * w.tile, 1, 1, 1, 0, 1, "", "", "#ffffff"]]
	s.view.by_id = {1: s.view.rows[0]}
	print("  moi : ", s.view.me_pos() / w.tile)
	s.win_map.visible = false
	s._toggle_map()
	await process_frame
	await process_frame
	var cell: float = s.big_map.size.y / s.view.h
	var mid: Vector2 = (s.map_frame.size * 0.5 - s.big_map.position) / cell
	print("  zoom ", s._map_zoom, "  cases visibles ", s.map_frame.size / cell, "  centre ", mid)
	check(absf(s.map_frame.size.y / cell - 940.0) < 5.0, "zoom de depart de la carte")
	check(mid.distance_to(s.view.me_pos() / w.tile) < 2.0, "centree sur moi")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = s.map_frame.size * 0.5
	for i in 12:
		s._map_input(wheel)
	s._map_fit()
	check(s._map_zoom == 1.0, "on peut dezoomer jusqu'au monde entier")
	var town: Dictionary = s._map_towns()[s._map_towns().keys()[0]]
	s.view.rows[0][3] = float(town["x"]) * w.tile
	s.view.rows[0][4] = float(town["y"]) * w.tile
	s._toggle_map()
	s._toggle_map()
	check(s._map_town != "", "en ville : le plan de la ville")
	s._map_show_town("")
	await process_frame
	await process_frame
	check(absf(s.map_frame.size.y / (s.big_map.size.y / s.view.h) - 940.0) < 5.0, "bouton « Carte du monde » : meme zoom de depart")
	s.view.w = w.w
	s.view.h = w.h
	s.view.me_id = 0
	s.view.rows = []
	s.view.by_id = {}
	# version du jeu
	var lnk: Node = net.link
	var seen := [0]
	net.outdated.connect(func() -> void: seen[0] += 1)
	print("  version : ", lnk.version())
	lnk.s_version(lnk.version())
	await process_frame
	check(seen[0] == 0, "bonne version : aucun message")
	lnk.s_version("1-autre-autre")
	await process_frame
	check(seen[0] == 1, "mauvaise version : message")
	# chevaux : le serveur accepte les commandes, on achete, on monte, le panneau suit, on descend (le cheval est perdu)
	for k in ["horse_buy", "horse_ride", "corps"]:
		check(net.RPG_CMDS.has(k), "commande acceptee par le serveur : " + k)
	var e: RpgWorld.Ent = w.ents[w.pc_of["essai"]]
	var hc: Dictionary = w.chars["essai"]
	hc["niveau"] = 10
	hc["or"] = 5000
	for id in w.ents:
		if w.ents[id].kind == "npc" and w.ents[id].type.contains("transport"):
			e.pos = w.ents[id].pos
			s._npc = w.ents[id].type
			break
	w.command("essai", {"k": "horse_buy", "h": "cheval_1"})
	check(w.find_item("essai", "cheval_1") >= 0 and int(hc["or"]) == 4000, "cheval achete")
	s._me = w.view("essai")["c"]
	s.win_npc.visible = true
	s._fill_npc()
	var labels: Array = s.npc_box.find_children("*", "Label", true, false).map(func(l: Label) -> String: return Langue.lire(l.text))
	check(labels.any(func(t: String) -> bool: return t.begins_with("Cheval de selle")), "le vendeur montre les chevaux")
	check(Langue.lire(RpgItemIcon.tooltip({"id": "cheval_1", "q": 1})).contains("Monture"), "infobulle du cheval")
	w.command("essai", {"k": "horse_ride", "on": true})
	s._me = w.view("essai")["c"]
	s._update_job()
	check(e.horse == 1 and s.horse_btn.visible and Langue.lire(s.horse_btn.text).begins_with("Descendre") and s.horse_bar.get_parent().visible, "a cheval")
	if s.view.has_method("_horse"):   # vue 2D
		s.view.setup(w.w, w.h, w.tile, w.sector)
		s._refresh()
		await process_frame
		var row: Array = s.view.row(s.view.me_id)
		for dir in [Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:   # profil, face, dos
			e.direction = dir
			s._refresh()
			s.view.queue_redraw()
			await process_frame
			await process_frame
		check(s.view._horse(row) == 1 and s.view._seat(row) > 0.0, "la vue dessine le cheval")
		for i in range(1, 6):
			var tex: Texture2D = load("res://assets/rpg/animations/montures/cheval_%d.png" % i)
			check(tex != null and tex.get_width() == 1440 and tex.get_height() == 480, "planche du cheval %d" % i)
	w.command("essai", {"k": "horse_ride", "on": false})
	check(e.horse == 0 and w.find_item("essai", "cheval_1") < 0, "descendre : le cheval s'en va")
	# serveur muet : 10 s sans aucune vue
	var lost := [0]
	net.disconnected.connect(func(_m: String) -> void: lost[0] += 1)
	s.remote = true
	net.rpg = {"sectors": [], "new": false, "view": {}, "asked": {}, "info": {}}
	for i in 38:
		s._process(0.25)
	check(lost[0] == 0, "9,5 s sans nouvelle : rien")
	for i in 4:
		s._process(0.25)
	check(lost[0] == 1, "plus de 10 s : serveur perdu")
	net.rpg = {}
	# mes coordonnees : les memes nombres que les briques, sur la petite carte et sur une grande (repere_y different)
	for repere: int in [int(w.map_section("monde")["repere_y"]), 700]:
		w.layout["monde"] = (w.map_section("monde") as Dictionary).merged({"repere_y": repere}, true)
		s.map_layout = w.layout
		var vue: Dictionary = w.view("essai")
		s.view.rows = vue["e"]
		s.view.me_id = vue["me"]
		check(s._coords() == Vector2i(roundi(hero.pos.x), roundi(w.block_y(hero.pos.y))), "coordonnees : %s" % str(s._coords()))
		s._me = vue["c"]
		s._update_hud()
		check(s.coords_lbl.text == "x %d   y %d" % [roundi(hero.pos.x), roundi(w.block_y(hero.pos.y))], "ecrites sur la mini-carte : %s" % s.coords_lbl.text)
	# fenetre
	var clicks := [0]
	for i in 2:
		ServerLost.show_box(root, "Le serveur ne répond plus", "texte", "Bouton", func() -> void: clicks[0] += 1)
	check(get_nodes_in_group("server_lost").size() == 1 and paused, "une seule fenetre, jeu en pause")
	var b: Button = get_nodes_in_group("server_lost")[0].find_children("*", "Button", true, false)[0]
	b.pressed.emit()
	await process_frame
	check(clicks[0] == 1 and not paused, "le bouton agit")
	print("TESTS ECRAN: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)
