extends Node

const SFX_IDS: Array[String] = [
	"swing_whoosh",
	"chop_wood",
	"mine_stone",
	"mine_ore",
	"harvest_hide",
	"node_break",
	"hit_flesh",
	"hit_structure",
	"structure_destroy",
	"bow_release",
	"build_place",
	"smelt_bronze",
	"node_claim",
	"node_steal",
	"footstep",
	"ui_click",
]

var sfx_streams: Dictionary = {}
var sfx_volume: float = 0.85
var music_volume: float = 0.55

var _music_player: AudioStreamPlayer
var _current_music_key: String = ""


func _ready() -> void:
	_load_sfx()
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.volume_db = _to_db(music_volume)
	add_child(_music_player)


func _load_sfx() -> void:
	for sfx_id: String in SFX_IDS:
		var path: String = "res://assets/audio/sfx/%s.wav" % sfx_id
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream:
				sfx_streams[sfx_id] = stream


func _to_db(linear_val: float) -> float:
	var v := clampf(linear_val, 0.0, 1.0)
	if v <= 0.001:
		return -80.0
	return linear_to_db(v)


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	if _music_player:
		_music_player.volume_db = _to_db(music_volume)


func play_sfx_2d(sfx_id: String, volume_db: float = 0.0, pitch_jitter: float = 0.06) -> void:
	if not sfx_streams.has(sfx_id) or sfx_volume <= 0.001:
		return
	var player := AudioStreamPlayer.new()
	player.stream = sfx_streams[sfx_id]
	player.volume_db = volume_db + _to_db(sfx_volume)
	if pitch_jitter > 0.0:
		player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()


func play_sfx_3d(
	sfx_id: String,
	world_pos: Vector3,
	volume_db: float = 0.0,
	max_distance: float = 42.0,
	pitch_jitter: float = 0.08
) -> void:
	if not sfx_streams.has(sfx_id) or sfx_volume <= 0.001:
		return
	var host_parent: Node = get_tree().current_scene
	if host_parent == null:
		host_parent = self
	var player := AudioStreamPlayer3D.new()
	player.stream = sfx_streams[sfx_id]
	player.volume_db = volume_db + _to_db(sfx_volume)
	player.max_distance = max_distance
	player.unit_size = 6.0
	if pitch_jitter > 0.0:
		player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.finished.connect(player.queue_free)
	host_parent.add_child(player)
	player.global_position = world_pos
	player.play()


func play_music(track_key: String) -> void:
	if _music_player == null:
		return
	if track_key == _current_music_key and _music_player.playing:
		return

	var stream: AudioStream = null
	for ext: String in ["ogg", "mp3", "wav"]:
		var path: String = "res://assets/audio/music/%s.%s" % [track_key, ext]
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
			if stream:
				break

	if stream == null:
		_current_music_key = ""
		_music_player.stop()
		return

	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamMP3:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD

	_current_music_key = track_key
	_music_player.stream = stream
	_music_player.volume_db = _to_db(music_volume)
	_music_player.play()


func stop_music() -> void:
	_current_music_key = ""
	if _music_player:
		_music_player.stop()
