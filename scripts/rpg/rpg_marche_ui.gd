extends RefCounted
## Fenêtre du marché des joueurs (RpgScreen._fill_npc) : acheter, mettre en vente, reprendre ses objets et l'or de ses ventes.
## Tout se décide sur le serveur (etals.rs) : ici, on demande et on montre ce qu'il répond (« marche » dans la fiche).
## Fichier commun à Robot Combat et Rare Earth Road Online : le garder identique.

const GuildeUi := preload("res://scripts/rpg/rpg_guilde_ui.gd")
const RpgQuetes := preload("res://scripts/rpg/rpg_quetes.gd")
const ONGLETS := [["acheter", "ecran.acheter"], ["vendre", "ecran.marche_vendre"], ["miens", "ecran.marche_miens"]]
## Les rayons, les mêmes que sur le serveur (etals.rs, famille).
const FAMILLES := [["", "ecran.tout"], ["arme", "ecran.armes"], ["armure", "ecran.armures"], ["bijou", "ecran.bijoux"], ["alchimie", "ecran.alchimie"],
	["conso", "ecran.marche_conso"], ["compagnon", "ecran.marche_compagnons"], ["divers", "ecran.marche_divers"]]
const TRIS := [["", "ecran.marche_tri_recent"], ["prix", "ecran.marche_tri_prix"], ["cher", "ecran.marche_tri_cher"], ["niveau", "ecran.marche_tri_niveau"]]


static func regle(k: String) -> float:
	return RpgData.num("marche", k)


## « 1 250 000 » : les gros prix se lisent mieux.
static func nombre(n: int) -> String:
	var t := str(absi(n))
	var i := t.length() - 3
	while i > 0:
		t = t.insert(i, "\u00a0")   # espace insécable
		i -= 3
	return "-" + t if n < 0 else t


## Ce qu'il faut payer pour déposer un objet à ce prix. Pareil sur le serveur : etals.rs, taxe.
static func taxe(part: float, prix: int) -> int:
	return maxi(0, ceili(prix * part - 0.000001))


static func pour_cent(part: float) -> String:
	return str(snappedf(part * 100.0, 0.1)).trim_suffix(".0")


# ============================================================ ce que l'écran appelle

## On vient de parler à la marchande.
static func ouvrir(s: RpgScreen) -> void:
	s._marche = {"onglet": "acheter", "n": 0, "q": "", "famille": "", "degre": 0, "sceau": -1, "tri": "", "page": 0}
	if s.remote:
		_demander(s)


## La fenêtre se ferme : le serveur n'envoie plus rien.
static func fermer(s: RpgScreen) -> void:
	if s._marche.is_empty():
		return
	s._marche = {}
	if s.remote:
		s._send({"k": "market_close"})


## La fenêtre des personnages s'élargit pour le marché, puis reprend sa taille.
static func taille(s: RpgScreen, marche: bool) -> void:
	var cadre := s.npc_box.get_parent() as Control
	var v := Vector2(560, 470) if marche else Vector2(400, 380)
	if cadre.custom_minimum_size == v:
		return
	cadre.custom_minimum_size = v
	(func() -> void:
		s.win_npc.reset_size()
		var place: Vector2 = (s.win_npc.get_parent_area_size() - s.win_npc.size - Vector2(10, 10)).max(Vector2.ZERO)
		s.win_npc.position = s.win_npc.position.clamp(Vector2.ZERO, place)).call_deferred()


## Ce que la fenêtre montre. liste : les objets des autres, qui changent sans moi.
static func sig(s: RpgScreen, liste: bool) -> Array:
	if s._marche.is_empty() or not s.win_npc.visible:
		return []
	var v: Dictionary = s._me.get("marche", {})
	if liste:
		if not s._marche.get("menu", false):   # une liste déroulante est ouverte : on ne la referme pas
			s._marche["vu"] = [v.get("lots"), v.get("total"), v.get("pages"), v.get("caisse")]
		return s._marche.get("vu", [])
	return [v.get("n"), v.get("page"), v.get("miens"), v.get("or"), v.get("taxe"), s._marche["onglet"], s._marche.get("choix"), s._marche["famille"]]


static func remplir(s: RpgScreen) -> void:
	if not s.remote:
		GuildeUi._texte(s, Langue.m("ecran.marche_en_ligne"), 15)
		return
	var v: Dictionary = s._me.get("marche", {})
	if v.is_empty() or s._marche.is_empty():
		if s._marche.get("recu", false):   # la connexion a été coupée : on redemande
			s._marche["recu"] = false
			_demander(s)
		GuildeUi._texte(s, Langue.m("ecran.marche_attends"), 14, UiTheme.TEXT_DIM)
		return
	s._marche["recu"] = true
	var or_a_moi := int(v["or"])
	var barre := UiTheme.hbox(4)
	s.npc_box.add_child(barre)
	for o: Array in ONGLETS:
		var cle: String = o[0]
		var txt := Langue.m(o[1])
		if cle == "miens" and or_a_moi > 0:
			txt += "  ●"
		var b := UiTheme.button(txt, func() -> void:
			s._marche["onglet"] = cle
			s._inv_sig = "", UiTheme.ACCENT if s._marche["onglet"] == cle else UiTheme.PANEL_LIGHT)
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		barre.add_child(b)
	match str(s._marche["onglet"]):
		"vendre": _vendre(s, v)
		"miens": _miens(s, v)
		_: _acheter(s, v)
	GuildeUi._texte(s, Langue.m("ecran.marche_ville", [str(RpgData.town(str(v["ville"])).get("label", "")), pour_cent(float(v["taxe"])), nombre(int(v["caisse"]))]), 12, UiTheme.TEXT_DIM)


# ============================================================ acheter

static func _demander(s: RpgScreen, change := {}) -> void:
	if not change.is_empty() and not change.has("page"):
		change["page"] = 0
	s._marche.merge(change, true)
	s._marche["n"] = int(s._marche["n"]) + 1
	var c := {"k": "market_list"}
	for k in ["n", "q", "famille", "degre", "sceau", "tri", "page"]:
		c[k] = s._marche[k]
	s._send(c)


static func _acheter(s: RpgScreen, v: Dictionary) -> void:
	var h := UiTheme.hbox(6)
	s.npc_box.add_child(h)
	var champ := GuildeUi._champ(s, "cherche", Langue.m("ecran.marche_chercher_aide"))
	champ.max_length = 40
	h.add_child(champ)
	var go := func() -> void: _demander(s, {"q": champ.text.strip_edges()})
	champ.text_submitted.connect(func(_t: String) -> void: go.call())
	h.add_child(UiTheme.button(Langue.m("ecran.marche_chercher"), go, UiTheme.ACCENT))
	var rayons := HFlowContainer.new()
	rayons.add_theme_constant_override("h_separation", 4)
	rayons.add_theme_constant_override("v_separation", 4)
	s.npc_box.add_child(rayons)
	for f: Array in FAMILLES:
		var cle: String = f[0]
		var b := UiTheme.button(Langue.m(f[1]), func() -> void: _demander(s, {"famille": cle}), UiTheme.ACCENT if s._marche["famille"] == cle else UiTheme.PANEL_LIGHT)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		rayons.add_child(b)
	var choix := UiTheme.hbox(6)
	s.npc_box.add_child(choix)
	var degres: Array = [[0, Langue.m("ecran.marche_degre_tous")]]
	for d in range(1, 11):
		degres.append([d, Langue.m("ecran.marche_degre", [d])])
	choix.add_child(_menu(s, "degre", degres))
	var sceaux: Array = [[-1, Langue.m("ecran.marche_sceau_tous")]]
	var raretes: Array = RpgData.rules().get("raretes", [])
	for i in raretes.size():
		sceaux.append([i, str(raretes[i]["label"])])
	choix.add_child(_menu(s, "sceau", sceaux))
	choix.add_child(_menu(s, "tri", TRIS.map(func(t: Array) -> Array: return [t[0], Langue.m(t[1])])))

	var lots: Array = v["lots"]
	if lots.is_empty():
		GuildeUi._texte(s, Langue.m("ecran.marche_vide"), 15, UiTheme.TEXT_DIM)
	for l: Array in lots:
		var h2 := _ligne(s, l[1], int(l[2]), Langue.m("ecran.marche_vendeur", [str(l[3])]))
		if bool(l[4]):
			h2.add_child(UiTheme.label(Langue.m("ecran.marche_a_moi"), 13, UiTheme.TEXT_DIM))
			continue
		var b := UiTheme.button(Langue.m("ecran.acheter"), func() -> void: _sur(s, l), UiTheme.GOOD.darkened(0.2))
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = int(s._me.get("or", 0)) < int(l[2])
		h2.add_child(b)
	var pages := int(v["pages"])
	if pages > 1:
		var bas := UiTheme.hbox(8)
		bas.alignment = BoxContainer.ALIGNMENT_CENTER
		s.npc_box.add_child(bas)
		var page := int(v["page"])
		for pas in [-1, 1]:
			var b := UiTheme.button("◀" if pas < 0 else "▶", func() -> void: _demander(s, {"page": page + pas}), UiTheme.PANEL_LIGHT)
			b.focus_mode = Control.FOCUS_NONE
			b.disabled = page + pas < 0 or page + pas >= pages
			bas.add_child(b)
			if pas < 0:
				bas.add_child(UiTheme.label(Langue.m("ecran.marche_page", [page + 1, pages, int(v["total"])]), 14))


static func _menu(s: RpgScreen, cle: String, lignes: Array) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.fit_to_longest_item = false
	o.clip_text = true
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.add_theme_font_size_override("font_size", 13)
	for l: Array in lignes:
		o.add_item(str(l[1]))
		if s._marche[cle] == l[0]:
			o.select(o.item_count - 1)
	o.item_selected.connect(func(i: int) -> void: _demander(s, {cle: lignes[i][0]}))
	o.get_popup().visibility_changed.connect(func() -> void:
		if not s._marche.is_empty():
			s._marche["menu"] = is_instance_valid(o) and o.get_popup().visible)
	return o


## Un objet, son nom à la couleur de son sceau, son prix, et une petite ligne dessous. Rend la ligne : on y ajoute son bouton.
static func _ligne(s: RpgScreen, it: Dictionary, prix: int, dessous: String) -> HBoxContainer:
	var h := UiTheme.hbox(8)
	s.npc_box.add_child(h)
	var q := int(it.get("q", 1))
	var icone := s._slot_button(it, 42)
	icone.tooltip_text = RpgItemIcon.tooltip(it)
	h.add_child(icone)
	var v := UiTheme.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var rar := int(it.get("rar", 0))
	var trop := int(RpgData.item(str(it["id"])).get("niveau", 1)) > int(s._me.get("niveau", 1))
	var nom := UiTheme.label(RpgData.item_name(it) + (" ×%d" % q if q > 1 else ""), 14, Color.html(str(RpgData.rarity(rar).get("couleur", "#e0e0e0"))) if rar > 0 else UiTheme.TEXT)
	nom.clip_text = true
	v.add_child(nom)
	var bas := UiTheme.label(dessous, 12, UiTheme.TEXT_DIM)
	if trop:
		bas.text += "  ·  " + Langue.m("objet.niveau_requis", [int(RpgData.item(str(it["id"]))["niveau"])])
		bas.add_theme_color_override("font_color", UiTheme.BAD)
	bas.clip_text = true
	v.add_child(bas)
	var p := UiTheme.vbox(0)
	h.add_child(p)
	var l := UiTheme.label(Langue.m("ecran.marche_or", [nombre(prix)]), 15, UiTheme.WARN)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.add_child(l)
	if q > 1:
		var u := UiTheme.label(Langue.m("ecran.marche_unite", [nombre(ceili(float(prix) / q))]), 11, UiTheme.TEXT_DIM)
		u.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		p.add_child(u)
	return h


static func _quoi(it: Dictionary) -> String:
	var q := int(it.get("q", 1))
	return RpgData.item_name(it) + (" ×%d" % q if q > 1 else "")


## On redemande toujours avant d'acheter : la liste a pu bouger sous la souris.
static func _sur(s: RpgScreen, l: Array) -> void:
	var d := ConfirmationDialog.new()
	d.title = Langue.m("ecran.acheter")
	d.dialog_text = Langue.m("ecran.marche_sur", [_quoi(l[1]), nombre(int(l[2]))])
	d.ok_button_text = Langue.m("ecran.acheter")
	d.cancel_button_text = Langue.m("ecran.annuler")
	s.add_child(d)
	d.confirmed.connect(func() -> void:
		if s._send({"k": "market_buy", "id": int(l[0])}) == "":
			s._play("deposit", -6.0))
	d.visibility_changed.connect(func() -> void:
		if not d.visible:
			d.queue_free())
	d.popup_centered()


# ============================================================ vendre

static func _vendre(s: RpgScreen, v: Dictionary) -> void:
	var en_vente := (v["miens"] as Array).filter(func(l: Array) -> bool: return str(l[3]) == "").size()
	GuildeUi._texte(s, Langue.m("ecran.marche_choisis", [en_vente, int(regle("lots_max"))]), 13, UiTheme.TEXT_DIM)
	var g := GridContainer.new()
	g.columns = 10
	s.npc_box.add_child(g)
	var inv := s.m_inv()
	var choix: Array = s._marche.get("choix", [-1, ""])   # [sa case, l'objet] : s'il a changé de case, on le retrouve
	var ici := int(choix[0])
	if ici < 0 or ici >= inv.size() or RpgScreen._cell_key(inv[ici]) != choix[1]:
		ici = inv.find_custom(func(x: Variant) -> bool: return x != null and RpgScreen._cell_key(x) == choix[1])
	for i in inv.size():
		var it: Variant = inv[i]
		if it == null or RpgQuetes.est_objet_de_quete(str(it["id"])):
			continue
		var case_ := [i, RpgScreen._cell_key(it)]
		var b := s._slot_button(it, 46)
		b.tooltip_text = RpgItemIcon.tooltip(it)
		if i == ici:
			b.add_theme_stylebox_override("normal", UiTheme.box(Color(UiTheme.WARN, 0.25), 6, 2, UiTheme.WARN))
		b.pressed.connect(func() -> void:
			s._marche["choix"] = case_
			s._guilde_ecrit = {"ici": "prix"}
			s._inv_sig = "")
		g.add_child(b)
	if g.get_child_count() == 0:
		GuildeUi._texte(s, Langue.m("ecran.marche_sac_vide"), 14)
	if ici < 0:
		return
	var it: Dictionary = inv[ici]
	var q := int(it.get("q", 1))
	var nom := GuildeUi._texte(s, _quoi(it), 17, UiTheme.WARN)
	var rar := int(it.get("rar", 0))
	if rar > 0:
		nom.add_theme_color_override("font_color", Color.html(str(RpgData.rarity(rar)["couleur"])))
	var marchand := RpgWorld.sell_price(it) * q
	if marchand > 0:
		GuildeUi._texte(s, Langue.m("ecran.marche_reprise", [nombre(marchand)]), 13, UiTheme.TEXT_DIM)
	var h := UiTheme.hbox(6)
	s.npc_box.add_child(h)
	var combien: LineEdit = null
	if q > 1:
		if not s._guilde_ecrit.has("combien"):
			s._guilde_ecrit["combien"] = str(q)
		h.add_child(UiTheme.label(Langue.m("ecran.marche_combien"), 14))
		combien = GuildeUi._champ(s, "combien", str(q))
		combien.max_length = 6
		h.add_child(combien)
	h.add_child(UiTheme.label(Langue.m("ecran.marche_prix_du_lot" if q > 1 else "ecran.marche_prix"), 14))
	var prix := GuildeUi._champ(s, "prix", Langue.m("ecran.marche_prix_aide"))
	prix.max_length = 14
	h.add_child(prix)
	var part := float(v["taxe"])
	var info := GuildeUi._texte(s, "", 14)
	var go := func() -> void:
		var p := _lire(prix.text)
		var n := _lire(combien.text) if combien != null else 1
		if p < 1 or p > int(regle("prix_max")):
			s._print(Langue.m("jeu.marche_prix", [int(regle("prix_max"))]), "warn")
			return
		if n < 1 or n > q:
			s._print(Langue.m("ecran.marche_combien_max", [q]), "warn")
			return
		if s._send({"k": "market_put", "i": ici, "u": int(it.get("uid", 0)), "n": n, "prix": p}) == "":
			s._marche.erase("choix")
			s._guilde_ecrit = {}
			s._inv_sig = ""
			s._play("deposit", -6.0)
	var bouton := UiTheme.button(Langue.m("ecran.marche_mettre"), go, UiTheme.GOOD.darkened(0.2))
	s.npc_box.add_child(bouton)
	var dire := func(_t := "") -> void:
		var p := _lire(prix.text)
		var cout := taxe(part, maxi(0, p))
		var pauvre := cout > int(s._me.get("or", 0))
		info.text = Langue.m("ecran.marche_taxe", [pour_cent(part), nombre(cout)]) if p > 0 else Langue.m("ecran.marche_taxe_aide", [pour_cent(part)])
		info.add_theme_color_override("font_color", UiTheme.BAD if pauvre else UiTheme.TEXT)
		bouton.disabled = p < 1 or pauvre
	prix.text_changed.connect(dire)
	prix.text_submitted.connect(func(_t: String) -> void: go.call())
	dire.call()


## Le nombre écrit, avec ou sans espaces ; -1 si ce n'en est pas un.
static func _lire(t: String) -> int:
	t = t.replace(" ", "").replace("\u00a0", "")
	return int(t) if t.is_valid_int() and t.length() <= 12 else -1


# ============================================================ mes ventes

static func _miens(s: RpgScreen, v: Dictionary) -> void:
	var a_prendre := int(v["or"])
	var h := UiTheme.hbox(8)
	s.npc_box.add_child(h)
	var l := UiTheme.label(Langue.m("ecran.marche_or_a_prendre", [nombre(a_prendre)]), 16, UiTheme.WARN if a_prendre > 0 else UiTheme.TEXT_DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	if a_prendre > 0:
		var b := UiTheme.button(Langue.m("ecran.marche_prendre_l_or"), func() -> void:
			if s._send({"k": "market_or"}) == "":
				s._play("deposit", -6.0), UiTheme.GOOD.darkened(0.2))
		b.focus_mode = Control.FOCUS_NONE
		h.add_child(b)
	var miens: Array = (v["miens"] as Array).duplicate()
	if miens.is_empty():
		GuildeUi._texte(s, Langue.m("ecran.marche_rien_en_vente"), 15, UiTheme.TEXT_DIM)
	miens.reverse()   # les derniers déposés d'abord, comme dans la liste
	for x: Array in miens:
		var acheteur := str(x[3])
		var ligne := _ligne(s, x[1], int(x[2]), Langue.m("ecran.marche_en_vente") if acheteur == "" else Langue.m("ecran.marche_vendu_a", [acheteur]))
		if acheteur != "":
			ligne.add_child(UiTheme.label(Langue.m("ecran.marche_vendu"), 14, UiTheme.GOOD))
			continue
		var b := UiTheme.button(Langue.m("ecran.marche_reprendre"), func() -> void:
			if s._send({"k": "market_take", "id": int(x[0])}) == "":
				s._play("ui_snap", -8.0), UiTheme.PANEL_LIGHT)
		b.focus_mode = Control.FOCUS_NONE
		ligne.add_child(b)
