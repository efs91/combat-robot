extends Node
## Test des comptes et des classes (tout en local, mails captures + faux serveur SMTP).
##   godot --headless --path . res://tests/test_accounts.tscn

var failures := 0
var net: Node


func check(cond: bool, msg: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func last_code() -> String:
	var html: String = net.mailer.sent.back()["html"]
	var r := RegEx.create_from_string("\\b(\\d{6})\\b")
	var m := r.search(html)
	return m.get_string(1) if m else ""


func _ready() -> void:
	net = get_node("/root/Net")
	var dir := OS.get_cache_dir().path_join("robot_combat_test_%d" % Time.get_ticks_msec())
	net.host("prof", false, false)
	net.enable_accounts(dir)
	net.mailer.capture = true
	var steps: Array = []
	net.auth_step.connect(func(st: String, msg: String) -> void: steps.append([st, msg]))

	print("Inscription admin")
	net.a_register("Prof", "prof", "prof@ecole.fr", "secret1", "mauvais")
	check(steps.back()[0] == "error", "mauvais code admin refuse")
	net.a_register("Prof", "prof", "prof@ecole.fr", "secret1", "prof")
	check(steps.back()[0] == "confirm" and net.mailer.sent.size() == 1, "code envoye par mail")
	net.a_confirm("prof@ecole.fr", "000000" if last_code() != "000000" else "111111")
	check(steps.back()[0] == "error", "mauvais code refuse")
	net.a_confirm("prof@ecole.fr", last_code())
	check(net.account.get("admin", false), "admin connecte")
	check(net.saved_token() != "", "session gardee")
	net.a_class_create("CM2 mardi")
	var cl: Array = net.account["classes"]
	check(cl.size() == 1 and cl[0]["mine"], "classe creee")
	var code: String = cl[0]["code"]

	print("Inscription eleve")
	net.a_register("Léa", "prof", "lea@ecole.fr", "abcdef", "")
	check(steps.back()[0] == "error", "identifiant deja pris refuse")
	net.a_register("Léa", "Lea.M", "Lea@Ecole.fr ", "abcdef", "")
	net.a_login("lea@ecole.fr", "abcdef")
	check(steps.back()[0] == "confirm", "connexion avant confirmation : redemande le code")
	net.a_confirm("lea@ecole.fr", last_code())
	check(net.account.get("name", "") == "Léa" and not net.account["admin"], "eleve connectee")
	net.a_join_class("ZZZZZZ")
	check(steps.back()[0] == "error", "code de classe inconnu refuse")
	net.a_join_class(code.to_lower())
	check(net.account["classes"].size() == 1, "classe rejointe")
	net.a_enter_class(code, [])
	await frames(20)
	check(net.role == "student", "entree en eleve")
	var prog := [BlockDefs.make("move", {"n": "30"})]
	net.c_program(prog)
	var lea: Dictionary = net.accounts.user_by_email("lea@ecole.fr")
	check(lea["program"].size() == 1, "programme garde dans le compte")
	net.request_test("course_1")
	var depart := Time.get_ticks_msec()
	while net.active_sim_for(lea["id"]) < 0 and Time.get_ticks_msec() - depart < 3000:   # il part au pas de simulation suivant
		await frames(1)
	check(net.active_sim_for(lea["id"]) >= 0, "test lance dans la classe")
	net.exit_class()
	await frames(5)

	print("Maitre")
	net.a_login("prof@ecole.fr", "faux")
	check(steps.back()[0] == "error", "mauvais mot de passe refuse")
	net.a_login("PROF", "secret1")
	check(net.account["classes"][0]["members"].size() == 1, "le maitre voit l'eleve inscrite")
	net.a_enter_class(code, [])
	await frames(20)
	check(net.role == "master" and net.lobby["students"].has(lea["id"]), "maitre dans la classe, voit Lea")
	net.a_invite(code, "lea@ecole.fr", "message")
	check(lea["messages"].size() == 1, "invitation par message")
	var n: int = net.mailer.sent.size()
	net.a_invite(code, "nouveau@ecole.fr", "message")
	check(steps.back()[0] == "error", "message a un email sans compte refuse")
	net.a_invite(code, "nouveau@ecole.fr", "mail")
	check(net.mailer.sent.size() == n + 1 and net.mailer.sent.back()["html"].contains(code), "invitation par mail")

	print("Compte cree par le professeur")
	net.a_create_student(code, "Tom", "tom", "1234")
	check(net.account["classes"][0]["members"].size() == 2, "compte eleve cree, deja dans le groupe")
	net.a_create_student(code, "Tom", "tom", "1234")
	check(steps.back()[0] == "error" and steps.back()[1].contains("tom2"), "identifiant pris : proposition")
	var tom: Dictionary = net.accounts.user_by_login("tom")
	net.a_member_password(code, tom["id"], "9999")
	net.a_login("tom", "9999")
	check(net.account.get("name", "") == "Tom" and net.account["email"] == "", "eleve connecte avec son identifiant")
	net.a_forgot("tom")
	check(steps.back()[0] == "error", "mot de passe oublie sans email : demander au professeur")
	net.a_set_email("tom@maison.fr")
	check(steps.back()[0] == "email", "code envoye au nouvel email")
	net.a_confirm_email(last_code())
	check(net.account["email"] == "tom@maison.fr", "email ajoute")
	net.a_set_password("9999", "tomtom")
	net.a_login("tom@maison.fr", "tomtom")
	check(net.account.get("name", "") == "Tom", "connexion par email + nouveau mot de passe")

	print("Mot de passe oublie")
	net.a_forgot("lea@ecole.fr")
	net.a_reset("lea@ecole.fr", last_code(), "nouveau1")
	check(net.account.get("name", "") == "Léa", "nouveau mot de passe")
	var t: String = net.saved_token()
	net.a_token(t)
	check(net.account.get("name", "") == "Léa", "reconnexion par session")

	print("Mails dans la langue et au nom du jeu du joueur")
	net.a_forgot("lea@ecole.fr")
	var ml: Dictionary = net.mailer.sent.back()
	check(ml["nom"] == "Robot Combat" and ml["subject"] == "Nouveau mot de passe Robot Combat : " + last_code()
		and ml["html"].contains("Bonjour Léa !") and ml["html"].contains(net.site_url), "sans langue dite : français, Robot Combat")
	net.a_langue("en", "rero")
	for quoi in ["reset", "confirm"]:
		lea["code_sent"] = 0
		net._send_code(1, lea, quoi)
		ml = net.mailer.sent.back()
		check(ml["nom"] == "Rare Earth Road Online" and ml["subject"].contains("Rare Earth Road Online") and ml["html"].contains("Hello Léa!")
			and not (ml["subject"] + ml["html"]).contains("Robot") and last_code().length() == 6, "anglais, Rare Earth Road Online : " + quoi)
	check(lea.get("langue", "") == "en", "langue gardée dans le compte")
	net.a_langue("xx", "rero")
	net.a_langue("en", "autre")
	check(net._langue_de(1) == ["en", "rero"], "langue ou jeu inconnus refusés")
	net.a_langue("fr", "rc")
	lea["langue"] = "en"
	net.a_login("prof", "secret1")
	net.a_invite(code, "lea@ecole.fr", "mail")
	check(net.mailer.sent.back()["html"].contains("invites you") and net.mailer.sent.back()["html"].contains(">" + code + "<"), "invitation dans la langue de l'invitée")
	net.a_invite(code, "autre@ecole.fr", "mail")
	check(net.mailer.sent.back()["html"].contains("t'invite dans son groupe !"), "invitation d'un inconnu : langue de celui qui invite")
	lea["name"] = "<b>⟦mail.groupe⟧"
	lea["code_sent"] = 0
	net._send_code(1, lea, "reset")
	check(net.mailer.sent.back()["html"].contains("Bonjour &lt;b&gt;mail.groupe !"), "nom écrit par un joueur : ni balise ni code")
	lea["name"] = "Léa"
	net.a_token(t)

	print("Sauvegarde")
	net.accounts.save()
	var a2 := Accounts.new()
	a2.load_file(net.accounts.path)
	check(a2.users.size() == 3 and a2.classes.has(code) and a2.user_by_email("lea@ecole.fr")["classes"].has(code), "fichier relu")

	print("Ticket du serveur général")
	var billet := func(plus: Dictionary) -> String:
		var d := {"serveur": "ancien", "compte": "u100001", "nom": "Zoé", "identifiant": "prof", "admin": false, "langue": "fr", "jeu": "rero",
			"fin": int(Time.get_unix_time_from_system()) + 60, "numero": Accounts._random_hex(12)}
		d.merge(plus, true)
		var corps := "T1." + Marshalls.utf8_to_base64(JSON.stringify(d))
		return corps + "." + Crypto.new().hmac_digest(HashingContext.HASH_SHA256, "k".repeat(64).to_utf8_buffer(), corps.to_utf8_buffer()).hex_encode()
	var bon: String = billet.call({})
	net.a_token(bon)
	check(steps.back()[0] == "logged_out", "sans clé, aucun ticket n'est accepté")
	OS.set_environment("TICKET_CLE", "k".repeat(64))
	OS.set_environment("TICKET_SERVEUR", "ancien")
	var garde: String = net.saved_token()
	net.a_token(bon)
	check(net.account["id"] == "u100001" and net.account["name"] == "Zoé" and net.account["login"] == "prof2", "nouveau joueur, identifiant déjà pris ici")
	check(net.saved_token() == garde, "sa connexion gardée ne change pas")
	for faux: String in [bon, billet.call({"serveur": "jeu1"}), billet.call({"fin": 5}), billet.call({}).replace("T1.", "T1.a"), billet.call({}) + "0", "T1..", "T1.x." + "0".repeat(64)]:
		steps.append(["", ""])
		net.a_token(faux)
		check(steps.back()[0] == "logged_out", "ticket refusé")
	var combien: int = net.accounts.users.size()
	net.a_token(billet.call({"nom": "Zoé B"}))
	check(net.account["name"] == "Zoé B" and net.accounts.users.size() == combien, "il revient avec un nouveau nom")
	net.a_token(billet.call({"compte": lea["id"], "nom": "Léa", "identifiant": lea["login"]}))
	check(net.account["login"] == lea["login"] and net.account["classes"].size() == lea["classes"].size(), "un compte déjà connu garde tout")
	check(net.account["email"] == lea["email"] and lea["email"] != "", "sans e-mail dans le ticket, le sien reste")
	net.a_token(billet.call({"compte": lea["id"], "nom": "Léa", "identifiant": lea["login"], "email": "lea2@ecole.fr"}))
	check(lea["email"] == "lea2@ecole.fr" and net.accounts.user_by_email("lea2@ecole.fr")["id"] == lea["id"], "son nouvel e-mail arrive ici aussi")
	net.a_token(billet.call({"compte": lea["id"], "nom": "Autre", "identifiant": "autre"}))
	check(steps.back()[0] == "logged_out" and lea["name"] == "Léa", "même numéro, autre personne : refusé")

	print("Un seul compte : le serveur général les garde tous")
	combien = net.accounts.users.size()
	net.a_register("Tom", "tom", "tom@ecole.fr", "abcdef", "")
	check(net.accounts.users.size() == combien, "plus d'inscription ici")
	steps.append(["", ""])
	net.a_login("lea2@ecole.fr", "abcdef")
	check(steps.back()[0] == "", "ni de connexion par mot de passe")
	var prof: Dictionary = net.accounts.user_by_email("prof@ecole.fr")
	net.a_token(billet.call({"compte": "u100002", "nom": "Eve", "identifiant": "eve"}))
	net.a_register("", "", "", "", "mauvais")
	check(steps.back()[0] == "error" and not net.account["admin"], "mauvais code professeur")
	net.a_register("", "", "", "", "prof")
	check(net.account["id"] == "u100002" and net.account["admin"], "le bon code fait un professeur")
	net.a_member_password(code, "", "")
	check(steps.back()[0] != "permis", "pas son groupe : aucun permis")
	net.a_token(billet.call({"compte": prof["id"], "nom": "Prof", "identifiant": "prof"}))
	net.a_member_password(code, "", "")
	check(steps.back()[0] == "permis" and str(steps.back()[1]).begins_with("P1."), "le professeur peut créer un élève")
	print("PERMIS ", steps.back()[1])
	net.a_create_student(code, billet.call({"compte": "u100003", "nom": "Max", "identifiant": "max"}), "", "")
	check(net.accounts.users["u100003"]["classes"] == [code] and steps.back()[0] == "info", "l'élève créé là-bas est dans le groupe")
	net.a_create_student(code, "Max", "max2", "abcdef")
	check(steps.back()[0] == "error" and net.accounts.user_by_login("max2").is_empty(), "sans ticket, pas d'élève")
	net.a_member_password(code, "u100003", "")
	check(steps.back()[0] == "permis", "nouveau mot de passe pour son élève")
	steps.append(["", ""])
	net.a_member_password(code, "u100002", "")
	check(steps.back()[0] == "", "pas pour les autres")

	print("SMTP (faux serveur local)")
	await _test_smtp()

	print("TESTS COMPTES: " + ("OK" if failures == 0 else "%d ECHEC(S)" % failures))
	get_tree().quit(1 if failures > 0 else 0)


func _test_smtp() -> void:
	var srv := TCPServer.new()
	srv.listen(2599, "127.0.0.1")
	var m := Mailer.new()
	add_child(m)
	m.host = "127.0.0.1"
	m.port = 2599
	m.user = "robot"
	m.password = "secret"
	m.send("eleve@ecole.fr", "Ton code : 123456 é", "<p>Bonjour Léa</p>")
	var conn: StreamPeerTCP = null
	var t0 := Time.get_ticks_msec()
	while conn == null and Time.get_ticks_msec() - t0 < 3000:
		if srv.is_connection_available():
			conn = srv.take_connection()
		await get_tree().process_frame
	check(conn != null, "le mailer se connecte")
	if conn == null:
		return
	conn.put_data("220 test\r\n".to_utf8_buffer())
	var got := ""
	var in_data := false
	var done := false
	t0 = Time.get_ticks_msec()
	while not done and Time.get_ticks_msec() - t0 < 5000:
		conn.poll()
		var n := conn.get_available_bytes()
		if n > 0:
			got += conn.get_utf8_string(n)
			while got.contains("\r\n") and not done:
				if in_data:
					var e := got.find("\r\n.\r\n")
					if e < 0:
						break
					var body := got.substr(0, e)
					check(body.contains("Bonjour Léa") and body.contains("=?UTF-8?B?"), "contenu du mail")
					got = got.substr(e + 5)
					in_data = false
					conn.put_data("250 ok\r\n".to_utf8_buffer())
					continue
				var i := got.find("\r\n")
				var line := got.substr(0, i)
				got = got.substr(i + 2)
				if line.begins_with("EHLO"):
					conn.put_data("250-test\r\n250 OK\r\n".to_utf8_buffer())
				elif line.begins_with("AUTH PLAIN "):
					var raw := Marshalls.base64_to_raw(line.substr(11))
					check(raw.get_string_from_utf8() == "" and raw.size() == 13 and raw.slice(1, 6).get_string_from_utf8() == "robot", "identification AUTH PLAIN")
					conn.put_data("235 ok\r\n".to_utf8_buffer())
				elif line.begins_with("MAIL") or line.begins_with("RCPT"):
					conn.put_data("250 ok\r\n".to_utf8_buffer())
				elif line == "DATA":
					conn.put_data("354 go\r\n".to_utf8_buffer())
					in_data = true
				elif line == "QUIT":
					conn.put_data("221 bye\r\n".to_utf8_buffer())
					done = true
		await get_tree().process_frame
	check(done, "dialogue SMTP complet")
	srv.stop()
