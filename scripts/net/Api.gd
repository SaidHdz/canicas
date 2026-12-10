extends Node
## Servidor de Canicas (canicas.ravynstudio.mx: Postgres + PostgREST, ver server/).
## Cada teléfono se registra solo la primera vez y recibe un uid y un token, que se guardan en
## user://red.cfg. Ese uid es el que después usarán el nombre único, los amigos y el multijugador.
## Todo es asíncrono: cada llamada recibe un Callable que se llama con el Dictionary de respuesta,
## o con {"error": "sin_conexion"} si no se pudo hablar con el servidor.

const API := "https://canicas.ravynstudio.mx"
const TIMEOUT := 10.0
const SAVE := "user://red.cfg"

# Megáfono: un voto por semana; lo que se gana al votar
const VOTE_CANICAS := 50
const VOTE_MONEDAS := 1
const CATEGORIES := ["festejo", "sonido", "skin", "evento"]

signal name_status_changed(status: String)
signal gifts_arrived(gifts: Array)

var uid := ""
var _token := ""
# Nombre único: el que el servidor ya confirmó para este teléfono y cómo va el último intento
# ("ok", "ocupado", "invalido", "sin_conexion" o "" si no hay nombre)
var _synced_name := ""
var name_status := ""
var _syncing_name := false
var _gifts_t := -1000.0
var _checking_gifts := false
# llamadas esperando a que termine el registro
var _waiting: Array[Callable] = []
var _registering := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		uid = String(cfg.get_value("sesion", "uid", ""))
		_token = String(cfg.get_value("sesion", "token", ""))
		_synced_name = String(cfg.get_value("sesion", "nombre", ""))


func has_session() -> bool:
	return uid != "" and _token != ""


# --- Nombre único (así te encuentran para mandarte regalos)

## Registra en el servidor el nombre que tienes en el juego si todavía no está confirmado.
func sync_name(cb := Callable()) -> void:
	var n := GameConfig.user_name.strip_edges()
	if n == "":
		_set_name_status("", cb)
		return
	if n == _synced_name and has_session():
		_set_name_status("ok", cb)
		return
	if _syncing_name:
		return
	_syncing_name = true
	_authed("nombre", {"nombre": n}, func(d: Dictionary) -> void:
		_syncing_name = false
		if bool(d.get("ok", false)):
			_synced_name = String(d.get("nombre", n))
			_save_session()
			# si mientras tanto lo cambió, toca otra vuelta
			if GameConfig.user_name.strip_edges() != _synced_name:
				sync_name(cb)
				return
			_set_name_status("ok", cb)
		else:
			_set_name_status(String(d.get("error", "sin_conexion")), cb))


func _set_name_status(st: String, cb: Callable) -> void:
	name_status = st
	name_status_changed.emit(st)
	if cb.is_valid():
		cb.call(st)


# --- Regalos (los manda el admin desde el panel; llegan al abrir el juego)

func check_gifts() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _checking_gifts or now - _gifts_t < 20.0:
		return
	_gifts_t = now
	_checking_gifts = true
	_authed("regalos", {}, func(d: Dictionary) -> void:
		_checking_gifts = false
		var list: Array = d.get("regalos", []) if d.get("regalos") is Array else []
		if list.is_empty():
			return
		var fresh := GameConfig.claim_gifts(list)   # suma y guarda; ignora los que ya cobró
		var ids: Array = []
		for g in list:
			ids.append(int(g.get("id", 0)))
		_authed("regalos_ok", {"ids": ids}, func(_r: Dictionary) -> void: pass)
		if not fresh.is_empty():
			gifts_arrived.emit(fresh))


# --- Megáfono

func megafono(cb: Callable) -> void:
	_authed("megafono", {}, cb)


func megafono_send(category: String, text: String, credit: String, cb: Callable) -> void:
	_authed("megafono_enviar", {"categoria": category, "texto": text, "credito": credit}, cb)


func megafono_vote(idea_id: int, cb: Callable) -> void:
	_authed("megafono_votar", {"idea": idea_id}, func(d: Dictionary) -> void:
		if d.get("ok", false):
			GameConfig.add_won_marbles(VOTE_CANICAS)
			GameConfig.add_monedas(VOTE_MONEDAS)
		cb.call(d))


# --- sesión

## Llama `fn` con uid y token; si no hay sesión, se registra primero. Si el servidor no reconoce la
## sesión (p. ej. se reinició la base), se registra otra vez y reintenta una sola vez.
func _authed(fn: String, body: Dictionary, cb: Callable, retried := false) -> void:
	_with_session(func(ok: bool) -> void:
		if not ok:
			cb.call({"error": "sin_conexion"})
			return
		var b := body.duplicate()
		b["uid"] = uid
		b["token"] = _token
		_post(fn, b, func(d: Dictionary) -> void:
			if String(d.get("error", "")) == "sesion" and not retried:
				uid = ""
				_token = ""
				_authed(fn, body, cb, true)
				return
			cb.call(d)))


func _with_session(cb: Callable) -> void:
	if has_session():
		cb.call(true)
		return
	_waiting.append(cb)
	if _registering:
		return
	_registering = true
	_post("registrar", {}, func(d: Dictionary) -> void:
		_registering = false
		var ok := d.has("uid") and d.has("token")
		if ok:
			uid = String(d["uid"])
			_token = String(d["token"])
			_synced_name = ""   # cuenta nueva: el nombre se vuelve a pedir
			_save_session()
		var w := _waiting.duplicate()
		_waiting.clear()
		for c: Callable in w:
			c.call(ok))


func _save_session() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sesion", "uid", uid)
	cfg.set_value("sesion", "token", _token)
	cfg.set_value("sesion", "nombre", _synced_name)
	cfg.save(SAVE)


func _post(fn: String, body: Dictionary, cb: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, raw: PackedByteArray) -> void:
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
			cb.call({"error": "sin_conexion"})
			return
		var data: Variant = JSON.parse_string(raw.get_string_from_utf8())
		cb.call(data if data is Dictionary else {"error": "sin_conexion"}))
	var err := req.request(API + "/rpc/" + fn, PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		req.queue_free()
		cb.call({"error": "sin_conexion"})
