class_name Mailer
extends Node
## Envoi de mails par un relais SMTP local (sans authentification), un mail a la fois.
## Reglages (variables d'environnement) : SMTP_HOST, SMTP_PORT, MAIL_FROM,
## SMTP_USER et SMTP_PASSWORD (si le relais demande une identification, AUTH PLAIN).

var host := "127.0.0.1"
var port := 2525
var from := "contact@efs91.fr"
var user := ""
var password := ""
var capture := false          # tests : on garde les mails au lieu de les envoyer
var sent: Array = []          # (capture) [{to, subject, html, nom}]
var _queue: Array = []
var _busy := false


func _ready() -> void:
	host = OS.get_environment("SMTP_HOST") if OS.get_environment("SMTP_HOST") != "" else host
	if OS.get_environment("SMTP_PORT") != "":
		port = int(OS.get_environment("SMTP_PORT"))
	from = OS.get_environment("MAIL_FROM") if OS.get_environment("MAIL_FROM") != "" else from
	user = OS.get_environment("SMTP_USER")
	password = OS.get_environment("SMTP_PASSWORD")


## nom : l'expéditeur affiché (le jeu utilisé).
func send(to: String, subject: String, html: String, nom := "Robot Combat") -> void:
	if capture:
		sent.append({"to": to, "subject": subject, "html": html, "nom": nom})
		return
	_queue.append([to, subject, html, nom])
	if not _busy:
		_run()


func _run() -> void:
	_busy = true
	while not _queue.is_empty():
		var m: Array = _queue.pop_front()
		var err: String = await _deliver(m[0], m[1], m[2], m[3])
		if err != "":
			printerr("Mail vers %s : %s" % [m[0], err])
		else:
			print("Mail envoye a ", m[0])
	_busy = false


func _deliver(to: String, subject: String, html: String, nom := "Robot Combat") -> String:
	var tcp := StreamPeerTCP.new()
	if tcp.connect_to_host(host, port) != OK:
		return "connexion impossible a %s:%d" % [host, port]
	var t0 := Time.get_ticks_msec()
	while tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
		tcp.poll()
	if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return "connexion impossible a %s:%d" % [host, port]
	var buf := [""]
	var steps := [
		["", "220"],
		["EHLO robot-combat\r\n", "250"],
	]
	if user != "":
		var plain := PackedByteArray([0]) + user.to_utf8_buffer() + PackedByteArray([0]) + password.to_utf8_buffer()
		steps.append(["AUTH PLAIN %s\r\n" % Marshalls.raw_to_base64(plain), "235"])
	steps.append_array([
		["MAIL FROM:<%s>\r\n" % from, "250"],
		["RCPT TO:<%s>\r\n" % to, "250"],
		["DATA\r\n", "354"],
		[_message(to, subject, html, nom), "250"],
		["QUIT\r\n", "221"],
	])
	for s in steps:
		if s[0] != "":
			tcp.put_data(s[0].to_utf8_buffer())
		var reply: String = await _reply(tcp, buf)
		if not reply.begins_with(s[1]):
			tcp.disconnect_from_host()
			return "reponse inattendue : " + reply.strip_edges()
	tcp.disconnect_from_host()
	return ""


## Lit une reponse SMTP complete (lignes "250-..." puis "250 ...").
func _reply(tcp: StreamPeerTCP, buf: Array) -> String:
	var t0 := Time.get_ticks_msec()
	var out := ""
	while Time.get_ticks_msec() - t0 < 10000:
		tcp.poll()
		var n := tcp.get_available_bytes()
		if n > 0:
			buf[0] += tcp.get_utf8_string(n)
		while buf[0].contains("\n"):
			var i: int = buf[0].find("\n")
			var line: String = buf[0].substr(0, i).strip_edges()
			buf[0] = buf[0].substr(i + 1)
			out += line + "\n"
			if line.length() < 4 or line[3] != "-":
				return line
		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return "connexion fermee"
		await get_tree().process_frame
	return "delai depasse"


func _message(to: String, subject: String, html: String, nom := "Robot Combat") -> String:
	var subj := "=?UTF-8?B?" + Marshalls.utf8_to_base64(subject) + "?="
	var body := html.replace("\r\n", "\n").replace("\n", "\r\n").replace("\r\n.", "\r\n..")
	return ("From: %s <%s>\r\nTo: <%s>\r\nSubject: %s\r\nMIME-Version: 1.0\r\n" % [nom, from, to, subj]
		+ "Content-Type: text/html; charset=utf-8\r\nContent-Transfer-Encoding: 8bit\r\n\r\n"
		+ body + "\r\n.\r\n")
