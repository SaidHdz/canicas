extends Node
## Reglas de anuncios (autoload "Ads"). Lo que habla con AdMob está en AdmobBackend.gd y lo de la
## compra en BillingBackend.gd; los IDs y cómo activarlos, en AdIds.gd.
##
## - Intersticial (el que sale solo): cada 4 o 5 partidas terminadas, y SOLO al volver al menú o al
##   tocar OTRA PARTIDA contra la IA. Nunca a media partida, nunca antes de una revancha en línea (el
##   amigo se quedaría esperando), las primeras 3 partidas del día van limpias y en la primera semana
##   de un jugador nuevo, como mucho uno cada vez que abre el juego.
## - Recompensados (los elige el jugador): x2 canicas al terminar, -30 min a la bolsa, monedas en la
##   tienda. Ver uno por gusto "mueve" el intersticial: la cuenta vuelve a cero y lo siguiente va limpio.
## - Sin anuncios (compra): quita el intersticial y los recompensados dan el premio sin ver nada.
## - Después de 3 intersticiales en el día, una vez ese día se ofrece Sin anuncios en el resultado.
##
## Con AdIds.ACTIVOS = false (o fuera de Android) no hay nada de esto: los botones de "ver anuncio"
## no salen. Para probar el flujo en PC: `-- --anuncios` (simula los anuncios con una pantalla de prueba).

signal no_ads_changed
signal price_changed(price: String)
signal product_granted(product: String)   # se entregó un paquete u oferta pagada

const EVERY_MIN := 4            # partidas entre un intersticial y otro (al azar entre MIN y MAX)
const EVERY_MAX := 5
const FREE_GAMES_PER_DAY := 3   # las primeras del día van limpias
const NEW_PLAYER_DAYS := 7      # primera semana: como mucho uno por vez que abre el juego
const NUDGE_AFTER := 3          # desde cuántos intersticiales en el día se ofrece Sin anuncios

const BAG_AD_SECS := 1800       # cada anuncio le quita 30 min a la bolsa
const BAG_ADS_PER_BAG := 3
const COIN_ADS_PER_DAY := 2     # monedas = moneda premium: poquitas
const COINS_PER_AD := 1

var price := ""                 # precio de Sin anuncios que da Play (vacío hasta que conteste)
var product_prices := {}        # precios de Play de paquetes y ofertas (id -> "$29.00")

var _backend: Node = null
var _billing: Node = null
var _fake := false              # pruebas en PC: anuncios de mentira
var _games_since := 0
var _next_at := EVERY_MIN
var _shown_session := 0
var _skip_next := false
var _pending := {}              # placement -> [on_reward, on_fail]
var _busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_next_at = randi_range(EVERY_MIN, EVERY_MAX)
	_fake = "--anuncios" in OS.get_cmdline_user_args()
	if not AdIds.ACTIVOS or OS.get_name() != "Android":
		return
	if Engine.has_singleton("PoingGodotAdMob"):
		_backend = (load("res://scripts/ads/AdmobBackend.gd") as GDScript).new()
		add_child(_backend)
		_backend.rewarded_closed.connect(_on_rewarded_closed)
		_backend.rewarded_failed.connect(_on_rewarded_failed)
	if Engine.has_singleton("GodotGooglePlayBilling"):
		_billing = (load("res://scripts/ads/BillingBackend.gd") as GDScript).new()
		for pid in GameConfig.PRODUCTS:
			_billing.products.append(String(pid))
			if bool(GameConfig.PRODUCTS[pid].get("consumable", false)):
				_billing.consumables.append(String(pid))
		add_child(_billing)
		_billing.product_price.connect(func(pid: String, p: String) -> void:
			product_prices[pid] = p
			price_changed.emit(price))
		_billing.purchased.connect(_on_purchased)
		_billing.price_ready.connect(func(p: String) -> void:
			price = p
			price_changed.emit(p))
		_billing.owned.connect(_on_owned)


# ------------------------------------------------------------------ lo que pregunta la UI

## ¿Se pueden ofrecer botones de "ver anuncio"? (si compró Sin anuncios, sí: se dan gratis)
func rewarded_on() -> bool:
	return _backend != null or _fake or (GameConfig.no_ads and AdIds.ACTIVOS)


## ¿Se puede comprar Sin anuncios aquí? (Play contestó, o en pruebas)
func can_buy_no_ads() -> bool:
	return not GameConfig.no_ads and ((_billing != null and _billing.is_ready()) or _fake)


func price_text() -> String:
	return price if price != "" else ("$29.00" if _fake else "")


func privacy_on() -> bool:
	return _backend != null


func show_privacy_options() -> void:
	if _backend:
		_backend.show_privacy_options()


# ------------------------------------------------------------------ recompensados

## Muestra un recompensado; `on_reward` se llama al cerrarlo si lo vio completo (o al instante si
## compró Sin anuncios). `on_fail` si no había anuncio listo (sin internet o sin inventario).
func show_rewarded(placement: String, on_reward: Callable, on_fail := Callable()) -> void:
	if _busy:
		return
	if GameConfig.no_ads and AdIds.ACTIVOS:
		on_reward.call_deferred()
		return
	_pending[placement] = [on_reward, on_fail]
	if _backend:
		_busy = true
		_backend.show_rewarded(placement)
	elif _fake:
		_busy = true
		_fake_ad("ANUNCIO CON PREMIO (PRUEBA)", func() -> void: _on_rewarded_closed(placement, true))
	else:
		_on_rewarded_failed(placement)


func _on_rewarded_closed(placement: String, earned: bool) -> void:
	_busy = false
	var cbs: Array = _pending.get(placement, [])
	_pending.erase(placement)
	if not earned:
		return
	# lo vio por gusto: el intersticial se mueve (la cuenta empieza de nuevo y lo siguiente va limpio)
	_games_since = 0
	_skip_next = true
	# el premio se da al cerrar, para que el juego no avance detrás del anuncio
	if not cbs.is_empty() and (cbs[0] as Callable).is_valid():
		(cbs[0] as Callable).call()


func _on_rewarded_failed(placement: String) -> void:
	_busy = false
	var cbs: Array = _pending.get(placement, [])
	_pending.erase(placement)
	if cbs.size() > 1 and (cbs[1] as Callable).is_valid():
		(cbs[1] as Callable).call()


# ------------------------------------------------------------------ intersticial

## Llamar cuando termina una partida (VS IA o en línea).
func match_ended() -> void:
	var st := _day_state()
	st["games"] = int(st["games"]) + 1
	GameConfig.save_economy()
	_games_since += 1


## OTRA PARTIDA o volver al menú pasan por aquí: si toca anuncio, `then` se llama al cerrarlo; si
## no, al instante.
func before_leave(then: Callable) -> void:
	if not _wants_interstitial():
		then.call()
		return
	_games_since = 0
	_next_at = randi_range(EVERY_MIN, EVERY_MAX)
	_shown_session += 1
	var st := _day_state()
	st["shown"] = int(st["shown"]) + 1
	GameConfig.save_economy()
	if _backend:
		_backend.show_interstitial(then)
	else:
		_fake_ad("ANUNCIO (PRUEBA)", then)


func _wants_interstitial() -> bool:
	if GameConfig.no_ads:
		return false
	if _backend == null and not _fake:
		return false
	if _backend != null and not _backend.has_interstitial():
		return false
	if _skip_next:
		_skip_next = false
		return false
	var st := _day_state()
	if _games_since < _next_at or int(st["games"]) <= FREE_GAMES_PER_DAY:
		return false
	var new_player := _today() - int(GameConfig.ads.get("first_day", _today())) < NEW_PLAYER_DAYS
	return not (new_player and _shown_session >= 1)


## Una vez al día, a quien ya vio varios intersticiales hoy, se le ofrece Sin anuncios.
func should_nudge() -> bool:
	if not can_buy_no_ads():
		return false
	var st := _day_state()
	return int(st["shown"]) >= NUDGE_AFTER and int(GameConfig.ads.get("nudge_day", -1)) != _today()


func mark_nudged() -> void:
	GameConfig.ads["nudge_day"] = _today()
	GameConfig.save_economy()


# ------------------------------------------------------------------ monedas por anuncio (tienda)

func coin_ads_left() -> int:
	return maxi(0, COIN_ADS_PER_DAY - int(_day_state()["coins"]))


func watch_for_coins(on_done: Callable, on_fail := Callable()) -> void:
	if coin_ads_left() <= 0:
		return
	show_rewarded("monedas", func() -> void:
		var st := _day_state()
		st["coins"] = int(st["coins"]) + 1
		GameConfig.add_monedas(COINS_PER_AD)   # también guarda
		on_done.call(), on_fail)


# ------------------------------------------------------------------ Sin anuncios

func buy_no_ads() -> void:
	if GameConfig.no_ads:
		return
	if _billing:
		_billing.buy(AdIds.NO_ADS_PRODUCT)
	elif _fake:
		_on_owned(AdIds.NO_ADS_PRODUCT, true)


# ------------------------------------------------------------------ paquetes y ofertas (dinero real)

## ¿Se pueden comprar ya? (Play conectado, o anuncios de prueba en PC)
func can_buy_products() -> bool:
	return _billing != null or _fake


func product_price(id: String) -> String:
	if product_prices.has(id):
		return String(product_prices[id])
	return String((GameConfig.PRODUCTS.get(id, {}) as Dictionary).get("price", ""))


func buy_product(id: String) -> void:
	if not GameConfig.PRODUCTS.has(id) or GameConfig.owns_product(id):
		return
	if _billing:
		_billing.buy(id)
	elif _fake:
		_on_purchased(id, "", true)


func _on_purchased(product: String, token: String, _just_bought: bool) -> void:
	if GameConfig.grant_product(product, token):
		product_granted.emit(product)


func _on_owned(product: String, _just_bought: bool) -> void:
	if product != AdIds.NO_ADS_PRODUCT or GameConfig.no_ads:
		return
	GameConfig.no_ads = true
	GameConfig.save_economy()
	no_ads_changed.emit()


# ------------------------------------------------------------------ cuenta del día

static func _today() -> int:
	return int(Time.get_unix_time_from_system() / 86400.0)


## Contadores de hoy (al cambiar de día empiezan de cero). Viven en GameConfig.ads y se guardan.
func _day_state() -> Dictionary:
	var a: Dictionary = GameConfig.ads
	if not a.has("first_day"):
		a["first_day"] = _today()
	if int(a.get("day", -1)) != _today():
		a["day"] = _today()
		a["games"] = 0
		a["shown"] = 0
		a["coins"] = 0
	return a


# ------------------------------------------------------------------ anuncio de mentira (pruebas en PC)

func _fake_ad(text: String, then: Callable) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 120
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.08, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(bg)
	var l := UiKit.label(text, 40, Color.WHITE, 8)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bg.add_child(l)
	await get_tree().create_timer(1.2, true, false, true).timeout
	layer.queue_free()
	then.call()
