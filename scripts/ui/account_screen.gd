class_name AccountScreen
extends Control
## Compte en ligne : connexion, creation de compte (code recu par mail), mot de passe oublie,
## puis liste des classes (rejoindre avec un code, messages ; admin : creer, inviter).

signal back_requested
signal guest_requested   # jouer en invite : sans compte, sans groupe
signal free_play_requested(mode: String)   # jouer librement avec son compte (sans professeur)

var address := ""
var _view := ""               # login | register | confirm | forgot | reset | classes
var _email := ""
var _box: VBoxContainer
var _status: Label
var _fields := {}
var _busy := false
var _show_me := false         # panneau "Mon compte" ouvert
var _email_pending := ""      # email en attente de confirmation
var _open_class := ""         # (professeur) groupe deplie


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var p := UiTheme.panel(UiTheme.PANEL, 24)
	p.custom_minimum_size.x = 640
	center.add_child(p)
	var v := UiTheme.vbox(10)
	p.add_child(v)
	var title := UiTheme.label("Combat Robot", 34, UiTheme.WARN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var by := UiTheme.label("By EFS91 Studio", 15, UiTheme.TEXT_DIM)
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(by)
	_box = UiTheme.vbox(10)
	v.add_child(_box)
	_status = UiTheme.label("", 15, UiTheme.TEXT_DIM)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	Net.link_ready.connect(_on_link)
	Net.auth_step.connect(_on_auth)
	Net.account_changed.connect(_on_account)
	Net.connection_failed.connect(_on_conn_failed)
	connect_server()


## (Re)connexion au serveur, puis connexion automatique si une session est gardee.
func connect_server() -> void:
	if not Net.account.is_empty() and Net.multiplayer.multiplayer_peer is WebSocketMultiplayerPeer:
		_show("classes")
		return
	_clear()
	_say("Connexion au serveur...")
	if Net.connect_link(address) != OK:
		_say("Adresse du serveur invalide.", true)


func show_message(msg: String) -> void:
	_say(msg, true)


func _on_link() -> void:
	var t := Net.saved_token()
	if t != "":
		_say("Connexion à ton compte...")
		Net.a_token.rpc_id(1, t)
	else:
		_show("login")


func _on_conn_failed(msg: String) -> void:
	if is_visible_in_tree():
		_clear()
		_say(msg + " Réessaie dans un moment.", true)
		_box.add_child(UiTheme.button("Réessayer", connect_server, UiTheme.ACCENT))
		_box.add_child(UiTheme.button("Jouer en invité (sans compte)", func() -> void: guest_requested.emit(), UiTheme.PANEL_LIGHT))
		_box.add_child(UiTheme.button("Retour", func() -> void: back_requested.emit(), UiTheme.PANEL_LIGHT))


func _on_auth(step: String, msg: String) -> void:
	_busy = false
	match step:
		"confirm":
			_email = msg
			_show("confirm")
			_say("Un code à 6 chiffres a été envoyé à %s (regarde aussi dans les spams)." % msg)
		"reset":
			_email = msg
			_show("reset")
			_say("Un code a été envoyé à %s." % msg)
		"email":
			_email_pending = msg
			_show_me = true
			_build_classes()
			_say("Un code a été envoyé à %s (regarde aussi dans les spams)." % msg)
		"logged_out":
			_show("login")
		"error":
			_say(msg, true)
		"info":
			_say(msg, false, UiTheme.GOOD)


func _on_account() -> void:
	_busy = false
	if _email_pending != "" and Net.account.get("email", "") == _email_pending:
		_email_pending = ""
	if _view != "classes":
		_show("classes")
		_say("")
	else:
		_build_classes()


# ---------------------------------------------------------------- outils

func _clear() -> void:
	for c in _box.get_children():
		c.queue_free()
	_fields.clear()


func _say(msg: String, bad: bool = false, col: Color = UiTheme.TEXT_DIM) -> void:
	_status.add_theme_color_override("font_color", UiTheme.BAD.lightened(0.3) if bad else col)
	_status.text = msg


func _field(key: String, label: String, secret: bool = false, value: String = "") -> LineEdit:
	_box.add_child(UiTheme.label(label, 14, UiTheme.TEXT_DIM))
	var le := LineEdit.new()
	le.secret = secret
	le.text = value
	le.add_theme_font_size_override("font_size", 18)
	_box.add_child(le)
	_fields[key] = le
	return le


func _val(key: String) -> String:
	return (_fields[key] as LineEdit).text.strip_edges() if _fields.has(key) else ""


func _send(method: String, args: Array) -> void:
	if _busy:
		return
	_busy = true
	_say("Un instant...")
	Net.callv("rpc_id", [1, method] + args)
	get_tree().create_timer(8.0).timeout.connect(func() -> void: _busy = false)


func _link(text: String, cb: Callable) -> Button:
	var b := UiTheme.button(text, cb)
	b.flat = true
	b.add_theme_color_override("font_color", UiTheme.ACCENT.lightened(0.3))
	_box.add_child(b)
	return b


func _title(t: String) -> void:
	var l := UiTheme.label(t, 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(l)


# ---------------------------------------------------------------- vues

func _show(view: String) -> void:
	_view = view
	_clear()
	_say("")
	match view:
		"login":
			_title("Se connecter")
			_field("ident", "Identifiant (ou email)", false, _email)
			var pw := _field("pass", "Mot de passe", true)
			pw.text_submitted.connect(func(_t: String) -> void: _do_login())
			_box.add_child(UiTheme.button("Se connecter", _do_login, UiTheme.GOOD))
			_link("Pas encore de compte ? Créer un compte", func() -> void: _show("register"))
			_link("Mot de passe oublié ?", func() -> void: _show("forgot"))
			_box.add_child(UiTheme.button("Jouer en invité (sans compte)", func() -> void: guest_requested.emit(), UiTheme.PANEL_LIGHT))
			_box.add_child(UiTheme.label("Invité : tu joues seul, sans groupe. Ton programme reste sur cet appareil.", 13, UiTheme.TEXT_DIM))
			_link("Autres façons de jouer (hors ligne, PC du professeur)", func() -> void: back_requested.emit())
		"register":
			_title("Créer un compte")
			_box.add_child(UiTheme.label("Élève : ton professeur peut aussi te créer un compte, sans email.", 14, UiTheme.TEXT_DIM))
			_field("name", "Ton prénom").max_length = 24
			_field("login", "Identifiant (pour te connecter, ex : lea.martin)").max_length = 24
			_field("email", "Ton email", false, _email if _email.contains("@") else "")
			_field("pass", "Mot de passe (6 caractères minimum)", true)
			_field("pass2", "Mot de passe (encore une fois)", true)
			var adm := _field("admin", "Code professeur (seulement pour le professeur, sinon laisse vide)", true)
			adm.placeholder_text = "vide pour un élève"
			_box.add_child(UiTheme.button("Créer mon compte", _do_register, UiTheme.GOOD))
			_link("J'ai déjà un compte", func() -> void: _show("login"))
		"confirm":
			_title("Confirme ton email")
			var c := _field("code", "Code reçu par mail")
			c.max_length = 6
			c.text_submitted.connect(func(_t: String) -> void: _do_confirm())
			_box.add_child(UiTheme.button("Valider", _do_confirm, UiTheme.GOOD))
			_link("Renvoyer le code", func() -> void: _send("a_resend", [_email, "confirm"]))
			_link("Retour", func() -> void: _show("login"))
		"forgot":
			_title("Mot de passe oublié")
			_box.add_child(UiTheme.label("Pas d'email sur ton compte ? Demande un nouveau mot de passe à ton professeur.", 14, UiTheme.TEXT_DIM))
			_field("ident", "Ton identifiant ou ton email", false, _email)
			_box.add_child(UiTheme.button("Recevoir un code par mail", func() -> void: _send("a_forgot", [_val("ident")]), UiTheme.ACCENT))
			_link("Retour", func() -> void: _show("login"))
		"reset":
			_title("Nouveau mot de passe")
			_field("code", "Code reçu par mail").max_length = 6
			_field("pass", "Nouveau mot de passe", true)
			_box.add_child(UiTheme.button("Valider", _do_reset, UiTheme.GOOD))
			_link("Renvoyer le code", func() -> void: _send("a_resend", [_email, "reset"]))
			_link("Retour", func() -> void: _show("login"))
		"classes":
			_build_classes()


func _do_login() -> void:
	_email = _val("ident")
	_send("a_login", [_email, (_fields["pass"] as LineEdit).text])


func _do_register() -> void:
	var pw: String = (_fields["pass"] as LineEdit).text
	if pw != (_fields["pass2"] as LineEdit).text:
		_say("Les deux mots de passe ne sont pas pareils.", true)
		return
	_email = _val("email")
	_send("a_register", [_val("name"), _val("login"), _email, pw, (_fields["admin"] as LineEdit).text])


func _do_reset() -> void:
	_send("a_reset", [_email, _val("code"), (_fields["pass"] as LineEdit).text])


func _do_confirm() -> void:
	_send("a_confirm", [_email, _val("code")])


# ---------------------------------------------------------------- groupes

func _section(t: String) -> void:
	_box.add_child(HSeparator.new())
	_box.add_child(UiTheme.label(t, 17, UiTheme.WARN))


func _line_edit(placeholder: String, secret: bool = false) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.secret = secret
	le.add_theme_font_size_override("font_size", 16)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return le


func _build_classes() -> void:
	_view = "classes"
	_clear()
	var acc: Dictionary = Net.account
	var admin: bool = acc.get("admin", false)
	var top := UiTheme.hbox(8)
	_box.add_child(top)
	var who := UiTheme.label("Bonjour %s !%s" % [acc.get("name", ""), "  (professeur)" if admin else ""], 20)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(who)
	top.add_child(UiTheme.button("Mon compte", _toggle_me, UiTheme.PANEL_LIGHT))
	top.add_child(UiTheme.button("Se déconnecter", _do_logout, UiTheme.PANEL_LIGHT))
	if _show_me:
		_build_me(acc)

	# jouer librement, sans professeur (le Jeu de role se joue dans le monde principal du serveur)
	_section("Jouer librement")
	var cards := ModeMenu.cards_row(func(m: String) -> void: free_play_requested.emit(m))
	for card in cards.get_children():
		# cartes compactes : image + titre (l'explication passe en info-bulle)
		(card as Control).custom_minimum_size = Vector2(140, 170)
		var labels := (card as Node).find_children("*", "Label", true, false)
		if labels.size() >= 2:
			(card as Control).tooltip_text = (labels[1] as Label).text
			(labels[1] as Label).visible = false
			(labels[0] as Label).add_theme_font_size_override("font_size", 18)
	_box.add_child(cards)
	_box.add_child(UiTheme.label("Sans professeur. Le Jeu de rôle se joue dans le monde de tous les joueurs.", 13, UiTheme.TEXT_DIM))

	# messages
	var msgs: Array = acc.get("messages", [])
	if not msgs.is_empty():
		_section("Messages")
		for i in range(msgs.size() - 1, -1, -1):
			var m: Dictionary = msgs[i]
			var row := UiTheme.hbox(6)
			var l := UiTheme.label("%s : %s" % [m.get("from", "?"), m.get("text", "")], 15)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var code: String = m.get("class", "")
			if code != "" and not _has_class(code):
				row.add_child(UiTheme.button("Rejoindre", func() -> void: _send("a_join_class", [code]), UiTheme.GOOD))
			var idx := i
			row.add_child(UiTheme.button("X", func() -> void: Net.a_msg_delete.rpc_id(1, idx), UiTheme.PANEL_LIGHT))
			_box.add_child(row)

	# mes groupes
	_section("Mes groupes")
	var cl: Array = acc.get("classes", [])
	if cl.is_empty():
		_box.add_child(UiTheme.label("Aucun groupe pour l'instant.", 15, UiTheme.TEXT_DIM))
	for c in cl:
		_box.add_child(_class_row(c))
	if not admin:
		_section("Rejoindre un groupe")
		var h := UiTheme.hbox(8)
		_box.add_child(h)
		var code_le := _line_edit("Code du groupe (ex : K7M2QX)")
		h.add_child(code_le)
		h.add_child(UiTheme.button("Rejoindre", func() -> void: _send("a_join_class", [code_le.text]), UiTheme.GOOD))
	else:
		_section("Créer un groupe")
		var h2 := UiTheme.hbox(8)
		_box.add_child(h2)
		var name_le := _line_edit("Nom du groupe (ex : CM2 du mardi)")
		h2.add_child(name_le)
		h2.add_child(UiTheme.button("Créer", func() -> void: _send("a_class_create", [name_le.text]), UiTheme.ACCENT))


## Mon compte : identifiant, email (facultatif), mot de passe.
func _build_me(acc: Dictionary) -> void:
	var p := UiTheme.panel(UiTheme.PANEL_LIGHT, 10)
	var v := UiTheme.vbox(6)
	p.add_child(v)
	_box.add_child(p)
	v.add_child(UiTheme.label("Identifiant : %s" % acc.get("login", ""), 15))
	var em: String = acc.get("email", "")
	v.add_child(UiTheme.label("Email : %s" % (em if em != "" else "aucun (facultatif : utile si tu oublies ton mot de passe)"), 15))
	var h := UiTheme.hbox(6)
	v.add_child(h)
	var em_le := _line_edit("Nouvel email")
	h.add_child(em_le)
	h.add_child(UiTheme.button("Ajouter / changer", func() -> void: _send("a_set_email", [em_le.text]), UiTheme.ACCENT))
	if _email_pending != "":
		var h2 := UiTheme.hbox(6)
		v.add_child(h2)
		var code_le := _line_edit("Code reçu à " + _email_pending)
		h2.add_child(code_le)
		h2.add_child(UiTheme.button("Valider", func() -> void: _send("a_confirm_email", [code_le.text]), UiTheme.GOOD))
	var h3 := UiTheme.hbox(6)
	v.add_child(h3)
	var old_le := _line_edit("Mot de passe actuel", true)
	var new_le := _line_edit("Nouveau mot de passe", true)
	h3.add_child(old_le)
	h3.add_child(new_le)
	h3.add_child(UiTheme.button("Changer", func() -> void: _send("a_set_password", [old_le.text, new_le.text]), UiTheme.ACCENT))


func _has_class(code: String) -> bool:
	for c in Net.account.get("classes", []):
		if c["code"] == code:
			return true
	return false


func _class_row(c: Dictionary) -> Control:
	var p := UiTheme.panel(UiTheme.PANEL_LIGHT, 10)
	var v := UiTheme.vbox(6)
	p.add_child(v)
	var h := UiTheme.hbox(8)
	v.add_child(h)
	var mine: bool = c.get("mine", false)
	var txt := "%s   —   code : %s" % [c["name"], c["code"]] if mine else "%s   (professeur : %s)" % [c["name"], c["owner"]]
	var l := UiTheme.label(txt, 17)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var code: String = c["code"]
	h.add_child(UiTheme.button("Entrer en professeur" if mine else "Entrer", func() -> void: _enter(code), UiTheme.GOOD))
	if not mine:
		h.add_child(UiTheme.button("Quitter", func() -> void: Net.a_leave_class.rpc_id(1, code), UiTheme.PANEL))
		return p
	h.add_child(UiTheme.button("Supprimer", func() -> void: _confirm_delete(c), UiTheme.BAD.darkened(0.3)))
	var open: bool = _open_class == code
	h.add_child(UiTheme.button("Fermer" if open else "Élèves", func() -> void: _toggle_class(code), UiTheme.ACCENT.darkened(0.2)))
	var mem: Array = c.get("members", [])
	if not open:
		v.add_child(UiTheme.label("%d élève(s)" % mem.size(), 14, UiTheme.TEXT_DIM))
		return p
	# liste des eleves
	if mem.is_empty():
		v.add_child(UiTheme.label("Aucun élève pour l'instant.", 14, UiTheme.TEXT_DIM))
	for m in mem:
		var row := UiTheme.hbox(6)
		var ml := UiTheme.label("%s   (identifiant : %s%s)" % [m["name"], m["login"], (", " + str(m["email"])) if str(m["email"]) != "" else ""], 14)
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(ml)
		var pw_le := _line_edit("nouveau mot de passe")
		pw_le.custom_minimum_size.x = 170
		pw_le.size_flags_horizontal = Control.SIZE_FILL
		row.add_child(pw_le)
		var uid: String = m["id"]
		row.add_child(UiTheme.button("Changer", func() -> void: _send("a_member_password", [code, uid, pw_le.text]), UiTheme.PANEL))
		v.add_child(row)
	# creer un compte eleve
	v.add_child(UiTheme.label("Créer un compte élève (sans email)", 15, UiTheme.WARN))
	var h2 := UiTheme.hbox(6)
	v.add_child(h2)
	var n_le := _line_edit("Prénom")
	var l_le := _line_edit("Identifiant")
	var p_le := _line_edit("Mot de passe")
	h2.add_child(n_le)
	h2.add_child(l_le)
	h2.add_child(p_le)
	h2.add_child(UiTheme.button("Créer", func() -> void: _send("a_create_student", [code, n_le.text, l_le.text, p_le.text]), UiTheme.GOOD))
	# envoyer le code
	v.add_child(UiTheme.label("Ou envoyer le code du groupe à un élève qui a déjà un compte", 15, UiTheme.WARN))
	var h3 := UiTheme.hbox(6)
	v.add_child(h3)
	var em := _line_edit("Identifiant ou email de l'élève")
	h3.add_child(em)
	h3.add_child(UiTheme.button("par mail", func() -> void: _send("a_invite", [code, em.text, "mail"]), UiTheme.ACCENT))
	h3.add_child(UiTheme.button("par message", func() -> void: _send("a_invite", [code, em.text, "message"]), UiTheme.ACCENT.darkened(0.3)))
	return p


func _toggle_me() -> void:
	_show_me = not _show_me
	_build_classes()


func _toggle_class(code: String) -> void:
	_open_class = "" if _open_class == code else code
	_build_classes()


func _confirm_delete(c: Dictionary) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = "Supprimer le groupe « %s » ?\nLes élèves n'y auront plus accès (leurs comptes restent)." % c["name"]
	d.ok_button_text = "Supprimer"
	d.cancel_button_text = "Annuler"
	var code: String = c["code"]
	d.confirmed.connect(func() -> void: Net.a_class_delete.rpc_id(1, code))
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()


func _enter(code: String) -> void:
	_say("Entrée dans le groupe...")
	Net.class_code = code
	Net.a_enter_class.rpc_id(1, code, StudentScreen.load_saved_program(Net.my_name))


func _do_logout() -> void:
	Net.logout()
	_email = ""
	_show_me = false
	_show("login")
