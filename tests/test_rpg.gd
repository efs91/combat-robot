extends SceneTree
## Tests du mode Jeu de role : godot --headless --path . -s res://tests/test_rpg.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	_test_world()
	_test_manual()
	_test_clips()
	_test_new_mobs()
	_test_animation_states()
	_test_program()
	_test_save()
	_test_shop_quest()
	_test_skills()
	_test_alchemy()
	_test_party()
	_test_pet()
	_test_teacher()
	_test_regions()
	_test_buttons_regen()
	_test_jewels()
	_test_drop_options()
	_test_skill_ranks()
	_test_two_potions()
	_test_follow_strings()
	_test_trade_inv()
	print("TESTS RPG: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


func new_world() -> RpgWorld:
	var w := RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	return w


func run(w: RpgWorld, seconds: float) -> void:
	for i in int(seconds / RpgWorld.DT):
		w.step()


func B(t: String, p := {}) -> Dictionary:
	return BlockDefs.make(t, p)


func _test_world() -> void:
	print("Monde")
	var w := new_world()
	var mobs := 0
	for e in w.ents.values():
		if e.kind == "mob":
			mobs += 1
	check(mobs >= 60, "monstres places (%d)" % mobs)
	check(w.npc_ids.size() == RpgData.section("pnj").size(), "PNJ places")
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var id := w.join(c)
	var e: RpgWorld.Ent = w.ents[id]
	check(w.in_town(e.pos), "apparition en ville")
	var t0 := Time.get_ticks_msec()
	run(w, 10.0)
	check(Time.get_ticks_msec() - t0 < 3000, "10 s de jeu en %d ms" % (Time.get_ticks_msec() - t0))


func _test_manual() -> void:
	print("Combat a la souris")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	check(w.command("p1", {"k": "equip", "i": 0}) == "", "equiper l'epee")
	check(c["eq"].has("arme"), "epee equipee")
	# le gloubi le plus proche
	var best: RpgWorld.Ent = null
	for o in w.ents.values():
		if o.kind == "mob" and o.type == "gloubi" and (best == null or o.pos.distance_to(e.pos) < best.pos.distance_to(e.pos)):
			best = o
	check(w.command("p1", {"k": "attack", "t": best.id}) == "", "ordre d'attaque")
	run(w, 40.0)
	check(best.dead or not w.ents.has(best.id), "gloubi battu")
	check(int(c["xp"]) > 0 or int(c["niveau"]) > 1, "XP gagnee (%d)" % int(c["xp"]))
	var drops := 0
	for o in w.ents.values():
		if o.kind == "drop":
			drops += 1
	check(drops > 0, "butin au sol (%d)" % drops)


func _test_clips() -> void:
	var view := RpgView.new()
	var old := view._mob_atlas("gloubi")
	check(old != null and not RpgView.has_clips(old), "ancien atlas conservé")
	var ok := true
	for i in 10:
		var t := (i + 0.5) / 10.0
		ok = ok and RpgView.clip_cell(t * 1.4, false, 1.0, false) == Vector2i(i, 0)
		ok = ok and RpgView.clip_cell(t * 0.8, true, 1.0, false) == Vector2i(i, 1)
		ok = ok and RpgView.clip_cell(0.0, true, t, false) == Vector2i(i, 2)
	check(ok, "dix poses par état, priorité à l'action")
	check(RpgView.clip_cell(0.5, true, 0.4, true) == Vector2i.ZERO, "K.O. prioritaire")
	for id in RpgData.section("monstres"):
		if int(RpgData.monster(id)["niveau"]) < 64:
			continue
		var atlas := view._mob_atlas(id)
		check(RpgView.has_clips(atlas) and RpgView.clip_source(atlas, Vector2i(9, 2)).end == atlas.get_size(),
			"planche complète : " + str(id))
	view.free()


func _test_new_mobs() -> void:
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	c["niveau"] = 64
	c["or"] = 5000
	var hero: RpgWorld.Ent = w.ents[w.join(c)]
	for tid in ["ville_6", "ville_7"]:
		var tp: RpgWorld.Ent = w.ents[w.npc_ids["teleporteur_1" if tid == "ville_6" else "teleporteur_6"]]
		hero.pos = tp.pos
		w._regrid(hero)
		check(w.command("p1", {"k": "travel", "ville": tid}) == "" and w.town_at(hero.pos) == tid,
			"voyage vers " + str(RpgData.town(tid)["label"]))
	var panda: RpgWorld.Ent
	for o in w.ents.values():
		if o.type == "pandamine":
			panda = o
			break
	check(panda != null, "Pandamine présent dans le monde")
	if panda == null:
		return
	hero.pos = panda.pos
	w._regrid(hero)
	_equip_first(w, c)
	panda.fight_t = w.time  # éviter la régénération hors combat avant le premier coup
	panda.hp = 1.0
	c["programmes"] = {"principal": [BlockDefs.make_stack([B("start"), B("g_target_type", {"mo": panda.type}), B("g_attack")], 0, 0)]}
	w.vm.load_program("p1")
	run(w, 1.0)
	check(panda.dead and int(c["xp"]) > 0, "ciblage et gain d'XP par les blocs existants")
	var zone: Dictionary = w.zones[panda.zone]
	var count := int(zone["vivants"])
	panda.dead_t = 0.0
	w._tick_mob(panda)
	check(not w.ents.has(panda.id) and int(zone["vivants"]) == count, "réapparition dans la même zone")


func _test_animation_states() -> void:
	print("Animations")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var hero: RpgWorld.Ent = w.ents[w.join(c)]
	var target := hero.pos + Vector2.UP * 8.0
	hero.path = [target]
	hero.task["_dest"] = target
	w._walk(hero, target, 1.0)
	check(hero.direction.dot(Vector2.UP) > 0.99 and hero.moved_at == w.time,
		"le déplacement envoie le cap nord, même au dernier pas")
	var mob := w._new_ent("mob", "gloubi", hero.pos + Vector2(24, 0))
	w._fight(mob, hero)
	for row in w.view("p1")["e"]:
		if row[0] == mob.id:
			check((int(row[8]) & 4) != 0 and row[16] == RpgWorld.Action.ATTACK and row[17] == Vector2.LEFT,
				"l'attaque du monstre est orientée et transmise dans la vue")
			break


func _test_program() -> void:
	print("Programme de chasse automatique")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	_equip_first(w, c)
	var loop := B("forever")
	var iff := B("if", {"cond": {"t": "not", "a": {"t": "g_has_target"}}})
	iff["c"] = [B("g_target_type", {"mo": "gloubi"})]
	loop["c"] = [iff, B("g_attack"), B("g_pickup", {"fi": "tout"}), B("g_pickup", {"fi": "tout"})]
	var pot := B("g_use", {"ob": "potion_vie_1"})
	var stat := B("g_stat", {"n": "3", "ca": "str"})
	c["programmes"] = {"principal": [
		BlockDefs.make_stack([B("start"), B("g_go_xy", {"x": "3080", "y": str(192 * 32 - 3700)}), loop], 0, 0),
		BlockDefs.make_stack([B("ev_hp_low", {"n": "40"}), pot], 0, 300),
		BlockDefs.make_stack([B("ev_level"), stat], 0, 400)]}
	c["quetes"] = {"q_premier_programme": {"etat": "en_cours", "n": 0}}
	w.join(c)
	check(w.vm.is_running("p1"), "programme lance")
	run(w, 300.0)
	print("   niveau %d, xp %d, or %d, monstres %d, morts %d, STR %d" % [int(c["niveau"]), int(c["xp"]), int(c["or"]),
		int(c["stats"]["monstres"]), int(c["stats"]["morts"]), int(c["str"])])
	check(int(c["stats"]["monstres"]) >= 5, "le programme bat des monstres tout seul")
	check(int(c["niveau"]) >= 2, "il gagne des niveaux")
	check(int(c["str"]) > 10, "points repartis par l'evenement niveau")
	check(int(c["quetes"]["q_premier_programme"]["n"]) >= 5, "quete de programmation validee")
	# boucle infinie vide : le monde continue
	c["programmes"] = {"principal": [BlockDefs.make_stack([B("start"), B("forever")], 0, 0)]}
	w.vm.load_program("p1")
	var t0 := w.time
	run(w, 2.0)
	check(w.time > t0, "boucle infinie : pas de blocage")
	# deconnexion : plus de programme
	w.leave("p1")
	check(not w.vm.is_running("p1"), "deconnexion : programme arrete")


func _equip_first(w: RpgWorld, c: Dictionary) -> void:
	c["eq"]["arme"] = c["inv"][0]
	c["inv"][0] = null


func _test_save() -> void:
	print("Sauvegarde")
	var dir := "user://test_rpg_%d" % Time.get_ticks_msec()
	var w := new_world()
	w.store = RpgStore.new(dir)
	var c := RpgWorld.new_character(w.store.new_id(), "compteA", "Bidule", "#ff0000", {})
	w.store.add_char(c)
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	e.pos += Vector2(64, 0)
	c["or"] = 777
	w.leave(str(c["id"]))
	var store2 := RpgStore.new(dir)
	var list := store2.chars_of("compteA")
	check(list.size() == 1, "personnage retrouve")
	var c2: Dictionary = list[0]
	check(int(c2["or"]) == 777, "or conserve")
	check(absf(float(c2["pos"][0]) - e.pos.x) < 1.0, "position conservee")
	var w2 := new_world()
	var e2: RpgWorld.Ent = w2.ents[w2.join(c2)]
	check(e2.pos.distance_to(e.pos) < 1.0, "retour au meme endroit")


func _test_shop_quest() -> void:
	print("Marchands et quetes")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	check(w.command("p1", {"k": "buy", "it": "potion_vie_1", "n": 2}) != "", "loin du marchand : refuse")
	var npc: RpgWorld.Ent = w.ents[w.npc_ids["marchand_potions"]]
	e.pos = npc.pos + Vector2(30, 0)
	w._regrid(e)
	var gold := int(c["or"])
	check(w.command("p1", {"k": "buy", "it": "potion_vie_1", "n": 2}) == "", "achat")
	check(int(c["or"]) == gold - 12 and w.count_item("p1", "potion_vie_1") == 7, "or paye, potions recues")
	var i := w.find_item("p1", "potion_vie_1")
	check(w.command("p1", {"k": "sell", "i": i, "n": 1}) == "", "vente")
	check(w.command("p1", {"k": "sell", "i": 99, "n": 1}) != "", "vendre une case vide : refuse")
	var qm: RpgWorld.Ent = w.ents[w.npc_ids["maitre_quetes"]]
	e.pos = qm.pos + Vector2(30, 0)
	w._regrid(e)
	check(w.command("p1", {"k": "quest_accept", "q": "q_bienvenue"}) == "", "quete acceptee")
	w.command("p1", {"k": "talk", "npc": "marchand_potions"})
	run(w, 8.0)
	check(w.quest_done("p1", "q_bienvenue"), "objectif parler rempli")
	e.pos = qm.pos + Vector2(30, 0)
	w._regrid(e)
	var xp := int(c["xp"])
	check(w.command("p1", {"k": "quest_done", "q": "q_bienvenue"}) == "", "quete rendue")
	check(int(c["xp"]) > xp or int(c["niveau"]) > 1, "recompense recue")
	check(w.command("p1", {"k": "quest_done", "q": "q_bienvenue"}) != "", "pas deux fois la recompense")
	# un PNJ n'annonce que ses propres quetes : « Trop de gloubis » est au maitre des quetes, pas a Maitre Hop
	var hop: RpgWorld.Ent = w.ents[w.npc_ids["entraineur"]]
	w._talk(e, hop)
	check(w.quests_available("p1").has("q_gloubis") and hop.say == Langue.m("jeu.reviens_me_voir_plus_tard"), "Maitre Hop n'annonce pas la quete d'un autre")
	w._talk(e, qm)
	check(qm.say == Langue.m("jeu.j_ai_une_quete_pour_toi", [RpgData.label("q_gloubis")]), "le maitre des quetes annonce la sienne")
	c["quetes"]["q_gloubis"] = {"etat": "en_cours", "n": 8}
	w._talk(e, hop)
	check(not hop.say.contains("q_gloubis"), "Maitre Hop ne felicite pas pour la quete d'un autre")
	w._talk(e, qm)
	check(qm.say == Langue.m("jeu.bravo_tu_as_termine", [RpgData.label("q_gloubis")]), "le maitre des quetes felicite")
	c["quetes"].erase("q_gloubis")


func _nearest_mob(w: RpgWorld, e: RpgWorld.Ent, type: String) -> RpgWorld.Ent:
	var best: RpgWorld.Ent = null
	for o in w.ents.values():
		if o.kind == "mob" and not o.dead and o.type == type and (best == null or o.pos.distance_to(e.pos) < best.pos.distance_to(e.pos)):
			best = o
	return best


func _test_skills() -> void:
	print("Maitrises et competences")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	_equip_first(w, c)
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	check(w.command("p1", {"k": "learn", "s": "coup_puissant"}) != "", "sans maitrise : refuse")
	check(w.command("p1", {"k": "mastery_up", "a": "epee"}) != "", "sans SP : refuse")
	c["sp"] = 1000
	check(w.command("p1", {"k": "mastery_up", "a": "epee"}) == "", "maitrise epee 1")
	check(w.command("p1", {"k": "mastery_up", "a": "epee"}) != "", "pas au-dessus du niveau")
	check(w.command("p1", {"k": "learn", "s": "coup_puissant"}) == "", "coup puissant appris")
	check(int(c["sp"]) == 1000 - 40 - 50, "SP payes (%d)" % int(c["sp"]))
	check(w.command("p1", {"k": "mastery_up", "a": "feu"}) == "", "maitrise feu 1")
	check(w.command("p1", {"k": "learn", "s": "boule_feu"}) == "", "boule de feu apprise")
	c["niveau"] = 10
	for i in 7:
		w.command("p1", {"k": "mastery_up", "a": "soutien"})
		w.command("p1", {"k": "mastery_up", "a": "soins"})
	c["sp"] = 5000
	check(w.command("p1", {"k": "learn", "s": "force"}) == "", "force apprise")
	check(w.command("p1", {"k": "learn", "s": "soin"}) == "", "soin appris")
	# buff
	var phys := float(w.stats_of(e)["phys"])
	check(w.command("p1", {"k": "skill", "s": "force"}) == "", "force lancee")
	check(float(w.stats_of(e)["phys"]) > phys * 1.2, "degats augmentes")
	check(w.command("p1", {"k": "skill", "s": "force"}) != "", "recharge")
	# soin
	e.hp = 10.0
	check(w.command("p1", {"k": "skill", "s": "soin"}) == "", "soin lance")
	check(e.hp > 50.0, "vie rendue (%d)" % int(e.hp))
	# attaque : il marche jusqu'a la cible et frappe
	var m := _nearest_mob(w, e, "gloubi")
	m.hp_max = 5000.0
	m.hp = 5000.0
	check(w.command("p1", {"k": "skill", "s": "coup_puissant", "t": m.id}) == "", "coup puissant ordonne")
	run(w, 30.0)
	check(m.hp < 5000.0, "le monstre a pris des degats")
	check(w.ents[w.pc_of["p1"]].skill_cd.has("coup_puissant"), "competence utilisee")
	# sans arme d'arc : refuse
	c["competences"]["fleche_double"] = 1
	check(w.command("p1", {"k": "skill", "s": "fleche_double", "t": m.id}) != "", "mauvaise arme : refuse")
	# bloc programme
	var w2 := new_world()
	var c2 := RpgWorld.new_character("p2", "a", "Prog", "#00ff00", {})
	_equip_first(w2, c2)
	c2["maitrises"] = {"epee": 1}
	c2["competences"] = {"coup_puissant": 1}
	c2["quetes"] = {"q_combo": {"etat": "en_cours", "n": 0}}
	var loop := B("forever")
	var iff := B("if", {"cond": {"t": "not", "a": {"t": "g_has_target"}}})
	iff["c"] = [B("g_target_type", {"mo": "gloubi"})]
	var ifs := B("if_else", {"cond": {"t": "g_skill_ready", "sk": "coup_puissant"}})
	ifs["c"] = [B("g_skill", {"sk": "coup_puissant"})]
	ifs["e"] = [B("g_attack")]
	loop["c"] = [iff, ifs]
	c2["programmes"] = {"principal": [BlockDefs.make_stack([B("start"), B("g_go_xy", {"x": "3080", "y": str(192 * 32 - 3700)}), loop], 0, 0),
		BlockDefs.make_stack([B("ev_mp_low", {"n": "20"}), B("g_use", {"ob": "potion_mana_1"})], 0, 300)]}
	w2.join(c2)
	run(w2, 200.0)
	print("   competence utilisee : quete %d, monstres %d" % [int(c2["quetes"]["q_combo"]["n"]), int(c2["stats"]["monstres"])])
	check(int(c2["quetes"]["q_combo"]["n"]) >= 3, "le programme utilise la competence")
	# attaque sans attendre + competence quand elle est prete
	var w3 := new_world()
	var c3 := RpgWorld.new_character("p3", "a", "Combo", "#0000ff", {})
	_equip_first(w3, c3)
	c3["maitrises"] = {"epee": 1}
	c3["competences"] = {"coup_puissant": 1}
	var rep := B("repeat", {"n": "6"})
	var unt := B("until", {"cond": {"t": "g_target_dead"}})
	var sk := B("if", {"cond": {"t": "g_skill_ready", "sk": "coup_puissant"}})
	sk["c"] = [B("g_skill", {"sk": "coup_puissant"}), B("g_attack_go")]
	unt["c"] = [sk]
	rep["c"] = [B("g_target_type", {"mo": "gloubi"}), B("g_attack_go"), unt, B("g_pickup", {"fi": "tout"})]
	c3["programmes"] = {"principal": [BlockDefs.make_stack([B("start"), B("g_go_xy", {"x": "3080", "y": str(192 * 32 - 3700)}), rep], 0, 0)]}
	w3.join(c3)
	run(w3, 200.0)
	print("   attaque sans attendre : monstres %d" % int(c3["stats"]["monstres"]))
	check(int(c3["stats"]["monstres"]) >= 3, "commencer a attaquer + competence prete")
	check(w3.ents[w3.pc_of["p3"]].skill_cd.has("coup_puissant"), "competence utilisee pendant l'attaque")


func _test_alchemy() -> void:
	print("Alchimie")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	w._add_item("p1", {"id": "elixir_arme_1", "q": 30})
	w._add_item("p1", {"id": "elixir_armure_1", "q": 1})
	var wi := w.find_item("p1", "epee_1")
	check(w.command("p1", {"k": "enhance", "i": wi, "x": w.find_item("p1", "elixir_armure_1")}) != "", "mauvais elixir : refuse")
	check(w.command("p1", {"k": "enhance", "i": wi, "x": w.find_item("p1", "elixir_arme_1")}) == "", "+1 toujours reussi")
	check(int(c["inv"][wi]["plus"]) == 1, "epee +1")
	var best := 1
	for i in 25:
		var x := w.find_item("p1", "elixir_arme_1")
		if x < 0:
			break
		w.command("p1", {"k": "enhance", "i": wi, "x": x})
		best = maxi(best, int(c["inv"][wi]["plus"]))
	print("   meilleur : +%d, final +%d" % [best, int(c["inv"][wi]["plus"])])
	check(best >= 3, "l'objet progresse")
	check(w.count_item("p1", "elixir_arme_1") < 29, "elixirs consommes")
	w.command("p1", {"k": "equip", "i": wi})
	var plus := int(c["eq"]["arme"]["plus"])
	var base := float(RpgData.item("epee_1")["degats"])
	check(float(e.st["phys"]) > base * (1.0 + 0.07 * plus), "bonus de degats applique")


func _test_party() -> void:
	print("Groupe, duel, entraide")
	var w := new_world()
	var ca := RpgWorld.new_character("pa", "a", "Ana", "#ff0000", {})
	var cb := RpgWorld.new_character("pb", "b", "Bob", "#00ff00", {})
	_equip_first(w, ca)
	_equip_first(w, cb)
	var a: RpgWorld.Ent = w.ents[w.join(ca)]
	var b: RpgWorld.Ent = w.ents[w.join(cb)]
	check(w.command("pa", {"k": "attack", "t": b.id}) != "", "attaquer un joueur sans duel : refuse")
	check(w.command("pa", {"k": "party_invite", "t": b.id}) == "", "invitation")
	check(str(w.view("pb")["c"]["invite"]) == "Ana", "Bob voit l'invitation")
	check(w.command("pb", {"k": "party_accept"}) == "", "invitation acceptee")
	check(w.party_members("pa").size() == 2, "groupe de 2")
	check((w.view("pa")["c"]["groupe"] as Array).size() == 1, "Ana voit Bob dans son groupe")
	# XP partagee : Ana tue, Bob (proche) recoit aussi
	var m := _nearest_mob(w, a, "gloubi")
	a.pos = m.pos + Vector2(40, 0)
	b.pos = m.pos + Vector2(-60, 0)
	w._regrid(a)
	w._regrid(b)
	w.command("pa", {"k": "attack", "t": m.id})
	run(w, 30.0)
	check(int(cb["xp"]) > 0, "XP partagee (Ana %d, Bob %d)" % [int(ca["xp"]), int(cb["xp"])])
	# soin d'un allie
	ca["maitrises"] = {"soins": 1}
	ca["competences"] = {"soin": 1}
	b.hp = 20.0
	check(w.command("pa", {"k": "skill", "s": "soin", "t": b.id}) == "", "soin sur Bob")
	check(b.hp > 60.0, "Bob soigne (%d)" % int(b.hp))
	# duel hors de la ville
	var spot := _nearest_mob(w, a, "gloubi").home
	a.pos = spot
	b.pos = spot + Vector2(40, 0)
	w._regrid(a)
	w._regrid(b)
	check(w.command("pa", {"k": "duel_ask", "t": b.id}) == "", "duel propose")
	check(w.command("pb", {"k": "duel_accept"}) == "", "duel accepte")
	check(w.command("pa", {"k": "attack", "t": b.id}) == "", "attaque en duel")
	b.hp = 30.0
	run(w, 40.0)
	check(not b.dead and b.hp >= 1.0, "personne n'est K.O. en duel")
	check(not w.duels.has("pa"), "duel termine")
	# resurrection
	b.dead = true
	b.hp = 0.0
	w._add_item("pa", {"id": "parchemin_resurrection", "q": 1})
	a.pos = b.pos + Vector2(30, 0)
	w._regrid(a)
	check(w.command("pa", {"k": "revive", "t": b.id}) == "", "Bob releve")
	check(not b.dead and b.hp > 0.0, "Bob est debout")
	check(w.command("pb", {"k": "party_leave"}) == "", "quitter le groupe")
	check(w.party_members("pa").size() == 1, "groupe dissous")


func _test_pet() -> void:
	print("Familier")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	w._add_item("p1", {"id": "sifflet_fouineur", "q": 1})
	check(w.command("p1", {"k": "use", "i": w.find_item("p1", "sifflet_fouineur")}) == "", "sifflet utilise")
	check(w.ents.has(e.pet), "le Fouineur est la")
	w._drop(e.pos + Vector2(120, 0), {"id": "gelee", "q": 3}, "")
	run(w, 6.0)
	check(w.count_item("p1", "gelee") == 3, "il a ramasse le butin")
	check(w.ents[e.pet].action == RpgWorld.Action.GATHER, "le ramassage déclenche l'animation du familier")
	e.pos += Vector2(200, 0)
	w._regrid(e)
	run(w, 4.0)
	check(w.ents[e.pet].pos.distance_to(e.pos) < 120.0, "il suit son maitre")
	w.leave("p1")
	check(w.ents.values().filter(func(x): return x.kind == "pet").is_empty(), "il part avec son maitre")
	check(str(c.get("familier", "")) == "fouineur", "familier memorise")


func _test_teacher() -> void:
	print("Outils du professeur")
	var dir := "user://test_rpg_prof_%d" % Time.get_ticks_msec()
	var w := new_world()
	w.store = RpgStore.new(dir)
	var c := RpgWorld.new_character("p1", "eleve_x", "Bidule", "#ff0000", {})
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	w.apply_settings({"mult": {"xp": 3.0}, "control": "programmes", "paused": true})
	check(float(w.rules_mult["xp"]) == 3.0 and w.control == "programmes", "reglages appliques")
	check(w.command("p1", {"k": "move", "x": 10, "y": 10}) != "", "pause : ordres refuses")
	var t0 := w.time
	run(w, 1.0)
	check(w.time == t0, "pause : le monde est fige")
	w.apply_settings({"paused": false})
	check(RpgStore.new(dir).index.get("reglages", {}).get("mult", {}).get("xp", 0) == 3.0, "reglages sauvegardes")
	e.pos = Vector2(3000, 3700)
	w._regrid(e)
	w.send_home("p1")
	check(w.in_town(e.pos), "ramene en ville")
	var rows := w.admin_rows()
	check(rows.size() == 1 and str(rows[0]["nom"]) == "Bidule" and str(rows[0]["lieu"]) != "", "tableau de bord (%s)" % str(rows[0]["lieu"]))
	w.teacher_say("Bravo !")
	var found := false
	for m in w.logs["p1"]:
		if str(m[1]).contains("Bravo"):
			found = true
	check(found, "message du professeur recu")


func _test_regions() -> void:
	print("Regions et voyages")
	var t0 := Time.get_ticks_msec()
	var w := new_world()
	print("   creation du monde : %d ms" % (Time.get_ticks_msec() - t0))
	var per := {}
	for e in w.ents.values():
		if e.kind == "mob":
			var b := w.biome_at(w.tile_of(e.pos).x, w.tile_of(e.pos).y)
			per[b] = int(per.get(b, 0)) + 1
	print("   monstres par region : %s" % str(per))
	for region in RpgData.rules()["regions"]:
		check(per.has(region["biome"]), "monstres présents dans %s" % region["label"])
	for z in w.zones:
		if not z.has("donjon"):
			continue
		var center := Vector2i(int(z["x"]), int(z["y"]))
		var path := w.find_path(w._town_spawn("ville_7"), w._center(center))
		check(not path.is_empty() and w.tile_of(path.back()) == center and w.passable(center, true),
			"donjon accessible depuis Astréa : " + str(z["donjon"]))
	for tid in RpgData.section("villes"):
		var t := RpgData.town(tid)
		check(w.in_town(w._center(Vector2i(int(t["x"]), int(t["y"])))), "ville %s" % t["label"])
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	check(w.command("p1", {"k": "travel", "ville": "ville_2"}) != "", "loin du teleporteur : refuse")
	var tp: RpgWorld.Ent = w.ents[w.npc_ids["teleporteur_1"]]
	e.pos = tp.pos + Vector2(0, 30)
	w._regrid(e)
	c["or"] = 1000
	check(w.command("p1", {"k": "travel", "ville": "ville_2"}) == "", "voyage vers Bourg-Moussu")
	check(w.town_at(e.pos) == "ville_2" and str(c["ville_retour"]) == "ville_2", "arrive a Bourg-Moussu")
	check(int(c["or"]) < 1000, "voyage paye")
	for tid in RpgData.section("villes"):   # dans chaque ville, on arrive a cote du teleporteur
		c["or"] = 100000
		if w.town_at(e.pos) == tid:
			w.command("p1", {"k": "travel", "ville": "ville_1" if tid != "ville_1" else "ville_3"})
		w.command("p1", {"k": "travel", "ville": tid})
		var la: RpgWorld.Ent = w.near_npc(e, "teleport")
		check(w.town_at(e.pos) == tid and la != null and w.passable(w.tile_of(e.pos)) and e.pos.distance_to(la.pos) >= 20.0,
			"arrive a cote du teleporteur : " + str(tid))
	w.command("p1", {"k": "travel", "ville": "ville_2"})
	# long trajet a pied (A* partiel puis recalcul)
	var dest := w._center(Vector2i(192, 194))
	w.command("p1", {"k": "move", "x": dest.x, "y": dest.y})
	run(w, 120.0)
	check(e.pos.distance_to(dest) < 64.0, "long trajet a pied (%d px restants)" % int(e.pos.distance_to(dest)))
	# coordonnees des blocs de la region 1 inchangees
	check(is_equal_approx(w.block_y(w.world_y(1234.0)), 1234.0) and is_equal_approx(w.world_y(0.0), 192.0 * 32.0), "repere des blocs conserve")
	var t1 := Time.get_ticks_msec()
	run(w, 10.0)
	check(Time.get_ticks_msec() - t1 < 3000, "10 s de jeu en %d ms" % (Time.get_ticks_msec() - t1))


func _test_buttons_regen() -> void:
	print("Boutons de programme, vie")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var hat := B("ev_button", {"b": "Chasse"})
	c["programmes"] = {"principal": [BlockDefs.make_stack([hat, B("g_stat", {"n": "1", "ca": "str"})], 0, 0),
		BlockDefs.make_stack([B("start"), B("g_button_add", {"b": "Ville"})], 0, 200)]}
	c["points"] = 3
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	run(w, 0.5)
	var bl: Array = w.view("p1")["c"]["boutons"]
	check(bl.has("Chasse") and bl.has("Ville"), "boutons dans la barre (%s)" % str(bl))
	check(w.command("p1", {"k": "button", "b": "Chasse"}) == "", "clic sur le bouton")
	var hb: Array = w.view("p1")["c"]["barre"]
	check(hb.size() == RpgWorld.HOTBAR_SIZE and str(hb[0].get("id", "")) == "potion_vie_1", "barre rapide par defaut")
	check(w.command("p1", {"k": "hotbar", "b": [{"t": "skill", "id": "x"}, {"t": "nimp"}]}) == "", "barre rapide modifiee")
	hb = w.view("p1")["c"]["barre"]
	check(hb.size() == 10 and str(hb[0]["t"]) == "skill" and (hb[1] as Dictionary).is_empty(), "barre rapide nettoyee")
	check(w.command("p1", {"k": "hotbar", "b": range(11)}) != "", "barre trop longue refusee")
	run(w, 0.5)
	check(int(c["str"]) == 11, "l'evenement du bouton s'execute")
	w.command("p1", {"k": "button", "b": "chasse"})
	run(w, 0.5)
	check(int(c["str"]) == 12, "deux clics de suite : deux fois")
	w.vm.set_running("p1", false)
	check((w.view("p1")["c"]["boutons"] as Array).is_empty(), "programme arrete : plus de boutons")
	e.hp = 20.0
	run(w, 30.0)
	check(e.hp == 20.0, "la vie ne remonte pas toute seule")


func _test_jewels() -> void:
	print("Bijoux : absorption")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	c["niveau"] = 95
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	var m := _nearest_mob(w, e, "gloubi")
	var before := 0.0
	for i in 4000:   # beaucoup de coups : a ce niveau, un sur deux est esquive
		before += w._hit(m, e, 100.0, 100.0)
		e.hp = e.hp_max
	for id in ["collier_10", "boucles_10", "anneau_10"]:
		w._add_item("p1", {"id": id, "q": 1})
		w.command("p1", {"k": "use", "i": w.find_item("p1", id)})
	var st := w.stats_of(e)
	check(float(st["abs_phys"]) > 15.0 and float(st["abs_mag"]) > 18.0, "absorption des bijoux (%.1f / %.1f)" % [float(st["abs_phys"]), float(st["abs_mag"])])
	var after := 0.0
	for i in 4000:   # beaucoup de coups : a ce niveau, un sur deux est esquive
		after += w._hit(m, e, 100.0, 100.0)
		e.hp = e.hp_max
	check(after < before * 0.9, "moins de degats recus (%d -> %d)" % [int(before), int(after)])


func _test_drop_options() -> void:
	print("Objets de monstres : options")
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var drop := {"id": "epee_3"}
	RpgWorld.roll_options(drop, 3, r)
	var o: Dictionary = drop["opt"]
	check(o.size() == 3, "3 options pour un objet lunaire (%s)" % str(o))
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	c["niveau"] = 30
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	var hp0 := e.hp_max
	w._add_item("p1", {"id": "collier_1", "q": 1, "plus": 0, "rar": 2, "opt": {"str": 5, "res_feu": 3}})
	w.command("p1", {"k": "use", "i": w.find_item("p1", "collier_1")})
	check(e.hp_max >= hp0 + 50.0, "option force appliquee : vie (%d -> %d)" % [int(hp0), int(e.hp_max)])
	check(absf(float(w.stats_of(e)["res_feu"]) - 3.0) < 0.001, "option resistance au feu appliquee")
	var m := _nearest_mob(w, e, "piquerat")
	var found := 0
	for i in 200:
		w._loot(m)
	for x in w.ents.values():
		if x.kind == "drop" and str(RpgData.item(str(x.item["id"])).get("type", "")) == "arme":
			check(not (x.item.get("opt", {}) as Dictionary).is_empty(), "arme lachee avec options")
			found += 1
			break
	check(found > 0, "une arme lachee")


func _test_skill_ranks() -> void:
	print("Rangs de competences")
	check(RpgData.section("competences").size() == 70, "70 competences (%d)" % RpgData.section("competences").size())
	check(int(RpgData.skill("boule_feu")["rangs"]) == 10 and int(RpgData.skill("pluie_meteores")["rangs"]) == 3, "nombre de rangs")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	c["niveau"] = 40
	c["sp"] = 100000
	c["maitrises"] = {"feu": 10}
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	check(w.command("p1", {"k": "learn", "s": "boule_feu"}) == "", "apprendre rang 1")
	check(w.command("p1", {"k": "learn", "s": "boule_feu"}) != "", "rang 2 refuse (maitrise 10 < 11)")
	c["maitrises"]["feu"] = 21
	check(w.command("p1", {"k": "learn", "s": "boule_feu"}) == "", "rang 2")
	check(w.command("p1", {"k": "learn", "s": "boule_feu"}) == "", "rang 3")
	check(int(c["competences"]["boule_feu"]) == 3, "rang 3 enregistre")
	check(w.command("p1", {"k": "learn", "s": "flammeches"}) == "", "competence de maitrise 20")
	check(RpgWorld.skill_mana(c, "boule_feu") > float(RpgData.skill("boule_feu")["mana"]), "plus de mana au rang 3")
	var m := _nearest_mob(w, e, "gloubi")
	e.pos = m.pos + Vector2(60, 0)
	w._regrid(e)
	m.hp = 1e6
	e.mp = 1000.0
	w._cast(e, "boule_feu", m)
	var d3 := 1e6 - m.hp
	c["competences"]["boule_feu"] = 1
	m.hp = 1e6
	e.skill_cd.clear()
	w._cast(e, "boule_feu", m)
	var d1 := 1e6 - m.hp
	check(d3 > d1 * 1.2, "rang 3 plus fort (%d contre %d)" % [int(d3), int(d1)])


func _test_two_potions() -> void:
	print("Deux potions de suite")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	c["programmes"] = {"principal": [BlockDefs.make_stack([B("start"), B("g_use", {"ob": "potion_vie_1"}), B("g_use", {"ob": "potion_vie_1"}),
		B("g_stat", {"n": "1", "ca": "str"})], 0, 0)]}
	c["points"] = 1
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	w._add_item("p1", {"id": "potion_vie_1", "q": 10})
	var n0 := w.count_item("p1", "potion_vie_1")
	e.hp = 5.0
	run(w, 3.0)
	check(n0 - w.count_item("p1", "potion_vie_1") == 2, "les deux potions bues (%d)" % (n0 - w.count_item("p1", "potion_vie_1")))
	check(int(c["points"]) == 0, "le programme continue apres")


func _test_follow_strings() -> void:
	print("Suivre, groupe, textes")
	var w := new_world()
	var ca := RpgWorld.new_character("pa", "a", "Anabelle", "#ff0000", {})
	var cb := RpgWorld.new_character("pb", "b", "Bob", "#00ff00", {})
	var a: RpgWorld.Ent = w.ents[w.join(ca)]
	var b: RpgWorld.Ent = w.ents[w.join(cb)]
	check(w.command("pa", {"k": "follow", "t": b.id}) == "", "suivre hors groupe : permis")
	w.command("pa", {"k": "stop"})
	w.command("pa", {"k": "party_invite", "t": b.id})
	w.command("pb", {"k": "party_accept"})
	check(w.command("pa", {"k": "follow", "t": b.id}) == "", "Ana suit Bob")
	w.command("pb", {"k": "move", "x": b.pos.x + 200.0, "y": b.pos.y})
	run(w, 8.0)
	check(a.pos.distance_to(b.pos) < 90.0 and str(a.task.get("k", "")) == "follow", "Ana a suivi Bob (%d px)" % int(a.pos.distance_to(b.pos)))
	w.command("pa", {"k": "stop"})
	# programme de Bob : liste du groupe, suivre la cheffe (Ana), cibler par le nom
	cb["programmes"] = {"principal": [BlockDefs.make_stack([B("start"), B("g_group_list", {"l": "groupe"}),
		B("g_target_name", {"s": "ANA"}), B("g_follow")], 0, 0)]}
	w.vm.load_program("pb")
	w.command("pa", {"k": "move", "x": a.pos.x - 200.0, "y": a.pos.y})
	run(w, 8.0)
	var c: BlockVM.Ctx = w.vm.ctxs["pb"]
	check(str(c.lists.get("groupe", [])) == str(["Anabelle", "Bob"]), "liste du groupe %s" % str(c.lists.get("groupe", [])))
	check(str(b.task.get("k", "")) == "follow" and b.pos.distance_to(a.pos) < 90.0, "Bob suit Ana par programme")
	check(int(w.vm._val(c, BlockDefs.make_rep("g_group_count"))) == 2, "nombre de membres")
	check(str(w.vm._val(c, BlockDefs.make_rep("g_group_name", {"a": "2"}))) == "Bob", "nom du membre 2")
	check(str(w.vm._val(c, BlockDefs.make_rep("g_leader_name"))) == "Anabelle", "nom du chef")
	check(bool(w.vm._val(c, BlockDefs.make_rep("str_has", {"a": "Roi Gloubi", "b": "gloubi"}))), "contient (majuscules ignorees)")
	check(not bool(w.vm._val(c, BlockDefs.make_rep("str_has", {"a": "Bob", "b": "x"}))), "ne contient pas")
	check(int(w.vm._val(c, BlockDefs.make_rep("str_len", {"a": "Gloupon"}))) == 7, "longueur")
	check(str(w.vm._val(c, BlockDefs.make_rep("str_letter", {"a": "Gloupon", "b": "1"}))) == "G", "lettre 1")
	var m := _nearest_mob(w, b, "gloubi")
	b.pos = m.pos + Vector2(100, 0)
	w._regrid(b)
	var bout := Langue.lire(m.name).substr(0, 4)
	w.vm._game_exec(c, {}, B("g_target_name", {"s": bout}), {"s": bout})
	var tid := int(c.vars.get("__cible", 0.0))
	check(tid != 0 and Langue.contient((w.ents[tid] as RpgWorld.Ent).name, bout), "cibler par le nom")
	check(str(w.vm._val(c, BlockDefs.make_rep("g_target_label"))) == (w.ents[tid] as RpgWorld.Ent).name if tid != 0 else false, "nom de ma cible")
	w.vm._game_exec(c, {}, B("g_target_name", {"s": "anab"}), {"s": "anab"})
	check(int(c.vars.get("__cible", 0.0)) == a.id or a.pos.distance_to(b.pos) > 1500.0, "cibler un joueur par son nom")


func _test_trade_inv() -> void:
	print("Sac et echange")
	var w := new_world()
	var ca := RpgWorld.new_character("pa", "a", "Ana", "#ff0000", {})
	var cb := RpgWorld.new_character("pb", "b", "Bob", "#00ff00", {})
	var a: RpgWorld.Ent = w.ents[w.join(ca)]
	var b: RpgWorld.Ent = w.ents[w.join(cb)]
	b.pos = a.pos + Vector2(40, 0)
	w._regrid(b)
	var inv: Array = ca["inv"]
	var first = inv[0]
	w.command("pa", {"k": "inv_move", "a": 0, "b": 20})
	check(inv[0] == null and inv[20] == first, "deplacer dans le sac")
	w.command("pa", {"k": "equip", "i": 20})
	check(ca["eq"].has("arme"), "equipe")
	w.command("pa", {"k": "unequip", "slot": "arme", "to": 7})
	check(inv[7] != null and not ca["eq"].has("arme"), "desequiper vers une case choisie")
	# echange
	check(w.command("pa", {"k": "trade_ask", "t": b.id}) == "", "proposition")
	check(w.command("pb", {"k": "trade_accept"}) == "", "acceptee")
	w.command("pa", {"k": "trade_put", "i": 7})
	w.command("pa", {"k": "trade_gold", "n": 20})
	w.command("pb", {"k": "trade_gold", "n": 5})
	check(w.command("pb", {"k": "trade_ok"}) != "", "Bob ne peut pas confirmer en premier")
	var gid := str(inv[7]["id"])
	w.command("pa", {"k": "trade_ok"})
	check(w.command("pb", {"k": "trade_ok"}) == "", "Bob confirme ensuite")
	check(inv[7] == null and w.count_item("pb", gid) >= 1, "objet transfere (%s)" % gid)
	check(int(ca["or"]) == 50 - 20 + 5 and int(cb["or"]) == 50 + 20 - 5, "or transfere (%d / %d)" % [int(ca["or"]), int(cb["or"])])
	check(w.trades.is_empty(), "echange termine")
	# changer l'offre annule la confirmation
	w.command("pa", {"k": "trade_ask", "t": b.id})
	w.command("pb", {"k": "trade_accept"})
	w.command("pa", {"k": "trade_ok"})
	w.command("pb", {"k": "trade_gold", "n": 1})
	check(not bool(w.trades["pa"]["ok"]), "offre changee : il faut reconfirmer")
	b.pos = a.pos + Vector2(2000, 0)
	w._regrid(b)
	run(w, 1.0)
	check(w.trades.is_empty(), "trop loin : echange annule")
