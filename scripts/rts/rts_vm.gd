class_name RtsVM
extends RefCounted
## Moteur des programmes du mode RTS. Meme langage de blocs que le reste du jeu.
## Quatre portees : programme global (la civilisation), de famille, de groupe, individuel.
## Priorite pour une entite : individuel > groupe > famille. Le programme global tourne a part.
## Chaque contexte a un budget d'instructions par tour : une boucle infinie ne bloque jamais le jeu.

const OPS_ENT := 40
const OPS_GLOBAL := 200
const OPS_PLAYER := 4000
const MAX_CALLS := 20
const EV_COOLDOWN := 0.5

var _sim_w: WeakRef   # la simulation possede le moteur : lien faible (pas de cycle)
var sim: RtsSim:
	get:
		return _sim_w.get_ref()
var ctxs: Dictionary = {}        # cle ("g0", "e12") -> Ctx
var _pending: Dictionary = {}    # joueurs dont les programmes ont change


class Ctx:
	var key := ""
	var pid := 0
	var eid := 0                 # 0 : programme global
	var scope := ""              # global, famille:x, groupe:x, entite:12
	var hats: Dictionary = {}    # evenement -> [{l, p, hid}]
	var fns: Dictionary = {}     # nom -> blocs
	var threads: Array = []      # {stack, wait, cur, ev, hid}
	var vars: Dictionary = {}
	var lists: Dictionary = {}
	var saved_task: Dictionary = {}
	var msg_val: Variant = 0.0
	var msg_from := 0.0
	var result: Variant = 0.0
	var low: Dictionary = {}
	var ev_t: Dictionary = {}
	var cur_thread: Dictionary = {}


func _init(p_sim: RtsSim) -> void:
	_sim_w = weakref(p_sim)


# ============================================================ programmes

## scope : "global", "family", "group", "ent" ; key : famille, nom du groupe ou n° d'entite.
func set_program(pid: int, scope: String, key: String, prog: Array) -> void:
	var p: Dictionary = sim.pl(pid)
	if p.is_empty():
		return
	var clean := BlockDefs.sanitize(prog)
	match scope:
		"global": p["programs"]["global"] = clean
		"family": p["programs"]["family"][key] = clean
		"group":
			p["programs"]["group"][key] = clean
			if not p["group_order"].has(key):
				p["group_order"].append(key)
			if not p["groups"].has(key):
				p["groups"][key] = []
		"ent": p["programs"]["ent"][key] = clean
	_pending[pid] = true


func get_program(pid: int, scope: String, key: String) -> Array:
	var p: Dictionary = sim.pl(pid)
	if p.is_empty():
		return []
	match scope:
		"global": return p["programs"]["global"]
		"family": return p["programs"]["family"].get(key, [])
		"group": return p["programs"]["group"].get(key, [])
		"ent": return p["programs"]["ent"].get(key, [])
	return []


## Programme qui pilote cette entite : [portee, programme].
func program_for(e: RtsSim.Ent) -> Array:
	var p: Dictionary = sim.pl(e.owner)
	if p.is_empty():
		return ["", []]
	var progs: Dictionary = p["programs"]
	if _has_code(progs["ent"].get(str(e.id), [])):
		return ["entite:%d" % e.id, progs["ent"][str(e.id)]]
	for g in p["group_order"]:
		if (p["groups"].get(g, []) as Array).has(e.id) and _has_code(progs["group"].get(g, [])):
			return ["groupe:" + str(g), progs["group"][g]]
	var fam := RtsData.family_of(e.type)
	if _has_code(progs["family"].get(fam, [])):
		return ["famille:" + fam, progs["family"][fam]]
	return ["", []]


func _has_code(prog: Array) -> bool:
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "stack" and (st.get("c", []) as Array).size() > 0 \
				and BlockDefs.is_hat(str(st["c"][0].get("t", ""))) and (st["c"] as Array).size() > 1:
			return true
	return false


func has_program(e: RtsSim.Ent) -> bool:
	return ctxs.has("e%d" % e.id)


func reload_player(pid: int) -> void:
	_pending[pid] = true
	apply_pending()


## Applique les programmes modifies a un moment sur (debut de tour). Une entite dont le programme
## n'a pas change continue la ou elle en etait.
func apply_pending() -> void:
	if _pending.is_empty():
		return
	for pid in _pending.keys():
		_update_shared(pid)
		var g := _make_ctx(pid, 0, "global", sim.pl(pid)["programs"]["global"])
		var old: Ctx = ctxs.get("g%d" % pid)
		if old == null or _sig(old) != _sig(g):
			ctxs["g%d" % pid] = g
			_start(g)
		for e in sim.ents.values():
			if e.owner == pid and e.kind != "node" and (e.kind != "building" or e.built >= 1.0):
				_refresh_ent(e)
	_pending.clear()


func _sig(c: Ctx) -> String:
	return c.scope + JSON.stringify(c.hats) + JSON.stringify(c.fns)


func _refresh_ent(e: RtsSim.Ent) -> void:
	var pf := program_for(e)
	var key := "e%d" % e.id
	var old: Ctx = ctxs.get(key)
	if pf[0] == "":
		if old != null:
			ctxs.erase(key)
		return
	var c := _make_ctx(e.owner, e.id, pf[0], pf[1])
	if old != null and _sig(old) == _sig(c):
		return
	ctxs[key] = c
	_start(c)


func on_new_entity(e: RtsSim.Ent) -> void:
	_refresh_ent(e)
	var c: Ctx = ctxs.get("e%d" % e.id)
	if c != null:
		_fire_ctx(c, "ev_created", {})


func on_removed(e: RtsSim.Ent) -> void:
	ctxs.erase("e%d" % e.id)


func _make_ctx(pid: int, eid: int, scope: String, prog: Array) -> Ctx:
	var c := Ctx.new()
	c.key = ("e%d" % eid) if eid != 0 else ("g%d" % pid)
	c.pid = pid
	c.eid = eid
	c.scope = scope
	var hid := 0
	for st in prog:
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


func _start(c: Ctx) -> void:
	c.threads = []
	for h in c.hats.get("start", []):
		c.threads.append(_thread(h, ""))


func _thread(h: Dictionary, ev: String) -> Dictionary:
	return {"stack": [{"l": h["l"], "i": 0, "k": "seq"}], "wait": {}, "cur": 0, "ev": ev, "hid": h["hid"]}


# ============================================================ evenements

## Evenement sur une entite (son propre programme).
func fire(e: RtsSim.Ent, ev: String, args: Dictionary) -> void:
	var c: Ctx = ctxs.get("e%d" % e.id)
	if c != null:
		_fire_ctx(c, ev, args)


## Evenement de la civilisation : programme global (+ l'entite concernee si src).
func fire_player(pid: int, ev: String, args: Dictionary, src := 0) -> void:
	var c: Ctx = ctxs.get("g%d" % pid)
	if c != null:
		_fire_ctx(c, ev, args)
	if ev == "ev_zone_in" or ev == "ev_zone_out" or ev == "ev_built" or ev == "ev_destroyed":
		for k in ctxs:
			var o: Ctx = ctxs[k]
			if o.pid == pid and o.eid != 0 and o.eid != src and o.hats.has(ev):
				_fire_ctx(o, ev, args)


func _fire_ctx(c: Ctx, ev: String, args: Dictionary) -> void:
	var hs: Array = c.hats.get(ev, [])
	if hs.is_empty():
		return
	if ev != "ev_msg" and sim.time - float(c.ev_t.get(ev, -99.0)) < EV_COOLDOWN:
		return
	c.ev_t[ev] = sim.time
	for h in hs:
		var hp: Dictionary = h["p"]
		if ev == "ev_msg" and _name(_val(c, hp.get("m", ""))).to_lower() != _name(args.get("m", "")).to_lower():
			continue
		if (ev == "ev_zone_in" or ev == "ev_zone_out") and _name(_val(c, hp.get("zn", ""))) != str(args.get("zn", "")):
			continue
		var running := false
		for t in c.threads:
			if int(t["hid"]) == int(h["hid"]) and t["ev"] != "":
				running = true   # pas d'interruption en boucle : le meme evenement ne se relance pas
		if running:
			continue
		if ev == "ev_msg":
			c.msg_val = args.get("v", 0.0)
			c.msg_from = float(args.get("from", 0))
		if ev in ["ev_attacked", "ev_produced", "ev_destroyed", "ev_zone_in", "ev_zone_out", "ev_damaged", "ev_enemy"]:
			c.msg_from = float(args.get("id", 0))
		# interruption : la tache en cours est mise de cote, elle reprendra apres
		var e: RtsSim.Ent = sim.ents.get(c.eid)
		if e != null and e.kind == "unit" and c.saved_task.is_empty() and not _has_ev_thread(c):
			var k := str(e.task.get("k", "idle"))
			if k != "idle":
				c.saved_task = e.task.duplicate(true)
		c.threads.append(_thread(h, ev))


func _has_ev_thread(c: Ctx) -> bool:
	for t in c.threads:
		if t["ev"] != "" and t["ev"] != "ev_created":
			return true
	return false


## "quand le stock de X passe sous N" : se declenche au passage sous le seuil.
func check_low(pid: int) -> void:
	for k in ctxs:
		var c: Ctx = ctxs[k]
		if c.pid != pid or not c.hats.has("ev_low"):
			continue
		for h in c.hats["ev_low"]:
			var res := str(h["p"].get("rs", "nourriture"))
			var below: bool = float(sim.pl(pid)["stock"].get(res, 0)) < _num(c, h["p"].get("n", "0"))
			var was: bool = c.low.get(h["hid"], false)
			c.low[h["hid"]] = below
			if below and not was:
				c.threads.append(_thread(h, "ev_low"))


# ============================================================ execution

func run_tick() -> void:
	var budget := {}
	for k in ctxs.keys():
		var c: Ctx = ctxs.get(k)
		if c == null or c.threads.is_empty():
			continue
		var p: Dictionary = sim.pl(c.pid)
		if p.is_empty() or not p["alive"]:
			continue
		var e: RtsSim.Ent = sim.ents.get(c.eid)
		if c.eid != 0 and (e == null or e.manual or e.prog_off or e.inside != 0 and e.kind == "unit"):
			continue
		var dbg: Dictionary = p["debug"]
		var ops := OPS_GLOBAL if c.eid == 0 else OPS_ENT
		if dbg["paused"]:
			if int(dbg["step"]) <= 0 or str(dbg.get("key", "")) not in ["", c.key]:
				continue
			ops = 1
			dbg["step"] = int(dbg["step"]) - 1
		var left: int = budget.get(c.pid, OPS_PLAYER)
		if left <= 0:
			continue
		var used := _run_ctx(c, mini(ops, left))
		budget[c.pid] = left - used


func _run_ctx(c: Ctx, ops: int) -> int:
	var used := 0
	var ev_mode := _has_ev_thread(c)
	var finished: Array = []
	for t in c.threads.duplicate():
		if ev_mode and (t["ev"] == "" or t["ev"] == "ev_created"):
			continue   # les evenements passent d'abord (le reste est en pause)
		c.cur_thread = t
		used += _run_thread(c, t, maxi(1, ops - used))
		if t["stack"].is_empty():
			finished.append(t)
		if used >= ops:
			break
	for t in finished:
		c.threads.erase(t)
	if ev_mode and not _has_ev_thread(c):
		_resume_task(c)
	return used


## Fin de l'interruption : la tache mise de cote reprend.
func _resume_task(c: Ctx) -> void:
	var e: RtsSim.Ent = sim.ents.get(c.eid)
	if e != null and not c.saved_task.is_empty() and str(e.task.get("k", "idle")) == "idle":
		var t := c.saved_task.duplicate(true)
		t.erase("_dest")
		t.erase("_fail")
		sim.set_task(e, t)
	c.saved_task = {}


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
				_:
					stack.pop_back()
			continue
		var b: Dictionary = l[int(f["i"])]
		if b.get("bp", false) and t.get("bp_skip", 0) != int(b["id"]):
			var dbg: Dictionary = sim.pl(c.pid)["debug"]
			dbg["paused"] = true
			dbg["key"] = c.key
			t["bp_skip"] = int(b["id"])
			sim.log_msg(c.pid, "Point d'arrêt : %s" % BlockDefs.block_text(b), "warn", c.eid)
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
			w["t"] = float(w["t"]) - RtsSim.DT
			return float(w["t"]) <= 0.0
		"until":
			return _cond(c, w["c"])
		"task":
			var e: RtsSim.Ent = sim.ents.get(int(w["id"]))
			return e == null or e.task_seq != int(w["seq"])
	return true


func _me(c: Ctx) -> RtsSim.Ent:
	if c.eid != 0:
		return sim.ents.get(c.eid)
	for e in sim.ents.values():   # programme global : "moi" = l'hotel de ville
		if e.owner == c.pid and e.type == "hotel_de_ville" and e.built >= 1.0:
			return e
	return null


func _cmd(c: Ctx, cmd: Dictionary) -> String:
	var err := sim.command(c.pid, cmd)
	if err != "":
		var e := _me(c)
		if e != null and c.eid != 0:
			sim.tell(e, err, "warn")
		else:
			sim.log_msg(c.pid, err, "warn", c.eid)
	return err


## Ordre a moi-meme puis on attend la fin de la tache (action bloquante).
func _act(c: Ctx, t: Dictionary, cmd: Dictionary, wait: bool) -> String:
	var e := _me(c)
	if e == null:
		return ""
	cmd["ids"] = [e.id]
	var err := _cmd(c, cmd)
	if err == "" and wait and e.kind == "unit":
		t["wait"] = {"k": "task", "id": e.id, "seq": e.task_seq}
	return "yield" if err != "" else ""


func _exec(c: Ctx, t: Dictionary, b: Dictionary) -> String:
	var p: Dictionary = b.get("p", {})
	var me := _me(c)
	match str(b["t"]):
		# ---- controle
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
		# ---- console
		"print":
			sim.log_msg(c.pid, "%s : %s" % [_who(c), _text(c, p.get("s", ""))], "info", c.eid)
		"say", "say_for":
			if me != null:
				me.say = _text(c, p.get("s", ""))
				me.say_lvl = "info"
				me.say_t = _num(c, p.get("n", "2")) if b["t"] == "say_for" else 4.0
				if b["t"] == "say_for":
					t["wait"] = {"k": "time", "t": me.say_t}
		# ---- variables et listes
		"set_var":
			_setv(c, str(p.get("v", "compteur")), _val(c, p.get("n", "0")))
		"change_var":
			var v := str(p.get("v", "compteur"))
			_setv(c, v, _to_num(_getv(c, v)) + _num(c, p.get("n", "1")))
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
		# ---- fonctions
		"call":
			var fname := _name(_val(c, p.get("fn", "")))
			if not c.fns.has(fname):
				sim.log_msg(c.pid, "La fonction « %s » n'existe pas." % fname, "error", c.eid)
				return ""
			var depth := 0
			for f in t["stack"]:
				if f["k"] == "call":
					depth += 1
			if depth >= MAX_CALLS:
				sim.log_msg(c.pid, "Trop d'appels de fonctions les uns dans les autres (%s)." % fname, "error", c.eid)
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
		# ---- deplacement
		"go_xy": return _act(c, t, {"k": "move", "x": _num(c, p.get("x")), "y": _wy(c, p.get("y"))}, true)
		"go_ent":
			var o := _ent(c, p.get("id"))
			if o != null:
				return _act(c, t, {"k": "move", "x": o.pos.x, "y": o.pos.y}, true)
		"follow": return _act(c, t, {"k": "follow", "target": int(_num(c, p.get("id")))}, false)
		"patrol": return _act(c, t, {"k": "patrol", "x": _num(c, p.get("x")), "y": _wy(c, p.get("y"))}, false)
		"explore": return _act(c, t, {"k": "explore"}, false)
		"go_zone":
			var zc := sim.zone_center(c.pid, _name(_val(c, p.get("zn", ""))))
			if zc == Vector2.INF:
				sim.log_msg(c.pid, "La zone « %s » n'existe pas." % _name(_val(c, p.get("zn", ""))), "warn", c.eid)
				return ""
			return _act(c, t, {"k": "move", "x": zc.x, "y": zc.y}, true)
		"formation":
			_cmd(c, {"k": "formation", "ids": _group(c, _name(_val(c, p.get("g", "")))), "x": _num(c, p.get("x")),
				"y": _wy(c, p.get("y"))})
		"stop": return _act(c, t, {"k": "stop"}, false)
		# ---- economie
		"gather": return _act(c, t, {"k": "gather", "res": str(p.get("rs", "bois"))}, false)
		"gather_id": return _act(c, t, {"k": "gather", "target": int(_num(c, p.get("id")))}, false)
		"deposit": return _act(c, t, {"k": "deposit"}, true)
		# ---- construction
		"build", "build_near":
			var bt := str(p.get("bt", "maison"))
			var at := Vector2(_num(c, p.get("x")), _wy(c, p.get("y"))) if b["t"] == "build" else (me.pos if me != null else Vector2.ZERO)
			var cmd := {"k": "build", "bt": bt}
			if b["t"] == "build_near":
				var tc := sim.find_spot(c.pid, bt, at)
				if tc.x < 0:
					if me != null:
						sim.tell(me, "Je ne trouve pas de place pour construire.", "warn")
					return "yield"
				cmd["tx"] = tc.x
				cmd["ty"] = tc.y
			else:
				cmd["x"] = at.x
				cmd["y"] = at.y
			return _act(c, t, cmd, true)
		"wall":
			return _act(c, t, {"k": "wall", "bt": "mur", "x": _num(c, p.get("x")), "y": _wy(c, p.get("y")),
				"x2": _num(c, p.get("x2")), "y2": _wy(c, p.get("y2"))}, true)
		"fix": return _act(c, t, {"k": "repair", "target": int(_num(c, p.get("id")))}, true)
		"upgrade": _cmd(c, {"k": "upgrade", "ids": [int(_num(c, p.get("id")))]})
		"gate_open", "gate_close":
			_cmd(c, {"k": "gate", "ids": [int(_num(c, p.get("id")))], "open": b["t"] == "gate_open"})
		# ---- production
		"produce", "produce_n":
			var ut := str(p.get("ut", "villageois"))
			var prod := me if me != null and me.kind == "building" and (RtsData.building(me.type).get("produces", []) as Array).has(ut) \
				else _find_building(c.pid, func(e: RtsSim.Ent) -> bool: return (RtsData.building(e.type).get("produces", []) as Array).has(ut))
			if prod == null:
				sim.log_msg(c.pid, "Aucun bâtiment ne peut produire %s." % RtsData.label(ut), "warn", c.eid)
				return "yield"
			_cmd(c, {"k": "produce", "ids": [prod.id], "ut": ut, "n": int(_num(c, p.get("n", "1"))) if b["t"] == "produce_n" else 1})
		"cancel_prod":
			if me != null:
				_cmd(c, {"k": "cancel", "ids": [me.id]})
		"rally":
			if me != null:
				_cmd(c, {"k": "rally", "ids": [me.id], "x": _num(c, p.get("x")), "y": _wy(c, p.get("y"))})
		# ---- technologies
		"research":
			var tc := str(p.get("tc", ""))
			var rb := me if me != null and me.kind == "building" and (RtsData.building(me.type).get("research", []) as Array).has(tc) \
				else _find_building(c.pid, func(e: RtsSim.Ent) -> bool:
					return (RtsData.building(e.type).get("research", []) as Array).has(tc) and e.research.is_empty())
			if rb == null:   # tous occupes : la recherche se met dans la file
				rb = _find_building(c.pid, func(e: RtsSim.Ent) -> bool:
					return (RtsData.building(e.type).get("research", []) as Array).has(tc) and e.rqueue.size() < 5)
			if rb == null:
				sim.log_msg(c.pid, "Il faut un bâtiment pour rechercher %s (%s)." % [RtsData.label(tc),
					RtsData.label(str(RtsData.tech(tc).get("building", "")))], "warn", c.eid)
				return "yield"
			_cmd(c, {"k": "research", "ids": [rb.id], "tc": tc})
		# ---- combat
		"attack": return _act(c, t, {"k": "attack", "target": int(_num(c, p.get("id")))}, true)
		"attack_xy": return _act(c, t, {"k": "attack_pos", "x": _num(c, p.get("x")), "y": _wy(c, p.get("y"))}, true)
		"defend_zone":
			var zn := _name(_val(c, p.get("zn", "")))
			var zc := sim.zone_center(c.pid, zn)
			if zc != Vector2.INF:
				return _act(c, t, {"k": "defend", "x": zc.x, "y": zc.y, "r": float(sim.pl(c.pid)["zones"][zn]["r"])}, false)
		"guard": return _act(c, t, {"k": "guard", "target": int(_num(c, p.get("id")))}, false)
		"retreat": return _act(c, t, {"k": "retreat"}, true)
		"stance": return _act(c, t, {"k": "stance", "st": str(p.get("st", "defensive"))}, false)
		# ---- groupes et ordres
		"fill_q", "fill_u", "fill_b", "fill_g", "fill_zone", "fill_task":
			var l := _list(c, str(p.get("l", "")))
			l.clear()
			var ids: Array = []
			match str(b["t"]):
				"fill_q": ids = query(c.pid, str(p.get("q", "")), me)
				"fill_task":
					var tk := str(p.get("tk", ""))
					for e in sim.ents.values():
						if e.owner == c.pid and e.kind == "unit" and e.inside == 0 and sim.task_is(e, tk):
							ids.append(float(e.id))
				"fill_u", "fill_b":
					var ty := str(p.get("ut" if b["t"] == "fill_u" else "bt", ""))
					for e in sim.ents.values():
						if e.owner == c.pid and e.type == ty:
							ids.append(float(e.id))
				"fill_g": ids = _group(c, _name(_val(c, p.get("g", ""))))
				"fill_zone": ids = zone_query(c.pid, str(p.get("q2", "")), _name(_val(c, p.get("zn", ""))))
			for id in ids:
				if l.size() < BlockDefs.MAX_LIST:
					l.append(float(id))
		"group_add", "group_del", "group_clear":
			var g := _name(_val(c, p.get("g", "")))
			var groups: Dictionary = sim.pl(c.pid)["groups"]
			if not groups.has(g):
				groups[g] = []
				if not sim.pl(c.pid)["group_order"].has(g):
					sim.pl(c.pid)["group_order"].append(g)
			var id := int(_num(c, p.get("id", "0")))
			match str(b["t"]):
				"group_add":
					var e: RtsSim.Ent = sim.ents.get(id)
					if e != null and e.owner == c.pid and not (groups[g] as Array).has(id):
						groups[g].append(id)
				"group_del": (groups[g] as Array).erase(id)
				"group_clear": groups[g] = []
			_pending[c.pid] = true
		"order", "order_g", "order_l":
			var ids: Array
			match str(b["t"]):
				"order": ids = [int(_num(c, p.get("id", "0")))]
				"order_g": ids = _group(c, _name(_val(c, p.get("g", ""))))
				"order_l":
					ids = []
					for v in _list(c, str(p.get("l", ""))):
						ids.append(int(_to_num(v)))
			_order(c, ids, str(p.get("ac", "aller")), p)
		"order_prod":
			_cmd(c, {"k": "produce", "ids": [int(_num(c, p.get("id")))], "ut": str(p.get("ut", "villageois"))})
		"order_research":
			_cmd(c, {"k": "research", "ids": [int(_num(c, p.get("id")))], "tc": str(p.get("tc", ""))})
		"order_build":
			_cmd(c, {"k": "build", "ids": [int(_num(c, p.get("id")))], "bt": str(p.get("bt", "maison")),
				"x": _num(c, p.get("x")), "y": _wy(c, p.get("y"))})
		# ---- transport
		"embark": return _act(c, t, {"k": "garrison", "target": int(_num(c, p.get("id")))}, true)
		"unload": return _act(c, t, {"k": "unload", "x": _num(c, p.get("x")), "y": _wy(c, p.get("y"))}, true)
		# ---- messages
		"send_all", "send_id", "send_g", "send_f":
			var m := _name(_val(c, p.get("m", "")))
			var args := {"m": m, "v": _val(c, p.get("n", "0")), "from": me.id if me != null else 0}
			var targets: Array = []
			match str(b["t"]):
				"send_all":
					for k in ctxs:
						if ctxs[k].pid == c.pid:
							targets.append(ctxs[k])
				"send_id":
					var o: Ctx = ctxs.get("e%d" % int(_num(c, p.get("id", "0"))))
					if o != null and o.pid == c.pid:
						targets.append(o)
				"send_g":
					for id in _group(c, _name(_val(c, p.get("g", "")))):
						if ctxs.has("e%d" % int(id)):
							targets.append(ctxs["e%d" % int(id)])
				"send_f":
					var fam := str(p.get("fm", ""))
					for k in ctxs:
						var o: Ctx = ctxs[k]
						var oe: RtsSim.Ent = sim.ents.get(o.eid)
						if o.pid == c.pid and oe != null and RtsData.family_of(oe.type) == fam:
							targets.append(o)
			for o in targets.slice(0, 300):
				_fire_ctx(o, "ev_msg", args)
		# ---- zones
		"zone_new", "zone_on":
			var zn := _name(_val(c, p.get("zn", "")))
			var z := {"x": _num(c, p.get("x", "0")), "y": _wy(c, p.get("y", "0")), "r": maxf(10.0, _num(c, p.get("r", "100"))), "follow": 0}
			if b["t"] == "zone_on":
				var o := _ent(c, p.get("id"))
				if o == null:
					return ""
				z["x"] = o.pos.x
				z["y"] = o.pos.y
				z["follow"] = o.id if o.owner == c.pid else 0
			var zones: Dictionary = sim.pl(c.pid)["zones"]
			if zones.size() < 50 or zones.has(zn):
				zones[zn] = z
		"zone_del":
			sim.pl(c.pid)["zones"].erase(_name(_val(c, p.get("zn", ""))))
	return ""


## Ordre donne a d'autres entites (non bloquant).
func _order(c: Ctx, ids: Array, ac: String, p: Dictionary) -> void:
	var x := _num(c, p.get("x", "0"))
	var y := _wy(c, p.get("y", "0"))
	var tid := int(x)
	var cmd := {}
	match ac:
		"aller": cmd = {"k": "move", "x": x, "y": y}
		"attaquer": cmd = {"k": "attack", "target": tid}
		"attaquer_pos": cmd = {"k": "attack_pos", "x": x, "y": y}
		"patrouiller": cmd = {"k": "patrol", "x": x, "y": y}
		"suivre": cmd = {"k": "follow", "target": tid}
		"proteger": cmd = {"k": "guard", "target": tid}
		"construire": cmd = {"k": "help_build", "target": tid}
		"reparer": cmd = {"k": "repair", "target": tid}
		"explorer": cmd = {"k": "explore"}
		"retraite": cmd = {"k": "retreat"}
		"arreter": cmd = {"k": "stop"}
		"monter": cmd = {"k": "garrison", "target": tid}
		"debarquer": cmd = {"k": "unload", "x": x, "y": y}
		_:
			if ac.begins_with("recolter_"):
				cmd = {"k": "gather", "res": ac.substr(9)}
	if cmd.is_empty() or ids.is_empty():
		return
	cmd["ids"] = ids
	_cmd(c, cmd)


func _find_building(pid: int, f: Callable) -> RtsSim.Ent:
	var best: RtsSim.Ent = null
	for e in sim.ents.values():
		if e.owner == pid and e.kind == "building" and e.built >= 1.0 and f.call(e):
			if best == null or e.queue.size() < best.queue.size():
				best = e
	return best


## Requetes de selection (respectent le brouillard de guerre).
func query(pid: int, q: String, me: RtsSim.Ent) -> Array:
	var out: Array = []
	var from := me.pos if me != null else Vector2.ZERO
	match q:
		"batiments_ennemis":
			for id in sim.pl(pid)["known"]:
				out.append(float(id))
			return out
	for e in sim.ents.values():
		var ok := false
		match q:
			"villageois_inactifs": ok = e.owner == pid and e.type == "villageois" and sim.idle_long(e) and e.inside == 0
			"villageois": ok = e.owner == pid and e.type == "villageois"
			"militaires": ok = e.owner == pid and e.kind == "unit" and e.type != "villageois" and not sim.weapons(e).is_empty()
			"militaires_libres": ok = e.owner == pid and e.kind == "unit" and e.type != "villageois" and not sim.weapons(e).is_empty() \
				and sim.idle_long(e)
			"unites": ok = e.owner == pid and e.kind == "unit"
			"batiments": ok = e.owner == pid and e.kind == "building"
			"chantiers": ok = e.owner == pid and e.kind == "building" and e.built < 1.0
			"ennemis": ok = e.kind != "node" and sim.enemies(pid, e.owner) and sim.visible_ent(pid, e.id)
			"ressources": ok = e.kind == "node" and sim.visible_ent(pid, e.id)
		if ok:
			out.append(e)
	out.sort_custom(func(a: RtsSim.Ent, b: RtsSim.Ent) -> bool: return a.pos.distance_to(from) < b.pos.distance_to(from))
	var ids: Array = []
	for e in out.slice(0, BlockDefs.MAX_LIST):
		ids.append(float(e.id))
	return ids


func zone_query(pid: int, q: String, zn: String) -> Array:
	var out: Array = []
	if sim.zone_center(pid, zn) == Vector2.INF:
		return out
	for e in sim.ents.values():
		if e.inside != 0 or not sim.in_zone(pid, zn, e.pos):
			continue
		var ok := false
		match q:
			"ennemis": ok = e.kind != "node" and sim.enemies(pid, e.owner) and sim.visible_ent(pid, e.id)
			"unites": ok = e.owner == pid and e.kind == "unit"
			"ressources": ok = e.kind == "node" and sim.visible_ent(pid, e.id)
			"batiments": ok = e.owner == pid and e.kind == "building"
		if ok and out.size() < BlockDefs.MAX_LIST:
			out.append(float(e.id))
	return out


func _group(c: Ctx, g: String) -> Array:
	var out: Array = []
	for id in sim.pl(c.pid)["groups"].get(g, []):
		out.append(int(id))
	return out


# ============================================================ valeurs

func _name(v) -> String:
	if v is float:
		return RtsSim.fmt(v)
	return str(v).strip_edges().substr(0, 30)


## y des programmes : 0 en bas comme dans les maths (et comme dans la course) -> y ecran.
func _wy(c: Ctx, v) -> float:
	return sim.world_size() - _num(c, v)


func _num(c: Ctx, v) -> float:
	return _to_num(_val(c, v))


static func _to_num(v) -> float:
	if v is float or v is int:
		return float(v)
	if v is bool:
		return 1.0 if v else 0.0
	var s := str(v).strip_edges().replace(",", ".")
	return s.to_float() if s.is_valid_float() else 0.0


func _text(c: Ctx, v) -> String:
	var x = _val(c, v)
	return RtsSim.fmt(x) if x is float else str(x).substr(0, 120)


## Variables et listes communes a tous les programmes du joueur.
func _shared(pid: int) -> Dictionary:
	var p: Dictionary = sim.pl(pid)
	if not p.has("shared"):
		p["shared"] = {"names": {}, "vars": {}, "lists": {}}
	return p["shared"]


func _is_shared(c: Ctx, name: String) -> bool:
	return (_shared(c.pid)["names"] as Dictionary).has(name)


func _getv(c: Ctx, name: String) -> Variant:
	if _is_shared(c, name):
		return _shared(c.pid)["vars"].get(name, 0.0)
	return c.vars.get(name, 0.0)


func _setv(c: Ctx, name: String, val: Variant) -> void:
	if _is_shared(c, name):
		_shared(c.pid)["vars"][name] = val
	else:
		c.vars[name] = val


## Noms communs : ceux declares « communs » dans n'importe quel programme du joueur.
func _update_shared(pid: int) -> void:
	var names := {}
	var progs: Dictionary = sim.pl(pid)["programs"]
	var all: Array = [progs["global"]]
	for k in ["family", "group", "ent"]:
		all.append_array((progs[k] as Dictionary).values())
	for prog in all:
		for n in BlockDefs.shared_names(prog):
			names[n] = true
	_shared(pid)["names"] = names


func _list(c: Ctx, name: String) -> Array:
	if _is_shared(c, name):
		var sl: Dictionary = _shared(c.pid)["lists"]
		if not sl.has(name):
			sl[name] = []
		return sl[name]
	if not c.lists.has(name):
		if c.lists.size() >= 30:
			return []
		c.lists[name] = []
	return c.lists[name]


func _ent(c: Ctx, v) -> RtsSim.Ent:
	var e: RtsSim.Ent = sim.ents.get(int(_num(c, v)))
	if e == null or not sim.visible_ent(c.pid, e.id):
		return null   # hors de vue : on n'a pas le droit de savoir
	return e


func _who(c: Ctx) -> String:
	var e: RtsSim.Ent = sim.ents.get(c.eid)
	return "%s n°%d" % [RtsData.label(e.type), e.id] if e != null else "Programme général"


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
	if _is_shared(c, s):
		return _getv(c, s)
	if c.vars.has(s):
		return c.vars[s]
	return s


func _cond(c: Ctx, n) -> bool:
	if not (n is Dictionary):
		return false
	var v = _rep(c, n)
	return v is bool and v or (v is float and v != 0.0)


func _rep(c: Ctx, n: Dictionary) -> Variant:
	var me := _me(c)
	var pid := c.pid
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
				parts.append(RtsSim.fmt(x) if x is float else str(x))
			return " ".join(parts)
		"item":
			var l := _list(c, str(n.get("l", "")))
			var i := int(_num(c, n.get("a"))) - 1
			return l[i] if i >= 0 and i < l.size() else ""
		"len": return float(_list(c, str(n.get("l", ""))).size())
		"has":
			var x = _val(c, n.get("a"))
			for y in _list(c, str(n.get("l", ""))):
				if _same(x, y):
					return true
			return false
		# ---- RTS
		"dist_xy": return me.pos.distance_to(Vector2(_num(c, n.get("a")), _wy(c, n.get("b")))) if me != null else 0.0
		"reach":
			if me == null or me.kind != "unit":
				return false
			return not sim.find_path(me.pos, Vector2(_num(c, n.get("a")), _wy(c, n.get("b"))), sim.domain_of(me)).is_empty()
		"stock": return float(sim.pl(pid)["stock"].get(str(n.get("rs", "bois")), 0))
		"carried": return floorf(me.carry) if me != null else 0.0
		"carry_left": return float(sim._carry_max(me)) - floorf(me.carry) if me != null and me.kind == "unit" else 0.0
		"near_res":
			if me == null:
				return 0.0
			var src := sim._find_source(me, str(n.get("rs", "bois")), me.pos) if me.kind == "unit" else null
			return float(src.id) if src != null else 0.0
		"near_drop":
			if me == null or me.kind != "unit":
				return 0.0
			var dp := sim._find_drop(me, me.carry_res if me.carry_res != "" else "bois")
			return float(dp.id) if dp != null else 0.0
		"spot_x", "spot_y":
			var tc := sim.find_spot(pid, str(n.get("bt", "maison")), me.pos if me != null else Vector2.ZERO)
			if tc.x < 0:
				return -1.0
			var sz := float(RtsData.building(str(n.get("bt", "maison")))["size"])
			var pos := (Vector2(tc) + Vector2(sz, sz) / 2.0) * sim.tile
			return pos.x if n["t"] == "spot_x" else sim.world_size() - pos.y
		"can_build": return sim.can_build(pid, str(n.get("bt", ""))) == ""
		"queue_len": return float(me.queue.size()) if me != null else 0.0
		"queue_bt":
			var qn := 0
			var qbt := str(n.get("bt", ""))
			for e in sim.ents.values():
				if e.owner == pid and e.kind == "building" and e.type == qbt:
					qn += e.queue.size()
			return float(qn)
		"tech_done": return sim.has_tech(pid, str(n.get("tc", "")))
		"tech_ok":
			var tc := str(n.get("tc", ""))
			return not sim.has_tech(pid, tc) and sim.missing_for(pid, tc) == ""
		"tech_cost": return float(RtsData.tech(str(n.get("tc", ""))).get("cost", {}).get(str(n.get("rs", "")), 0))
		"tech_req":
			var miss := sim.missing_for(pid, str(n.get("tc", "")))
			return miss if miss != "" else "rien"
		"near_enemy":
			if me == null:
				return 0.0
			var en := sim._nearest_enemy_any(me, maxf(sim.vision(me), 1.0) * 4.0)
			return float(en.id) if en != null else 0.0
		"enemy_seen":
			for e in sim.ents.values():
				if e.kind != "node" and sim.enemies(pid, e.owner) and sim.visible_ent(pid, e.id):
					return true
			return false
		"in_range":
			var o := _ent(c, n.get("a"))
			if me == null or o == null:
				return false
			return me.pos.distance_to(o.pos) - sim.radius(o) <= maxf(sim._max_range(me), RtsSim.NEAR) + sim.radius(me)
		"my_id": return float(me.id) if me != null else 0.0
		"hp_of":
			var o := _ent(c, n.get("a"))
			return float(ceili(o.hp)) if o != null else 0.0
		"maxhp_of":
			var o := _ent(c, n.get("a"))
			return float(sim.max_hp(o)) if o != null else 0.0
		"x_of", "y_of":
			var o := _ent(c, n.get("a"))
			var pos := Vector2(-1, -1)
			if o != null:
				pos = o.pos
			else:   # batiment ennemi deja decouvert : on se souvient de sa position
				var kn: Array = sim.pl(pid)["known"].get(int(_num(c, n.get("a"))), [])
				if kn.is_empty():
					return -1.0
				pos = Vector2(float(kn[1]), float(kn[2]))
			return snappedf(pos.x, 0.1) if n["t"] == "x_of" else snappedf(sim.world_size() - pos.y, 0.1)
		"dist_ab":
			var a := _ent(c, n.get("a"))
			var b := _ent(c, n.get("b"))
			return a.pos.distance_to(b.pos) if a != null and b != null else -1.0
		"type_of":
			var o := _ent(c, n.get("a"))
			return RtsData.label(o.type) if o != null else "inconnu"
		"owner_of":
			var o := _ent(c, n.get("a"))
			return float(o.owner) if o != null else -1.0
		"me_task_is":
			return me != null and me.kind == "unit" and sim.task_is(me, str(n.get("tk", "inactif")))
		"task_is":
			var o := _ent(c, n.get("a"))
			return o != null and o.owner == pid and o.kind == "unit" and sim.task_is(o, str(n.get("tk", "")))
		"task_of":
			var o := _ent(c, n.get("a"))
			return sim.task_text(o) if o != null and o.owner == pid else "inconnue"
		"count_u", "count_b": return float(sim.count_of(pid, str(n.get("ut" if n["t"] == "count_u" else "bt", ""))))
		"pop_used": return float(sim.pop_used(pid))
		"pop_left": return float(sim.pop_cap(pid) - sim.pop_used(pid))
		"game_time": return snappedf(sim.time, 0.1)
		"my_player": return float(pid)
		"cap_left":
			var o := _ent(c, n.get("a"))
			if o == null:
				return 0.0
			var cap := float(RtsData.building(o.type).get("garrison", 0)) if o.kind == "building" else float(RtsData.unit(o.type).get("capacity", 0))
			return cap - o.cargo.size()
		"msg_val": return c.msg_val
		"msg_from": return c.msg_from
		"in_zone":
			var o := _ent(c, n.get("a"))
			return o != null and sim.in_zone(pid, _name(_val(c, n.get("b"))), o.pos)
		"count_zone": return float(zone_query(pid, str(n.get("q2", "")), _name(_val(c, n.get("b")))).size())
		"arg1", "arg2", "arg3", "arg4":
			var st: Array = c.cur_thread.get("stack", [])
			var ai := int(str(n["t"]).substr(3)) - 1
			for i in range(st.size() - 1, -1, -1):
				if st[i]["k"] == "call":
					var args: Array = st[i]["args"]
					return args[ai] if ai < args.size() else 0.0
			return 0.0
		"fn_result": return c.result
	return 0.0


func _cmp(c: Ctx, n: Dictionary) -> int:
	var a = _val(c, n.get("a"))
	var b = _val(c, n.get("b"))
	if (a is float or str(a).is_valid_float()) and (b is float or str(b).is_valid_float()):
		var x := _to_num(a)
		var y := _to_num(b)
		return 0 if absf(x - y) < 1e-9 else (-1 if x < y else 1)
	var sa := str(a).to_lower()
	var sb := str(b).to_lower()
	return 0 if sa == sb else (-1 if sa < sb else 1)


func _same(a, b) -> bool:
	if (a is float) and (b is float):
		return absf(a - b) < 1e-9
	return str(a).to_lower() == str(b).to_lower()


# ============================================================ debogage, sauvegarde

## Etat du programme d'une entite (pour l'inspecteur).
func ctx_info(e: RtsSim.Ent) -> Dictionary:
	var c: Ctx = ctxs.get("e%d" % e.id)
	if c == null:
		return {"scope": "", "vars": {}, "lists": {}, "cur": []}
	return _info(c)


func global_info(pid: int) -> Dictionary:
	var c: Ctx = ctxs.get("g%d" % pid)
	return _info(c) if c != null else {"scope": "global", "vars": {}, "lists": {}, "cur": []}


func _info(c: Ctx) -> Dictionary:
	var cur: Array = []
	for t in c.threads:
		if int(t["cur"]) != 0 and not t["stack"].is_empty():
			cur.append(int(t["cur"]))
	var vars := c.vars.duplicate()
	var lists := c.lists.duplicate(true)
	var sh := _shared(c.pid)
	for n in sh["vars"]:
		vars[str(n) + " (commune)"] = sh["vars"][n]
	for n in sh["lists"]:
		lists[str(n) + " (commune)"] = (sh["lists"][n] as Array).duplicate()
	return {"scope": c.scope, "vars": vars, "lists": lists, "cur": cur,
		"threads": c.threads.size(), "key": c.key}


func save_state() -> Dictionary:
	var out := {}
	for k in ctxs:
		var c: Ctx = ctxs[k]
		out[k] = {"pid": c.pid, "eid": c.eid, "scope": c.scope, "threads": c.threads, "vars": c.vars, "lists": c.lists,
			"saved": c.saved_task, "low": c.low, "mv": c.msg_val, "mf": c.msg_from, "res": c.result}
	return out


## Reprise d'une partie : les programmes continuent la ou ils en etaient.
func load_state(d: Dictionary) -> void:
	ctxs.clear()
	for k in d:
		var s: Dictionary = d[k]
		var pid := int(s["pid"])
		var eid := int(s["eid"])
		var prog: Array = sim.pl(pid)["programs"]["global"]
		if eid != 0:
			var e: RtsSim.Ent = sim.ents.get(eid)
			if e == null:
				continue
			prog = program_for(e)[1]
		var c := _make_ctx(pid, eid, str(s["scope"]), prog)
		c.threads = s["threads"]
		c.vars = s["vars"]
		c.lists = s["lists"]
		c.saved_task = s.get("saved", {})
		c.low = s.get("low", {})
		c.msg_val = s.get("mv", 0.0)
		c.msg_from = float(s.get("mf", 0.0))
		c.result = s.get("res", 0.0)
		ctxs[k] = c
