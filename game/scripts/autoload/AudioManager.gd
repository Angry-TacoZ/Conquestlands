extends Node

signal volumes_changed(sfx_vol: float, music_vol: float)

const SETTINGS_PATH: String = "user://audio_settings.cfg"

const SFX_IDS: Array[String] = [
	"swing_whoosh",
	"chop_wood",
	"mine_stone",
	"mine_ore",
	"harvest_hide",
	"node_break",
	"punch",
	"metal_clang",
	"bear_warning",
	"deer_call",
	"chubs_bark",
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
var _combat_player: AudioStreamPlayer
var _current_music_key: String = ""
var _combat_timer: float = 0.0
var _combat_blend: float = 0.0


func _ready() -> void:
	_load_settings()
	_load_sfx()
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	add_child(_music_player)

	_combat_player = AudioStreamPlayer.new()
	_combat_player.name = "CombatMusicPlayer"
	add_child(_combat_player)
	_apply_music_volumes()


func _process(delta: float) -> void:
	if _combat_timer > 0.0:
		_combat_timer = maxf(0.0, _combat_timer - delta)
		if _combat_blend < 1.0:
			_combat_blend = minf(1.0, _combat_blend + delta * 2.5)
			_apply_music_volumes()
	elif _combat_blend > 0.0:
		_combat_blend = maxf(0.0, _combat_blend - delta * 0.6)
		_apply_music_volumes()
		if _combat_blend <= 0.0 and _combat_player and _combat_player.playing:
			_combat_player.stop()


func _load_sfx() -> void:
	for sfx_id: String in SFX_IDS:
		var path: String = "res://assets/audio/sfx/%s.mp3" % sfx_id
		if not ResourceLoader.exists(path):
			path = "res://assets/audio/sfx/%s.wav" % sfx_id
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream:
				sfx_streams[sfx_id] = stream


func _to_db(linear_val: float) -> float:
	var v := clampf(linear_val, 0.0, 1.0)
	if v <= 0.001:
		return -80.0
	return linear_to_db(v)


func _apply_music_volumes() -> void:
	if _music_player:
		_music_player.volume_db = _to_db(music_volume * (1.0 - _combat_blend))
	if _combat_player:
		_combat_player.volume_db = _to_db(music_volume * _combat_blend)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.save(SETTINGS_PATH)


func set_sfx_volume(v: float, save: bool = true) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	if save:
		_save_settings()
	volumes_changed.emit(sfx_volume, music_volume)


func set_music_volume(v: float, save: bool = true) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_music_volumes()
	if save:
		_save_settings()
	volumes_changed.emit(sfx_volume, music_volume)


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


func _load_music_stream(track_key: String) -> AudioStream:
	var stream: AudioStream = null
	for ext: String in ["ogg", "mp3", "wav"]:
		var path: String = "res://assets/audio/music/%s.%s" % [track_key, ext]
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
			if stream:
				break
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamMP3:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return stream


func play_music(track_key: String) -> void:
	if _music_player == null:
		return
	if track_key == "menu_theme" or track_key == "victory_theme":
		clear_combat_music()
	if track_key == _current_music_key and _music_player.playing:
		return

	var stream := _load_music_stream(track_key)
	if stream == null:
		_current_music_key = ""
		_music_player.stop()
		return

	_current_music_key = track_key
	_music_player.stream = stream
	_apply_music_volumes()
	_music_player.play()


func trigger_combat_music(duration_sec: float = 12.0) -> void:
	_combat_timer = maxf(_combat_timer, duration_sec)
	if _combat_player == null:
		return
	if _combat_player.stream == null:
		var stream := _load_music_stream("combat_theme")
		if stream == null:
			return
		_combat_player.stream = stream
	if not _combat_player.playing:
		_combat_player.play()
	_apply_music_volumes()


func clear_combat_music() -> void:
	_combat_timer = 0.0
	_combat_blend = 0.0
	if _combat_player and _combat_player.playing:
		_combat_player.stop()
	_apply_music_volumes()


func is_in_combat_music() -> bool:
	return _combat_timer > 0.0


func stop_music() -> void:
	clear_combat_music()
	_current_music_key = ""
	if _music_player:
		_music_player.stop()
