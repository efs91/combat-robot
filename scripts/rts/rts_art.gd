class_name RtsArt
extends RefCounted

const ROOT := "res://assets/rts/"
static var _sources := {}
static var _tinted := {}
static var _tiles := {}


static func texture(category: String, id: String, team := Color.WHITE) -> Texture2D:
	var path := ROOT + category + "/" + id + ".png"
	if not _sources.has(path):
		_sources[path] = load(path) if ResourceLoader.exists(path) else null
	var source: Texture2D = _sources[path]
	if source == null or team == Color.WHITE:
		return source
	var key := path + team.to_html()
	if not _tinted.has(key):
		var img := source.get_image()
		img.convert(Image.FORMAT_RGBA8)
		var data := img.get_data()
		var red := team.r8
		var green := team.g8
		var blue := team.b8
		for i in range(0, img.get_width() * img.get_height() * 4, 4):
			if data[i] == 255 and data[i + 1] == 255 and data[i + 2] == 255 and data[i + 3] > 0:
				data[i] = red
				data[i + 1] = green
				data[i + 2] = blue
		img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, data)
		_tinted[key] = ImageTexture.create_from_image(img)
	return _tinted[key]


static func building_id(id: String, level: int, progress: float, opened: bool) -> String:
	if id == "tour":
		id += "_%d" % clampi(level, 0, 4)
	elif id in ["mur", "porte"]:
		id += "_%d" % clampi(floori(level / 3.0), 0, 2)
	if progress < 1.0:
		return id + "_chantier"
	if id.begins_with("porte_") and opened:
		return id + "_ouverte"
	return id


## Cases d'un batiment ou le dessin est vraiment present (1 = bloque le passage).
## Le rectangle sert toujours a poser le batiment ; ce masque sert seulement a marcher.
static var _masks := {}


static func solid_mask(type: String, sz: int) -> PackedByteArray:
	if _masks.has(type):
		return _masks[type]
	var mask := PackedByteArray()
	mask.resize(sz * sz)
	mask.fill(1)
	if sz > 1:
		var img := _raw_image(ROOT + "buildings/" + building_id(type, 0, 1.0, false) + ".png")
		if img != null:
			img.convert(Image.FORMAT_RGBA8)
			var w := img.get_width()
			var h := img.get_height()
			var best := 0
			var best_c := -1.0
			for ty in sz:
				for tx in sz:
					var x0 := tx * w / sz
					var x1 := (tx + 1) * w / sz
					var y0 := ty * h / sz
					var y1 := (ty + 1) * h / sz
					var full := 0
					for y in range(y0, y1, 2):
						for x in range(x0, x1, 2):
							if img.get_pixel(x, y).a8 > 100:
								full += 1
					var cover := float(full) / maxf(1.0, ceilf((x1 - x0) / 2.0) * ceilf((y1 - y0) / 2.0))
					mask[ty * sz + tx] = 1 if cover >= 0.35 else 0
					if cover > best_c:
						best_c = cover
						best = ty * sz + tx
			mask[best] = 1   # toujours au moins une case pleine
	_masks[type] = mask
	return mask


static func _raw_image(path: String) -> Image:
	if ResourceLoader.exists(path):    # texture importee (sans perte)
		var tex := load(path) as Texture2D
		if tex != null:
			var img := tex.get_image()
			if img != null and not img.is_empty():
				return img
	return null


static func technology_icon(id: String) -> Texture2D:
	match id:
		"eco_vitesse", "cheval_vitesse", "voiture_vitesse", "tank_vitesse", "aerodynamique":
			return texture("commands", "vitesse")
		"eco_recolte":
			return texture("commands", "recolte")
		"eco_transport":
			return texture("commands", "sac")
		"eco_construction", "mecanique":
			return texture("commands", "construction")
		"armure", "cheval_armure", "voiture_armure", "tank_armure":
			return texture("commands", "armure")
		"archerie":
			return texture("units", "soldat_arc")
		"chevalerie":
			return texture("units", "cavalier_epee")
		"chimie":
			return texture("projectiles", "bombe")
		"navigation":
			return texture("units", "bateau_transport")
		"motorisation":
			return texture("units", "voiture_fusil")
		"aviation":
			return texture("units", "avion_reco")
		"epee":
			return texture("units", "soldat_epee")
		"fleches":
			return texture("projectiles", "fleche")
		"balles":
			return texture("projectiles", "balle")
		"missiles":
			return texture("projectiles", "missile")
	return texture("buildings", "universite")


static func technology_subject(id: String) -> Texture2D:
	match id.get_slice("_", 0):
		"cheval": return texture("units", "cavalier_epee")
		"voiture": return texture("units", "voiture_fusil")
		"tank": return texture("units", "tank_mixte")
	return null


static func terrain(biome: String, tile_id: String, pixels: int, turns: int = 0) -> Image:
	var key := "%s/%s/%d/%d" % [biome, tile_id, pixels, turns]
	if not _tiles.has(key):
		var source := texture("terrain/" + biome, tile_id)
		var image: Image
		if source != null:
			image = source.get_image()
			image.convert(Image.FORMAT_RGB8)
			image.resize(pixels, pixels, Image.INTERPOLATE_LANCZOS)
			for i in turns:
				image.rotate_90(CLOCKWISE)
		_tiles[key] = image
	return _tiles[key]
