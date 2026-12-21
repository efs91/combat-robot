extends RpgScreen


func _ready() -> void:
	solo_save_dir = "user://rpg/grandes_routes"
	quit_requested.connect(func() -> void: get_tree().quit())
	super._ready()
