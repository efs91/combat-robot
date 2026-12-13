class_name ModeMenu
extends Control
## Choix du mode de jeu : Simple (course), Combat, Strategie.
## Utilise par le menu principal (cartes) et par l'ecran eleve (ecran plein).

signal chosen(mode: String)   # "race", "combat", "rts" ou "rpg"
signal back

var title_text := "Choisis ton mode de jeu"
var back_text := "Quitter"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	Sfx.music("music_menu")
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UiTheme.panel(UiTheme.PANEL, 24)
	p.custom_minimum_size.x = 1100
	center.add_child(p)
	var v := UiTheme.vbox(14)
	p.add_child(v)
	var t := UiTheme.label(title_text, 30, UiTheme.WARN)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(cards_row(func(m: String) -> void: chosen.emit(m)))
	var b := UiTheme.button(back_text, func() -> void: back.emit(), UiTheme.BAD.darkened(0.3))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)


## Les 3 grandes cartes. cb recoit "race", "combat" ou "rts".
static func cards_row(cb: Callable) -> HBoxContainer:
	var cards := UiTheme.hbox(12)
	var mecha := AtlasTexture.new()
	mecha.atlas = load("res://assets/sprites/mecha.png")
	mecha.region = Rect2(0, 0, 192, 192)
	cards.add_child(card("Simple", "Programme Gloupon et fais la course.\nChaque circuit réussi débloque le suivant.",
		load("res://assets/sprites/gloupon_portrait.png"), UiTheme.GOOD, cb.bind("race")))
	cards.add_child(card("Combat", "Programme ton robot et affronte\ntes ennemis dans l'arène.",
		mecha, UiTheme.BAD, cb.bind("combat")))
	cards.add_child(card("Stratégie", "Récolte, construis, découvre\net programme toute une civilisation.",
		RtsArt.texture("buildings", "hotel_de_ville"), UiTheme.ACCENT, cb.bind("rts")))
	var hero := AtlasTexture.new()
	hero.atlas = load("res://assets/sprites/gloupon.png")
	hero.region = Rect2(0, 576, 192, 192)
	cards.add_child(card("Jeu de rôle", "Explore le monde des Gloupons,
bats des monstres et programme
ton héros.",
		hero, Color("ab47bc"), cb.bind("rpg")))
	return cards


## Grande carte cliquable : image, titre, explication.
static func card(title: String, desc: String, art: Texture2D, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(230, 250)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", UiTheme.box(col.darkened(0.55), 14, 10, col.darkened(0.2)))
	b.add_theme_stylebox_override("hover", UiTheme.box(col.darkened(0.4), 14, 10, col))
	b.add_theme_stylebox_override("pressed", UiTheme.box(col.darkened(0.3), 14, 10, col.lightened(0.2)))
	b.pressed.connect(cb)
	var cv := UiTheme.vbox(6)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cv)
	cv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cv.offset_left = 12
	cv.offset_right = -12
	cv.offset_top = 12
	cv.offset_bottom = -12
	var pic := TextureRect.new()
	pic.texture = art
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(pic)
	var t := UiTheme.label(title, 26, Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(t)
	var d := UiTheme.label(desc, 14, UiTheme.TEXT_DIM.lightened(0.2))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(d)
	return b
