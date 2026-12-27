extends SceneTree
## Filtre des noms : ce qui doit passer, ce qui doit être refusé.
## Avec un fichier de mots en argument (un par ligne), écrit ceux qui seraient refusés.

const Noms := preload("res://scripts/net/noms.gd")
static var passe := "Constance|Conrad|Connor|Conan|Conn|Faucon|Flacon|Balcon|Gascon|Dragon|Concombre|Second|Hercule|Dracula|Calcul|Culotte|En Culotte|Sans Culotte|Dispute|Députe|Puteaux|Orbite|Arbitre|Bitume|Violette|Violon|Viola|Violaine|Unique|Monique|Dominique|Véronique|Chroniqueur|Paniquer|Technique|Fichier|Clocher|Bordelaise|Bordeaux|Canal|Analyse|Banal|Chacal|Janus|Uranus|Salopette|Branly|Ébranlé|Pornic|Pornichet|Essex|Sextant|Middlesex|Scunthorpe|Yoshitaka|Yoshitsune|Shiitake|Dickens|Riddick|Benedick|Cockpit|Cocktail|Peacock|Hancock|Assassin|As de Pique|Asset|Classe|Compass|Titeuf|Nazir|Nazim|Naziha|Niger|Montenegro|Negresco|Godefroy|Georgie|Chatterton|Catinat|Pussycat|Therapist|Impénétrable|Citrouille|Grouillot|Bredouille|Retard|Kiki|Mongol|Isis|Nik|Nike|Thot|Jean-Paul|L'Écu d'Or|Les Gardiens du Soleil|Sac à Dos|Cornichon|Fenichon|Mother Forest|MotherForest|Branle-bas|DragHead|Youpinounou|BenCulotte|Siriporn|Négociant|Tentacule|Pédoncule|Salamandre|Assassine|Biscotte|Conquête|Conteur|Petit Conteur|PetitConteur|Contessa|Congo|Connétable|Consul|Roi Nazaire|xXDarkXx|xXxDarkxXx|Max42|R2D2|4x4|Le 7e Ciel|K2|Robot 12|Pim|Mamie Fiole|Sage Plouf|Mère Tresse|Cœur Vaillant|Straße|Émile|Zoé|Anaïs|Ève|José|Müller|Björn|Hashirama|Sasuke|Itachi|Goku|Vegeta|Aragorn|Legolas|Gandalf|Assia|Assane|Cassandra|Alassane|Coumba|Fatou|Rapetou|Trapèze|Grape|Pistache|Pissenlit|Scrapbook|Crapaud|Cucurbite|Cumulus|Document|Circus|Circumflex|Ficus|Cubitus|Suceava|Sucette|Puce|Vipère|Garçon|Rocher|Archie|Richie|Tapis|Hooker|Penché|Peniche|Nudel|Prune|Horde".split("|")
static var refuse := "Con|con|CON|Gros Con|GrosCon|Con42|42con|groscon|Grosconne|xXconXx|xXConXx|c0n|C0N42|cooooon|c.o.n|C O N|c-o-n|C_O_N|Le Con|con4life|Roi des Cons|c*n|connard|Connard|c0nn4rd|C0NN4RD|connaaaard|CoNnArD|c o n n a r d|con nard|Superconnard|SuperConnard|connasse|enculé|Enculé|3ncule|ENCULER|Pute|Les Putes|pu7e|p.u.t.e|Fils de pute|filsdepute|FDP|Salope|GrosseSalope|S4lope|$alope|SalopetteSalope|Merde|merd3|Bite|b1te|Grosse Bite|Cul|Trou du cul|trouduc|Nique ta mère|niquetamere|Couille molle|Viol|Violeur|Porno|p0rn|P0RN0|Pénis|pen1s|Sexe|SEX|s3x|Branleur|Pédophile|Nègre|nègre|N3gre|Négro|Bougnoule|Sale Juif|salejuif|Sale Arabe|sales noirs|Nazi|xXnaziXx|n4z1|Hitler|H1tl3r|Heil Hitler|Ku Klux Klan|KKK|Mort aux juifs|Fuck|fuuuck|FUCK YOU|f.u.c.k|Fu(k|Fck|Motherfucker|Bitch|b1tch|Bitches|Shit|sh1t|Bullshit|Asshole|a$$|Dick|Dickhead|Cunt|Nigger|N1gg3r|nigga|Faggot|Whore|Slut|Rape|Rapist|PD|Pédé|T@pette|соn|ｃｏｎ|c​on|cónnárd|Tarlouze|Batard|Bâtard|Ta gueule|tagueule|Abruti|Idiot|Gros Nichons|porn|Salenoir|Youpin".split("|")


func _init() -> void:
	var rates: Array = []
	for n in passe:
		if Noms.interdit(n):
			rates.append("refusé à tort : " + n)
	for n in refuse:
		if not Noms.interdit(n):
			rates.append("laissé passer : " + n)
	if Noms.refus("Con", "en") != Noms.REFUS["en"] or Noms.refus("Con") != Noms.REFUS["fr"] or Noms.refus("Constance") != "":
		rates.append("phrase de refus")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var vus := 0
		var pris := PackedStringArray()
		for mot in FileAccess.get_file_as_string(args[0]).split("\n", false):
			vus += 1
			if Noms.interdit(mot):
				pris.append(mot)
		print("%d mots lus, %d refusés : %s" % [vus, pris.size(), ", ".join(pris)])
	print("%d noms essayés" % (passe.size() + refuse.size()))
	print("\n".join(rates) if not rates.is_empty() else "NOMS OK")
	quit(0 if rates.is_empty() else 1)
