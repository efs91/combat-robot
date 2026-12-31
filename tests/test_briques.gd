extends SceneTree
## Les briques arrivent petit a petit, avec les 3 premieres quetes de programmation :
## godot --headless --path . -s res://tests/test_briques.gd

var fails := 0
var w: RpgWorld
var h: RpgWorld.Ent
var ed: Control   # BlockEditor : charge plus tard, il a besoin des sons du jeu


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func B(t: String, p := {}) -> Dictionary:
	return BlockDefs.make(t, p)


## Les briques que montre la fenetre du joueur en ce moment.
func palette() -> Array:
	ed.set_palier(int(w.view("h")["c"]["briques"]))
	var out: Array = []
	for cat in BlockDefs.PALETTE:
		if BlockDefs.LEVEL_CATS[ed.level].has(cat):
			for x in ed._palette_entries(cat):
				out.append(str(x[0]))
	return out


## Toutes les briques d'un programme, meme celles posees dans les cases.
func utilisees(v: Variant) -> Array:
	var out: Array = []
	if v is Dictionary:
		if v.has("t") and (BlockDefs.DEFS.has(v["t"]) or BlockDefs.REPORTERS.has(v["t"])):
			out.append(str(v["t"]))
		for k in v:
			out += utilisees(v[k])
	elif v is Array:
		for x in v:
			out += utilisees(x)
	return out


func jouer(piles: Array, seconds: float, fini: Callable) -> void:
	var prog := BlockDefs.sanitize(piles)
	var la := palette()
	var manque := utilisees(prog).filter(func(t: String) -> bool: return not la.has(t))
	check(manque.is_empty(), "le programme n'utilise que des briques de la palette %s" % str(manque))
	w.chars["h"]["programmes"] = {"principal": prog}
	w.vm.set_running("h", true)
	var i := 0
	while i < int(seconds / RpgWorld.DT) and not fini.call():
		h.hp = maxf(h.hp, h.hp_max * 0.2)
		w.step()
		i += 1


func aller(pnj: String) -> void:
	w.vm.set_running("h", false)
	h.pos = (w.ents[int(w.npc_ids[pnj])] as RpgWorld.Ent).pos + Vector2(0, 40)


func quete(q: String, k: String) -> String:
	aller("maitre_quetes")
	return w.command("h", {"k": k, "q": q})


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	ed = load("res://scripts/ui/block_editor.gd").new()
	root.add_child(ed)
	ed.set_mode("rpg")
	var c := RpgWorld.new_character("h", "a", "Eleve", "#ff0000", {})
	c["eq"]["arme"] = c["inv"][0]
	c["inv"][0] = null
	h = w.ents[w.join(c)]
	var champ := Vector2(3080, w.world_y(192 * 32 - 3700))

	print("Au debut")
	print("   ", palette())
	check(palette().size() == 7 and palette().has("g_pickup"), "7 briques au debut, avec « ramasser »")
	check(ed.palette_box.get_child_count() > 7, "la palette dit comment avoir les suivantes")
	c["quetes"]["q_bienvenue"] = {"etat": "finie"}
	c["niveau"] = 2
	check(not w.quests_available("h").has("q_potion_auto") and not w.quests_available("h").has("q_combo"), "les deux autres quetes attendent")
	check(quete("q_premier_programme", "quest_accept") == "", "quete niveau 2 acceptee")
	h.pos = champ
	var boucle := B("forever")
	boucle["c"] = [B("g_target_near"), B("g_attack")]
	jouer([BlockDefs.make_stack([B("start"), boucle], 0, 0)], 300.0, func() -> bool: return w.quest_done("h", "q_premier_programme"))
	check(palette().size() == 7, "toujours 7 briques tant que la quete n'est pas rendue")
	check(quete("q_premier_programme", "quest_done") == "", "quete niveau 2 rendue")

	print("Apres la premiere")
	print("   ", palette())
	check(palette().size() == 12 and palette().has("g_use") and not palette().has("g_skill") and not palette().has("g_attack_go"), "les briques de la potion sont la")
	c["niveau"] = 3
	check(quete("q_potion_auto", "quest_accept") == "", "quete niveau 3 acceptee")
	h.pos = champ
	w._add_item("h", {"id": "potion_vie_1", "q": 20, "plus": 0, "rar": 0})
	h.hp = h.hp_max * 0.3
	var si := B("if", {"cond": {"t": "lt", "a": {"t": "g_hp_pct"}, "b": "40"}})
	si["c"] = [B("g_use")]
	boucle["c"] = [si, B("wait")]
	jouer([BlockDefs.make_stack([B("start"), boucle], 0, 0)], 60.0, func() -> bool: return w.quest_done("h", "q_potion_auto"))
	check(quete("q_potion_auto", "quest_done") == "", "quete niveau 3 rendue")

	print("Apres la deuxieme")
	print("   ", palette())
	check(palette().size() == 20 and palette().has("g_skill") and palette().has("g_attack_go"), "les briques des competences sont la")
	c["niveau"] = 3   # la quete a pu le faire monter
	check(not w.quests_available("h").has("q_combo"), "la troisieme attend le niveau 4")
	c["niveau"] = 4
	check(quete("q_combo", "quest_accept") == "", "quete niveau 4 acceptee, chez le meme PNJ")
	c["maitrises"] = {"epee": 4}
	c["competences"] = {"coup_puissant": 1}
	w._derive(h)
	h.mp = h.mp_max
	h.pos = champ
	var prete := B("if_else", {"cond": {"t": "g_skill_ready", "sk": "coup_puissant"}})
	prete["c"] = [B("g_skill")]
	prete["e"] = [B("g_attack")]
	boucle["c"] = [B("g_target_near"), prete]
	jouer([BlockDefs.make_stack([B("start"), boucle], 0, 0)], 600.0, func() -> bool: return w.quest_done("h", "q_combo"))
	check(quete("q_combo", "quest_done") == "", "quete niveau 4 rendue")

	print("Apres la troisieme")
	var toutes := palette()
	check(toutes.size() > 200 and toutes.has("fn_def") and toutes.has("g_each"), "toutes les briques (%d)" % toutes.size())
	for q in ["q_premier_programme", "q_potion_auto", "q_combo"]:
		check(str(RpgData.quest(q)["pnj"]) == "maitre_quetes" and str(RpgData.quest(q).get("fin", "")) != "", "%s : %s" % [q, Langue.lire(str(RpgData.quest(q)["fin"])).left(60)])

	print("Les evenements")
	var evs := toutes.filter(func(t: String) -> bool: return t.begins_with("ev_"))
	check(evs.size() == 5 and ["ev_hp_low", "ev_attacked", "ev_cart_hit", "ev_dead", "ev_button"].all(func(t: String) -> bool: return evs.has(t)), "le depart et 5 evenements %s" % str(evs))
	ed.set_mode("rts")
	var strat: Array = ed._palette_entries("evenements").map(func(x: Array) -> String: return str(x[0]))
	check(["ev_full", "ev_failed", "ev_manual", "ev_created", "ev_enemy"].all(func(t: String) -> bool: return strat.has(t)), "le mode strategie garde les siens (%d)" % strat.size())
	ed.set_mode("rpg")
	# un ancien programme garde ses evenements, et ils partent ; vie et mana se reglent sur le meme bloc
	var notes := func(ev: String, p: Dictionary, v: String) -> Dictionary: return BlockDefs.make_stack([B(ev, p), B("set_var", {"v": v, "n": "1"})], 0, 0)
	var prog := BlockDefs.sanitize([notes.call("ev_hp_low", {"n": "40"}, "a"), notes.call("ev_hp_low", {"jg": "mana", "n": "20"}, "b"),
		notes.call("ev_mp_low", {"n": "20"}, "c")] + BlockDefs.EV_CACHES.slice(1).map(func(t: String) -> Dictionary: return notes.call(t, {}, t))
		+ [notes.call("ev_cart_hit", {}, "d")])
	check(prog.filter(func(s: Dictionary) -> bool: return s["t"] == "stack").size() == 17, "un ancien programme n'en perd aucun")
	check(str(prog[0]["c"][0]["p"]["jg"]) == "vie", "« quand ma vie passe sous » reste sur la vie")
	w.vm.set_running("h", false)
	h.pos = (w.ents[int(w.npc_ids["maitre_quetes"])] as RpgWorld.Ent).pos
	h.task = {"k": "idle"}
	h.hp = h.hp_max
	h.mp = h.mp_max
	c["programmes"] = {"principal": prog}
	w.vm.set_running("h", true)
	var vars := func() -> Array: return ["a", "b", "c"].map(func(k: String) -> bool: return (w.vm.ctxs["h"].vars as Dictionary).has(k))
	for i in 5:
		w.step()
	check(vars.call() == [false, false, false], "rien tant que tout va bien")
	h.mp = h.mp_max * 0.1
	for i in 5:
		w.step()
	check(vars.call() == [false, true, true], "le mana bas : le nouveau reglage et l'ancien bloc %s" % str(vars.call()))
	h.hp = h.hp_max * 0.3
	for i in 5:
		w.step()
	check(vars.call() == [true, true, true], "la vie basse")
	for ev in BlockDefs.EV_CACHES.slice(2):
		w.vm.fire(h, ev, {})
	for i in 10:
		w.step()
	check(BlockDefs.EV_CACHES.slice(2).all(func(t: String) -> bool: return (w.vm.ctxs["h"].vars as Dictionary).has(t)), "les anciens evenements partent toujours")
	h.cart = 0
	var bete := w._new_ent("pet", "", h.pos)
	bete.owner = h.id
	w._spawn_bandits(bete, h)
	for i in 10:
		w.step()
	check((w.vm.ctxs["h"].vars as Dictionary).has("d") and (w.vm.ctxs["h"].vars as Dictionary).has("ev_bandits"), "des bandits arrivent : « quand mon transport est attaque » part")

	print("L'aide")
	var sans := toutes.filter(func(t: String) -> bool: return ed._aide(t) == "" or Langue.texte("aide." + t, "en") == Langue.texte("aide." + t, "fr"))
	check(sans.is_empty(), "chaque brique a son aide, en francais et en anglais %s" % str(sans))
	for t in ["var", "list"]:
		check(ed._aide(t) != "", "aide de « %s »" % t)
	print(ed._aide("g_skill"))

	print("Les personnages d'avant")
	for cas in [[12, {}, 3], [3, {}, 0], [3, {"q_premier_programme": {"etat": "finie"}}, 1], [4, {"q_combo": {"etat": "en_cours", "n": 2}}, 2], [4, {"q_combo": {"etat": "finie"}}, 3]]:
		var v := RpgWorld.new_character("v", "b", "Ancien", "#00ff00", {})
		v.erase("briques")
		v["niveau"] = cas[0]
		v["quetes"] = cas[1]
		w.join(v)
		check(int(w.view("v")["c"]["briques"]) == cas[2], "niveau %d %s : palier %d" % [cas[0], str((cas[1] as Dictionary).keys()), cas[2]])
		w.leave("v")
	print("TESTS BRIQUES: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)
