extends Control
## Menu principal : choisir son role, puis afficher l'ecran correspondant.
## Ligne de commande (serveur dedie, sans fenetre) :
##   godot --headless --path . -- --server [--code=prof]

const SETTINGS := "user://reglages.cfg"

var screen: Control = null
var menu: Control
var name_edit: LineEdit
var addr_edit: LineEdit
var code_edit: LineEdit
var status: Label
var _cfg := ConfigFile.new()


func _ready() -> void:
	theme = UiTheme.get_theme()
	_cfg.load(SETTINGS)
	Net.connected_ok.connect(_on_connected)
	Net.connection_failed.connect(_on_failed)
	Net.disconnected.connect(_on_disconnected)
	var args := OS.get_cmdline_user_args()
	if args.has("--server"):
		_start_dedicated(args)
		return
	_build_menu()


func _start_dedicated(args: PackedStringArray) -> void:
	var code := "prof"
	for a in args:
		if a.begins_with("--code="):
			code = a.substr(7)
	# --no-web : pas de serveur web integre (en Docker, c'est Caddy qui sert le jeu)
	var err := Net.host(code, false, not args.has("--no-web"))
	var l := UiTheme.label("", 18)
	add_child(l)
	if err != OK:
		l.text = "Erreur : impossible d'ouvrir le port %d" % Net.WS_PORT
		printerr(l.text)
		return
	l.text = "Serveur dédié actif - port %d - code maître : %s" % [Net.WS_PORT, code]
	print(l.text)
	print("Adresses : ", Net.local_addresses())


func _build_menu() -> void:
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(center)
	var p := UiTheme.panel(UiTheme.PANEL, 24)
	p.custom_minimum_size.x = 620
	center.add_child(p)
	var v := UiTheme.vbox(10)
	p.add_child(v)
	var portrait := TextureRect.new()
	portrait.texture = load("res://assets/sprites/gloupon_portrait.png")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(0, 110)
	v.add_child(portrait)
	var title := UiTheme.label("Robot Combat", 40, UiTheme.WARN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := UiTheme.label("Programme ton robot avec des blocs, puis affronte la classe !", 16, UiTheme.TEXT_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(HSeparator.new())

	name_edit = _field(v, "Ton prénom (ou celui de ton équipe)", _cfg.get_value("menu", "name", ""))
	name_edit.max_length = 24
	var default_addr := "127.0.0.1"
	if OS.has_feature("web"):
		# - Page servie par le PC du maitre (port 8080) : ws://adresse:9080
		# - Page servie par le VPS (Docker + Caddy) : meme site, chemin /ws
		#   (wss:// en https, obligatoire pour le navigateur)
		var host = JavaScriptBridge.eval("window.location.host", true)
		var proto = JavaScriptBridge.eval("window.location.protocol", true)
		var port = JavaScriptBridge.eval("window.location.port", true)
		if host is String and host != "":
			if str(port) == str(Net.HTTP_PORT):
				default_addr = str(host).get_slice(":", 0)
			else:
				default_addr = ("wss://" if proto == "https:" else "ws://") + str(host) + "/ws"
	addr_edit = _field(v, "Adresse du serveur (PC du maître)", _cfg.get_value("menu", "addr", default_addr) if not OS.has_feature("web") else default_addr)

	var b1 := UiTheme.button("Rejoindre la classe (élève)", _join_student, UiTheme.GOOD)
	b1.add_theme_font_size_override("font_size", 20)
	v.add_child(b1)
	var b2 := UiTheme.button("Jouer seul (hors ligne)", _offline, UiTheme.PANEL_LIGHT)
	v.add_child(b2)

	v.add_child(HSeparator.new())
	v.add_child(UiTheme.label("Espace maître", 17, UiTheme.WARN))
	code_edit = _field(v, "Code maître", "")
	code_edit.secret = true
	code_edit.placeholder_text = "prof"
	var h := UiTheme.hbox(8)
	v.add_child(h)
	if not OS.has_feature("web"):
		var bh := UiTheme.button("Héberger la classe (ce PC)", _host, UiTheme.ACCENT)
		bh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(bh)
	var bm := UiTheme.button("Rejoindre en maître", _join_master, UiTheme.ACCENT.darkened(0.3))
	bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(bm)
	status = UiTheme.label("", 15, UiTheme.BAD.lightened(0.3))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(status)
	name_edit.text_submitted.connect(func(_t: String) -> void: _join_student())


func _field(parent: Control, label: String, value: String) -> LineEdit:
	parent.add_child(UiTheme.label(label, 14, UiTheme.TEXT_DIM))
	var le := LineEdit.new()
	le.text = value
	le.add_theme_font_size_override("font_size", 18)
	parent.add_child(le)
	return le


func _save_menu() -> void:
	_cfg.set_value("menu", "name", name_edit.text.strip_edges())
	_cfg.set_value("menu", "addr", addr_edit.text.strip_edges())
	_cfg.save(SETTINGS)


func _player_name() -> String:
	var n := name_edit.text.strip_edges()
	if n == "":
		status.text = "Écris d'abord ton prénom."
	return n


func _join_student() -> void:
	var n := _player_name()
	if n == "":
		return
	_save_menu()
	status.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	status.text = "Connexion..."
	var err := Net.join(addr_edit.text, n, false, "", StudentScreen.load_saved_program(n))
	if err != OK:
		_on_failed("Adresse invalide.")


func _join_master() -> void:
	_save_menu()
	status.text = "Connexion..."
	var code := code_edit.text if code_edit.text != "" else "prof"
	var err := Net.join(addr_edit.text, "maitre", true, code, [])
	if err != OK:
		_on_failed("Adresse invalide.")


func _host() -> void:
	_save_menu()
	var code := code_edit.text if code_edit.text != "" else "prof"
	var err := Net.host(code, true)
	if err != OK:
		_on_failed("Impossible d'ouvrir le port %d (un autre serveur tourne déjà ?)" % Net.WS_PORT)


func _offline() -> void:
	var n := _player_name()
	if n == "":
		return
	_save_menu()
	Net.start_offline(n, StudentScreen.load_saved_program(n))


func _on_connected() -> void:
	if Net.role == "server":
		return
	if menu != null:
		menu.visible = false
	if screen != null:
		screen.queue_free()
	if Net.role == "master":
		screen = MasterScreen.new()
	else:
		screen = StudentScreen.new()
	screen.connect("quit_requested", _quit_to_menu)
	add_child(screen)


func _quit_to_menu() -> void:
	Net.reset()
	_back_to_menu("")


func _back_to_menu(msg: String) -> void:
	if screen != null:
		screen.queue_free()
		screen = null
	if menu != null:
		menu.visible = true
		status.add_theme_color_override("font_color", UiTheme.BAD.lightened(0.3))
		status.text = msg


func _on_failed(msg: String) -> void:
	if status != null:
		status.add_theme_color_override("font_color", UiTheme.BAD.lightened(0.3))
		status.text = msg


func _on_disconnected(msg: String) -> void:
	_back_to_menu(msg)
