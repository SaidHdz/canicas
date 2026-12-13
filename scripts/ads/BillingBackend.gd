extends Node
## Conexión con Google Play Billing (plugin addons/GodotGooglePlayBilling). Ads solo lo crea en
## Android, con los anuncios activos y el plugin de Billing encendido. Pide el precio de "Sin
## anuncios", restaura la compra si ya la hizo y confirma cada compra (si no se confirma en 3 días,
## Google la reembolsa).

signal price_ready(price: String)
signal owned(product: String, just_bought: bool)
signal purchased(product: String, token: String, just_bought: bool)   # todos los pagos (paquetes y ofertas)
signal product_price(product: String, price: String)

## Los que se gastan (ofertas de bolsas): se "consumen" para poder comprarlos otra vez.
var consumables: PackedStringArray = []
var products: PackedStringArray = []

const RETRY_TIME := 5.0

var _client: BillingClient
var _buying := false


func _ready() -> void:
	_client = BillingClient.new()
	_client.connected.connect(_on_connected)
	_client.disconnected.connect(_retry)
	_client.connect_error.connect(func(_code: int, _message: String) -> void: _retry())
	_client.query_product_details_response.connect(_on_product_details)
	_client.query_purchases_response.connect(_on_purchases.bind(false))
	_client.on_purchase_updated.connect(_on_purchases.bind(true))
	_client.start_connection()


## al volver al juego (p. ej. después de pagar en efectivo en una tienda) se revisa otra vez
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _client and _client.is_ready():
		_client.query_purchases(BillingClient.ProductType.INAPP)


func is_ready() -> bool:
	return _client != null and _client.is_ready()


func buy(product: String) -> void:
	if not is_ready():
		_client.start_connection()
		return
	_buying = true
	_client.purchase(product)


func _on_connected() -> void:
	var ids := PackedStringArray([AdIds.NO_ADS_PRODUCT])
	ids.append_array(products)
	_client.query_product_details(ids, BillingClient.ProductType.INAPP)
	_client.query_purchases(BillingClient.ProductType.INAPP)


func _retry() -> void:
	get_tree().create_timer(RETRY_TIME).timeout.connect(_client.start_connection)


func _on_product_details(result: Dictionary) -> void:
	if result.get("response_code", -1) != BillingClient.BillingResponseCode.OK:
		return
	for details: Dictionary in result.get("product_details", []):
		var offers = details.get("one_time_purchase_offer_details_list")
		if not (offers is Array) or offers.is_empty():
			continue
		var pid := String(details.get("product_id", ""))
		var fp := String(offers[0].get("formatted_price", ""))
		if pid == AdIds.NO_ADS_PRODUCT:
			price_ready.emit(fp)
		else:
			product_price.emit(pid, fp)


## Llega al preguntar lo comprado (updated = false) y cada vez que termina un pago (updated = true).
func _on_purchases(result: Dictionary, updated: bool) -> void:
	if result.get("response_code", -1) != BillingClient.BillingResponseCode.OK:
		_buying = false
		return
	for purchase: Dictionary in result.get("purchases", []):
		# los pagos pendientes (efectivo, transferencia) se entregan hasta que se confirman
		if purchase.get("purchase_state", 0) != BillingClient.PurchaseState.PURCHASED:
			continue
		var token := String(purchase.get("purchase_token", ""))
		var consume := false
		for product: String in purchase.get("product_ids", []):
			owned.emit(product, updated and _buying)
			purchased.emit(product, token, updated and _buying)
			if consumables.has(product):
				consume = true
		# primero se entrega (arriba) y luego se avisa a Play; si la app se cierra antes, Play lo
		# vuelve a mandar y GameConfig no lo da doble (guarda el token)
		if consume:
			_client.consume_purchase(token)
		elif not purchase.get("is_acknowledged", false):
			_client.acknowledge_purchase(token)
	if updated:
		_buying = false
