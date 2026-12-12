class_name Accounts
extends RefCounted
## Comptes et classes (serveur dedie). Tout est garde dans un fichier JSON.
##   users   : id -> {id, name, email, salt, hash, admin, confirmed, code, code_exp, code_for,
##                    code_sent, classes[], program[], messages[], tokens[], fails, lock_until}
##   classes : code -> {code, name, owner}

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const CODE_LIFE := 30 * 60          # duree de validite d'un code recu par mail (s)
const RESEND_DELAY := 60            # delai minimal entre deux mails de code (s)
const HASH_ROUNDS := 5000

var path := "user://comptes.json"
var users := {}
var classes := {}
var next_id := 1
var _by_email := {}
var dirty := false


func load_file(p: String) -> void:
	path = p
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		push_warning("Comptes : fichier illisible, on repart de zero")
		return
	users = data.get("users", {})
	classes = data.get("classes", {})
	next_id = int(data.get("next_id", 1))
	for id in users:
		_by_email[str(users[id]["email"])] = id


func save() -> void:
	dirty = false
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		printerr("Comptes : impossible d'ecrire ", tmp)
		return
	f.store_string(JSON.stringify({"users": users, "classes": classes, "next_id": next_id}))
	f.close()
	DirAccess.rename_absolute(tmp, path)


static func now() -> int:
	return int(Time.get_unix_time_from_system())


static func clean_email(e: String) -> String:
	return e.strip_edges().to_lower()


static func valid_email(e: String) -> bool:
	var r := RegEx.create_from_string("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")
	return r.search(e) != null


static func _random_hex(n: int) -> String:
	return Crypto.new().generate_random_bytes(n).hex_encode()


static func hash_password(password: String, salt: String) -> String:
	var h := (salt + password).to_utf8_buffer()
	for i in HASH_ROUNDS:
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(h)
		ctx.update(salt.to_utf8_buffer())
		h = ctx.finish()
	return h.hex_encode()


func user_by_email(email: String) -> Dictionary:
	var id = _by_email.get(clean_email(email), "")
	return users.get(id, {})


func create_user(p_name: String, email: String, password: String, admin: bool) -> Dictionary:
	var id := "u%d" % next_id
	next_id += 1
	var salt := _random_hex(16)
	var u := {
		"id": id, "name": p_name, "email": clean_email(email), "salt": salt,
		"hash": hash_password(password, salt), "admin": admin, "confirmed": false,
		"code": "", "code_exp": 0, "code_for": "", "code_sent": 0,
		"classes": [], "program": [], "messages": [], "tokens": [],
		"fails": 0, "lock_until": 0, "created": now(),
	}
	users[id] = u
	_by_email[u["email"]] = id
	dirty = true
	return u


func check_password(u: Dictionary, password: String) -> bool:
	return hash_password(password, u["salt"]) == u["hash"]


func set_password(u: Dictionary, password: String) -> void:
	u["salt"] = _random_hex(16)
	u["hash"] = hash_password(password, u["salt"])
	u["tokens"] = []
	dirty = true


## Nouveau code a 6 chiffres. purpose : "confirm" ou "reset". "" si trop tot pour en renvoyer un.
func new_mail_code(u: Dictionary, purpose: String) -> String:
	if now() - int(u["code_sent"]) < RESEND_DELAY and u["code_for"] == purpose and now() < int(u["code_exp"]):
		return ""
	var b := Crypto.new().generate_random_bytes(4)
	var n := (b[0] << 16 | b[1] << 8 | b[2]) % 1000000
	u["code"] = "%06d" % n
	u["code_for"] = purpose
	u["code_exp"] = now() + CODE_LIFE
	u["code_sent"] = now()
	dirty = true
	return u["code"]


func check_mail_code(u: Dictionary, purpose: String, code: String) -> bool:
	var ok: bool = u["code"] != "" and u["code_for"] == purpose and now() < int(u["code_exp"]) \
		and code.strip_edges() == u["code"]
	if ok:
		u["code"] = ""
		dirty = true
	return ok


func new_token(u: Dictionary) -> String:
	var t := _random_hex(24)
	var tl: Array = u["tokens"]
	tl.append(t)
	while tl.size() > 8:
		tl.pop_front()
	dirty = true
	return t


func user_by_token(token: String) -> Dictionary:
	if token.length() < 20:
		return {}
	for id in users:
		if users[id]["tokens"].has(token):
			return users[id]
	return {}


func create_class(owner: Dictionary, cname: String) -> Dictionary:
	var code := ""
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	while code == "" or classes.has(code):
		code = ""
		for i in 6:
			code += CODE_CHARS[rng.randi_range(0, CODE_CHARS.length() - 1)]
	var c := {"code": code, "name": cname, "owner": owner["id"], "created": now()}
	classes[code] = c
	dirty = true
	return c


func delete_class(code: String) -> void:
	classes.erase(code)
	for id in users:
		users[id]["classes"].erase(code)
	dirty = true


func members(code: String) -> Array:
	var out: Array = []
	for id in users:
		if users[id]["classes"].has(code):
			out.append(users[id])
	return out


func add_message(u: Dictionary, from_name: String, text: String, class_code: String) -> void:
	var ml: Array = u["messages"]
	ml.append({"from": from_name, "text": text, "class": class_code, "time": now()})
	while ml.size() > 30:
		ml.pop_front()
	dirty = true


## Ce que le client recoit de son compte.
func public_view(u: Dictionary) -> Dictionary:
	var cl: Array = []
	var seen := {}
	for code in classes:
		var c: Dictionary = classes[code]
		var mine: bool = c["owner"] == u["id"]
		if mine or u["classes"].has(code):
			var owner: Dictionary = users.get(c["owner"], {})
			var e := {"code": code, "name": c["name"], "mine": mine, "owner": owner.get("name", "?")}
			if mine:
				var mem: Array = []
				for m in members(code):
					mem.append({"name": m["name"], "email": m["email"]})
				e["members"] = mem
			cl.append(e)
			seen[code] = true
	return {"id": u["id"], "name": u["name"], "email": u["email"], "admin": u["admin"],
		"classes": cl, "messages": u["messages"].duplicate(true)}
