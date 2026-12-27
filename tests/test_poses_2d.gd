extends SceneTree
## Attaque du heros vers le haut et vers le bas, Fouineur de face et de dos (tools/poses_2d.py) :
## godot --headless --path . -s res://tests/test_poses_2d.gd [-- image.png pour voir le resultat, sans --headless]

const PORTE := "res://assets/rpg/porte/"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	await process_frame
	var taille := Vector2(4, 2) * RpgView.CELL
	check(RpgView.GLOUPON_ATTAQUE.get_size() == taille, "le heros : 4 poses de face et de dos")
	var manque: Array[String] = []
	var n := 0
	for f in ResourceLoader.list_directory(PORTE):
		if f.ends_with("_directions.png"):
			n += 1
			var p := PORTE + f.replace("_directions", "_attaque")
			if not ResourceLoader.exists(p) or (load(p) as Texture2D).get_size() != taille:
				manque.append(f)
	check(n >= 33 and manque.is_empty(), "les %d armes et vetements ont leur planche d'attaque %s" % [n, manque])
	var pet: Texture2D = load("res://assets/rpg/animations/familiers/fouineur_directions.png")
	check(pet != null and pet.get_size() == Vector2(256, 128), "le Fouineur : 4 poses de face et de dos")
	# tout se dessine : chaque pose, de face et de dos, avec chaque sorte de tenue
	var vp := SubViewport.new()
	vp.size = Vector2i(1500, 900)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var v := RpgView.new()
	v.size = vp.size
	vp.add_child(v)
	v.setup(64, 64, 32, 24)
	v.zoom = 2.0
	v._paused = true
	v.cam = Vector2(1000, 1000)
	var id := 1
	var looks := [["epee_3", "casque_lourde_3", "torse_lourde_3", "bouclier_3", "bottes_lourde_3", "pantalon_lourde_3", ""],
		["lance_5", "", "", "", "", "", "marchand"], ["dagues_8", "", "", "", "", "", "voleur"], ["arc_1", "", "", "", "", "", ""]]
	for l in looks.size():
		for k in 10:
			var haut := k >= 5
			var r := []
			r.resize(RpgView.MOUNT + 1)
			r.fill(0)
			var phase: float = [1.0, 0.08, 0.22, 0.5, 0.85][k % 5]
			for x in [[0, id], [1, "pc"], [2, "Essai"], [3, 1000.0 + (k - 4.5) * 72.0], [4, 860.0 + l * 82.0], [5, 100], [6, 100], [7, 1], [9, 1.0], [12, "#ffffff"],
					[RpgView.ACTION_AGE, phase * RpgWorld.ACTION_TIME], [RpgView.DIRECTION, Vector2.UP if haut else Vector2.DOWN], [RpgView.HIT_AGE, 9.0],
					[RpgView.FALL_AGE, 9.0], [RpgView.LOOK, looks[l].slice(0, 6)], [RpgView.ACTION_SKILL, ""], [RpgView.JOB, looks[l][6]]]:
				r[x[0]] = x[1]
			v.rows.append(r)
			id += 1
	for k in 10:
		var r: Array = v.rows[k].duplicate()
		r[0] = id + k
		r[1] = "pet"
		r[2] = "fouineur"
		r[4] = 1185.0
		r[8] = 2 if k % 5 in [1, 2] else 0
		r[RpgView.ACTION_AGE] = 0.05 if k % 5 == 3 else 9.0
		v.rows.append(r)
	for i in 6:
		await process_frame
	check(v._textures.get(PORTE + "epee_attaque.png") != null and v._textures.get(PORTE + "tenue_voleur_casque_attaque.png") != null, "le jeu se sert des planches d'attaque")
	check(v._textures.get("res://assets/rpg/animations/familiers/fouineur_directions.png") != null, "et de celle du Fouineur")
	if not OS.get_cmdline_user_args().is_empty():
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	print("TESTS POSES 2D: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)
