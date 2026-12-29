extends RefCounted
## La base original recorta los nombres a 8 letras. Aqui se completan en memoria
## (players_database.json no se modifica). Para corregir otro: "recortado": "completo".

const NAMES := {
	0: {"Klinsman": "Klinsmann", "Marschal": "Marschall", "Heassler": "Hassler"},
	1: {"Zubizare": "Zubizarreta", "Aranzaba": "Aranzabal", "Moriente": "Morientes", "Etxeberr": "Etxeberria", "Canizare": "Canizares"},
	2: {"Gh.Popes": "Gh.Popescu", "Ga.Popes": "Ga.Popescu", "Filipesc": "Filipescu", "Ciobotar": "Ciobotariu", "D.Muntea": "D.Munteanu", "Marinesc": "Marinescu", "Dumitres": "Dumitrescu", "Niculesc": "Niculescu", "Craiovea": "Craioveanu"},
	3: {"G.Nevill": "G.Neville", "Southgat": "Southgate", "R.Ferdin": "R.Ferdinand", "L.Ferdin": "L.Ferdinand", "McManama": "McManaman", "Sheringh": "Sheringham"},
	4: {"Deschamp": "Deschamps", "Guivarch": "Guivarc'h", "Boghossi": "Boghossian", "Trezegue": "Trezeguet", "Charbonn": "Charbonnier"},
	5: {"Schmeich": "Schmeichel", "Jorgense": "Jorgensen", "M.Laudru": "M.Laudrup", "B.Laudru": "B.Laudrup", "Schjonbe": "Schjonberg", "Henrikse": "Henriksen", "Wieghors": "Wieghorst"},
	6: {"Costacur": "Costacurta", "Cannavar": "Cannavaro", "Albertin": "Albertini", "Torricel": "Torricelli", "Di Matte": "Di Matteo"},
	7: {"VanDerSa": "Van der Sar", "Bronckho": "Bronckhorst", "Hooijdon": "Hooijdonk", "Hasselba": "Hasselbaink"},
	8: {"Bjorneby": "Bjornebye", "Ostensta": "Ostenstad", "Solskjae": "Solskjaer"},
	9: {"Bjorklun": "Bjorklund", "P.Anders": "P.Andersson", "K.Anders": "K.Andersson", "A.Anders": "A.Andersson", "Zetterbe": "Zetterberg", "Blomqvis": "Blomqvist", "Alexande": "Alexandersson"},
	10: {"Prosinec": "Prosinecki"},
	11: {"Mihajlov": "Mihajlovic", "Komljeno": "Komljenovic", "Jokanovi": "Jokanovic", "Milosevi": "Milosevic", "Stankovi": "Stankovic", "Stojkovi": "Stojkovic", "Mijatovi": "Mijatovic", "Govedari": "Govedarica", "Savicevi": "Savicevic", "Ognjenov": "Ognjenovic", "Kovacevi": "Kovacevic"},
	12: {"Borimiro": "Borimirov", "Stoichko": "Stoichkov", "Kostadin": "Kostadinov"},
	13: {"Amerhaus": "Amerhauser", "Wohlfhar": "Wohlfahrt"},
	14: {"Secretar": "Secretario", "Conceica": "Conceicao"},
	15: {"Calderwo": "Calderwood", "Gallache": "Gallacher", "T.McKinl": "T.McKinlay", "B.McKinl": "B.McKinlay"},
	16: {"Atmatsid": "Atmatsidis", "Kalitzak": "Kalitzakis", "Karataid": "Karataidis", "Apostola": "Apostolakis", "Zagoraki": "Zagorakis", "Poursani": "Poursanidis", "Nikolaid": "Nikolaidis", "Konstant": "Konstantinidis", "Georgato": "Georgatos", "Ouzounid": "Ouzounidis", "Alexandi": "Alexandris", "Dimitrio": "Dimitriou"},
	17: {"Borkelma": "Borkelmans", "Deflandr": "Deflandre", "Verstrae": "Verstraeten", "Kerckhov": "Kerckhoven"},
	19: {"Cascarin": "Cascarino", "McLoughl": "McLoughlin", "Cunningh": "Cunningham"},
	20: {"Gillespi": "Gillespie", "Worthing": "Worthington"},
	21: {"Pembridg": "Pembridge"},
	23: {"Chouchan": "Chouchane"},
	24: {"Sikhosan": "Sikhosana", "W.Mokoen": "W.Mokoena"},
	26: {"Okechukw": "Okechukwu", "Babangid": "Babangida"},
	27: {"J.Sanche": "J.Sanchez", "O.Sanche": "O.Sanchez", "Hernande": "Hernandez"},
	28: {"Maisonne": "Maisonneuve"},
	30: {"Goncalve": "Goncalves", "Ze Rober": "Ze Roberto"},
	31: {"Mondrago": "Mondragon", "Valderra": "Valderrama", "Aristiza": "Aristizabal", "I.Cordob": "I.Cordoba", "O.Cordob": "O.Cordoba"},
	32: {"Villarro": "Villarroel", "Castaned": "Castaneda", "Mi.Ramir": "Mi.Ramirez", "Ma.Ramir": "Ma.Ramirez"},
	33: {"Batistut": "Batistuta", "Cavaller": "Cavallero"},
	34: {"Chilaver": "Chilavert"},
	35: {"Kawaguch": "Kawaguchi"},
	37: {"S.Owaira": "S.Owairan"},
	38: {"Mansoria": "Mansourian"},
	39: {"Lazaridi": "Lazaridis"},
	40: {"Chilaver": "Chilavert", "Batistut": "Batistuta", "Hernande": "Hernandez", "Mondrago": "Mondragon"},
	41: {"Schmeich": "Schmeichel", "Costacur": "Costacurta", "Stojkovi": "Stojkovic", "VanDerSa": "Van der Sar"},
	42: {"F.Nevill": "F.Neville", "Gascoign": "Gascoigne", "Guardiol": "Guardiola", "Belodedi": "Belodedici", "Benarriv": "Benarrivo", "Ravanell": "Ravanelli"},
}

static func apply(teams: Array) -> void:
	for team in teams:
		var names: Dictionary = NAMES.get(int(team.get("team_id", -1)), {})
		for player in team.get("players", []):
			var short := str(player.get("name", ""))
			if names.has(short):
				player["name"] = names[short]
