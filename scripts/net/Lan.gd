extends Node
## Jugar contra un amigo: por internet (relay en el servidor, sala con código de 5 letras) o en la
## misma Wi-Fi sin internet. La partida no sabe cuál es: usa send(), net_message y link_changed.
##
## EN LÍNEA: los dos se conectan por WebSocket al relay (RELAY_URL); el host crea la sala y el relay
## le da el código; el invitado entra con ese código. El relay solo pasa los mensajes de uno al otro.
##
## MISMA WI-FI, sin servidor:
## - El host abre una sala (ENet en GAME_PORT) y la anuncia cada segundo por UDP (BEACON_PORT).
## - El invitado escucha esos anuncios y ve las salas cercanas; si su teléfono bloquea los anuncios,
##   entra con el código de la sala (es la IP del host escrita en 7 letras).
## - Al conectarse se mandan su perfil (nombre, foto, skin, mazo). El host es quien manda en la partida.
## - Si a media partida se cae la conexión, el host guarda el lugar y el invitado reintenta solo;
##   el host lo reconoce por su ficha de sesión y le vuelve a mandar cómo va la partida.

signal hosts_changed(hosts: Array)           # salas encontradas: [{ip, name, avatar, code}]
signal lobby_changed                          # cambió quién está en la sala
signal failed(reason: String)                 # no_conecta, version, llena, salio, puerto
signal start_requested(setup: Dictionary)     # el host tocó EMPEZAR: los dos abren la partida en red
signal net_message(msg: Dictionary)           # mensajes de la partida (ver NetBilliardMatch)
signal link_changed(up: bool)                 # a media partida: se cayó / volvió la conexión
signal search_changed(n: int)                 # buscando rival: n = cuántos buscan ahora

const PROTO := 4   # 4: en línea por el relay
const RELAY_URL := "wss://canicas.ravynstudio.mx/sala"   # pruebas: -- --relay=ws://127.0.0.1:8080
const RELAY_PING := 4.0      # en línea: "¿sigues ahí?" al relay...
const RELAY_DEAD := 11.0     # ...y si no contesta en este tiempo, la conexión se murió
const ONLINE_CODE_LEN := 5
const REJOIN_EVERY := 6.0    # un intento a la vez: si se queda colgado tanto tiempo, otro nuevo...
const REJOIN_FOR := 65.0     # ...durante este tiempo (la partida se rinde antes, a los 60)
# Cuánto aguanta ENet sin oír al otro (app en segundo plano, Wi-Fi que se va): mín. y máx. en ms
const PEER_TIMEOUT_MIN := 15000
const PEER_TIMEOUT_MAX := 45000
const RETURN_FILE := "user://volver_partida.cfg"   # invitado: para volver si la app se cerró
const RETURN_FOR := 55.0     # segundos para volver a la mesa (el host espera 60)
const GAME_PORT := 47801
const BEACON_PORT := 47800
const BEACON_EVERY := 1.0
const HOST_TTL := 3.5
const JOIN_TIMEOUT := 7.0
# 32 signos sin 0/O ni 1/I, para que el código no se confunda al dictarlo
const CODE_ABC := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"

enum Role { NONE, HOST, GUEST }
enum Mode { LAN, ONLINE }

var role := Role.NONE
var mode := Mode.LAN
var room_code := ""               # en línea: el código de la sala (5 letras)
var me: Dictionary = {}
var friend: Dictionary = {}       # vacío mientras no haya nadie más en la sala
var match_on := false             # hay una partida en red abierta (NetBilliard)
var searching := false            # en la fila de BUSCAR RIVAL (todavía sin sala)
var quick := false                # la partida es contra un desconocido (emparejada por el relay)
var link_up := true               # se puede hablar con el amigo ahorita
var resume := false               # invitado: entra a una partida que ya iba (pide cómo va)

var _tok := 0                     # invitado: ficha de esta sesión (para que el host lo reconozca)
var _host_ip := ""
var _rejoin_t := -1.0             # invitado: segundos que le quedan para reintentar
var _retry_t := 0.0

var _beacon: PacketPeerUDP
var _listen: PacketPeerUDP
var _beacon_t := 0.0
var _hosts := {}                  # ip -> {info, seen}
var _join_t := -1.0

var _ws: WebSocketPeer = null     # en línea: la conexión al relay
var _ws_open := false
var _ws_first := ""               # lo primero que se le dice al relay al abrir (create/join/rejoin)
var _ws_ping_t := 0.0
var _ws_rx := 0.0                 # hora (s) de lo último que llegó del relay


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connect_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)


func in_room() -> bool:
	return role != Role.NONE


func is_host() -> bool:
	return role == Role.HOST


# ---------------------------------------------------------------- host

func host() -> bool:
	stop()
	var peer := ENetMultiplayerPeer.new()
	# lugares de sobra: el amigo que vuelve entra aunque todavía cuelguen intentos o la conexión vieja
	if peer.create_server(GAME_PORT, 4) != OK:
		failed.emit("puerto")
		return false
	multiplayer.multiplayer_peer = peer
	mode = Mode.LAN
	role = Role.HOST
	me = my_profile()
	friend = {}
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon_t = 0.0
	lobby_changed.emit()
	return true


func my_code() -> String:
	var ip := local_ip()
	return ip_to_code(ip) if ip != "" else ""


func _send_beacon() -> void:
	var msg := JSON.stringify({"g": "canicas", "v": PROTO, "n": me.get("name", ""), "a": me.get("avatar", ""),
		"c": my_code(), "busy": not friend.is_empty()}).to_utf8_buffer()
	var targets := ["255.255.255.255", "127.0.0.1"]
	for ip in _private_ips():
		var parts := ip.split(".")
		targets.append("%s.%s.%s.255" % [parts[0], parts[1], parts[2]])
	for t: String in targets:
		_beacon.set_dest_address(t, BEACON_PORT)
		_beacon.put_packet(msg)


# ---------------------------------------------------------------- invitado

func start_discovery() -> bool:
	stop_discovery()
	_listen = PacketPeerUDP.new()
	if _listen.bind(BEACON_PORT) != OK:
		_listen = null
		return false
	_hosts.clear()
	return true


func stop_discovery() -> void:
	if _listen:
		_listen.close()
	_listen = null
	_hosts.clear()


func join(ip: String) -> void:
	stop()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, GAME_PORT) != OK:
		failed.emit("no_conecta")
		return
	multiplayer.multiplayer_peer = peer
	mode = Mode.LAN
	role = Role.GUEST
	me = my_profile()
	friend = {}
	_host_ip = ip
	_tok = (randi() & 0x3fffffff) | 1
	_join_t = JOIN_TIMEOUT


func join_code(code: String) -> bool:
	var ip := code_to_ip(code)
	if ip == "":
		return false
	join(ip)
	return true


func _on_connected() -> void:
	_join_t = -1.0
	_long_timeouts(1)
	_hello.rpc_id(1, me, PROTO, _tok)


func _on_connect_failed() -> void:
	if _rejoin_t > 0.0:
		_retry_t = minf(_retry_t, 0.5)   # ese intento no pegó: otro en un momento
		return
	_fail("no_conecta")


func _on_server_gone() -> void:
	if role == Role.GUEST and match_on:
		_start_rejoin()
	else:
		_fail("salio")


func _start_rejoin() -> void:
	if _rejoin_t <= 0.0:
		_rejoin_t = REJOIN_FOR
		_set_link(false)
	_retry_t = 0.3


func _reconnect() -> void:
	if mode == Mode.ONLINE:
		_ws_close(false)
		_ws_connect({"op": "rejoin", "code": room_code, "tok": str(_tok)})
		return
	var old := multiplayer.multiplayer_peer
	if old and not old is OfflineMultiplayerPeer:
		old.close()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(_host_ip, GAME_PORT) == OK:
		multiplayer.multiplayer_peer = peer


func _set_link(up: bool) -> void:
	if link_up == up:
		return
	link_up = up
	link_changed.emit(up)


## Que no se corte por unos segundos sin oírse (el teléfono bloqueado, la app en segundo plano).
func _long_timeouts(id: int) -> void:
	if mode == Mode.ONLINE:
		return
	var p := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if p == null:
		return
	var pp := p.get_peer(id)
	if pp:
		pp.set_timeout(32, PEER_TIMEOUT_MIN, PEER_TIMEOUT_MAX)


## Manda ya lo pendiente (antes de que el sistema congele la app).
func flush() -> void:
	if _ws:
		_ws.poll()
		return
	var p := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if p and p.host:
		p.host.flush()


# ---------------------------------------------------------------- los dos

func stop() -> void:
	_ws_close(true)
	room_code = ""
	searching = false
	quick = false
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _beacon:
		_beacon.close()
	_beacon = null
	role = Role.NONE
	friend = {}
	match_on = false
	link_up = true
	resume = false
	_rejoin_t = -1.0
	_join_t = -1.0
	clear_return()


## El host empieza la partida. En el paso 1 solo avisa; el paso 2 manda aquí cómo se arma la mesa.
func request_start(setup: Dictionary = {}) -> void:
	if not is_host() or friend.is_empty():
		return
	if mode == Mode.ONLINE:
		_ws_data({"_k": "go", "s": setup})
	else:
		_go.rpc(setup)
	start_requested.emit(setup)


func _process(delta: float) -> void:
	_poll_ws(delta)
	if _beacon and role == Role.HOST:
		_beacon_t -= delta
		if _beacon_t <= 0.0:
			_beacon_t = BEACON_EVERY
			_send_beacon()
	if _rejoin_t > 0.0:
		var d := minf(delta, 0.25)   # al volver de segundo plano llega un delta enorme
		_rejoin_t -= d
		_retry_t -= d
		if _rejoin_t <= 0.0:
			_fail("salio")
		elif _retry_t <= 0.0:
			_retry_t = REJOIN_EVERY
			_reconnect()
	if _join_t > 0.0:
		_join_t -= delta
		if _join_t <= 0.0:
			_fail("no_conecta")
	if _listen:
		var changed := false
		while _listen.get_available_packet_count() > 0:
			var raw := _listen.get_packet()
			var ip := _listen.get_packet_ip()
			var d: Variant = JSON.parse_string(raw.get_string_from_utf8())
			if not (d is Dictionary) or String(d.get("g", "")) != "canicas":
				continue
			if not _hosts.has(ip):
				changed = true
			_hosts[ip] = {"seen": Time.get_ticks_msec(), "info": {
				"ip": ip,
				"name": _clean_name(d.get("n", "")),
				"avatar": String(d.get("a", "")),
				"code": String(d.get("c", "")),
				"busy": bool(d.get("busy", false)),
				"old": int(d.get("v", 0)) != PROTO,
			}}
		var now := Time.get_ticks_msec()
		for ip: String in _hosts.keys():
			if now - int(_hosts[ip]["seen"]) > HOST_TTL * 1000.0:
				_hosts.erase(ip)
				changed = true
		if changed:
			hosts_changed.emit(found_hosts())


## Una sala puede llegar por varias redes a la vez (Wi-Fi, la misma PC): se cuenta una vez por código,
## prefiriendo la IP de la Wi-Fi.
func found_hosts() -> Array:
	var by_code := {}
	for ip: String in _hosts:
		var info: Dictionary = _hosts[ip]["info"]
		var key := String(info.get("code", ip))
		if key == "":
			key = ip
		if not by_code.has(key) or String(by_code[key]["ip"]) == "127.0.0.1":
			by_code[key] = info
	return by_code.values()


func _on_peer_connected(_id: int) -> void:
	pass   # el invitado se presenta con _hello


func _on_peer_disconnected(id: int) -> void:
	if role != Role.HOST or friend.is_empty() or id != int(friend.get("peer", -1)):
		return
	if match_on:
		# a media partida se le guarda el lugar: puede volver
		friend["peer"] = 0
		_set_link(false)
	else:
		friend = {}
		lobby_changed.emit()
		failed.emit("salio")


func _fail(reason: String) -> void:
	if role == Role.NONE:
		return
	if role == Role.GUEST or mode == Mode.ONLINE:
		stop()
	failed.emit(reason)
	lobby_changed.emit()


# ---------------------------------------------------------------- mensajes

@rpc("any_peer", "call_remote", "reliable")
func _hello(profile: Dictionary, proto: int, tok: int = 0) -> void:
	_got_hello(multiplayer.get_remote_sender_id(), profile, proto, tok)


## Host: alguien se presenta (who = su número en ENet; en línea siempre ONLINE_PEER).
func _got_hello(who: int, profile: Dictionary, proto: int, tok: int) -> void:
	if role != Role.HOST:
		return
	if proto != PROTO:
		_reject(who, "version")
		return
	if not friend.is_empty() and match_on and tok != 0 and tok == int(friend.get("tok", -1)):
		# el mismo amigo que se había caído: vuelve a su lugar
		var old := int(friend.get("peer", 0))
		friend["peer"] = who
		if old != 0 and old != who:
			_kick_later(old)
		_long_timeouts(who)
		_send_welcome(who)
		_set_link(true)
		return
	if not friend.is_empty():
		_reject(who, "llena")
		return
	friend = clean_profile(profile)
	friend["peer"] = who
	friend["tok"] = tok
	_long_timeouts(who)
	_send_welcome(who)
	lobby_changed.emit()
	if quick:
		_quick_start()


func _send_welcome(who: int) -> void:
	if mode == Mode.ONLINE:
		_ws_data({"_k": "welcome", "p": me})
	else:
		_welcome.rpc_id(who, me)


func _reject(who: int, reason: String) -> void:
	if mode == Mode.ONLINE:
		_ws_data({"_k": "rej", "r": reason})
	else:
		_rejected.rpc_id(who, reason)
		_kick_later(who)


@rpc("authority", "call_remote", "reliable")
func _welcome(profile: Dictionary) -> void:
	_got_welcome(profile)


func _got_welcome(profile: Dictionary) -> void:
	_join_t = -1.0
	friend = clean_profile(profile)
	if _rejoin_t > 0.0:
		_rejoin_t = -1.0
		_set_link(true)
		return
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String) -> void:
	_fail(reason)


@rpc("authority", "call_remote", "reliable")
func _go(setup: Dictionary) -> void:
	start_requested.emit(setup)


# ---------------------------------------------------------------- partida

## Manda un mensaje al otro teléfono. Los que se pueden perder (posiciones a 30 por segundo)
## van sin confirmar por su propio canal, para no atorar a los importantes.
func send(msg: Dictionary, reliable := true) -> void:
	if role == Role.NONE or not link_up or friend.is_empty() and role == Role.HOST:
		return
	if mode == Mode.ONLINE:
		_ws_data({"_k": "m", "m": msg})   # por el relay todo llega (es TCP)
		return
	var to := 1 if role == Role.GUEST else int(friend.get("peer", 0))
	if to == 0:
		return
	if reliable:
		_msg_r.rpc_id(to, msg)
	else:
		_msg_u.rpc_id(to, msg)


@rpc("any_peer", "call_remote", "reliable")
func _msg_r(msg: Dictionary) -> void:
	_deliver(msg)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _msg_u(msg: Dictionary) -> void:
	_deliver(msg)


func _deliver(msg: Dictionary) -> void:
	var who := multiplayer.get_remote_sender_id()
	# solo se aceptan mensajes del otro jugador de la sala
	if role == Role.GUEST and who != 1:
		return
	if role == Role.HOST and who != int(friend.get("peer", -1)):
		return
	net_message.emit(msg)


func _kick_later(id: int) -> void:
	await get_tree().create_timer(0.3).timeout
	var p := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if p and role == Role.HOST and id != int(friend.get("peer", -1)) and p.get_peer(id):
		p.disconnect_peer(id)


# ---------------------------------------------------------------- perfiles

func my_profile() -> Dictionary:
	var cfg := GameConfig.get_player_config(0)
	var deck := GameConfig.get_player_deck(0)
	var levels := {}
	for id: String in deck:
		levels[id] = GameConfig.get_tazo_level(id)
	return {
		"name": GameConfig.display_name(),
		"avatar": GameConfig.avatar_id,
		"style": String(cfg.get("style_id", "trebol")),
		"c1": (cfg.get("primary_color", Color.RED) as Color).to_html(false),
		"c2": (cfg.get("secondary_color", Color.ORANGE) as Color).to_html(false),
		"deck": deck,
		"levels": levels,
		"mods": GameConfig.get_deck_mods(deck),
		"festejo": GameConfig.festejo,
		"festejos": GameConfig.owned_festejos,
		"envase": GameConfig.envase,
		"arena": GameConfig.get_arena_name(),
		"pts": GameConfig.arena_points,
		"uid": Api.uid,
	}


## Lo que llega por la red se revisa: nada de nombres larguísimos, skins o Tazos que no existen.
func clean_profile(p: Dictionary) -> Dictionary:
	var deck: Array = []
	var levels := {}
	var raw_deck: Variant = p.get("deck", [])
	var raw_lv: Variant = p.get("levels", {})
	var lvs: Dictionary = raw_lv if raw_lv is Dictionary else {}
	if raw_deck is Array:
		for id: Variant in raw_deck:
			if id is String and TazoDB.exists(id) and not deck.has(id) and deck.size() < 3:
				deck.append(id)
				levels[id] = clampi(int(lvs.get(id, 1)), 1, 15)
	if deck.size() < 3:
		deck = TazoDB.DEFAULT_DECK.duplicate()
	var style := String(p.get("style", "trebol"))
	if not GameConfig._is_valid_style(style):
		style = "trebol"
	var avatar := String(p.get("avatar", "gatito"))
	if not GameConfig.AVATARS.has(avatar):
		avatar = "gatito"
	return {
		"name": _clean_name(p.get("name", "")),
		"avatar": avatar,
		"style": style,
		"c1": _clean_color(p.get("c1", ""), Color.RED),
		"c2": _clean_color(p.get("c2", ""), Color.ORANGE),
		"deck": deck,
		"levels": levels,
		"mods": _clean_mods(p.get("mods", {}), deck),
		"festejo": _clean_festejo(p.get("festejo", "aleatorio")),
		"envase": GameConfig.envase_valid(String(p.get("envase", "refresco"))),
		"arena": String(p.get("arena", "")).left(24),
		"pts": maxi(0, int(p.get("pts", 0))),
		"uid": String(p.get("uid", "")).left(40),
	}


## Lo que suben los Tazos por nivel (descuento de Adrenalina, carga, empuje, imán, suerte),
## con topes para que nadie mande números inflados.
func _clean_mods(raw: Variant, deck: Array) -> Dictionary:
	var m: Dictionary = raw if raw is Dictionary else {}
	var cost := {}
	var rc: Variant = m.get("costo", {})
	if rc is Dictionary:
		for id: String in deck:
			if (rc as Dictionary).has(id):
				cost[id] = clampi(int((rc as Dictionary)[id]), 0, 40)
	var out := {"costo": cost}
	for k in ["carga", "empuje", "iman", "suerte"]:
		out[k] = clampi(int(m.get(k, 0)), 0, 150)
	return out


func _clean_festejo(f: Variant) -> String:
	var s := String(f)
	return s if s == "ninguno" or s in Festejos.KINDS else "aleatorio"


func _clean_name(n: Variant) -> String:
	var s := String(n).strip_edges().to_upper().left(12)
	return s if s != "" else "AMIGO"


func _clean_color(c: Variant, def: Color) -> String:
	var s := String(c)
	return s if s.is_valid_html_color() else def.to_html(false)


# ---------------------------------------------------------------- IP y código

func local_ip() -> String:
	var ips := _private_ips()
	# preferimos la red de casa (192.168), luego 10.x, luego 172.16-31
	for pre: String in ["192.168.", "10.", "172."]:
		for ip: String in ips:
			if ip.begins_with(pre):
				return ip
	return ""


func _private_ips() -> Array[String]:
	var out: Array[String] = []
	for ip: String in IP.get_local_addresses():
		if not ip.is_valid_ip_address() or ip.contains(":"):
			continue
		var p := ip.split(".")
		var a := int(p[0])
		var b := int(p[1])
		if (a == 192 and b == 168) or a == 10 or (a == 172 and b >= 16 and b <= 31):
			out.append(ip)
	return out


## 32 bits de la IP en 7 letras de 5 bits (las últimas 3 se juntan con un guion para leerlo fácil)
static func ip_to_code(ip: String) -> String:
	var p := ip.split(".")
	if p.size() != 4:
		return ""
	var n := (int(p[0]) << 24) | (int(p[1]) << 16) | (int(p[2]) << 8) | int(p[3])
	var s := ""
	for i in 7:
		s = CODE_ABC[n & 31] + s
		n >>= 5
	return s.left(4) + "-" + s.right(3)


static func code_to_ip(code: String) -> String:
	var c := code.to_upper().replace("-", "").replace(" ", "")
	if c.length() != 7:
		return ""
	var n := 0
	for ch in c:
		var v := CODE_ABC.find(ch)
		if v < 0:
			return ""
		n = (n << 5) | v
	if n >> 32 != 0:
		return ""
	return "%d.%d.%d.%d" % [(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255]


# ---------------------------------------------------------------- salir y volver a la mesa

## Invitado: se va al menú sin cortar; el amigo lo espera un rato y puede volver con ENTRAR.
func leave_for_now(friend_name: String) -> void:
	send({"t": "left"})
	flush()
	save_return(friend_name)


## Invitado: apunta cómo volver (por si el sistema cierra la app estando en segundo plano).
func save_return(friend_name: String) -> void:
	if role != Role.GUEST or (_host_ip == "" and room_code == ""):
		return
	var c := ConfigFile.new()
	c.set_value("v", "online", mode == Mode.ONLINE)
	c.set_value("v", "code", room_code)
	c.set_value("v", "ip", _host_ip)
	c.set_value("v", "tok", _tok)
	c.set_value("v", "name", friend_name)
	c.set_value("v", "at", Time.get_unix_time_from_system())
	c.save(RETURN_FILE)


func clear_return() -> void:
	if FileAccess.file_exists(RETURN_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RETURN_FILE))


func _return_data() -> Dictionary:
	var c := ConfigFile.new()
	if c.load(RETURN_FILE) != OK:
		return {}
	return {"ip": String(c.get_value("v", "ip", "")), "tok": int(c.get_value("v", "tok", 0)),
		"online": bool(c.get_value("v", "online", false)), "code": String(c.get_value("v", "code", "")),
		"name": String(c.get_value("v", "name", "TU AMIGO")), "at": float(c.get_value("v", "at", 0.0))}


## Segundos que le quedan para volver a la mesa (0 = no hay a dónde volver).
func return_left() -> float:
	var d := _return_data()
	if d.is_empty() or int(d["tok"]) == 0 or String(d["code"] if bool(d["online"]) else d["ip"]) == "":
		return 0.0
	return maxf(0.0, RETURN_FOR - (Time.get_unix_time_from_system() - float(d["at"])))


func return_name() -> String:
	return String(_return_data().get("name", "TU AMIGO"))


## ENTRAR. Devuelve true si la conexión sigue viva (salió con SALIR) y ya se puede abrir la mesa;
## si no (la app se cerró), reconecta con la misma ficha y avisa con link_changed(true).
func come_back() -> bool:
	var d := _return_data()
	clear_return()
	if role == Role.GUEST and match_on and link_up:
		resume = true
		return true
	stop()
	if d.is_empty():
		return false
	role = Role.GUEST
	mode = Mode.ONLINE if bool(d["online"]) else Mode.LAN
	me = my_profile()
	friend = {"name": String(d["name"])}
	_host_ip = String(d["ip"])
	room_code = String(d["code"])
	_tok = int(d["tok"])
	match_on = true
	resume = true
	_start_rejoin()
	return false


## NO: ya no regresa; se le avisa al amigo si todavía se puede.
func give_up_return() -> void:
	if role == Role.GUEST and match_on and link_up:
		send({"t": "bye"})
		flush()
	stop()


# ---------------------------------------------------------------- en línea (relay)

const ONLINE_PEER := 2            # en línea el invitado no tiene número de ENet: se usa este

const ONLINE_ERRORS := ["no_existe", "llena", "version", "ocupado", "espera"]


func is_online() -> bool:
	return mode == Mode.ONLINE


## Cuánto se atrasa a propósito lo que dibuja el invitado (para que se vea parejo aunque la red tiemble).
func render_delay() -> float:
	return 200.0 if mode == Mode.ONLINE else 110.0


## Sin oír al otro este tiempo, la partida avisa que algo pasa.
func stale_ms() -> float:
	return 2200.0 if mode == Mode.ONLINE else 1200.0


func _relay_url() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relay="):
			return a.substr(8)
	return RELAY_URL


## Crea una sala en el relay; el código llega después (lobby_changed).
func host_online() -> void:
	stop()
	mode = Mode.ONLINE
	role = Role.HOST
	me = my_profile()
	friend = {}
	_tok = (randi() & 0x3fffffff) | 1
	_join_t = 12.0
	_ws_connect({"op": "create", "v": PROTO, "tok": str(_tok)})


## Buscar rival: entra a la fila del relay (por ahora junta a cualquiera, sin ver nivel). Cuando junta a dos, al que esperó más le llega "room"
## (será host) y al otro "joined"; de ahí sigue igual que una sala con código y arranca sola.
func search_online() -> void:
	stop()
	mode = Mode.ONLINE
	searching = true
	me = my_profile()
	friend = {}
	_tok = (randi() & 0x3fffffff) | 1
	_ws_connect({"op": "queue", "v": PROTO, "tok": str(_tok), "pts": GameConfig.arena_points})


func cancel_search() -> void:
	if searching:
		_ws_text({"op": "unqueue"})
	stop()


func _search_failed(reason: String) -> void:
	stop()
	failed.emit(reason)


## Emparejados: el host deja ver la tarjeta del rival un momento y arranca la partida.
func _quick_start() -> void:
	await get_tree().create_timer(1.8).timeout
	if quick and is_host() and not friend.is_empty() and not match_on:
		request_start({})


## Entra a una sala en línea con su código de 5 letras.
func join_online(code: String) -> bool:
	var c := code.to_upper().replace("-", "").replace(" ", "")
	if c.length() != ONLINE_CODE_LEN:
		return false
	for ch in c:
		if CODE_ABC.find(ch) < 0:
			return false
	stop()
	mode = Mode.ONLINE
	role = Role.GUEST
	me = my_profile()
	friend = {}
	room_code = c
	_tok = (randi() & 0x3fffffff) | 1
	_join_t = 12.0
	_ws_connect({"op": "join", "code": c, "v": PROTO, "tok": str(_tok)})
	return true


func _ws_connect(first: Dictionary) -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 256 * 1024
	_ws.outbound_buffer_size = 256 * 1024
	_ws_open = false
	_ws_first = JSON.stringify(first)
	if _ws.connect_to_url(_relay_url()) != OK:
		_ws = null
		_ws_closed(false)


## leave = me voy de verdad (el relay le avisa al otro); si no, solo se cierra (puede volver).
func _ws_close(leave: bool) -> void:
	if _ws == null:
		return
	if leave and _ws_open:
		_ws.send_text(JSON.stringify({"op": "leave"}))
		_ws.poll()
	_ws.close()
	_ws.poll()
	_ws = null
	_ws_open = false


func _ws_text(d: Dictionary) -> void:
	if _ws and _ws_open:
		_ws.send_text(JSON.stringify(d))


func _ws_data(d: Dictionary) -> void:
	if _ws and _ws_open:
		_ws.send(var_to_bytes(d))


func _now_s() -> float:
	return Time.get_ticks_msec() / 1000.0


func _poll_ws(delta: float) -> void:
	if _ws == null:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_open:
			_ws_open = true
			_ws_rx = _now_s()
			_ws_ping_t = RELAY_PING
			_ws.send_text(_ws_first)
		while _ws and _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			_ws_rx = _now_s()
			if _ws.was_string_packet():
				var d: Variant = JSON.parse_string(pkt.get_string_from_utf8())
				if d is Dictionary:
					_relay_says(d)
			else:
				var v: Variant = bytes_to_var(pkt)   # sin objetos: solo datos
				if v is Dictionary:
					_relay_data(v)
		if _ws == null:
			return
		_ws_ping_t -= minf(delta, 0.25)
		if _ws_ping_t <= 0.0:
			_ws_ping_t = RELAY_PING
			_ws_text({"op": "ping"})
		# al volver de segundo plano se le da chance de contestar antes de darla por muerta
		if delta < 1.0 and _now_s() - _ws_rx > RELAY_DEAD:
			_ws_close(false)
			_ws_closed(true)
	elif st == WebSocketPeer.STATE_CLOSED:
		var was := _ws_open
		_ws = null
		_ws_open = false
		_ws_closed(was)


## La conexión con el relay se cerró (o no se pudo abrir).
func _ws_closed(_was_open: bool) -> void:
	if searching:
		_search_failed("no_conecta")
		return
	if role == Role.NONE:
		return
	if _rejoin_t > 0.0:
		_retry_t = minf(_retry_t, 1.0)   # ese intento no pegó: otro en un momento
	elif match_on:
		_start_rejoin()
	else:
		_fail("no_conecta")


## Mensajes de control del relay.
func _relay_says(d: Dictionary) -> void:
	match String(d.get("op", "")):
		"queued":
			search_changed.emit(int(d.get("n", 1)))
		"room":
			if searching:
				searching = false
				quick = true
				role = Role.HOST
			_join_t = -1.0
			room_code = String(d.get("code", ""))
			lobby_changed.emit()
		"joined":
			if searching:
				searching = false
				quick = true
				role = Role.GUEST
				room_code = String(d.get("code", ""))
				_join_t = 12.0
			_ws_data({"_k": "hello", "p": me, "v": PROTO, "tok": _tok})
		"rejoined":
			if role == Role.GUEST:
				# el host lo reconoce por la ficha y le contesta (o cuando vuelva, si él tampoco está)
				_ws_data({"_k": "hello", "p": me, "v": PROTO, "tok": _tok})
			else:
				_rejoin_t = -1.0
				if bool(d.get("other", false)):
					_set_link(true)
		"peer_in":
			if role == Role.GUEST:
				if _rejoin_t > 0.0:
					_ws_data({"_k": "hello", "p": me, "v": PROTO, "tok": _tok})
				else:
					_set_link(true)   # volvió el host
		"peer_out":
			if match_on:
				_set_link(false)
			else:
				_lobby_peer_gone()
		"peer_left":
			if match_on:
				_set_link(false)
				failed.emit("salio")
			else:
				_lobby_peer_gone()
		"closed":
			_rejoin_t = -1.0
			_fail("salio")
		"error":
			var e := String(d.get("e", ""))
			if searching:
				_search_failed(e if e in ONLINE_ERRORS else "no_conecta")
				return
			_rejoin_t = -1.0
			if match_on and e == "no_existe":
				e = "salio"   # la sala ya no existe: la partida se acabó
			_fail(e if e in ONLINE_ERRORS or e == "salio" else "no_conecta")


## En la sala (antes de empezar) se fue el otro.
func _lobby_peer_gone() -> void:
	if role == Role.HOST:
		if not friend.is_empty():
			friend = {}
			_ws_text({"op": "free"})   # que pueda entrar otro
			lobby_changed.emit()
			failed.emit("salio")
	else:
		_fail("salio")


## Mensajes del otro jugador que pasan por el relay.
func _relay_data(d: Dictionary) -> void:
	match String(d.get("_k", "")):
		"hello":
			var p: Variant = d.get("p", {})
			_got_hello(ONLINE_PEER, p if p is Dictionary else {}, int(d.get("v", 0)), int(d.get("tok", 0)))
		"welcome":
			if role == Role.GUEST:
				var p: Variant = d.get("p", {})
				_got_welcome(p if p is Dictionary else {})
		"rej":
			if role == Role.GUEST:
				_fail(String(d.get("r", "llena")))
		"go":
			if role == Role.GUEST:
				var st: Variant = d.get("s", {})
				start_requested.emit(st if st is Dictionary else {})
		"m":
			if role == Role.HOST and friend.is_empty():
				return
			var m: Variant = d.get("m", {})
			if m is Dictionary:
				net_message.emit(m)
