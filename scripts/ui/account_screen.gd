class_name AccountScreen
extends Control
## Compte en ligne : connexion, creation de compte (code recu par mail), mot de passe oublie,
## puis liste des classes (rejoindre avec un code, messages ; admin : creer, inviter).
## Un seul compte pour tout : il est sur le serveur général, avec le jeu de rôle. Les groupes sont sur l'ancien serveur, qui
## laisse entrer ce compte sans rien redemander (lien_rust.gd). S'il ne répond pas, le reste marche quand même.

signal back_requested
signal guest_requested   # jouer en invite : sans compte, sans groupe
signal free_play_requested(mode: String)   # jouer librement avec son compte (sans professeur)
signal rpg_ready         # entré dans le serveur du jeu de rôle

const Serveurs := preload("res://scripts/net/serveurs.gd")
const LienRust := preload("res://scripts/net/lien_rust.gd")

var _comptes: Dictionary = Serveurs.liste()[0]   # le serveur général, et le monde du jeu de rôle
var _rpg := false             # on va vers le jeu de rôle
var _code_prof := ""          # tapé en créant son compte ; donné au serveur des groupes dès qu'on y entre
var _view := ""               # login | register | confirm | forgot | reset | classes | vers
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
	var title := UiTheme.label(Langue.m("compte.combat_robot"), 34, UiTheme.WARN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var by := UiTheme.label(Langue.m("compte.by_efs91_studio"), 15, UiTheme.TEXT_DIM)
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
	Net.rust.entre.connect(_on_account)
	Net.rust.serveurs_changes.connect(func() -> void:
		if _view == "classes" and is_visible_in_tree():
			_build_classes())
	connect_server()


## (Re)connexion au serveur, puis connexion automatique si une session est gardee.
func connect_server() -> void:
	if not Net.account.is_empty() and not Net.rust.general_perdu():
		_show("classes")
		_vers_les_groupes()
		return
	_clear()
	_say(Langue.m("compte.connexion_au_serveur_2"))
	Net.connect_link(_comptes["adresse"])


func _vers_les_groupes() -> void:
	if not Net.rust.aux_groupes() and not Net.rust.sans_groupes:
		Net.rust.choisir(LienRust.GROUPES)


func show_message(msg: String) -> void:
	_say(msg, true)


func _on_link() -> void:
	var t := Net.saved_token()
	if t == "":
		t = Net.ancien_jeton()
	if t != "":
		_say(Langue.m("compte.connexion_a_ton_compte"))
		Net._to_server("a_token", [t])
	else:
		_show("login")


func _on_conn_failed(msg: String) -> void:
	if is_visible_in_tree():
		_clear()
		_say(msg + Langue.m("compte.reessaie_dans_un_moment"), true)
		_box.add_child(UiTheme.button(Langue.m("compte.reessayer"), connect_server, UiTheme.ACCENT))
		_box.add_child(UiTheme.button(Langue.m("compte.jouer_en_invite_sans_compte"), func() -> void: guest_requested.emit(), UiTheme.PANEL_LIGHT))
		_box.add_child(UiTheme.button(Langue.m("compte.retour"), func() -> void: back_requested.emit(), UiTheme.PANEL_LIGHT))


func _on_auth(step: String, msg: String) -> void:
	_busy = false
	match step:
		"confirm":
			_email = msg
			_show("confirm")
			_say(Langue.m("compte.un_code_a_6_chiffres_a_ete", [msg]))
		"reset":
			_email = msg
			_show("reset")
			_say(Langue.m("compte.un_code_a_ete_envoye_a", [msg]))
		"email":
			_email_pending = msg
			_show_me = true
			_build_classes()
			_say(Langue.m("compte.un_code_a_ete_envoye_a_regarde", [msg]))
		"logged_out":
			_show("login")
		"error":
			if _rpg and not Net.account.is_empty():   # impossible d'y entrer
				_rpg = false
				_show("classes")
				_vers_les_groupes()
			_say(msg, true)
		"info":
			_say(msg, false, UiTheme.GOOD)


func _on_account() -> void:
	_busy = false
	if _rpg:
		if Net.rust.pret():
			_rpg = false
			rpg_ready.emit()
		elif Net.rust.choisi.is_empty():
			_show("vers")
			Net.rust.choisir(_comptes["entre"])
		return
	if Net.rust.aux_groupes() and Net.rust.dedans and _code_prof != "":
		Net.a_register.rpc_id(1, "", "", "", "", _code_prof)
		_code_prof = ""
	if _email_pending != "" and Net.account.get("email", "") == _email_pending:
		_email_pending = ""
	if _view != "classes":
		_show("classes")
		_say("")
	else:
		_build_classes()
	if is_visible_in_tree():   # sinon, on joue
		_vers_les_groupes()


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
	if Net.rust.general_perdu():   # il a redémarré, ou la page a dormi
		connect_server()
		return
	_busy = true
	_say(Langue.m("compte.un_instant"))
	Net._to_server(method, args)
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
		"vers":
			_title(Net.rust.phrase("Jeu de rôle", "Role-playing game"))
			_say(Net.rust.phrase("Entrée dans le serveur...", "Entering the server..."))
			_link(Langue.m("compte.retour"), revenir)
		"login":
			_title(Langue.m("compte.se_connecter"))
			_field("ident", Langue.m("compte.identifiant_ou_email"), false, _email)
			var pw := _field("pass", Langue.m("compte.mot_de_passe"), true)
			pw.text_submitted.connect(func(_t: String) -> void: _do_login())
			_box.add_child(UiTheme.button(Langue.m("compte.se_connecter"), _do_login, UiTheme.GOOD))
			_link(Langue.m("compte.pas_encore_de_compte_creer_un"), func() -> void: _show("register"))
			_link(Langue.m("compte.mot_de_passe_oublie"), func() -> void: _show("forgot"))
			_box.add_child(UiTheme.button(Langue.m("compte.jouer_en_invite_sans_compte"), func() -> void: guest_requested.emit(), UiTheme.PANEL_LIGHT))
			_box.add_child(UiTheme.label(Langue.m("compte.invite_tu_joues_seul_sans"), 13, UiTheme.TEXT_DIM))
			_link(Langue.m("compte.autres_facons_de_jouer_hors"), func() -> void: back_requested.emit())
		"register":
			_title(Langue.m("compte.creer_un_compte"))
			_box.add_child(UiTheme.label(Langue.m("compte.eleve_ton_professeur_peut_aussi"), 14, UiTheme.TEXT_DIM))
			_field("name", Langue.m("compte.ton_prenom")).max_length = 24
			_field("login", Langue.m("compte.identifiant_pour_te_connecter")).max_length = 24
			_field("email", Langue.m("compte.ton_email"), false, _email if _email.contains("@") else "")
			_field("pass", Langue.m("compte.mot_de_passe_6_caracteres_2"), true)
			_field("pass2", Langue.m("compte.mot_de_passe_encore_une_fois"), true)
			var adm := _field("admin", Langue.m("compte.code_professeur_seulement_pour"), true)
			adm.placeholder_text = Langue.m("compte.vide_pour_un_eleve")
			_box.add_child(UiTheme.button(Langue.m("compte.creer_mon_compte"), _do_register, UiTheme.GOOD))
			_link(Langue.m("compte.j_ai_deja_un_compte"), func() -> void: _show("login"))
		"confirm":
			_title(Langue.m("compte.confirme_ton_email"))
			var c := _field("code", Langue.m("compte.code_recu_par_mail"))
			c.max_length = 6
			c.text_submitted.connect(func(_t: String) -> void: _do_confirm())
			_box.add_child(UiTheme.button(Langue.m("compte.valider"), _do_confirm, UiTheme.GOOD))
			_link(Langue.m("compte.renvoyer_le_code"), func() -> void: _send("a_resend", [_email, "confirm"]))
			_link(Langue.m("compte.retour"), func() -> void: _show("login"))
		"forgot":
			_title(Langue.m("compte.mot_de_passe_oublie_2"))
			_box.add_child(UiTheme.label(Langue.m("compte.pas_d_email_sur_ton_compte"), 14, UiTheme.TEXT_DIM))
			_field("ident", Langue.m("compte.ton_identifiant_ou_ton_email"), false, _email)
			_box.add_child(UiTheme.button(Langue.m("compte.recevoir_un_code_par_mail"), func() -> void: _send("a_forgot", [_val("ident")]), UiTheme.ACCENT))
			_link(Langue.m("compte.retour"), func() -> void: _show("login"))
		"reset":
			_title(Langue.m("compte.nouveau_mot_de_passe"))
			_field("code", Langue.m("compte.code_recu_par_mail")).max_length = 6
			_field("pass", Langue.m("compte.nouveau_mot_de_passe"), true)
			_box.add_child(UiTheme.button(Langue.m("compte.valider"), _do_reset, UiTheme.GOOD))
			_link(Langue.m("compte.renvoyer_le_code"), func() -> void: _send("a_resend", [_email, "reset"]))
			_link(Langue.m("compte.retour"), func() -> void: _show("login"))
		"classes":
			_build_classes()


## Le jeu de rôle, avec le même compte.
func jouer_rpg() -> void:
	_rpg = true
	if Net.rust.general_perdu():
		connect_server()   # puis _on_account
	else:
		_show("vers")
		Net.rust.choisir(_comptes["entre"])


## Retour du jeu de rôle : la page du compte, et ses groupes.
func revenir() -> void:
	_rpg = false
	Net.rust.sortir()
	connect_server()


func _do_login() -> void:
	_email = _val("ident")
	_send("a_login", [_email, (_fields["pass"] as LineEdit).text])


func _do_register() -> void:
	var pw: String = (_fields["pass"] as LineEdit).text
	if pw != (_fields["pass2"] as LineEdit).text:
		_say(Langue.m("compte.les_deux_mots_de_passe_ne_sont"), true)
		return
	_email = _val("email")
	_code_prof = (_fields["admin"] as LineEdit).text
	_send("a_register", [_val("name"), _val("login"), _email, pw, ""])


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
	var who := UiTheme.label(Langue.m("compte.bonjour", [acc.get("name", ""), Langue.m("compte.est_professeur") if admin else ""]), 20)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(who)
	top.add_child(UiTheme.button(Langue.m("compte.mon_compte"), _toggle_me, UiTheme.PANEL_LIGHT))
	top.add_child(UiTheme.button(Langue.m("compte.se_deconnecter"), _do_logout, UiTheme.PANEL_LIGHT))
	if _show_me:
		_build_me(acc)

	# jouer librement, sans professeur (le Jeu de role se joue dans le monde principal du serveur)
	_section(Langue.m("compte.jouer_librement"))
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
	_box.add_child(UiTheme.label(Langue.m("compte.sans_professeur_le_jeu_de_role"), 13, UiTheme.TEXT_DIM))

	if not Net.rust.dedans:   # les groupes arrivent, ou leur serveur ne répond pas
		_section(Langue.m("compte.mes_groupes"))
		if not Net.rust.sans_groupes:
			_box.add_child(UiTheme.label(Langue.m("compte.un_instant"), 15, UiTheme.TEXT_DIM))
			return
		_box.add_child(UiTheme.label(Net.rust.phrase("Les groupes ne répondent pas pour le moment. Le reste marche.",
			"Groups are not responding at the moment. Everything else works."), 15, UiTheme.TEXT_DIM))
		_box.add_child(UiTheme.button(Langue.m("compte.reessayer"), revenir, UiTheme.PANEL_LIGHT))
		return

	# messages
	var msgs: Array = acc.get("messages", [])
	if not msgs.is_empty():
		_section(Langue.m("compte.messages"))
		for i in range(msgs.size() - 1, -1, -1):
			var m: Dictionary = msgs[i]
			var row := UiTheme.hbox(6)
			var l := UiTheme.label("%s : %s" % [m.get("from", "?"), m.get("text", "")], 15)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var code: String = m.get("class", "")
			if code != "" and not _has_class(code):
				row.add_child(UiTheme.button(Langue.m("compte.rejoindre"), func() -> void: _send("a_join_class", [code]), UiTheme.GOOD))
			var idx := i
			row.add_child(UiTheme.button("X", func() -> void: Net.a_msg_delete.rpc_id(1, idx), UiTheme.PANEL_LIGHT))
			_box.add_child(row)

	# mes groupes
	_section(Langue.m("compte.mes_groupes"))
	var cl: Array = acc.get("classes", [])
	if cl.is_empty():
		_box.add_child(UiTheme.label(Langue.m("compte.aucun_groupe_pour_l_instant"), 15, UiTheme.TEXT_DIM))
	for c in cl:
		_box.add_child(_class_row(c))
	if not admin:
		_section(Langue.m("compte.rejoindre_un_groupe"))
		var h := UiTheme.hbox(8)
		_box.add_child(h)
		var code_le := _line_edit(Langue.m("compte.code_du_groupe_ex_k7m2qx"))
		h.add_child(code_le)
		h.add_child(UiTheme.button(Langue.m("compte.rejoindre"), func() -> void: _send("a_join_class", [code_le.text]), UiTheme.GOOD))
	else:
		_section(Langue.m("compte.creer_un_groupe"))
		var h2 := UiTheme.hbox(8)
		_box.add_child(h2)
		var name_le := _line_edit(Langue.m("compte.nom_du_groupe_ex_cm2_du_mardi"))
		h2.add_child(name_le)
		h2.add_child(UiTheme.button(Langue.m("compte.creer"), func() -> void: _send("a_class_create", [name_le.text]), UiTheme.ACCENT))


## Mon compte : identifiant, email (facultatif), mot de passe.
func _build_me(acc: Dictionary) -> void:
	var p := UiTheme.panel(UiTheme.PANEL_LIGHT, 10)
	var v := UiTheme.vbox(6)
	p.add_child(v)
	_box.add_child(p)
	v.add_child(UiTheme.label(Langue.m("compte.identifiant_2", [acc.get("login", "")]), 15))
	var em: String = acc.get("email", "")
	v.add_child(UiTheme.label(Langue.m("compte.email", [(em if em != "" else Langue.m("compte.aucun_facultatif_utile_si_tu"))]), 15))
	var h := UiTheme.hbox(6)
	v.add_child(h)
	var em_le := _line_edit(Langue.m("compte.nouvel_email"))
	h.add_child(em_le)
	h.add_child(UiTheme.button(Langue.m("compte.ajouter_changer"), func() -> void: _send("a_set_email", [em_le.text]), UiTheme.ACCENT))
	if _email_pending != "":
		var h2 := UiTheme.hbox(6)
		v.add_child(h2)
		var code_le := _line_edit(Langue.m("compte.code_recu_a") + _email_pending)
		h2.add_child(code_le)
		h2.add_child(UiTheme.button(Langue.m("compte.valider"), func() -> void: _send("a_confirm_email", [code_le.text]), UiTheme.GOOD))
	var h3 := UiTheme.hbox(6)
	v.add_child(h3)
	var old_le := _line_edit(Langue.m("compte.mot_de_passe_actuel"), true)
	var new_le := _line_edit(Langue.m("compte.nouveau_mot_de_passe"), true)
	h3.add_child(old_le)
	h3.add_child(new_le)
	h3.add_child(UiTheme.button(Langue.m("compte.changer"), func() -> void: _send("a_set_password", [old_le.text, new_le.text]), UiTheme.ACCENT))
	if not acc.get("admin", false) and Net.rust.dedans:
		var h4 := UiTheme.hbox(6)
		v.add_child(h4)
		var prof_le := _line_edit(Langue.m("compte.code_professeur_seulement_pour"), true)
		h4.add_child(prof_le)
		h4.add_child(UiTheme.button(Langue.m("compte.valider"), func() -> void: Net.a_register.rpc_id(1, "", "", "", "", prof_le.text), UiTheme.PANEL))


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
	var txt := Langue.m("compte.code", [c["name"], c["code"]]) if mine else Langue.m("compte.professeur", [c["name"], c["owner"]])
	var l := UiTheme.label(txt, 17)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var code: String = c["code"]
	h.add_child(UiTheme.button(Langue.m("compte.entrer_en_professeur") if mine else Langue.m("compte.entrer"), func() -> void: _enter(code), UiTheme.GOOD))
	if not mine:
		h.add_child(UiTheme.button(Langue.m("compte.quitter"), func() -> void: Net.a_leave_class.rpc_id(1, code), UiTheme.PANEL))
		return p
	h.add_child(UiTheme.button(Langue.m("compte.supprimer"), func() -> void: _confirm_delete(c), UiTheme.BAD.darkened(0.3)))
	var open: bool = _open_class == code
	h.add_child(UiTheme.button(Langue.m("compte.fermer") if open else Langue.m("compte.eleves"), func() -> void: _toggle_class(code), UiTheme.ACCENT.darkened(0.2)))
	var mem: Array = c.get("members", [])
	if not open:
		v.add_child(UiTheme.label(Langue.m("compte.eleve_s", [mem.size()]), 14, UiTheme.TEXT_DIM))
		return p
	# liste des eleves
	if mem.is_empty():
		v.add_child(UiTheme.label(Langue.m("compte.aucun_eleve_pour_l_instant"), 14, UiTheme.TEXT_DIM))
	for m in mem:
		var row := UiTheme.hbox(6)
		var ml := UiTheme.label(Langue.m("compte.identifiant_3", [m["name"], m["login"], (", " + str(m["email"])) if str(m["email"]) != "" else ""]), 14)
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(ml)
		var pw_le := _line_edit(Langue.m("compte.nouveau_mot_de_passe_2"))
		pw_le.custom_minimum_size.x = 170
		pw_le.size_flags_horizontal = Control.SIZE_FILL
		row.add_child(pw_le)
		var uid: String = m["id"]
		row.add_child(UiTheme.button(Langue.m("compte.changer"), func() -> void: _send("a_member_password", [code, uid, pw_le.text]), UiTheme.PANEL))
		v.add_child(row)
	# creer un compte eleve
	v.add_child(UiTheme.label(Langue.m("compte.creer_un_compte_eleve_sans"), 15, UiTheme.WARN))
	var h2 := UiTheme.hbox(6)
	v.add_child(h2)
	var n_le := _line_edit(Langue.m("compte.prenom"))
	var l_le := _line_edit(Langue.m("compte.identifiant"))
	var p_le := _line_edit(Langue.m("compte.mot_de_passe"))
	h2.add_child(n_le)
	h2.add_child(l_le)
	h2.add_child(p_le)
	h2.add_child(UiTheme.button(Langue.m("compte.creer"), func() -> void: _send("a_create_student", [code, n_le.text, l_le.text, p_le.text]), UiTheme.GOOD))
	# envoyer le code
	v.add_child(UiTheme.label(Langue.m("compte.ou_envoyer_le_code_du_groupe_a"), 15, UiTheme.WARN))
	var h3 := UiTheme.hbox(6)
	v.add_child(h3)
	var em := _line_edit(Langue.m("compte.identifiant_ou_email_de_l_eleve"))
	h3.add_child(em)
	h3.add_child(UiTheme.button(Langue.m("compte.par_mail"), func() -> void: _send("a_invite", [code, em.text, "mail"]), UiTheme.ACCENT))
	h3.add_child(UiTheme.button(Langue.m("compte.par_message"), func() -> void: _send("a_invite", [code, em.text, "message"]), UiTheme.ACCENT.darkened(0.3)))
	return p


func _toggle_me() -> void:
	_show_me = not _show_me
	_build_classes()


func _toggle_class(code: String) -> void:
	_open_class = "" if _open_class == code else code
	_build_classes()


func _confirm_delete(c: Dictionary) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = Langue.m("compte.supprimer_le_groupe_les_eleves", [c["name"]])
	d.ok_button_text = Langue.m("compte.supprimer")
	d.cancel_button_text = Langue.m("compte.annuler")
	var code: String = c["code"]
	d.confirmed.connect(func() -> void: Net.a_class_delete.rpc_id(1, code))
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()


func _enter(code: String) -> void:
	_say(Langue.m("compte.entree_dans_le_groupe"))
	Net.class_code = code
	Net.a_enter_class.rpc_id(1, code, StudentScreen.load_saved_program(Net.my_name))


func _do_logout() -> void:
	Net.logout()
	_email = ""
	_code_prof = ""
	_show_me = false
	_show("login")
