extends RefCounted

# Les boutiques et la maison des quêtes ouvrent vers le sud.
const SHOPS := {
	"Marchande de potions": ["⟦lieu.apothicaire⟧", Vector2i(-19, -10), Vector2i(9, 8), "427764", "potion_vie_1"],
	"Marchand d'armes": ["⟦lieu.vendeur_d_armes⟧", Vector2i(19, -10), Vector2i(11, 9), "873e32", "epee_1"],
	"Marchande d'armures": ["⟦lieu.armurerie⟧", Vector2i(19, 16), Vector2i(11, 9), "53647d", "torse_lourde_1"],
	"Marchande de bijoux": ["⟦lieu.bijouterie⟧", Vector2i(-19, 16), Vector2i(9, 8), "74526e", "bague_1"],
	"Maître des quêtes": ["⟦lieu.maison_des_quetes⟧", Vector2i(0, -17), Vector2i(13, 10), "586d87", "parchemin_retour_1"],
}
const PLAZA := {
	"Forgeron (réparations)": Vector2i(11, -7),
	"Gardien du coffre": Vector2i(-7, 7),
	"Maître d'armes (compétences)": Vector2i(7, 11),
	"Alchimiste": Vector2i(-11, -7),
	"Téléporteur": Vector2i(7, -11),
	"Maître des métiers": Vector2i(-7, -11),
	"Comptoir des marchandises": Vector2i(-11, 6),
	"Vendeur de transports": Vector2i(11, 6),
}

# Le portail à côté de chaque téléporteur : mètres depuis le centre de la ville (X vers l'est, Z vers le sud), orientation.
# Tourné vers le PNJ, à 3,5 m de lui, sur le sol le plus plat autour. Obstacle pour le serveur, objet 3D dans portail.gd.
const PORTAILS := {
	"ville_1": [10.77, -20.66, 1.96], "ville_2": [16.0, -43.5, 0.0], "ville_3": [-14.66, -29.23, -0.39],
	"ville_4": [27.23, -16.66, -1.96], "ville_5": [12.48, -34.48, -0.79], "ville_6": [9.23, -37.34, -1.18],
	"ville_7": [-46.0, -49.5, 0.0],
}

# Le stand du marché des joueurs : mètres depuis le centre de la ville (X vers l'est, Z vers le sud), orientation (0 : tourné vers le sud).
# Obstacle pour le serveur, objet 3D dans stand_marche.gd ; la marchande est devant le comptoir, à droite.
const MARCHES := {
	"ville_1": [-3.0, 29.0, 1.571], "ville_2": [21.0, 25.0, 0.0], "ville_3": [-27.0, -15.0, 0.0],
	"ville_4": [35.0, -35.0, 0.0], "ville_5": [-15.0, -7.0, 0.0], "ville_6": [9.0, -11.0, 0.0],
	"ville_7": [9.0, 11.0, 0.0],
}
const STAND := Vector2(1.9, 1.4)   # demi-largeur et demi-profondeur

# Boutiques dans l'ordre armes, armures, potions, bijoux et quêtes.
const SHOP_PLACEMENT := {
	"ville_2": [Vector2i(-30, 2), Vector2i(23, -10), Vector2i(-23, -26), Vector2i(27, 24), Vector2i(1, -30)],
	"ville_3": [Vector2i(19, -22), Vector2i(35, 0), Vector2i(-25, 22), Vector2i(-20, -23), Vector2i(-5, 25)],
	"ville_4": [Vector2i(27, -25), Vector2i(-27, 20), Vector2i(-25, -26), Vector2i(24, 22), Vector2i(6, -23)],
	"ville_5": [Vector2i(25, 25), Vector2i(32, -19), Vector2i(-20, -22), Vector2i(-29, 21), Vector2i.ZERO],
	"ville_6": [Vector2i(13, -32), Vector2i(32, -9), Vector2i(-28, 17), Vector2i(-23, -23), Vector2i(6, 28)],
	"ville_7": [Vector2i(-30, -10), Vector2i(32, 15), Vector2i(3, 32), Vector2i(24, -23), Vector2i(-9, -32)],
}
const SHOP_ROLES := ["Marchand d'armes", "Marchande d'armures", "Marchande de potions",
	"Marchande de bijoux", "Maître des quêtes"]

# Positions des PNJ en plein air, dans le même ordre de métiers que PLAZA.
const OUTDOOR_PLACEMENT := {
	"ville_2": [Vector2i(-36, 16), Vector2i(-17, 7), Vector2i(-8, 24), Vector2i(-27, -13),
		Vector2i(8, -20), Vector2i(-12, -9), Vector2i(14, 15), Vector2i(33, 5)],
	"ville_3": [Vector2i(36, 11), Vector2i(-16, 33), Vector2i(19, 17), Vector2i(-33, 6),
		Vector2i(-8, -13), Vector2i(5, -12), Vector2i(-14, 13), Vector2i(30, 22)],
	"ville_4": [Vector2i(34, -12), Vector2i(-24, -13), Vector2i(-13, 30), Vector2i(-37, 5),
		Vector2i(12, -9), Vector2i(-10, -12), Vector2i(12, 31), Vector2i(37, 22)],
	"ville_5": [Vector2i(33, -8), Vector2i(-10, 4), Vector2i(8, 20), Vector2i(-33, -12),
		Vector2i(5, -16), Vector2i(-11, -9), Vector2i(-12, 30), Vector2i(22, 7)],
	"ville_6": [Vector2i(33, 4), Vector2i(-36, 5), Vector2i(12, 9), Vector2i(-30, -12),
		Vector2i(3, -18), Vector2i(-10, -6), Vector2i(-16, 29), Vector2i(20, 33)],
	"ville_7": [Vector2i(-35, 1), Vector2i(24, 30), Vector2i(-14, 28), Vector2i(15, -12),
		Vector2i(-23, -23), Vector2i(1, -18), Vector2i(34, -6), Vector2i(11, 13)],
}

# Deux à trois axes par ville, dessinés depuis le centre des remparts.
const STREETS := {
	"ville_2": [[Vector2i(-56, -4), Vector2i(-36, -13), Vector2i(-8, -15), Vector2i(18, 1), Vector2i(55, 4)],
		[Vector2i(0, -57), Vector2i(11, -22), Vector2i(13, 13), Vector2i(-8, 34), Vector2i(0, 57)],
		[Vector2i(-42, 18), Vector2i(-16, 18), Vector2i(11, 32), Vector2i(36, 32)]],
	"ville_3": [[Vector2i(-56, 0), Vector2i(-29, 7), Vector2i(-9, -6), Vector2i(20, 10), Vector2i(55, 0)],
		[Vector2i(1, -57), Vector2i(-8, -14), Vector2i(6, 13), Vector2i(19, 31), Vector2i(0, 57)],
		[Vector2i(-36, 35), Vector2i(-17, 36), Vector2i(8, 35), Vector2i(39, 20)]],
	"ville_4": [[Vector2i(-54, 0), Vector2i(-42, -14), Vector2i(40, -14), Vector2i(56, 0)],
		[Vector2i(-37, 30), Vector2i(39, 33), Vector2i(47, 21), Vector2i(39, -14)],
		[Vector2i(0, -56), Vector2i(-10, -14), Vector2i(-12, 29), Vector2i(0, 56)]],
	"ville_5": [[Vector2i(-56, 0), Vector2i(-26, 4), Vector2i(0, 0), Vector2i(29, -5), Vector2i(56, 0)],
		[Vector2i(0, -56), Vector2i(6, -24), Vector2i(0, 0), Vector2i(-9, 29), Vector2i(0, 56)],
		[Vector2i(-37, 29), Vector2i(-9, 29), Vector2i(31, 35)]],
	"ville_6": [[Vector2i(-56, 0), Vector2i(-25, -9), Vector2i(4, -10), Vector2i(33, 3), Vector2i(56, 0)],
		[Vector2i(0, -56), Vector2i(4, -20), Vector2i(-4, 17), Vector2i(-9, 40), Vector2i(0, 56)],
		[Vector2i(-36, 26), Vector2i(-14, 28), Vector2i(14, 41), Vector2i(30, 29)]],
	"ville_7": [[Vector2i(-56, 0), Vector2i(-28, 3), Vector2i(-9, -6), Vector2i(12, 3), Vector2i(39, 3), Vector2i(56, 0)],
		[Vector2i(0, -56), Vector2i(4, -27), Vector2i(12, 3), Vector2i(16, 24), Vector2i(0, 56)],
		[Vector2i(-36, 20), Vector2i(-17, 28), Vector2i(-7, 42), Vector2i(21, 42), Vector2i(40, 26)]],
}
const SQUARES := {
	"ville_1": Rect2i(-12, -12, 25, 25),
	"ville_2": Rect2i(4, 8, 15, 17),
	"ville_3": Rect2i(-16, -12, 20, 16),
	"ville_4": Rect2i(-24, -17, 39, 8),
	"ville_5": Rect2i(-10, -10, 21, 21),
	"ville_6": Rect2i(-13, -13, 22, 14),
	"ville_7": Rect2i(-1, -5, 25, 17),
}


static func plans(rules: Dictionary, varied: bool) -> Dictionary:
	var result := {}
	for id in rules.pnj:
		var npc: Dictionary = rules.pnj[id]
		if not SHOPS.has(npc.role) or npc.has("carte"):   # « carte » : il est ailleurs, sans boutique
			continue
		var shop: Array = SHOPS[npc.role]
		var town: Dictionary = rules.villes[npc.ville]
		var offset := Vector2i(shop[1])
		if varied and SHOP_PLACEMENT.has(npc.ville):
			offset = SHOP_PLACEMENT[npc.ville][SHOP_ROLES.find(npc.role)]
		var center := Vector2i(town.x, town.y) + offset
		var size := Vector2i(shop[2])
		var footprint := Rect2i(center - size / 2, size)
		var door := Vector2i(center.x, footprint.end.y - 1)
		var counters := [
			Rect2i(footprint.position + Vector2i(1, 2), Vector2i(2, 1)),
			Rect2i(Vector2i(footprint.end.x - 3, footprint.position.y + 2), Vector2i(2, 1)),
		]
		result[id] = {"label": shop[0], "rect": footprint, "door": door,
			"npc": Vector2i(center.x, footprint.position.y + 2), "color": Color(shop[3]),
			"item": shop[4], "counters": counters, "town": npc.ville}
	return result


static func outdoor_position(npc: Dictionary, varied: bool) -> Vector2i:
	if varied and OUTDOOR_PLACEMENT.has(npc.ville):
		return OUTDOOR_PLACEMENT[npc.ville][PLAZA.keys().find(npc.role)]
	return PLAZA[npc.role]


## La case de la marchande, devant son stand (depuis le centre de la ville).
static func marchande(ville: String) -> Vector2i:
	var place: Array = MARCHES[ville]
	return Vector2i(((Vector2(place[0], place[1]) + Vector2(1.0, STAND.y + 1.6).rotated(-float(place[2]))) / 2.0).round())


static func inside(plan: Dictionary, cell: Vector2i) -> bool:
	var rect: Rect2i = plan.rect
	return rect.grow(-1).has_point(cell) or cell == plan.door


static func blocked(plan: Dictionary, cell: Vector2i) -> bool:
	if not inside(plan, cell):
		return true
	for counter: Rect2i in plan.counters:
		if counter.has_point(cell):
			return true
	return false
