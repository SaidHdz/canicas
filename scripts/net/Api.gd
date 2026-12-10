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

var uid := ""
var _token := ""
# llamadas esperando a que termine el registro
var _waiting: Array[Callable] = []
var _registering := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		uid = String(cfg.get_value("sesion", "uid", ""))
		_token = String(cfg.get_value("sesion", "token", ""))


func has_session() -> bool:
	return uid != "" and _token != ""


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
	_post("registrar", {"nombre": GameConfig.display_name()}, func(d: Dictionary) -> void:
		_registering = false
		var ok := d.has("uid") and d.has("token")
		if ok:
			uid = String(d["uid"])
			_token = String(d["token"])
			var cfg := ConfigFile.new()
			cfg.set_value("sesion", "uid", uid)
			cfg.set_value("sesion", "token", _token)
			cfg.save(SAVE)
		var w := _waiting.duplicate()
		_waiting.clear()
		for c: Callable in w:
			c.call(ok))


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
