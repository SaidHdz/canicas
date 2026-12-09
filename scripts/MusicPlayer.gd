extends Node
## Música de fondo en loop: una para el menú y otra para las partidas.
## Va por su propio bus "Music" para poder bajarla o quitarla en Ajustes sin tocar los efectos.
## Créditos en el menú (Ajustes > Créditos).

const TRACKS := {
	"menu": preload("res://assets/audio/music/menu_december_festivity.ogg"),
	"match": preload("res://assets/audio/music/match_busy_day_market.ogg"),
}
const FADE := 0.6
const BASE_DB := -6.0        # la música un poco abajo de los efectos

var _p: AudioStreamPlayer
var _cur := ""
var _tw: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus()
	_p = AudioStreamPlayer.new()
	_p.bus = "Music"
	add_child(_p)
	for k in TRACKS:
		(TRACKS[k] as AudioStreamOggVorbis).loop = true
	apply_volume()


func _ensure_bus() -> int:
	var idx := AudioServer.get_bus_index("Music")
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
	return idx


## Volumen de Ajustes (0 = quitada).
func apply_volume() -> void:
	var idx := _ensure_bus()
	var v: float = GameConfig.music_volume
	AudioServer.set_bus_mute(idx, v <= 0.01)
	AudioServer.set_bus_volume_db(idx, BASE_DB + linear_to_db(maxf(v, 0.001)))


## "menu" o "match". Si ya está sonando esa, no la reinicia.
func play(which: String) -> void:
	if which == _cur or not TRACKS.has(which):
		return
	_cur = which
	if _tw and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	if _p.playing:
		_tw.tween_property(_p, "volume_db", -40.0, FADE * 0.5)
	_tw.tween_callback(func() -> void:
		_p.stream = TRACKS[which]
		_p.volume_db = -40.0
		_p.play())
	_tw.tween_property(_p, "volume_db", 0.0, FADE)
