extends Node
## Guildes, serveur et fenêtre (sans affichage) : godot --headless --path . res://tests/test_guildes.tscn

const G := preload("res://scripts/rpg/rpg_guildes.gd")
const DIR := "user://test_guildes"
var fails := 0
var s: RpgScreen
var w: RpgWorld
var maitre: RpgWorld.Ent


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func cmd(cid: String, k: String, p := {}) -> String:
	p["k"] = k
	return w.command(cid, p)


func vue() -> void:
	for i in 2:
		w.step()
		s._refresh()
		s._update_windows()
		await get_tree().process_frame


func placer(cid: String, pres := true) -> RpgWorld.Ent:
	var e := w.pc(cid)
	e.pos = maitre.pos + Vector2(40 if pres else 1500, 0)
	w._regrid(e)
	return e


func boutons(txt: String) -> Array:
	return s.npc_box.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return Langue.lire(b.text).contains(txt))


func effacer(d: String) -> void:
	if DirAccess.dir_exists_absolute(d):
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d + "/" + f)


func _ready() -> void:
	await get_tree().process_frame
	effacer(DIR + "/guildes")
	s = load("res://scripts/rpg/rpg_screen.gd").new()
	s.solo_save_dir = DIR   # jamais les vraies sauvegardes
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(s)
	await get_tree().process_frame
	s.remote = false
	if s.select_root == null:
		s.select_root = Control.new()
		s.add_child(s.select_root)
	s._start(RpgWorld.new_character("p", "a", "Paul", "#ff0000", {}))
	s.set_process(false)
	w = s.world
	if w.store == null:
		w.store = RpgStore.new(DIR)
	for id in ["q", "r"]:
		w.join(RpgWorld.new_character(id, id, "Membre " + id, "#00ff00", {}))
	for id in ["p", "q", "r"]:
		w.store.save_char(w.chars[id])
	var maitres := 0
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "npc" and o.type.begins_with("guilde_"):
			maitres += 1
			if o.type == "guilde_1":
				maitre = o
	check(maitres == RpgData.section("villes").size() if not RpgData.section("villes").is_empty() else maitres >= 1, "un maître de guilde par ville (%d)" % maitres)

	print("les chiffres")
	var xp10 := 0
	for n in range(1, 10):
		xp10 += RpgData.xp_need(n)
	var pts := 10 * xp10 * G.regle("part_xp")
	check(pts >= G.besoin(1) and G.besoin(2) > G.besoin(1), "10 joueurs du niveau 1 au 10 (%d points) : la guilde a pris au moins un niveau" % pts)
	check([1, 19, 20, 40, 60, 80, 100].map(func(n: int) -> int: return G.pages(n)) == [1, 1, 2, 3, 4, 5, 5], "1 à 5 pages")

	print("créer")
	placer("p", false)
	w.chars["p"]["or"] = 20000
	check(cmd("p", "guild_create", {"nom": "Les Loups"}) != "", "loin du maître : non")
	placer("p")
	w.chars["p"]["or"] = 9999
	check(cmd("p", "guild_create", {"nom": "Les Loups"}) != "" and G.de(w, "p").is_empty(), "9 999 or : non")
	w.chars["p"]["or"] = 10500
	w.langues["p"] = "en"
	check(cmd("p", "guild_create", {"nom": "Les Connards"}) == preload("res://scripts/net/noms.gd").REFUS["en"] and G.de(w, "p").is_empty(), "nom grossier : refusé, dans la langue du joueur")
	w.langues.erase("p")
	for nom in ["", "ab", "a".repeat(21), "<b>x</b>", "{0}abc", "[b]gras"]:
		check(cmd("p", "guild_create", {"nom": nom}) != "", "nom refusé : « %s »" % nom)
	check(cmd("p", "guild_create", {"nom": "  Les  Loups "}) == "" and G.de(w, "p")["nom"] == "Les Loups" and int(w.chars["p"]["or"]) == 500, "créée, 10 000 or payés")
	w.chars["p"]["or"] = 20000
	check(cmd("p", "guild_create", {"nom": "Autre"}) != "" and int(w.chars["p"]["or"]) == 20000, "une seule guilde à la fois")
	placer("r")
	w.chars["r"]["or"] = 20000
	check(cmd("r", "guild_create", {"nom": "les loups"}) != "" and int(w.chars["r"]["or"]) == 20000, "nom déjà pris")

	print("inviter")
	var q := placer("q", false)
	check(cmd("r", "guild_ask", {"t": q.id}) != "", "sans guilde, on n'invite pas")
	check(cmd("p", "guild_ask", {"t": q.id}) == "" and w.view("q")["c"]["guilde_demande"] == ["Paul", "Les Loups"], "l'invitation arrive")
	check(cmd("q", "guild_refuse") == "" and G.de(w, "q").is_empty() and w.view("q")["c"]["guilde_demande"][0] == "", "refusée")
	check(cmd("q", "guild_accept") != "", "plus d'invitation : on n'entre pas")
	cmd("p", "guild_ask", {"t": q.id})
	check(cmd("q", "guild_accept") == "" and G.de(w, "q") == G.de(w, "p"), "acceptée")

	var ligne: Array = w.view("p")["e"].filter(func(r: Array) -> bool: return r[0] == q.id)
	check(ligne.is_empty() or ligne[0][27] == "Les Loups", "loin l'un de l'autre, rien à afficher")
	placer("q")
	var noms := {}
	for r: Array in w.view("r")["e"]:
		if r[1] == "pc":
			noms[r[11]] = r[27]
	check(noms == {"Paul": "Les Loups", q.name: "Les Loups", w.pc("r").name: ""}, "le nom de la guilde au-dessus de chaque joueur, vu par tous")
	placer("q", false)

	print("points")
	var g := G.de(w, "p")
	var avant := int(w.chars["q"]["xp"]) 
	w.gain_xp(q, 50, 0)
	check(int(w.chars["q"]["xp"]) == avant + 50 and is_equal_approx(float(g["points"]), 50.0 * float(G.regle("part_xp", 0))), "50 d'expérience : le joueur garde tout, sa part pour la guilde")
	w.chars["p"]["sp"] = 5000
	check(cmd("p", "guild_sp", {"n": 5001}) != "" and cmd("p", "guild_sp", {"n": 0}) != "" and cmd("p", "guild_sp", {"n": -5}) != "" and int(w.chars["p"]["sp"]) == 5000, "plus de SP que j'en ai, 0 ou moins : non")
	var faut := ceili((float(G.besoin(1)) - float(g["points"])) / float(G.regle("points_par_sp", 1)))
	w.chars["p"]["sp"] = faut + 7
	check(cmd("p", "guild_sp", {"n": faut}) == "" and int(w.chars["p"]["sp"]) == 7 and int(g["niveau"]) == 2, "%d SP donnés : niveau 2" % faut)
	w.chars["p"]["sp"] = 1000000000
	placer("p", false)
	check(cmd("p", "guild_sp", {"n": 10}) != "", "loin du maître : non")

	print("coffre")
	var e := placer("p")
	placer("q")
	w._add_item("p", {"id": "arc_1", "q": 1, "plus": 3, "rar": 2})
	var i := w.find_item("p", "arc_1")
	var perso := w.stock_page("p", 0).size()
	check(cmd("p", "stock_put", {"i": i, "g": true}) == "" and w.find_item("p", "arc_1") < 0 and w.stock_page("p", 0).size() == perso, "ranger dans le coffre de guilde, pas dans le mien")
	var vg: Dictionary = w.view("q")["c"]["guilde"]
	check(str(vg["stock"][0]["id"]) == "arc_1" and int(vg["stock"][0]["plus"]) == 3 and vg["coffre"] == [0, [1]], "l'autre membre le voit")
	check(not w.view("r")["c"]["guilde"].has("stock") and cmd("r", "stock_take", {"i": 0, "g": true}) != "", "un étranger ne voit rien et ne prend rien")
	check(cmd("q", "stock_take", {"i": 0, "g": true, "cle": "epee_1/5"}) != "" and w.find_item("q", "arc_1") < 0, "l'objet a changé de place : on ne prend pas celui d'à côté")
	var it: Dictionary = G.page(w, "q", 0)[0]
	check(cmd("q", "stock_take", {"i": 0, "g": true, "cle": "arc_1/%d" % int(it["uid"])}) == "" and int(w._inv("q")[w.find_item("q", "arc_1")]["plus"]) == 3 and G.page(w, "p", 0).is_empty(), "l'autre membre le prend")
	check(cmd("p", "stock_take", {"i": 0, "g": true}) != "" and w.find_item("p", "arc_1") < 0, "pas de double")
	w._add_item("p", {"id": "potion_vie_1", "q": 30, "plus": 0, "rar": 0})
	var pv := w.count_item("p", "potion_vie_1") + w.count_item("q", "potion_vie_1")
	cmd("p", "stock_put", {"i": w.find_item("p", "potion_vie_1"), "g": true})
	check(cmd("p", "stock_vers", {"a": 0, "p": 0, "vers": 1, "g": true}) == "" and G.page(w, "p", 0).size() == 1, "pas de page 2 avant le niveau 20")
	g["niveau"] = 20
	check(cmd("p", "stock_vers", {"a": 0, "p": 0, "vers": 1, "g": true}) == "" and G.page(w, "p", 1).size() == 1, "page 2 au niveau 20")
	cmd("q", "stock_take", {"i": 0, "p": 1, "g": true})
	check(w.count_item("p", "potion_vie_1") + w.count_item("q", "potion_vie_1") == pv, "le compte de potions est bon")
	placer("p", false)
	check(cmd("p", "stock_put", {"i": 0, "g": true}) != "", "loin du maître, le coffre est fermé")

	print("or du coffre")
	placer("p")
	placer("q")
	w.chars["p"]["or"] = 1000
	w.chars["q"]["or"] = 50
	check(cmd("p", "guild_or_put", {"n": 1001}) != "" and cmd("p", "guild_or_put", {"n": 0}) != "" and cmd("p", "guild_or_put", {"n": -20}) != "" and cmd("p", "guild_or_take", {"n": -20}) != "" and int(w.chars["p"]["or"]) == 1000 and int(g["or"]) == 0, "plus d'or que j'en ai, 0 ou moins : non")
	check(cmd("p", "guild_or_put", {"n": 700}) == "" and int(w.chars["p"]["or"]) == 300 and int(w.view("q")["c"]["guilde"]["or"]) == 700, "700 or déposés, l'autre membre les voit")
	check(cmd("q", "guild_or_take", {"n": 701}) != "" and cmd("q", "guild_or_take", {"n": 200}) == "" and int(w.chars["q"]["or"]) == 250 and int(g["or"]) == 500, "il en prend 200, pas plus qu'il n'y en a")
	w.chars["r"]["or"] = 100
	check(cmd("r", "guild_or_take", {"n": 1}) != "" and cmd("r", "guild_or_put", {"n": 1}) != "" and int(w.chars["r"]["or"]) == 100, "un étranger n'y touche pas")
	placer("p", false)
	check(cmd("p", "guild_or_take", {"n": 1}) != "" and int(g["or"]) == 500, "loin du maître : non")

	print("fenêtre")
	placer("p")
	s._on_event({"k": "npc", "npc": "guilde_1", "id": maitre.id})
	await vue()
	check(s.win_npc.visible and boutons("Donner").size() == 1 and boutons("Quitter").size() == 1, "ma guilde : donner des SP, quitter")
	boutons("Coffre")[0].pressed.emit()
	await vue()
	check(boutons("Page ").size() == 2 and s._coffre_ouvert(), "le coffre et ses 2 pages")
	var champ: LineEdit = s.npc_box.find_children("*", "LineEdit", true, false)[0]
	champ.text = "100"
	boutons("Déposer")[0].pressed.emit()
	await vue()
	check(int(g["or"]) == 600 and int(w.chars["p"]["or"]) == 200 and s.npc_box.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return Langue.lire(l.text).contains("600")), "déposer 100 or avec la fenêtre")
	(s.npc_box.find_children("*", "LineEdit", true, false)[0] as LineEdit).text = "50"
	boutons("Prendre")[0].pressed.emit()
	await vue()
	check(int(g["or"]) == 550 and int(w.chars["p"]["or"]) == 250, "en reprendre 50")
	boutons("Membres")[0].pressed.emit()
	await vue()
	check(s.npc_box.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return Langue.lire(l.text).contains(q.name)), "les membres")

	print("quitter")
	placer("q")
	cmd("p", "stock_put", {"i": w.find_item("p", "potion_vie_1") if w.find_item("p", "potion_vie_1") >= 0 else 0, "g": true})
	check(cmd("p", "guild_leave") == "" and G.de(w, "p").is_empty() and str(g["chef"]) == "q", "le chef part, l'autre membre prend la tête")
	check(cmd("q", "guild_ask", {"t": e.id}) != "", "parti depuis moins d'une journée : pas d'invitation")
	w.chars["p"]["guilde_quittee"] = Time.get_unix_time_from_system() - 86401
	check(cmd("q", "guild_ask", {"t": e.id}) == "" and cmd("p", "guild_accept") == "", "une journée plus tard : si")
	w.chars["p"]["guilde_quittee"] = 0
	cmd("p", "guild_leave")
	var vide := (g["coffre"] as Array).all(func(p: Array) -> bool: return p.is_empty())
	check(vide or cmd("q", "guild_leave") != "", "le dernier ne part pas sans vider le coffre")

	print("sauvegarde")
	w.save_all()
	var w2 := RpgWorld.new()
	w2.store = RpgStore.new(DIR)
	var g2 := G.de(w2, "q")
	check(not g2.is_empty() and g2["nom"] == "Les Loups" and int(g2["niveau"]) == 20 and JSON.stringify(g2["coffre"]) == JSON.stringify(JSON.parse_string(JSON.stringify(g["coffre"]))), "relue du disque, coffre compris")
	check(int(g2["or"]) == 550, "l'or du coffre aussi")
	for p: Array in g["coffre"]:
		p.clear()
	check(cmd("q", "guild_leave") != "", "il reste de l'or : le dernier ne part pas")
	check(cmd("q", "guild_or_take", {"n": 550}) == "" and int(g["or"]) == 0, "il le prend")
	check(cmd("q", "guild_leave") == "" and w.guildes.is_empty(), "coffre vide : le dernier part, la guilde disparaît")
	w.save_all()
	check(RpgStore.new(DIR).guildes().is_empty(), "et son fichier aussi")
	print("RATES : %d" % fails if fails > 0 else "TOUT EST BON")
	get_tree().quit(1 if fails > 0 else 0)
