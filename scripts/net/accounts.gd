class_name Accounts
extends RefCounted
## Comptes et classes (serveur dedie). Tout est garde dans un fichier JSON.
##   users   : id -> {id, name, login, email (peut etre vide), salt, hash, admin, confirmed, code, code_exp, code_for,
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
var _by_login := {}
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
		var u: Dictionary = users[id]
		if not u.has("login"):
			u["login"] = free_login(str(u["email"]).get_slice("@", 0))
		if not u.has("pending_email"):
			u["pending_email"] = ""
		_index(u)


func _index(u: Dictionary) -> void:
	if str(u["email"]) != "":
		_by_email[str(u["email"])] = u["id"]
	_by_login[str(u["login"])] = u["id"]


static func clean_login(l: String) -> String:
	return l.strip_edges().to_lower()


static func valid_login(l: String) -> bool:
	return RegEx.create_from_string("^[a-z0-9._-]{3,24}$").search(l) != null


## Identifiant libre a partir d'une base (ajoute un numero si besoin).
func free_login(base: String) -> String:
	var b := ""
	for ch in clean_login(base):
		if "abcdefghijklmnopqrstuvwxyz0123456789._-".contains(ch):
			b += ch
	b = b.substr(0, 20)
	while b.length() < 3:
		b += "x"
	var l := b
	var n := 2
	while _by_login.has(l):
		l = b + str(n)
		n += 1
	return l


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


func user_by_login(login: String) -> Dictionary:
	var id = _by_login.get(clean_login(login), "")
	return users.get(id, {})


## Identifiant ou email.
func user_by_ident(ident: String) -> Dictionary:
	return user_by_email(ident) if ident.contains("@") else user_by_login(ident)


func create_user(p_name: String, login: String, email: String, password: String, admin: bool, confirmed: bool = false, id: String = "") -> Dictionary:
	if id == "":
		id = "u%d" % next_id
		next_id += 1
	var salt := _random_hex(16)
	var u := {
		"id": id, "name": p_name, "login": clean_login(login), "email": clean_email(email),
		"pending_email": "", "salt": salt,
		"hash": hash_password(password, salt), "admin": admin, "confirmed": confirmed,
		"code": "", "code_exp": 0, "code_for": "", "code_sent": 0,
		"classes": [], "program": [], "messages": [], "tokens": [],
		"fails": 0, "lock_until": 0, "created": now(),
	}
	users[id] = u
	_index(u)
	dirty = true
	return u


func set_email(u: Dictionary, email: String) -> void:
	_by_email.erase(str(u["email"]))
	u["email"] = clean_email(email)
	u["pending_email"] = ""
	_index(u)
	dirty = true


func check_password(u: Dictionary, password: String) -> bool:
	return hash_password(password, u["salt"]) == u["hash"]


func set_password(u: Dictionary, password: String) -> void:
	u["salt"] = _random_hex(16)
	u["hash"] = hash_password(password, u["salt"])
	u["tokens"] = []
	dirty = true


## Nouveau code a 6 chiffres. purpose : "confirm", "reset" ou "email". "" si trop tot pour en renvoyer un.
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


## Le compte d'un joueur envoyé par le serveur général. Il porte le même numéro partout ; ici, son mot de passe ne sert plus.
## {} si ce numéro est ici à quelqu'un d'autre : personne ne doit entrer dans les groupes d'un autre.
func user_of_ticket(t: Dictionary) -> Dictionary:
	var id := str(t["compte"])
	var ident := str(t["identifiant"])
	if not users.has(id):
		var neuf := create_user(str(t["nom"]), free_login(ident), "", _random_hex(16), bool(t["admin"]), true, id)
		if neuf["login"] != ident:
			neuf["identifiant"] = ident   # déjà pris ici
	var u: Dictionary = users[id]
	if str(u.get("identifiant", u["login"])) != ident:
		push_warning("Le compte %s n'est pas le même ici et sur le serveur général" % id)
		return {}
	if u["name"] != t["nom"]:
		u["name"] = str(t["nom"])
		dirty = true
	var email := clean_email(str(t.get("email", u["email"])))
	if email != u["email"] and (email == "" or user_by_email(email).is_empty()):
		set_email(u, email)
	return u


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
	for code in classes:
		var c: Dictionary = classes[code]
		var mine: bool = c["owner"] == u["id"]
		if mine or u["classes"].has(code):
			var owner: Dictionary = users.get(c["owner"], {})
			var e := {"code": code, "name": c["name"], "mine": mine, "owner": owner.get("name", "?")}
			if mine:
				var mem: Array = []
				for m in members(code):
					mem.append({"id": m["id"], "name": m["name"], "login": m["login"], "email": m["email"]})
				e["members"] = mem
			cl.append(e)
	return {"id": u["id"], "name": u["name"], "login": u["login"], "email": u["email"],
		"pending_email": u["pending_email"], "admin": u["admin"],
		"classes": cl, "messages": u["messages"].duplicate(true)}
