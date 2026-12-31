extends RefCounted
## Les parchemins qui refont le personnage (« a_la_main » dans regles.json) : avant de s'en servir, une fenêtre demande quoi remettre
## à zéro. Le serveur décide (parchemins.rs) ; ici, on demande et on envoie.
## Fichier commun à Robot Combat et Rare Earth Road Online : le garder identique.


## Se servir de la case i du sac. true : c'est un de ces parchemins, la fenêtre s'occupe de la suite.
static func lire(s: RpgScreen, i: int) -> bool:
	var inv := s.m_inv()
	if i < 0 or i >= inv.size() or inv[i] == null:
		return false
	var id := str(inv[i]["id"])
	var d := RpgData.item(id)
	if not d.get("a_la_main", false):
		return false
	if s._me.get("dead", false):
		s._print(Langue.m("ecran.parchemin_mort"), "warn")
		return true
	match str(d["effet"]):
		"apparence":
			s._refaire_mon_corps()
		"competence":
			_choisir_une_competence(s, id)
		var quoi:
			_rendre_les_points(s, id, quoi)
	return true


## Le sac a pu bouger pendant que la fenêtre était ouverte : on retrouve le parchemin.
static func _envoyer(s: RpgScreen, id: String, choix := "") -> void:
	var inv := s.m_inv()
	for i in inv.size():
		if inv[i] != null and str(inv[i]["id"]) == id:
			if s._send({"k": "use", "i": i, "s": choix}) == "":
				s._play("victory", -10.0)
			return
	s._print(Langue.m("ecran.je_n_ai_plus_de", [Langue.petit(RpgData.label(id))]), "warn")


static func _fenetre(s: RpgScreen, id: String) -> ConfirmationDialog:
	var f := ConfirmationDialog.new()
	f.title = RpgData.label(id)
	f.ok_button_text = Langue.m("ecran.parchemin_confirmer")
	f.cancel_button_text = Langue.m("ecran.annuler")
	f.visibility_changed.connect(func() -> void:
		if not f.visible:
			f.queue_free())
	s.add_child(f)
	return f


static func _rendre_les_points(s: RpgScreen, id: String, quoi: String) -> void:
	var points := RpgWorld.points_rendus(s._me, quoi)
	if points <= 0:
		s._print(Langue.m("jeu.parchemin_aucun_point", [quoi.to_upper()]), "warn")
		return
	var f := _fenetre(s, id)
	f.dialog_text = Langue.m("ecran.parchemin_points", [quoi.to_upper(), int(s._me[quoi]) - points, points])
	f.confirmed.connect(func() -> void: _envoyer(s, id))
	f.popup_centered()


static func _choisir_une_competence(s: RpgScreen, id: String) -> void:
	var connues: Array = (s._me.get("competences", {}) as Dictionary).keys().filter(func(k: Variant) -> bool:
		return RpgWorld.rank_of(s._me, str(k)) > 0 and not RpgData.skill(str(k)).is_empty())
	if connues.is_empty():
		s._print(Langue.m("ecran.parchemin_aucune_competence"), "warn")
		return
	var f := _fenetre(s, id)
	var v := UiTheme.vbox(8)
	f.add_child(v)
	var aide := UiTheme.label(Langue.m("ecran.parchemin_quelle_competence"), 14)
	aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	aide.custom_minimum_size = Vector2(440, 60)
	v.add_child(aide)
	var liste := ScrollContainer.new()
	liste.custom_minimum_size = Vector2(440, 320)
	liste.size_flags_vertical = Control.SIZE_EXPAND_FILL
	liste.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(liste)
	var lignes := UiTheme.vbox(4)
	lignes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	liste.add_child(lignes)
	var une := ButtonGroup.new()
	var choix := [""]
	f.get_ok_button().disabled = true
	for sid: String in connues:
		var h := UiTheme.hbox(8)
		lignes.add_child(h)
		var image := s._skill_icon(sid, 36, true, false, false)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(image)
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = une
		b.text = Langue.m("ecran.parchemin_ligne", [str(RpgData.skill(sid)["label"]), RpgWorld.rank_of(s._me, sid), RpgWorld.sp_rendus(s._me, sid)])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggled.connect(func(on: bool) -> void:
			if on:
				choix[0] = sid
				f.get_ok_button().disabled = false)
		h.add_child(b)
	f.confirmed.connect(func() -> void: _envoyer(s, id, choix[0]))
	f.popup_centered(Vector2i(480, 470))
