extends SceneTree
## Tests du mode RTS : godot --headless --path . -s res://tests/test_rts.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	_test_data()
	_test_economy()
	_test_build()
	_test_unit_poses()
	_test_programs()
	_test_interrupt()
	_test_combat()
	_test_tech()
	_test_fog()
	_test_save()
	_test_ai()
	print("TESTS RTS: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


func new_game(players := 1, seed_value := 3) -> RtsSim:
	var m := RtsMapGen.generate(seed_value, "petite", "plaine", players)
	var sim := RtsSim.new()
	var pls: Array = []
	for i in players:
		pls.append({"name": "J%d" % i, "team": i})
	sim.setup({"map": m, "players": pls})
	return sim


func run(sim: RtsSim, seconds: float) -> void:
	for i in int(seconds / RtsSim.DT):
		sim.step()


func first(sim: RtsSim, pid: int, type: String) -> RtsSim.Ent:
	for e in sim.ents.values():
		if e.owner == pid and e.type == type:
			return e
	return null


func _test_data() -> void:
	print("Donnees")
	check(RtsData.units().size() == 20, "20 unites")
	check(RtsData.buildings().has("aeroport") and RtsData.techs().has("aviation"), "batiments et technologies")
	check(BlockDefs.CHOICES["ut"].size() == 20, "choix des blocs depuis les donnees")


func _test_economy() -> void:
	print("Economie")
	var sim := new_game()
	var p: Dictionary = sim.pl(0)
	check(int(p["stock"]["bois"]) == 100 and sim.pop_cap(0) == 5 and sim.pop_used(0) == 1, "depart : 100 bois, 5 places, 1 villageois")
	var v := first(sim, 0, "villageois")
	var err := sim.command(0, {"k": "gather", "ids": [v.id], "res": "bois"})
	check(err == "", "ordre de recolte (%s)" % err)
	run(sim, 60.0)
	check(int(p["stock"]["bois"]) > 100, "du bois rapporte (%d)" % int(p["stock"]["bois"]))
	var th := first(sim, 0, "hotel_de_ville")
	p["stock"]["nourriture"] = 10
	err = sim.command(0, {"k": "produce", "ids": [th.id], "ut": "villageois", "n": 3})
	check(err == "" and th.queue.size() == 3 and sim.pop_used(0) == 4, "file de production, places reservees")
	run(sim, 30.0)
	check(sim.count_of(0, "villageois") == 4, "3 villageois produits")
	err = sim.command(0, {"k": "produce", "ids": [th.id], "ut": "villageois", "n": 2})
	check(err != "", "plus de place de population : %s" % err)


func B(t: String, p := {}) -> Dictionary:
	return BlockDefs.make(t, p)


func stack(blocks: Array) -> Dictionary:
	return BlockDefs.make_stack(blocks, 0, 0)


func _test_build() -> void:
	print("Construction")
	var sim := new_game()
	var v := first(sim, 0, "villageois")
	var tc := sim.find_spot(0, "maison", v.pos)
	check(tc.x >= 0, "emplacement trouve")
	var err := sim.command(0, {"k": "build", "ids": [v.id], "bt": "maison", "tx": tc.x, "ty": tc.y})
	check(err == "" and int(sim.pl(0)["stock"]["bois"]) == 70, "fondations posees, 30 bois payes")
	run(sim, 25.0)
	check(sim.count_of(0, "maison") == 1 and sim.pop_cap(0) == 10, "maison construite : 10 places")
	err = sim.command(0, {"k": "build", "ids": [v.id], "bt": "ecurie", "x": 300, "y": 300})
	check(err.contains("chevalerie"), "prerequis manquant explique : %s" % err)


func _test_unit_poses() -> void:
	print("Animations")
	var sim := new_game()
	var v := first(sim, 0, "villageois")
	var destination := v.pos + Vector2.UP * 12.0
	sim.set_task(v, {"k": "move", "p": destination})
	v.task["_dest"] = destination
	v.path = [destination]
	sim.step()
	check(v.pose == RtsSim.Pose.WALK and v.facing == RtsSim.Facing.NORTH, "marche vers le nord")
	var targets := [
		["arbre", "bois", RtsSim.Pose.CHOP],
		["buisson", "nourriture", RtsSim.Pose.FORAGE],
		["carriere", "pierre", RtsSim.Pose.MINE],
		["mine", "metal", RtsSim.Pose.MINE],
	]
	for target in targets:
		v.pos = sim._center(Vector2i(12, 12))
		var node := sim._spawn_node(target[0], sim._center(Vector2i(12, 13)))
		sim.set_task(v, {"k": "gather", "res": target[1], "node": node.id, "phase": "go"})
		sim.step()
		check(v.pose == target[2] and v.facing == RtsSim.Facing.SOUTH, "récolte : " + target[1])
		sim._remove(node)
	var site := sim._place_building(0, "maison", Vector2i(10, 10), false)
	v.pos = sim._center(Vector2i(12, 10))
	sim.set_task(v, {"k": "build", "id": site.id})
	sim.step()
	check(v.pose == RtsSim.Pose.BUILD and v.facing == RtsSim.Facing.WEST, "travail au chantier")
	for row in sim.view(-1)["e"]:
		if row[0] == v.id:
			check(row[13] == RtsSim.Facing.WEST and row[14] == RtsSim.Pose.BUILD,
				"orientation et animation transmises à l'affichage")
			break


func _test_programs() -> void:
	print("Programmes (famille, global, individuel)")
	var sim := new_game()
	var p: Dictionary = sim.pl(0)
	p["stock"]["nourriture"] = 50
	# famille villageois : recolter du bois
	sim.vm.set_program(0, "family", "villageois", [stack([B("start"), B("gather", {"rs": "bois"})])])
	# global : produire 2 villageois, creer une zone
	sim.vm.set_program(0, "global", "", [stack([B("start"), B("produce_n", {"n": "2", "ut": "villageois"}),
		B("zone_new", {"zn": "base", "x": "300", "y": "300", "r": "200"})])])
	run(sim, 40.0)
	var gathering := 0
	for e in sim.ents.values():
		if e.owner == 0 and e.type == "villageois" and str(e.task.get("k", "")) == "gather":
			gathering += 1
	check(sim.count_of(0, "villageois") == 3, "le programme global produit 2 villageois")
	check(gathering == 3, "les nouveaux villageois suivent le programme de leur famille (%d)" % gathering)
	check(p["zones"].has("base"), "zone creee")
	# individuel : prioritaire sur la famille
	var v := first(sim, 0, "villageois")
	sim.vm.set_program(0, "ent", str(v.id), [stack([B("start"), B("gather", {"rs": "nourriture"})])])
	run(sim, 1.0)
	check(str(v.task.get("res", "")) == "nourriture", "programme individuel prioritaire")
	# boucle infinie : le jeu continue
	sim.vm.set_program(0, "ent", str(v.id), [stack([B("start"), B("forever")])])
	var t0 := sim.time
	run(sim, 1.0)
	check(sim.time > t0, "boucle infinie vide : pas de blocage")
	# fonctions et messages
	var f := stack([B("fn_def", {"fn": "double"}), B("ret", {"n": {"t": "mul", "a": {"t": "arg1"}, "b": "2"}})])
	var m := stack([B("ev_msg", {"m": "go"}), B("call", {"fn": "double", "a1": {"t": "msg_val"}, "a2": "0"}),
		B("set_var", {"v": "r", "n": {"t": "fn_result"}})])
	sim.vm.set_program(0, "ent", str(v.id), [f, m])
	sim.vm.set_program(0, "global", "", [stack([B("start"), B("send_all", {"m": "go", "n": "21"})])])
	run(sim, 0.5)
	check(float(sim.vm.ctxs["e%d" % v.id].vars.get("r", 0)) == 42.0, "message + fonction avec parametre et retour")


func _test_interrupt() -> void:
	print("Evenements et interruptions")
	var sim := new_game()
	var v := first(sim, 0, "villageois")
	var prog := [stack([B("start"), B("gather", {"rs": "bois"})]),
		stack([B("ev_attacked"), B("say", {"s": "Au secours"}), B("wait", {"n": "1"})])]
	sim.vm.set_program(0, "family", "villageois", prog)
	run(sim, 3.0)
	check(str(v.task.get("k", "")) == "gather", "il recolte")
	sim.vm.fire(v, "ev_attacked", {"id": 0})
	sim.set_task(v, {"k": "idle"})
	run(sim, 0.2)
	check(v.say == "Au secours", "l'evenement interrompt la tache")
	run(sim, 1.5)
	check(str(v.task.get("k", "")) == "gather", "la recolte reprend apres l'evenement")
	# commande manuelle : programme suspendu puis repris
	sim.command(0, {"k": "move", "ids": [v.id], "x": v.pos.x + 40, "y": v.pos.y, "manual": true})
	check(v.manual, "commande manuelle : programme suspendu")
	run(sim, 4.0)
	check(not v.manual, "fin de la tache manuelle : programme repris")


func _test_combat() -> void:
	print("Combat")
	var sim := new_game(2, 5)
	var a := sim._spawn_unit(0, "soldat_epee", Vector2(300, 300))
	var b := sim._spawn_unit(1, "soldat_epee", Vector2(330, 300))
	sim._update_fog(true)
	var hp := b.hp
	sim.step()
	check(a.pose == RtsSim.Pose.ATTACK and a.facing == RtsSim.Facing.EAST, "pose d'attaque orientée vers la cible")
	run(sim, 3.0)
	check(b.hp < hp or not sim.ents.has(b.id), "les soldats se defendent tout seuls")
	var tower := sim._place_building(1, "tour", Vector2i(12, 12), true)
	var c := sim._spawn_unit(0, "villageois", tower.pos + Vector2(60, 0))
	sim._update_fog(true)
	var hc := c.hp
	run(sim, 3.0)
	check(c.hp < hc or not sim.ents.has(c.id), "la tour attaque automatiquement")


func _test_tech() -> void:
	print("Technologies")
	var sim := new_game()
	var p: Dictionary = sim.pl(0)
	for r in RtsData.RES:
		p["stock"][r] = 2000
	var u := sim._place_building(0, "universite", Vector2i(4, 4), true)
	var err := sim.command(0, {"k": "research", "ids": [u.id], "tc": "aviation"})
	check(err.contains("aérodynamique"), "prerequis : %s" % err)
	err = sim.command(0, {"k": "research", "ids": [u.id], "tc": "chimie"})
	check(err == "", "recherche lancee")
	run(sim, 40.0)
	check(sim.has_tech(0, "chimie"), "chimie decouverte")
	var s := sim._spawn_unit(0, "soldat_epee", Vector2(200, 200))
	var armor := sim.stat(s, "armor")
	var f := sim._place_building(0, "forge", Vector2i(9, 4), true)
	sim.command(0, {"k": "research", "ids": [f.id], "tc": "armure_1"})
	run(sim, 30.0)
	check(sim.stat(s, "armor") == armor + 1.0, "amelioration retroactive (armure %s -> %s)" % [armor, sim.stat(s, "armor")])


func _test_fog() -> void:
	print("Brouillard de guerre")
	var sim := new_game(2, 9)
	var enemy := first(sim, 1, "hotel_de_ville")
	check(not sim.visible_ent(0, enemy.id), "la base ennemie est cachee")
	var ctx_prog := [stack([B("start"), B("set_var", {"v": "vie", "n": {"t": "hp_of", "a": str(enemy.id)}})])]
	sim.vm.set_program(0, "global", "", ctx_prog)
	run(sim, 0.2)
	check(float(sim.vm.ctxs["g0"].vars.get("vie", -1)) == 0.0, "un programme ne voit pas un ennemi cache")
	var view := sim.view(0)
	var seen := false
	for e in view["e"]:
		if int(e[0]) == enemy.id:
			seen = true
	check(not seen, "l'ennemi cache n'est pas envoye a l'ecran")


func _test_save() -> void:
	print("Sauvegarde")
	var sim := new_game()
	sim.vm.set_program(0, "family", "villageois", [stack([B("start"), B("gather", {"rs": "bois"})]),
		stack([B("start"), B("set_var", {"v": "n", "n": "7"})])])
	run(sim, 5.0)
	var txt := sim.save_text()
	var sim2 := RtsSim.from_text(txt)
	check(sim2 != null and sim2.ents.size() == sim.ents.size(), "partie rechargee")
	var v := first(sim2, 0, "villageois")
	check(str(v.task.get("k", "")) == "gather" and float(sim2.vm.ctxs["e%d" % v.id].vars.get("n", 0)) == 7.0,
		"taches et variables conservees")
	var b := int(sim2.pl(0)["stock"]["bois"])
	run(sim2, 40.0)
	check(int(sim2.pl(0)["stock"]["bois"]) > b, "la partie continue apres chargement")


func _test_ai() -> void:
	print("IA (programmes par blocs)")
	for lvl in ["moyen", "difficile"]:
		var m := RtsMapGen.generate(11, "petite", "plaine", 2)
		var solo := RtsSim.new()
		solo.setup({"map": m, "players": [{"name": "Passif", "team": 0}, {"name": "IA", "team": 1, "ai": lvl}]})
		run(solo, 300.0)
		print("    IA %s seule : %d villageois, %d maisons, casernes %d" % [lvl, solo.count_of(1, "villageois"),
			solo.count_of(1, "maison"), solo.count_of(1, "caserne")])
		check(solo.count_of(1, "villageois") >= 8, "l'IA %s developpe son economie" % lvl)
		check(solo.count_of(1, "caserne") >= 1, "l'IA %s construit une caserne" % lvl)
	var m2 := RtsMapGen.generate(11, "petite", "plaine", 2)
	var sim := RtsSim.new()
	sim.setup({"map": m2, "players": [{"name": "IA 1", "team": 0, "ai": "difficile"}, {"name": "IA 2", "team": 1, "ai": "moyen"}]})
	var t0 := Time.get_ticks_msec()
	run(sim, 420.0)
	var ms := Time.get_ticks_msec() - t0
	var soldiers := 0
	for pid in 2:
		soldiers += sim.count_of(pid, "soldat_epee") + sim.count_of(pid, "soldat_arc")
		print("    IA %d : %d villageois, %d soldats, %d maisons, casernes %d, stock %s" % [pid,
			sim.count_of(pid, "villageois"), sim.count_of(pid, "soldat_epee") + sim.count_of(pid, "soldat_arc"),
			sim.count_of(pid, "maison"), sim.count_of(pid, "caserne"), sim.pl(pid)["stock"]])
	check(soldiers > 0, "les IA forment des soldats")
	check(ms < 30000, "7 minutes de jeu IA contre IA simulees en %d ms" % ms)
	for line in sim.pl(0)["log"].slice(-5):
		print("    log : ", line[2])
