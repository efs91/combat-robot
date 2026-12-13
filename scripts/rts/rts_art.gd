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
