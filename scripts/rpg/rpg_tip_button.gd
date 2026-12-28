class_name RpgTipButton
extends Button
## Case d'objet (sac, equipement, coffre, marchand, echange) avec une infobulle en couleurs, comme Silkroad :
## nom de la couleur de sa rarete, attributs en bleu, prix en jaune, aides en gris.

const STATS := ["Attaque", "Défense", "Absorption", "Distance", "Taux", "Critique", "Renfort", "Vitesse de marche"]

static var niveau := 999   # le mien (tenu à jour par rpg_screen.gd) : ce que je ne peux pas encore porter a son niveau en rouge

var item: Dictionary = {}


func _make_custom_tooltip(for_text: String) -> Object:
	if item.is_empty() or for_text == "":
		return null
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.11, 0.97)
	sb.border_color = Color(RpgData.rarity(int(item.get("rar", 0))).get("couleur", "#e0e0e0")).darkened(0.2)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.custom_minimum_size = Vector2(330, 0)
	rt.add_theme_font_size_override("normal_font_size", 14)
	rt.add_theme_font_size_override("bold_font_size", 14)
	rt.text = colorize(tooltip_text if tooltip_text != "" else for_text, item)
	p.add_child(rt)
	return p


## Texte d'infobulle (lignes de RpgItemIcon.tooltip + aides) mis en couleurs.
static func colorize(text: String, it: Dictionary) -> String:
	var out: PackedStringArray = []
	var lines := Langue.lire(text).split("\n")
	var fr := Langue.lire(text, "fr").split("\n")   # la couleur se choisit sur la phrase française
	var rc := str(RpgData.rarity(int(it.get("rar", 0))).get("couleur", "#e0e0e0"))
	for i in lines.size():
		var l := lines[i].replace("[", "[lb]")
		var f := fr[i] if i < fr.size() else ""
		if i == 0:
			out.append("[font_size=17][b][color=%s]%s[/color][/b][/font_size]" % [rc, l])
		elif f.begins_with("★"):
			out.append("[b][color=#64b5f6]%s[/color][/b]" % l)
		elif i == 1 and int(it.get("rar", 0)) > 0:
			out.append("[b][color=%s]%s[/color][/b]" % [rc, l])
		elif f.begins_with("Revente") or f.begins_with("Prix"):
			out.append("[color=#ffd54f]%s[/color]" % l)
		elif f.begins_with("Clic") or f.begins_with("Glisse"):
			out.append("[font_size=12][color=#8a93a3]%s[/color][/font_size]" % l)
		elif f.begins_with("✖") or f.begins_with("Il faut") or f.contains("pas le niveau"):
			out.append("[color=#ef5350]%s[/color]" % l)
		elif f.begins_with("Solidité"):
			out.append("[color=#bdbdbd]%s[/color]" % _pct_colors(l))
		elif f.begins_with("Niveau"):
			var trop := int(RpgData.item(str(it.get("id", ""))).get("niveau", 1)) > niveau
			out.append(("[b][color=#ff5252]%s[/color][/b]" if trop else "[color=#ffcc80]%s[/color]") % l)
		elif f.begins_with("Options magiques :"):
			out.append("[color=#b0bec5]%s[/color]" % l)
		elif STATS.any(func(s: String) -> bool: return f.begins_with(s)):
			out.append("[color=#e0f7fa]%s[/color]" % _pct_colors(l))
		else:
			out.append(l)
		# separation apres l'en-tete (nom, rarete, niveau) et avant les attributs
		if i + 1 < fr.size() and fr[i + 1].begins_with("Options magiques :"):
			out.append("[color=#3a4150]────────────────[/color]")
	return "\n".join(out)


## Ecart avec l'objet d'origine : vert si mieux, rouge si moins bien, gris si pareil.
static func _pct_colors(l: String) -> String:
	var re := RegEx.create_from_string("\\(([+-]\\d+) ?%\\)$")
	var m := re.search(l)
	if m == null:
		return l
	var v := int(m.get_string(1))
	var col := "#69f0ae" if v > 0 else ("#ef5350" if v < 0 else "#8a93a3")
	return l.substr(0, m.get_start()) + "[color=%s]%s[/color]" % [col, m.get_string()]
