extends SceneTree
## Conditions « je suis en train de suivre / d'attaquer ? » et « je suis attaqué ? ». godot --headless --path . -s res://tests/test_en_train.gd

var fails := 0
var w: RpgWorld


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func run(s: float) -> void:
	for i in int(s / RpgWorld.DT):
		w.step()


func val(type: String) -> bool:
	return bool(w.vm._val(w.vm.make_ctx("p", "p", w.pc("p").id, []), BlockDefs.make_rep(type)))


## « répéter indéfiniment : si je ne suis pas en train de…, alors … »
func boucle(cond: String, bloc: Dictionary, avant: Array = []) -> void:
	var tours := BlockDefs.make("forever")
	if cond == "":
		tours["c"] = [bloc]
	else:
		var si := BlockDefs.make("if", {"cond": {"t": "not", "a": {"t": cond}}})
		si["c"] = [bloc]
		tours["c"] = [si]
	w.chars["p"]["programmes"] = {"principal": BlockDefs.sanitize([BlockDefs.make_stack([BlockDefs.make("start")] + avant + [tours], 0, 0)])}
	w.vm.load_program("p")


## Le chef avance pendant 12 s : de combien suis-je en retard sur lui à la fin ?
func retard(cond: String) -> float:
	var e := w.pc("p")
	var q := w.pc("q")
	var ici := depart
	e.pos = ici
	q.pos = ici + Vector2(40, 0)
	w._regrid(e)
	w._regrid(q)
	boucle(cond, BlockDefs.make("g_follow_leader"))
	w.command("q", {"k": "move", "x": ici.x + 3000.0, "y": ici.y})
	run(12.0)
	return e.pos.distance_to(q.pos)


var depart := Vector2.ZERO


func _init() -> void:
	await process_frame
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("q", "b", "Chef", "#00ff00", {}))
	w.join(RpgWorld.new_character("p", "a", "Suiveur", "#ff0000", {}))
	w.command("q", {"k": "party_invite", "t": w.pc("p").id})
	w.command("p", {"k": "party_accept"})
	var e := w.pc("p")
	depart = e.pos
	check(not val("g_following") and not val("g_attacking") and not val("g_attacked"), "au repos : trois fois non")
	w.command("p", {"k": "follow", "t": w.pc("q").id})
	check(val("g_following") and not val("g_attacking"), "je suis quelqu'un : oui")
	w.command("p", {"k": "stop"})
	check(not val("g_following"), "arrêté : non")
	var sans := retard("")
	var avec := retard("g_following")
	check(val("g_following") and avec < 120.0, "avec la condition, je reste derrière le chef (%d px ; sans elle : %d px)" % [avec, sans])
	w.vm.set_running("p", false)
	w.command("p", {"k": "stop"})

	var m: RpgWorld.Ent = null
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "mob" and not o.dead and o.type == "gloubi" and not w.in_town(o.pos):
			m = o
			break
	e.pos = m.pos + Vector2(200, 0)
	w._regrid(e)
	m.hp_max = 1e6
	m.hp = 1e6
	boucle("g_attacking", BlockDefs.make("g_attack_go"), [BlockDefs.make("g_target_near")])
	run(1.0)
	check(val("g_attacking") and not val("g_following"), "je vais vers ma cible : j'attaque")
	run(12.0)
	check(m.hp < 1e6 or w.pc("p").fight_t > 0.0, "et je la frappe vraiment")
	w.vm.set_running("p", false)
	w.command("p", {"k": "stop"})
	w.time += 10.0
	check(not val("g_attacking") and not val("g_attacked"), "fini : ni attaquer ni attaqué")
	e.hp = e.hp_max
	w._hit(m, e, 1.0, 0.0)
	check(val("g_attacked") and not val("g_attacking"), "un coup reçu : je suis attaqué")
	w.time += 4.0
	check(not val("g_attacked"), "plus rien depuis 3 secondes : non")
	print("RATES : %d" % fails if fails > 0 else "TOUT EST BON")
	quit(1 if fails > 0 else 0)
