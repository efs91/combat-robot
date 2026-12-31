extends RefCounted
## Serveur : le ticket donné par le serveur général (projet Rare-Earth-Road-Online-Server, commun/src/ticket.rs). Il dit « c'est bien ce
## joueur », pour une minute et une seule fois. Forme : T1.<données en base64>.<signature>.
## Sans TICKET_CLE, ce serveur n'en accepte aucun et marche seul, comme avant.

const DEBUT := "T1."

static var _servis := {}   # numéro -> fin


## Les données du ticket, ou {} s'il n'est pas bon.
static func lire(billet: String, cle := OS.get_environment("TICKET_CLE"), serveur := OS.get_environment("TICKET_SERVEUR")) -> Dictionary:
	var p := billet.split(".")
	if cle.length() < 32 or billet.length() > 2000 or p.size() != 3 or p[0] != "T1" or p[2].length() != 64 or not p[2].is_valid_hex_number():
		return {}
	var crypto := Crypto.new()
	var attendu := crypto.hmac_digest(HashingContext.HASH_SHA256, cle.to_utf8_buffer(), ("T1." + p[1]).to_utf8_buffer())
	if not crypto.constant_time_compare(attendu, p[2].hex_decode()):
		return {}
	var t: Variant = JSON.parse_string(Marshalls.base64_to_utf8(p[1]))
	var ici := Time.get_unix_time_from_system()
	for numero: String in _servis.keys():
		if _servis[numero] < ici:
			_servis.erase(numero)
	if not t is Dictionary or t["serveur"] != serveur or float(t["fin"]) < ici or _servis.has(t["numero"]):
		return {}
	_servis[t["numero"]] = float(t["fin"])
	return t
