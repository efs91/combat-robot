extends SceneTree
## Compétences de vitesse, calées sur Grass Walk de Silkroad : godot --headless --path . -s res://tests/test_vitesse.gd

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
	c["competences"] = {"vitesse": 10, "ailes_vent": 5, "force": 10}   # personnage d'avant : plus de rangs qu'aujourd'hui
	c["sp"] = 100
	w.join(c)
	var h := w.pc("h")
	var rendu := 0
	for r in range(6, 11):
		rendu += RpgWorld.rank_sp(RpgData.skill("vitesse"), r)
	rendu += RpgWorld.rank_sp(RpgData.skill("ailes_vent"), 5)
	check(int(c["competences"]["vitesse"]) == 5 and int(c["competences"]["ailes_vent"]) == 4 and int(c["competences"]["force"]) == 10, "les rangs en trop sont retirés, les autres compétences ne bougent pas")
	check(int(c["sp"]) == 100 + rendu, "leurs SP sont rendus (%d)" % rendu)
	for cas in [["vitesse", [0.2, 0.26, 0.35, 0.44, 0.53]], ["ailes_vent", [0.59, 0.67, 0.73, 0.77]]]:
		var vus := []
		for r in (cas[1] as Array).size():
			c["competences"][cas[0]] = r + 1
			h.buffs.clear()
			h.skill_cd.clear()
			h.cool = 0.0
			h.mp = 9999.0
			var err := w.command("h", {"k": "skill", "s": cas[0]})
			vus.append(snappedf(w.speed_of(h) / h.speed - 1.0, 0.001) if err == "" else err)
		check(vus.size() == cas[1].size() and range(vus.size()).all(func(i: int) -> bool: return vus[i] is float and absf(vus[i] - cas[1][i]) < 0.001), "%s : %s" % [cas[0], vus])
	h.buffs.clear()
	h.skill_cd.clear()
	h.cool = 0.0
	h.mp = 9999.0
	w.command("h", {"k": "skill", "s": "force"})
	check(is_equal_approx(float(h.buffs["phys"][0]), 0.25 * 1.9), "Force garde son calcul")
	print("RESULTAT : %d echec(s)" % fails)
	quit(fails)
