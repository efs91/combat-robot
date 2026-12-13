class_name UiTheme
extends RefCounted
## Theme commun + petits utilitaires pour construire l'interface en code.

const BG := Color("1f2229")
const PANEL := Color("2a2e38")
const PANEL_LIGHT := Color("353a46")
const WORKSPACE := Color("e9edf2")
const ACCENT := Color("4c97ff")
const TEXT := Color("eef1f5")
const TEXT_DIM := Color("9aa3b2")
const GOOD := Color("2bb673")
const WARN := Color("ffab19")
const BAD := Color("e6505f")

static var _theme: Theme = null


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	install_fonts()
	var t := Theme.new()
	t.default_font_size = 15
	var btn := _box(PANEL_LIGHT, 6)
	btn.content_margin_left = 10
	btn.content_margin_right = 10
	btn.content_margin_top = 5
	btn.content_margin_bottom = 5
	var btn_h: StyleBoxFlat = btn.duplicate()
	btn_h.bg_color = PANEL_LIGHT.lightened(0.12)
	var btn_p: StyleBoxFlat = btn.duplicate()
	btn_p.bg_color = ACCENT.darkened(0.2)
	var btn_d: StyleBoxFlat = btn.duplicate()
	btn_d.bg_color = PANEL.darkened(0.1)
	for cls in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls, btn)
		t.set_stylebox("hover", cls, btn_h)
		t.set_stylebox("pressed", cls, btn_p)
		t.set_stylebox("disabled", cls, btn_d)
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_disabled_color", cls, TEXT_DIM.darkened(0.3))
	var le := _box(Color("15171c"), 4)
	le.content_margin_left = 6
	le.content_margin_right = 6
	le.content_margin_top = 3
	le.content_margin_bottom = 3
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", _box(Color("15171c"), 4, ACCENT))
	t.set_stylebox("panel", "PanelContainer", _box(PANEL, 8))
	t.set_stylebox("panel", "TabContainer", _box(PANEL, 8))
	t.set_color("font_color", "Label", TEXT)
	# info-bulles opaques (sinon le texte derriere se melange)
	var tip := _box(Color("101318"), 6, ACCENT.darkened(0.3))
	tip.content_margin_left = 10
	tip.content_margin_right = 10
	tip.content_margin_top = 6
	tip.content_margin_bottom = 6
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	_theme = t
	return t


## Police de secours pour les symboles (✓ ⚠ ● ▶ ✕ ▲ → …) : dans le navigateur il n'y a pas
## de polices du systeme, la police par defaut (Open Sans) ne les a pas.
static func install_fonts() -> void:
	var f := ThemeDB.fallback_font
	if f == null or not f.fallbacks.is_empty():
		return
	var sym := load("res://assets/fonts/DejaVuSans.ttf") as Font
	if sym != null:
		f.fallbacks = [sym]


static func _box(color: Color, radius: int, border: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.set_border_width_all(2)
		s.border_color = border
	return s


static func box(color: Color, radius: int = 8, margin: int = 8, border: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var s := _box(color, radius, border)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin
	s.content_margin_bottom = margin
	return s


static func label(text: String, size: int = 15, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, cb: Callable, color: Color = Color.TRANSPARENT) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if color.a > 0.0:
		var s := box(color, 6, 6)
		s.content_margin_left = 12
		s.content_margin_right = 12
		s.content_margin_top = 5
		s.content_margin_bottom = 5
		b.add_theme_stylebox_override("normal", s)
		var h: StyleBoxFlat = s.duplicate()
		h.bg_color = color.lightened(0.15)
		b.add_theme_stylebox_override("hover", h)
		var p: StyleBoxFlat = s.duplicate()
		p.bg_color = color.darkened(0.2)
		b.add_theme_stylebox_override("pressed", p)
	b.pressed.connect(cb)
	return b


static func panel(color: Color = PANEL, margin: int = 8) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, 8, margin))
	return p


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func fmt_time(s: float) -> String:
	var t := int(ceil(s))
	return "%d:%02d" % [t / 60, t % 60]
