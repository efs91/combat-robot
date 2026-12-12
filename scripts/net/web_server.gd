class_name WebServer
extends Node
## Petit serveur HTTP statique, integre au programme du maitre :
## les eleves ouvrent http://IP-DU-MAITRE:8080 dans leur navigateur.
## Il sert les fichiers de l'export Web (dossier "web" a cote de l'executable).

const CHUNK := 256 * 1024
const MAX_PER_FRAME := 8 * 1024 * 1024

var root := ""
var _server := TCPServer.new()
var _clients: Array = []


func start(port: int, root_dir: String) -> Error:
	root = root_dir
	return _server.listen(port)


func is_listening() -> bool:
	return _server.is_listening()


func has_files() -> bool:
	return FileAccess.file_exists(root.path_join("index.html"))


func _exit_tree() -> void:
	_server.stop()


func _process(_delta: float) -> void:
	if not _server.is_listening():
		return
	while _server.is_connection_available():
		var peer := _server.take_connection()
		_clients.append({"p": peer, "req": PackedByteArray(), "out": PackedByteArray(), "f": null, "t": 0.0})
	var budget := MAX_PER_FRAME
	for c in _clients.duplicate():
		var peer: StreamPeerTCP = c["p"]
		peer.poll()
		c["t"] += _delta
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or c["t"] > 120.0:
			_close(c)
			continue
		if c["f"] == null and c["out"].is_empty():
			var n := peer.get_available_bytes()
			if n > 0:
				var got: Array = peer.get_partial_data(n)
				c["req"].append_array(got[1])
				if c["req"].get_string_from_utf8().contains("\r\n\r\n"):
					_handle(c)
			elif c["req"].size() > 0 and c["t"] > 10.0:
				_close(c)
			continue
		budget -= _pump(c, budget)
		if budget <= 0:
			break


func _close(c: Dictionary) -> void:
	var peer: StreamPeerTCP = c["p"]
	peer.disconnect_from_host()
	if c["f"] != null:
		c["f"].close()
	_clients.erase(c)


func _handle(c: Dictionary) -> void:
	var req: String = c["req"].get_string_from_utf8()
	var first := req.get_slice("\r\n", 0)
	var parts := first.split(" ")
	var path := "/"
	if parts.size() >= 2:
		path = parts[1]
	path = path.get_slice("?", 0).uri_decode()
	if path.ends_with("/"):
		path += "index.html"
	path = path.simplify_path().trim_prefix("/")
	if path.contains(".."):
		path = ""
	var full := root.path_join(path)
	var head := ""
	if path != "" and FileAccess.file_exists(full):
		var f := FileAccess.open(full, FileAccess.READ)
		if f != null:
			c["f"] = f
			head = "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\n" % [_mime(full), f.get_length()]
	if head == "":
		var body := "404 - fichier introuvable : %s\nAs-tu bien exporte le jeu en Web dans le dossier %s ?" % [path, root]
		head = "HTTP/1.1 404 Not Found\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\n" % body.to_utf8_buffer().size()
		c["body"] = body.to_utf8_buffer()
	head += "Connection: close\r\nCache-Control: no-cache\r\n"
	head += "Cross-Origin-Opener-Policy: same-origin\r\nCross-Origin-Embedder-Policy: require-corp\r\n\r\n"
	c["out"] = head.to_utf8_buffer()
	if c.has("body"):
		c["out"].append_array(c["body"])


## Envoie ce qui peut l'etre sans bloquer. Renvoie le nombre d'octets envoyes.
func _pump(c: Dictionary, budget: int) -> int:
	var peer: StreamPeerTCP = c["p"]
	var sent_total := 0
	while sent_total < budget:
		if c["out"].is_empty():
			var f: FileAccess = c["f"]
			if f == null or f.eof_reached() or f.get_position() >= f.get_length():
				_close(c)
				return sent_total
			c["out"] = f.get_buffer(CHUNK)
			if c["out"].is_empty():
				_close(c)
				return sent_total
		var res: Array = peer.put_partial_data(c["out"])
		if res[0] != OK:
			_close(c)
			return sent_total
		var sent: int = res[1]
		sent_total += sent
		c["t"] = 0.0
		if sent < c["out"].size():
			c["out"] = c["out"].slice(sent)
			return sent_total
		c["out"] = PackedByteArray()
	return sent_total


func _mime(p: String) -> String:
	match p.get_extension().to_lower():
		"html", "htm": return "text/html; charset=utf-8"
		"js": return "application/javascript"
		"wasm": return "application/wasm"
		"pck": return "application/octet-stream"
		"png": return "image/png"
		"svg": return "image/svg+xml"
		"ico": return "image/x-icon"
		"json": return "application/json"
		"css": return "text/css"
	return "application/octet-stream"
