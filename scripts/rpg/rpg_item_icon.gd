class_name RpgItemIcon
extends Control
## Icone d'objet (sac, equipement, marchand). Image res://assets/rpg/objets/<id>.png si elle existe,
## sinon un dessin provisoire. Affiche la quantite et le niveau d'amelioration.

var item: Dictionary = {}
var dim := false


func _init(it: Dictionary = {}) -> void:
	item = it
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_warm()


func set_item(it) -> void:
	item = it if it is Dictionary else {}
	_warm()
	queue_redraw()


## Charge l'image avant de dessiner, puis redessine aux images suivantes : dans le navigateur,
## une texture chargee pendant le dessin s'affiche blanche tant qu'elle n'est pas envoyee a la carte graphique.
func _warm() -> void:
	var path := image_path(str(item.get("id", "")))
	if path != "" and not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	if is_inside_tree():
		get_tree().process_frame.connect(queue_redraw, CONNECT_ONE_SHOT)
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if is_instance_valid(self):
				queue_redraw())


static var _tex_cache := {}


func _draw() -> void:
	if item.is_empty():
		return
	var id := str(item.get("id", ""))
	var d := RpgData.item(id)
	var c := size / 2.0
	var s := minf(size.x, size.y)

	var a := 0.45 if dim else 1.0
	var rar := RpgData.rarity(int(item.get("rar", 0)))
	var rc := Color.html(str(rar.get("couleur", "#e0e0e0")))
	if int(item.get("rar", 0)) > 0:
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(rc, 0.25 * a))
	var path := image_path(id)
	if str(d.get("type", "")) == "transport":
		# fond de carte, pour ne pas confondre avec un familier
		draw_rect(Rect2(Vector2(4, 4), size - Vector2(8, 8)), Color(0.93, 0.85, 0.65, a))
		draw_rect(Rect2(Vector2(4, 4), size - Vector2(8, 8)), Color(0.55, 0.38, 0.2, a), false, 2.0)
	if path != "":
		var tex: Texture2D = _tex_cache.get(path) if _tex_cache.has(path) else load(path)
		if tex == null:
			return
		draw_texture_rect_region(tex, Rect2(Vector2(4, 4), size - Vector2(8, 8)), image_region(id, tex), Color(1, 1, 1, a))
	else:
		match str(d.get("type", "")):
			"potion":
				var pc := Color("e53935") if str(d.get("effet", "")) == "vie" else Color("1e88e5")
				draw_circle(c + Vector2(0, s * 0.1), s * 0.26, Color(pc, a))
				draw_rect(Rect2(c + Vector2(-s * 0.08, -s * 0.34), Vector2(s * 0.16, s * 0.2)), Color(0.93, 0.93, 0.93, a))
				draw_circle(c + Vector2(-s * 0.08, s * 0.02), s * 0.06, Color(1, 1, 1, 0.6 * a))
			"pilule":
				# gelule bicolore
				var r := s * 0.13
				var p0 := c + Vector2(-s * 0.16, s * 0.14)
				var p1 := c + Vector2(s * 0.16, -s * 0.14)
				var mid := (p0 + p1) / 2.0
				draw_line(p0, mid, Color(1.0, 1.0, 1.0, a), r * 2.0)
				draw_line(mid, p1, Color(0.67, 0.28, 0.74, a), r * 2.0)
				draw_circle(p0, r, Color(1.0, 1.0, 1.0, a))
				draw_circle(p1, r, Color(0.67, 0.28, 0.74, a))
			"familier":
				var fc := Color(str(RpgData.section("familiers").get(str(d.get("familier", "")), {}).get("couleur", "#ffb74d")))
				draw_circle(c + Vector2(0, s * 0.05), s * 0.24, Color(fc, a))
				draw_circle(c + Vector2(-s * 0.16, -s * 0.18), s * 0.08, Color(fc.darkened(0.2), a))
				draw_circle(c + Vector2(s * 0.16, -s * 0.18), s * 0.08, Color(fc.darkened(0.2), a))
				draw_circle(c + Vector2(-s * 0.08, 0), s * 0.04, Color(0, 0, 0, a))
				draw_circle(c + Vector2(s * 0.08, 0), s * 0.04, Color(0, 0, 0, a))
			"parchemin":
				draw_rect(Rect2(c - Vector2(s * 0.28, s * 0.22), Vector2(s * 0.56, s * 0.44)), Color(0.96, 0.9, 0.7, a))
				draw_line(c + Vector2(-s * 0.18, -s * 0.06), c + Vector2(s * 0.18, -s * 0.06), Color(0.4, 0.3, 0.2, a), 2)
				draw_line(c + Vector2(-s * 0.18, s * 0.06), c + Vector2(s * 0.1, s * 0.06), Color(0.4, 0.3, 0.2, a), 2)
			"arme":
				var k := str(d.get("arme", "epee"))
				var metal := Color(0.82, 0.86, 0.9, a)
				if k in ["arc"]:
					draw_arc(c, s * 0.3, -PI * 0.4, PI * 0.4, 12, Color(0.5, 0.33, 0.2, a), 3)
					draw_line(c + Vector2(s * 0.09, -s * 0.28), c + Vector2(s * 0.09, s * 0.28), Color(0.9, 0.9, 0.9, a), 1)
				elif k in ["baton", "sceptre"]:
					draw_line(c + Vector2(-s * 0.25, s * 0.3), c + Vector2(s * 0.2, -s * 0.25), Color(0.5, 0.33, 0.2, a), 4)
					draw_circle(c + Vector2(s * 0.22, -s * 0.28), s * 0.1, Color(0.4, 0.8, 1.0, a))
				else:
					var ln := 0.36 if k in ["lance", "hallebarde"] else 0.3
					draw_line(c + Vector2(-s * ln, s * ln), c + Vector2(s * ln, -s * ln), metal, 4)
					draw_line(c + Vector2(-s * 0.2, s * 0.06), c + Vector2(-s * 0.06, s * 0.2), Color(0.5, 0.33, 0.2, a), 4)
			"armure":
				var ac := {"lourde": Color("90a4ae"), "intermediaire": Color("a1887f"), "legere": Color("81c784")}.get(str(d.get("armure", "")), Color("b0bec5")) as Color
				match str(d.get("slot", "")):
					"secondaire":
						draw_circle(c, s * 0.3, Color(ac, a))
						draw_circle(c, s * 0.12, Color(1, 0.85, 0.3, a))
					"casque":
						draw_arc(c + Vector2(0, s * 0.1), s * 0.28, PI, TAU, 12, Color(ac, a), s * 0.2)
					"bottes":
						draw_rect(Rect2(c + Vector2(-s * 0.2, -s * 0.25), Vector2(s * 0.18, s * 0.4)), Color(ac, a))
						draw_rect(Rect2(c + Vector2(-s * 0.2, s * 0.1), Vector2(s * 0.34, s * 0.12)), Color(ac, a))
					_:
						draw_rect(Rect2(c - Vector2(s * 0.25, s * 0.28), Vector2(s * 0.5, s * 0.56)), Color(ac, a))
						draw_rect(Rect2(c - Vector2(s * 0.25, s * 0.28), Vector2(s * 0.5, s * 0.56)), Color(0, 0, 0, 0.3 * a), false, 2)
			"bijou":
				draw_arc(c, s * 0.22, 0, TAU, 16, Color(1, 0.84, 0.3, a), 3)
				draw_circle(c + Vector2(0, -s * 0.22), s * 0.08, Color(0.5, 0.9, 1.0, a))
			"element":
				var ec: Color = {"feu": Color("ff7043"), "pierre": Color("a1887f"), "eau": Color("4fc3f7"), "vent": Color("aed581")}.get(str(d.get("element", "")), Color.WHITE)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.32), c + Vector2(s * 0.26, 0), c + Vector2(0, s * 0.32), c + Vector2(-s * 0.26, 0)]), Color(ec, a))
				draw_circle(c + Vector2(-s * 0.06, -s * 0.08), s * 0.07, Color(1, 1, 1, 0.6 * a))
			"tablette":
				draw_rect(Rect2(c - Vector2(s * 0.24, s * 0.3), Vector2(s * 0.48, s * 0.6)), Color(0.62, 0.58, 0.5, a))
				draw_rect(Rect2(c - Vector2(s * 0.24, s * 0.3), Vector2(s * 0.48, s * 0.6)), Color(0.3, 0.26, 0.2, a), false, 2)
				for li in 3:
					draw_line(c + Vector2(-s * 0.14, -s * 0.14 + li * s * 0.14), c + Vector2(s * 0.14, -s * 0.14 + li * s * 0.14), Color(0.3, 0.26, 0.2, a), 2)
			"poudre":
				for pi in 7:
					var ang := pi * 0.9
					draw_circle(c + Vector2(cos(ang), sin(ang)) * s * (0.08 + 0.03 * pi), s * 0.07, Color(1, 0.85, 0.3, a))
			"elixir":
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.3), c + Vector2(s * 0.22, s * 0.25), c + Vector2(-s * 0.22, s * 0.25)]),
					Color(0.7, 0.4, 1.0, a))
			_:
				draw_circle(c, s * 0.24, Color(0.55, 0.43, 0.39, a))
				draw_circle(c - Vector2(s * 0.08, s * 0.08), s * 0.08, Color(0.84, 0.8, 0.78, a))
	var font := ThemeDB.fallback_font
	if int(item.get("q", 1)) > 1:
		var t := str(int(item["q"]))
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string_outline(font, Vector2(size.x - tw - 3, size.y - 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color.BLACK)
		draw_string(font, Vector2(size.x - tw - 3, size.y - 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if int(item.get("plus", 0)) > 0:
		draw_string_outline(font, Vector2(3, 13), "+%d" % int(item["plus"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color.BLACK)
		draw_string(font, Vector2(3, 13), "+%d" % int(item["plus"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffd740"))
	if d.has("durabilite") and float(item.get("dur", 1.0)) <= 0.0:
		draw_line(Vector2(4, 4), size - Vector2(4, 4), Color("ff5252"), 2)


## Texte d'aide d'un objet.
static func tooltip(it: Dictionary, sell := -1) -> String:
	if it.is_empty():
		return ""
	var d := RpgData.item(str(it["id"]))
	var lines: PackedStringArray = [RpgData.item_name(it)]
	if int(it.get("rar", 0)) > 0:
		lines.append(str(RpgData.rarity(int(it["rar"]))["label"]))   # "Sceau de la Lune"...
	if d.has("degre"):
		lines.append("Niveau %d (degré %d)" % [maxi(1, int(d.get("niveau", 1))), int(d["degre"])])
	elif d.has("niveau") and int(d["niveau"]) > 1:
		lines.append("Niveau requis : %d" % int(d["niveau"]))
	# valeurs reelles de cet exemplaire (+N, rarete, attributs), et l'ecart avec l'objet d'origine
	var o0: Dictionary = it.get("opt", {})
	var bonus := 1.0 + float(RpgData.section("alchimie").get("bonus_par_niveau", 0.08)) * int(it.get("plus", 0)) \
		+ float(RpgData.rarity(int(it.get("rar", 0))).get("bonus", 0.0))
	if float(it.get("dur", 1.0)) <= 0.0 and d.has("durabilite"):
		bonus *= 0.3
	var m_atk := bonus * (1.0 + float(o0.get("degats", 0)) / 100.0)
	var m_def := bonus * (1.0 + float(o0.get("protection", 0)) / 100.0)
	var ty := str(d.get("type", ""))
	if ty == "arme":
		var wk := RpgData.weapon_kind(str(d["arme"]))
		lines.append("%s%s" % [wk.get("label", ""), " · deux mains" if wk.get("deux_mains", false) else ""])
		lines.append("Dégâts physiques %s" % _stat(float(d.get("degats", 0)), m_atk * RpgWorld.bs_mult(it, "degats")))
		if float(d.get("magie", 0)) > 0:
			lines.append("Dégâts magiques %s" % _stat(float(d["magie"]), m_atk * RpgWorld.bs_mult(it, "magie")))
		lines.append("Portée %s" % _stat(float(wk.get("portee", 40)), RpgWorld.bs_mult(it, "portee")))
		var cm := RpgWorld.bs_mult(it, "cadence")
		lines.append("Cadence 1 coup / %.2f s (%s%d %%)" % [float(wk.get("cadence", 1.2)) / cm, "+" if cm >= 1.0 else "",
			int(round((cm - 1.0) * 100.0))])
	elif ty == "armure":
		if d.has("armure"):
			lines.append("Armure %s" % str(RpgData.section("armures")[str(d["armure"])]["label"]).to_lower())
		lines.append("Protection physique %s" % _stat(float(d.get("def_phys", 0)), m_def * RpgWorld.bs_mult(it, "def_phys")))
		lines.append("Protection magique %s" % _stat(float(d.get("def_mag", 0)), m_def * RpgWorld.bs_mult(it, "def_mag")))
		if d.get("blocage", false):
			lines.append("Blocage %s" % _stat(float(RpgData.section("stats").get("blocage_bouclier", 0.15)) * 100.0,
				RpgWorld.bs_mult(it, "blocage"), " %"))
		if d.has("armure"):
			var vf := float(RpgData.section("armures")[str(d["armure"])].get("vitesse", 1.0))
			lines.append("Vitesse de marche %d %% (%s%d %%)" % [int(round(vf * 100.0)), "+" if vf >= 1.0 else "", int(round((vf - 1.0) * 100.0))])
	elif ty == "bijou":
		lines.append("Absorption physique %s" % _stat(float(d.get("abs_phys", 0)), bonus * RpgWorld.bs_mult(it, "abs_phys"), " %"))
		lines.append("Absorption magique %s" % _stat(float(d.get("abs_mag", 0)), bonus * RpgWorld.bs_mult(it, "abs_mag"), " %"))
	if d.has("effet") and d.has("valeur"):
		lines.append("Rend %d %s" % [int(d["valeur"]), "points de vie" if str(d["effet"]) == "vie" else "points de mana"])
	var opt: Dictionary = it.get("opt", {})
	var defs := RpgData.section("options")
	if str(d.get("type", "")) in ["arme", "armure", "bijou"]:
		lines.append("Attributs : %d / %d" % [opt.size(), int(RpgData.section("alchimie").get("attributs_max", 4))])
	for k in opt:
		var od: Dictionary = defs.get(k, {})
		lines.append("★ %s +%d%s  (niveau %d / %d)" % [od.get("label", k), int(opt[k]), " %" if od.get("pct", false) else "",
			RpgWorld.attr_level(it, str(k)), int(RpgData.section("alchimie").get("attribut_niveau_max", 10))])
	if d.has("desc") and str(d.get("type", "")) in ["tablette", "poudre", "transport"]:
		lines.append(str(d["desc"]))
	if str(d.get("type", "")) == "butin" and not d.get("tresor", false):
		lines.append("Clic droit (hors marchand) : casser pour des éléments")
	if d.has("durabilite"):
		var dm := RpgWorld.bs_mult(it, "dur")
		lines.append("Solidité %d / %d (%s%d %%)" % [int(it.get("dur", 0)), int(RpgWorld.max_dur(it)), "+" if dm >= 1.0 else "",
			int(round((dm - 1.0) * 100.0))])
	if sell >= 0:
		lines.append("Revente : %d or" % sell)
	return "\n".join(lines)


## "52 (+15 %)" : valeur de cet exemplaire et son ecart avec l'objet d'origine (meme 0 %).
static func _stat(base: float, mult: float, unit := "") -> String:
	var v := base * mult
	var txt := str(int(round(v))) if absf(v - round(v)) < 0.05 or v >= 20.0 else "%.1f" % v
	var pct := int(round((mult - 1.0) * 100.0))
	return "%s%s (%s%d %%)" % [txt, unit, "+" if pct >= 0 else "", pct]


## Image d'un objet : objets/<id>.png, sinon la planche de sa famille objets/<famille>.png
## (epee_3 -> epee.png, torse_lourde_5 -> torse_lourde.png, potion_vie_2 -> potion_vie.png). "" si aucune.
static func image_path(id: String) -> String:
	if _paths.has(id):
		return _paths[id]
	var out := ""
	var p := "res://assets/rpg/objets/%s.png" % id
	if ResourceLoader.exists(p):
		out = p
	elif id.begins_with("carte_transport_"):
		# carte de transport : le dessin du transport, tant qu'elle n'a pas sa propre image
		p = "res://assets/rpg/familiers/%s.png" % id.trim_prefix("carte_")
		if ResourceLoader.exists(p):
			out = p
	else:
		var parts := id.rsplit("_", true, 1)
		if parts.size() == 2 and parts[1].is_valid_int():
			p = "res://assets/rpg/objets/%s.png" % parts[0]
			if ResourceLoader.exists(p):
				out = p
	_paths[id] = out
	return out


static var _paths := {}


## Partie de l'image a afficher. Une planche (plus large que haute) contient les variantes cote a cote,
## cases carrees : case 1 = degre 1 (ou niveau 1 pour les potions), case 2 = degre 2...
static func image_region(id: String, tex: Texture2D) -> Rect2:
	var full := Rect2(Vector2.ZERO, tex.get_size())
	var hh := float(tex.get_height())
	var n := int(round(float(tex.get_width()) / maxf(1.0, hh)))
	if n < 2:
		return full
	var parts := id.rsplit("_", true, 1)
	if parts.size() < 2 or not parts[1].is_valid_int() or image_path(id).get_file().get_basename() == id:
		return full
	var i := clampi(int(parts[1]) - 1, 0, n - 1)
	return Rect2(i * float(tex.get_width()) / n, 0, float(tex.get_width()) / n, hh)
