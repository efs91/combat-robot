extends SceneTree
## Sur son transport : buffs et soins sans descendre, brique de distance. godot --headless --path . -s res://tests/test_transport.gd

var fails := 0
var w: RpgWorld


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func cmd(k: String, p := {}) -> String:
	p["k"] = k
	return w.command("p", p)


## Lance une compétence sans attendre la recharge ni manquer de mana.
func sort(e: RpgWorld.Ent, sid: String, t := 0) -> String:
	w.chars["p"]["competences"][sid] = 1
	e.mp = 100000.0
	e.skill_cd = {}
	return cmd("skill", {"s": sid, "t": t})


func _init() -> void:
	await process_frame
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("p", "a", "P", "#ff0000", {}))
	w.join(RpgWorld.new_character("q", "b", "Q", "#00ff00", {}))
	var e := w.pc("p")
	var q := w.pc("q")
	var c: Dictionary = w.chars["p"]
	c["competences"] = {}
	q.pos = e.pos + Vector2(100, 0)
	w._regrid(q)
	check(_dist(e) == -1.0, "pas de transport : -1")
	c["transport"] = {"type": "transport_1", "cargo": {}}
	w._spawn_cart(e)
	var p: RpgWorld.Ent = w.ents[e.cart]
	p.pos = e.pos + Vector2(120, 0)
	check(_dist(e) == 120.0, "la distance du transport (%s)" % _dist(e))
	e.riding = true
	check(w.is_riding(e) and _dist(e) == 0.0, "dessus : 0")

	print("buffs et soins : je reste dessus")
	var rates: Array = []
	for sid: String in RpgData.section("competences"):
		var d := RpgData.skill(sid)
		if not str(d["type"]) in ["buff", "soin"]:
			continue
		e.st["arme"] = (RpgData.section("arbres")[str(d["arbre"])].get("armes", [""]) + [""])[0]
		q.hp = 1.0
		var cote := e.direction
		var err := sort(e, sid, q.id)
		if err != "" or not w.is_riding(e) or e.direction != cote or (str(d["type"]) == "soin" and q.hp <= 1.0):
			rates.append(sid + " " + Langue.lire(err))
	check(rates.is_empty(), "les 18 buffs et les 5 soins, avec un allié choisi à côté %s" % [rates])
	e.task = {"k": "move", "p": e.pos + Vector2(200, 0), "src": "mouse"}
	sort(e, "soin", q.id)
	check(w.is_riding(e) and str(e.task["k"]) == "move", "soigner en roulant : on continue d'avancer")

	print("buffs sur un allié")
	var donnes: Array = []
	var gardes: Array = []
	for sid: String in RpgData.section("competences"):
		var d := RpgData.skill(sid)
		if str(d["type"]) != "buff":
			continue
		e.st["arme"] = (RpgData.section("arbres")[str(d["arbre"])].get("armes", [""]) + [""])[0]
		e.buffs = {}
		q.buffs = {}
		sort(e, sid, q.id)
		if q.buffs.has(str(d["stat"])) and e.buffs.is_empty():
			donnes.append(sid)
		elif e.buffs.has(str(d["stat"])) and q.buffs.is_empty():
			gardes.append(sid)
	donnes.sort()
	check(donnes == ["ailes_vent", "benediction", "bouclier_lumiere", "esprit_vif", "force", "peau_dure", "regeneration", "sagesse", "vitesse"], "soins et soutien : sur lui %s" % [donnes])
	check(gardes.size() == 9, "armes et éléments : sur moi %s" % [gardes])
	q.buffs = {}
	var degats := float(w.stats_of(q)["phys"])
	sort(e, "force", q.id)
	check(w.is_riding(e) and float(w.stats_of(q)["phys"]) > degats, "il tape plus fort, et je suis toujours sur mon transport")
	sort(e, "ailes_vent", q.id)
	check(sort(e, "vitesse", q.id) != "" and float(q.buffs["vitesse"][0]) > 0.5, "un buff plus faible n'efface pas le sien")
	q.pos = e.pos + Vector2(400, 0)
	check(sort(e, "force", q.id) != "" and sort(e, "peau_pierre", q.id) == "", "trop loin : refusé, mais un buff pour moi passe")
	q.pos = e.pos + Vector2(100, 0)
	w.duels["p"] = "q"
	w.duels["q"] = "p"
	q.buffs = {}
	sort(e, "force", q.id)
	check(q.buffs.is_empty() and e.buffs.has("phys"), "jamais sur mon adversaire de duel")
	w.duels.clear()
	print("brique : donner à un allié qui ne l'a pas")
	w.command("p", {"k": "party_invite", "t": q.id})
	w.command("q", {"k": "party_accept"})
	c["competences"]["force"] = 1
	e.skill_cd = {}
	e.buffs = {}
	_bloc(e, "g_buff_ally", {"sk": "force"})
	check(q.buffs.has("phys") and e.buffs.is_empty(), "il reçoit le buff")
	e.skill_cd = {}
	_bloc(e, "g_buff_ally", {"sk": "force"})
	check(e.skill_cd.is_empty(), "il l'a déjà : rien n'est lancé")
	check(BlockDefs.choice_ok("g_buff_ally", "sk", "force") and not BlockDefs.choice_ok("g_buff_ally", "sk", "garde") and not BlockDefs.choice_ok("g_buff_ally", "sk", "soin"), "le menu de la brique : seulement les buffs qui se donnent")
	c["competences"] = {}

	print("attaques : je descends")
	var m: RpgWorld.Ent = null
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "mob" and not o.dead and not w.in_town(o.pos):
			m = o
			break
	check(cmd("attack", {"t": 0}) != "" and w.is_riding(e), "attaquer dans le vide : refusé, je reste dessus")
	e.pos = m.pos + Vector2(60, 0)
	w._regrid(e)
	check(cmd("attack", {"t": m.id}) == "" and not w.is_riding(e), "attaquer un monstre : je descends")
	for type in ["attaque", "zone", "multi", "elan", "debuff"]:
		var faits := {}
		for sid: String in RpgData.section("competences"):
			var d := RpgData.skill(sid)
			if str(d["type"]) != type:
				continue
			e.st["arme"] = (RpgData.section("arbres")[str(d["arbre"])].get("armes", [""]) + [""])[0]
			e.riding = true
			m.hp = m.hp_max
			m.dead = false
			var err := sort(e, sid, m.id)
			faits[sid] = err == "" and not w.is_riding(e)
		check(not faits.is_empty() and not faits.values().has(false), "%s : je descends (%d) %s" % [type, faits.size(), faits.keys().filter(func(s: String) -> bool: return not faits[s])])
	print("RATES : %d" % fails if fails > 0 else "TOUT EST BON")
	quit(1 if fails > 0 else 0)


func _bloc(e: RpgWorld.Ent, type: String, p: Dictionary) -> void:
	w.vm._game_exec(w.vm.make_ctx("p", "p", e.id, []), {}, {"t": type}, p)


func _dist(e: RpgWorld.Ent) -> float:
	return float(w.vm._val(w.vm.make_ctx("p", "p", e.id, []), BlockDefs.make_rep("g_cart_dist")))
