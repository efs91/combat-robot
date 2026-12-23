extends SceneTree
## Parchemin de retour : godot --headless --path . -s res://tests/test_parchemin.gd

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
	# a pied : en ville, un parchemin de moins
	check(w.command("p", use) == "", "a pied : accepte")
	check(w.town_at(e.pos) == home and int(inv[0]["q"]) == 2, "ramene en ville, un parchemin de moins")
	# celui de resurrection ne ramene pas en ville
	e.pos = far
	check(w.command("p", {"k": "use", "i": 1}).contains("ressusciter") and e.pos == far, "le parchemin de resurrection garde son message")
	print("TESTS PARCHEMIN: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)
