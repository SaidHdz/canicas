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
		"name": "BOMBOCHA", "role": Role.OFENSIVO, "cost": 50,
		"color": Color(0.76, 0.26, 1.00),
		"desc": "Tu tiradora crece 40% en tamaño y peso este tiro",
	},
	"rayo": {
		"name": "RAYO", "role": Role.TACTICO, "cost": 50,
		"color": Color(1.00, 0.86, 0.14),
		"desc": "Si tu tiradora toca una canica rival, el rival pierde su turno. 2 veces por partida",
	},
	"freno": {
		"name": "FRENO", "role": Role.DEFENSIVO, "cost": 30,
		"color": Color(0.95, 0.40, 0.18),
		"desc": "Toca la pantalla mientras ruedas para frenar en seco",
	},
	"iman": {
		"name": "IMAN", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.92, 0.18, 0.32),
		"desc": "Los hoyos jalan tus canicas este tiro",
	},
	"fantasma": {
		"name": "FANTASMA", "role": Role.OFENSIVO, "cost": 40,
		"color": Color(0.62, 0.86, 1.00),
		"desc": "Atraviesas las canicas rivales este tiro",
	},
	"onda": {
		"name": "ONDA", "role": Role.OFENSIVO, "cost": 55,
		"color": Color(1.00, 0.93, 0.74),
		"desc": "Explosión que empuja todo en tu primer choque fuerte",
	},
	"barricada": {
		"name": "BARRICADA", "role": Role.DEFENSIVO, "cost": 40,
		"color": Color(0.42, 0.46, 0.96),
		"desc": "Tapa el hoyo que más le sirve al rival por 2 turnos",
	},
	"puas": {
		"name": "PUAS", "role": Role.DEFENSIVO, "cost": 40,
		"color": Color(0.72, 0.72, 0.80),
		"desc": "Hasta tu turno, si el rival mete tus canicas, regresan",
	},
	"terremoto": {
		"name": "TERREMOTO", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.62, 0.40, 0.22),
		"desc": "Sacude la mesa y revuelve todas las canicas",
	},
	"portalito": {
		"name": "PORTALITO", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.62, 0.36, 1.00),
		"desc": "Abre dos portales: uno a media mesa y otro junto a un hoyo",
	},
	"traicionero": {
		"name": "HOYO TRAICIONERO", "role": Role.TACTICO, "cost": 55,
		"color": Color(0.20, 0.22, 0.30),
		"desc": "Abre un hoyo extra junto a una de tus canicas este tiro",
	},
	"hidra": {
		"name": "HIDRA", "role": Role.OFENSIVO, "cost": 60,
		"color": Color(0.30, 0.85, 0.45),
		"desc": "Tu tiro se divide en 3 canicas",
	},
	"bomba": {
		"name": "BOMBA DE TIEMPO", "role": Role.OFENSIVO, "cost": 50,
		"color": Color(0.95, 0.30, 0.20),
		"desc": "2.5 s después de tirar, tu tiradora explota y empuja todo",
	},
	"cambiazo": {
		"name": "CAMBIAZO", "role": Role.TACTICO, "cost": 55,
		"color": Color(0.30, 0.80, 0.95),
		"desc": "Tus canicas cambian de lugar con las del rival",
	},
	"abduccion": {
		"name": "ABDUCCIÓN", "role": Role.TACTICO, "cost": 60,
		"color": Color(0.45, 1.00, 0.45),
		"desc": "Un ovni se lleva 2 de tus canicas y las deja junto a los hoyos",
	},
	"relevo": {
		"name": "RELEVO", "role": Role.TACTICO, "cost": 35,
		"color": Color(1.00, 0.85, 0.30),
		"desc": "Cambias de lugar con cualquiera de tus canicas",
	},
	"dados": {
		"name": "DADOS", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.95, 0.95, 0.95),
		"desc": "Un dado dice hacia dónde y otro cuántos segundos se mueven tus canicas",
	},
	"hoyo_portatil": {
		"name": "HOYO PORTÁTIL", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.40, 0.85, 0.55),
		"desc": "Toca la mesa y pon un hoyo extra donde quieras (dura tu tiro)",
	},
	"humo": {
		"name": "BOMBA DE HUMO", "role": Role.DEFENSIVO, "cost": 40,
		"color": Color(0.78, 0.78, 0.86),
		"desc": "Tapa media mesa con humo en el turno del rival: apunta a ciegas",
	},
	"chiras_pelas": {
		"name": "CHIRAS PELAS", "role": Role.TACTICO, "cost": 45,
		"color": Color(1.00, 0.60, 0.20),
		"desc": "Teletransporta y revuelve al azar todas las canicas de la mesa",
	},
	"francotirador": {
		"name": "FRANCOTIRADOR", "role": Role.OFENSIVO, "cost": 35,
		"color": Color(0.95, 0.28, 0.32),
		"desc": "Tu guía se vuelve larguísima y te enseña hasta 3 rebotes",
	},
	"botellazo": {
		"name": "BOTELLAZO", "role": Role.TACTICO, "cost": 80,
		"color": Color(0.32, 0.85, 0.55),
		"desc": "Zape a la botella del rival: una de sus canicas regresa a la mesa. 1 vez por partida",
	},
	# ---- nuevos (2026-12-10)
	"chanfle": {
		"name": "CHANFLE", "role": Role.OFENSIVO, "cost": 40,
		"color": Color(1.00, 0.55, 0.20),
		"desc": "Mientras ruedas, desliza el dedo a un lado y tu tiradora hace curva",
	},
	"mira_chueca": {
		"name": "MIRA CHUECA", "role": Role.TACTICO, "cost": 35,
		"color": Color(0.85, 0.45, 1.00),
		"desc": "En su próximo turno la mira del rival miente unos grados",
	},
	"hoyo_timido": {
		"name": "HOYO TÍMIDO", "role": Role.DEFENSIVO, "cost": 35,
		"color": Color(1.00, 0.62, 0.78),
		"desc": "El hoyo que más le sirve al rival se encoge en su próximo turno",
	},
	"pegamento": {
		"name": "PEGAMENTO", "role": Role.TACTICO, "cost": 40,
		"color": Color(0.98, 0.92, 0.50),
		"desc": "La primera canica rival que toques se queda pegada hasta que acabe el turno del rival",
	},
}

## Tazos que se quitaron del juego (2026-12-10): Dividido (igual que Hidra), Trueque, Pinball,
## Pintura y Petardo (casi igual que la Bomba). Ya no salen en bolsas ni se pueden usar; se
## guardan aquí solo por su nombre y color (el código que los hacía funcionar sigue, sin uso).
## GameConfig los saca de la colección y de los mazos al cargar.
## 0.9.13: Mesa Chueca, Tapete Nuevo, Hoyos Locos y Tormenta pasaron a ser EVENTOS del volado.
const RETIRED := {
	"mesa_chueca": {
		"name": "MESA CHUECA", "role": Role.TACTICO, "cost": 40,
		"color": Color(0.40, 0.80, 0.95),
		"desc": "La mesa se inclina hacia un lado durante tu tiro y todo rueda para allá",
	},
	"tapete_nuevo": {
		"name": "TAPETE NUEVO", "role": Role.DEFENSIVO, "cost": 20,
		"color": Color(0.45, 0.85, 0.50),
		"desc": "Sin lodo, hielo, aceite ni bandas de flechas durante tu tiro",
	},
	"hoyos_locos": {
		"name": "HOYOS LOCOS", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.95, 0.30, 0.55),
		"desc": "Los hoyos cambian de lugar cada turno durante 4 turnos",
	},
	"tormenta": {
		"name": "TORMENTA DE CORCHOLATAS", "role": Role.TACTICO, "cost": 35,
		"color": Color(0.90, 0.78, 0.25),
		"desc": "Caen 3 corcholatas-bumper en la mesa y se quedan 2 turnos",
	},
	"dividido": {
		"name": "DIVIDIDO", "role": Role.OFENSIVO, "cost": 50,
		"color": Color(0.35, 1.00, 0.55),
		"desc": "Lanzas un clon fantasma en ángulo abierto",
	},
	"trueque": {
		"name": "TRUEQUE", "role": Role.TACTICO, "cost": 45,
		"color": Color(0.96, 0.42, 0.96),
		"desc": "Cambias de lugar con la primera canica que golpees",
	},
	"pinball": {
		"name": "PINBALL", "role": Role.OFENSIVO, "cost": 40,
		"color": Color(1.00, 0.36, 0.62),
		"desc": "Las bandas y bumpers rebotan con mucha más fuerza este tiro",
	},
	"pintura": {
		"name": "PINTURA", "role": Role.TACTICO, "cost": 60,
		"color": Color(1.00, 0.45, 0.75),
		"desc": "Cae un bote de pintura: las canicas rivales que pasen por ahí se vuelven tuyas",
	},
	"petardo": {
		"name": "PETARDO", "role": Role.OFENSIVO, "cost": 40,
		"color": Color(1.00, 0.40, 0.15),
		"desc": "Te vuelves bomba: al primer choque haces una mini explosión",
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
	"portalito": "metal", "traicionero": "holografico", "pinball": "plastico", "hidra": "peluche",
	"bomba": "metal", "cambiazo": "holografico", "pintura": "peluche", "abduccion": "holografico",
	"relevo": "metal", "dados": "holografico", "petardo": "metal",
	"hoyo_portatil": "metal", "humo": "plastico", "chiras_pelas": "holografico", "francotirador": "metal",
	"botellazo": "peluche",
	"chanfle": "holografico", "mira_chueca": "metal", "hoyo_timido": "plastico", "pegamento": "plastico",
}

## Tazos que solo existen en el billar (en Caos se rechazan)
const BILLIARD_ONLY := ["portalito", "traicionero", "pinball", "hidra", "bomba",
	"cambiazo", "pintura", "abduccion", "relevo", "dados", "petardo",
	"hoyo_portatil", "humo", "chiras_pelas", "francotirador", "botellazo",
	"chanfle", "mira_chueca", "hoyo_timido", "pegamento"]

## Subir de nivel: cuesta monedas y copias repetidas. Nivel máximo 10.
const MAX_LEVEL := 10
## Mejorar cuesta canicas (moneda común); las monedas son premium y no se usan aquí.
static func level_cost_canicas(level: int) -> int:
	return 40 * level * level   # 40, 160, 360, 640...
static func level_cost_copies(level: int) -> int:
	return level
## Cada nivel arriba del 1: -2 de costo y +8% a sus substats.
static func level_cost_discount(level: int) -> int:
	return 2 * (maxi(1, level) - 1)
static func level_stat_mult(level: int) -> float:
	return 1.0 + 0.08 * float(maxi(1, level) - 1)


static func get_default_material(id: String) -> String:
	return String(_DEFAULT_MATERIAL.get(id, "plastico"))


static func get_material_mode(material_id: String) -> int:
	return int(MATERIALS.get(material_id, MATERIALS["plastico"])["mode"])


static func exists(id: String) -> bool:
	return TAZOS.has(id)


static func get_info(id: String) -> Dictionary:
	return TAZOS.get(id, RETIRED.get(id, {}))


## Los Tazos cuestan 15% más adrenalina que su valor base (balance).
const COST_MULT := 1.15


static func get_cost(id: String) -> int:
	var base := int(get_info(id).get("cost", 999))
	return base if base >= 999 else int(round(float(base) * COST_MULT))


static func get_color(id: String) -> Color:
	return get_info(id).get("color", Color.WHITE)


static func get_display_name(id: String) -> String:
	return String(TranslationServer.translate(String(get_info(id).get("name", id.to_upper()))))


static func random_deck() -> Array:
	var ids: Array = TAZOS.keys().filter(func(i): return not (i in BILLIARD_ONLY))
	ids.shuffle()
	return ids.slice(0, 3)


# ---------------------------------------------------------------- Stats de cada copia (colección)

## Stats extra al azar. Cada material da tantos como su "substats" (Plástico 0 … Peluche 3).
## Valores [mín, máx] para Metal; Holográfico y Peluche suben el rango.
const STAT_TYPES := {
	"empuje": {"label": "+%d%% EMPUJE", "range": [3, 6]},       # tiros más fuertes y canica más pesada
	"carga": {"label": "+%d%% ADRENALINA", "range": [5, 10]},  # ganas más Adrenalina (todo el mazo)
	"iman": {"label": "+%d%% IMÁN DE HOYO", "range": [8, 15]},  # los hoyos jalan más tus canicas
	"suerte": {"label": "+%d%% MONEDAS", "range": [5, 10]},     # más monedas al terminar
}
## Stats viejos de partidas guardadas -> nuevos
const LEGACY_STATS := {"fuerza": "empuje", "costo": "carga", "arranque": "carga"}


static func material_rank(material_id: String) -> int:
	return maxi(0, MATERIAL_ORDER.find(material_id))


## Tazos tan buenos que nunca salen por debajo de cierta rareza.
const MIN_MATERIAL := {"dados": "holografico", "abduccion": "holografico"}


## La rareza que le toca a este Tazo: la que salió, o su mínima si salió más baja.
static func clamp_material(id: String, material_id: String) -> String:
	var low := String(MIN_MATERIAL.get(id, "plastico"))
	return low if material_rank(material_id) < material_rank(low) else material_id


static func roll_stats(material_id: String) -> Array:
	var n := int(MATERIALS.get(material_id, MATERIALS["plastico"])["substats"])
	var types: Array = STAT_TYPES.keys()
	types.shuffle()
	var tier_bonus := 1.0 + 0.35 * float(maxi(0, material_rank(material_id) - 1))
	var out: Array = []
	for i in range(mini(n, types.size())):
		var t := String(types[i])
		var r: Array = STAT_TYPES[t]["range"]
		var v := int(round(randf_range(float(r[0]), float(r[1])) * tier_bonus))
		out.append({"type": t, "value": v})
	return out


static func stat_text(stat: Dictionary, level: int = 1) -> String:
	var t := String(stat.get("type", ""))
	t = String(LEGACY_STATS.get(t, t))
	if not STAT_TYPES.has(t):
		return ""
	return String(TranslationServer.translate(String(STAT_TYPES[t]["label"]))) % int(round(float(stat.get("value", 0)) * level_stat_mult(level)))
