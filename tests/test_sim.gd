extends SceneTree
## Tests de la simulation (sans interface) :
##   godot --headless --path . --script res://tests/test_sim.gd

var failures := 0


func _init() -> void:
	_test_race_naive_vs_loop()
	_test_race_obstacles()
	_test_campaign_tracks()
	_test_combat()
	_test_auto()
	_test_harvest()
	_test_resources()
	_test_buildings()
	_test_vars()
	_test_operators()
	_test_console()
	_test_sensors_on()
	_test_lists()
	_test_shooter()
	_test_levels()
	_test_parallel()
	_test_animation_snapshot()
	_test_sanitize()
	print("TESTS: %s" % ("OK" if failures == 0 else "%d ECHEC(S)" % failures))
	quit(1 if failures else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		failures += 1


func run(sim: Simulation, max_seconds: float = 200.0) -> void:
	var n := int(max_seconds / Simulation.DT)
	for i in n:
		sim.step()
		if sim.phase == "ended":
			return


func _loop_program() -> Array:
	# repeter jusqu'a mur juste devant : si obstacle/trou juste devant -> sauter, sinon avancer de 10
	var rep := BlockDefs.make("until", {"cond": {"w": "mur", "z": 0}})
	var if_rock := BlockDefs.make("if_else", {"cond": {"w": "obstacle", "z": 0}})
	if_rock["c"].append(BlockDefs.make("jump"))
	var if_hole := BlockDefs.make("if_else", {"cond": {"w": "trou", "z": 0}})
	if_hole["c"].append(BlockDefs.make("jump"))
	if_hole["e"].append(BlockDefs.make("move", {"n": "10"}))
	if_rock["e"].append(if_hole)
	rep["c"].append(if_rock)
	return [rep]


func _test_race_naive_vs_loop() -> void:
	print("Course sans obstacle")
	var naive: Array = []
	for i in 16:
		naive.append(BlockDefs.make("move", {"n": "50"}))
	var loop := [BlockDefs.make("forever")]
	loop[0]["c"].append(BlockDefs.make("move", {"n": "10"}))
	var sim := Simulation.new()
	sim.setup("course_1", 120.0)
	sim.add_robot("a", "Naif", 0, naive)
	sim.add_robot("b", "Boucle", 1, loop)
	sim.start()
	run(sim)
	var res := sim.results()
	check(sim.phase == "ended", "la course se termine")
	check(res["ranking"][0]["id"] == "b", "le programme compact gagne (%s)" % str(res["ranking"]))
	check(sim.robots[0].finished and sim.robots[1].finished, "les deux arrivent")


func _test_race_obstacles() -> void:
	print("Course avec obstacles")
	var sim := Simulation.new()
	sim.setup("course_obstacles_1", 120.0)
	sim.add_robot("a", "Malin", 0, _loop_program())
	var dumb := [BlockDefs.make("forever")]
	dumb[0]["c"].append(BlockDefs.make("move", {"n": "10"}))
	sim.add_robot("b", "Fonceur", 1, dumb)
	sim.start()
	run(sim, 60.0)
	var a: Simulation.Robot = sim.robots[0]
	var b: Simulation.Robot = sim.robots[1]
	check(a.finished, "le robot qui saute arrive (%.1f s, chutes=%d)" % [a.finish_time, a.falls])
	check(not b.finished, "le robot qui fonce n'arrive pas (x=%.0f)" % b.pos.x)


func _test_combat() -> void:
	print("Combat")
	var sim := Simulation.new()
	sim.setup("combat_1", 60.0)
	# tireur : tourne jusqu'a voir un ennemi puis tire
	var prog := [BlockDefs.make("forever")]
	var c := BlockDefs.make("if_else", {"cond": {"w": "ennemi", "z": 1}})
	c["c"].append(BlockDefs.make("shoot"))
	c["e"].append(BlockDefs.make("turn_r", {"n": "10"}))
	prog[0]["c"].append(c)
	sim.add_robot("a", "Tireur", 0, prog)
	sim.add_robot("dummy", "Mannequin", -1, [], true)
	sim.start()
	run(sim, 4.0)
	check(sim.robots[0].kills == 0, "pas de tir a travers les murs")
	sim.robots[0].pos = Vector2(300, 640)
	run(sim, 20.0)
	check(sim.robots[0].kills >= 1, "le tireur detruit le mannequin (%d)" % sim.robots[0].kills)
	var snap := sim.snapshot()
	check(snap["r"].size() == 2, "snapshot ok")
	# changement de programme en direct
	sim.set_program("a", [BlockDefs.make("shield_on")])
	run(sim, 1.0)
	check(sim.robots[0].shield, "programme change en cours de partie")


func _test_campaign_tracks() -> void:
	print("Campagne")
	# Distances dans l'axe du robot, D/G = pivot de 90°, S = saut.
	var routes := [
		[700],
		[270, "S", 320],
		[525, "D", 500],
		[190, "S", 215, "D", 225, "S", 20, "S"],
		[325, "D", 400, "G", 400],
		[150, "S", 80, "S", 80, "S", 80],
		[260, "S", 320],
		[180, "S", 225, "G", 300, "S", 200],
		[650, "D", 85, "S", 70, "D", 250, "S", 230, "G", 275, "G", 310, "S", 240],
		[260, "S", 295, "D", 410, "S", 70, "D", 375, "S", 155, "D", 210],
	]
	var courses := Maps.course_ids()
	check(courses.size() == routes.size() and Maps.ids().size() == 14, "10 courses, 1 arene et 3 recoltes")
	for i in mini(courses.size(), routes.size()):
		var sim := Simulation.new()
		sim.setup(courses[i], 120.0)
		var program: Array = []
		for action in routes[i]:
			match action:
				"S": program.append(BlockDefs.make("jump"))
				"D": program.append(BlockDefs.make("turn_r", {"n": "90"}))
				"G": program.append(BlockDefs.make("turn_l", {"n": "90"}))
				_: program.append(BlockDefs.make("move", {"n": str(action)}))
		sim.add_robot("a", "Solo", 0, program)
		sim.start(true)
		run(sim, 60.0)
		var robot: Simulation.Robot = sim.robots[0]
		check(robot.finished and robot.falls == 0,
			"niveau %d jouable jusqu'a l'arrivee (%s, chutes=%d)" % [i + 1, robot.pos, robot.falls])
	var detour := Simulation.new()
	detour.setup("course_7", 60.0)
	detour.add_robot("a", "Contournement", 0, [
		BlockDefs.make("move", {"n": "110"}), BlockDefs.make("turn_l", {"n": "90"}),
		BlockDefs.make("move", {"n": "215"}), BlockDefs.make("turn_r", {"n": "90"}),
		BlockDefs.make("move", {"n": "475"}), BlockDefs.make("turn_r", {"n": "90"}),
		BlockDefs.make("move", {"n": "215"}), BlockDefs.make("turn_l", {"n": "90"}),
		BlockDefs.make("move", {"n": "115"}),
	])
	detour.start(true)
	run(detour, 60.0)
	check(detour.robots[0].finished, "le raccourci peut aussi etre contourne sans saut")
	var race := Simulation.new()
	race.setup("course_3", 60.0)
	race.add_robot("a", "Alice", 0, [BlockDefs.make("move", {"n": "525"})])
	race.add_robot("b", "Bob", 1, [BlockDefs.make("move", {"n": "525"})])
	race.start(true)
	run(race, 10.0)
	check(race.robots[0].pos.is_equal_approx(race.robots[1].pos), "course de classe : meme piste sans collision")
	var closed := Simulation.new()
	closed.setup("course_3", 60.0)
	closed.add_robot("a", "Alice", 0, [BlockDefs.make("turn_l", {"n": "90"}), BlockDefs.make("jump")])
	closed.start(true)
	run(closed, 5.0)
	check(closed.robots[0].pos.y >= 250.0 + LevelLayout.WALL_WIDTH / 2.0 + Simulation.R - 0.1,
		"les murs restent infranchissables en sautant")
	var circuit := Simulation.new()
	circuit.setup("course_10", 60.0)
	circuit.add_robot("a", "Alice", 0, [BlockDefs.make("turn_r", {"n": "90"}), BlockDefs.make("move", {"n": "400"})])
	circuit.start(true)
	run(circuit, 10.0)
	check(not circuit.robots[0].finished, "l'arrivee du circuit exige les balises")


func _test_auto() -> void:
	print("Pilote auto")
	var sim := Simulation.new()
	sim.setup("combat_1", 120.0)
	# se reparer : va a l'hopital (en contournant les murs) et attend d'etre a 100 %
	sim.add_robot("a", "Auto", 0, [BlockDefs.make("repair"), BlockDefs.make("set_var", {"v": "fini", "n": "1"})])
	sim.add_robot("dummy", "Mannequin", -1, [], true)
	sim.start(true)
	var r: Simulation.Robot = sim.robots[0]
	r.pos = Vector2(500, 300)
	r.hp = 5.0
	run(sim, 30.0)
	check(r.hp >= Simulation.MAX_HP and float(r.vars.get("fini", 0)) == 1.0, "va a l'hopital et se repare (vie %d, pos %s)" % [r.hp, r.pos])
	# soin : 10 % par seconde
	r.hp = 50.0
	r.pos = sim.map["hospitals"][0].get_center()
	run(sim, 1.0)
	check(absf(r.hp - 60.0) < 0.6, "hopital : +10 par seconde (%.1f)" % r.hp)
	# tirer sur l'ennemi : vise tout seul, dans n'importe quelle direction
	var sim2 := Simulation.new()
	sim2.setup("combat_1", 60.0)
	var prog := [BlockDefs.make("forever")]
	var c := BlockDefs.make("if", {"cond": {"w": "ennemi", "z": BlockDefs.ZONE_VISIBLE}})
	c["c"].append(BlockDefs.make("aim"))
	prog[0]["c"].append(c)
	sim2.add_robot("a", "Auto", 0, prog)
	sim2.add_robot("dummy", "Mannequin", -1, [], true)
	sim2.start(true)
	sim2.robots[0].pos = Vector2(300, 640)
	sim2.robots[0].ang = 180.0
	run(sim2, 15.0)
	check(sim2.robots[0].kills >= 1, "tirer sur l'ennemi detruit le mannequin (%d)" % sim2.robots[0].kills)
	# aller vers l'ennemi
	var sim3 := Simulation.new()
	sim3.setup("combat_1", 60.0)
	sim3.add_robot("a", "Auto", 0, [BlockDefs.make("goto", {"d": "ennemi"})])
	sim3.add_robot("dummy", "Mannequin", -1, [], true)
	sim3.start(true)
	sim3.robots[0].pos = Vector2(80, 300)
	run(sim3, 20.0)
	check(sim3.robots[0].pos.distance_to(sim3.robots[1].pos) < 120.0, "aller vers l'ennemi (%s)" % sim3.robots[0].pos)


func _test_buildings() -> void:
	print("Recolte : batiments, habitants, soldats")
	var sim := Simulation.new()
	sim.setup("recolte_3", 300.0)
	var main := BlockDefs.make_stack([BlockDefs.make("start"), BlockDefs.make("goto", {"d": "base"}),
		BlockDefs.make("build", {"b": "maison"}), BlockDefs.make("build", {"b": "maison"}),
		BlockDefs.make("make_habitant"), BlockDefs.make("make_habitant"), BlockDefs.make("make_habitant"),
		BlockDefs.make("build", {"b": "ferme"}), BlockDefs.make("build", {"b": "caserne"}),
		BlockDefs.make("train_soldat")], 20, 20)
	var loop := BlockDefs.make("forever")
	loop["c"] = [BlockDefs.make("goto", {"d": "arbre"}), BlockDefs.make("harvest"), BlockDefs.make("harvest"),
		BlockDefs.make("goto", {"d": "base"}), BlockDefs.make("deposit")]
	var hab := BlockDefs.make_stack([BlockDefs.make("on_habitant"), loop], 20, 400)
	var sol := BlockDefs.make_stack([BlockDefs.make("on_soldat"), BlockDefs.make("say", {"s": "Soldat prêt"})], 400, 400)
	sim.add_robot("a", "Chef", 0, BlockDefs.sanitize([main, hab, sol]))
	sim.start(true)
	var r: Simulation.Robot = sim.robots[0]
	r.stock = {"bois": 20, "pierre": 20, "nourriture": 20, "métal": 10, "eau": 10}
	run(sim, 3.0)
	check(sim._count_buildings(r, "maison") == 2, "2 maisons construites")
	check(sim._count_role(r, "habitant") == 2, "2 habitants (la 3e creation refusee : pas de maison)")
	run(sim, 30.0)
	check(sim._count_buildings(r, "ferme") == 1 and sim._count_buildings(r, "caserne") == 1, "ferme et caserne")
	check(sim._count_role(r, "soldat") == 1, "1 soldat entraine")
	check(int(r.stock.get("bois", 0)) > 20 - 10 - 4, "les habitants rapportent du bois (%s)" % r.stock)
	var snap := sim.snapshot()
	check(snap["h"].size() == 3 and snap["b"].size() == 4, "instantane : habitants et batiments")
	check(sim._list(sim.helpers[0], "habitants") == [1.0, 2.0], "liste des habitants")
	check(sim._num(sim.helpers[1], "mon numéro") == 2.0, "mon numero")
	check(not r.finished, "objectif pas encore atteint (pas d'universite)")
	r.stock["pierre"] = 10
	r.stock["métal"] = 10
	r.stock["eau"] = 10
	r.threads = []
	r.thread_src = [[BlockDefs.make("build", {"b": "universite"})]]
	sim._start_threads(r)
	run(sim, 2.0)
	check(r.finished, "village construit : objectif atteint")


func _test_resources() -> void:
	print("Recolte : les 5 ressources")
	var sim := Simulation.new()
	sim.setup("recolte_2", 400.0)
	var prog: Array = []
	for kind in ["arbre", "rocher", "buisson", "mine", "lac"]:
		prog.append(BlockDefs.make("goto", {"d": kind}))
		var fill := BlockDefs.make("until", {"cond": {"w": "cmp", "a": "sac", "o": "=", "b": "5"}})
		fill["c"].append(BlockDefs.make("harvest"))
		prog.append(fill)
		prog.append(BlockDefs.make("goto", {"d": "base"}))
		prog.append(BlockDefs.make("deposit"))
	sim.add_robot("a", "Recolteur", 0, BlockDefs.sanitize(prog))
	sim.start(true)
	run(sim, 400.0)
	var r: Simulation.Robot = sim.robots[0]
	check(r.finished, "5 de chaque ressource rapportes (%s, %.1f s)" % [r.stock, r.finish_time])
	check(sim._num(r, "métal") == 5.0 and sim._num(r, "eau") == 5.0, "variables metal et eau")


func _test_harvest() -> void:
	print("Recolte")
	var sim := Simulation.new()
	sim.setup("recolte_1", 300.0)
	# pilote auto : arbre -> remplir le sac -> base -> deposer, jusqu'a 10 bois
	var loop := BlockDefs.make("until", {"cond": {"w": "cmp", "a": "bois", "o": ">", "b": "9"}})
	loop["c"].append(BlockDefs.make("goto", {"d": "arbre"}))
	var fill := BlockDefs.make("until", {"cond": {"w": "cmp", "a": "sac", "o": "=", "b": "5"}})
	fill["c"].append(BlockDefs.make("harvest"))
	loop["c"].append(fill)
	loop["c"].append(BlockDefs.make("goto", {"d": "base"}))
	loop["c"].append(BlockDefs.make("deposit"))
	sim.add_robot("a", "Bucheron", 0, [loop])
	sim.start(true)
	run(sim, 300.0)
	var r: Simulation.Robot = sim.robots[0]
	check(r.finished and int(r.stock.get("bois", 0)) >= 10, "rapporte 10 bois (%s, %.1f s)" % [r.stock, r.finish_time])
	check(sim.phase == "ended", "partie finie quand l'objectif est atteint")
	var snap := sim.snapshot()
	check(snap["r"][0].size() == 22 and snap["tr"].size() == sim.map["sources"].size(), "snapshot recolte")


func _test_vars() -> void:
	print("Variables")
	var prog := BlockDefs.sanitize([BlockDefs.make("start")])
	check(BlockDefs.add_var(prog, " score ") == "score" and BlockDefs.add_var(prog, "vie") == "", "creer une variable")
	var back := BlockDefs.sanitize(JSON.parse_string(JSON.stringify(prog)))
	check(BlockDefs.user_vars(back).has("score") and BlockDefs.runnable(back).is_empty(), "variable gardee, pas executee")


func _test_operators() -> void:
	print("Operateurs")
	var sim := Simulation.new()
	sim.setup("course_1", 10.0)
	# si (x > 0 et non (mur juste devant ?)) alors mettre resultat a (2 + 3) x 4
	var c := {"t": "and", "a": {"t": "gt", "a": {"t": "var", "v": "x"}, "b": "0"},
		"b": {"t": "not", "a": {"t": "sense", "w": "mur", "z": 0}}}
	var blk := BlockDefs.make("if", {"cond": c})
	blk["c"].append(BlockDefs.make("set_var", {"v": "resultat", "n": {"t": "mul", "a": {"t": "add", "a": "2", "b": "3"}, "b": "4"}}))
	var prog := BlockDefs.sanitize([blk])
	sim.add_robot("a", "A", 0, prog)
	sim.start(true)
	run(sim, 0.2)
	check(float(sim.robots[0].vars.get("resultat", 0)) == 20.0, "et / non / > / + / x (%s)" % sim.robots[0].vars)
	var loose := BlockDefs.sanitize([BlockDefs.make_stack([BlockDefs.make("start")], 0, 0),
		{"t": "rep", "id": 5, "x": 10, "y": 300, "n": {"t": "lt", "a": {"t": "var", "v": "x"}, "b": "3"}}])
	check(loose.size() == 2 and loose[0]["t"] == "rep" and BlockDefs.runnable(loose).is_empty(), "bloc rond pose seul : garde, pas execute")
	var empty := BlockDefs.sanitize([BlockDefs.make("if")])
	check(BlockDefs.runnable(empty)[0]["p"]["cond"] == null, "case vide = rien")


func _test_console() -> void:
	print("Console")
	var sim := Simulation.new()
	sim.setup("course_1", 10.0)
	var prog := [BlockDefs.make("set_var", {"v": "score", "n": "7"}),
		BlockDefs.make("print", {"s": "Bonjour"}),
		BlockDefs.make("print", {"s": {"t": "var", "v": "score"}}),
		BlockDefs.make("say", {"s": {"t": "add", "a": {"t": "var", "v": "score"}, "b": "0.5"}})]
	sim.add_robot("a", "A", 0, BlockDefs.sanitize(prog))
	sim.start(true)
	run(sim, 1.0)
	var r: Array = sim.snapshot()["r"][0]
	check(r[20].size() == 2 and r[20][0][1] == "Bonjour" and r[20][1][1] == "7", "ecrire dans la console (%s)" % [r[20]])
	check(r[18] == "7.5" and float(r[19].get("score", 0)) == 7.0, "dire + variables (%s, %s)" % [r[18], r[19]])
	var p2 := BlockDefs.sanitize([BlockDefs.make("start")])
	BlockDefs.set_watch(p2, "x", true)
	check(BlockDefs.watched(BlockDefs.sanitize(p2)) == ["x"], "variable cochee gardee")


func _test_sensors_on() -> void:
	print("Capteurs sur la case / hopital / allie")
	var sim := Simulation.new()
	sim.setup("combat_1", 60.0)
	sim.add_robot("a", "A", 0, BlockDefs.sanitize([BlockDefs.make("move", {"n": "400"}), BlockDefs.make("goto", {"d": "hopital"})]))
	sim.add_robot("b", "B", 0, [])
	sim.add_robot("dummy", "M", -1, [], true)
	sim.start(true)
	var r: Simulation.Robot = sim.robots[0]
	sim.robots[1].pos = Vector2(900, 740)   # l'allie est sur l'autre hopital
	run(sim, 15.0)
	check(r.pos.distance_to(r.spawn_pos) < 10.0, "aller a l'hopital = retour au depart (%s)" % r.pos)
	check(sim._cond(r, {"t": "sense", "w": "hopital", "z": BlockDefs.ZONE_ON}), "hopital sur la case")
	check(not sim._cond(r, {"t": "sense", "w": "allie", "z": BlockDefs.ZONE_ON}), "pas d'allie sur la case")
	sim.robots[1].pos = r.pos + Vector2(30, 0)
	check(sim._cond(r, {"t": "sense", "w": "allie", "z": BlockDefs.ZONE_ON}), "allie sur la case")
	# capteur avec distance
	sim.robots[1].pos = Vector2(-500, -500)
	sim.robots[2].pos = r.pos + Vector2(150, 0)
	r.ang = 0.0
	var near := BlockDefs.sanitize([{"t": "rep", "id": 1, "x": 0, "y": 0, "n": {"t": "sense_d", "w": "ennemi", "z": 1, "d": "200"}}])
	var n: Dictionary = near[0]["n"]
	check(sim._cond(r, n), "ennemi devant a moins de 200 pas")
	n["d"] = "80"
	check(not sim._cond(r, n), "pas d'ennemi devant a moins de 80 pas")
	n["z"] = 3
	n["d"] = "1000"
	check(not sim._cond(r, n), "pas d'ennemi derriere")


func _test_lists() -> void:
	print("Listes")
	var sim := Simulation.new()
	sim.setup("combat_1", 60.0)
	var prog := [BlockDefs.make("list_add", {"s": "pomme"}), BlockDefs.make("list_add", {"s": "12"}),
		BlockDefs.make("list_add", {"s": "poire"}), BlockDefs.make("list_del", {"n": "1"}),
		BlockDefs.make("list_set", {"n": "2", "s": "kiwi"}),
		BlockDefs.make("print", {"s": {"t": "item", "a": "1", "l": "ennemis"}}),
		BlockDefs.make("print", {"s": {"t": "item", "a": "1", "l": "vie des ennemis"}}),
		BlockDefs.make("print", {"s": {"t": "list", "l": "liste"}}),
		BlockDefs.make("list_add", {"s": "x", "l": "ennemis"})]
	var c := BlockDefs.make("if", {"cond": {"t": "and", "a": {"t": "has", "l": "liste", "a": "KIWI"},
		"b": {"t": "eq", "a": {"t": "len", "l": "liste"}, "b": "2"}}})
	c["c"].append(BlockDefs.make("print", {"s": "ok"}))
	prog.append(c)
	sim.add_robot("a", "A", 0, BlockDefs.sanitize(prog))
	sim.add_robot("b", "Bob", 1, [])
	sim.add_robot("c", "Cleo", 0, [])
	sim.start(true)
	sim.robots[1].hp = 60.0
	sim.robots[1].pos = Vector2(500, 560)   # hors de l hopital
	run(sim, 2.0)
	var r: Simulation.Robot = sim.robots[0]
	var lines: Array = r.log.map(func(e: Array) -> String: return e[1])
	check(lines == ["Bob", "60", "12 kiwi", "ok"], "listes (%s)" % [lines])
	check(sim._list(r, "alliés") == ["Cleo"] and sim._list(r, "ennemis") == ["Bob"], "ennemis / allies, ennemis non modifiable")


func _test_shooter() -> void:
	print("Qui tire")
	var sim := Simulation.new()
	sim.setup("combat_1", 60.0)
	sim.add_robot("a", "A", 0, [])
	sim.add_robot("b", "Bob", 1, [])
	sim.add_robot("c", "Cleo", 1, [])
	sim.add_robot("d", "Dan", 0, [])
	sim.start(true)
	var a: Simulation.Robot = sim.robots[0]
	check(sim._num(a, {"t": "enemy_shot"}) == 0.0, "personne ne tire : 0")
	sim._fire(sim.robots[2])   # Cleo = ennemi n 2
	sim._fire(sim.robots[3])   # Dan = allie n 1
	check(sim._num(a, {"t": "enemy_shot"}) == 2.0 and sim._num(a, {"t": "ally_shot"}) == 1.0,
		"n de l'ennemi / de l'allie qui tire (%s, %s)" % [sim._num(a, {"t": "enemy_shot"}), sim._num(a, {"t": "ally_shot"})])
	check(sim._text(a, {"t": "item", "a": {"t": "enemy_shot"}, "l": "ennemis"}) == "Cleo", "son nom dans la liste ennemis")
	sim.robots[0].vars["compteur"] = 3.0
	check(sim._text(a, {"t": "join", "a": "Tué ", "b": {"t": "join", "a": {"t": "var", "v": "compteur"}, "b": " ennemis"}}) == "Tué 3 ennemis", "regrouper")
	check(sim._cond(a, {"t": "enemy_fires"}) and sim._cond(a, {"t": "ally_fires"}), "un ennemi / un allie tire ?")


func _test_levels() -> void:
	print("Niveaux")
	var prog := BlockDefs.sanitize([BlockDefs.make("start"), BlockDefs.make("move")])
	BlockDefs.add_var(prog, "score")
	BlockDefs.switch_level(prog, "auto")
	check(BlockDefs.level_of(prog) == "auto" and BlockDefs.runnable(prog).is_empty(), "auto : programme neuf")
	prog.append(BlockDefs.make_stack([BlockDefs.make("start"), BlockDefs.make("aim")], 10, 10))
	prog = BlockDefs.sanitize(JSON.parse_string(JSON.stringify(prog)))
	BlockDefs.switch_level(prog, "dev")
	var run_dev := BlockDefs.runnable(prog)
	check(run_dev.size() == 1 and run_dev[0]["t"] == "move" and BlockDefs.user_vars(prog).has("score"), "retour en dev : son code, variables communes")
	BlockDefs.switch_level(prog, "auto")
	var run_auto := BlockDefs.runnable(prog)
	check(run_auto.size() == 1 and run_auto[0]["t"] == "aim", "retour en auto : son code")


func _test_parallel() -> void:
	print("Piles en parallele")
	var sim := Simulation.new()
	sim.setup("combat_1", 60.0)
	var f1 := BlockDefs.make("forever")
	f1["c"].append(BlockDefs.make("turn_r", {"n": "10"}))
	var f2 := BlockDefs.make("forever")
	f2["c"].append(BlockDefs.make("change_var", {"v": "compteur", "n": "1"}))
	f2["c"].append(BlockDefs.make("wait", {"n": "0.5"}))
	var prog := [BlockDefs.make_stack([BlockDefs.make("start"), f1], 0, 0),
		BlockDefs.make_stack([BlockDefs.make("start"), f2], 300, 0)]
	sim.add_robot("a", "A", 0, BlockDefs.sanitize(prog))
	sim.start(true)
	var ang0: float = sim.robots[0].ang
	run(sim, 2.0)
	var r: Simulation.Robot = sim.robots[0]
	check(float(r.vars.get("compteur", 0)) >= 4.0 and absf(r.ang - ang0) > 1.0, "les 2 piles tournent en meme temps (compteur %s)" % r.vars.get("compteur", 0))
	check((sim.snapshot()["r"][0][6] as Array).size() == 2, "2 blocs surlignes")


func _test_animation_snapshot() -> void:
	print("Animations")
	var sim := Simulation.new()
	sim.setup("combat_1", 60.0)
	sim.add_robot("a", "Robot", 0, [BlockDefs.make("add_y", {"n": "20"}), BlockDefs.make("shoot")])
	sim.start()
	sim.phase = "running"
	var robot: Simulation.Robot = sim.robots[0]
	robot.pos = Vector2(500, 700)
	robot.ang = 135.0
	sim.step()
	var state: Array = sim.snapshot()["r"][0]
	check(state[14] == -90.0 and state[2] == 135.0, "montee vers le nord, visee conservee")
	while robot.shoot_t == 0.0 and sim.time < 1.0:
		sim.step()
	var snap := sim.snapshot()
	check(snap["sa"].size() == 1 and is_equal_approx(snap["sa"][0], 135.0), "projectile dirige a 135 degres")
	check(is_equal_approx(snap["r"][0][15], Simulation.SHOT_ANIMATION_TIME), "animation declenchee au tir")
	sim.step()
	state = sim.snapshot()["r"][0]
	check(state[15] > 0.0 and state[15] < Simulation.SHOT_ANIMATION_TIME, "animation du tir en cours")


func _test_sanitize() -> void:
	print("Nettoyage")
	var bad := [{"t": "move", "p": {"n": 5}, "id": 3.0}, {"t": "hack"}, "x", {"t": "repeat", "c": [{"t": "jump"}]}]
	var s := BlockDefs.runnable(BlockDefs.sanitize(bad))
	check(s.size() == 2, "blocs inconnus retires, ancien programme place sous l'evenement")
	check(typeof(s[0]["id"]) == TYPE_INT, "ids entiers")
	check(s[1]["c"].size() == 1, "enfants conserves")
	var j = JSON.parse_string(JSON.stringify(BlockDefs.sanitize(_loop_program())))
	check(BlockDefs.count_blocks(BlockDefs.runnable(BlockDefs.sanitize(j))) == 6, "aller-retour JSON")
	var loose := BlockDefs.sanitize(j)
	loose.append(BlockDefs.make_stack([BlockDefs.make("jump")], 300, 300))
	check(BlockDefs.count_blocks(BlockDefs.runnable(loose)) == 6, "pile sans evenement ignoree")
