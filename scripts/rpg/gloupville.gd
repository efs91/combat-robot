extends RefCounted
## Plan commun au décor et aux obstacles de la simulation. Mètres depuis le centre,
## X vers l'est et Z vers le sud. Le devant des échoppes est sur l'axe +Z.
const ETALS := [
	["Forge", 25, -16, -1.12], ["Coffre", -14, 18, 2.98],
	["Armes", 14, 26, -2.94], ["Alchimie", -26, -14, 1.36],
	["Portail", 16, -25, -0.44], ["Métiers", -16, -25, 0.48],
	["Comptoir", -26, 12, 1.88], ["Transport", 26, 12, -1.72],
	["Fruits", -18, -9, 0.73], ["Étoffes", 20, -8, -0.94],
]
const FONTAINE := Vector2(-7, -8)
const JARDINIERES := [Vector2(-14, -4), Vector2(10, -12), Vector2(-10, 8),
	Vector2(14, 8), Vector2(-20, 20), Vector2(20, 20), Vector2(-22, -20), Vector2(22, -22)]
# Maisons de l'enceinte, au-dessus des ateliers à l'est, en contrebas à l'ouest.
# Position, orientation de façade et nombre d'étages.
const MAISONS := [
	[58,-17,-1.34,3], [62,-29,-1.02,2], [74,-37,-0.55,3],
	[85,-35,-0.4,2], [92,-25,-0.83,3], [98,-14,-1.34,2],
	[87,16,-2.14,3], [76,20,-2.82,2], [64,22,-2.94,3],
	[59,34,-1.77,2], [53,64,-2.42,3], [42,68,-2.97,2],
	[14,-65,-1.36,3], [18,-77,-0.96,2], [31,-83,-0.36,3],
	[43,-84,-0.23,2], [55,-81,0.18,3], [64,-73,0.65,2],
	[-16,-72,1.56,2], [-20,-85,1.1,2], [-32,-90,0.22,3],
	[-45,-88,-0.16,2], [-52,-60,2.77,2], [-41,-62,-3.04,2],
	[-65,-26,1.72,2], [-70,-15,2.18,2], [-84,-14,2.86,3],
	[-86,16,2.8,2], [-75,21,2.57,2], [-68,33,1.24,2],
	[-53,61,2.99,2], [-42,62,-2.94,2], [-30,68,-2.5,2],
	[-23,82,1.53,3], [-16,92,2.28,2], [14,96,-1.58,2],
]
const BOUTIQUES := [Rect2(-13,-45,26,20),Rect2(-47,-29,18,16),Rect2(-47,23,18,16),
	Rect2(27,-29,22,18),Rect2(27,23,22,18)]


static func rue(p: Vector2) -> float:
	# Distance signée aux bords des voies. Les quatre rues rejoignent leurs portes,
	# les deux chemins de convoi rejoignent les ouvertures obliques de l'enceinte.
	var r := p.length()
	var courbe := smoothstep(25.0, 60.0, r) * (1.0 - smoothstep(92.0, 116.0, r))
	var d := minf(absf(p.x + sin(p.y * 0.081) * 2.6 * courbe), absf(p.y - sin(p.x * 0.088) * 2.4 * courbe)) - 6.0
	for dir: Vector2 in [Vector2(56,-39).normalized(), Vector2(28,94).normalized()]:
		if p.dot(dir) > 0.0:
			d = minf(d, absf(p.cross(dir)) - 5.2)
	d = minf(d, maxf(absf(p.y + 46) - 4.3, absf(p.x) - 95.0))
	d = minf(d, maxf(absf(p.y - 48) - 4.3, absf(p.x) - 95.0))
	d = minf(d, maxf(absf(p.x) - 26.0, absf(p.y) - 25.0))
	for b: Rect2 in BOUTIQUES:
		var delta := p - b.get_center()
		d = minf(d, maxf(absf(delta.x) - b.size.x * 0.5 - 1.3, absf(delta.y) - b.size.y * 0.5 - 1.7))
		d = minf(d, maxf(absf(delta.x) - 3.2, absf(delta.y) - b.size.y * 0.5 - 8.0))
	return d


static func sentier(p: Vector2) -> float:
	var a := p.angle()
	return absf(p.length() - 81.0 + 5.0 * sin(5*a) + 2.6 * cos(3*a)) - 2.5


static func libre(p: Vector2, marge := 0.0) -> bool:
	if p.length() > 115.0 - marge or rue(p) < marge or sentier(p) < marge:
		return false
	for m in MAISONS:
		if p.distance_squared_to(Vector2(m[0],m[1])) < pow(6.6 + marge, 2):
			return false
	for e in ETALS:
		if p.distance_to(Vector2(e[1],e[2])) < 3.1 + marge:
			return false
	return true


static func obstacles() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for m in MAISONS:
		_bloc(cells, Vector2(m[0], m[1]), m[2], Vector2(4.2, 4.2))
	for e in ETALS:
		_bloc(cells, Vector2(e[1], e[2]), e[3], Vector2(2.07, 1.06))
	for p: Vector2 in JARDINIERES:
		cells.append(Vector2i((p / 2.0).round()))
	cells.append_array([Vector2i(4,4), Vector2i(4,5)])
	for z in range(-5, -2):
		for x in range(-5, -1):
			if Vector2(x, z).distance_to(FONTAINE * 0.5) <= 1.62:
				cells.append(Vector2i(x, z))
	return cells


static func _bloc(cells: Array[Vector2i], p: Vector2, angle: float, rayon: Vector2) -> void:
	var c := Vector2i((p / 2.0).round())
	for z in range(c.y - 3, c.y + 4):
		for x in range(c.x - 3, c.x + 4):
			var q := (Vector2(x,z) * 2.0 - p).rotated(angle).abs()
			if q.x <= rayon.x and q.y <= rayon.y:
				cells.append(Vector2i(x, z))
