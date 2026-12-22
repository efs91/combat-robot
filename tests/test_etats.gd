extends SceneTree
## Ralentissement et brulure des monstres : godot --headless --path . -s res://tests/test_etats.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	await process_frame
	var w := RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	var c := RpgWorld.new_character("h", "a", "H", "#ff0000", {})
	c["niveau"] = 30
	w.join(c)
	var h: RpgWorld.Ent = w.pc("h")
	var m: RpgWorld.Ent = null
	var spot := Vector2.INF
	for e: RpgWorld.Ent in w.ents.values():
		if e.kind != "mob" or e.variant != "normal":
			continue
		for a in 16:
			var q := e.pos + Vector2.from_angle(a * TAU / 16.0) * 280.0
			if w.passable(w.tile_of(q), false) and not w.in_town(q) and w._straight(e.pos, q, true):
				m = e
				spot = q
				break
		if m != null:
			break
	var start := m.pos
	var walked := {}
	var blows := {}
	for slow in [0.0, 0.5]:
		_reset(w, m, h, start, spot, slow)
		for i in 10:
			w.step()
		walked[slow] = start.distance_to(m.pos)
		_reset(w, m, h, start, start + (spot - start).normalized() * 20.0, slow)
		var n := 0
		for i in 120:
			h.hp = 1e9
			var before := m.action_at
			w.step()
			if m.action_at != before:
				n += 1
		blows[slow] = n
	print("  marche en 1 s : ", walked, "   coups en 12 s : ", blows)
	check(absf(walked[0.5] / walked[0.0] - 0.5) < 0.05, "ralenti de 50 % : il marche deux fois moins vite")
	check(blows[0.5] <= ceili(blows[0.0] * 0.55) and blows[0.5] > 0, "et il frappe deux fois moins souvent")
	h.buffs["vitesse"] = [-0.5, w.time + 5.0]
	check(RpgWorld.attack_pace(h) == 1.0, "un joueur ralenti frappe comme avant")
	h.buffs = {}
	# un petit ralentissement n'efface pas un plus fort
	m.buffs = {"vitesse": [-0.8, w.time + 4.0]}
	m.hp = 1e6
	m.hp_max = 1e6
	w._skill_hit(h, m, 10.0, 10.0, 0.5, "")
	check(float(m.buffs["vitesse"][0]) == -0.8, "le plus fort ralentissement reste")
	# brulure
	_reset(w, m, h, start, start + (spot - start).normalized() * 20.0, 0.0)
	m.hp = 5000.0
	m.hp_max = 5000.0
	for i in 200:
		w._apply_status(h, m, "feu", 100.0, 1.0)
		if m.buffs.has("brulure"):
			break
	h.pos = spot + Vector2(3000, 3000)   # plus personne ne le frappe
	m.target = 0
	m.fight_t = w.time
	var seen := {}
	var jumps := 0
	for i in 45:
		var before := m.hit_at
		w._tick_n += 1
		w.time += RpgWorld.DT
		w._tick_buffs(m)
		if m.hit_at != before:
			jumps += 1
		for f in w.fx:
			if f["k"] == "burn":
				seen[f["id"]] = f["txt"]
	print("  brulure : ", seen.values(), "  vie perdue : ", 5000.0 - m.hp)
	check(seen.size() >= 3 and seen.values().all(func(t: String) -> bool: return t == "15"), "un chiffre par seconde")
	check(5000.0 - m.hp == 15.0 * seen.size() and jumps == seen.size(), "la vie baisse d'autant et il sursaute")
	check(not m.buffs.has("brulure"), "elle s'arrete")
	print("TESTS ETATS: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


func _reset(w: RpgWorld, m: RpgWorld.Ent, h: RpgWorld.Ent, at: Vector2, hero: Vector2, slow: float) -> void:
	m.pos = at
	m.home = at
	m.path = []
	m.task = {}
	m.repath_t = 0.0
	m.cool = 0.0
	m.buffs = {} if slow == 0.0 else {"vitesse": [-slow, w.time + 60.0]}
	m.target = h.id
	h.pos = hero
	h.hp = 1e9
	h.path = []
	h.task = {}
	w._regrid(m)
	w._regrid(h)
