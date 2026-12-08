extends RefCounted
class_name TazoDB
## Catálogo estático de Tazos. Rarezas/substats/niveles llegan con la colección (P2).

enum Role { OFENSIVO, DEFENSIVO, TACTICO }

const ADRENALINE_MAX := 100

## Cuánta Adrenalina da cada jugada agresiva (solo al tirador del turno).
const ADR_RIVAL_HIT := 8
const ADR_CORCHOLATA := 15
const ADR_HOLE := 30
const ADR_SHIELD_BREAK := 35
const ADR_CARAMBOLA := 40
const ADR_KO := 45

const TAZOS := {
	"bombocha": {
		"name": "BOMBOCHA", "role": Role.OFENSIVO, "cost": 60,
		"color": Color(0.76, 0.26, 1.00),
		"desc": "Creces 40% en tamaño y peso este tiro",
	},
	"rayo": {
		"name": "RAYO", "role": Role.TACTICO, "cost": 50,
		"color": Color(1.00, 0.86, 0.14),
		"desc": "El primer rival que toques pierde su turno",
	},
	"freno": {
		"name": "FRENO", "role": Role.DEFENSIVO, "cost": 30,
		"color": Color(0.95, 0.40, 0.18),
		"desc": "Toca la pantalla mientras ruedas para clavarte",
	},
	"iman": {
		"name": "IMAN", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.92, 0.18, 0.32),
		"desc": "El hoyo te atrae si pasas cerca",
	},
	"fantasma": {
		"name": "FANTASMA", "role": Role.OFENSIVO, "cost": 40,
		"color": Color(0.62, 0.86, 1.00),
		"desc": "Atraviesas piedras y costales este tiro",
	},
	"onda": {
		"name": "ONDA", "role": Role.OFENSIVO, "cost": 55,
		"color": Color(1.00, 0.93, 0.74),
		"desc": "Explosión radial en tu primer choque fuerte",
	},
	"dividido": {
		"name": "DIVIDIDO", "role": Role.OFENSIVO, "cost": 50,
		"color": Color(0.35, 1.00, 0.55),
		"desc": "Lanzas un clon fantasma en ángulo abierto",
	},
	"barricada": {
		"name": "BARRICADA", "role": Role.DEFENSIVO, "cost": 35,
		"color": Color(0.42, 0.46, 0.96),
		"desc": "Piedra temporal frente a ti por 2 turnos",
	},
	"puas": {
		"name": "PUAS", "role": Role.DEFENSIVO, "cost": 40,
		"color": Color(0.72, 0.72, 0.80),
		"desc": "Si la Matona te pega, rebota y pierde la flama",
	},
	"terremoto": {
		"name": "TERREMOTO", "role": Role.TACTICO, "cost": 55,
		"color": Color(0.62, 0.40, 0.22),
		"desc": "Sacude la arena y mueve a los rivales al azar",
	},
	"trueque": {
		"name": "TRUEQUE", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.96, 0.42, 0.96),
		"desc": "Cambias de lugar con la primera canica que golpees",
	},
}

const DEFAULT_DECK := ["bombocha", "rayo", "freno"]

## Materiales = rareza, de menor a mayor: Plástico → Metal → Holográfico → Peluche.
## "substats" = cuántos stats extra al azar tendrá cada copia (colección, P2).
const MATERIAL_ORDER := ["plastico", "metal", "holografico", "peluche"]
const MATERIALS := {
	"plastico": {"name": "PLASTICO", "rarity": "BASICO", "mode": 0, "substats": 0},
	"metal": {"name": "METAL", "rarity": "NORMAL", "mode": 1, "substats": 1},
	"holografico": {"name": "HOLOGRAFICO", "rarity": "RARO", "mode": 3, "substats": 2},
	"peluche": {"name": "PELUCHE", "rarity": "EPICO", "mode": 2, "substats": 3},
}

## Material provisional por Tazo hasta que exista la colección con rarezas (P2).
const _DEFAULT_MATERIAL := {
	"bombocha": "peluche", "rayo": "holografico", "freno": "metal", "iman": "metal",
	"fantasma": "plastico", "onda": "holografico", "dividido": "plastico", "barricada": "metal",
	"puas": "peluche", "terremoto": "plastico", "trueque": "peluche",
}


static func get_default_material(id: String) -> String:
	return String(_DEFAULT_MATERIAL.get(id, "plastico"))


static func get_material_mode(material_id: String) -> int:
	return int(MATERIALS.get(material_id, MATERIALS["plastico"])["mode"])


static func exists(id: String) -> bool:
	return TAZOS.has(id)


static func get_info(id: String) -> Dictionary:
	return TAZOS.get(id, {})


static func get_cost(id: String) -> int:
	return int(get_info(id).get("cost", 999))


static func get_color(id: String) -> Color:
	return get_info(id).get("color", Color.WHITE)


static func get_display_name(id: String) -> String:
	return String(get_info(id).get("name", id.to_upper()))


static func random_deck() -> Array:
	var ids: Array = TAZOS.keys()
	ids.shuffle()
	return ids.slice(0, 3)
