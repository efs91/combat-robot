extends RefCounted

# Les boutiques et la maison des quêtes ouvrent vers le sud.
const SHOPS := {
	"Marchande de potions": ["Apothicaire", Vector2i(-19, -10), Vector2i(9, 8), "427764", "potion_vie_1"],
	"Marchand d'armes": ["Vendeur d'armes", Vector2i(19, -10), Vector2i(11, 9), "873e32", "epee_1"],
	"Marchande d'armures": ["Armurerie", Vector2i(19, 16), Vector2i(11, 9), "53647d", "torse_lourde_1"],
	"Marchande de bijoux": ["Bijouterie", Vector2i(-19, 16), Vector2i(9, 8), "74526e", "bague_1"],
	"Maître des quêtes": ["Maison des quêtes", Vector2i(0, -17), Vector2i(13, 10), "586d87", "parchemin_retour_1"],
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


static func plans(rules: Dictionary) -> Dictionary:
	var result := {}
	for id in rules.pnj:
		var npc: Dictionary = rules.pnj[id]
		if not SHOPS.has(npc.role):
			continue
		var shop: Array = SHOPS[npc.role]
		var town: Dictionary = rules.villes[npc.ville]
		var center := Vector2i(town.x, town.y) + Vector2i(shop[1])
		var size := Vector2i(shop[2])
		var footprint := Rect2i(center - size / 2, size)
		var door := Vector2i(center.x, footprint.end.y - 1)
		var counters := [
			Rect2i(footprint.position + Vector2i(1, 2), Vector2i(2, 1)),
			Rect2i(Vector2i(footprint.end.x - 3, footprint.position.y + 2), Vector2i(2, 1)),
		]
		result[id] = {"label": shop[0], "rect": footprint, "door": door,
			"npc": Vector2i(center.x, footprint.position.y + 2), "color": Color(shop[3]),
			"item": shop[4], "counters": counters}
	return result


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
