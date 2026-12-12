extends Node
## Test reseau reel. Lancer d'abord un serveur :
##   godot --headless --path . -- --server
## puis :  godot --headless --path . res://tests/test_net.tscn

var failures := 0
var net: Node


func check(cond: bool, msg: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		failures += 1


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	net = get_node("/root/Net")
	var addr := "127.0.0.1"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--addr="):
			addr = a.substr(7)
	print("Serveur : ", addr)
	print("Eleve")
	var rep := BlockDefs.make("until", {"cond": {"w": "mur", "z": 0}})
	rep["c"].append(BlockDefs.make("move", {"n": "20"}))
	net.join(addr, "Robotine", false, "", [rep])
	await wait(1.5)
	check(net.role == "student" and net.my_key == "robotine", "connecte en eleve")
	net.send_ui({"m": Vector2(10, 20), "ws": 0, "pal": 0, "drag": ""})
	net.request_test("course_1")
	await wait(1.0)
	var mid: int = net.active_sim_for("robotine")
	check(mid >= 0, "test recu du serveur")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000 and not (mid >= 0 and net.sims[mid]["res"] != null):
		await get_tree().process_frame
		mid = net.active_sim_for("robotine")
	check(mid >= 0 and net.sims[mid]["res"] != null, "resultat recu")
	net.reset()
	await wait(1.0)
	print("Maitre")
	net.join(addr, "", true, "mauvais", [])
	await wait(1.0)
	check(net.role == "", "mauvais code refuse")
	net.join(addr, "", true, "prof", [])
	await wait(1.5)
	check(net.role == "master", "connecte en maitre")
	check(net.programs.has("robotine") and net.programs["robotine"].size() == 1, "le maitre recoit le programme de l'eleve")
	check(net.lobby["students"].has("robotine"), "le maitre voit l'eleve")
	net.reset()
	print("TESTS NET: %s" % ("OK" if failures == 0 else "%d ECHEC(S)" % failures))
	get_tree().quit(1 if failures else 0)
