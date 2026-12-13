class_name AdIds
## IDs de anuncios y compras. TODO lo que hay que pegar para activar los anuncios está aquí.
##
## CÓMO ACTIVARLOS (cuando la app ya esté en AdMob y en Play Console):
##   1. Aquí abajo: pega el App ID y las dos unidades (recompensado e intersticial) y pon ACTIVOS = true.
##   2. project.godot, sección [admob]: general/android/app_id = el mismo App ID y
##      general/android/enabled = true (mientras esté en false el SDK de AdMob ni se mete al exportar).
##   3. Proyecto > Configuración > Plugins: activa "AdMob" y "GodotGooglePlayBilling" (están apagados
##      para que el APK normal, que no usa Gradle, exporte sin errores).
##   4. Play Console > Monetizar > Productos > Productos únicos: crea "sin_anuncios" (NO_ADS_PRODUCT) y
##      los de GameConfig.PRODUCTS con el mismo ID y precio: "paquete_omakase" ($29), "bolsas_5" ($29) y
##      "bolsas_12" ($69). Los de bolsas se compran muchas veces (el juego los "consume" al entregarlos).
##   5. Exporta con el preset "Google Play" (usa Gradle y lleva la etiqueta "produccion", que es la
##      que usa las unidades reales). El APK "Android" no lleva los plugins: ahí no salen anuncios.
## Mientras ACTIVOS = false el juego se comporta como si no hubiera anuncios: ni botones de "ver
## anuncio" ni anuncios que salen solos.

const ACTIVOS := false

const APP_ID := ""                 # ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY
const REWARDED_REAL := ""          # ca-app-pub-XXXXXXXXXXXXXXXX/ZZZZZZZZZZ
const INTERSTITIAL_REAL := ""      # ca-app-pub-XXXXXXXXXXXXXXXX/WWWWWWWWWW

# Compra única de Play Console que quita los anuncios
const NO_ADS_PRODUCT := "sin_anuncios"

# Unidades de prueba oficiales de Google: se usan en todo lo que no sea el AAB de producción, para
# que los toques de quien prueba no cuenten como clics inválidos.
const REWARDED_TEST := "ca-app-pub-3940256099942544/5224354917"
const INTERSTITIAL_TEST := "ca-app-pub-3940256099942544/1033173712"


static func real() -> bool:
	return OS.has_feature("produccion") and REWARDED_REAL != "" and INTERSTITIAL_REAL != ""


static func rewarded() -> String:
	return REWARDED_REAL if real() else REWARDED_TEST


static func interstitial() -> String:
	return INTERSTITIAL_REAL if real() else INTERSTITIAL_TEST
