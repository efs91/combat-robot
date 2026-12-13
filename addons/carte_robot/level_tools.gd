@tool
extends EditorPlugin

const OBJECT := preload("res://levels/objet.tscn")
const LABELS := ["Section de piste", "Mur", "Départ", "Arrivée", "Rocher", "Fosse",
	"Balise", "Zone de soin", "Base d'équipe", "Apparition"]

var _menu: MenuButton


func _enter_tree() -> void:
	_menu = MenuButton.new()
	_menu.text = "Ajouter à la carte"
	_menu.tooltip_text = "Place un élément modifiable sur la carte ouverte."
	for kind in LABELS.size():
		_menu.get_popup().add_item(LABELS[kind], kind)
	_menu.get_popup().id_pressed.connect(_add_marker)
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU, _menu)
	scene_changed.connect(_refresh)
	_refresh(EditorInterface.get_edited_scene_root())


func _exit_tree() -> void:
	scene_changed.disconnect(_refresh)
	remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU, _menu)
	_menu.queue_free()


func _refresh(root: Node) -> void:
	_menu.visible = root is LevelLayout


func _add_marker(kind: int) -> void:
	var root := EditorInterface.get_edited_scene_root() as LevelLayout
	if root == null:
		return
	var selection := EditorInterface.get_selection()
	var nodes := selection.get_selected_nodes()
	var pos := Vector2(500, 500)
	if not nodes.is_empty() and nodes[0] is LevelMarker:
		pos = nodes[0].position + Vector2.ONE * LevelLayout.GRID
	var marker := OBJECT.instantiate() as LevelMarker
	marker.name = LABELS[kind]
	marker.kind = kind as LevelMarker.Kind
	marker.position = pos.snapped(Vector2.ONE * LevelLayout.GRID)
	if kind == LevelMarker.Kind.TRACK:
		marker.extent = Vector2(250, 150)
	elif kind == LevelMarker.Kind.FINISH or kind == LevelMarker.Kind.CHECKPOINT:
		marker.extent = Vector2(35, 150)
	elif kind == LevelMarker.Kind.WALL or kind == LevelMarker.Kind.HOLE:
		marker.extent = Vector2(50, 100)
	var history := get_undo_redo()
	history.create_action("Ajouter " + LABELS[kind], UndoRedo.MERGE_DISABLE, root)
	history.add_do_method(root, "add_child", marker, true)
	history.add_do_property(marker, "owner", root)
	history.add_do_reference(marker)
	history.add_undo_method(root, "remove_child", marker)
	history.commit_action()
	selection.clear()
	selection.add_node(marker)
