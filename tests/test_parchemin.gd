extends SceneTree
## Parchemin de retour : godot --headless --path . -s res://tests/test_parchemin.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


## Laisse passer du temps, sans bouger ni prendre de coups.
func passer(w: RpgWorld, e: RpgWorld.Ent, ou: Vector2, secondes: float) -> void:
	var avant = w.attacked_at.get("p", -1000.0)
	for i in int(secondes / RpgWorld.DT):
		e.hp = e.hp_max
		w.step()
		w.attacked_at["p"] = avant
		if e.retour > 0.0 or w.town_at(e.pos) == "":
			e.pos = ou


func _init() -> void:
	await process_frame
	var w := RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("p", "a", "P", "#ff0000", {}))
	var e: RpgWorld.Ent = w.pc("p")
	var inv: Array = w.chars["p"]["inv"]
	inv[0] = {"id": "parchemin_retour", "q": 3}
	inv[1] = {"id": "parchemin_resurrection", "q": 1}
	var home := str(w.chars["p"].get("ville_retour", "ville_1"))
	var far := Vector2.INF
	for m: RpgWorld.Ent in w.ents.values():
		if m.kind == "mob" and w.town_at(m.pos) == "":
			far = m.pos
			break
	var use := {"k": "use", "i": 0}
	# a cheval : refuse, rien n'est depense
	e.pos = far
	e.horse = 1
	check(Langue.lire(w.command("p", use)).contains("cheval") and int(inv[0]["q"]) == 3 and e.pos == far, "a cheval : il faut descendre, rien de depense")
	e.horse = 0
	# avec des marchandises : refuse
	w.chars["p"]["transport"] = {"cargo": {"essai": 1}}
	check(w.cargo_count("p") > 0, "(il a bien des marchandises)")
	check(w.command("p", use).contains("marchandises") and int(inv[0]["q"]) == 3 and e.pos == far, "avec des marchandises : refuse")
	w.chars["p"]["transport"] = null
	# attaque il y a moins de 30 secondes : refuse
	var mob: RpgWorld.Ent = null
	for m: RpgWorld.Ent in w.ents.values():
		if m.kind == "mob":
			mob = m
			break
	w._hit(mob, e, 1.0, 0.0)
	check(Langue.lire(w.command("p", use)).contains("encore 30 s") and e.retour == 0.0, "je viens d'etre attaque : refuse")
	passer(w, e, far, 29.0)
	check(w.command("p", use) != "", "29 secondes apres : toujours refuse")
	passer(w, e, far, 1.5)
	# a pied : 10 secondes, puis en ville, un parchemin de moins
	check(w.command("p", use) == "" and e.pos == far and int(inv[0]["q"]) == 3, "30 secondes apres : lance, pas encore depense")
	passer(w, e, far, 5.0)
	w._hit(mob, e, 1.0, 0.0)
	check(e.retour > 0.0 and float(w.view("p")["c"]["retour"]) > 4.0, "un coup pendant l'attente ne l'arrete pas")
	check(w.command("p", {"k": "retour_stop"}) == "" and e.retour == 0.0 and int(inv[0]["q"]) == 3, "annule : je le garde")
	passer(w, e, far, 31.0)
	w.command("p", use)
	check(w.command("p", use) == "" and e.retour == 0.0 and int(inv[0]["q"]) == 3, "l'utiliser encore l'annule aussi")
	w.command("p", use)
	passer(w, e, far, 9.5)
	check(e.retour > 0.0 and e.pos == far, "9 secondes : pas encore parti")
	for k in 10:
		w.step()
	check(w.town_at(e.pos) == home and int(inv[0]["q"]) == 2, "ramene en ville, un parchemin de moins")
	# un programme attend d'etre arrive avant de continuer
	e.pos = far
	w.chars["p"]["programmes"] = {"principal": [BlockDefs.make_stack([BlockDefs.make("start"), BlockDefs.make("g_use", {"ob": "parchemin_retour"}), BlockDefs.make("say", {"s": "arrive"})], 0, 0)]}
	w.vm.load_program("p")
	w.vm.set_running("p", true)
	passer(w, e, far, 5.0)
	check(e.retour > 0.0 and e.say != "arrive", "programme : il attend le depart")
	for k in int(6.0 / RpgWorld.DT):
		w.step()
	check(w.town_at(e.pos) == home and e.say == "arrive" and int(inv[0]["q"]) == 1, "programme : il continue une fois en ville")
	# celui de resurrection ne ramene pas en ville
	e.pos = far
	check(w.command("p", {"k": "use", "i": 1}).contains("ressusciter") and e.pos == far, "le parchemin de resurrection garde son message")
	print("TESTS PARCHEMIN: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)
