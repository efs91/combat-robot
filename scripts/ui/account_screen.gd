class_name AccountScreen
extends Control
## Compte en ligne : connexion, creation de compte (code recu par mail), mot de passe oublie,
## puis liste des classes (rejoindre avec un code, messages ; admin : creer, inviter).

signal back_requested

var address := ""
var _view := ""               # login | register | confirm | forgot | reset | classes
var _email := ""
var _box: VBoxContainer
var _status: Label
var _fields := {}
var _busy := false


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
	var title := UiTheme.label("Robot Combat", 34, UiTheme.WARN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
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
		"logged_out":
			_show("login")
		"error":
			_say(msg, true)
		"info":
			_say(msg, false, UiTheme.GOOD)


func _on_account() -> void:
	_busy = false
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
			_field("email", "Email", false, _email)
			var pw := _field("pass", "Mot de passe", true)
			pw.text_submitted.connect(func(_t: String) -> void: _do_login())
			_box.add_child(UiTheme.button("Se connecter", _do_login, UiTheme.GOOD))
			_link("Pas encore de compte ? Créer un compte", func() -> void: _show("register"))
			_link("Mot de passe oublié ?", func() -> void: _show("forgot"))
			_link("Autres façons de jouer (hors ligne, PC du maître)", func() -> void: back_requested.emit())
		"register":
			_title("Créer un compte")
			_field("name", "Ton prénom").max_length = 24
			_field("email", "Ton email", false, _email)
			_field("pass", "Mot de passe (6 caractères minimum)", true)
			_field("pass2", "Mot de passe (encore une fois)", true)
			var adm := _field("admin", "Code administrateur (seulement pour le maître, sinon laisse vide)", true)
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
			_field("email", "Ton email", false, _email)
			_box.add_child(UiTheme.button("Recevoir un code", func() -> void: _send("a_forgot", [_val("email")]), UiTheme.ACCENT))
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
	_email = _val("email")
	_send("a_login", [_email, (_fields["pass"] as LineEdit).text])


func _do_register() -> void:
	var pw: String = (_fields["pass"] as LineEdit).text
	if pw != (_fields["pass2"] as LineEdit).text:
		_say("Les deux mots de passe ne sont pas pareils.", true)
		return
	_email = _val("email")
	_send("a_register", [_val("name"), _email, pw, (_fields["admin"] as LineEdit).text])


func _do_reset() -> void:
	_send("a_reset", [_email, _val("code"), (_fields["pass"] as LineEdit).text])


func _do_confirm() -> void:
	_send("a_confirm", [_email, _val("code")])


# ---------------------------------------------------------------- classes

func _build_classes() -> void:
	_view = "classes"
	_clear()
	var acc: Dictionary = Net.account
	var top := UiTheme.hbox(8)
	_box.add_child(top)
	var who := UiTheme.label("Bonjour %s !%s" % [acc.get("name", ""), "  (administrateur)" if acc.get("admin", false) else ""], 20)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(who)
	top.add_child(UiTheme.button("Se déconnecter", _do_logout, UiTheme.PANEL_LIGHT))

	# messages
	var msgs: Array = acc.get("messages", [])
	if not msgs.is_empty():
		_box.add_child(UiTheme.label("Messages", 17, UiTheme.WARN))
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
		_box.add_child(HSeparator.new())

	# mes classes
	_box.add_child(UiTheme.label("Mes classes", 17, UiTheme.WARN))
	var cl: Array = acc.get("classes", [])
	if cl.is_empty():
		_box.add_child(UiTheme.label("Aucune classe pour l'instant.", 15, UiTheme.TEXT_DIM))
	for c in cl:
		_box.add_child(_class_row(c))
	_box.add_child(HSeparator.new())
	_box.add_child(UiTheme.label("Rejoindre une classe", 17, UiTheme.WARN))
	var h := UiTheme.hbox(8)
	_box.add_child(h)
	var code_le := LineEdit.new()
	code_le.placeholder_text = "Code de la classe (ex : K7M2QX)"
	code_le.add_theme_font_size_override("font_size", 18)
	code_le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(code_le)
	h.add_child(UiTheme.button("Rejoindre", func() -> void: _send("a_join_class", [code_le.text]), UiTheme.GOOD))

	if acc.get("admin", false):
		_box.add_child(HSeparator.new())
		_box.add_child(UiTheme.label("Créer une classe", 17, UiTheme.WARN))
		var h2 := UiTheme.hbox(8)
		_box.add_child(h2)
		var name_le := LineEdit.new()
		name_le.placeholder_text = "Nom de la classe (ex : CM2 - groupe du mardi)"
		name_le.add_theme_font_size_override("font_size", 18)
		name_le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h2.add_child(name_le)
		h2.add_child(UiTheme.button("Créer", func() -> void: _send("a_class_create", [name_le.text]), UiTheme.ACCENT))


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
	var txt := "%s   —   code : %s" % [c["name"], c["code"]] if mine else "%s   (maître : %s)" % [c["name"], c["owner"]]
	var l := UiTheme.label(txt, 17)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var code: String = c["code"]
	h.add_child(UiTheme.button("Entrer en maître" if mine else "Entrer", func() -> void: _enter(code), UiTheme.GOOD))
	if not mine:
		h.add_child(UiTheme.button("Quitter", func() -> void: Net.a_leave_class.rpc_id(1, code), UiTheme.PANEL))
		return p
	h.add_child(UiTheme.button("Supprimer", func() -> void: _confirm_delete(c), UiTheme.BAD.darkened(0.3)))
	var mem: Array = c.get("members", [])
	var names: Array = []
	for m in mem:
		names.append(m["name"])
	var ml := UiTheme.label("%d élève(s) : %s" % [mem.size(), ", ".join(PackedStringArray(names))] if not mem.is_empty()
		else "Aucun élève pour l'instant : envoie-leur le code.", 14, UiTheme.TEXT_DIM)
	ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(ml)
	var h2 := UiTheme.hbox(6)
	v.add_child(h2)
	var em := LineEdit.new()
	em.placeholder_text = "Email de l'élève"
	em.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(em)
	h2.add_child(UiTheme.button("Envoyer le code par mail", func() -> void: _send("a_invite", [code, em.text, "mail"]), UiTheme.ACCENT))
	h2.add_child(UiTheme.button("par message", func() -> void: _send("a_invite", [code, em.text, "message"]), UiTheme.ACCENT.darkened(0.3)))
	return p


func _confirm_delete(c: Dictionary) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = "Supprimer la classe « %s » ?\nLes élèves n'y auront plus accès." % c["name"]
	d.ok_button_text = "Supprimer"
	d.cancel_button_text = "Annuler"
	var code: String = c["code"]
	d.confirmed.connect(func() -> void: Net.a_class_delete.rpc_id(1, code))
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()


func _enter(code: String) -> void:
	_say("Entrée dans la classe...")
	Net.class_code = code
	Net.a_enter_class.rpc_id(1, code, StudentScreen.load_saved_program(Net.my_name))


func _do_logout() -> void:
	Net.logout()
	_email = ""
	_show("login")
