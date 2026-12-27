extends SceneTree
## Mes buffs dans mon panneau, ceux du joueur choisi en haut au centre. godot --headless --path . -s res://tests/test_voir_buffs.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	await process_frame
	var s = (load("res://scripts/rpg/rpg_screen.gd") as GDScript).new()
	s.solo_save_dir = "user://test_ecran"
	root.add_child(s)
	await process_frame
	s.store = RpgStore.new("user://test_ecran")
	var w := RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("moi", "a", "Moi", "#ff0000", {}))
	w.join(RpgWorld.new_character("ami", "b", "Lila", "#00ff00", {}))
	s.cid = "moi"
	s.world = w
	s._build_game()
	s.set_process(false)
	var e := w.pc("moi")
	var a := w.pc("ami")
	a.pos = e.pos + Vector2(50, 0)
	w._regrid(a)
	var voir := func() -> void:
		var v := w.view("moi")
		s._me = v["c"]
		s.view.me_id = v["me"]
		s.view.by_id = {}
		for r in v["e"]:
			s.view.by_id[int(r[0])] = r
		s._update_hud()
	voir.call()
	check(not s.my_buffs.visible and s.my_buffs.get_child_count() == 0, "sans buff ni groupe : pas de rangée")

	w.chars["ami"]["competences"] = {"force": 1, "vitesse": 1}
	a.mp = 9999.0
	w.command("ami", {"k": "skill", "s": "force", "t": e.id})
	a.mp = 9999.0
	w.command("ami", {"k": "skill", "s": "vitesse", "t": a.id})
	voir.call()
	var ic: Control = s.my_buffs.get_child(0) if s.my_buffs.get_child_count() > 0 else null
	check(s.my_buffs.visible and s.my_buffs.get_child_count() == 1 and ic.tooltip_text.contains("Force du Gloupon") and ic.tooltip_text.contains("Donné par Lila"), "le buff reçu : son icône, son effet et qui l'a donné")
	check((ic.get_child(-1) as Label).text == "30", "son temps restant")
	w.time += 27.0
	voir.call()
	check(s.my_buffs.get_child(0) == ic and (ic.get_child(-1) as Label).text == "3", "le temps descend, l'icône reste la même")

	print("== les mauvais effets reçus")
	check(not s.my_etats.visible, "aucun : pas de rangée")
	e.buffs["brulure"] = [3.0, w.time + 4.0, 0, "feu", 1]
	e.buffs["vitesse"] = [-0.3, w.time + 2.4, 0, "glace", 1]
	voir.call()
	var ets: Array = s.my_etats.get_children()
	check(s.my_etats.visible and ets.size() == 2 and ets.any(func(n: Control) -> bool: return n.tooltip_text == "Brûlure") and ets.any(func(n: Control) -> bool: return n.tooltip_text == "Ralenti"), "une icône par effet, avec son nom")
	check(ets.map(func(n: Control) -> String: return (n.get_meta("reste") as Label).text) == ["4", "3"], "et son temps restant")
	check(s.my_etats.get_index() == s.my_buffs.get_index() + 1 and s.my_buffs.get_child_count() == 1, "juste sous mes buffs, sans s'y mélanger")
	for k: String in s.STATE_NAMES:
		e.buffs[k] = [-0.3, w.time + 5.0, 0, "", 1]
	voir.call()
	check(s.my_etats.get_child_count() == 6 and s.my_etats.get_children().all(func(n: Node) -> bool: return n.get_child(0) is TextureRect), "les 6 effets ont leur image")
	for k: String in s.STATE_NAMES:
		e.buffs.erase(k)
	voir.call()
	check(not s.my_etats.visible and s.my_etats.get_child_count() == 0, "finis : la rangée disparaît")

	print("== choisir un joueur")
	check(not s.target_box.visible, "personne de choisi")
	s._on_click_ent(a.id, "pc")
	check(s.target_box.visible and s.target_lbl.text.contains("Lila") and s.target_menu.visible and not s.pc_menu.visible, "premier clic : il est en haut au centre, sans menu")
	check(s.target_buffs.get_child_count() == 1 and s.target_buffs.get_child(0).tooltip_text.contains("Vent rapide"), "avec ses buffs")
	a.buffs["gel"] = [1.0, w.time + 5.0, 0, "glace", 1]
	voir.call()
	check(s.target_states.visible and s.target_states.text.contains("5.0 s"), "et ses mauvais statuts")
	s._on_click_ent(a.id, "pc")
	check(s.pc_menu.visible, "deuxième clic : son menu")
	s.pc_menu.hide()

	var m: RpgWorld.Ent = null
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "mob" and not o.dead:
			m = o
			break
	m.pos = e.pos + Vector2(80, 0)
	w._regrid(m)
	voir.call()
	s._on_click_ent(m.id, "mob")
	check(s._sel_pc == 0 and s._sel_target == m.id and s.view.target_id == m.id and not s.target_menu.visible and not s.target_buffs.visible, "un clic sur un monstre : c'est lui qui s'affiche")
	s._on_click_ent(a.id, "pc")
	check(s.view.target_id == a.id and s._sel_target == m.id, "regarder un joueur ne change pas ma cible d'attaque")
	w.time += 60.0
	w._tick_buffs(e)
	w._tick_buffs(a)
	voir.call()
	check(not s.my_buffs.visible and not s.target_buffs.visible, "fini : les icônes partent")
	a.pos = e.pos + Vector2(9000, 0)
	w._regrid(a)
	voir.call()
	check(s._sel_pc == 0 and s.view.target_id == m.id, "parti trop loin : je revois ma cible")
	print("RATES : %d" % fails if fails > 0 else "TOUT EST BON")
	quit(1 if fails > 0 else 0)
