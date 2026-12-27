extends Node
## Monde du Jeu de role sur le serveur (serveur + eleve dans le meme programme) :
##   godot --headless --path . res://tests/test_rpg_net.tscn

var failures := 0


func check(cond: bool, msg: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var net: Node = get_node("/root/Net")
	net._data_dir = "user://test_rpg_net_%d" % Time.get_ticks_msec()
	check(net.host("prof", true, false, "127.0.0.1") == OK, "serveur")
	await frames(3)
	var me: int = net.multiplayer.get_unique_id()
	net._use_room("")
	net._peers[me] = {"role": "student", "key": "lea", "room": "", "acc": ""}
	var got := []
	net.rpg_chars.connect(func(l: Array) -> void: got.append(l))
	net.rpg_list("classe")
	await frames(2)
	check(got.size() == 1 and (got[0] as Array).is_empty(), "liste vide au depart")
	var refus := []
	net.error_msg.connect(func(m: String) -> void: refus.append(m))
	net.rpg_create("classe", "C0nn4rd", "#81c784")
	await frames(2)
	check(got.size() == 1 and refus == [net.Noms.REFUS["fr"]], "nom grossier : refusé avec un message")
	net.rpg_create("classe", "Lea", "#81c784")
	await frames(2)
	check(got.size() == 2 and (got[1] as Array).size() == 1, "Gloupon cree sur le serveur")
	var cid := str(got[1][0]["id"])
	net.rpg_join("classe", cid)
	await frames(2)
	check(not (net.rpg["info"] as Dictionary).is_empty(), "entree dans le monde de la classe")
	check(absf(float(net.rpg["info"].get("horloge", 0.0)) - Time.get_unix_time_from_system()) < 5.0, "le serveur donne son heure")
	check(net._rpg.has("classe_locale"), "monde de la classe ouvert")
	await wait(0.6)
	check(not (net.rpg["view"] as Dictionary).is_empty(), "vue recue")
	var v: Dictionary = net.rpg["view"]
	var my: Array = []
	for r in v["e"]:
		if int(r[0]) == int(v["me"]):
			my = r
	check(not my.is_empty(), "mon Gloupon est dans la vue")
	net.rpg_sector(3, 3)
	await frames(3)
	check((net.rpg["sectors"] as Array).size() == 1 and (net.rpg["sectors"][0][2] as PackedByteArray).size() == 32 * 32, "secteur de terrain recu")
	var start := Vector2(float(my[3]), float(my[4]))
	net.rpg_cmd({"k": "move", "x": start.x + 150.0, "y": start.y})
	net.rpg_cmd({"k": "stat", "s": "str", "n": 50})   # pas de points : refuse
	net.rpg_cmd({"k": "give_gold", "n": 9999})      # ordre inconnu : ignore
	await wait(2.5)
	var w: RpgWorld = net._rpg["classe_locale"]["w"]
	var e := w.pc(cid)
	check(e != null and e.pos.distance_to(start) > 100.0, "deplacement execute par le serveur")
	check(int(w.chars[cid]["str"]) == 10, "pas de triche sur les caracteristiques")
	check(int(w.chars[cid]["or"]) == 50, "pas de triche sur l'or")
	var pos := e.pos
	net.rpg_cmd({"k": "prog_set", "prog": [BlockDefs.make_stack([BlockDefs.make("start"), BlockDefs.make("g_stop")], 0, 0)]})
	await frames(2)
	check((w.chars[cid]["programmes"]["principal"] as Array).size() == 1, "programme enregistre sur le serveur")
	print("Deconnexion")
	net._on_peer_disconnected(me)
	check(w.pc(cid) == null and not w.vm.is_running(cid), "deconnexion : le Gloupon quitte le monde")
	var t0: float = w.time
	await wait(0.5)
	check(w.time == t0, "monde sans joueur : il attend (pas de jeu hors connexion)")
	var saved := w.store.load_char(cid)
	check(saved.get("pos", []).size() == 2 and absf(float(saved["pos"][0]) - pos.x) < 20.0, "position sauvegardee")
	print("Securite")
	net._peers[me] = {"role": "student", "key": "tom", "room": "", "acc": ""}
	var errs := []
	net.error_msg.connect(func(m: String) -> void: errs.append(m))
	net.rpg_join("classe", cid)
	await frames(2)
	check(not errs.is_empty() and w.pc(cid) == null, "Tom ne peut pas prendre le Gloupon de Lea")
	net.rpg_delete("classe", cid)
	await frames(2)
	check(not w.store.load_char(cid).is_empty(), "Tom ne peut pas le supprimer")
	print("Retour de Lea")
	net._peers[me] = {"role": "student", "key": "lea", "room": "", "acc": ""}
	net.rpg_join("classe", cid)
	await wait(0.5)
	check(w.pc(cid) != null and w.pc(cid).pos.distance_to(pos) < 20.0, "Lea revient au meme endroit")
	print("Professeur : eleves de la classe dans le monde principal")
	var mw: RpgWorld = net._rpg_world("main")
	var bob := RpgWorld.new_character(mw.store.new_id(), "eleve_bob", "Bob", "#ffffff", {})
	mw.store.add_char(bob)
	mw.join(bob)
	var ana := RpgWorld.new_character(mw.store.new_id(), "eleve_ana", "Ana", "#ffffff", {})
	mw.store.add_char(ana)
	mw.join(ana)
	net._peers[777] = {"role": "student", "key": "bob", "room": "ABC", "acc": ""}
	net._peers[778] = {"role": "student", "key": "ana", "room": "XYZ", "acc": ""}
	net._peers[888] = {"role": "master", "key": "", "room": "ABC", "acc": ""}
	net._rpg_peers[777] = {"wid": "main", "cid": str(bob["id"]), "since": 0}
	net._rpg_peers[778] = {"wid": "main", "cid": str(ana["id"]), "since": 0}
	var rows: Array = net._rpg_master_rows(888)
	var names := rows.map(func(r) -> String: return "%s/%s" % [r["nom"], r["monde"]])
	check(names.has("Bob/main"), "le prof voit Bob dans le monde principal (%s)" % str(names))
	check(not names.has("Ana/main"), "mais pas Ana, d'une autre classe")
	print("Professeur : regarder l'ecran RPG de Bob (monde principal)")
	var me_old: Dictionary = net._peers[me]
	net._peers[me] = {"role": "master", "key": "", "room": "ABC", "acc": ""}
	net.rpg_watch_start("ana")
	await wait(0.5)
	check((net.rpg_watch["info"] as Dictionary).is_empty(), "pas l'ecran d'Ana (autre classe)")
	net.rpg_watch_start("bob")
	await wait(0.6)
	check(str(net.rpg_watch["info"].get("cid", "")) == str(bob["id"]), "le prof recoit l'ecran de Bob")
	check(not (net.rpg_watch["view"] as Dictionary).is_empty(), "vue de Bob recue")
	net.rpg_wsector(3, 3)
	await frames(3)
	check((net.rpg_watch["sectors"] as Array).size() == 1, "terrain de Bob recu")
	var rs := RpgScreen.new()
	rs.watch = true
	add_child(rs)
	await wait(0.4)
	check(rs.game_root != null and rs.cid == str(bob["id"]), "ecran miroir RPG construit")
	rs.apply_mirror_state({"scr": "rpg", "win": ["char", "map"]})
	check(rs.win_char.visible and rs.win_map.visible, "fenetres ouvertes de l'eleve affichees")
	rs.queue_free()
	await frames(2)
	check(net.rpg_watch.is_empty() and not net._rpg_watchers.has(me), "fin du miroir")
	net._peers[me] = me_old
	net._rpg_peers.erase(777)
	net._rpg_peers.erase(778)
	net._peers.erase(777)
	net._peers.erase(778)
	net._peers.erase(888)
	print("Compte sans classe : monde principal")
	var old_acc = net.accounts
	net.accounts = Accounts.new()
	net._peers[me] = {"role": "account", "key": "", "room": "", "acc": "u42"}
	var lists := []
	net.rpg_chars.connect(func(l: Array) -> void: lists.append(l))
	net.rpg_create("classe", "Libre", "#81c784")
	await frames(3)
	var found := false
	for c in mw.store.chars_of("compte_u42"):
		found = found or str(c["nom"]) == "Libre"
	check(found, "Gloupon cree dans le monde principal")
	check(not bool(net.rpg.get("has_main", true)), "pas de choix de monde pour un compte sans classe")
	net.accounts = old_acc
	print("TESTS RPG RESEAU: " + ("OK" if failures == 0 else "%d ECHEC(S)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
