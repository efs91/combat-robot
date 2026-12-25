extends SceneTree
## Repérer un coéquipier par son n°, le buffer, le défendre. godot --headless --path . -s res://tests/test_coequipier.gd

var fails := 0
var w: RpgWorld


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func run(s: float) -> void:
	for i in int(s / RpgWorld.DT):
		w.step()


func val(type: String, p := {}) -> Variant:
	return w.vm._val(w.vm.make_ctx("p", "p", w.pc("p").id, []), BlockDefs.make_rep(type, p))


func bloc(type: String, p := {}) -> void:
	var c := w.vm.make_ctx("p", "p", w.pc("p").id, [])
	w.vm._game_exec(c, {"wait": {}}, {"t": type}, p)


func place(e: RpgWorld.Ent, pos: Vector2) -> void:
	e.pos = pos
	w._regrid(e)


func _init() -> void:
	await process_frame
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("q", "b", "Lila", "#00ff00", {}))
	w.join(RpgWorld.new_character("p", "a", "Garde", "#ff0000", {}))
	w.join(RpgWorld.new_character("r", "c", "Autre", "#0000ff", {}))
	var e := w.pc("p")
	var q := w.pc("q")
	var r := w.pc("r")
	check(val("g_job_id") == 0.0, "sans groupe : pas de marchand")
	w.command("q", {"k": "party_invite", "t": e.id})
	w.command("p", {"k": "party_accept"})
	w.chars["q"]["metier"] = "marchand"
	w.chars["p"]["metier"] = "chasseur"

	print("== repérer")
	check(val("g_member_id", {"a": "1"}) == float(q.id) and val("g_member_id", {"a": "2"}) == float(e.id) and val("g_member_id", {"a": "3"}) == 0.0, "n° des membres 1, 2, et 3 qui n'existe pas")
	check(val("g_leader_id") == float(q.id), "n° du chef")
	check(val("g_player_id", {"a": "lila"}) == float(q.id) and val("g_player_id", {"a": "Autre"}) == float(r.id) and val("g_player_id", {"a": "Personne"}) == 0.0, "n° d'un joueur par son nom")
	check(val("g_job_id", {"jb": "marchand"}) == float(q.id) and val("g_job_id", {"jb": "voleur"}) == 0.0 and val("g_job_id", {"jb": "chasseur"}) == 0.0, "n° par métier (jamais moi)")
	check(val("g_is_job", {"a": str(q.id), "jb": "marchand"}) and not val("g_is_job", {"a": str(q.id), "jb": "voleur"}), "le n° est marchand ?")

	print("== de loin")
	var ici := e.pos
	place(q, ici + Vector2(3000, 0))
	place(r, ici + Vector2(3000, 0))
	check(val("g_dist", {"a": str(q.id)}) == 3000.0 and val("g_dist", {"a": str(r.id)}) == -1.0, "distance : un coéquipier même loin, pas les autres joueurs")
	check(val("g_player_id", {"a": "Autre"}) == 0.0 and val("g_player_id", {"a": "Lila"}) == float(q.id), "un joueur loin et hors du groupe ne se trouve pas")
	q.hp = q.hp_max * 0.5
	check(val("g_hp_pct_of", {"a": str(q.id)}) == 50.0, "% de vie")

	print("== buffer")
	place(q, ici + Vector2(100, 0))
	w.chars["p"]["competences"] = {"force": 1, "soin": 1}
	e.mp = 9999.0
	bloc("g_skill_id", {"sk": "force", "id": str(q.id)})
	check(val("g_has_buff_id", {"a": str(q.id), "bf": "phys"}) and not val("g_has_buff"), "force : sur lui, pas sur moi")
	var avant := q.hp
	e.mp = 9999.0
	bloc("g_skill_id", {"sk": "soin", "id": str(q.id)})
	check(q.hp > avant, "soin : sur lui")
	check(BlockDefs.choice_ok("g_skill_id", "sk", "soin") and BlockDefs.choice_ok("g_skill_id", "sk", "force") and not BlockDefs.choice_ok("g_skill_id", "sk", "boule_feu") and not BlockDefs.choice_ok("g_skill_id", "sk", "soin_zone"), "le menu : seulement ce qui se donne")

	print("== défendre")
	var m: RpgWorld.Ent = null
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "mob" and not o.dead and o.type == "gloubi" and not w.in_town(o.pos):
			m = o
			break
	place(q, m.pos + Vector2(60, 0))
	place(e, m.pos + Vector2(150, 0))
	check(not val("g_attacked_id", {"a": str(q.id)}) and val("g_attacker_of", {"a": str(q.id)}) == 0.0, "au calme : pas attaqué")
	m.hp_max = 60.0
	m.hp = 60.0
	q.hp = q.hp_max
	w._hit(m, q, 1.0, 0.0)
	check(val("g_attacked_id", {"a": str(q.id)}) and val("g_attacker_of", {"a": str(q.id)}) == float(m.id), "frappé : attaqué, et par ce monstre")
	# l'escorte : si le marchand est attaqué, attaquer celui qui l'attaque ; sinon le suivre
	var qui := {"t": "g_job_id", "jb": "marchand"}
	var defendre := BlockDefs.make("if", {"cond": {"t": "g_attacked_id", "a": qui}})
	defendre["c"] = [BlockDefs.make("g_attack_id", {"id": {"t": "g_attacker_of", "a": qui}})]
	var suivre := BlockDefs.make("if", {"cond": {"t": "not", "a": {"t": "g_following"}}})
	suivre["c"] = [BlockDefs.make("g_follow_id", {"id": qui})]
	var tours := BlockDefs.make("forever")
	tours["c"] = [defendre, suivre]
	w.chars["p"]["programmes"] = {"principal": BlockDefs.sanitize([BlockDefs.make_stack([BlockDefs.make("start"), tours], 0, 0)])}
	w.vm.load_program("p")
	run(0.5)
	check(str(e.task.get("k", "")) == "attack" and int(e.task.get("t", 0)) == m.id, "le programme d'escorte attaque l'agresseur")
	m.target = 0
	w._die(m, e)
	w.time += 4.0
	for o: RpgWorld.Ent in w.near_ents(e.pos, 1):   # les autres monstres du coin ne comptent pas ici
		if o.kind == "mob":
			w._remove(o)
	run(0.5)
	check(str(e.task.get("k", "")) == "follow" and int(e.task.get("t", 0)) == q.id, "puis il suit de nouveau le marchand")
	w.vm.set_running("p", false)
	w.command("p", {"k": "stop"})

	print("== son transport")
	check(val("g_cart_of", {"a": str(q.id)}) == 0.0, "pas de transport : 0")
	var tr := RpgWorld.Ent.new()
	tr.id = 999999
	tr.kind = "pet"
	tr.type = "transport_ane"
	tr.owner = q.id
	tr.hp_max = 100.0
	tr.hp = 80.0
	tr.pos = q.pos
	w.ents[tr.id] = tr
	q.cart = tr.id
	check(val("g_cart_of", {"a": str(q.id)}) == 999999.0 and val("g_hp_pct_of", {"a": "999999"}) == 80.0, "n° et vie de son transport")
	check(not val("g_attacked_id", {"a": str(q.id)}), "au calme")
	tr.hit_by[r.id] = w.time
	check(val("g_attacked_id", {"a": str(q.id)}) and val("g_attacked_id", {"a": "999999"}) and val("g_attacker_of", {"a": str(q.id)}) == float(r.id), "transport frappé : son maître est attaqué aussi")
	print("RATES : %d" % fails if fails > 0 else "TOUT EST BON")
	quit(1 if fails > 0 else 0)
