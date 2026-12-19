class_name MirrorView
extends Control
## Affiche, chez le maitre, l'ecran d'un eleve tel qu'il le voit :
## l'ecran de l'eleve est reconstruit dans un SubViewport (1280x720, la meme taille
## logique que chez l'eleve), puis affiche en reduction avec son pointeur de souris.

signal clicked(key: String)

const BASE := Vector2(1280, 720)
var base := BASE                  # taille logique de l'ecran de l'eleve (sa fenetre peut etre plus large ou plus haute)

var key := ""
var live := false             # true = rafraichi a chaque image (vue agrandie)
var vp: SubViewport
var screen: StudentScreen
var rpg: RpgScreen = null         # vue agrandie d'un eleve en Jeu de role : son ecran RPG en direct
var rts: RtsScreen = null         # vue agrandie d'un eleve en Strategie : sa partie, vue comme lui
var _rts_solo := false            # rts montre la partie seule de l'eleve (sinon la partie de la classe)
var _rts_info: Variant = null     # partie affichee (une nouvelle partie : on recommence)
var _rts_followed := false
var _rts_beat := 0.0
var tex: TextureRect
var overlay: Control
var _t := 0.0


func setup(p_key: String, p_live: bool) -> void:
	key = p_key
	live = p_live


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	vp = SubViewport.new()
	vp.size = Vector2i(BASE)
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_ONCE
	add_child(vp)
	screen = StudentScreen.new()
	screen.mirror_key = key
	vp.add_child(screen)
	tex = TextureRect.new()
	tex.texture = vp.get_texture()
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(tex)
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	Net.ui_changed.connect(_on_ui_changed)
	Net.lobby_changed.connect(overlay.queue_redraw)
	Net.rts_started.connect(_on_ui_changed.bind(key))
	Net.rts_ended.connect(_on_ui_changed.bind(key))
	_check_mode()


func _on_ui_changed(k: String) -> void:
	if k == key:
		_check_mode()
		overlay.queue_redraw()


func _in_rpg() -> bool:
	return str(Net.ui_states.get(key, {}).get("scr", "")) == "rpg"


func _in_rts() -> bool:
	return str(Net.ui_states.get(key, {}).get("scr", "")) == "rts"


func _st() -> Dictionary:
	return Net.ui_states.get(key, {})


## Partie de la classe (sur le serveur), ou partie seule lancee par l'eleve (il nous l'envoie).
func _rts_visible() -> bool:
	if not _in_rts():
		return false
	if bool(_st().get("solo", false)):
		return bool(_st().get("on", false))
	return not Net.rts.is_empty()


func _exit_tree() -> void:
	_rts_close()


func _rts_close() -> void:
	if rts == null:
		return
	if _rts_solo:
		Net.rts_solo_unwatch(key)
	elif _rts_followed:
		Net.master_cmd("m_rts_ctl", ["follow", -1.0])
	rts.queue_free()
	rts = null


## L'eleve entre / sort du Jeu de role ou de la Strategie : on remplace l'ecran reconstruit.
func _check_mode() -> void:
	var vs: Variant = _st().get("vs")
	if vs is Vector2 and (vs as Vector2).x >= 320 and (vs as Vector2).y >= 200 and not (vs as Vector2).is_equal_approx(base):
		base = (vs as Vector2).round()
		vp.size = Vector2i(base)
	var on := _in_rpg()
	screen.visible = not on and not _in_rts()
	if not live:
		return
	var want_rts := _rts_visible()
	var solo := bool(_st().get("solo", false))
	if rts != null and (not want_rts or solo != _rts_solo):
		_rts_close()
	if want_rts and rts == null:
		rts = RtsScreen.new()
		rts.visible = false   # montre quand la partie arrive
		_rts_solo = solo
		_rts_info = null
		_rts_followed = false
		_rts_beat = 5.0
		if solo:
			rts.mirror_key = key
			Net.rts_solo_watch(key)
		vp.add_child(rts)
	vp.gui_disable_input = rts == null   # strategie : le professeur peut cliquer (Programme, choix du programme...)
	if rts != null:
		rts.apply_mirror_state(_st())
	if on and rpg == null:
		rpg = RpgScreen.new()
		rpg.watch = true
		vp.add_child(rpg)
		Net.rpg_watch_start(key)
	elif not on and rpg != null:
		rpg.queue_free()
		rpg = null
	if rpg != null:
		rpg.apply_mirror_state(_st())


func _process(delta: float) -> void:
	if rts != null:
		var inf: Variant = rts._R().get("info")
		if inf != null and not is_same(inf, _rts_info):
			_rts_info = inf
			_rts_followed = false
			rts.visible = true
			rts.start_remote()
			rts.apply_mirror_state(_st())
		if _rts_solo:
			_rts_beat -= delta
			if _rts_beat <= 0.0:
				_rts_beat = 5.0
				Net.rts_solo_watch(key)   # rappel : l'eleve continue d'envoyer (il a pu se reconnecter)
		elif not _rts_followed and rts.remote:
			var nm := str(Net.lobby["students"].get(key, {}).get("name", ""))
			_rts_followed = nm != "" and rts.follow_name(nm)
	if not live:
		_t -= delta
		if _t <= 0.0 and is_visible_in_tree():
			_t = 0.3
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _gui_input(event: InputEvent) -> void:
	if live and rts != null and rts.visible and event is InputEventMouse:
		# clics et molette du professeur transmis a l'ecran de strategie (coordonnees de l'eleve)
		var r := _shown_rect()
		var ev := event.duplicate() as InputEventMouse
		var p := (ev.position - r.position) / r.size * base
		ev.position = p
		ev.global_position = p
		if ev is InputEventMouseMotion:
			(ev as InputEventMouseMotion).relative = (ev as InputEventMouseMotion).relative / r.size * base
		vp.push_input(ev, true)
		accept_event()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(key)


func _shown_rect() -> Rect2:
	var s := minf(size.x / base.x, size.y / base.y)
	var sz := base * s
	return Rect2((size - sz) * 0.5, sz)


func _draw_overlay() -> void:
	var st: Dictionary = Net.ui_states.get(key, {})
	var online: bool = Net.lobby["students"].get(key, {}).get("online", false)
	var r := _shown_rect()
	if not online:
		overlay.draw_rect(r, Color(0, 0, 0, 0.55))
		overlay.draw_string(ThemeDB.fallback_font, r.get_center() + Vector2(-50, 0), "déconnecté",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.8))
		return
	var rts_txt := ""
	if _in_rts() and not _rts_visible():
		rts_txt = "prépare sa partie" if bool(st.get("solo", false)) else "en attente de la partie"
	elif _in_rts() and not live:
		rts_txt = "clique pour regarder"
	if (_in_rpg() and not live) or rts_txt != "":
		overlay.draw_rect(r, Color(0.08, 0.12, 0.1, 1.0) if rts_txt == "" else Color(0.1, 0.1, 0.14, 1.0))
		var f := ThemeDB.fallback_font
		var fs := int(clampf(r.size.x / 14.0, 11.0, 22.0))
		for i in 2:
			var tx := (["Jeu de rôle", "clique pour regarder"] if rts_txt == "" else ["Stratégie", rts_txt])[i] as String
			var tw := f.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - i * 3).x
			overlay.draw_string(f, r.get_center() + Vector2(-tw * 0.5, i * (fs + 4)), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - i * 3,
				Color(0.85, 1.0, 0.85) if i == 0 else Color(1, 1, 1, 0.6))
		return
	if not st.has("m"):
		return
	var m: Vector2 = st["m"]
	var p := r.position + m / base * r.size
	var sc := clampf(r.size.x / 640.0, 0.6, 1.4)
	var pts := PackedVector2Array([p, p + Vector2(0, 18) * sc, p + Vector2(5, 14) * sc,
		p + Vector2(9, 22) * sc, p + Vector2(12, 21) * sc, p + Vector2(8, 13) * sc, p + Vector2(14, 13) * sc])
	overlay.draw_colored_polygon(pts, Color.WHITE)
	pts.append(p)
	overlay.draw_polyline(pts, Color.BLACK, 1.5)
	var dt := str(st.get("drag", ""))
	if dt != "":
		var f := ThemeDB.fallback_font
		var fs := int(12 * sc)
		var tw := f.get_string_size(dt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var box := Rect2(p + Vector2(14, 8) * sc, Vector2(tw + 12, fs + 8))
		overlay.draw_rect(box, Color(0.3, 0.6, 1.0, 0.9))
		overlay.draw_string(f, box.position + Vector2(6, fs + 2), dt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
