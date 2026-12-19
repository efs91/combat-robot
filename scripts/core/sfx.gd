extends Node
## Sons et musique (autoload "Sfx").
##  Sfx.play("hit")            : effet sonore (res://assets/sfx/hit.ogg), hauteur un peu variee
##  Sfx.music("music_rts")     : musique en boucle ("" = silence)
##  Sfx.music("music_x", 2.0)  : idem, avec un fondu enchaine de 2 s
## Chaque bouton du jeu fait un petit clic automatiquement.
## Reglages (son / musique) gardes dans user://son.cfg.

const DIR := "res://assets/sfx/"
const CFG := "user://son.cfg"
const VOICES := 14

var sound_on := true
var music_on := true
var _players: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _music_old: AudioStreamPlayer   # musique qui s'efface pendant un fondu
var _fade: Tween
const MUSIC_DB := -14.0
var _music_name := ""
var _cache := {}
var _last := {}          # nom -> heure du dernier son (evite les rafales)
var _cfg := ConfigFile.new()
var music_vol := 1.0     # volume de la musique (0..1)
var sound_vol := 1.0     # volume des effets (0..1)
var _panel: PanelContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cfg.load(CFG)
	sound_on = bool(_cfg.get_value("son", "effets", true))
	music_on = bool(_cfg.get_value("son", "musique", true))
	music_vol = clampf(float(_cfg.get_value("son", "vol_musique", 1.0)), 0.0, 1.0)
	sound_vol = clampf(float(_cfg.get_value("son", "vol_effets", 1.0)), 0.0, 1.0)
	_bus("Musique")
	_bus("Effets")
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Effets"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = MUSIC_DB
	_music.bus = "Musique"
	add_child(_music)
	_music_old = AudioStreamPlayer.new()
	_music_old.bus = "Musique"
	add_child(_music_old)
	get_tree().node_added.connect(_on_node_added)
	_apply_volumes()
	if not _headless():
		_build_button.call_deferred()


func _bus(n: String) -> void:
	if AudioServer.get_bus_index(n) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, n)
	AudioServer.set_bus_send(i, "Master")


func _apply_volumes() -> void:
	for pair in [["Musique", music_vol], ["Effets", sound_vol]]:
		var i := AudioServer.get_bus_index(str(pair[0]))
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(float(pair[1]), 0.0001)))
			AudioServer.set_bus_mute(i, float(pair[1]) <= 0.001)


func set_volumes(m: float, e: float) -> void:
	music_vol = clampf(m, 0.0, 1.0)
	sound_vol = clampf(e, 0.0, 1.0)
	_cfg.set_value("son", "vol_musique", music_vol)
	_cfg.set_value("son", "vol_effets", sound_vol)
	_cfg.save(CFG)
	_apply_volumes()


## Petit bouton « Son » (haut-parleur dessine) en bas a droite, partout dans le jeu : volume de la musique et des effets.
func _build_button() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	var b := Button.new()
	b.text = "Son"
	b.icon = _speaker_icon()
	b.tooltip_text = "Son : musique et effets"
	b.focus_mode = Control.FOCUS_NONE
	b.modulate = Color(1, 1, 1, 0.85)
	b.custom_minimum_size = Vector2(70, 30)
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = -76
	b.offset_top = -36
	b.offset_right = -6
	b.offset_bottom = -6
	layer.add_child(b)
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_panel.offset_left = -290
	_panel.offset_top = -150
	_panel.offset_right = -6
	_panel.offset_bottom = -42
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.15, 0.19, 0.96)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(_panel)
	var v := VBoxContainer.new()
	_panel.add_child(v)
	var sliders: Array = []
	for row in [["Musique", music_vol], ["Effets", sound_vol]]:
		var h := HBoxContainer.new()
		v.add_child(h)
		var l := Label.new()
		l.text = str(row[0])
		l.custom_minimum_size.x = 100
		h.add_child(l)
		var s := HSlider.new()
		s.min_value = 0
		s.max_value = 100
		s.step = 5
		s.value = float(row[1]) * 100.0
		s.custom_minimum_size.x = 150
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.focus_mode = Control.FOCUS_NONE
		h.add_child(s)
		sliders.append(s)
	for s in sliders:
		(s as HSlider).value_changed.connect(func(_v: float) -> void:
			set_volumes((sliders[0] as HSlider).value / 100.0, (sliders[1] as HSlider).value / 100.0))
	b.pressed.connect(func() -> void: _panel.visible = not _panel.visible)


## Haut-parleur blanc avec deux ondes, dessine pixel par pixel (les emojis ne s'affichent pas dans le navigateur).
static func _speaker_icon() -> ImageTexture:
	var n := 20
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var fy := absf(y + 0.5 - n / 2.0)
			var on := false
			if x >= 2 and x <= 5 and fy <= 3.0:
				on = true   # caisse
			elif x >= 5 and x <= 10 and fy <= 3.0 + (x - 5) * 1.2:
				on = true   # pavillon
			else:
				var d := Vector2(x + 0.5 - 9.0, y + 0.5 - n / 2.0)
				var r := d.length()
				if d.x > 0 and absf(d.angle()) < 0.8 and (absf(r - 5.5) < 0.9 or absf(r - 8.5) < 0.9):
					on = true   # ondes
			if on:
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)


func _headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Petit clic sur tous les boutons (sauf ceux qui ont la meta "no_click").
func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("no_click"):
		(n as BaseButton).pressed.connect(func() -> void: play("ui_click", -6.0, 0.04))


func _stream(name: String) -> AudioStream:
	if not _cache.has(name):
		var path := DIR + name + ".ogg"
		_cache[name] = load(path) if ResourceLoader.exists(path) else null
	return _cache[name]


## vol : en dB ; pitch_var : variation de hauteur au hasard ; gap : temps mini entre deux fois le meme son.
func play(name: String, vol: float = 0.0, pitch_var: float = 0.08, gap: float = 0.06) -> void:
	if not sound_on or _headless():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(name, -10.0)) < gap:
		return
	var st := _stream(name)
	if st == null:
		return
	_last[name] = now
	var best: AudioStreamPlayer = null
	for p in _players:
		if not p.playing:
			best = p
			break
	if best == null:
		best = _players[0]
		_players.push_back(_players.pop_front())
	best.stream = st
	best.volume_db = vol
	best.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	best.play()


func music(name: String, fade: float = 0.0) -> void:
	if name == _music_name and (_music.playing or not music_on):
		return
	_music_name = name
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_music_old.stop()
	if fade <= 0.0 or not _music.playing:
		_music.stop()
	if name == "" or not music_on or _headless():
		_music.stop()
		return
	var st := _stream(name)
	if st == null:
		_music.stop()
		return
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	if fade > 0.0 and _music.playing:
		# fondu enchaine : l'ancienne baisse pendant que la nouvelle monte
		var old := _music
		_music = _music_old
		_music_old = old
		_music.stream = st
		_music.volume_linear = 0.0
		_music.play()
		_fade = create_tween().set_parallel(true)
		_fade.tween_property(_music, "volume_linear", db_to_linear(MUSIC_DB), fade)
		_fade.tween_property(_music_old, "volume_linear", 0.0, fade)
		_fade.chain().tween_callback(_music_old.stop)
		return
	_music.volume_db = MUSIC_DB
	_music.stream = st
	_music.play()


func set_sound(on: bool) -> void:
	sound_on = on
	_cfg.set_value("son", "effets", on)
	_cfg.save(CFG)


func set_music(on: bool) -> void:
	music_on = on
	_cfg.set_value("son", "musique", on)
	_cfg.save(CFG)
	var nm := _music_name
	_music_name = ""
	if on:
		music(nm)
	else:
		_music.stop()
		_music_old.stop()
		_music_name = nm
