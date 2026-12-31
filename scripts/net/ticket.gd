extends RefCounted
## Serveur : le ticket donné par le serveur général (projet Rare-Earth-Road-Online-Server, commun/src/ticket.rs). Il dit « c'est bien ce
## joueur », pour une minute et une seule fois. Forme : T1.<données en base64>.<signature>.
## Sans TICKET_CLE, ce serveur n'en accepte aucun et marche seul, avec ses propres comptes. Avec elle, les comptes sont sur le
## serveur général : on n'entre ici qu'avec un ticket, pour les groupes et les parties avec un professeur.

const DEBUT := "T1."
const DUREE := 60

static var _servis := {}   # numéro -> fin


## Les comptes sont-ils sur le serveur général ?
static func ailleurs() -> bool:
	return OS.get_environment("TICKET_CLE").length() >= 32


static func _signer(texte: String, cle: String) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, cle.to_utf8_buffer(), texte.to_utf8_buffer())


## Pour le serveur général : « ce professeur peut créer un élève » (élève vide), ou « celui-là est bien son élève ». Une minute.
static func permis(professeur: String, eleve: String, cle := OS.get_environment("TICKET_CLE")) -> String:
	var texte := "P1." + Marshalls.utf8_to_base64(JSON.stringify({"professeur": professeur, "eleve": eleve,
		"fin": int(Time.get_unix_time_from_system()) + DUREE}))
	return texte + "." + _signer(texte, cle).hex_encode()


## Les données du ticket, ou {} s'il n'est pas bon.
static func lire(billet: String, cle := OS.get_environment("TICKET_CLE"), serveur := OS.get_environment("TICKET_SERVEUR")) -> Dictionary:
	var p := billet.split(".")
	if cle.length() < 32 or billet.length() > 2000 or p.size() != 3 or p[0] != "T1" or p[2].length() != 64 or not p[2].is_valid_hex_number():
		return {}
	if not Crypto.new().constant_time_compare(_signer("T1." + p[1], cle), p[2].hex_decode()):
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
