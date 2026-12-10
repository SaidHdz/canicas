extends Node
## Todo lo que habla con el plugin de AdMob (addons/admob). Ads solo carga este script en Android y
## con los anuncios activos: en PC y en el editor las clases del plugin no se usan.
## Pide el consentimiento (UMP, lo exige Google en Europa), inicia el SDK y deja cargados un
## recompensado y un intersticial.

signal rewarded_closed(placement: String, earned: bool)
signal rewarded_failed(placement: String)

# si falla la carga se reintenta con espera creciente para no golpear la red
const RETRY_BASE := 4.0
const RETRY_MAX := 64.0

var _ready_to_load := false
var _rewarded_ad: RewardedAd
var _rewarded_retry := RETRY_BASE
var _interstitial_ad: InterstitialAd
var _interstitial_retry := RETRY_BASE
# se guardan para que no se liberen mientras esperan la respuesta
var _rewarded_loader: RewardedAdLoader
var _interstitial_loader: InterstitialAdLoader


func _ready() -> void:
	_request_consent()


func has_rewarded() -> bool:
	return _rewarded_ad != null


func show_rewarded(placement: String) -> void:
	if _rewarded_ad == null:
		rewarded_failed.emit(placement)
		_load_rewarded()
		return
	var ad: RewardedAd = _rewarded_ad
	_rewarded_ad = null
	var earned := [false]
	var callbacks := FullScreenContentCallback.new()
	callbacks.on_ad_dismissed_full_screen_content = func() -> void:
		ad.destroy()
		rewarded_closed.emit(placement, earned[0])
		_load_rewarded()
	callbacks.on_ad_failed_to_show_full_screen_content = func(_error: AdError) -> void:
		ad.destroy()
		rewarded_failed.emit(placement)
		_load_rewarded()
	ad.full_screen_content_callback = callbacks
	var listener := OnUserEarnedRewardListener.new()
	listener.on_user_earned_reward = func(_item: RewardedItem) -> void:
		earned[0] = true
	ad.show(listener)


func has_interstitial() -> bool:
	return _interstitial_ad != null


## `then` se llama al cerrarse o si no se pudo mostrar: el juego sigue igual en ambos casos.
func show_interstitial(then: Callable) -> void:
	var ad: InterstitialAd = _interstitial_ad
	_interstitial_ad = null
	if ad == null:
		then.call()
		return
	var callbacks := FullScreenContentCallback.new()
	callbacks.on_ad_dismissed_full_screen_content = func() -> void:
		ad.destroy()
		then.call()
		_load_interstitial()
	callbacks.on_ad_failed_to_show_full_screen_content = func(_error: AdError) -> void:
		ad.destroy()
		then.call()
		_load_interstitial()
	ad.full_screen_content_callback = callbacks
	ad.show()


func show_privacy_options() -> void:
	UserMessagingPlatform.show_privacy_options_form()


func _request_consent() -> void:
	var params := ConsentRequestParameters.new()
	UserMessagingPlatform.consent_information.update(params, _on_consent_info_updated, func(_error: FormError) -> void:
		_start_sdk())


func _on_consent_info_updated() -> void:
	if not UserMessagingPlatform.consent_information.get_is_consent_form_available():
		_start_sdk()
		return
	UserMessagingPlatform.load_consent_form(
		func(form: ConsentForm) -> void:
			# solo se muestra si hace falta (p. ej. en Europa); si ya respondió, sigue solo
			if UserMessagingPlatform.consent_information.get_consent_status() == ConsentInformation.ConsentStatus.REQUIRED:
				form.show(func(_error: FormError) -> void: _start_sdk())
			else:
				_start_sdk(),
		func(_error: FormError) -> void: _start_sdk()
	)


func _start_sdk() -> void:
	if _ready_to_load:
		return
	_ready_to_load = true
	var listener := OnInitializationCompleteListener.new()
	listener.on_initialization_complete = func(_status: InitializationStatus) -> void:
		_load_rewarded()
		_load_interstitial()
	MobileAds.initialize(listener)


func _load_rewarded() -> void:
	if not _ready_to_load or _rewarded_ad != null:
		return
	var callback := RewardedAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: RewardedAd) -> void:
		_rewarded_ad = ad
		_rewarded_retry = RETRY_BASE
	callback.on_ad_failed_to_load = func(_error: LoadAdError) -> void:
		get_tree().create_timer(_rewarded_retry).timeout.connect(_load_rewarded)
		_rewarded_retry = minf(_rewarded_retry * 2.0, RETRY_MAX)
	_rewarded_loader = RewardedAdLoader.new()
	_rewarded_loader.load(AdIds.rewarded(), AdRequest.new(), callback)


func _load_interstitial() -> void:
	# quien compró Sin anuncios nunca lo ve, así que ni se descarga
	if not _ready_to_load or _interstitial_ad != null or GameConfig.no_ads:
		return
	var callback := InterstitialAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: InterstitialAd) -> void:
		_interstitial_ad = ad
		_interstitial_retry = RETRY_BASE
	callback.on_ad_failed_to_load = func(_error: LoadAdError) -> void:
		get_tree().create_timer(_interstitial_retry).timeout.connect(_load_interstitial)
		_interstitial_retry = minf(_interstitial_retry * 2.0, RETRY_MAX)
	_interstitial_loader = InterstitialAdLoader.new()
	_interstitial_loader.load(AdIds.interstitial(), AdRequest.new(), callback)
