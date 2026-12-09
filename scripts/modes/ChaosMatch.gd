extends BilliardMatch
class_name ChaosMatch
## Caos: billar 1v1 con todo encendido. Mesas raras, hielo/aceite/bandas en cada mesa,
## hoyos que se tapan, 2-3 canicas especiales por ronda y la adrenalina sube mucho más rápido.

const CHAOS_SHAPES := ["islas", "pinball", "dona", "reloj", "cruz", "cacahuate", "hexagono", "octagono"]


func _pick_shape() -> String:
	if force_shape != "":
		return force_shape
	return String(CHAOS_SHAPES.pick_random())


func _chaos() -> bool:
	return true
