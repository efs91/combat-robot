extends Control
## Menu principal : choisir son role, puis afficher l'ecran correspondant.
## Ligne de commande (serveur dedie, sans fenetre) :
##   godot --headless --path . -- --server [--code=...]

const ServerLost := preload("res://scripts/ui/server_lost.gd")
const Maintenance := preload("res://scripts/net/maintenance.gd")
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
var _free: Control = null   # jeu de role ou strategie, lance depuis le compte (sans classe)
var _maintenance: Maintenance   # une mise a jour du serveur est en cours
var _version_refusee := false   # le serveur attend une version plus recente du jeu
var _guest := false   # partie en invite lancee depuis l'ecran des comptes


func _ready() -> void:
	theme = UiTheme.get_theme()
	_cfg.load(SETTINGS)
	Net.connected_ok.connect(_on_connected)
	Net.connection_failed.connect(_on_failed)
	Net.disconnected.connect(_on_disconnected)
	Net.outdated.connect(_on_outdated)
	Net.replaced.connect(func() -> void: _reload_box("Personnage déjà en jeu",
		"Ton personnage vient d'entrer en jeu dans une autre fenêtre.", "pour le reprendre ici"))
	Net.left_class.connect(_on_left_class)
	_maintenance = Maintenance.new()
	_maintenance.jeu = "rc"
	_maintenance.montrer = _en_maintenance
	_maintenance.finie.connect(_apres_maintenance)
	add_child(_maintenance)
	Net.rust.absent.connect(_maintenance.voir)
	Net.rust.entre.connect(_maintenance.oublier)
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
		account_screen.free_play_requested.connect(_free_play)
		account_screen.rpg_ready.connect(_play_rpg)
		add_child(account_screen)
	else:
		account_screen.visible = true
		account_screen.revenir()


## Mode invite : pas de compte, pas de groupe, on joue seul sur cet appareil.
func _guest_play() -> void:
	Net.reset()
	_guest = true
	if account_screen != null:
		account_screen.visible = false
	Net.offline_mode = ""
	Net.start_offline("Invité", StudentScreen.load_saved_program("Invité"))


## Compte connecte, sans professeur : course et combat en solo, strategie en solo,
## Jeu de role dans le monde principal du serveur (la connexion au compte est gardee), ou d'un autre s'il y a le choix.
func _free_play(mode: String) -> void:
	var nm := str(Net.account.get("name", "Joueur"))
	match mode:
		"rpg":
			account_screen.choisir_serveur()
		"rts":
			account_screen.visible = false
			var rts := RtsScreen.new()
			rts.quit_requested.connect(func() -> void:
				rts.queue_free()
				account_screen.visible = true
				account_screen.connect_server()
				Sfx.music("music_menu"))
			add_child(rts)
			_free = rts
		_:
			# course / combat : partie locale (comme en invite), retour au compte ensuite
			Net.reset()
			_guest = true
			account_screen.visible = false
			Net.offline_mode = mode
			Net.start_offline(nm, StudentScreen.load_saved_program(nm))


func _play_rpg() -> void:
	account_screen.visible = false
	var rpg := RpgScreen.new()
	rpg.remote = true
	rpg.kind = "main"
	rpg.quit_requested.connect(func() -> void:
		rpg.queue_free()
		account_screen.visible = true
		account_screen.revenir()
		Sfx.music("music_menu"))
	add_child(rpg)
	_free = rpg


func _account_back() -> void:
	Net.reset()
	if account_screen != null:
		account_screen.queue_free()
		account_screen = null
	_back_to_menu("")


func _start_dedicated(args: PackedStringArray) -> void:
	var code := ""
	for a in args:
		if a.begins_with("--code="):
			code = a.substr(7)
	if code in ["", "prof", "changez-moi"]:   # connu de tout le monde : personne ne doit pouvoir devenir professeur avec
		code = Crypto.new().generate_random_bytes(16).hex_encode()
		print("Pas de vrai code professeur (MASTER_CODE) : aucun compte professeur ne peut être créé")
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
		var suivi := preload("res://scripts/net/suivi.gd").new()   # son état, pour le site de suivi
		suivi.dossier = data_dir.path_join("suivi")
		add_child(suivi)
	var l := UiTheme.label("", 18)
	add_child(l)
	if err != OK:
		l.text = "Erreur : impossible d'ouvrir le port %d" % Net.WS_PORT
		printerr(l.text)
		return
	l.text = "Serveur dédié actif - port %d" % Net.WS_PORT
	print(l.text)
	print("Adresses : ", Net.local_addresses())


func _build_menu() -> void:
	Sfx.music("music_menu")
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var p := UiTheme.panel(UiTheme.PANEL, 22)
	p.custom_minimum_size.x = 980
	center.add_child(p)
	var v := UiTheme.vbox(10)
	p.add_child(v)

	# en-tete
	var head := UiTheme.hbox(16)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(head)
	var portrait := TextureRect.new()
	portrait.texture = load("res://assets/sprites/gloupon_portrait.png")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(110, 88)
	head.add_child(portrait)
	var tv := UiTheme.vbox(0)
	head.add_child(tv)
	tv.add_child(UiTheme.label("Combat Robot", 40, UiTheme.WARN))
	tv.add_child(UiTheme.label("By EFS91 Studio", 15, UiTheme.TEXT_DIM))
	tv.add_child(UiTheme.label("Programme avec des blocs, puis affronte les autres !", 16, UiTheme.TEXT_DIM))

	var nh := UiTheme.hbox(10)
	v.add_child(nh)
	nh.add_child(UiTheme.label("Ton prénom", 16))
	name_edit = LineEdit.new()
	name_edit.text = _cfg.get_value("menu", "name", "")
	name_edit.max_length = 24
	name_edit.add_theme_font_size_override("font_size", 18)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(name_edit)

	# les 3 modes de jeu
	v.add_child(UiTheme.label("Choisis ton mode de jeu", 20, UiTheme.WARN))
	v.add_child(ModeMenu.cards_row(func(m: String) -> void:
		if m == "rts":
			_open_rts()
		elif m == "rpg":
			_open_rpg()
		else:
			_offline(m)))

	v.add_child(HSeparator.new())
	# en classe / professeur
	var bottom := UiTheme.hbox(20)
	v.add_child(bottom)
	var cl := UiTheme.vbox(8)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(cl)
	cl.add_child(UiTheme.label("En classe", 17, UiTheme.WARN))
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
	addr_edit = _field(cl, "Adresse du serveur (PC du professeur)", _cfg.get_value("menu", "addr", default_addr) if not OS.has_feature("web") else default_addr)
	var b1 := UiTheme.button("Rejoindre le groupe (élève)", _join_student, UiTheme.GOOD)
	b1.add_theme_font_size_override("font_size", 18)
	cl.add_child(b1)
	if _online_address() != "":
		var b3 := UiTheme.button("Mon compte en ligne (groupes)", func() -> void: _open_account(_online_address()), UiTheme.WARN.darkened(0.3))
		cl.add_child(b3)

	bottom.add_child(VSeparator.new())
	var pr := UiTheme.vbox(8)
	pr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(pr)
	pr.add_child(UiTheme.label("Espace professeur", 17, UiTheme.WARN))
	code_edit = _field(pr, "Code professeur", "")
	code_edit.secret = true
	code_edit.placeholder_text = "prof"
	if not OS.has_feature("web"):
		var bh := UiTheme.button("Héberger le groupe (ce PC)", _host, UiTheme.ACCENT)
		pr.add_child(bh)
	var bm := UiTheme.button("Rejoindre en professeur", _join_master, UiTheme.ACCENT.darkened(0.3))
	pr.add_child(bm)
	status = UiTheme.label("", 15, UiTheme.BAD.lightened(0.3))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(status)
	# son
	var sh := UiTheme.hbox(16)
	sh.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(sh)
	var cs := CheckButton.new()
	cs.text = "Bruitages"
	cs.button_pressed = Sfx.sound_on
	cs.focus_mode = Control.FOCUS_NONE
	cs.toggled.connect(func(on: bool) -> void: Sfx.set_sound(on))
	sh.add_child(cs)
	var cm := CheckButton.new()
	cm.text = "Musique"
	cm.button_pressed = Sfx.music_on
	cm.focus_mode = Control.FOCUS_NONE
	cm.toggled.connect(func(on: bool) -> void: Sfx.set_music(on))
	sh.add_child(cm)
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


## Jouer seul : "race" (Simple, la course) ou "combat".
func _offline(mode: String = "") -> void:
	var n := _player_name()
	if n == "":
		name_edit.grab_focus()
		return
	_save_menu()
	Net.offline_mode = mode
	Net.start_offline(n, StudentScreen.load_saved_program(n))


## Mode Jeu de role, en solo (le monde tourne dans le navigateur).
func _open_rpg() -> void:
	if menu != null:
		menu.visible = false
	var rpg := RpgScreen.new()
	rpg.quit_requested.connect(func() -> void:
		rpg.queue_free()
		if menu != null:
			menu.visible = true
			Sfx.music("music_menu"))
	add_child(rpg)


## Mode strategie (RTS), hors ligne.
func _open_rts() -> void:
	if menu != null:
		menu.visible = false
	var rts := RtsScreen.new()
	rts.quit_requested.connect(func() -> void:
		rts.queue_free()
		if menu != null:
			menu.visible = true
			Sfx.music("music_menu"))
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
		Sfx.music("music_menu")
		status.add_theme_color_override("font_color", UiTheme.BAD.lightened(0.3))
		status.text = msg


func _on_failed(msg: String) -> void:
	if status != null:
		status.add_theme_color_override("font_color", UiTheme.BAD.lightened(0.3))
		status.text = msg


func _on_disconnected(msg: String) -> void:
	if is_instance_valid(_free) and _free is RtsScreen:
		return   # partie locale : elle continue, on se reconnecte en la quittant
	if screen != null or is_instance_valid(_free):
		_reload_box("Le serveur ne répond plus", "La connexion au serveur est perdue.", "pour reprendre la partie")
		return
	_reconnect(msg)


## Le jeu de role ne peut plus entrer parce qu'une mise a jour est en cours : une fenetre en pleine partie, sinon un message sur la page du compte.
func _en_maintenance(titre: String, texte: String) -> void:
	if _version_refusee or is_instance_valid(_free) and _free is RpgScreen:
		_reload_box(titre, texte, "", true)
	elif account_screen != null and account_screen.is_visible_in_tree():
		account_screen.show_message(titre + "\n" + texte)
	else:
		_maintenance.oublier()   # il fait autre chose, sans le serveur


func _apres_maintenance() -> void:
	if _version_refusee or is_instance_valid(_free) and _free is RpgScreen:
		_reload_box("La mise à jour est terminée", "Tu peux reprendre la partie.", "pour jouer", true)
	elif account_screen != null and account_screen.is_visible_in_tree():
		account_screen.connect_server()


func _on_outdated() -> void:
	_version_refusee = true
	if await _maintenance.voir():
		return
	_version_refusee = false
	_reload_box("Nouvelle version du jeu", "Le serveur a été mis à jour, ta version du jeu est trop ancienne.", "pour la mettre à jour")


## Fenetre qui demande d'actualiser la page (hors navigateur : retour au menu).
func _reload_box(title: String, text: String, why: String, remplacer := false) -> void:
	if OS.has_feature("web"):
		ServerLost.show_box(self, title, "%s\nActualise la page %s." % [text, why] if why != "" else text, "Actualiser la page",
			func() -> void: JavaScriptBridge.eval("window.location.reload()", true), remplacer)
	else:
		ServerLost.show_box(self, title, text, "Retour au menu", func() -> void:
			if is_instance_valid(_free):
				_free.queue_free()
			if account_screen != null:
				account_screen.visible = false
			_maintenance.oublier()
			_version_refusee = false
			_back_to_menu(title), remplacer)


## Rien en cours : on se reconnecte tout seul.
func _reconnect(msg: String) -> void:
	if account_screen != null:
		_close_screen()
		account_screen.visible = true
		account_screen.connect_server()
		account_screen.show_message(msg)
		return
	_back_to_menu(msg)
