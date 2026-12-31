extends CanvasLayer
## Fenetre par-dessus tout, avec un seul bouton : le serveur ne repond plus, ou le jeu n'est pas a jour. Le jeu est en pause derriere.

var _head: Label
var _text: Label


## remplacer : si une fenetre est deja ouverte, elle dit maintenant ceci (son bouton reste le meme).
static func show_box(parent: Node, title: String, text: String, button: String, action: Callable, remplacer := false) -> void:
	var ouverte := parent.get_tree().get_first_node_in_group("server_lost")
	if ouverte != null:   # une seule a la fois
		if remplacer:
			ouverte._head.text = title
			ouverte._text.text = text
		return
	var box := new()
	box.add_to_group("server_lost")
	parent.add_child(box)
	box._open(title, text, button, action)


## Ferme la fenetre, si elle est ouverte, sans faire ce que dit son bouton.
static func fermer(tree: SceneTree) -> void:
	var ouverte := tree.get_first_node_in_group("server_lost")
	if ouverte != null:
		tree.paused = false
		ouverte.remove_from_group("server_lost")
		ouverte.queue_free()


func _open(title: String, text: String, button: String, action: Callable) -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	for w in get_tree().root.find_children("*", "Window", true, false):   # les boites de dialogue passeraient devant
		if (w as Window).visible:
			(w as Window).hide()
	Input.set_custom_mouse_cursor(null)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.theme = UiTheme.get_theme()
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := UiTheme.panel(UiTheme.PANEL, 24)
	center.add_child(p)
	var v := UiTheme.vbox(18)
	p.add_child(v)
	_head = UiTheme.label(title, 26, UiTheme.WARN)
	var head := _head
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	_text = UiTheme.label(text, 17)
	var l := _text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 440
	v.add_child(l)
	var b := UiTheme.button(button, func() -> void:
		get_tree().paused = false
		queue_free()
		action.call(), UiTheme.ACCENT)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(220, 48)
	v.add_child(b)
	b.focus_mode = Control.FOCUS_ALL
	b.grab_focus()
