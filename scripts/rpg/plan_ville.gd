extends RefCounted
## Le plan d'une ville (touche M en ville) : la photo de la ville, et le nom de ses personnages rangés sans se chevaucher.
## Fichier commun à Robot Combat et Rare Earth Road Online : le garder identique. Les photos : tools/villes/cartes.py (RERO).

const DOSSIER := "res://assets/rpg/villes/"
const LARGE := 252.0                  # ce que couvre la photo, en cases, autour du centre de la ville
const HAUT := 132.0
const PIXELS := Vector2i(2646, 1386)  # sa taille
const LOIN := [0.0, 12.0, 26.0, 42.0, 62.0, 86.0, 114.0, 146.0, 184.0, 230.0]   # du point à son étiquette

static var _ville := ""
static var _photo: Texture2D
static var _cle: Array = []
static var _boites: Array[Rect2] = []
static var _fond: StyleBoxFlat


## La photo d'une ville (null : pas de photo, on garde la carte du monde agrandie).
static func photo(tid: String) -> Texture2D:
	if tid != _ville:
		_ville = tid
		var f := DOSSIER + tid + ".webp"
		_photo = load(f) as Texture2D if ResourceLoader.exists(f) else null
	return _photo


## La place de la photo sur la carte. centre : case du milieu de la ville ; case : pixels d'écran par case.
static func cadre(centre: Vector2, case: Vector2) -> Rect2:
	return Rect2((centre - Vector2(LARGE, HAUT) * 0.5) * case, Vector2(LARGE, HAUT) * case)


## Points et étiquettes. rows : [point, nom, métier, couleur, id] ; zone : où les étiquettes peuvent aller.
static func noms(c: Control, font: Font, case: float, rows: Array, zone: Rect2) -> void:
	var fs := int(clampf(case * 1.6, 13.0, 18.0))   # taille du nom
	var fr := fs - 2                                # taille du métier
	var dot := clampf(case * 0.9, 6.0, 11.0)
	var cle := [c.size, zone, rows.map(func(r: Array) -> Array: return [r[0], r[1], r[2]])]
	if cle != _cle:
		_cle = cle
		_boites = _ranger(font, fs, fr, dot, rows, zone)
	if _fond == null:
		_fond = StyleBoxFlat.new()
		_fond.set_corner_radius_all(6)
		_fond.set_border_width_all(2)
		_fond.bg_color = Color(0.05, 0.06, 0.09, 0.88)
		_fond.shadow_color = Color(0, 0, 0, 0.45)
		_fond.shadow_size = 3
	for i in rows.size():
		var p: Vector2 = rows[i][0]
		var q := p.clamp(_boites[i].position, _boites[i].end)
		if p.distance_to(q) > dot + 8.0:
			c.draw_line(p, q, Color(0, 0, 0, 0.75), 5.0, true)
			c.draw_line(p, q, rows[i][3], 2.0, true)
	for r in rows:
		c.draw_circle(r[0], dot + 3.0, Color(0, 0, 0, 0.8), true, -1.0, true)
		c.draw_circle(r[0], dot + 1.5, Color.WHITE, true, -1.0, true)
		c.draw_circle(r[0], dot, r[3], true, -1.0, true)
	for i in rows.size():
		var b := _boites[i]
		var col: Color = rows[i][3]
		_fond.border_color = col
		c.draw_style_box(_fond, b)
		c.draw_string(font, Vector2(b.position.x, b.position.y + fs + 2.0), rows[i][1], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, fs, Color.WHITE)
		c.draw_string(font, Vector2(b.position.x, b.position.y + fs + fr + 5.0), rows[i][2], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, fr, col.lightened(0.35))


## Le numéro du personnage dont l'étiquette est sous ce point (-1 : aucun).
static func sous(p: Vector2) -> int:
	for i in _boites.size():
		if _boites[i].has_point(p):
			return i
	return -1


## Chaque étiquette va au plus près de son point, là où elle ne cache ni une autre étiquette, ni un autre point, ni un trait.
## Trois tours : les premières posées ont droit à une meilleure place une fois que les autres ont la leur.
static func _ranger(font: Font, fs: int, fr: int, dot: float, rows: Array, zone: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var points: Array[Rect2] = []
	var tailles: Array[Vector2] = []
	var milieu := Vector2.ZERO
	for r in rows:
		var l := maxf(font.get_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, font.get_string_size(r[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fr).x)
		tailles.append(Vector2(l + 16.0, fs + fr + 12.0))
		points.append(Rect2(r[0], Vector2.ZERO).grow(dot + 4.0))
		out.append(Rect2())
		milieu += r[0] / rows.size()
	for tour in 3:
		for i in rows.size():
			var p: Vector2 = rows[i][0]
			var dehors := (p - milieu).normalized()
			var mieux := INF
			var choix := Rect2(p, tailles[i])
			for k in 16:
				var dir := Vector2.from_angle(TAU * k / 16.0)
				var penche := 14.0 * (1.0 - dir.dot(dehors))   # plutôt vers l'extérieur de la ville
				for d: float in LOIN:
					if d + penche >= mieux:
						break
					var b := Rect2(p + dir * (dot + 5.0 + d) + dir * tailles[i] * 0.5 - tailles[i] * 0.5, tailles[i])
					var cout := d + penche + _gene(i, p, b, out, points, rows, zone)
					if cout < mieux:
						mieux = cout
						choix = b
			out[i] = choix
	return out


## Ce qui gêne à cet endroit : 0 si l'étiquette ne touche à rien.
static func _gene(i: int, p: Vector2, b: Rect2, autres: Array[Rect2], points: Array[Rect2], rows: Array, zone: Rect2) -> float:
	var g := 0.0 if zone.encloses(b) else 5000.0
	var large := b.grow(4.0)
	var q := p.clamp(b.position, b.end)
	for j in autres.size():
		if j == i:
			continue
		if large.intersects(points[j]):
			g += 1500.0
		if autres[j].size == Vector2.ZERO:
			continue
		if large.intersects(autres[j]):
			g += 2000.0
		var pj: Vector2 = rows[j][0]
		var qj := pj.clamp(autres[j].position, autres[j].end)
		for t in [0.3, 0.6, 0.9]:
			if autres[j].has_point(p.lerp(q, t)):   # mon trait passe sous une étiquette
				g += 300.0
			if b.has_point(pj.lerp(qj, t)):         # je cache le trait d'une autre
				g += 300.0
		if Geometry2D.segment_intersects_segment(p, q, pj, qj) != null:
			g += 200.0
	return g
