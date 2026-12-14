class_name RpgSkillFx
extends RefCounted
## Animation de quatre cases horizontales. Les positions viennent du lancement resolu par le monde.

enum Mode { IMPACT, ARC, DASH, PROJECTILE, FALL, ZONE, AURA, CHAIN }

# Mode, empreinte du sprite en pixels du monde, duree d'affichage.
const STYLES := {
	"coup_puissant": [Mode.ARC, Vector2(92, 82), 0.56],
	"tourbillon": [Mode.ZONE, Vector2(180, 122), 0.83],
	"garde": [Mode.AURA, Vector2(97, 90), 0.98],
	"perce": [Mode.ARC, Vector2(115, 59), 0.53],
	"balayage": [Mode.ZONE, Vector2(201, 111), 0.73],
	"charge": [Mode.DASH, Vector2(118, 65), 0.60],
	"fleche_double": [Mode.PROJECTILE, Vector2(66, 54), 0.70],
	"pluie_fleches": [Mode.ZONE, Vector2(220, 151), 1.08],
	"oeil_aigle": [Mode.AURA, Vector2(71, 79), 1.04],
	"pique": [Mode.ARC, Vector2(84, 65), 0.56],
	"poison": [Mode.AURA, Vector2(85, 90), 1.03],
	"ombre": [Mode.DASH, Vector2(116, 74), 0.70],
	"boule_feu": [Mode.PROJECTILE, Vector2(83, 69), 0.81],
	"brasier": [Mode.ZONE, Vector2(180, 140), 1.28],
	"meteore": [Mode.FALL, Vector2(122, 114), 1.16],
	"eclat_glace": [Mode.PROJECTILE, Vector2(70, 59), 0.78],
	"blizzard": [Mode.ZONE, Vector2(200, 145), 1.31],
	"armure_givre": [Mode.AURA, Vector2(91, 94), 1.02],
	"eclair": [Mode.IMPACT, Vector2(86, 145), 0.62],
	"chaine": [Mode.CHAIN, Vector2(105, 50), 0.90],
	"orage": [Mode.ZONE, Vector2(240, 182), 1.34],
	"rocher": [Mode.PROJECTILE, Vector2(77, 66), 0.89],
	"seisme": [Mode.ZONE, Vector2(260, 145), 1.23],
	"peau_pierre": [Mode.AURA, Vector2(107, 89), 1.04],
	"soin": [Mode.AURA, Vector2(82, 88), 0.93],
	"soin_zone": [Mode.ZONE, Vector2(400, 213), 1.34],
	"regeneration": [Mode.AURA, Vector2(84, 97), 1.06],
	"force": [Mode.AURA, Vector2(80, 107), 0.94],
	"sagesse": [Mode.AURA, Vector2(87, 100), 1.07],
	"vitesse": [Mode.AURA, Vector2(102, 80), 0.91],
	"double_taille": [Mode.ARC, Vector2(106, 92), 0.68],
	"lame_tournoyante": [Mode.ZONE, Vector2(220, 164), 1.05],
	"cri_guerre": [Mode.AURA, Vector2(132, 105), 1.10],
	"coup_titan": [Mode.ARC, Vector2(135, 125), 0.81],
	"triple_estoc": [Mode.ARC, Vector2(136, 74), 0.73],
	"ouragan_lance": [Mode.ZONE, Vector2(240, 171), 1.14],
	"bond_dragon": [Mode.DASH, Vector2(146, 110), 0.91],
	"lance_celeste": [Mode.ARC, Vector2(157, 89), 0.78],
	"fleche_percante": [Mode.PROJECTILE, Vector2(96, 59), 0.76],
	"rafale": [Mode.PROJECTILE, Vector2(105, 71), 0.87],
	"pas_chasseur": [Mode.ZONE, Vector2(84, 55), 0.94],
	"deluge_fleches": [Mode.ZONE, Vector2(280, 190), 1.26],
	"coup_sournois": [Mode.ARC, Vector2(103, 91), 0.64],
	"venin": [Mode.AURA, Vector2(92, 103), 1.19],
	"danse_lames": [Mode.ARC, Vector2(127, 105), 0.97],
	"assassin_ombre": [Mode.DASH, Vector2(145, 95), 0.94],
	"flammeches": [Mode.PROJECTILE, Vector2(60, 53), 0.95],
	"mur_feu": [Mode.ZONE, Vector2(220, 163), 1.31],
	"coeur_ardent": [Mode.AURA, Vector2(97, 110), 1.15],
	"pluie_meteores": [Mode.ZONE, Vector2(290, 252), 1.45],
	"lance_glace": [Mode.PROJECTILE, Vector2(107, 71), 0.85],
	"froid_mordant": [Mode.AURA, Vector2(95, 98), 1.07],
	"tempete_neige": [Mode.ZONE, Vector2(270, 225), 1.40],
	"zero_absolu": [Mode.IMPACT, Vector2(141, 156), 1.12],
	"etincelles": [Mode.IMPACT, Vector2(86, 102), 0.90],
	"foudre_boule": [Mode.PROJECTILE, Vector2(97, 90), 0.90],
	"super_chaine": [Mode.CHAIN, Vector2(108, 72), 1.25],
	"colere_ciel": [Mode.ZONE, Vector2(300, 225), 1.44],
	"pluie_cailloux": [Mode.ZONE, Vector2(238, 164), 1.18],
	"pic_pierre": [Mode.IMPACT, Vector2(96, 140), 0.95],
	"sables_mouvants": [Mode.ZONE, Vector2(116, 75), 1.22],
	"tremblement_geant": [Mode.ZONE, Vector2(340, 226), 1.43],
	"grand_soin": [Mode.AURA, Vector2(100, 110), 1.10],
	"bouclier_lumiere": [Mode.AURA, Vector2(96, 108), 1.12],
	"vague_soin": [Mode.ZONE, Vector2(500, 300), 1.42],
	"miracle": [Mode.AURA, Vector2(120, 151), 1.36],
	"peau_dure": [Mode.AURA, Vector2(97, 105), 1.10],
	"esprit_vif": [Mode.AURA, Vector2(91, 103), 1.08],
	"ailes_vent": [Mode.AURA, Vector2(126, 111), 1.15],
	"benediction": [Mode.AURA, Vector2(117, 129), 1.27],
}

var id: String
var origin: Vector2
var center: Vector2
var follow: int
var links: PackedVector2Array
var started: float
var mode: int
var extent: Vector2
var duration: float


func _init(spell: Dictionary, start_time: float) -> void:
	id = str(spell["id"])
	origin = spell["from"]
	center = spell["at"]
	follow = int(spell["follow"])
	links = spell["links"]
	started = start_time
	var style: Array = STYLES[id]
	mode = int(style[0])
	extent = style[1]
	duration = float(style[2])
	if mode == Mode.ZONE:
		var radius := float(RpgData.skill(id).get("rayon", extent.x * 0.5))
		extent *= radius * 2.0 / extent.x


func draw(canvas: CanvasItem, tex: Texture2D, offset: Vector2, zoom: float,
		age: float, focus: Vector2) -> void:
	if mode == Mode.CHAIN:
		_draw_chain(canvas, tex, offset, zoom, age)
		return
	if links.size() > 1 and mode in [Mode.PROJECTILE, Mode.IMPACT]:
		var stagger := 0.09
		var span := duration - stagger * (links.size() - 1)
		for i in links.size():
			var phase := (age - stagger * i) / span
			if phase >= 0.0 and phase < 1.0:
				_draw_single(canvas, tex, offset, zoom, phase, links[i])
		return
	_draw_single(canvas, tex, offset, zoom, clampf(age / duration, 0.0, 0.999), focus)


func _draw_single(canvas: CanvasItem, tex: Texture2D, offset: Vector2, zoom: float,
		phase: float, focus: Vector2) -> void:
	var frame := int(phase * 4.0)
	var p := focus + Vector2.UP * 27.0
	var angle := 0.0
	var scale_f := 1.0
	var direction := origin.direction_to(focus)
	match mode:
		Mode.PROJECTILE, Mode.FALL:
			var impact := focus + Vector2.UP * 20.0
			var launch := origin + direction * 13.0 + Vector2.UP * 30.0
			if mode == Mode.FALL:
				launch = impact + Vector2(-104, -154)
			if phase < 0.55:
				var flight := phase / 0.55
				p = launch.lerp(impact, flight * flight if mode == Mode.FALL else flight)
				if mode == Mode.PROJECTILE:
					p.y -= sin(flight * PI) * (22.0 if id == "rocher" else 7.0)
					angle = launch.angle_to_point(impact)
				frame = 0 if flight < 0.5 else 1
				scale_f = 0.90 if mode == Mode.FALL else 0.73
			else:
				p = impact
				frame = 2 if phase < 0.76 else 3
				scale_f = 1.0 + (phase - 0.55) * 0.27
		Mode.ARC:
			p = center + Vector2.UP * 24.0
			angle = direction.angle()
		Mode.DASH:
			p = origin.lerp(center, minf(phase * 1.55, 1.0)) + Vector2.UP * 17.0
			angle = direction.angle()
		Mode.ZONE:
			p = center - Vector2(0, extent.y * 0.13)
			scale_f = lerpf(0.65, 1.0, minf(phase * 2.6, 1.0))
		Mode.IMPACT:
			p = focus - Vector2(0, extent.y * 0.38)
		Mode.AURA:
			if id in ["soin", "grand_soin", "miracle", "oeil_aigle"]:
				p = focus + Vector2.UP * 47.0
				scale_f = 0.81
	var alpha := 1.0 - smoothstep(0.67, 1.0, phase)
	if mode == Mode.AURA:
		alpha *= 0.84
	_blit(canvas, tex, offset + p * zoom, extent * (zoom * scale_f), frame, angle, alpha)


func _draw_chain(canvas: CanvasItem, tex: Texture2D, offset: Vector2, zoom: float, age: float) -> void:
	var from := origin + Vector2.UP * 28.0
	var points := links if not links.is_empty() else PackedVector2Array([center])
	for i in points.size():
		var to := points[i] + Vector2.UP * 24.0
		var elapsed := age - i * 0.15
		var phase := elapsed / 0.44
		if phase >= 0.0 and phase < 1.0:
			var span := from.distance_to(to)
			var mid := from.lerp(to, 0.5)
			_blit(canvas, tex, offset + mid * zoom, Vector2(maxf(span * 1.20, 33.0), extent.y) * zoom,
				int(phase * 4.0), from.angle_to_point(to), 1.0 - smoothstep(0.50, 1.0, phase))
		from = to


func _blit(canvas: CanvasItem, tex: Texture2D, p: Vector2, box: Vector2, frame: int,
		angle: float, alpha: float) -> void:
	var cell := float(tex.get_height())
	var src := Rect2(frame * cell, 0, cell, cell)
	canvas.draw_set_transform(p, angle)
	canvas.draw_texture_rect_region(tex, Rect2(-box * 0.5, box), src, Color(1.0, 1.0, 1.0, alpha))
	canvas.draw_set_transform(Vector2.ZERO)
