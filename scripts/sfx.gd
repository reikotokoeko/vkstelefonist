extends Node
## Звук: одноразовые эффекты, зацикленный фон, «голосовые» блипы персонажей.

const AUDIO := "res://assets/audio/"

var _cache := {}
var _pool: Array[AudioStreamPlayer] = []
var _loops := {}
var _pool3: Array[AudioStreamPlayer3D] = []
const AMBIENT := ["hum_vent", "buzz"]
const MUSIC := ["drone_title"]


func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_pool.append(p)
	for i in 6:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "Effects"
		p3.unit_size = 3.0
		p3.max_distance = 25.0
		add_child(p3)
		_pool3.append(p3)


func _stream(name: String) -> AudioStreamWAV:
	if not _cache.has(name):
		_cache[name] = load(AUDIO + name + ".wav")
	return _cache[name]


func play(name: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _stream(name)
	if s == null:
		return
	var chosen: AudioStreamPlayer = null
	for p in _pool:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _pool[0]
	chosen.stream = s
	chosen.bus = "Voices" if name.begins_with("voice_") else "Effects"
	chosen.volume_db = vol_db
	chosen.pitch_scale = pitch
	chosen.play()


## Звук в точке мира (шаги, двери): слушатель — текущая Camera3D.
func play_at(name: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _stream(name)
	if s == null:
		return
	var chosen: AudioStreamPlayer3D = null
	for p in _pool3:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _pool3[0]
	chosen.stream = s
	chosen.global_position = pos
	chosen.volume_db = vol_db
	chosen.pitch_scale = pitch
	chosen.play()


func voice(who: String) -> void:
	var name := "voice_" + who
	if not FileAccess.file_exists(AUDIO + name + ".wav") and not ResourceLoader.exists(AUDIO + name + ".wav"):
		name = "voice_caller"
	play(name, -6.0, randf_range(0.88, 1.18))


func loop(name: String, vol_db: float = -12.0) -> void:
	if _loops.has(name):
		_loops[name].volume_db = vol_db
		return
	var base := _stream(name)
	if base == null:
		return
	var s: AudioStreamWAV = base.duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.data.size() / 2)
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = vol_db
	p.bus = "Music" if MUSIC.has(name) else "Ambience"
	add_child(p)
	p.play()
	_loops[name] = p


func loop_volume(name: String, vol_db: float, time: float = 1.0) -> void:
	if not _loops.has(name):
		return
	var tw := create_tween()
	tw.tween_property(_loops[name], "volume_db", vol_db, time)


func stop_loop(name: String) -> void:
	if _loops.has(name):
		_loops[name].queue_free()
		_loops.erase(name)


func stop_all_loops() -> void:
	for k in _loops.keys():
		stop_loop(k)
