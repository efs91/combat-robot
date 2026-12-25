class_name RpgStore
extends RefCounted
## Persistance d'un monde du mode Jeu de role.
##   <dir>/monde.json        index : compte -> personnages, compteur d'identifiants
##   <dir>/persos/<id>.json  un fichier par personnage (ecriture atomique : fichier temporaire puis renommage)
##   <dir>/guildes/<id>.json  un fichier par guilde (membres, niveau, coffre partage)
##   <dir>/journal.log       une ligne par mouvement d'or ou d'objet (audit, anti-duplication)

var dir := "user://rpg/solo"
var index := {"next": 1, "comptes": {}}


func _init(p_dir: String = "user://rpg/solo") -> void:
	dir = p_dir
	DirAccess.make_dir_recursive_absolute(dir + "/persos")
	var f := FileAccess.open(dir + "/monde.json", FileAccess.READ)
	if f != null:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			index = d
	if not index.has("comptes"):
		index["comptes"] = {}


func _write(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("RPG : écriture impossible %s" % tmp)
		return false
	f.store_string(text)
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK


func _save_index() -> void:
	_write(dir + "/monde.json", JSON.stringify(index, " "))


func new_id() -> String:
	var n := int(index.get("next", 1))
	index["next"] = n + 1
	_save_index()
	return "p%d" % n


func chars_of(account: String) -> Array:
	var out: Array = []
	for cid in index["comptes"].get(account, []):
		var c := load_char(str(cid))
		if not c.is_empty():
			out.append(c)
	return out


func add_char(c: Dictionary) -> void:
	var acc := str(c["compte"])
	if not index["comptes"].has(acc):
		index["comptes"][acc] = []
	if not (index["comptes"][acc] as Array).has(c["id"]):
		index["comptes"][acc].append(c["id"])
	_save_index()
	save_char(c)


func delete_char(account: String, cid: String) -> void:
	(index["comptes"].get(account, []) as Array).erase(cid)
	_save_index()
	var p := dir + "/persos/%s.json" % cid
	if FileAccess.file_exists(p):
		DirAccess.rename_absolute(p, p + ".supprime")


func load_char(cid: String) -> Dictionary:
	var f := FileAccess.open(dir + "/persos/%s.json" % cid.validate_filename(), FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		return {}
	var inv: Array = d.get("inv", [])
	var places := int(RpgData.section("inventaire").get("places", 30))
	while inv.size() < places:
		inv.append(null)
	return d


func existe(cid: String) -> bool:
	return FileAccess.file_exists(dir + "/persos/%s.json" % cid.validate_filename())


## Guildes : un fichier par guilde, <dir>/guildes/<id>.json
func guildes() -> Array:
	var out: Array = []
	for nom in DirAccess.get_files_at(dir + "/guildes") if DirAccess.dir_exists_absolute(dir + "/guildes") else PackedStringArray():
		if nom.ends_with(".json"):
			var d = JSON.parse_string(FileAccess.get_file_as_string(dir + "/guildes/" + nom))
			if d is Dictionary and d.has("id") and d.has("membres"):
				out.append(d)
	return out


func new_guilde_id() -> String:
	var n := int(index.get("next_guilde", 1))
	index["next_guilde"] = n + 1
	_save_index()
	return "g%d" % n


func save_guilde(g: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(dir + "/guildes")
	_write(dir + "/guildes/%s.json" % str(g["id"]).validate_filename(), JSON.stringify(g))


func delete_guilde(id: String) -> void:
	var p := dir + "/guildes/%s.json" % id.validate_filename()
	if FileAccess.file_exists(p):
		DirAccess.rename_absolute(p, p + ".supprime")


func save_char(c: Dictionary) -> void:
	c["version"] = int(c.get("version", 0)) + 1
	_write(dir + "/persos/%s.json" % str(c["id"]).validate_filename(), JSON.stringify(c))


## Programmes sauvegardes d'un compte (communs a tous ses personnages et a tous les mondes) :
## <dir>/../programmes/<compte>.json = {nom: programme}
var _progs := {}


func _progs_path(account: String) -> String:
	return dir.get_base_dir().path_join("programmes").path_join(account.validate_filename() + ".json")


func progs(account: String) -> Dictionary:
	if not _progs.has(account):
		var d = null
		var f := FileAccess.open(_progs_path(account), FileAccess.READ)
		if f != null:
			d = JSON.parse_string(f.get_as_text())
		_progs[account] = d if d is Dictionary else {}
	return _progs[account]


func save_progs(account: String) -> void:
	DirAccess.make_dir_recursive_absolute(_progs_path(account).get_base_dir())
	_write(_progs_path(account), JSON.stringify(progs(account)))


func journal(cid: String, what: String, data: Dictionary) -> void:
	var f := FileAccess.open(dir + "/journal.log", FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(dir + "/journal.log", FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line("%s\t%s\t%s\t%s" % [Time.get_datetime_string_from_system(), cid, what, JSON.stringify(data)])
