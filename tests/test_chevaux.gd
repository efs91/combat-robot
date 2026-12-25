extends SceneTree
## Chevaux à usage unique : godot --headless --path . -s res://tests/test_chevaux.gd

var fails := 0
var w: RpgWorld


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func cmd(k: String, p := {}) -> String:
	p["k"] = k
	return w.command("p", p)


func _init() -> void:
	await process_frame
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("p", "a", "P", "#ff0000", {}))
	var e := w.pc("p")
	var c: Dictionary = w.chars["p"]
	c["niveau"] = 30
	c["or"] = 100000
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "npc" and RpgData.npc(o.type).get("transports", false):
			e.pos = o.pos + Vector2(30, 0)
			w._regrid(e)
			break
	print("acheter")
	check(cmd("horse_buy", {"h": "cheval_1"}) == "" and cmd("horse_buy", {"h": "cheval_1"}) == "" and w.count_item("p", "cheval_1") == 2 and int(c["or"]) == 98000, "deux fois le même cheval")
	check(cmd("horse_buy", {"h": "cheval_1", "n": 10}) == "" and w.count_item("p", "cheval_1") == 12 and int(c["or"]) == 88000, "dix d'un coup, 10 000 or")
	check(cmd("horse_buy", {"h": "cheval_2", "n": 10}) == "" and int(c["or"]) == 8000 and cmd("horse_buy", {"h": "cheval_2", "n": 2}) != "" and int(c["or"]) == 8000 and w.count_item("p", "cheval_2") == 10, "pas assez d'or pour deux : rien d'acheté, rien de payé")
	print("monter et descendre")
	check(cmd("use", {"i": w.find_item("p", "cheval_1")}) == "" and e.horse == 1 and w.count_item("p", "cheval_1") == 11, "en selle : un cheval quitte le sac")
	var v: Dictionary = w.view("p")["c"]["cheval"]
	check(v["monte"] and v["id"] == "cheval_1" and float(v["vie"]) == float(v["vie_max"]), "sa vie est pleine")
	check(cmd("use", {"i": w.find_item("p", "cheval_1")}) != "" and cmd("use", {"i": w.find_item("p", "cheval_2")}) != "" and e.horse == 1 and w.count_item("p", "cheval_1") == 11 and w.count_item("p", "cheval_2") == 10, "déjà en selle : les autres restent dans le sac")
	check(cmd("horse_ride", {"on": false}) == "" and e.horse == 0 and w.count_item("p", "cheval_1") == 11, "descendre : seul celui-là s'en va")
	check(cmd("horse_ride", {"on": true}) == "" and e.horse == 1 and w.count_item("p", "cheval_1") == 10, "le bouton reprend le même, pour le retour")
	print("blessé, parti, revenu")
	w._horse_hurt(e, 10.0)
	var vie := w.horse_hp(e)
	check(vie < w.horse_hp_max(e, 1), "le cheval prend le coup")
	var garde: Dictionary = JSON.parse_string(JSON.stringify(c))
	w.leave("p")
	w.join(garde)
	e = w.pc("p")
	c = w.chars["p"]
	check(e.horse == 1 and absf(w.horse_hp(e) - vie) < 0.2 and w.count_item("p", "cheval_1") == 10, "déconnecté en selle : on le retrouve, avec sa vie")
	w._horse_hurt(e, 1000000.0)
	check(e.horse == 0 and w.count_item("p", "cheval_1") == 10 and not c.has("a_cheval"), "tué : celui-là est perdu, pas les autres")
	c["inv"] = c["inv"].map(func(_x: Variant) -> Variant: return null)
	check(cmd("horse_ride", {"on": true}) != "" and w.view("p")["c"]["cheval"].is_empty(), "plus de cheval : pas de bouton")
	print("RATES : %d" % fails if fails > 0 else "TOUT EST BON")
	quit(1 if fails > 0 else 0)
