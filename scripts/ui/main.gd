extends Control
## Menu principal : choisir son role, puis afficher l'ecran correspondant.
## Ligne de commande (serveur dedie, sans fenetre) :
##   godot --headless --path . -- --server [--code=prof]

const SETTINGS := "user://reglages.cfg"
const ONLINE_URL := "wss://combat-robot.efs91.fr/ws"

var screen: Control = null
var menu: Control
var name_edit: LineEdit
var addr_edit: LineEdit
var code_edit: LineEdit
var status: Label
var account_screen: AccountScreen = null
var _cfg := ConfigFile.new()
var _guest := false   # partie en invite lancee depuis l'ecran des comptes


func _ready() -> void:
	theme = UiTheme.get_theme()
	_cfg.load(SETTINGS)
	Net.connected_ok.connect(_on_connected)
	Net.connection_failed.connect(_on_failed)
	Net.disconnected.connect(_on_disconnected)
	Net.left_class.connect(_on_left_class)
	var args := OS.get_cmdline_user_args()
	if args.has("--server"):
		_start_dedicated(args)
		return
	_build_menu()
	# Jeu en ligne (site du VPS) : on commence directement par le compte
	if OS.has_feature("web") and _online_address() != "":
		_open_account(_online_address())


## Adresse du serveur en ligne quand la page vient du VPS ("" si page servie par le PC du maitre).
func _online_address() -> String:
	if not OS.has_feature("web"):
		return ONLINE_URL
	var host = JavaScriptBridge.eval("window.location.host", true)
	var proto = JavaScriptBridge.eval("window.location.protocol", true)
	var port = JavaScriptBridge.eval("window.location.port", true)
	if not host is String or host == "" or str(port) == str(Net.HTTP_PORT):
		return ""
	return ("wss://" if proto == "https:" else "ws://") + str(host) + "/ws"


func _open_account(addr: String) -> void:
	if menu != null:
		menu.visible = false
	if account_screen == null:
		account_screen = AccountScreen.new()
		account_screen.address = addr
		account_screen.back_requested.connect(_account_back)
		account_screen.guest_requested.connect(_guest_play)
		add_child(account_screen)
	else:
		account_screen.visible = true
		account_screen.connect_server()


## Mode invite : pas de compte, pas de groupe, on joue seul sur cet appareil.
func _guest_play() -> void:
	Net.reset()
	_guest = true
	if account_screen != null:
		account_screen.visible = false
	Net.start_offline("Invité", StudentScreen.load_saved_program("Invité"))


func _account_back() -> void:
	Net.reset()
	if account_screen != null:
		account_screen.queue_free()
		account_screen = null
	_back_to_menu("")


func _start_dedicated(args: PackedStringArray) -> void:
	var code := "prof"
	for a in args:
		if a.begins_with("--code="):
			code = a.substr(7)
	# --no-web : pas de serveur web integre (en Docker, c'est Caddy qui sert le jeu)
	# BIND_ADDRESS=127.0.0.1 : n'ecoute qu'en local (seul Apache peut joindre le serveur)
	var bind := OS.get_environment("BIND_ADDRESS") if OS.get_environment("BIND_ADDRESS") != "" else "*"
	var err := Net.host(code, false, not args.has("--no-web"), bind)
	if err == OK and not args.has("--no-accounts"):
		var data_dir := "user://"
		for a in args:
			if a.begins_with("--data="):
				data_dir = a.substr(7)
		if OS.get_environment("DATA_DIR") != "":
			data_dir = OS.get_environment("DATA_DIR")
		Net.enable_accounts(data_dir)
	var l := UiTheme.label("", 18)
	add_child(l)
	if err != OK:
		l.text = "Erreur : impossible d'ouvrir le port %d" % Net.WS_PORT
		printerr(l.text)
		return
	l.text = "Serveur dédié actif - port %d - code professeur : %s" % [Net.WS_PORT, code]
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
	var title := UiTheme.label("Combat Robot", 40, UiTheme.WARN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var by := UiTheme.label("By EFS91 Studio", 15, UiTheme.TEXT_DIM)
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(by)
	var sub := UiTheme.label("Programme ton robot avec des blocs, puis affronte les autres !", 16, UiTheme.TEXT_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(HSeparator.new())

	name_edit = _field(v, "Ton prénom", _cfg.get_value("menu", "name", ""))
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
	addr_edit = _field(v, "Adresse du serveur (PC du professeur)", _cfg.get_value("menu", "addr", default_addr) if not OS.has_feature("web") else default_addr)

	var b1 := UiTheme.button("Rejoindre le groupe (élève)", _join_student, UiTheme.GOOD)
	b1.add_theme_font_size_override("font_size", 20)
	v.add_child(b1)
	var b2 := UiTheme.button("Jouer seul (hors ligne)", _offline, UiTheme.PANEL_LIGHT)
	v.add_child(b2)
	if _online_address() != "":
		var b3 := UiTheme.button("Mon compte en ligne (groupes)", func() -> void: _open_account(_online_address()), UiTheme.WARN.darkened(0.3))
		v.add_child(b3)
	var b4 := UiTheme.button("Stratégie : bâtis ta civilisation", _open_rts, UiTheme.ACCENT.darkened(0.15))
	b4.tooltip_text = "Mode stratégie (hors ligne) : récolte, construis, recherche et programme tes habitants"
	v.add_child(b4)

	v.add_child(HSeparator.new())
	v.add_child(UiTheme.label("Espace professeur", 17, UiTheme.WARN))
	code_edit = _field(v, "Code professeur", "")
	code_edit.secret = true
	code_edit.placeholder_text = "prof"
	var h := UiTheme.hbox(8)
	v.add_child(h)
	if not OS.has_feature("web"):
		var bh := UiTheme.button("Héberger le groupe (ce PC)", _host, UiTheme.ACCENT)
		bh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(bh)
	var bm := UiTheme.button("Rejoindre en professeur", _join_master, UiTheme.ACCENT.darkened(0.3))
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


## Mode strategie (RTS), hors ligne.
func _open_rts() -> void:
	if menu != null:
		menu.visible = false
	var rts := RtsScreen.new()
	rts.quit_requested.connect(func() -> void:
		rts.queue_free()
		if menu != null:
			menu.visible = true)
	add_child(rts)


func _on_connected() -> void:
	if Net.role == "server":
		return
	if menu != null:
		menu.visible = false
	if account_screen != null:
		account_screen.visible = false
	if screen != null:
		screen.queue_free()
	if Net.role == "master":
		screen = MasterScreen.new()
	else:
		screen = StudentScreen.new()
	screen.connect("quit_requested", _quit_to_menu)
	add_child(screen)


func _quit_to_menu() -> void:
	if _guest and account_screen != null:
		_guest = false
		Net.reset()
		_close_screen()
		account_screen.visible = true
		account_screen.connect_server()
		return
	if account_screen != null and not Net.account.is_empty():
		# mode comptes : retour a la liste des classes
		Net.exit_class()
		_close_screen()
		account_screen.visible = true
		account_screen.connect_server()
		return
	Net.reset()
	_back_to_menu("")


func _close_screen() -> void:
	if screen != null:
		screen.queue_free()
		screen = null


func _on_left_class(msg: String) -> void:
	_close_screen()
	if account_screen != null:
		account_screen.visible = true
		account_screen.connect_server()
		account_screen.show_message(msg)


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
	if account_screen != null:
		_close_screen()
		account_screen.visible = true
		account_screen.connect_server()
		account_screen.show_message(msg)
		return
	_back_to_menu(msg)
