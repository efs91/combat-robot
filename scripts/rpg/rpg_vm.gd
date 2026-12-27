class_name RpgVM
extends BlockVM
## Programmes des Gloupons du mode Jeu de role : un contexte par personnage connecte.
## Les actions passent par RpgWorld.command() avec src = "prog" : memes regles que la souris.
## Coordonnees des blocs : x vers la droite, y vers le HAUT (0 en bas), comme les autres modes.

var _w: WeakRef
var buttons := {}                  # id de personnage -> noms des boutons de la barre (evenement ev_button)
const MAX_BUTTONS := 6


func _init(world: RpgWorld) -> void:
	_w = weakref(world)


func world() -> RpgWorld:
	return _w.get_ref()


func _lg(c: Ctx) -> String:
	return str(world().langues.get(c.owner, ""))


func _now() -> float:
	return world().time


func _dt() -> float:
	return RpgWorld.DT


func _log(c: Ctx, txt: String, lvl: String) -> void:
	world().log_to(c.owner, txt, lvl)
	if lvl == "error" or lvl == "warn":
		c.errors.append(txt)
		if c.errors.size() > 20:
			c.errors.pop_front()


# ------------------------------------------------------------ cycle de vie

## Le programme actif du personnage (re)demarre.
func load_program(cid: String) -> void:
	var w := world()
	var e := w.pc(cid)
	if e == null:
		return
	w.pet_tri.erase(cid)
	w.bilans[cid] = {"t0": w.time}   # le bilan compte depuis le lancement du programme
	var ch: Dictionary = w.chars[cid]
	var progs: Dictionary = ch.get("programmes", {})
	var prog: Array = progs.get(str(ch.get("prog_actif", "principal")), [])
	if not BlockVM.has_code(prog):
		ctxs.erase(cid)
		return
	var c := make_ctx(cid, cid, e.id, prog)
	ctxs[cid] = c
	# chaque bloc « quand je clique sur le bouton » cree son bouton dans la barre
	var names: Array = []
	for h in c.hats.get("ev_button", []):
		var nm := _label(c, h["p"].get("b", "")).left(16)
		if nm != "" and not names.has(nm) and names.size() < MAX_BUTTONS:
			names.append(nm)
	buttons[cid] = names
	start(c)


func on_join(e: RpgWorld.Ent) -> void:
	if bool(world().chars[e.cid].get("prog_on", true)):
		load_program(e.cid)


func on_leave(e: RpgWorld.Ent) -> void:
	buttons.erase(e.cid)
	world().pet_tri.erase(e.cid)
	world().bilans.erase(e.cid)
	ctxs.erase(e.cid)   # deconnexion : le programme s'arrete (pas de jeu hors connexion)


func set_running(cid: String, on: bool) -> void:
	var w := world()
	if not w.chars.has(cid):
		return
	w.chars[cid]["prog_on"] = on
	if on:
		load_program(cid)
	else:
		ctxs.erase(cid)
		buttons.erase(cid)
		w.pet_tri.erase(cid)   # programme arrete : le familier ramasse tout, comme avant
		var e := w.pc(cid)
		if e != null and not e.dead:
			w.command(cid, {"k": "stop"})


func is_running(cid: String) -> bool:
	return ctxs.has(cid)


func fire(e: RpgWorld.Ent, ev: String, args: Dictionary) -> void:
	var c: Ctx = ctxs.get(e.cid)
	if c != null:
		fire_ctx(c, ev, args)


func on_attacked(e: RpgWorld.Ent, by: RpgWorld.Ent) -> void:
	fire(e, "ev_attacked", {"id": by.id})


## Une tache se termine : si c'etait une action manuelle, le programme reprend.
func on_task_end(e: RpgWorld.Ent, _k: String, _ok: bool) -> void:
	var c: Ctx = ctxs.get(e.cid)
	if c != null and c.paused:
		c.paused = false
		world().log_to(e.cid, Langue.m("prog.action_manuelle_terminee_mon"), "info")
		fire_ctx(c, "ev_manual", {})


## Action manuelle confirmee par le joueur : le programme se met en pause jusqu'a la fin de l'action.
func pause_for_manual(cid: String) -> void:
	var c: Ctx = ctxs.get(cid)
	if c != null:
		c.paused = true


func tick() -> void:
	var w := world()
	for cid in ctxs.keys():
		var c: Ctx = ctxs.get(cid)
		var e := w.pc(str(cid))
		if c == null or e == null:
			continue
		if e.dead and not c.hats.has("ev_dead"):
			continue
		var mana := e.mp / maxf(1.0, e.mp_max) * 100.0
		check_threshold(c, "ev_hp_low", e.hp / maxf(1.0, e.hp_max) * 100.0, "vie")
		check_threshold(c, "ev_hp_low", mana, "mana")
		check_threshold(c, "ev_mp_low", mana)   # anciens programmes
		if c.paused and str(e.task.get("k", "idle")) == "idle":
			on_task_end(e, "", true)   # action manuelle instantanee (soin, buff) ou refusee : le programme reprend
		if c.paused:
			continue
		run_ctx(c)


func _save_task(c: Ctx) -> Dictionary:
	var e: RpgWorld.Ent = world().ents.get(c.eid)
	if e == null or str(e.task.get("k", "idle")) == "idle":
		return {}
	return e.task.duplicate(true)


func _restore_task(c: Ctx, task: Dictionary) -> void:
	var e: RpgWorld.Ent = world().ents.get(c.eid)
	if e == null or e.dead or str(e.task.get("k", "idle")) != "idle":
		return
	var t := task.duplicate(true)
	t.erase("_dest")
	t.erase("_fail")
	if str(t.get("k", "")) == "attack":
		var o: RpgWorld.Ent = world().ents.get(int(t.get("t", 0)))
		if o == null or o.dead:
			return
	e.task = t
	e.path = []


func _game_wait(c: Ctx, w: Dictionary) -> bool:
	if str(w["k"]) == "task":
		var e: RpgWorld.Ent = world().ents.get(c.eid)
		return e == null or e.dead or str(e.task.get("k", "idle")) == "idle"
	if str(w["k"]) == "retour":   # le parchemin de retour est lancé : la suite se fait en ville (ou s'il est annulé)
		var e: RpgWorld.Ent = world().ents.get(c.eid)
		return e == null or e.dead or e.retour <= 0.0
	if str(w["k"]) == "potion":
		# potion en recharge : on attend, puis on la boit
		var e: RpgWorld.Ent = world().ents.get(c.eid)
		if e == null or e.dead:
			return true
		if e.potion_cd > 0.0:
			return false
		var i := world().find_item(c.owner, str(w["ob"]))
		if i >= 0:
			world().command(c.owner, {"k": "use", "i": i, "src": "prog"})
		return true
	return true


# ------------------------------------------------------------ actions

func _me(c: Ctx) -> RpgWorld.Ent:
	return world().ents.get(c.eid)


## Ordre a mon Gloupon ; wait : le bloc attend la fin de l'action.
func _do(c: Ctx, t: Dictionary, cmd: Dictionary, wait: bool) -> String:
	cmd["src"] = "prog"
	var err := world().command(c.owner, cmd)
	if err != "":
		return "yield"
	if wait:
		t["wait"] = {"k": "task"}
	return ""


func _wy(v: float) -> float:
	return world().world_y(v)


func _game_exec(c: Ctx, t: Dictionary, b: Dictionary, p: Dictionary) -> String:
	var w := world()
	var me := _me(c)
	if me == null:
		return "yield"
	match str(b["t"]):
		"say", "say_for":
			w.say(me, _text(c, p.get("s", "")))
			if b["t"] == "say_for":
				me.say_t = _num(c, p.get("n", "2"))
				t["wait"] = {"k": "time", "t": me.say_t}
		"g_go_xy":
			return _do(c, t, {"k": "move", "x": _num(c, p.get("x")), "y": _wy(_num(c, p.get("y")))}, true)
		"g_go_ent":
			var o := _ent(c, p.get("id"))
			if o == null:
				w.tell(me, Langue.m("prog.je_ne_vois_pas_le_n", [_text(c, p.get("id"))]), "warn")
				return "yield"
			return _do(c, t, {"k": "move", "x": o.pos.x, "y": o.pos.y}, true)
		"g_go_npc":
			return _do(c, t, {"k": "talk", "npc": str(p.get("pn", ""))}, true)
		"g_travel":
			var tid := str(p.get("vi", "ville_1"))
			var here := w.town_at(me.pos)
			if here == tid:
				return ""
			if here == "":
				w.tell(me, Langue.m("prog.il_faut_d_abord_etre_dans_une"), "warn")
				return "yield"
			var tp: RpgWorld.Ent = w.ents.get(int(w.npc_ids.get(w._teleporter_of(here), 0)))
			if tp != null and tp.pos.distance_to(me.pos) > RpgWorld.NEAR_NPC - 20.0:
				return _do(c, t, {"k": "move", "x": tp.pos.x, "y": tp.pos.y + 30.0}, true)   # d'abord aller au teleporteur
			w.command(c.owner, {"k": "travel", "ville": tid, "src": "prog"})
		"g_go_town":
			var tw := RpgData.town(str(w.chars[c.owner].get("ville_retour", "ville_1")))
			var pos := w._center(Vector2i(int(tw["x"]), int(tw["y"]) + 2))
			return _do(c, t, {"k": "move", "x": pos.x, "y": pos.y}, true)
		"g_stop":
			return _do(c, t, {"k": "stop"}, false)
		"g_target_near", "g_target_type", "g_target_lvl":
			var who := str(p.get("cq", "monstre")) if str(b["t"]) == "g_target_near" else "monstre"
			var best := _find_mob(c, me, str(b["t"]), p) if who == "monstre" else _find_who(c, me, who)
			c.vars["__cible"] = float(best.id) if best != null else 0.0
			if best == null:
				w.tell(me, Langue.m("prog.je_ne_trouve_pas_ca_pres_d", [BlockDefs.CHOICES["cq"][maxi(0, BlockDefs.choice_index("cq", who))][1]]), "warn")
		"g_break_loot":
			var inv: Array = w.chars[c.owner]["inv"]
			for i in inv.size():
				if inv[i] != null:
					var d := RpgData.item(str(inv[i]["id"]))
					if str(d.get("type", "")) == "butin" and not d.get("tresor", false):
						if w.command(c.owner, {"k": "break", "i": i, "src": "prog"}) != "":
							break   # sac plein : on s'arrete
		"save_var", "load_var", "save_list", "load_list", "forget_all":
			_memory(c, me, str(b["t"]), p)
		"g_untarget":
			c.vars["__cible"] = 0.0
		"g_stop_attack":
			if str(me.task.get("k", "")) in ["attack", "skill"]:
				return _do(c, t, {"k": "stop"}, false)
		"g_target_name":
			var q := _text(c, p.get("s", "")).strip_edges()
			var best: RpgWorld.Ent = null
			var bd := 1500.0
			for o: RpgWorld.Ent in w.near_ents(me.pos, 2):
				if o == me or o.dead or not (o.kind == "mob" or o.kind == "pc") or q == "" or not Langue.contient(o.name, q):
					continue
				var d := o.pos.distance_to(me.pos)
				if d < bd:
					bd = d
					best = o
			c.vars["__cible"] = float(best.id) if best != null else 0.0
			if best == null:
				w.tell(me, Langue.m("prog.je_ne_vois_personne_dont_le_nom", [q]), "warn")
		"g_follow", "g_follow_leader":
			var o: RpgWorld.Ent = null
			if b["t"] == "g_follow_leader":
				o = w.pc(_leader_cid(c.owner))
			else:
				o = w.ents.get(int(to_num(c.vars.get("__cible", 0.0))))
			if o == null or o == me or o.kind != "pc":
				w.tell(me, Langue.m("prog.ma_cible_doit_etre_un_autre"), "warn")
				return "yield"
			return _do(c, t, {"k": "follow", "t": o.id}, false)
		"g_follow_id":
			var o := _known(c, p.get("id"))
			if o == null:
				w.tell(me, Langue.m("prog.je_ne_vois_pas_le_n", [_text(c, p.get("id"))]), "warn")
				return "yield"
			return _do(c, t, {"k": "follow", "t": o.id}, false)
		"g_group_list":
			var l := _list(c, str(p.get("l", "groupe")))
			l.clear()
			for m in w.party_members(c.owner):
				l.append(_cid_name(str(m)))
		"g_attack", "g_attack_go":
			var tid := int(to_num(c.vars.get("__cible", 0.0)))
			var o: RpgWorld.Ent = w.ents.get(tid)
			if o == null or o.dead:
				w.tell(me, Langue.m("prog.je_n_ai_pas_de_cible_utilise"), "warn")
				return "yield"
			return _do(c, t, {"k": "attack", "t": tid}, str(b["t"]) == "g_attack")
		"g_attack_id":
			return _do(c, t, {"k": "attack", "t": int(_num(c, p.get("id")))}, true)
		"g_pickup":
			var d := _find_drop(c, me, p)
			if d == null:
				return ""
			return _do(c, t, {"k": "pickup", "t": d.id}, true)
		"g_use":
			var i := w.find_item(c.owner, str(p.get("ob", "")))
			if i < 0:
				w.tell(me, Langue.m("prog.je_n_ai_pas_de", [RpgData.label(str(p.get("ob", "")))]), "warn")
				fire(me, "ev_no_potion", {})
				return "yield"
			if str(RpgData.item(str(p.get("ob", ""))).get("type", "")) == "potion" and me.potion_cd > 0.0:
				t["wait"] = {"k": "potion", "ob": str(p.get("ob", ""))}
				return ""
			w.command(c.owner, {"k": "use", "i": i, "src": "prog"})
			if str(RpgData.item(str(p.get("ob", ""))).get("effet", "")) == "retour" and me.retour > 0.0:
				t["wait"] = {"k": "retour"}
		"g_throw":
			var ti := w.find_item(c.owner, str(p.get("ob", "")))
			if ti < 0:
				w.tell(me, Langue.m("prog.je_n_ai_pas_de", [RpgData.label(str(p.get("ob", "")))]), "warn")
			else:
				w.command(c.owner, {"k": "throw", "i": ti, "src": "prog"})
		"g_skill":
			var sid := str(p.get("sk", ""))
			var d := RpgData.skill(sid)
			var tid := int(to_num(c.vars.get("__cible", 0.0)))
			var o: RpgWorld.Ent = w.ents.get(tid)
			if (o == null or o.dead) and str(d.get("type", "")) in ["attaque", "multi", "debuff", "elan"]:
				w.tell(me, Langue.m("prog.je_n_ai_pas_de_cible_utilise"), "warn")
				return "yield"
			var r := _do(c, t, {"k": "skill", "s": sid, "t": tid if o != null and not o.dead else 0}, false)
			if r == "" and str(me.task.get("k", "")) == "skill":
				t["wait"] = {"k": "task"}
			return r
		"g_skill_ally":
			var a := _ally_low(me)
			w.command(c.owner, {"k": "skill", "s": str(p.get("sk", "soin")), "t": a.id if a != null else me.id, "src": "prog"})
		"g_buff_ally":   # le premier membre du groupe, à portée, qui n'a pas encore ce buff
			var bs := str(p.get("sk", ""))
			var bd := RpgData.skill(bs)
			for o: RpgWorld.Ent in w.party_near(me, float(bd.get("portee", 0)) + 20.0):
				if o != me and (not o.buffs.has(str(bd.get("stat", ""))) or float(o.buffs[str(bd["stat"])][0]) <= 0.0):
					w.command(c.owner, {"k": "skill", "s": bs, "t": o.id, "src": "prog"})
					break
		"g_skill_id":
			var o := _known(c, p.get("id"))
			if o == null or o.kind != "pc":   # sinon le buff irait sur moi, sans rien dire
				w.tell(me, Langue.m("prog.je_ne_vois_pas_le_n" if o == null else "prog.le_n_n_est_pas_un_joueur", [_text(c, p.get("id"))]), "warn")
				return "yield"
			return _do(c, t, {"k": "skill", "s": str(p.get("sk", "")), "t": o.id}, false)
		"g_revive_ally":
			for o: RpgWorld.Ent in w.near_ents(me.pos, 1):
				if o.kind == "pc" and o.dead and o != me and o.pos.distance_to(me.pos) < 500.0:
					if o.pos.distance_to(me.pos) > 100.0:
						return _do(c, t, {"k": "move", "x": o.pos.x, "y": o.pos.y}, true)
					w.command(c.owner, {"k": "revive", "t": o.id, "src": "prog"})
					break
		"g_button_add":
			var nm := _label(c, p.get("b", "")).left(16)
			var bl: Array = buttons.get(c.owner, [])
			if nm != "" and not bl.has(nm) and bl.size() < MAX_BUTTONS:
				bl.append(nm)
				buttons[c.owner] = bl
		"g_button_del":
			var bl: Array = buttons.get(c.owner, [])
			bl.erase(_label(c, p.get("b", "")).left(16))
		"g_learn":
			w.command(c.owner, {"k": "learn", "s": str(p.get("sk", "")), "src": "prog"})
		"g_mastery_up":
			w.command(c.owner, {"k": "mastery_up", "a": str(p.get("ar", "")), "src": "prog"})
		"g_stat":
			w.command(c.owner, {"k": "stat", "s": str(p.get("ca", "str")), "n": int(_num(c, p.get("n", "1"))), "src": "prog"})
		"g_buy":
			w.command(c.owner, {"k": "buy", "it": str(p.get("ob", "")), "n": int(_num(c, p.get("n", "1"))), "src": "prog"})
		"g_sell_loot":
			var inv: Array = w.chars[c.owner]["inv"]
			for i in inv.size():
				if inv[i] != null and str(RpgData.item(str(inv[i]["id"])).get("type", "")) == "butin":
					if w.command(c.owner, {"k": "sell", "i": i, "src": "prog"}) != "":
						break
		"g_break_tri", "g_sell_tri":
			var casser := str(b["t"]) == "g_break_tri"
			var inv: Array = w.chars[c.owner]["inv"]
			for i in inv.size():
				if inv[i] == null or not _tri(c, inv[i], p):
					continue
				if casser and not RpgWorld.se_casse(str(inv[i]["id"])):
					continue
				if w.command(c.owner, {"k": "break" if casser else "sell", "i": i, "src": "prog"}) != "":
					break   # sac plein, ou pas de marchand : on s'arrete
		"g_each":
			var l: Array = w.chars[c.owner]["inv"].filter(func(s: Variant) -> bool: return s != null and _tri(c, s, p))
			if not l.is_empty() and not (b.get("c", []) as Array).is_empty():
				t["stack"].append({"l": b["c"], "i": 0, "k": "game", "items": l, "avant": t.get("objet")})
				t["objet"] = l.pop_front()
		"g_it_equip", "g_it_break", "g_it_sell", "g_it_pet":
			var i := _it_place(c)
			if i < 0:
				w.tell(me, Langue.m("prog.je_n_ai_pas_cet_objet"), "warn")
				return "yield"
			var it: Dictionary = w.chars[c.owner]["inv"][i]
			match str(b["t"]):
				"g_it_equip": return _do(c, t, {"k": "equip", "i": i, "slot": w.place_de(me, it)}, false)
				"g_it_break": return _do(c, t, {"k": "break", "i": i}, false)
				"g_it_sell": return _do(c, t, {"k": "sell", "i": i}, false)
			return _do(c, t, {"k": "pet_put", "i": i, "n": int(it.get("q", 1))}, false)
		"g_run_log":
			w.ecrire_bilan(c.owner)
		"g_run_zero":
			w.bilans[c.owner] = {"t0": w.time}
		"g_pet_tri":
			w.pet_tri[c.owner] = [[str(p.get("fi", "tout")), str(p.get("qs", "tout")), str(p.get("nv", "tout"))]]
		"g_pet_tri_add":   # sans « ne ramasse que » avant, il ramasse deja tout
			var tri: Array = w.pet_tri.get(c.owner, [])
			var r := [str(p.get("fi", "tout")), str(p.get("qs", "tout")), str(p.get("nv", "tout"))]
			if not tri.is_empty() and tri.size() < 20 and not tri.has(r):
				tri.append(r)
		"g_pet_call", "g_pet_home":
			var here: RpgWorld.Ent = w.ents.get(me.pet)
			var kind := str(p.get("fa", "")) if str(b["t"]) == "g_pet_call" else (here.type if here != null else "")
			if (here != null and here.type == kind) == (str(b["t"]) == "g_pet_call"):
				return ""   # deja la, ou deja parti
			for i in w.chars[c.owner]["inv"].size():
				var s = w.chars[c.owner]["inv"][i]
				if s != null and str(RpgData.item(str(s["id"])).get("familier", "")) == kind:
					w.command(c.owner, {"k": "use", "i": i, "src": "prog"})
					return ""
			w.tell(me, Langue.m("prog.il_me_faut_son_sifflet"), "warn")
		"g_pet_garde":
			w.command(c.owner, {"k": "pet_garde", "on": str(p.get("ds", "")) == "sien", "src": "prog"})
		"g_pet_put", "g_pet_take", "g_pet_put_all", "g_pet_take_all":
			_pet_items(c, me, b, p)
		"g_repair":
			w.command(c.owner, {"k": "repair", "src": "prog"})
		"g_suit_on", "g_suit_off":
			w.command(c.owner, {"k": "job_suit", "on": str(b["t"]) == "g_suit_on", "src": "prog"})
		"g_cart_out":
			if not w.ents.has(me.cart):
				var bag: Array = w.chars[c.owner]["inv"]
				var slot := -1
				for i in bag.size():
					if bag[i] != null and str(RpgData.item(str(bag[i]["id"])).get("type", "")) == "transport":
						slot = i
						break
				if slot < 0:
					w.tell(me, Langue.m("prog.je_n_ai_pas_de_carte_de"), "warn")
				else:
					w.command(c.owner, {"k": "use", "i": slot, "src": "prog"})
		"g_cart_in":
			if w.ents.has(me.cart):
				w.command(c.owner, {"k": "cart_dismiss", "src": "prog"})
		"g_ride", "g_unride":
			var up := str(b["t"]) == "g_ride"
			return _do(c, t, {"k": "cart_ride", "on": up}, up)
		"g_goods_buy":
			w.command(c.owner, {"k": "goods_buy", "g": str(p.get("ma", "")), "n": int(_num(c, p.get("n", "1"))), "src": "prog"})
		"g_goods_sell":
			w.command(c.owner, {"k": "goods_sell", "src": "prog"})
		"g_attack_cart", "g_attack_job":
			var best: RpgWorld.Ent = null
			var bd := 600.0
			for o: RpgWorld.Ent in w.near_ents(me.pos, 1):
				var ok := false
				if str(b["t"]) == "g_attack_cart":
					ok = o.kind == "pet" and o.type.begins_with("transport_") and not o.dead and w.can_hit(me, o)
				else:
					ok = o.kind == "pc" and not o.dead and w._pvp_why(me, o) == ""
				if ok and o.pos.distance_to(me.pos) < bd:
					bd = o.pos.distance_to(me.pos)
					best = o
			if best == null:
				w.tell(me, Langue.m("prog.je_ne_vois_personne_a_attaquer"), "warn")
				return "yield"
			c.vars["__cible"] = float(best.id)
			return _do(c, t, {"k": "attack", "t": best.id}, false)
		"g_quest_accept":
			for q in w.quests_available(c.owner):
				if not w.near_pnj(me, str(RpgData.quest(str(q))["pnj"])):
					continue
				w.command(c.owner, {"k": "quest_accept", "q": q, "src": "prog"})
		"g_quest_done":
			for q in w.quests_ready(c.owner):
				if not w.near_pnj(me, RpgQuetes.receveur(str(q))):
					continue
				w.command(c.owner, {"k": "quest_done", "q": q, "src": "prog"})
		"g_revive":
			w.command(c.owner, {"k": "respawn", "src": "prog"})
		_:
			return "?"
	return ""


# ---------------------------------------------------------------- sauvegarde du programme
# Gardee avec le Gloupon (sur le serveur) : elle survit a l'arret du programme et a la deconnexion.
const MEM_VARS := 20       # variables sauvegardees au plus
const MEM_LISTS := 5       # listes sauvegardees au plus
const MEM_ITEMS := 100     # elements par liste sauvegardee
const MEM_TEXT := 60       # caracteres par texte sauvegarde


static func _mem_value(v: Variant, lg := "") -> Variant:
	if v is float or v is int:
		return float(v)
	return Langue.lire(str(v), lg).substr(0, MEM_TEXT)   # un code coupé en deux ne se lirait plus


func _memory(c: Ctx, me: RpgWorld.Ent, k: String, p: Dictionary) -> void:
	var w := world()
	var ch: Dictionary = w.chars[c.owner]
	if not (ch.get("memoire") is Dictionary):
		ch["memoire"] = {"v": {}, "l": {}}
	var mem: Dictionary = ch["memoire"]
	var vs: Dictionary = mem.get("v", {})
	var ls: Dictionary = mem.get("l", {})
	mem["v"] = vs
	mem["l"] = ls
	match k:
		"save_var":
			var n := str(p.get("v", "")).substr(0, 30)
			if not vs.has(n) and vs.size() >= MEM_VARS:
				w.tell(me, Langue.m("prog.sauvegarde_pleine_variables_au", [MEM_VARS]), "warn")
				return
			vs[n] = _mem_value(c.vars.get(n, 0.0), _lg(c))
		"load_var":
			var n := str(p.get("v", ""))
			if vs.has(n):
				_setv(c, n, vs[n])
			else:
				w.tell(me, Langue.m("prog.rien_de_sauvegarde_pour", [n]), "info")
		"save_list":
			var n := str(p.get("l", "")).substr(0, 30)
			if not ls.has(n) and ls.size() >= MEM_LISTS:
				w.tell(me, Langue.m("prog.sauvegarde_pleine_listes_au", [MEM_LISTS]), "warn")
				return
			var src := _list(c, n)
			var out: Array = []
			for x in src.slice(0, MEM_ITEMS):
				out.append(_mem_value(x, _lg(c)))
			if src.size() > MEM_ITEMS:
				w.tell(me, Langue.m("prog.seuls_les_premiers_elements_de", [MEM_ITEMS, n]), "warn")
			ls[n] = out
		"load_list":
			var n := str(p.get("l", ""))
			if ls.has(n):
				var l := _list(c, n)
				l.clear()
				l.append_array((ls[n] as Array).duplicate())
			else:
				w.tell(me, Langue.m("prog.rien_de_sauvegarde_pour_la", [n]), "info")
		"forget_all":
			ch["memoire"] = {"v": {}, "l": {}}


func _cid_name(cid: String) -> String:
	var ch: Dictionary = world().chars.get(cid, {})
	return str(ch.get("nom", ""))


func _leader_cid(cid: String) -> String:
	var w := world()
	var pid := str(w.party_of.get(cid, ""))
	return str(w.parties[pid]["chef"]) if pid != "" else cid


func _find_mob(c: Ctx, me: RpgWorld.Ent, kind: String, p: Dictionary) -> RpgWorld.Ent:
	var w := world()
	var best: RpgWorld.Ent = null
	var bd := 900.0
	var mt := str(p.get("mo", ""))
	var lo := _num(c, p.get("a", "1"))
	var hi := _num(c, p.get("b", "100"))
	for o: RpgWorld.Ent in w.near_ents(me.pos, 1):
		if o.kind != "mob" or o.dead or w.in_town(o.pos) or w.is_unreachable(c.owner, o.id):
			continue
		if kind == "g_target_type" and o.type != mt:
			continue
		if kind == "g_target_lvl" and (o.level < lo or o.level > hi):
			continue
		var d := o.pos.distance_to(me.pos)
		if d < bd:
			bd = d
			best = o
	return best


## o correspond-il au choix « cq » (monstre, bandit de convoi, joueur d'un metier, joueur ennemi, transport...) ?
func _is_who(me: RpgWorld.Ent, o: RpgWorld.Ent, who: String) -> bool:
	var w := world()
	if o == me:
		return false
	match who:
		"monstre": return o.kind == "mob"
		"bandit": return o.kind == "mob" and o.bandit_of != 0
		"voleur", "marchand", "chasseur": return w.suited(o) and w.job_of(o.cid) == who
		"pvp": return o.kind == "pc" and w.can_hit(me, o)
		"transport": return o.kind == "pet" and w.can_hit(me, o)
		"ennemi": return w.can_hit(me, o)
	return false


## Le plus proche qui correspond au choix. Ceux que je peux attaquer passent avant les autres
## (un marchand peut cibler un chasseur ami, pour le suivre).
func _find_who(c: Ctx, me: RpgWorld.Ent, who: String) -> RpgWorld.Ent:
	var w := world()
	var best: RpgWorld.Ent = null
	var bd := INF
	for o: RpgWorld.Ent in w.near_ents(me.pos, 1):
		if o.dead or w.is_unreachable(c.owner, o.id) or not _is_who(me, o, who):
			continue
		if o.kind == "mob" and w.in_town(o.pos):
			continue
		var d := o.pos.distance_to(me.pos)
		if d > 900.0:
			continue
		if not w.can_hit(me, o):
			d += 10000.0
		if d < bd:
			bd = d
			best = o
	return best


## Donner des objets au familier ou les lui reprendre : n fois un objet, ou toute une sorte (« fs »).
func _pet_items(c: Ctx, me: RpgWorld.Ent, b: Dictionary, p: Dictionary) -> void:
	var w := world()
	var put := str(b["t"]).begins_with("g_pet_put")
	var all := str(b["t"]).ends_with("_all")
	var ob := str(p.get("ob", ""))
	var left := 1000000 if all else int(_num(c, p.get("n", "1")))
	if not w.ents.has(me.pet):
		w.tell(me, Langue.m("jeu.mon_familier_n_est_pas_la"), "warn")
		return
	var bag: Array = w.chars[c.owner]["inv"] if put else w.pet_bag(c.owner)
	var seen := false
	for i in bag.size():
		if left <= 0:
			return
		if bag[i] == null or RpgQuetes.est_objet_de_quete(str(bag[i]["id"])):
			continue
		if not (_tri(c, bag[i], p) if all else str(bag[i]["id"]) == ob):
			continue
		if put and all and RpgWorld.is_pet_item(str(bag[i]["id"])):   # refusé : on passe aux objets suivants
			continue
		seen = true
		var q := mini(left, int(bag[i]["q"]))
		if w.command(c.owner, {"k": "pet_put" if put else "pet_take", "i": i, "n": q, "src": "prog"}) != "":
			return   # plein : on s'arrete la
		left -= q
	if not seen and not all:
		w.tell(me, Langue.m("prog.je_n_ai_pas_de" if put else "prog.mon_familier_n_a_pas_de", [RpgData.label(ob)]), "warn")


## L'objet correspond-il aux menus de ce bloc (sorte, sceau, niveau) ?
func _tri(c: Ctx, it: Dictionary, p: Dictionary) -> bool:
	return RpgWorld.tri_ok(it, str(p.get("fi", p.get("fs", "tout"))), str(p.get("qs", "tout")), str(p.get("nv", "tout")), int(world().chars[c.owner]["niveau"]))


## « cet objet » : le dernier trouve dans mon sac, chaque fil du programme a le sien. Sa case, ou -1 s'il n'est plus dans le sac.
func _it_place(c: Ctx) -> int:
	var it: Variant = c.cur_thread.get("objet")
	var inv: Array = world().chars[c.owner]["inv"]
	for i in inv.size():
		if it is Dictionary and inv[i] != null and is_same(inv[i], it):
			return i
	return -1


## « pour chaque objet de mon sac » : le suivant qui est encore dans le sac.
func _game_next(c: Ctx, t: Dictionary, f: Dictionary) -> bool:
	while not (f["items"] as Array).is_empty():
		t["objet"] = f["items"].pop_front()
		if _it_place(c) >= 0:
			return true
	t["objet"] = f["avant"]
	return false


func _find_drop(c: Ctx, me: RpgWorld.Ent, p: Dictionary) -> RpgWorld.Ent:
	var best: RpgWorld.Ent = null
	var bd := 320.0
	for o: RpgWorld.Ent in world().near_ents(me.pos, 1):
		if o.kind != "drop" or (o.cid != "" and o.cid != c.owner) or not _tri(c, o.item, p) or world().is_unreachable(c.owner, o.id):
			continue
		if RpgWorld.is_goods(str(o.item["id"])) and not world().can_load(me):
			continue   # pas de transport (ou plein) : on ne s'acharne pas sur des caisses impossibles a prendre
		if o.prio != "" and o.prio != c.owner and world().time < o.prio_t:
			continue
		var d := o.pos.distance_to(me.pos)
		if d < bd:
			bd = d
			best = o
	return best


## Entite visible (meme zone que moi), sinon null.
func _ent(c: Ctx, v) -> RpgWorld.Ent:
	var me := _me(c)
	var o: RpgWorld.Ent = world().ents.get(int(_num(c, v)))
	if o == null or me == null or o.pos.distance_to(me.pos) > 1200.0:
		return null
	return o


## Comme _ent, mais un membre de mon groupe (ou son transport) se retrouve aussi de loin.
func _known(c: Ctx, v) -> RpgWorld.Ent:
	var w := world()
	var me := _me(c)
	var o: RpgWorld.Ent = w.ents.get(int(_num(c, v)))
	if o == null or me == null:
		return null
	var who: RpgWorld.Ent = w.ents.get(o.owner) if o.kind == "pet" else o
	if who != null and who.kind == "pc" and w.party_members(c.owner).has(who.cid):
		return o
	return o if o.pos.distance_to(me.pos) <= 1200.0 else null


## Le joueur qui porte ce nom : dans mon groupe, ou pres de moi.
func _by_name(c: Ctx, me: RpgWorld.Ent, nm: String) -> RpgWorld.Ent:
	var w := world()
	var q := nm.strip_edges().to_lower()
	if q == "":
		return null
	for m in w.party_members(c.owner):
		if _cid_name(str(m)).to_lower() == q:
			return w.pc(str(m))
	for o: RpgWorld.Ent in w.near_ents(me.pos, 2):
		if o.kind == "pc" and o.name.to_lower() == q and o.pos.distance_to(me.pos) <= 1200.0:
			return o
	return null


## Le membre de mon groupe qui fait ce metier : debout, puis en tenue, puis le plus proche de moi.
func _by_job(c: Ctx, me: RpgWorld.Ent, job: String) -> RpgWorld.Ent:
	var w := world()
	var best: RpgWorld.Ent = null
	var bd := INF
	for m in w.party_members(c.owner):
		var o := w.pc(str(m))
		if o == null or o == me or w.job_of(o.cid) != job:
			continue
		var d := o.pos.distance_to(me.pos) + (0.0 if w.suited(o) else 1e6) + (1e7 if o.dead else 0.0)
		if d < bd:
			bd = d
			best = o
	return best


## Celui qui attaque o (ou son transport). Si j'en combats deja un, c'est lui ; sinon le plus proche que je peux frapper.
func _attacker_of(me: RpgWorld.Ent, o: RpgWorld.Ent) -> RpgWorld.Ent:
	var w := world()
	var best: RpgWorld.Ent = null
	var bd := INF
	for a: RpgWorld.Ent in w.attackers_of(o):
		if a.id == int(me.task.get("t", 0)) and str(me.task.get("k", "")) in ["attack", "skill"]:
			return a
		var d := a.pos.distance_to(me.pos) + (0.0 if w.can_hit(me, a) else 1e6)
		if d < bd:
			bd = d
			best = a
	return best


# ------------------------------------------------------------ capteurs

## Membre du groupe proche le plus blesse (moi compris), ou null si tout le monde est en pleine forme.
func _ally_low(me: RpgWorld.Ent) -> RpgWorld.Ent:
	var best: RpgWorld.Ent = null
	for o: RpgWorld.Ent in world().party_near(me):
		if o.hp < o.hp_max and (best == null or o.hp / o.hp_max < best.hp / best.hp_max):
			best = o
	return best


static func _id(o: RpgWorld.Ent) -> float:
	return float(o.id) if o != null else 0.0


func _game_rep(c: Ctx, n: Dictionary) -> Variant:
	var w := world()
	var me := _me(c)
	if me == null:
		return null
	var ch: Dictionary = w.chars[c.owner]
	match str(n.get("t", "")):
		"g_level": return float(ch["niveau"])
		"g_hp": return snappedf(me.hp, 1.0)
		"g_hp_pct": return roundf(me.hp / maxf(1.0, me.hp_max) * 100.0)
		"g_mp": return snappedf(me.mp, 1.0)
		"g_mp_pct": return roundf(me.mp / maxf(1.0, me.mp_max) * 100.0)
		"g_gold": return float(ch["or"])
		"g_points": return float(ch["points"])
		"g_sp": return float(ch["sp"])
		"g_xp_pct": return roundf(float(ch["xp"]) / maxf(1.0, RpgData.xp_need(RpgData.niveau_vu(ch))) * 100.0)
		"g_count": return float(w.count_item(c.owner, str(n.get("ob", ""))))
		"g_free": return float(w.free_slots(c.owner))
		"g_target": return to_num(c.vars.get("__cible", 0.0))
		"g_target_label":
			var o: RpgWorld.Ent = w.ents.get(int(to_num(c.vars.get("__cible", 0.0))))
			return o.name if o != null else ""
		"g_group_count": return float(w.party_members(c.owner).size())
		"g_group_name":
			var ms := w.party_members(c.owner)
			var i := int(_num(c, n.get("a"))) - 1
			return _cid_name(str(ms[i])) if i >= 0 and i < ms.size() else ""
		"g_leader_name": return _cid_name(_leader_cid(c.owner))
		"g_my_name": return me.name
		"g_member_id":
			var ms := w.party_members(c.owner)
			var i := int(_num(c, n.get("a"))) - 1
			return _id(w.pc(str(ms[i]))) if i >= 0 and i < ms.size() else 0.0
		"g_leader_id": return _id(w.pc(_leader_cid(c.owner)))
		"g_player_id": return _id(_by_name(c, me, _text(c, n.get("a"))))
		"g_job_id": return _id(_by_job(c, me, str(n.get("jb", "marchand"))))
		"g_is_job":
			var o := _known(c, n.get("a"))
			return o != null and o.kind == "pc" and w.job_of(o.cid) == str(n.get("jb", "marchand"))
		"g_cart_of":
			var o := _known(c, n.get("a"))
			return _id(w.ents.get(o.cart)) if o != null and o.kind == "pc" else 0.0
		"g_attacked_id":
			var o := _known(c, n.get("a"))
			return o != null and not w.attackers_of(o).is_empty()
		"g_attacker_of":
			var o := _known(c, n.get("a"))
			return _id(_attacker_of(me, o)) if o != null else 0.0
		"g_has_target":
			var o: RpgWorld.Ent = w.ents.get(int(to_num(c.vars.get("__cible", 0.0))))
			return o != null and not o.dead
		"g_target_is":
			var o: RpgWorld.Ent = w.ents.get(int(to_num(c.vars.get("__cible", 0.0))))
			return o != null and _is_who(me, o, str(n.get("cq", "monstre")))
		"g_target_dead":
			var o: RpgWorld.Ent = w.ents.get(int(to_num(c.vars.get("__cible", 0.0))))
			return o == null or o.dead
		"g_near_mob":
			var o := _find_mob(c, me, "g_target_near", {})
			return float(o.id) if o != null else 0.0
		"g_dist":   # un membre du groupe : la vraie distance, meme de loin
			var o := _known(c, n.get("a"))
			return roundf(o.pos.distance_to(me.pos)) if o != null else -1.0
		"g_hp_of":
			var o := _known(c, n.get("a"))
			return snappedf(o.hp, 1.0) if o != null else 0.0
		"g_hp_pct_of":
			var o := _known(c, n.get("a"))
			return roundf(o.hp / maxf(1.0, o.hp_max) * 100.0) if o != null else 0.0
		"g_lvl_of":
			var o := _known(c, n.get("a"))
			return float(o.level) if o != null else 0.0
		"g_in_town": return w.in_town(me.pos)
		"g_fighting": return w.time - me.fight_t < 3.0
		"g_following": return str(me.task.get("k", "")) == "follow"
		"g_attacking": return str(me.task.get("k", "")) in ["attack", "skill"]   # aussi pendant que je m'approche de ma cible
		"g_attacked": return w.time - float(w.attacked_at.get(c.owner, -99.0)) < 3.0   # un coup reçu, même esquivé
		"g_drops":
			var k := 0
			for o: RpgWorld.Ent in w.near_ents(me.pos, 1):
				if o.kind == "drop" and (o.cid == "" or o.cid == c.owner) and o.pos.distance_to(me.pos) < 320.0:
					k += 1
			return float(k)
		"g_worn": return w.repair_cost(c.owner) > 0
		"g_cargo": return float(w.cargo_count(c.owner))
		"g_cargo_free": return float(maxi(0, w.cargo_cap(c.owner) - w.cargo_count(c.owner)))
		"g_cart_hp":
			var p: RpgWorld.Ent = w.ents.get(me.cart)
			return roundf(p.hp / maxf(1.0, p.hp_max) * 100.0) if p != null else 0.0
		"g_cart_dist":
			var p: RpgWorld.Ent = w.ents.get(me.cart)
			if p == null:
				return -1.0
			return 0.0 if w.is_riding(me) else roundf(p.pos.distance_to(me.pos))
		"g_job_lvl": return float(w.job_level(c.owner))
		"g_has_cart": return w.ents.has(me.cart)
		"g_riding": return w.is_riding(me)
		"g_suited": return w.suited(me)
		"g_x": return roundf(me.pos.x)
		"g_y": return roundf(w.block_y(me.pos.y))
		"g_quest_ready": return not w.quests_ready(c.owner).is_empty()
		"g_dead": return me.dead
		"g_ally_low":
			var a := _ally_low(me)
			return roundf(a.hp / maxf(1.0, a.hp_max) * 100.0) if a != null else 100.0
		"g_allies": return float(w.party_near(me).size() - 1)
		"g_skill_ready": return w.skill_ready(me, str(n.get("sk", ""))) == ""
		"g_knows": return ch.get("competences", {}).has(str(n.get("sk", "")))
		"g_mastery": return float(ch.get("maitrises", {}).get(str(n.get("ar", "")), 0))
		"g_bad_state": return RpgWorld.bad_state(me, str(n.get("ms", "tous")))
		"g_count_tri":
			var nb := 0
			for s in ch["inv"]:
				if s != null and _tri(c, s, n):
					nb += int(s.get("q", 1))
			return float(nb)
		"g_has_tri":
			for s in ch["inv"]:
				if s != null and _tri(c, s, n):
					c.cur_thread["objet"] = s
					return true
			return false
		"g_wear_tri": return ch["eq"].values().any(func(s: Variant) -> bool: return s != null and _tri(c, s, n))
		"g_it_is", "g_it_ob", "g_it_better", "g_it_lvl", "g_it_plus", "g_it_opt", "g_it_price", "g_it_name":
			var i := _it_place(c)
			if i < 0:
				return false if str(n["t"]) in ["g_it_is", "g_it_ob", "g_it_better"] else ("" if str(n["t"]) == "g_it_name" else 0.0)
			var it: Dictionary = ch["inv"][i]
			match str(n["t"]):
				"g_it_is": return _tri(c, it, n)
				"g_it_ob": return str(it["id"]) == str(n.get("ob", ""))
				"g_it_better": return w.mieux(me, it)
				"g_it_lvl": return float(RpgWorld.niveau_de(it))
				"g_it_plus": return float(it.get("plus", 0))
				"g_it_opt": return float((it.get("opt", {}) as Dictionary).get(str(n.get("oi", "")), 0))
				"g_it_price": return float(RpgWorld.sell_price(it))
			return RpgData.item_name(it)
		"g_run": return w.bilan(c.owner, str(n.get("bi", "xp")))
		"g_run_h": return roundf(w.bilan(c.owner, str(n.get("bi", "xp"))) / maxf(1.0 / 60.0, w.bilan_temps(c.owner) / 3600.0))
		"g_run_mob": return w.bilan(c.owner, "mo:" + str(n.get("mo", "")))
		"g_run_ob": return w.bilan(c.owner, "ob:" + str(n.get("ob", "")))
		"g_pet_count": return float(RpgWorld.count_in(w.pet_bag(c.owner), str(n.get("ob", ""))))
		"g_pet_free": return float(w.pet_bag(c.owner).count(null))
		"g_has_pet": return w.ents.has(me.pet)
		"g_pet_keeps": return bool(ch.get("fam_garde", false))
		"g_has_buff": return me.buffs.has(str(n.get("bf", "")))
		"g_has_buff_id":
			var o := _known(c, n.get("a"))
			var bf := str(n.get("bf", ""))
			return o != null and o.buffs.has(bf) and not (bf == "vitesse" and RpgWorld.bad_state(o, bf))   # ralenti : pas l'effet vitesse
	return null
