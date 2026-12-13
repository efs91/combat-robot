class_name RtsAI
extends RefCounted
## Intelligences artificielles du mode RTS. Elles utilisent EXACTEMENT les memes blocs que les eleves
## (aucune information cachee, memes regles). Le niveau depend seulement de la qualite du programme.
## Les eleves peuvent ouvrir, copier et modifier ces programmes.

const LEVELS := {
	# first : pas d'attaque avant ce temps (s) ; queue : unites max en file a la caserne
	"facile": {"vill": 5, "attack": 6, "wait": "6", "farms": 0, "barracks": 1, "tech": false, "first": 600, "queue": 1},
	"moyen": {"vill": 14, "attack": 10, "wait": "2", "farms": 2, "barracks": 1, "tech": true, "first": 240, "queue": 3},
	"difficile": {"vill": 22, "attack": 12, "wait": "1", "farms": 4, "barracks": 2, "tech": true, "first": 0, "queue": 3},
}


static func B(t: String, p := {}, c := [], e := []) -> Dictionary:
	var b := BlockDefs.make(t, p)
	if not c.is_empty():
		b["c"] = c
	if not e.is_empty():
		b["e"] = e
	return b


static func R(t: String, k := {}) -> Dictionary:
	return BlockDefs.make_rep(t, k)


static func lt(a, b) -> Dictionary:
	return R("lt", {"a": a, "b": b})


static func gt(a, b) -> Dictionary:
	return R("gt", {"a": a, "b": b})


static func eq(a, b) -> Dictionary:
	return R("eq", {"a": a, "b": b})


static func both(a, b) -> Dictionary:
	return R("and", {"a": a, "b": b})


static func either(a, b) -> Dictionary:
	return R("or", {"a": a, "b": b})


static func V(name: String) -> Dictionary:
	return R("var", {"v": name})


static func stock(r: String) -> Dictionary:
	return R("stock", {"rs": r})


## Construire bt avec le premier villageois, au plus une fois toutes les 25 s (variable "timer").
static func _build_step(bt: String, cond: Dictionary, timer: String) -> Dictionary:
	return B("if", {"cond": both(both(cond, R("can_build", {"bt": bt})),
			both(gt(R("game_time"), V(timer)), eq(R("len", {"l": "chantiers"}), "0")))}, [
		B("fill_u", {"l": "villageois", "ut": "villageois"}),
		B("order_build", {"id": R("item", {"a": "1", "l": "villageois"}), "bt": bt,
			"x": R("spot_x", {"bt": bt}), "y": R("spot_y", {"bt": bt})}),
		B("set_var", {"v": timer, "n": R("add", {"a": R("game_time"), "b": "25"})}),
	])


## Programme global de l'IA (une seule pile principale + la defense).
static func program(level: String) -> Array:
	var L: Dictionary = LEVELS.get(level, LEVELS["moyen"])
	var assign := B("for_each", {"v": "v", "l": "inactifs"}, [
		B("change_var", {"n": "1", "v": "tour"}),
		B("if", {"cond": gt(V("tour"), "4")}, [B("set_var", {"v": "tour", "n": "1"})]),
		# tour 1 : nourriture (si peu) ; tours 2-3 : bois ; tour 4 : metal ou pierre
		B("if_else", {"cond": lt(V("tour"), "4")},
			[B("if_else", {"cond": both(eq(V("tour"), "1"), lt(stock("nourriture"), "150"))},
				[B("order", {"id": V("v"), "ac": "recolter_nourriture", "x": "0", "y": "0"})],
				[B("order", {"id": V("v"), "ac": "recolter_bois", "x": "0", "y": "0"})])],
			[B("if_else", {"cond": lt(stock("metal"), stock("pierre"))},
				[B("order", {"id": V("v"), "ac": "recolter_metal", "x": "0", "y": "0"})],
				[B("order", {"id": V("v"), "ac": "recolter_pierre", "x": "0", "y": "0"})])]),
	])
	var loop: Array = [
		B("fill_q", {"l": "inactifs", "q": "villageois_inactifs"}),
		assign,
		B("fill_q", {"l": "chantiers", "q": "chantiers"}),
		# un chantier attend : un villageois va le terminer
		B("if", {"cond": both(gt(R("len", {"l": "chantiers"}), "0"), gt(R("game_time"), V("t_aide")))}, [
			B("fill_u", {"l": "villageois", "ut": "villageois"}),
			B("order", {"id": R("item", {"a": "1", "l": "villageois"}), "ac": "construire",
				"x": R("item", {"a": "1", "l": "chantiers"}), "y": "0"}),
			B("set_var", {"v": "t_aide", "n": R("add", {"a": R("game_time"), "b": "20"})}),
		]),
		B("if", {"cond": both(both(lt(R("count_u", {"ut": "villageois"}), str(L["vill"])), lt(R("queue_bt", {"bt": "hotel_de_ville"}), "2")),
				gt(R("pop_left"), "0"))},
			[B("produce", {"ut": "villageois"})]),
		_build_step("maison", lt(R("pop_left"), "3"), "t_maison"),
		_build_step("caserne", both(gt(R("count_u", {"ut": "villageois"}), "5"),
			lt(R("count_b", {"bt": "caserne"}), str(L["barracks"]))), "t_caserne"),
	]
	if int(L["farms"]) > 0:
		loop.append(_build_step("ferme", both(gt(R("count_u", {"ut": "villageois"}), "7"),
			lt(R("count_b", {"bt": "ferme"}), str(L["farms"]))), "t_ferme"))
	if L["tech"]:
		loop.append(_build_step("universite", both(gt(R("count_u", {"ut": "villageois"}), "10"),
			lt(R("count_b", {"bt": "universite"}), "1")), "t_univ"))
		loop.append(B("if", {"cond": both(gt(R("count_b", {"bt": "universite"}), "0"),
			R("tech_ok", {"tc": "archerie"}))}, [B("research", {"tc": "archerie"})]))
	loop.append(B("if", {"cond": both(both(gt(R("count_b", {"bt": "caserne"}), "0"), lt(R("queue_bt", {"bt": "caserne"}), str(L["queue"]))), gt(R("pop_left"), "1"))}, [
		B("if_else", {"cond": both(R("tech_done", {"tc": "archerie"}), gt(stock("bois"), stock("metal")))},
			[B("produce", {"ut": "soldat_arc"})], [B("produce", {"ut": "soldat_epee"})]),
	]))
	loop.append(B("fill_q", {"l": "armee", "q": "militaires_libres"}))
	loop.append(B("if", {"cond": both(gt(R("len", {"l": "armee"}), str(int(L["attack"]) - 1)),
			gt(R("game_time"), str(int(L["first"]))))}, [
		B("fill_q", {"l": "cibles", "q": "batiments_ennemis"}),
		B("if_else", {"cond": gt(R("len", {"l": "cibles"}), "0")},
			[B("order_l", {"l": "armee", "ac": "attaquer_pos", "x": R("x_of", {"a": R("item", {"a": "1", "l": "cibles"})}),
				"y": R("y_of", {"a": R("item", {"a": "1", "l": "cibles"})})})],
			[B("order_l", {"l": "armee", "ac": "explorer", "x": "0", "y": "0"})]),
	]))
	loop.append(B("wait", {"n": str(L["wait"])}))
	var main := BlockDefs.make_stack([B("start"), B("set_var", {"v": "tour", "n": "0"}), B("forever", {}, loop)], 20, 20)
	# defense : un batiment est attaque -> l'armee disponible y va
	var defend := BlockDefs.make_stack([B("ev_damaged"),
		B("fill_q", {"l": "defense", "q": "militaires_libres"}),
		B("order_l", {"l": "defense", "ac": "attaquer_pos", "x": R("x_of", {"a": R("msg_from")}),
			"y": R("y_of", {"a": R("msg_from")})}),
	], 20, 900)
	return BlockDefs.sanitize([main, defend])
