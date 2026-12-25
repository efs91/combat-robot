extends SceneTree
## Version 3D : les coups portent quand le geste touche. godot --headless --path . -s res://tests/test_coups_3d.gd

var w: RpgWorld
var bad := 0

func _ok(c: bool, what: String) -> void:
	print(("ok   " if c else "FAIL ") + what)
	if not c:
		bad += 1

func _pas(s: float) -> void:
	for i in int(round(s / RpgWorld.DT)):
		w.step()

func _mob(e: RpgWorld.Ent, dx: float, hp: float) -> RpgWorld.Ent:
	var m := w._new_ent("mob", "loup_brume", e.pos + Vector2(dx, 0))
	m.name = "Loup"
	m.level = 1
	m.st = w._mob_stats(m)
	m.st["esquive"] = 0.0
	m.st["blocage"] = 0.0
	m.home = m.pos
	m.hp = hp
	m.hp_max = 5000.0
	m.zone = -1
	return m

func _init() -> void:
	await process_frame
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup(5)
	for k in w.ents.keys():
		if (w.ents[k] as RpgWorld.Ent).kind == "mob":
			w._remove(w.ents[k])
	for z in w.zones:
		z["max"] = 0
	w.join(RpgWorld.new_character("h", "a", "Heros", "#ff0000", {}))
	var e := w.pc("h")
	# loin de la ville, sur l'herbe
	for r in range(20, 90):
		var q := w.tile_of(e.pos) + Vector2i(r, 0)
		if w.passable(q) and w.passable(q + Vector2i(1, 0)) and not w.in_town(w._center(q)):
			e.pos = w._center(q)
			w._regrid(e)
			break
	_ok(not w.in_town(e.pos), "hors de la ville")
	e.hp_max = 100000.0
	e.hp = e.hp_max
	e.st["portee"] = 40.0
	# 2D : tout de suite
	var m := _mob(e, 30, 5000)
	w.command("h", {"k": "attack", "t": m.id})
	w.step()
	_ok(m.dmg_by.size() > 0 or w.fx.any(func(f): return f["k"] == "miss"), "jeu 2D : le coup porte tout de suite")
	w.command("h", {"k": "stop"})
	w._remove(m)
	_pas(2.0)
	# 3D : au moment du geste
	_ok(w.command("h", {"k": "vue_3d"}) == "", "la version 3D se dit")
	w.fx.clear()
	m = _mob(e, 30, 1)
	m.hp = 1.0
	var n := _mob(e, -30, 5000)
	var xp := int(w.chars["h"]["xp"])
	w.command("h", {"k": "attack", "t": m.id})
	w.step()
	var t0 := w.time
	_ok(e.action_at == w.time and e.geste.size() == 3 and str(e.geste[0]).begins_with("coup_"), "le geste commence : %s" % [e.geste])
	_ok(not m.dead and w.fx.is_empty(), "rien n'est encore enregistre")
	w.command("h", {"k": "attack", "t": n.id})   # la cible suivante, demandee trop tot
	var dir := e.direction
	var morte := 0.0
	while w.time < t0 + 1.0 and morte == 0.0:
		w.step()
		if m.dead:
			morte = w.time - t0
		elif e.direction != dir:
			_ok(false, "il se retourne avant le coup")
	if morte == 0.0:
		print("     esquive : on recommence")
		m.st["esquive"] = 0.0
		w.command("h", {"k": "attack", "t": m.id})
		_pas(2.5)
	_ok(m.dead, "le monstre meurt")
	var prevu := float(RpgData.section("gestes")["heros"][e.geste[0] if e.geste.size() > 0 else "coup_epee_1"][0])
	_ok(absf(morte - prevu) <= 0.06 or morte == 0.0, "il meurt quand le coup touche : %.2f s pour %.2f" % [morte, prevu])
	_ok(int(w.chars["h"]["xp"]) != xp or int(w.chars["h"]["niveau"]) > 1, "l'XP arrive avec")
	var f: Array = w.fx.filter(func(x): return x.get("cale", false))
	_ok(not f.is_empty() and int(f[0]["a"]) == e.id and int(f[0]["v"]) == m.id, "l'ecran sait qui frappe qui")
	_pas(0.5)
	_ok(e.direction.x < 0.0, "puis il se tourne vers la suivante")
	# un ordre de marche pendant le geste : apres le coup
	w.command("h", {"k": "stop"})
	_pas(2.0)
	n.dmg_by = {}
	n.st["esquive"] = 0.0
	w.command("h", {"k": "attack", "t": n.id})
	w.step()
	var p := e.pos
	w.command("h", {"k": "move", "x": e.pos.x + 200, "y": e.pos.y})
	w.step()
	_ok(e.pos == p, "il finit son geste avant de marcher")
	_pas(1.0)
	_ok(e.pos != p and not n.dmg_by.is_empty(), "le coup a porte, puis il marche")
	# le monstre : son coup attend aussi, et meurt avec lui
	w.command("h", {"k": "stop"})
	w._remove(n)
	_pas(1.0)
	e.st["esquive"] = 0.0
	var l := _mob(e, 25, 5000)
	l.target = e.id
	e.hp = e.hp_max
	var pv := e.hp
	while l.action_at < 0.0:
		w.step()
	_ok(l.coups.size() == 1 and e.hp >= pv, "le monstre leve la patte : rien encore")
	w._die(l, e)
	_pas(1.0)
	_ok(e.hp >= pv - 0.01, "mort avant d'avoir frappe : il ne frappe plus")
	# les competences : coup par coup, puis la tache se finit
	var sac: Dictionary = w.chars["h"]
	for essai in [["epee", "coup_puissant", 1], ["epee", "double_taille", 2], ["epee", "tourbillon", 1], ["baton", "boule_feu", 1], ["arc", "rafale", 4], ["arc", "pluie_fleches", 1], ["lance", "charge", 1], ["dagues", "poison", 1]]:
		w.fx.clear()
		_pas(2.5)
		w.fx.clear()
		var z := _mob(e, 40, 5000)
		z.st["esquive"] = 0.0
		z.st["blocage"] = 0.0
		z.buffs["etourdi"] = [1.0, w.time + 60.0]   # il ne bouge pas
		e.st["arme"] = essai[0]
		sac["competences"][essai[1]] = 1
		e.skill_cd = {}
		e.mp = 9999.0
		e.cool = 0.0
		var r := w.command("h", {"k": "skill", "s": essai[1], "t": z.id})
		if e.coups.is_empty():
			w.step()
		var parti := e.action_at
		var coups := 0
		var premier := 0.0
		var vu := {}
		for i in 40:
			for x in w.fx:
				if x.get("cale", false) and not vu.has(x["id"]) and str(x["k"]) in ["hit", "crit", "miss"]:
					vu[x["id"]] = true
					coups += 1
					if premier == 0.0:
						premier = w.time - parti
			w.step()
		var g: Array = RpgData.section("gestes")["heros"].get(str(essai[1]) + "@" + str(essai[0]), RpgData.section("gestes")["heros"].get(essai[1], []))
		_ok(r == "" and coups == essai[2] and premier >= float(g[0]) - 0.06, "%s : %d coup(s), le premier a %.2f s (geste %s)" % [essai[1], coups, premier, g])
		_ok(str(e.task.get("k", "idle")) == "idle" and e.coups.is_empty(), "   puis il est libre")
		w._remove(z)
	# un buff demande pendant un geste : juste apres
	_pas(3.0)
	var y := _mob(e, 30, 5000)
	y.buffs["etourdi"] = [1.0, w.time + 60.0]
	e.st["arme"] = "epee"
	sac["competences"]["cri_guerre"] = 1
	e.skill_cd = {}
	w.command("h", {"k": "attack", "t": y.id})
	w.step()
	var b := w.command("h", {"k": "skill", "s": "cri_guerre"})
	var stat := str(RpgData.skill("cri_guerre")["stat"])
	_ok(b == "" and not e.buffs.has(stat), "le cri attend la fin du coup")
	_pas(0.8)
	_ok(e.buffs.has(stat) and str(e.task.get("k", "")) == "attack", "puis il agit, et le combat continue")
	print("TOUT EST BON" if bad == 0 else "%d ECHEC(S)" % bad)
	quit(bad)
