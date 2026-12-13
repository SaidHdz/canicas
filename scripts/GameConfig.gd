extends Node

enum GameMode { VS_AI, LOCAL_MULTIPLAYER }
enum ControlType { HUMAN, AI }

const MARBLE_STYLES := [
	# "look" = skin del shader plano (marble_flat.gdshader). Los ids viejos se conservan.
	{"id": "trebol", "name": "LISA", "desc": "Brillosa con orilla de color", "look": 0},
	{"id": "cristalina", "name": "PASTEL", "desc": "Mate con chispitas de colores", "look": 1},
	{"id": "cromada", "name": "BOLA DE BILLAR", "desc": "Círculo blanco con estrella", "look": 2},
	{"id": "rubi", "name": "OJO DE GATO", "desc": "Vidrio con su veta de color adentro", "look": 3},
	{"id": "lechera", "name": "REMOLINO", "desc": "Caramelo de tres colores que gira", "look": 9},
	{"id": "galaxia", "name": "GALAXIA", "desc": "Nebulosa que se mueve y estrellas que titilan", "look": 8},
	{"id": "ambar", "name": "GIS", "desc": "Gis de colores con rayones", "look": 4},
	{"id": "rayada", "name": "RAYADA", "desc": "Franja con estrella, como de billar", "look": 5},
	{"id": "cuadros", "name": "CUADROS", "desc": "Cuadros de dos colores", "look": 6},
	{"id": "lunares", "name": "LUNARES", "desc": "Lunares grandes y chiquitos", "look": 7},
	{"id": "ocho", "name": "BOLA OCHO", "desc": "La negra de la suerte, con su 8", "look": 10},
	{"id": "aguita", "name": "AGÜITA", "desc": "Vidrio con burbujitas que suben", "look": 11},
	{"id": "perla", "name": "PERLA", "desc": "Nácar que brilla de colores", "look": 12},
	{"id": "cebolla", "name": "CEBOLLA", "desc": "Listones de color torcidos en el vidrio", "look": 13},
	{"id": "marmol", "name": "MÁRMOL", "desc": "Piedra con vetas de oro que destellan", "look": 14},
	{"id": "lechosa", "name": "LECHOSA", "desc": "Blanca como leche con flamas de color", "look": 15},
	{"id": "trebolito", "name": "TREBOLITO", "desc": "Vidrio con un trébol de verdad adentro", "look": 16},
	{"id": "holo", "name": "HOLOGRÁFICA", "desc": "Foil de figuritas que brillan de colores", "look": 17},
	{"id": "metalica", "name": "METÁLICA", "desc": "Cromo con reflejo y destellos", "look": 18},
	{"id": "peluche", "name": "PELUCHE", "desc": "Peludita con costura de pelota", "look": 19},
	{"id": "mosca", "name": "MOSCA", "desc": "Dálmata: blanca con manchas negras", "look": 22},
	# Animadas: líquido de caricatura que se mueve solo
	{"id": "jarabe", "name": "JARABE", "desc": "Líquido espeso que se revuelve, con burbujas", "look": 23},
	{"id": "fresas", "name": "FRESAS CON CREMA", "desc": "Crema y manchas de color que se mueven", "look": 24},
	{"id": "mango", "name": "MANGO CON CHILE", "desc": "Pinceladas que dan vueltas", "look": 25},
	{"id": "lumbre", "name": "LUMBRE", "desc": "Fuego por dentro que siempre sube", "look": 26},
	{"id": "pecera", "name": "PECERA", "desc": "Agua a nivel con pececitos nadando", "look": 27},
	{"id": "fatuo", "name": "FUEGO FATUO", "desc": "Una flama le da vueltas", "look": 28},
	{"id": "ojotes", "name": "OJOTES", "desc": "Nudo de listones con ojos que miran para todos lados", "look": 29, "deco": "ojotes"},
	{"id": "planeta_ojo", "name": "PLANETA OJO", "desc": "Un planeta que te sigue con la mirada", "look": 30},
	# De artista: el logo flota adentro del vidrio y siempre ve a la cámara
	{"id": "babyxxita", "name": "BABYXXITA MOR", "desc": "La X de cromo verde flotando en vidrio negro", "look": 20},
	{"id": "omakase", "name": "OMAKASE", "desc": "Tentáculos adentro y el símbolo chorreando", "look": 21},
	# Con relieve 3D: espinas, púas o cuernos de puro adorno (chocan igual que cualquier canica)
	{"id": "cactus", "name": "CACTUS", "desc": "Nopalito con espinas y su florecita", "look": 31, "deco": "cactus",
		"c1": Color(0.36, 0.66, 0.30), "c2": Color(0.95, 0.9, 0.7)},
	{"id": "erizo", "name": "ERIZO DE MAR", "desc": "Bolita de púas: nadie la quiere tocar", "look": 32, "deco": "erizo",
		"c1": Color(0.42, 0.2, 0.55), "c2": Color(0.9, 0.55, 0.85)},
]

const COLOR_PRESETS := [
	{"name": "CARMESI", "primary": Color(0.90, 0.14, 0.28), "secondary": Color(1.00, 0.62, 0.24)},
	{"name": "COBALTO", "primary": Color(0.16, 0.48, 0.96), "secondary": Color(0.52, 0.90, 1.00)},
	{"name": "ESMERALDA", "primary": Color(0.16, 0.78, 0.38), "secondary": Color(0.82, 1.00, 0.38)},
	{"name": "ORO SOLAR", "primary": Color(0.96, 0.72, 0.14), "secondary": Color(1.00, 0.96, 0.68)},
	{"name": "AMATISTA", "primary": Color(0.62, 0.22, 0.92), "secondary": Color(1.00, 0.42, 0.82)},
	{"name": "TURQUESA", "primary": Color(0.08, 0.78, 0.76), "secondary": Color(0.72, 1.00, 0.94)},
	{"name": "PLATA", "primary": Color(0.82, 0.86, 0.92), "secondary": Color(0.38, 0.46, 0.60)},
	{"name": "OBSIDIANA", "primary": Color(0.18, 0.18, 0.24), "secondary": Color(0.95, 0.36, 0.22)},
]

const DEFAULT_SLOT_NAMES := ["J1", "J2", "J3", "J4"]
const SAVE_PATH := "user://economy.cfg"

signal marbles_bank_changed(new_total: int)
signal monedas_changed(new_total: int)
signal collection_changed
signal bags_changed
signal styles_changed
signal emotes_changed
signal avatar_changed
signal points_changed(new_total: int)

## Economía: CANICAS = moneda base (se ganan jugando; mejoras y tienda).
## MONEDAS = moneda premium (abrir bolsas ya, Bolsa Familiar, skins especiales).
## Premios por partida contra la IA (modo arenas). Una partida normal deja 10–60 canicas.
const REWARD_WIN := 35       # 1er lugar
const REWARD_SECOND := 15    # 2do lugar
## Economía (ver la revisión de la Fase 4): ~450 canicas y ~25 monedas en un día de ~10 partidas.
const START_CANICAS := 100
const START_MONEDAS := 10
const DAILY_GIFT := 40
const DAILY_GIFT_MONEDAS := 3   # monedas = moneda premium: poquitas cada día
const MATCH_MONEDAS_WIN := 1
const MATCH_MONEDAS_LOSS := 0
const REWARD_PLAY := 10      # por jugar (3ro/4to)
const REWARD_KO := 8         # por cada canica que eliminas
## Puntos de arena (trofeos): ganar suma, perder resta (nunca baja de 0 ni de la arena alcanzada).
const POINTS_WIN := 30
const POINTS_SECOND := 8
const POINTS_LOSS := -12
const ARENAS := [
	{"name": "EL PATIO", "min": 0},
	{"name": "LA BANQUETA", "min": 150},
	{"name": "EL TIANGUIS", "min": 400},
	{"name": "LA CANCHA", "min": 800},
	{"name": "EL PARQUE", "min": 1300},
	{"name": "LA FERIA", "min": 2000},
]
const DUPLICATE_CANICAS := {"plastico": 5, "metal": 10, "holografico": 20, "peluche": 40}
const MAX_BAGS := 4
const STARTER_TAZOS := ["bombocha", "rayo", "freno", "fantasma", "hidra", "barricada"]
const STARTER_STYLES := ["trebol", "cristalina", "cromada", "rubi"]
## Bolsas de Botana (cofres). weights = probabilidad por material [plástico, metal, holo, peluche].
const BAG_KINDS := {
	"chica": {"name": "BOLSA CHICA", "icon": "bolsa_chica", "secs": 15 * 60, "tazos": 2,
		"canicas": [10, 20], "monedas": [0, 0], "weights": [60, 30, 9, 1], "price": 100, "currency": "canicas"},
	"mediana": {"name": "BOLSA MEDIANA", "icon": "bolsa_mediana", "secs": 3600, "tazos": 3,
		"canicas": [30, 50], "monedas": [0, 1], "weights": [35, 40, 20, 5], "price": 250, "currency": "canicas"},
	"familiar": {"name": "BOLSA FAMILIAR", "icon": "bolsa_familiar", "secs": 3 * 3600, "tazos": 5,
		"canicas": [80, 120], "monedas": [2, 4], "weights": [10, 40, 35, 15], "price": 60, "currency": "monedas"},
}
## ENVASES: skins del recipiente donde se juntan tus canicas. Los viejos son tintes del vidrio (ya no se venden);
## los que traen "model" los arma BottleView con su propio modelo (ver SHOP_ENVASES).
const ENVASES := {
	"refresco": {"name": "REFRESCO", "tint": Color(0.66, 0.97, 0.82), "price": 0, "currency": ""},
	"caguama": {"name": "CAGUAMA", "tint": Color(0.98, 0.6, 0.2), "price": 400, "currency": "canicas"},
	"garrafon": {"name": "GARRAFÓN", "tint": Color(0.5, 0.78, 1.0), "price": 500, "currency": "canicas"},
	"mezcal": {"name": "MEZCALITO", "tint": Color(0.95, 0.95, 0.88), "price": 600, "currency": "canicas"},
	"rosa": {"name": "ROSA MEXICANO", "tint": Color(1.0, 0.42, 0.72), "price": 60, "currency": "monedas"},
	"oro": {"name": "ORO RANCIO", "tint": Color(1.0, 0.82, 0.28), "price": 120, "currency": "monedas"},
	# con "model": BottleView arma ese envase en vez de la botella ("tint" = color de la tela)
	"calcetin": {"name": "CALCETÍN", "tint": Color(0.84, 0.16, 0.2), "price": 800, "currency": "canicas", "model": "calcetin"},
	# bote de papas BotoanaZ (la misma cara del diablo de las bolsas); la tapa brinca al entrar o salir una canica
	"papas": {"name": "BOTE DE PAPAS", "tint": Color(0.86, 0.22, 0.22), "price": 700, "currency": "canicas", "model": "papas"},
	"ziploc": {"name": "BOLSA ZIPLOC", "tint": Color(0.93, 0.25, 0.27), "price": 500, "currency": "canicas", "model": "ziploc"},
}
## Los únicos envases que hay: la botella normal, la bolsa ziploc, el bote de papas y el calcetín. Los de color de vidrio se quitaron
## (el usuario no los quiere); si alguien trae uno puesto, sale la botella normal.
const SHOP_ENVASES := ["refresco", "ziploc", "papas", "calcetin"]


## El envase que de verdad se usa (los viejos de color pasan a la botella normal).
func envase_valid(id: String) -> String:
	return id if SHOP_ENVASES.has(id) else "refresco"


## Qué arma BottleView para este envase ("refresco" = la botella).
func envase_model(id: String) -> String:
	return String((ENVASES.get(id, ENVASES["refresco"]) as Dictionary).get("model", "refresco"))
## Festejo al meter canica (se elige en Perfil)
const FESTEJOS := {"aleatorio": "AL AZAR", "kaboom": "EXPLOSIÓN", "faahhh": "FAAAHHH", "nuclear": "HONGO NUCLEAR",
	"ovni": "OVNI GATO", "scuba": "GATITO SCUBA", "aplauso": "GATO APLAUSOS", "tentaculos": "TENTÁCULOS", "ninguno": "NINGUNO"}
var festejo := "aleatorio"
## Festejos que tienes. No viene ninguno: se compran en la tienda (los sencillos son gratis) o salen en bolsas.
var owned_festejos: Array = []
const SHOP_FESTEJOS := {
	"kaboom": {"price": 0, "currency": "canicas"},
	"faahhh": {"price": 0, "currency": "canicas"},
	"nuclear": {"price": 900, "currency": "canicas"},
	"ovni": {"price": 120, "currency": "monedas"},
	"scuba": {"price": 700, "currency": "canicas"},
	"aplauso": {"price": 600, "currency": "canicas"},
}


## PAQUETES Y OFERTAS con dinero real (Google Play, productos únicos con estos mismos IDs).
## El precio va con IVA incluido (en México Play cobra el 16% y lo entera); a ti te llega más o menos
## precio / 1.16 × 0.85 (comisión de 15%): $29 → $21.25, $69 → $50.56. "price" es lo que se enseña si Play
## todavía no contesta; cuando contesta se usa el precio de Play (con la moneda de cada país).
const PRODUCTS := {
	"paquete_omakase": {"name": "PAQUETE OMAKASE", "price": "$29", "styles": ["omakase", "babyxxita"],
		"festejos": ["tentaculos"], "consumable": false},
	"bolsas_5": {"name": "5 BOLSAS MEDIANAS", "price": "$29", "bags": 5, "bag_kind": "mediana", "consumable": true,
		"pile": "res://assets/ui/bolsas/bolsas_3.png"},
	"bolsas_12": {"name": "12 BOLSAS MEDIANAS", "price": "$69", "bags": 12, "bag_kind": "mediana", "consumable": true,
		"pile": "res://assets/ui/bolsas/bolsas_5.png"},
}
var bought_products: Array = []   # los que no se gastan (paquetes) ya comprados
var bag_stash: Array = []         # bolsas compradas por abrir (se abren al momento desde la tienda)
signal stash_changed
var purchase_tokens: Array = []   # últimos pagos ya entregados (para no dar doble si Play repite el aviso)
var offer_day := ""               # día en que ya salió la ventanita de oferta (una al día)
var games_this_session := 0       # partidas terminadas desde que abriste el juego (no se guarda)


## Foto de las bolsas juntas de una oferta (montoncito de 3 o 5), del ancho que se pida.
func product_pile(id: String, w: float) -> Control:
	var tr_ := TextureRect.new()
	var path := String((PRODUCTS.get(id, {}) as Dictionary).get("pile", ""))
	if path != "" and ResourceLoader.exists(path):
		tr_.texture = load(path)
	tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_.custom_minimum_size = Vector2(w, w * 400.0 / 512.0)
	tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr_


## ¿Ya tiene todo lo de este paquete? (si sí, ya no se ofrece)
func owns_product(id: String) -> bool:
	if bought_products.has(id):
		return true
	var info: Dictionary = PRODUCTS.get(id, {})
	if info.is_empty() or bool(info.get("consumable", false)):
		return false
	for st in info.get("styles", []):
		if not owned_styles.has(st):
			return false
	for fe in info.get("festejos", []):
		if not owned_festejos.has(fe):
			return false
	return true


## Entrega lo que trae un producto pagado. token = el del pago de Play ("" en pruebas).
func grant_product(id: String, token := "") -> bool:
	if not PRODUCTS.has(id):
		return false
	if token != "" and purchase_tokens.has(token):
		return false
	var info: Dictionary = PRODUCTS[id]
	if not bool(info.get("consumable", false)) and bought_products.has(id):
		return false
	for st in info.get("styles", []):
		if not owned_styles.has(st):
			owned_styles.append(st)
	for fe in info.get("festejos", []):
		if not owned_festejos.has(fe):
			owned_festejos.append(fe)
	for i in int(info.get("bags", 0)):
		bag_stash.append(String(info.get("bag_kind", "mediana")))
	if not bool(info.get("consumable", false)):
		bought_products.append(id)
	if token != "":
		purchase_tokens.append(token)
		if purchase_tokens.size() > 60:
			purchase_tokens = purchase_tokens.slice(-60)
	save_economy()
	styles_changed.emit()
	return true


## Abre una de las bolsas compradas (devuelve lo que traía, ya aplicado; {} si no hay).
func open_stash_bag() -> Dictionary:
	if bag_stash.is_empty():
		return {}
	var kind := String(bag_stash.pop_front())
	var r := open_bag(kind)
	save_economy()
	stash_changed.emit()
	return r


## AL AZAR y NINGUNO siempre se pueden escoger (AL AZAR usa solo los que tienes).
func owns_festejo(id: String) -> bool:
	return id == "aleatorio" or id == "ninguno" or owned_festejos.has(id)


func set_festejo(id: String) -> void:
	if FESTEJOS.has(id) and owns_festejo(id):
		festejo = id
		save_economy()


func buy_festejo(id: String) -> bool:
	if owns_festejo(id) or not SHOP_FESTEJOS.has(id):
		return false
	var offer: Dictionary = SHOP_FESTEJOS[id]
	if int(offer["price"]) > 0 and not spend(String(offer["currency"]), int(offer["price"])):
		return false
	owned_festejos.append(id)
	festejo = id
	save_economy()
	styles_changed.emit()
	return true


## EFECTOS DE DISPARO: animación al soltar el tiro (se equipa junto a los colores de la canica).
## RESORTERA viene con todos; los demás salen en bolsas.
const SHOT_FX := {
	"resortera": {"name": "RESORTERA", "desc": "Toma vuelo como liga estirada"},
	# con estela de salida (ShotTrail): también se ven contra la IA
	"cometa": {"name": "COMETA", "desc": "Sale echando lumbre con chispitas"},
	"plasma": {"name": "PLASMA", "desc": "Abanico de púas de energía verde"},
	"chispa": {"name": "CHISPA", "desc": "Dos rayos del color de tu canica"},
	"nube": {"name": "NUBE", "desc": "Bocanadas de caricatura detrás de la canica"},
	"lava": {"name": "LAVA", "desc": "Sale forrada de magma y va goteando"},
	"estrella": {"name": "ESTRELLA FUGAZ", "desc": "Se vuelve una luz con su raya dorada"},
	"toxico": {"name": "TÓXICO", "desc": "Aro verde neón y humo oscuro"},
}
var owned_shot_fx: Array = ["resortera"]
var shot_fx := "resortera"

## Efectos de disparo a la venta en la tienda (sección EFECTOS). Las estelas valen monedas.
const SHOP_FX := {
	"nube": {"price": 90, "currency": "monedas"},
	"cometa": {"price": 110, "currency": "monedas"},
	"plasma": {"price": 110, "currency": "monedas"},
	"chispa": {"price": 130, "currency": "monedas"},
	"lava": {"price": 150, "currency": "monedas"},
	"estrella": {"price": 140, "currency": "monedas"},
	"toxico": {"price": 150, "currency": "monedas"},
}


func buy_shot_fx(id: String) -> bool:
	if owned_shot_fx.has(id) or not SHOP_FX.has(id):
		return false
	var offer: Dictionary = SHOP_FX[id]
	if not spend(String(offer["currency"]), int(offer["price"])):
		return false
	owned_shot_fx.append(id)
	save_economy()
	styles_changed.emit()
	return true


func set_shot_fx(id: String) -> void:
	if owned_shot_fx.has(id):
		shot_fx = id
		save_economy()


var owned_envases: Array = ["refresco"]
var envase := "refresco"


func envase_tint(id: String) -> Color:
	return (ENVASES.get(id, ENVASES["refresco"]) as Dictionary)["tint"]


func buy_envase(id: String) -> bool:
	if owned_envases.has(id) or not ENVASES.has(id):
		return false
	var o: Dictionary = ENVASES[id]
	if int(o["price"]) > 0 and not spend(String(o["currency"]), int(o["price"])):
		return false
	owned_envases.append(id)
	envase = id
	save_economy()
	return true


func set_envase(id: String) -> void:
	if owned_envases.has(id):
		envase = id
		save_economy()


## Skins de canica que se venden en la tienda (las demás ya vienen desbloqueadas).
const SHOP_STYLES := {
	"lechera": {"price": 250, "currency": "canicas"},
	"ambar": {"price": 350, "currency": "canicas"},
	"rayada": {"price": 450, "currency": "canicas"},
	"lunares": {"price": 600, "currency": "canicas"},
	"mosca": {"price": 500, "currency": "canicas"},
	"cuadros": {"price": 40, "currency": "monedas"},
	"galaxia": {"price": 50, "currency": "monedas"},
	"ocho": {"price": 70, "currency": "monedas"},
	"lechosa": {"price": 300, "currency": "canicas"},
	"aguita": {"price": 350, "currency": "canicas"},
	"cebolla": {"price": 450, "currency": "canicas"},
	"marmol": {"price": 600, "currency": "canicas"},
	"perla": {"price": 60, "currency": "monedas"},
	"trebolito": {"price": 80, "currency": "monedas"},
	"metalica": {"price": 100, "currency": "monedas"},
	"holo": {"price": 150, "currency": "monedas"},
	"peluche": {"price": 200, "currency": "monedas"},
	"jarabe": {"price": 700, "currency": "canicas"},
	"fresas": {"price": 700, "currency": "canicas"},
	"mango": {"price": 90, "currency": "monedas"},
	"fatuo": {"price": 110, "currency": "monedas"},
	"lumbre": {"price": 130, "currency": "monedas"},
	"pecera": {"price": 160, "currency": "monedas"},
	"babyxxita": {"price": 250, "currency": "monedas"},
	"omakase": {"price": 250, "currency": "monedas"},
	"ojotes": {"price": 180, "currency": "monedas"},
	"planeta_ojo": {"price": 150, "currency": "monedas"},
	"cactus": {"price": 120, "currency": "monedas"},
	"erizo": {"price": 160, "currency": "monedas"},
}

## Skins recién llegadas: salen primero en la tienda con etiqueta NUEVA.
# (skin "diablo" BotoanaZ pausada: no le gustó al usuario; quedan look 33 y MarbleDeco "diablo" para retomarla)
const SHOP_NEW := ["cactus", "erizo", "ojotes", "planeta_ojo", "babyxxita", "omakase"]

## La tienda enseña solo SHOP_ROT_COUNT skins y cambian cada SHOP_ROT_DAYS días. La selección se guarda al
## empezar cada periodo (de las que no tienes, las nuevas primero) y no cambia aunque compres una.
const SHOP_ROT_COUNT := 6
const SHOP_ROT_DAYS := 3
var shop_rot_period := -1
var shop_rot_ids: Array = []


func _shop_period() -> int:
	return int(floor(Time.get_unix_time_from_system() / 86400.0 / SHOP_ROT_DAYS))


## Segundos que faltan para que cambien las skins de la tienda.
func shop_rotation_left() -> int:
	var next := (_shop_period() + 1) * SHOP_ROT_DAYS * 86400
	return maxi(0, int(next - Time.get_unix_time_from_system()))


func shop_rotation() -> Array:
	var per := _shop_period()
	if per != shop_rot_period or shop_rot_ids.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("tienda_%d" % per)
		var fresh: Array = []
		var rest: Array = []
		for sid in SHOP_STYLES.keys():
			if owns_style(String(sid)):
				rest.append(sid)
			else:
				fresh.append(sid)
		# barajado con la semilla del periodo (igual para todos los que abren ese día)
		for arr in [fresh, rest]:
			for i in range(arr.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp = arr[i]
				arr[i] = arr[j]
				arr[j] = tmp
		var news: Array = fresh.filter(func(x) -> bool: return x in SHOP_NEW)
		var pick: Array = news + fresh.filter(func(x) -> bool: return not x in SHOP_NEW) + rest
		shop_rot_ids = pick.slice(0, SHOP_ROT_COUNT)
		shop_rot_period = per
		save_economy()
	return shop_rot_ids

var game_mode: GameMode = GameMode.VS_AI
var player_count: int = 4
## Modo de partida: "billar" (1v1), "caos" (billar 1v1 con todo encendido), "casual", "rush", "reto"
var match_type: String = "billar"
## Modos que se ven en el inicio. Apagados por ahora: "caos", "rush", "reto" (su código sigue ahí).
const MODES_ON := ["billar", "casual", "racha"]
## Acabado de las canicas en billar/casual (ver marble_flat.gdshader). -1 = brilloso.
var marble_look: int = 0
## Modo Casual: nivel elegido, nivel más alto desbloqueado y estrellas por nivel
var casual_level: int = 1
var casual_unlocked: int = 1
## RACHA MALDITA: mesa en que vas (0 y 1 contra la IA, 2 = el jefe) y veces que le has ganado al jefe
const RACHA_STAGES := 3
var racha_stage: int = 0
var racha_wins: int = 0
# Carrera: cuántas veces seguidas has perdido el nivel en que vas (para la ayuda silenciosa)
# AURA: tu racha de victorias de billar sin perder (contra bot o en línea). "20 de aura" = 20 seguidas.
var aura: int = 0
var aura_best: int = 0
signal aura_changed(n: int)
# DIARIO: 3 misiones nuevas cada día + racha de días entrando (7 casillas; la 7 trae bolsa)
const MISSION_KINDS := {
	"jugar": {"text": "JUEGA %d PARTIDAS DE BILLAR", "goals": [2, 3, 4]},
	"ganar": {"text": "GANA %d PARTIDAS DE BILLAR", "goals": [1, 2, 3]},
	"meter": {"text": "METE %d CANICAS", "goals": [8, 12, 16]},
	"tazos": {"text": "USA %d TAZOS", "goals": [3, 5, 6]},
	"carrera": {"text": "SUPERA %d NIVELES DE CARRERA", "goals": [1, 2, 3]},
}
const LOGIN_REWARDS := [
	{"canicas": 40}, {"canicas": 60}, {"monedas": 2}, {"canicas": 80},
	{"canicas": 100}, {"monedas": 3}, {"bolsa": "mediana"},
]
const MISSIONS_BONUS_BAG := "mediana"   # por completar las 3 del día
var daily_day: int = 0                  # día (today_key) de las misiones de abajo
var missions: Array = []                # [{kind, goal, prog, canicas, monedas, claimed}]
var missions_bonus_claimed := false
var login_step: int = 0                 # cuántas casillas de la racha de días llevas cobradas (0..7, da vuelta)
var login_last_day: int = 0
signal daily_changed
var casual_fail_level: int = 0
var casual_fail_count: int = 0
var rush_best: int = 0          # récord del Contrarreloj
## Fotos de perfil (memes pixeleados en assets/ui/avatars)
const AVATARS := ["gatito", "larry", "minion", "carajo", "suegra", "yoga", "tigre", "michi_triste", "miles"]
const AVATAR_NAMES := {"gatito": "GATITO", "larry": "LARRY", "minion": "MINION", "carajo": "CARAJO",
	"suegra": "EL ABUELO", "yoga": "EL DEL YOGA", "tigre": "TIGRE PENSANTE", "michi_triste": "MICHI TRISTE", "miles": "EL ASUSTADO"}
## Fotos que se ganan jugando: id -> [estadística, meta, texto]
const AVATAR_UNLOCKS := {
	"suegra": ["wins", 3, "Gana 3 partidas"],
	"tigre": ["games", 10, "Juega 10 partidas"],
	"michi_triste": ["losses", 5, "Pierde 5 partidas"],
	"yoga": ["casual", 10, "Llega al nivel 10 de Carrera"],
	"miles": ["bolsa", 1, "Sale en las bolsas de botana"],   # Contrarreloj está apagado: ahora sale en bolsas
}
var avatar_id: String = "gatito"
var user_name: String = ""
var stats := {"wins": 0, "losses": 0, "games": 0}
var seen: Array = []             # novedades que ya se le enseñaron al jugador
var sound_on := true
var music_volume := 0.7          # 0..1 (0 = sin música)
var language := "auto"           # "auto" = el del teléfono; o un código de LANGUAGES
## Idiomas del juego. Para agregar uno: ver locale/LEEME.md (un .po por idioma).
const LANGUAGES := [
	{"code": "es", "name": "ESPAÑOL"},
	{"code": "en", "name": "ENGLISH"},
]
var reto_done_day: int = 0      # último Reto Diario ganado (aaaammdd)
var casual_stars: Dictionary = {}
## Al volver de una partida Casual, el menú abre directo el mapa de niveles
var open_casual_map: bool = false
var players: Array[Dictionary] = []
var marbles_bank: int = 150
var monedas: int = 60
var gifts_claimed: Array = []   # ids de regalos del servidor ya sumados
var no_ads := false             # compró Sin anuncios (ver scripts/ads/Ads.gd)
var ads: Dictionary = {}        # contadores de anuncios del día (los maneja Ads)
var collection: Dictionary = {}   # tazo_id -> {"material": String, "stats": Array}
var bags: Array = []              # [{"kind": String, "ready_at": int, "q": int}]  ready_at: 0 = aún no corre; q = hora en que entró a la fila
var bag_chain_end := 0            # cuándo terminó (o termina) la última bolsa que corrió: la siguiente de la fila arranca ahí
var owned_styles: Array = []

## Frases rancias (emotes). Las "free" vienen de inicio; las demás se compran o salen en bolsas.
const EMOTES := {
	"six_seven": {"text": "Six seven 🗣️🔥", "free": true},
	"aura": {"text": "+10,000 de aura", "free": true},
	"cocinar": {"text": "Déjenlo cocinar", "free": true},
	"cine": {"text": "Cine 🚬", "price": 120},
	"skill_issue": {"text": "Skill issue", "free": true},
	"pies": {"text": "Bro tiró con los pies 💀", "price": 150},
	"npc": {"text": "¿Y ese tiro de NPC?", "price": 120},
	"desinstala": {"text": "Desinstala pls", "price": 160},
	"resbalo": {"text": "Se me resbaló el dedo", "free": true},
	"rng": {"text": "Puro RNG bro", "price": 100},
	"ez": {"text": "EZ", "free": true},
	"domadito": {"text": "Domadito", "price": 200},
	"suerte": {"text": "Pura suerte", "price": 100},
	"ganando": {"text": "Nomás ganando ganan", "price": 140},
	"abuelita": {"text": "Mi abuelita tira mejor", "price": 160},
	"aguas": {"text": "Tas de aguas", "price": 120},
}
const DEFAULT_EMOTES := ["six_seven", "skill_issue", "resbalo", "ez"]
var owned_emotes: Array = []
## Fotos de perfil que salieron en bolsas de botana (las de AVATAR_UNLOCKS con "bolsa")
var owned_avatars: Array = []
var equipped_emotes: Array = []
var last_gift_day: String = ""
var arena_points: int = 0


func _ready() -> void:
	if players.is_empty():
		reset_default_players()
	load_economy()
	apply_language()


## Idioma en uso (código). "auto": el del teléfono si lo tenemos; si no, inglés.
func current_language() -> String:
	var want := language
	if want == "auto":
		want = OS.get_locale_language()
	for l in LANGUAGES:
		if String(l["code"]) == want:
			return want
	return "en"


## Todos los Label, Button y Label3D se traducen solos (sus textos están en locale/<código>.po);
## los textos armados en código usan tr("…").
func apply_language() -> void:
	TranslationServer.set_locale(current_language())


func set_language(code: String) -> void:
	language = code
	save_economy()
	apply_language()


func load_economy() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		_new_profile()
		return
	marbles_bank = maxi(0, int(cfg.get_value("economy", "marbles_bank", START_CANICAS)))
	monedas = maxi(0, int(cfg.get_value("economy", "monedas", START_MONEDAS)))
	collection = cfg.get_value("economy", "collection", {})
	bags = cfg.get_value("economy", "bags", [{"kind": "chica", "ready_at": 1}])
	bag_chain_end = int(cfg.get_value("economy", "bag_chain_end", 0))
	owned_styles = cfg.get_value("economy", "owned_styles", STARTER_STYLES.duplicate())
	owned_envases = cfg.get_value("economy", "owned_envases", ["refresco"])
	envase = envase_valid(String(cfg.get_value("economy", "envase", "refresco")))
	festejo = String(cfg.get_value("economy", "festejo", "aleatorio"))
	owned_festejos = (cfg.get_value("economy", "owned_festejos", []) as Array).filter(func(x) -> bool: return FESTEJOS.has(x) and x != "aleatorio" and x != "ninguno")
	if not FESTEJOS.has(festejo) or not owns_festejo(festejo):   # uno que ya no existe o que no tienes
		festejo = "aleatorio"
	owned_emotes = cfg.get_value("economy", "owned_emotes", [])
	bought_products = cfg.get_value("economy", "bought_products", [])
	bag_stash = (cfg.get_value("economy", "bag_stash", []) as Array).filter(func(x) -> bool: return BAG_KINDS.has(x))
	purchase_tokens = cfg.get_value("economy", "purchase_tokens", [])
	offer_day = String(cfg.get_value("economy", "offer_day", ""))
	owned_avatars = cfg.get_value("economy", "owned_avatars", [])
	shop_rot_period = int(cfg.get_value("economy", "shop_rot_period", -1))
	shop_rot_ids = cfg.get_value("economy", "shop_rot_ids", [])
	owned_shot_fx = cfg.get_value("economy", "owned_shot_fx", ["resortera"])
	owned_shot_fx = owned_shot_fx.filter(func(x) -> bool: return SHOT_FX.has(x))   # ¡ZAS! y ¡PAM! ya no existen
	if not owned_shot_fx.has("resortera"):
		owned_shot_fx.insert(0, "resortera")
	shot_fx = String(cfg.get_value("economy", "shot_fx", "resortera"))
	if not owned_shot_fx.has(shot_fx):
		shot_fx = "resortera"
	equipped_emotes = cfg.get_value("economy", "equipped_emotes", DEFAULT_EMOTES.duplicate())
	_fix_emotes()
	last_gift_day = String(cfg.get_value("economy", "last_gift_day", ""))
	arena_points = maxi(0, int(cfg.get_value("economy", "arena_points", 0)))
	gifts_claimed = cfg.get_value("economy", "gifts_claimed", [])
	no_ads = bool(cfg.get_value("economy", "no_ads", false))
	ads = cfg.get_value("economy", "ads", {})
	# Tazos quitados del juego: fuera de la colección (si era el único inicial que faltaba, se da Hidra)
	for rid in TazoDB.RETIRED:
		collection.erase(rid)
	# Dados y Abducción ahora son Holográficos: el que ya los tiene los conserva (nivel y repetidos)
	# y solo sube su rareza
	for mid in TazoDB.MIN_MATERIAL:
		if collection.has(mid):
			var e: Dictionary = collection[mid]
			var want := TazoDB.clamp_material(mid, String(e.get("material", "plastico")))
			if want != String(e.get("material", "plastico")):
				e["material"] = want
				e["stats"] = TazoDB.roll_stats(want)
	if collection.is_empty():
		_grant_starters()

	# Preferencias de partida y personalización de cada slot
	game_mode = clampi(int(cfg.get_value("settings", "game_mode", GameMode.VS_AI)), 0, 1) as GameMode
	player_count = clampi(int(cfg.get_value("settings", "player_count", 4)), 2, 4)
	match_type = String(cfg.get_value("settings", "match_type", "billar"))
	if not match_type in MODES_ON:
		match_type = "billar"
	marble_look = int(cfg.get_value("settings", "marble_look", 0))
	casual_unlocked = int(cfg.get_value("economy", "casual_unlocked", 1))
	racha_stage = clampi(int(cfg.get_value("economy", "racha_stage", 0)), 0, RACHA_STAGES - 1)
	racha_wins = int(cfg.get_value("economy", "racha_wins", 0))
	casual_fail_level = int(cfg.get_value("economy", "casual_fail_level", 0))
	aura = int(cfg.get_value("economy", "aura", 0))
	daily_day = int(cfg.get_value("daily", "day", 0))
	missions = cfg.get_value("daily", "missions", [])
	missions_bonus_claimed = bool(cfg.get_value("daily", "bonus", false))
	login_step = int(cfg.get_value("daily", "login_step", 0))
	login_last_day = int(cfg.get_value("daily", "login_last", 0))
	aura_best = int(cfg.get_value("economy", "aura_best", 0))
	casual_fail_count = int(cfg.get_value("economy", "casual_fail_count", 0))
	casual_stars = cfg.get_value("economy", "casual_stars", {})
	rush_best = int(cfg.get_value("economy", "rush_best", 0))
	avatar_id = String(cfg.get_value("settings", "avatar", "gatito"))
	user_name = String(cfg.get_value("settings", "user_name", ""))
	stats = cfg.get_value("economy", "stats", {"wins": 0, "losses": 0, "games": 0})
	seen = cfg.get_value("economy", "seen", [])
	sound_on = bool(cfg.get_value("settings", "sound_on", true))
	music_volume = float(cfg.get_value("settings", "music_volume", 0.7))
	language = String(cfg.get_value("settings", "language", "auto"))
	apply_sound()
	if not AVATARS.has(avatar_id):
		avatar_id = "gatito"
	reto_done_day = int(cfg.get_value("economy", "reto_done_day", 0))
	for i in range(players.size()):
		var section := "slot_%d" % i
		var style_id := String(cfg.get_value(section, "style_id", players[i]["style_id"]))
		if _is_valid_style(style_id):
			players[i]["style_id"] = style_id
		var color_idx := int(cfg.get_value(section, "color_index", players[i]["color_index"]))
		_apply_color_preset(i, color_idx)
		var deck: Array = _fix_deck(cfg.get_value(section, "deck", players[i]["deck"]))
		if _is_valid_deck(deck):
			players[i]["deck"] = deck.duplicate()
	_sync_control_types()
	_ensure_used_items_owned()


func save_economy() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("economy", "marbles_bank", marbles_bank)
	cfg.set_value("economy", "monedas", monedas)
	cfg.set_value("economy", "collection", collection)
	cfg.set_value("economy", "bags", bags)
	cfg.set_value("economy", "bag_chain_end", bag_chain_end)
	cfg.set_value("economy", "owned_styles", owned_styles)
	cfg.set_value("economy", "owned_envases", owned_envases)
	cfg.set_value("economy", "envase", envase)
	cfg.set_value("economy", "festejo", festejo)
	cfg.set_value("economy", "owned_festejos", owned_festejos)
	cfg.set_value("economy", "owned_emotes", owned_emotes)
	cfg.set_value("economy", "bought_products", bought_products)
	cfg.set_value("economy", "bag_stash", bag_stash)
	cfg.set_value("economy", "purchase_tokens", purchase_tokens)
	cfg.set_value("economy", "offer_day", offer_day)
	cfg.set_value("economy", "owned_avatars", owned_avatars)
	cfg.set_value("economy", "owned_shot_fx", owned_shot_fx)
	cfg.set_value("economy", "shop_rot_period", shop_rot_period)
	cfg.set_value("economy", "shop_rot_ids", shop_rot_ids)
	cfg.set_value("economy", "shot_fx", shot_fx)
	cfg.set_value("economy", "equipped_emotes", equipped_emotes)
	cfg.set_value("economy", "last_gift_day", last_gift_day)
	cfg.set_value("economy", "arena_points", arena_points)
	cfg.set_value("economy", "gifts_claimed", gifts_claimed)
	cfg.set_value("economy", "no_ads", no_ads)
	cfg.set_value("economy", "ads", ads)
	cfg.set_value("settings", "game_mode", int(game_mode))
	cfg.set_value("settings", "player_count", player_count)
	cfg.set_value("settings", "match_type", match_type)
	cfg.set_value("settings", "marble_look", marble_look)
	cfg.set_value("economy", "casual_unlocked", casual_unlocked)
	cfg.set_value("economy", "racha_stage", racha_stage)
	cfg.set_value("economy", "racha_wins", racha_wins)
	cfg.set_value("economy", "casual_fail_level", casual_fail_level)
	cfg.set_value("economy", "aura", aura)
	cfg.set_value("daily", "day", daily_day)
	cfg.set_value("daily", "missions", missions)
	cfg.set_value("daily", "bonus", missions_bonus_claimed)
	cfg.set_value("daily", "login_step", login_step)
	cfg.set_value("daily", "login_last", login_last_day)
	cfg.set_value("economy", "aura_best", aura_best)
	cfg.set_value("economy", "casual_fail_count", casual_fail_count)
	cfg.set_value("economy", "casual_stars", casual_stars)
	cfg.set_value("economy", "rush_best", rush_best)
	cfg.set_value("settings", "avatar", avatar_id)
	cfg.set_value("settings", "user_name", user_name)
	cfg.set_value("economy", "stats", stats)
	cfg.set_value("economy", "seen", seen)
	cfg.set_value("settings", "sound_on", sound_on)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "language", language)
	cfg.set_value("economy", "reto_done_day", reto_done_day)
	for i in range(players.size()):
		var section := "slot_%d" % i
		cfg.set_value(section, "style_id", players[i]["style_id"])
		cfg.set_value(section, "color_index", players[i]["color_index"])
		cfg.set_value(section, "deck", players[i]["deck"])
	cfg.save(SAVE_PATH)


## Mazo guardado con Tazos que ya no existen: solo se cambia ese hueco (por uno tuyo que no esté
## en el mazo, o uno del mazo inicial), no todo el mazo.
func _fix_deck(deck: Array) -> Array:
	var out: Array = []
	for id in deck:
		if TazoDB.exists(String(id)) and not out.has(String(id)):
			out.append(String(id))
	var spare: Array = collection.keys().filter(func(i): return TazoDB.exists(String(i))) + TazoDB.DEFAULT_DECK
	for id in spare:
		if out.size() >= 3:
			break
		if not out.has(String(id)):
			out.append(String(id))
	return out


func _is_valid_deck(deck: Array) -> bool:
	if deck.size() != 3:
		return false
	for id in deck:
		if not TazoDB.exists(String(id)):
			return false
	return true


func get_player_deck(slot_idx: int) -> Array:
	var deck: Array = get_player_config(slot_idx).get("deck", TazoDB.DEFAULT_DECK)
	return deck.duplicate() if _is_valid_deck(deck) else TazoDB.DEFAULT_DECK.duplicate()


func set_player_deck(slot_idx: int, deck: Array) -> void:
	if slot_idx < 0 or slot_idx >= players.size() or not _is_valid_deck(deck):
		return
	players[slot_idx]["deck"] = deck.duplicate()
	save_economy()


## Adorno 3D de la skin ("cactus", "erizo", "diablo") o "" si no lleva (ver MarbleDeco).
func style_deco(style_id: String) -> String:
	for st in MARBLE_STYLES:
		if st["id"] == style_id:
			return String(st.get("deco", ""))
	return ""


func style_look(style_id: String) -> int:
	for st in MARBLE_STYLES:
		if st["id"] == style_id:
			return int(st.get("look", 0))
	return 0


func _is_valid_style(style_id: String) -> bool:
	for s in MARBLE_STYLES:
		if s["id"] == style_id:
			return true
	return false


func set_match_type(t: String) -> void:
	match_type = t
	save_economy()


static func avatar_tex(id: String) -> Texture2D:
	return load("res://assets/ui/avatars/%s.png" % id) as Texture2D


# ---------------------------------------------------------------- Rival bot
# Cuando nadie más está buscando partida, JUGAR te junta con un bot que se ve como un jugador más.
# Sus nombres viven solo aquí: nunca van al servidor, así que no apartan ningún nombre y un jugador
# real puede llamarse igual sin problema.
const BOT_NAMES := [
	"CANICAPRO", "JUANCABALLO", "NOPELEEN", "ELPEPE", "PELUSA777", "MANITAS", "TIROLOCO",
	"BOLITAFELIZ", "ELCOMPACHUY", "XXCANICAXX", "ELTIORULI", "LAPATRONA", "PAPUPRO", "NOMEVEAS",
	"MIAUMIAU", "ELGUERO", "DOÑAPELOS", "CHISPITAS", "SINMANOS", "LAMEROMERO", "CUCHURRUMIN",
	"ELNIÑOBOLA", "SOYMALITO", "TACODEOJO", "PANCHITO99", "REYDELHOYO", "PUROTIRO", "CANICON",
	"COMOVES", "CHAMAQUITO", "ELQUENOFALLA", "AHORITAVENGO", "NOMASMIRANDO", "5MINUTOS",
	"LAQUETEGANA", "BOLAOCHO", "ELMANCO", "TODOPODEROSO", "YANOJUEGO", "ELDEPAPEL",
]
var bot_rival: Dictionary = {}   # rival bot de la partida de billar: {name, avatar, points}; vacío = sin bot


## Un rival bot nuevo: nombre de la lista (nunca igual al tuyo), foto al azar y puntos cerca de los tuyos.
func new_bot_rival() -> Dictionary:
	var names: Array = BOT_NAMES.duplicate()
	names.erase(display_name())
	var pool: Array = AVATARS.duplicate()
	pool.erase(avatar_id)
	bot_rival = {
		"name": String(names.pick_random()),
		"avatar": String(pool.pick_random()) if not pool.is_empty() else avatar_id,
		"points": maxi(0, arena_points + randi_range(-45, 45)),
	}
	return bot_rival


## Nombre del rival de la IA. Nunca sale "LA IA": si la partida se armó sin pasar por la búsqueda
## (volver a la partida, revancha, pruebas) se inventa un rival bot con nombre ahí mismo.
func ai_rival_name() -> String:
	if bot_rival.is_empty() or String(bot_rival.get("name", "")) == "":
		new_bot_rival()
	return String(bot_rival["name"])


var _shot_ads := [0, 0]   # [día, cuántos "+2 TIROS" con anuncio viste hoy] (no se guarda: es un tope suave)


func shot_ads_today() -> int:
	return int(_shot_ads[1]) if int(_shot_ads[0]) == today_key() else 0


func note_shot_ad() -> void:
	_shot_ads = [today_key(), shot_ads_today() + 1]


## Carrera: cuántas veces seguidas llevas perdiendo este nivel.
func casual_fails(lvl: int) -> int:
	return casual_fail_count if casual_fail_level == lvl else 0


## Carrera: anota cómo te fue (ganar borra la cuenta; perder la sube). Lo guarda quien llama.
func casual_note_result(lvl: int, win: bool) -> void:
	if win:
		casual_fail_level = 0
		casual_fail_count = 0
		return
	if casual_fail_level != lvl:
		casual_fail_level = lvl
		casual_fail_count = 0
	casual_fail_count += 1


## Nombre que se ve en el perfil y en la partida ("TÚ" si no has puesto uno).
func display_name() -> String:
	return user_name if user_name.strip_edges() != "" else "TÚ"


func set_user_name(n: String) -> void:
	user_name = n.strip_edges().to_upper().left(12)
	save_economy()
	avatar_changed.emit()


func avatar_unlocked(id: String) -> bool:
	if not AVATAR_UNLOCKS.has(id):
		return true
	var req: Array = AVATAR_UNLOCKS[id]
	return avatar_progress(id) >= int(req[1])


func avatar_progress(id: String) -> int:
	if not AVATAR_UNLOCKS.has(id):
		return 0
	match String(AVATAR_UNLOCKS[id][0]):
		"casual":
			return casual_unlocked
		"rush":
			return rush_best
		"bolsa":
			return 1 if owned_avatars.has(id) else 0
		var k:
			return int(stats.get(k, 0))


## Suma una partida 1v1 a las estadísticas (para desbloquear fotos).
# ---------------------------------------------------------------- Diario

## Si cambió el día, salen 3 misiones nuevas (distintas entre sí, iguales para el mismo día).
func ensure_daily() -> void:
	var today := today_key()
	if daily_day == today and missions.size() == 3:
		return
	daily_day = today
	missions_bonus_claimed = false
	missions = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("misiones_%d" % today)
	var kinds: Array = MISSION_KINDS.keys()
	for i in kinds.size():   # barajar con la semilla del día
		var j := rng.randi_range(i, kinds.size() - 1)
		var t = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = t
	for i in 3:
		var k := String(kinds[i])
		var tier := i   # una fácil, una media y una más difícil
		var goal := int((MISSION_KINDS[k]["goals"] as Array)[tier])
		missions.append({"kind": k, "goal": goal, "prog": 0,
			"canicas": [30, 50, 0][tier], "monedas": [0, 0, 2][tier], "claimed": false})
	save_economy()


## Avance de misiones ("jugar", "ganar", "meter", "tazos", "carrera"). Lo guarda quien llama (o aquí si save).
func mission_add(kind: String, n: int = 1, save := false) -> void:
	if n <= 0:
		return
	ensure_daily()
	var changed := false
	for m in missions:
		if String(m["kind"]) == kind and int(m["prog"]) < int(m["goal"]):
			m["prog"] = mini(int(m["prog"]) + n, int(m["goal"]))
			changed = true
	if changed:
		if save:
			save_economy()
		daily_changed.emit()


func mission_text(m: Dictionary) -> String:
	return tr(String(MISSION_KINDS[String(m["kind"])]["text"])) % int(m["goal"])


## Cobra una misión terminada. Devuelve true si se pudo.
func claim_mission(i: int) -> bool:
	ensure_daily()
	if i < 0 or i >= missions.size():
		return false
	var m: Dictionary = missions[i]
	if bool(m["claimed"]) or int(m["prog"]) < int(m["goal"]):
		return false
	m["claimed"] = true
	if int(m["canicas"]) > 0:
		add_won_marbles(int(m["canicas"]))
	if int(m["monedas"]) > 0:
		add_monedas(int(m["monedas"]))
	save_economy()
	daily_changed.emit()
	return true


func missions_all_claimed() -> bool:
	ensure_daily()
	for m in missions:
		if not bool(m["claimed"]):
			return false
	return true


## Premio por las 3 del día: una bolsa (se abre al momento). Devuelve true si se dio.
func claim_missions_bonus() -> bool:
	if missions_bonus_claimed or not missions_all_claimed():
		return false
	missions_bonus_claimed = true
	bag_stash.append(MISSIONS_BONUS_BAG)
	save_economy()
	daily_changed.emit()
	return true


## ¿Hoy ya cobraste tu casilla de la racha de días?
func login_claimed_today() -> bool:
	return login_last_day == today_key()


## Cobra la casilla de hoy. Devuelve el premio que dio ({} si ya se había cobrado).
func claim_login() -> Dictionary:
	if login_claimed_today():
		return {}
	var r: Dictionary = LOGIN_REWARDS[login_step % LOGIN_REWARDS.size()]
	login_step = (login_step % LOGIN_REWARDS.size()) + 1
	login_last_day = today_key()
	if r.has("canicas"):
		add_won_marbles(int(r["canicas"]))
	if r.has("monedas"):
		add_monedas(int(r["monedas"]))
	if r.has("bolsa"):
		bag_stash.append(String(r["bolsa"]))
	save_economy()
	daily_changed.emit()
	return r


## Cuántas cosas del Diario puedes cobrar ahorita (para el "!" del botón).
func daily_pending() -> int:
	ensure_daily()
	var n := 0 if login_claimed_today() else 1
	for m in missions:
		if not bool(m["claimed"]) and int(m["prog"]) >= int(m["goal"]):
			n += 1
	if not missions_bonus_claimed and missions_all_claimed():
		n += 1
	return n


## Suma (ganaste) o tira (perdiste) el aura. Devuelve cuánta tenías antes. Lo guarda quien llama.
func note_aura(won: bool) -> int:
	var before := aura
	aura = aura + 1 if won else 0
	aura_best = maxi(aura_best, aura)
	aura_changed.emit(aura)
	return before


## ¿Este número de aura merece festejo grande? (3, 5, 10, 15, 20, 25...)
static func aura_milestone(n: int) -> bool:
	return n == 3 or n == 5 or (n >= 10 and n % 5 == 0)


func record_match(won: bool) -> void:
	stats["games"] = int(stats.get("games", 0)) + 1
	games_this_session += 1
	var k := "wins" if won else "losses"
	stats[k] = int(stats.get(k, 0)) + 1
	mission_add("jugar")
	if won:
		mission_add("ganar")
	save_economy()


## Fotos ya desbloqueadas que el jugador todavía no ha visto (para el aviso de novedades).
func pending_new_avatars() -> Array:
	var out: Array = []
	for id in AVATAR_UNLOCKS:
		if avatar_unlocked(String(id)) and not seen.has("foto_" + String(id)):
			out.append(String(id))
	return out


## Devuelve true la primera vez que se ve algo (y lo marca como visto).
func mark_seen(id: String) -> bool:
	if seen.has(id):
		return false
	seen.append(id)
	save_economy()
	return true


func apply_sound() -> void:
	AudioServer.set_bus_mute(0, not sound_on)


func set_music_volume(v: float, save := true) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	var mp := get_node_or_null("/root/MusicPlayer")
	if mp:
		mp.apply_volume()
	if save:
		save_economy()


func set_sound(on: bool) -> void:
	sound_on = on
	apply_sound()
	save_economy()


func set_avatar(id: String) -> void:
	if not AVATARS.has(id) or not avatar_unlocked(id):
		return
	avatar_id = id
	save_economy()
	avatar_changed.emit()


func get_match_scene() -> String:
	match match_type:
		"billar":
			return "res://scenes/Billiard.tscn"
		"casual":
			return "res://scenes/Casual.tscn"
		"racha":
			return "res://scenes/Racha.tscn"
		"rush":
			return "res://scenes/Rush.tscn"
		"reto":
			return "res://scenes/Reto.tscn"
		"caos":
			return "res://scenes/Caos.tscn"
	return "res://scenes/Main.tscn"


static func today_key() -> int:
	var d := Time.get_date_dict_from_system()
	return int(d["year"]) * 10000 + int(d["month"]) * 100 + int(d["day"])


func set_player_count(count: int) -> void:
	player_count = clampi(count, 2, 4)
	save_economy()


func add_won_marbles(amount: int) -> void:
	if amount == 0:
		return
	marbles_bank = maxi(0, marbles_bank + amount)
	save_economy()
	marbles_bank_changed.emit(marbles_bank)


static func get_safe_margins(viewport: Viewport, min_l: float = 16.0, min_t: float = 52.0, min_r: float = 16.0, min_b: float = 28.0) -> Dictionary:
	var defaults := {"left": min_l, "top": min_t, "right": min_r, "bottom": min_b}
	if not viewport:
		return defaults
	var is_mobile := OS.has_feature("mobile") or OS.get_name() == "Android" or OS.get_name() == "iOS"
	if not is_mobile:
		return defaults
	var safe_rect := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	var vis_size := viewport.get_visible_rect().size
	if win_size.x <= 0 or win_size.y <= 0 or vis_size.x <= 0.0 or vis_size.y <= 0.0 or safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return defaults
	if safe_rect.position.x < 0 or safe_rect.position.y < 0 or safe_rect.position.x > win_size.x / 3 or safe_rect.position.y > win_size.y / 3:
		return defaults
	var sx := vis_size.x / float(win_size.x)
	var sy := vis_size.y / float(win_size.y)
	var safe_l := clampf(float(safe_rect.position.x) * sx, 0.0, 48.0)
	var safe_t := clampf(float(safe_rect.position.y) * sy, 0.0, 96.0)
	var safe_r := clampf(float(maxi(0, win_size.x - (safe_rect.position.x + safe_rect.size.x))) * sx, 0.0, 48.0)
	var safe_b := clampf(float(maxi(0, win_size.y - (safe_rect.position.y + safe_rect.size.y))) * sy, 0.0, 68.0)
	return {
		"left": maxf(min_l, safe_l + 10.0),
		"top": maxf(min_t, safe_t + 12.0),
		"right": maxf(min_r, safe_r + 10.0),
		"bottom": maxf(min_b, safe_b + 14.0),
	}


static func get_safe_top_margin(viewport: Viewport, min_margin: float = 48.0, extra_pad: float = 12.0) -> float:
	var m := get_safe_margins(viewport, 16.0, min_margin, 16.0, 28.0)
	return maxf(min_margin, float(m["top"]) + maxf(0.0, extra_pad - 12.0))


static func style_comic_button(btn: Button, bg: Color, icon_tex: Texture2D = null, icon_w: int = 36, h_pad: float = 14.0) -> void:
	if not btn:
		return
	var sb_n := StyleBoxFlat.new()
	sb_n.content_margin_left = h_pad
	sb_n.content_margin_top = 10.0
	sb_n.content_margin_right = h_pad
	sb_n.content_margin_bottom = 10.0
	sb_n.bg_color = bg
	sb_n.set_border_width_all(4)
	sb_n.border_color = Color(0.05, 0.04, 0.08, 1.0)
	sb_n.set_corner_radius_all(10)
	sb_n.shadow_color = Color(0.04, 0.03, 0.07, 0.92)
	sb_n.shadow_size = 1
	sb_n.shadow_offset = Vector2(3, 5)

	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = bg.lightened(0.14)

	var sb_p := sb_n.duplicate() as StyleBoxFlat
	sb_p.bg_color = bg.darkened(0.18)
	sb_p.content_margin_top = 12.0
	sb_p.content_margin_bottom = 8.0
	sb_p.shadow_offset = Vector2(1, 2)

	var sb_f := StyleBoxEmpty.new()

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("focus", sb_f)
	btn.add_theme_constant_override("icon_max_width", icon_w)
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if icon_tex != null:
		btn.icon = icon_tex


func reset_default_players() -> void:
	players.clear()
	var default_styles := ["rubi", "trebol", "cristalina", "cromada"]
	var default_colors := [0, 1, 2, 3]
	for i in range(4):
		var preset: Dictionary = COLOR_PRESETS[default_colors[i]]
		players.append({
			"id": i,
			"name": DEFAULT_SLOT_NAMES[i],
			"control": ControlType.HUMAN if i == 0 else ControlType.AI,
			"style_id": default_styles[i],
			"color_index": default_colors[i],
			"primary_color": preset["primary"],
			"secondary_color": preset["secondary"],
			"deck": TazoDB.DEFAULT_DECK.duplicate(),
		})
	_sync_control_types()


func set_game_mode(mode: GameMode) -> void:
	game_mode = mode
	_sync_control_types()
	save_economy()


func _sync_control_types() -> void:
	for i in range(players.size()):
		if game_mode == GameMode.LOCAL_MULTIPLAYER:
			players[i]["control"] = ControlType.HUMAN
			players[i]["name"] = tr("J%d") % (i + 1)
		else:
			players[i]["control"] = ControlType.HUMAN if i == 0 else ControlType.AI
			players[i]["name"] = tr("TU (J1)") if i == 0 else tr("BOT %d") % i


func set_player_style(slot_idx: int, style_id: String) -> void:
	if slot_idx < 0 or slot_idx >= players.size():
		return
	players[slot_idx]["style_id"] = style_id
	save_economy()


func set_player_color_preset(slot_idx: int, preset_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= players.size():
		return
	_apply_color_preset(slot_idx, preset_idx)
	save_economy()


func _apply_color_preset(slot_idx: int, preset_idx: int) -> void:
	var idx := posmod(preset_idx, COLOR_PRESETS.size())
	var preset: Dictionary = COLOR_PRESETS[idx]
	players[slot_idx]["color_index"] = idx
	players[slot_idx]["primary_color"] = preset["primary"]
	players[slot_idx]["secondary_color"] = preset["secondary"]


func get_player_config(slot_idx: int) -> Dictionary:
	if players.is_empty():
		reset_default_players()
	return players[clampi(slot_idx, 0, players.size() - 1)]


func is_slot_ai(slot_idx: int) -> bool:
	var cfg := get_player_config(slot_idx)
	return int(cfg.get("control", ControlType.AI)) == ControlType.AI


# ---------------------------------------------------------------- Perfil, colección y bolsas

func _new_profile() -> void:
	marbles_bank = START_CANICAS
	monedas = START_MONEDAS
	bags = [{"kind": "chica", "ready_at": 1}]  # la primera bolsa viene lista para abrir
	owned_styles = STARTER_STYLES.duplicate()
	owned_emotes = []
	owned_avatars = []
	owned_shot_fx = ["resortera"]
	shop_rot_ids = []
	shop_rot_period = -1
	owned_festejos = []
	festejo = "aleatorio"
	shot_fx = "resortera"
	equipped_emotes = DEFAULT_EMOTES.duplicate()
	_fix_emotes()
	_grant_starters()
	_ensure_used_items_owned()


func _grant_starters() -> void:
	for id in STARTER_TAZOS:
		if not collection.has(id):
			collection[id] = {"material": TazoDB.clamp_material(id, "plastico"), "stats": []}


## Lo que ya está en un mazo o puesto en una canica nunca queda bloqueado.
func _ensure_used_items_owned() -> void:
	for p in players:
		for id in p.get("deck", []):
			if TazoDB.exists(String(id)) and not collection.has(String(id)):
				collection[String(id)] = {"material": TazoDB.clamp_material(String(id), "plastico"), "stats": []}
		var st := String(p.get("style_id", ""))
		if st != "" and not owned_styles.has(st):
			owned_styles.append(st)


func owns_tazo(id: String) -> bool:
	return collection.has(id)


func get_tazo_material(id: String) -> String:
	if collection.has(id):
		return String(collection[id].get("material", "plastico"))
	return TazoDB.get_default_material(id)


func get_tazo_stats(id: String) -> Array:
	return collection[id].get("stats", []) if collection.has(id) else []


func get_tazo_level(id: String) -> int:
	return int(collection[id].get("level", 1)) if collection.has(id) else 1


func get_tazo_copies(id: String) -> int:
	return int(collection[id].get("copies", 0)) if collection.has(id) else 0


func can_level_tazo(id: String) -> bool:
	var lv := get_tazo_level(id)
	return owns_tazo(id) and lv < TazoDB.MAX_LEVEL \
		and marbles_bank >= TazoDB.level_cost_canicas(lv) and get_tazo_copies(id) >= TazoDB.level_cost_copies(lv)


func level_up_tazo(id: String) -> bool:
	if not can_level_tazo(id):
		return false
	var lv := get_tazo_level(id)
	collection[id]["copies"] = get_tazo_copies(id) - TazoDB.level_cost_copies(lv)
	collection[id]["level"] = lv + 1
	spend("canicas", TazoDB.level_cost_canicas(lv))
	save_economy()
	collection_changed.emit()
	return true


## Suma los stats de un mazo: {"costo": {id: n}, "carga": %, "empuje": %, "iman": %, "suerte": %}
func get_deck_mods(deck: Array) -> Dictionary:
	var mods := {"costo": {}, "carga": 0, "empuje": 0, "iman": 0, "suerte": 0}
	for id in deck:
		var sid := String(id)
		var lv := get_tazo_level(sid)
		if lv > 1:
			mods["costo"][sid] = TazoDB.level_cost_discount(lv)
		for st in get_tazo_stats(sid):
			var t := String(st.get("type", ""))
			t = String(TazoDB.LEGACY_STATS.get(t, t))
			var v := int(round(float(st.get("value", 0)) * TazoDB.level_stat_mult(lv)))
			if mods.has(t) and t != "costo":
				mods[t] = int(mods[t]) + v
	return mods

func get_currency(currency: String) -> int:
	return monedas if currency == "monedas" else marbles_bank


func spend(currency: String, amount: int) -> bool:
	if get_currency(currency) < amount:
		return false
	if currency == "monedas":
		add_monedas(-amount)
	else:
		add_won_marbles(-amount)
	return true


## Regalos del servidor: suma los que aún no cobró este teléfono y los recuerda (si se pierde la
## confirmación con el servidor no se cobran dos veces). Regresa los que sí eran nuevos.
func claim_gifts(list: Array) -> Array:
	var fresh: Array = []
	for g in list:
		if not g is Dictionary:
			continue
		var id := int(g.get("id", 0))
		if id <= 0 or gifts_claimed.has(id):
			continue
		gifts_claimed.append(id)
		fresh.append(g)
		monedas = maxi(0, monedas + clampi(int(g.get("monedas", 0)), 0, 100000))
		marbles_bank = maxi(0, marbles_bank + clampi(int(g.get("canicas", 0)), 0, 1000000))
	while gifts_claimed.size() > 200:
		gifts_claimed.pop_front()
	if not fresh.is_empty():
		save_economy()
		monedas_changed.emit(monedas)
		marbles_bank_changed.emit(marbles_bank)
	return fresh


func add_monedas(amount: int) -> void:
	if amount == 0:
		return
	monedas = maxi(0, monedas + amount)
	save_economy()
	monedas_changed.emit(monedas)


# --- Bolsas en las ranuras de Inicio (con temporizador, una a la vez)
# Se abren SOLAS en fila: cuando termina una arranca la siguiente, aunque la app esté cerrada
# (todo va con la hora del sistema; al volver se calcula cuáles ya terminaron).

func add_bag(kind: String) -> bool:
	if bags.size() >= MAX_BAGS or not BAG_KINDS.has(kind):
		return false
	bags.append({"kind": kind, "ready_at": 0, "q": now()})
	_tick_bags()
	save_economy()
	bags_changed.emit()
	return true


## Arranca las que siguen en la fila. Si la anterior terminó mientras no estabas, la siguiente
## empezó justo a esa hora (no cuando abres la app).
func _tick_bags() -> bool:
	var changed := false
	var t := now()
	while true:
		var busy := false
		var next := -1
		for i in bags.size():
			var at := int(bags[i].get("ready_at", 0))
			if at > t:
				busy = true
				break
			if at == 0 and next < 0:
				next = i
		if busy or next < 0:
			break
		var b: Dictionary = bags[next]
		if int(b.get("q", 0)) <= 0:
			b["q"] = t   # bolsas viejas sin fila: entran ya
		var start := maxi(bag_chain_end, int(b["q"]))
		b["ready_at"] = maxi(start + int(BAG_KINDS[b["kind"]]["secs"]), 2)
		bag_chain_end = int(b["ready_at"])
		changed = true
	if changed:
		save_economy()
	return changed


static func now() -> int:
	return int(Time.get_unix_time_from_system())


## "lista", "abriendo" (corre el tiempo) o "en_fila" (arranca sola cuando termine la de antes)
func bag_state(i: int) -> String:
	if _tick_bags():
		bags_changed.emit.call_deferred()
	var at := int(bags[i].get("ready_at", 0))
	if at == 0:
		return "en_fila"   # espera su turno: arranca sola cuando acabe la que se está abriendo
	return "lista" if now() >= at else "abriendo"


func bag_remaining(i: int) -> int:
	return maxi(0, int(bags[i].get("ready_at", 0)) - now())


func is_any_bag_unlocking() -> bool:
	for i in bags.size():
		if bag_state(i) == "abriendo":
			return true
	return false


## Monedas para abrir ya: 1 por cada 10 minutos que falten (mínimo 1)
func bag_speedup_cost(i: int) -> int:
	var secs := bag_remaining(i) if bag_state(i) == "abriendo" else int(BAG_KINDS[bags[i]["kind"]]["secs"])
	return maxi(1, int(ceil(float(secs) / 600.0)))


## Anuncios que le quedan a esta bolsa para quitarle tiempo (Ads.BAG_ADS_PER_BAG por bolsa).
func bag_ads_left(i: int) -> int:
	if i < 0 or i >= bags.size():
		return 0
	return maxi(0, 3 - int(bags[i].get("ads", 0)))


## Le quita `secs` a la bolsa que se está abriendo (premio de un anuncio). La fila de atrás se recorre.
func bag_skip(i: int, secs: int) -> void:
	if bag_state(i) != "abriendo":
		return
	var t := now()
	var at := int(bags[i]["ready_at"])
	bags[i]["ads"] = int(bags[i].get("ads", 0)) + 1
	if at - secs <= t:
		bags[i]["ready_at"] = 1
		bag_chain_end = t
	else:
		bags[i]["ready_at"] = at - secs
		bag_chain_end = maxi(t, bag_chain_end - secs)
	_tick_bags()
	save_economy()
	bags_changed.emit()


func speed_up_bag(i: int) -> bool:
	if bag_state(i) == "lista":
		return true
	if not spend("monedas", bag_speedup_cost(i)):
		return false
	bags[i]["ready_at"] = 1
	bag_chain_end = now()   # la siguiente de la fila arranca ya
	_tick_bags()
	save_economy()
	bags_changed.emit()
	return true


## Saca la bolsa i de su ranura y devuelve lo que traía (ya aplicado al perfil).
func open_bag_slot(i: int) -> Dictionary:
	if i < 0 or i >= bags.size() or bag_state(i) != "lista":
		return {}
	var kind := String(bags[i]["kind"])
	bags.remove_at(i)
	bags_changed.emit()
	return open_bag(kind)


## Abre una bolsa (de ranura o comprada en la tienda): Tazos con material y stats, canicas, monedas.
func open_bag(kind: String) -> Dictionary:
	var info: Dictionary = BAG_KINDS.get(kind, BAG_KINDS["chica"])
	var result := {"kind": kind, "tazos": [], "canicas": 0, "monedas": 0}
	var ids: Array = TazoDB.TAZOS.keys()
	for k in int(info["tazos"]):
		var id := String(ids.pick_random())
		var mat := TazoDB.clamp_material(id, _roll_material(info["weights"]))
		var entry := {"id": id, "material": mat, "stats": TazoDB.roll_stats(mat), "result": "nuevo", "canicas": 0}
		if not collection.has(id):
			collection[id] = {"material": mat, "stats": entry["stats"]}
		elif TazoDB.material_rank(mat) > TazoDB.material_rank(get_tazo_material(id)):
			entry["result"] = "mejora"
			collection[id] = {"material": mat, "stats": entry["stats"], "level": get_tazo_level(id), "copies": get_tazo_copies(id)}
		else:
			entry["result"] = "repetido"
			collection[id]["copies"] = get_tazo_copies(id) + 1
			entry["canicas"] = int(DUPLICATE_CANICAS.get(mat, 5))
			result["canicas"] += int(entry["canicas"])
		result["tazos"].append(entry)
	var cr: Array = info["canicas"]
	var mr: Array = info["monedas"]
	result["canicas"] += randi_range(int(cr[0]), int(cr[1]))
	result["monedas"] = randi_range(int(mr[0]), int(mr[1]))
	# Chance de skin de canica que todavía no tienes
	# skins, efectos y festejos salen poco en bolsas (lo normal es comprarlos en la tienda)
	var skin_chance := {"chica": 0.03, "mediana": 0.06, "familiar": 0.12}
	var missing: Array = []
	for sid in SHOP_STYLES.keys():
		if not owns_style(String(sid)):
			missing.append(String(sid))
	var locked_em: Array = []
	for eid in EMOTES:
		if not owned_emotes.has(eid):
			locked_em.append(eid)
	if not locked_em.is_empty() and randf() < 0.3:
		var em := String(locked_em.pick_random())
		owned_emotes.append(em)
		result["emote"] = em
		emotes_changed.emit()
	# Chance de efecto de disparo que no tienes
	var locked_fx: Array = []
	for fid in SHOT_FX:
		if not owned_shot_fx.has(fid):
			locked_fx.append(fid)
	var fx_chance := {"chica": 0.03, "mediana": 0.06, "familiar": 0.12}
	if not locked_fx.is_empty() and randf() < float(fx_chance.get(kind, 0.08)):
		var fx := String(locked_fx.pick_random())
		owned_shot_fx.append(fx)
		result["shot_fx"] = fx
	var locked_fe: Array = []
	for fe in SHOP_FESTEJOS:
		if not owned_festejos.has(fe):
			locked_fe.append(fe)
	var fe_chance := {"chica": 0.03, "mediana": 0.06, "familiar": 0.12}
	if not locked_fe.is_empty() and randf() < float(fe_chance.get(kind, 0.03)):
		var fe := String(locked_fe.pick_random())
		owned_festejos.append(fe)
		result["festejo"] = fe
	# Chance de foto de perfil de las que solo salen en bolsas
	var locked_av: Array = []
	for aid in AVATAR_UNLOCKS:
		if String(AVATAR_UNLOCKS[aid][0]) == "bolsa" and not owned_avatars.has(aid):
			locked_av.append(String(aid))
	var av_chance := {"chica": 0.08, "mediana": 0.15, "familiar": 0.3}
	if not locked_av.is_empty() and randf() < float(av_chance.get(kind, 0.1)):
		var av := String(locked_av.pick_random())
		owned_avatars.append(av)
		result["foto"] = av
		avatar_changed.emit()
	if not missing.is_empty() and randf() < float(skin_chance.get(kind, 0.1)):
		var sk := String(missing.pick_random())
		owned_styles.append(sk)
		result["skin"] = sk
		styles_changed.emit()
	marbles_bank += int(result["canicas"])
	monedas += int(result["monedas"])
	save_economy()
	marbles_bank_changed.emit(marbles_bank)
	monedas_changed.emit(monedas)
	collection_changed.emit()
	return result


func _roll_material(weights: Array) -> String:
	var total := 0.0
	for w in weights:
		total += float(w)
	var r := randf() * total
	for i in weights.size():
		r -= float(weights[i])
		if r <= 0.0:
			return String(TazoDB.MATERIAL_ORDER[i])
	return "plastico"


## Al ganar: bolsa al azar si hay ranura libre (70% chica, 25% mediana, 5% familiar)
func grant_win_bag() -> String:
	var roll := randf()
	var kind := "chica" if roll < 0.70 else ("mediana" if roll < 0.95 else "familiar")
	return kind if add_bag(kind) else ""


# --- Skins y regalo diario

func style_name(style_id: String) -> String:
	for s in MARBLE_STYLES:
		if s["id"] == style_id:
			return tr(String(s["name"]))
	return style_id.to_upper()


# --- Frases (emotes)

func _fix_emotes() -> void:
	for id in EMOTES:
		if bool(EMOTES[id].get("free", false)) and not owned_emotes.has(id):
			owned_emotes.append(id)
	var clean: Array = []
	for id in equipped_emotes:
		if EMOTES.has(String(id)) and owned_emotes.has(String(id)) and not clean.has(id):
			clean.append(id)
	for id in DEFAULT_EMOTES:
		if clean.size() >= 4:
			break
		if not clean.has(id):
			clean.append(id)
	equipped_emotes = clean.slice(0, 4)


func emote_text(id: String) -> String:
	return tr(String(EMOTES.get(id, {}).get("text", id)))


func owns_emote(id: String) -> bool:
	return owned_emotes.has(id)


func buy_emote(id: String) -> bool:
	if owns_emote(id) or not EMOTES.has(id):
		return false
	if not spend("canicas", int(EMOTES[id].get("price", 50))):
		return false
	owned_emotes.append(id)
	save_economy()
	emotes_changed.emit()
	return true


func equip_emote(slot_i: int, id: String) -> void:
	if not owns_emote(id) or slot_i < 0 or slot_i > 3:
		return
	var at := equipped_emotes.find(id)
	if at >= 0:
		equipped_emotes[at] = equipped_emotes[slot_i]
	equipped_emotes[slot_i] = id
	save_economy()
	emotes_changed.emit()


func owns_style(style_id: String) -> bool:
	return owned_styles.has(style_id)


func buy_style(style_id: String) -> bool:
	if owns_style(style_id) or not SHOP_STYLES.has(style_id):
		return false
	var offer: Dictionary = SHOP_STYLES[style_id]
	if not spend(String(offer["currency"]), int(offer["price"])):
		return false
	owned_styles.append(style_id)
	save_economy()
	styles_changed.emit()
	return true


func _today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]


func can_claim_gift() -> bool:
	return last_gift_day != _today()


func claim_gift() -> int:
	if not can_claim_gift():
		return 0
	last_gift_day = _today()
	add_won_marbles(DAILY_GIFT)
	add_monedas(DAILY_GIFT_MONEDAS)
	return DAILY_GIFT


# ---------------------------------------------------------------- Arenas (puntos)

func get_arena_index(points: int = -1) -> int:
	var p := arena_points if points < 0 else points
	var idx := 0
	for i in ARENAS.size():
		if p >= int(ARENAS[i]["min"]):
			idx = i
	return idx


func get_arena_name() -> String:
	return String(ARENAS[get_arena_index()]["name"])


## Puntos de la siguiente arena (-1 si ya estás en la última)
func get_next_arena_min() -> int:
	var i := get_arena_index()
	return int(ARENAS[i + 1]["min"]) if i + 1 < ARENAS.size() else -1


## Suma/resta puntos según el lugar (1 = ganaste). No baja de la arena que ya alcanzaste.
func apply_match_points(place: int) -> int:
	var delta := POINTS_WIN if place == 1 else (POINTS_SECOND if place == 2 else POINTS_LOSS)
	var floor_pts := int(ARENAS[get_arena_index()]["min"])
	var before := arena_points
	arena_points = maxi(floor_pts, arena_points + delta)
	save_economy()
	points_changed.emit(arena_points)
	return arena_points - before


func match_canicas(place: int) -> int:
	return REWARD_WIN if place == 1 else (REWARD_SECOND if place == 2 else REWARD_PLAY)
