extends Node
## Sons et musique (autoload "Sfx").
##  Sfx.play("hit")            : effet sonore (res://assets/sfx/hit.ogg), hauteur un peu variee
##  Sfx.music("music_rts")     : musique en boucle ("" = silence)
## Chaque bouton du jeu fait un petit clic automatiquement.
## Reglages (son / musique) gardes dans user://son.cfg.

const DIR := "res://assets/sfx/"
const CFG := "user://son.cfg"
const VOICES := 14

var sound_on := true
var music_on := true
var _players: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _music_name := ""
var _cache := {}
var _last := {}          # nom -> heure du dernier son (evite les rafales)
var _cfg := ConfigFile.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cfg.load(CFG)
	sound_on = bool(_cfg.get_value("son", "effets", true))
	music_on = bool(_cfg.get_value("son", "musique", true))
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -14.0
	add_child(_music)
	get_tree().node_added.connect(_on_node_added)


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


func music(name: String) -> void:
	if name == _music_name and (_music.playing or not music_on):
		return
	_music_name = name
	_music.stop()
	if name == "" or not music_on or _headless():
		return
	var st := _stream(name)
	if st == null:
		return
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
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
		_music_name = nm
