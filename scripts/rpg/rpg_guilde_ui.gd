extends RefCounted
## Fenêtre du maître de guilde (RpgScreen._fill_npc) : créer sa guilde, donner des SP, membres, coffre partagé (objets et or), quitter.
## Fichier commun à Robot Combat et Rare Earth Road Online : le garder identique.

const RpgGuildes := preload("res://scripts/rpg/rpg_guildes.gd")
## Ce qu'un membre peut avoir la permission de faire, dans l'ordre où le serveur les donne (guildes.rs, Droits).
const DROITS := [["inviter", "ecran.guilde_droit_inviter"], ["coffre", "ecran.guilde_droit_coffre"], ["gerer", "ecran.guilde_droit_gerer"]]
const ONGLETS := [["guilde", "ecran.guilde"], ["coffre", "ecran.coffre"], ["membres", "ecran.guilde_membres"]]


## Mes permissions dans ma guilde : [inviter, coffre, les donner].
static func droits(s: RpgScreen) -> Array:
	return (s._me.get("guilde", {}) as Dictionary).get("droits", [false, false, false])


static func remplir(s: RpgScreen) -> void:
	var g: Dictionary = s._me.get("guilde", {})
	if g.is_empty():
		_creer(s)
		return
	var barre := UiTheme.hbox(4)
	s.npc_box.add_child(barre)
	for o: Array in ONGLETS:
		var cle: String = o[0]
		var b := UiTheme.button(Langue.m(o[1]), func() -> void:
			s._guilde_onglet = cle
			if cle == "coffre":
				s.win_char.visible = true
			s._inv_sig = "", UiTheme.ACCENT if s._guilde_onglet == cle else UiTheme.PANEL_LIGHT)
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		barre.add_child(b)
	match s._guilde_onglet:
		"coffre":
			_or(s, g)
			s._fill_coffre()
		"membres": _membres(s, g)
		_: _guilde(s, g)


static func _texte(s: RpgScreen, txt: String, taille := 14, col := UiTheme.TEXT) -> Label:
	var l := UiTheme.label(txt, taille, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.npc_box.add_child(l)
	return l


## Case à écrire : la fenêtre se refait pendant qu'on tape, ce qui est écrit reste.
static func _champ(s: RpgScreen, cle: String, aide: String) -> LineEdit:
	var l := LineEdit.new()
	l.placeholder_text = aide
	l.text = str(s._guilde_ecrit.get(cle, ""))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.text_changed.connect(func(t: String) -> void: s._guilde_ecrit[cle] = t)
	l.focus_entered.connect(func() -> void: s._guilde_ecrit["ici"] = cle)
	l.focus_exited.connect(func() -> void:
		if not l.is_queued_for_deletion() and str(s._guilde_ecrit.get("ici", "")) == cle:
			s._guilde_ecrit["ici"] = "")
	if str(s._guilde_ecrit.get("ici", "")) == cle:
		l.ready.connect(func() -> void:
			l.grab_focus()
			l.caret_column = l.text.length(), CONNECT_ONE_SHOT)
	return l


static func _creer(s: RpgScreen) -> void:
	var prix := int(RpgGuildes.regle("prix"))
	_texte(s, Langue.m("ecran.guilde_creer_aide", [prix]), 15)
	var h := UiTheme.hbox(6)
	s.npc_box.add_child(h)
	var nom := _champ(s, "nom", Langue.m("ecran.guilde_nom"))
	nom.max_length = int(RpgGuildes.regle("nom_max"))
	h.add_child(nom)
	var go := func() -> void: s._send({"k": "guild_create", "nom": nom.text})
	nom.text_submitted.connect(func(_t: String) -> void: go.call())
	var b := UiTheme.button(Langue.m("ecran.guilde_creer", [prix]), go, UiTheme.GOOD.darkened(0.2))
	b.disabled = int(s._me.get("or", 0)) < prix
	h.add_child(b)
	_texte(s, Langue.m("ecran.guilde_rejoindre"), 13, UiTheme.TEXT_DIM)
	var att := int(s._me.get("guilde_attente", 0))
	if att > 0:
		_texte(s, Langue.m("ecran.guilde_attente", [att / 60, att % 60]), 14, UiTheme.WARN)


static func _guilde(s: RpgScreen, g: Dictionary) -> void:
	_texte(s, Langue.m("ecran.guilde_titre", [g["nom"], int(g["niveau"])]), 18, UiTheme.WARN)
	var r := s._bar_row(s.npc_box, Color("7e57c2"))
	var besoin := int(g["besoin"])
	(r[0] as ProgressBar).max_value = maxi(1, besoin)
	(r[0] as ProgressBar).value = int(g["points"]) if besoin > 0 else 1
	(r[1] as Label).text = Langue.m("ecran.guilde_points", [int(g["points"]), besoin]) if besoin > 0 else Langue.m("ecran.guilde_au_max")
	var n := RpgGuildes.pages(int(g["niveau"]))
	_texte(s, Langue.m("ecran.guilde_pages", [n]) if n >= int(RpgGuildes.regle("pages_max")) else \
		Langue.m("ecran.guilde_pages_suite", [n, n * int(RpgGuildes.regle("niveaux_par_page"))]), 13, UiTheme.TEXT_DIM)
	if besoin > 0:
		_texte(s, Langue.m("ecran.guilde_sp_aide", [RpgGuildes.par_sp(s._me)]))
		var h := UiTheme.hbox(6)
		s.npc_box.add_child(h)
		var champ := _champ(s, "sp", Langue.m("ecran.guilde_sp_combien"))
		champ.max_length = 12
		h.add_child(champ)
		var tout := UiTheme.button(Langue.m("ecran.guilde_sp_tout"), func() -> void:
			champ.text = str(int(s._me.get("sp", 0)))
			s._guilde_ecrit["sp"] = champ.text, UiTheme.PANEL_LIGHT)
		tout.focus_mode = Control.FOCUS_NONE
		h.add_child(tout)
		var go := func() -> void:
			var t := champ.text.replace(" ", "")
			if not t.is_valid_int() or int(t) < 1 or int(t) > int(s._me.get("sp", 0)):
				s._print(Langue.m("jeu.guilde_sp_combien", [int(s._me.get("sp", 0))]), "warn")
				return
			s._guilde_ecrit.erase("sp")
			champ.text = ""
			if s._send({"k": "guild_sp", "n": int(t)}) == "":
				s._play("deposit", -6.0)
		champ.text_submitted.connect(func(_t: String) -> void: go.call())
		h.add_child(UiTheme.button(Langue.m("ecran.guilde_donner"), go, UiTheme.GOOD.darkened(0.2)))
		_texte(s, Langue.m("ecran.guilde_mes_sp", [int(s._me.get("sp", 0))]), 13, UiTheme.TEXT_DIM)
	_texte(s, Langue.m("ecran.guilde_inviter_aide" if droits(s)[0] else "ecran.guilde_inviter_non"), 13, UiTheme.TEXT_DIM)
	s.npc_box.add_child(UiTheme.button(Langue.m("ecran.guilde_quitter"), func() -> void: _demander_quitter(s, str(g["nom"])), UiTheme.BAD.darkened(0.4)))


## L'or du coffre : un nombre, puis Déposer ou Prendre.
static func _or(s: RpgScreen, g: Dictionary) -> void:
	_texte(s, Langue.m("ecran.guilde_or", [int(g.get("or", 0))]), 16, UiTheme.WARN)
	if not droits(s)[1]:
		_texte(s, Langue.m("ecran.guilde_coffre_non"))
		return
	var h := UiTheme.hbox(6)
	s.npc_box.add_child(h)
	var champ := _champ(s, "or", Langue.m("ecran.guilde_or_combien"))
	champ.max_length = 12
	h.add_child(champ)
	var go := func(k: String) -> void:
		var t := champ.text.replace(" ", "")
		if not t.is_valid_int() or int(t) < 1:
			s._print(Langue.m("ecran.tape_un_nombre_de_pieces_d_or"), "warn")
			return
		if s._send({"k": k, "n": int(t)}) == "":
			s._guilde_ecrit.erase("or")
			champ.text = ""
			s._play("deposit", -6.0)
	champ.text_submitted.connect(func(_t: String) -> void: go.call("guild_or_put"))
	h.add_child(UiTheme.button(Langue.m("ecran.guilde_or_mettre"), func() -> void: go.call("guild_or_put"), UiTheme.GOOD.darkened(0.2)))
	h.add_child(UiTheme.button(Langue.m("ecran.guilde_or_prendre"), func() -> void: go.call("guild_or_take"), UiTheme.ACCENT))
	_texte(s, Langue.m("ecran.j_ai_or", [int(s._me.get("or", 0))]), 13, UiTheme.TEXT_DIM)


static func _membres(s: RpgScreen, g: Dictionary) -> void:
	var l: Array = g.get("membres", [])
	_texte(s, Langue.m("ecran.guilde_combien", [l.size(), int(RpgGuildes.regle("membres_max"))]), 15, UiTheme.WARN)
	if droits(s)[2]:
		_texte(s, Langue.m("ecran.guilde_droits_aide"), 13, UiTheme.TEXT_DIM)
	for m: Array in l:   # [nom, niveau, points, il joue, c'est le chef, son numéro, ses permissions, je peux les changer]
		var h := UiTheme.hbox(6)
		s.npc_box.add_child(h)
		var ici := bool(m[3])
		h.add_child(UiTheme.label("●", 13, UiTheme.GOOD if ici else UiTheme.TEXT_DIM))
		var nom := UiTheme.label(Langue.m("ecran.guilde_membre", [m[0], RpgData.niveau_txt(int(m[1]))]) + (Langue.m("ecran.guilde_le_chef") if bool(m[4]) else ""), 14,
			UiTheme.TEXT if ici else UiTheme.TEXT_DIM)
		nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nom)
		h.add_child(UiTheme.label(Langue.m("ecran.guilde_apport", [int(m[2])]), 13, UiTheme.TEXT_DIM))
		if bool(m[4]):   # le chef peut tout
			continue
		var id := str(m[5])
		var ouvert: bool = m[7] and str(s._guilde_ecrit.get("droits", "")) == id
		if m[7]:
			var b := UiTheme.button(Langue.m("ecran.guilde_droits"), func() -> void:
				s._guilde_ecrit["droits"] = "" if ouvert else id
				s._inv_sig = "", UiTheme.ACCENT if ouvert else UiTheme.PANEL_LIGHT)
			b.focus_mode = Control.FOCUS_NONE
			h.add_child(b)
		if ouvert:
			_cases(s, id, m[6])
			continue
		var peut: Array[String] = []
		for k in DROITS.size():
			if m[6][k]:
				peut.append(Langue.m(DROITS[k][1]))
		_texte(s, "      " + ("  ·  ".join(peut) if not peut.is_empty() else Langue.m("ecran.guilde_droit_aucun")), 12, UiTheme.TEXT_DIM)


## Sous un membre : ses permissions, une case chacune.
static func _cases(s: RpgScreen, id: String, a: Array) -> void:
	for k in DROITS.size():
		var quoi: String = DROITS[k][0]
		var h := UiTheme.hbox(0)
		s.npc_box.add_child(h)
		var bord := Control.new()
		bord.custom_minimum_size.x = 20
		h.add_child(bord)
		var c := CheckBox.new()
		c.text = Langue.m(DROITS[k][1])
		c.focus_mode = Control.FOCUS_NONE
		c.add_theme_font_size_override("font_size", 14)
		c.button_pressed = a[k]
		c.toggled.connect(func(oui: bool) -> void:
			if s._send({"k": "guild_droit", "id": id, "quoi": quoi, "oui": oui}) == "":
				s._play("ui_snap", -12.0))
		h.add_child(c)


static func _demander_quitter(s: RpgScreen, nom: String) -> void:
	var d := ConfirmationDialog.new()
	d.title = Langue.m("ecran.guilde_quitter")
	d.dialog_text = Langue.m("ecran.guilde_quitter_sur", [nom, roundi(RpgGuildes.regle("attente") / 3600.0)])
	d.ok_button_text = Langue.m("ecran.guilde_quitter")
	d.cancel_button_text = Langue.m("ecran.annuler")
	s.add_child(d)
	d.confirmed.connect(func() -> void: s._send({"k": "guild_leave"}))
	d.visibility_changed.connect(func() -> void:
		if not d.visible:
			d.queue_free())
	d.popup_centered()
