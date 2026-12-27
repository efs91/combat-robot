class_name BlockVM
extends RefCounted
## Coeur commun de l'interpreteur de blocs : fils d'execution, controle, variables, listes, fonctions,
## evenements, budget d'instructions. Un mode de jeu en herite et ajoute ses actions (_game_exec)
## et ses capteurs (_game_rep). Une boucle infinie ne bloque jamais le jeu : chaque contexte a un
## budget d'instructions par pas de simulation.
##
## Pour l'instant : utilise par le mode Jeu de role (RpgVM). Le RTS a son propre moteur (RtsVM),
## qui pourra passer sur cette base.

const MAX_CALLS := 20
const EV_COOLDOWN := 0.5
const OPS := 60                 # instructions par contexte et par pas

var ctxs: Dictionary = {}       # cle -> Ctx
var debug: Dictionary = {}      # proprietaire -> {paused, step}


class Ctx:
	var key := ""
	var owner := ""             # a qui appartient le programme (debogage, console)
	var eid := 0                # entite pilotee
	var hats: Dictionary = {}   # evenement -> [{l, p, hid}]
	var fns: Dictionary = {}
	var threads: Array = []     # {stack, wait, cur, ev, hid}
	var vars: Dictionary = {}
	var lists: Dictionary = {}
	var saved_task: Dictionary = {}
	var msg_val: Variant = 0.0
	var msg_from := 0.0
	var result: Variant = 0.0
	var ev_t: Dictionary = {}
	var low: Dictionary = {}
	var cur_thread: Dictionary = {}
	var paused := false         # action manuelle en cours : le programme attend
	var errors: Array = []


# ------------------------------------------------------------ a fournir par le mode de jeu

func _now() -> float:
	return 0.0


## La langue du joueur de ce programme ("" : celle du jeu).
func _lg(_c: Ctx) -> String:
	return ""


func _dt() -> float:
	return 0.1


func _log(_c: Ctx, _txt: String, _lvl: String) -> void:
	pass


## Execute un bloc propre au jeu. Renvoie "" (continuer), "yield" (rendre la main) ou "?" (inconnu).
func _game_exec(_c: Ctx, _t: Dictionary, _b: Dictionary, _p: Dictionary) -> String:
	return "?"


## Boucle propre au jeu (cadre « game » pose par _game_exec) : prepare le tour suivant, ou renvoie faux quand c'est fini.
func _game_next(_c: Ctx, _t: Dictionary, _f: Dictionary) -> bool:
	return false


## Valeur d'un bloc rond / hexagonal propre au jeu. Renvoie null si inconnu.
func _game_rep(_c: Ctx, _n: Dictionary) -> Variant:
	return null


## Attente propre au jeu (ex. fin d'une tache). Vrai quand c'est fini.
func _game_wait(_c: Ctx, _w: Dictionary) -> bool:
	return true


## Interruption par un evenement : memoriser la tache en cours / la reprendre ensuite.
func _save_task(_c: Ctx) -> Dictionary:
	return {}


func _restore_task(_c: Ctx, _task: Dictionary) -> void:
	pass


# ------------------------------------------------------------ programmes

func make_ctx(key: String, owner: String, eid: int, prog: Array) -> Ctx:
	var c := Ctx.new()
	c.key = key
	c.owner = owner
	c.eid = eid
	var hid := 0
	for st in BlockDefs.sanitize(prog):
		if not (st is Dictionary) or str(st.get("t", "")) != "stack":
			continue
		var blocks: Array = st.get("c", [])
		if blocks.is_empty() or not BlockDefs.is_hat(str(blocks[0].get("t", ""))):
			continue
		var t := str(blocks[0]["t"])
		hid += 1
		if t == "fn_def":
			c.fns[_name(blocks[0]["p"].get("fn", ""))] = blocks.slice(1)
			continue
		if not c.hats.has(t):
			c.hats[t] = []
		c.hats[t].append({"l": blocks.slice(1), "p": blocks[0].get("p", {}), "hid": hid})
	return c


func start(c: Ctx) -> void:
	c.threads = []
	for h in c.hats.get("start", []):
		c.threads.append(_thread(h, ""))


func _thread(h: Dictionary, ev: String) -> Dictionary:
	return {"stack": [{"l": h["l"], "i": 0, "k": "seq"}], "wait": {}, "cur": 0, "ev": ev, "hid": h["hid"]}


static func has_code(prog: Array) -> bool:
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "stack" and (st.get("c", []) as Array).size() > 1 \
				and BlockDefs.is_hat(str(st["c"][0].get("t", ""))):
			return true
	return false


# ------------------------------------------------------------ evenements

func fire_ctx(c: Ctx, ev: String, args: Dictionary) -> void:
	var hs: Array = c.hats.get(ev, [])
	if hs.is_empty():
		return
	if ev != "ev_msg" and ev != "ev_button" and _now() - float(c.ev_t.get(ev, -99.0)) < EV_COOLDOWN:
		return
	c.ev_t[ev] = _now()
	for h in hs:
		var hp: Dictionary = h["p"]
		if ev == "ev_msg" and _name(_val(c, hp.get("m", ""))).to_lower() != _name(args.get("m", "")).to_lower():
			continue
		if ev == "ev_button" and _label(c, hp.get("b", "")).to_lower() != _name(args.get("b", "")).to_lower():
			continue
		var running := false
		for t in c.threads:
			if int(t["hid"]) == int(h["hid"]) and t["ev"] != "":
				running = true   # le meme evenement ne se relance pas tant qu'il tourne (pas d'interruption infinie)
		if running:
			continue
		if args.has("v"):
			c.msg_val = args["v"]
		if args.has("id"):
			c.msg_from = float(args["id"])
		if c.saved_task.is_empty() and not has_ev_thread(c):
			c.saved_task = _save_task(c)
		c.threads.append(_thread(h, ev))


func has_ev_thread(c: Ctx) -> bool:
	for t in c.threads:
		if t["ev"] != "":
			return true
	return false


## Evenements a seuil ("quand ma vie passe sous n %") : se declenchent au passage sous le seuil.
## jauge : seulement les blocs regles sur elle (« vie » ou « mana »).
func check_threshold(c: Ctx, ev: String, value: float, jauge := "") -> void:
	for h in c.hats.get(ev, []):
		if jauge != "" and str(h["p"].get("jg", "vie")) != jauge:
			continue
		var below := value < _num(c, h["p"].get("n", "0"))
		var was: bool = c.low.get(h["hid"], false)
		c.low[h["hid"]] = below
		if below and not was:
			var running := false
			for t in c.threads:
				if int(t["hid"]) == int(h["hid"]):
					running = true
			if not running:
				if c.saved_task.is_empty() and not has_ev_thread(c):
					c.saved_task = _save_task(c)
				c.threads.append(_thread(h, ev))


# ------------------------------------------------------------ execution

func run_ctx(c: Ctx, ops: int = OPS) -> int:
	var dbg: Dictionary = debug.get(c.owner, {})
	if dbg.get("paused", false):
		if int(dbg.get("step", 0)) <= 0:
			return 0
		ops = 1
		dbg["step"] = int(dbg["step"]) - 1
	var used := 0
	var ev_mode := has_ev_thread(c)
	var finished: Array = []
	for t in c.threads.duplicate():
		if ev_mode and t["ev"] == "":
			continue   # un evenement passe d'abord : le reste attend
		c.cur_thread = t
		used += _run_thread(c, t, maxi(1, ops - used))
		if t["stack"].is_empty():
			finished.append(t)
		if used >= ops:
			break
	for t in finished:
		c.threads.erase(t)
	if ev_mode and not has_ev_thread(c):
		if not c.saved_task.is_empty():
			_restore_task(c, c.saved_task)
		c.saved_task = {}
	return used


func _run_thread(c: Ctx, t: Dictionary, ops: int) -> int:
	var used := 0
	if not t["wait"].is_empty():
		if not _wait_done(c, t):
			return 1
		t["wait"] = {}
	while used < ops:
		var stack: Array = t["stack"]
		if stack.is_empty():
			return used
		var f: Dictionary = stack.back()
		var l: Array = f["l"]
		if int(f["i"]) >= l.size():
			match str(f["k"]):
				"repeat":
					f["n"] = int(f["n"]) - 1
					if int(f["n"]) > 0:
						f["i"] = 0
						return used + 1
					stack.pop_back()
				"forever":
					f["i"] = 0
					return used + 1
				"until":
					if _cond(c, f["c"]):
						stack.pop_back()
						continue
					f["i"] = 0
					return used + 1
				"foreach":
					f["idx"] = int(f["idx"]) + 1
					var items: Array = f["items"]
					if int(f["idx"]) < items.size():
						_setv(c, str(f["v"]), items[int(f["idx"])])
						f["i"] = 0
						return used + 1
					stack.pop_back()
				"game":
					used += 1
					if _game_next(c, t, f):
						f["i"] = 0
					else:
						stack.pop_back()
				_:
					stack.pop_back()
			continue
		var b: Dictionary = l[int(f["i"])]
		if b.get("bp", false) and t.get("bp_skip", 0) != int(b.get("id", 0)):
			if not debug.has(c.owner):
				debug[c.owner] = {}
			debug[c.owner]["paused"] = true
			debug[c.owner]["step"] = 0
			t["bp_skip"] = int(b.get("id", 0))
			_log(c, Langue.m("prog.point_d_arret", [BlockDefs.block_text(b)]), "warn")
			return used + 1
		t.erase("bp_skip")
		f["i"] = int(f["i"]) + 1
		t["cur"] = int(b.get("id", 0))
		used += 1
		var r := _exec(c, t, b)
		if r == "yield":
			return used
		if not t["wait"].is_empty():
			return used
	return used


func _wait_done(c: Ctx, t: Dictionary) -> bool:
	var w: Dictionary = t["wait"]
	match str(w["k"]):
		"time":
			w["t"] = float(w["t"]) - _dt()
			return float(w["t"]) <= 0.0
		"until":
			return _cond(c, w["c"])
	return _game_wait(c, w)


func _exec(c: Ctx, t: Dictionary, b: Dictionary) -> String:
	var p: Dictionary = b.get("p", {})
	match str(b["t"]):
		"wait":
			t["wait"] = {"k": "time", "t": maxf(0.0, _num(c, p.get("n", "1")))}
		"wait_until":
			if not _cond(c, p.get("cond")):
				t["wait"] = {"k": "until", "c": p.get("cond")}
		"repeat":
			var cnt := int(_num(c, p.get("n", "1")))
			if cnt > 0 and not (b.get("c", []) as Array).is_empty():
				t["stack"].append({"l": b["c"], "i": 0, "k": "repeat", "n": cnt})
		"forever":
			if (b.get("c", []) as Array).is_empty():
				return "yield"
			t["stack"].append({"l": b["c"], "i": 0, "k": "forever"})
		"until":
			if not _cond(c, p.get("cond")):
				t["stack"].append({"l": b.get("c", []), "i": 0, "k": "until", "c": p.get("cond")})
		"if":
			if _cond(c, p.get("cond")):
				t["stack"].append({"l": b.get("c", []), "i": 0, "k": "seq"})
		"if_else":
			t["stack"].append({"l": b.get("c", []) if _cond(c, p.get("cond")) else b.get("e", []), "i": 0, "k": "seq"})
		"for_each":
			var items: Array = _list(c, str(p.get("l", ""))).duplicate()
			if not items.is_empty():
				_setv(c, str(p.get("v", "compteur")), items[0])
				t["stack"].append({"l": b.get("c", []), "i": 0, "k": "foreach", "items": items, "idx": 0,
					"v": str(p.get("v", "compteur"))})
		"print":
			_log(c, _text(c, p.get("s", "")), "info")
		"set_var":
			_setv(c, str(p.get("v", "compteur")), _val(c, p.get("n", "0")))
		"change_var":
			var v := str(p.get("v", "compteur"))
			_setv(c, v, to_num(_getv(c, v)) + _num(c, p.get("n", "1")))
		"list_add":
			var l := _list(c, str(p.get("l", "")))
			if l.size() < BlockDefs.MAX_LIST:
				l.append(_val(c, p.get("s", "")))
		"list_del":
			var l := _list(c, str(p.get("l", "")))
			var i := int(_num(c, p.get("n", "1"))) - 1
			if i >= 0 and i < l.size():
				l.remove_at(i)
		"list_clear":
			_list(c, str(p.get("l", ""))).clear()
		"list_set":
			var l := _list(c, str(p.get("l", "")))
			var i := int(_num(c, p.get("n", "1"))) - 1
			if i >= 0 and i < l.size():
				l[i] = _val(c, p.get("s", ""))
		"call":
			var fname := _name(_val(c, p.get("fn", "")))
			if not c.fns.has(fname):
				_log(c, Langue.m("prog.la_fonction_n_existe_pas", [fname]), "error")
				return ""
			var depth := 0
			for f in t["stack"]:
				if f["k"] == "call":
					depth += 1
			if depth >= MAX_CALLS:
				_log(c, Langue.m("prog.trop_d_appels_de_fonctions", [fname]), "error")
				return "yield"
			t["stack"].append({"l": c.fns[fname], "i": 0, "k": "call",
				"args": [_val(c, p.get("a1", "0")), _val(c, p.get("a2", "0")), _val(c, p.get("a3", "0")), _val(c, p.get("a4", "0"))]})
		"ret":
			c.result = _val(c, p.get("n", "0"))
			var st: Array = t["stack"]
			while not st.is_empty():
				var f: Dictionary = st.pop_back()
				if f["k"] == "call":
					break
		_:
			var r := _game_exec(c, t, b, p)
			if r == "?":
				_log(c, Langue.m("prog.ce_bloc_ne_marche_pas_dans", [BlockDefs.block_text(b)]), "warn")
				return ""
			return r
	return ""


# ------------------------------------------------------------ valeurs

## A name typed in a field (button...): the text as written, even when a variable has the same name;
## a reporter block put in the field gives its value.
func _label(c: Ctx, v) -> String:
	return _name(_rep(c, v) if v is Dictionary else v)


func _name(v) -> String:
	if v is float:
		return fmt(v)
	return str(v).strip_edges().substr(0, 30)


static func fmt(v: float) -> String:
	if absf(v - roundf(v)) < 0.0001:
		return str(int(roundf(v)))
	return str(snappedf(v, 0.01))


func _num(c: Ctx, v) -> float:
	return to_num(_val(c, v))


static func to_num(v) -> float:
	if v is float or v is int:
		return float(v)
	if v is bool:
		return 1.0 if v else 0.0
	var s := str(v).strip_edges().replace(",", ".")
	return s.to_float() if s.is_valid_float() else 0.0


func _text(c: Ctx, v) -> String:
	var x = _val(c, v)
	return fmt(x) if x is float else str(x).substr(0, 120)


func _getv(c: Ctx, name: String) -> Variant:
	return c.vars.get(name, 0.0)


func _setv(c: Ctx, name: String, val: Variant) -> void:
	if c.vars.size() < 100 or c.vars.has(name):
		c.vars[name] = val


func _list(c: Ctx, name: String) -> Array:
	if not c.lists.has(name):
		if c.lists.size() >= 30:
			return []
		c.lists[name] = []
	return c.lists[name]


func _val(c: Ctx, v) -> Variant:
	if v == null:
		return 0.0
	if v is Dictionary:
		return _rep(c, v)
	if v is float or v is int:
		return float(v)
	var s := str(v).strip_edges()
	var sn := s.replace(",", ".")
	if sn.is_valid_float():
		return sn.to_float()
	if c.vars.has(s):
		return c.vars[s]
	return s


func _cond(c: Ctx, n) -> bool:
	if not (n is Dictionary):
		return false
	var v = _rep(c, n)
	return v is bool and v or (v is float and v != 0.0)


func _rep(c: Ctx, n: Dictionary) -> Variant:
	match str(n.get("t", "")):
		"lt": return _cmp(c, n) < 0
		"gt": return _cmp(c, n) > 0
		"eq": return _cmp(c, n) == 0
		"and": return _cond(c, n.get("a")) and _cond(c, n.get("b"))
		"or": return _cond(c, n.get("a")) or _cond(c, n.get("b"))
		"not": return not _cond(c, n.get("a"))
		"add": return _num(c, n.get("a")) + _num(c, n.get("b"))
		"sub": return _num(c, n.get("a")) - _num(c, n.get("b"))
		"mul": return _num(c, n.get("a")) * _num(c, n.get("b"))
		"div":
			var d := _num(c, n.get("b"))
			return 0.0 if absf(d) < 1e-9 else _num(c, n.get("a")) / d
		"join": return (_text(c, n.get("a")) + _text(c, n.get("b"))).substr(0, 200)
		"var": return _getv(c, str(n.get("v", "")))
		"list":
			var parts: PackedStringArray = []
			for x in _list(c, str(n.get("l", ""))):
				parts.append(fmt(x) if x is float else str(x))
			return " ".join(parts)
		"item":
			var l := _list(c, str(n.get("l", "")))
			var i := int(_num(c, n.get("a"))) - 1
			return l[i] if i >= 0 and i < l.size() else ""
		"len": return float(_list(c, str(n.get("l", ""))).size())
		"str_has": return Langue.contient(_text(c, n.get("a")), _text(c, n.get("b")))
		"str_len": return float(Langue.lire(_text(c, n.get("a")), _lg(c)).length())
		"str_letter":
			var tx := Langue.lire(_text(c, n.get("a")), _lg(c))
			var li := int(_num(c, n.get("b"))) - 1
			return tx.substr(li, 1) if li >= 0 and li < tx.length() else ""
		"has":
			var x = _val(c, n.get("a"))
			for y in _list(c, str(n.get("l", ""))):
				if _same(x, y):
					return true
			return false
		"msg_val": return c.msg_val
		"msg_from": return c.msg_from
		"arg1", "arg2", "arg3", "arg4":
			var st: Array = c.cur_thread.get("stack", [])
			var ai := int(str(n["t"]).substr(3)) - 1
			for i in range(st.size() - 1, -1, -1):
				if st[i]["k"] == "call":
					var args: Array = st[i]["args"]
					return args[ai] if ai < args.size() else 0.0
			return 0.0
		"fn_result": return c.result
	var r = _game_rep(c, n)
	return 0.0 if r == null else r


func _cmp(c: Ctx, n: Dictionary) -> int:
	var a = _val(c, n.get("a"))
	var b = _val(c, n.get("b"))
	if (a is float or str(a).is_valid_float()) and (b is float or str(b).is_valid_float()):
		var x := to_num(a)
		var y := to_num(b)
		return 0 if absf(x - y) < 1e-9 else (-1 if x < y else 1)
	if Langue.pareil(str(a), str(b)):
		return 0
	return -1 if Langue.lire(str(a), _lg(c)).to_lower() < Langue.lire(str(b), _lg(c)).to_lower() else 1


func _same(a, b) -> bool:
	if (a is float) and (b is float):
		return absf(a - b) < 1e-9
	return Langue.pareil(str(a), str(b))


# ------------------------------------------------------------ debogage

func info(c: Ctx) -> Dictionary:
	var cur: Array = []
	for t in c.threads:
		if int(t["cur"]) != 0 and not t["stack"].is_empty():
			cur.append(int(t["cur"]))
	return {"vars": c.vars.duplicate(), "lists": c.lists.duplicate(true), "cur": cur, "threads": c.threads.size(),
		"paused": c.paused, "key": c.key}
