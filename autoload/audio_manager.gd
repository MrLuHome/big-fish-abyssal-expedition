extends Node
## Audio buses, pooled one-shots, layered hit sounds and looping music/ambience.
## Audio is intentionally not affected by HitStop's Engine.time_scale.

const SFX_VOICES := 24
const UI_VOICES := 6
const SFX_DIR := "res://audio/sfx/"
const BGM_DIR := "res://audio/bgm/"
const AMBIENCE_DIR := "res://audio/ambience/"

var _sfx_players: Array[AudioStreamPlayer] = []
var _ui_players: Array[AudioStreamPlayer] = []
var _sfx_cursor := 0
var _ui_cursor := 0
var _bgm_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _cache: Dictionary = {}
var _missing_logged: Dictionary = {}
var _current_bgm := ""
var _bgm_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("BGM")
	_ensure_bus("SFX")
	_ensure_bus("UI")
	_ensure_bus("Ambience")
	for i in SFX_VOICES:
		var p := AudioStreamPlayer.new()
		p.name = "SfxVoice%02d" % i
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_sfx_players.append(p)
	for i in UI_VOICES:
		var p := AudioStreamPlayer.new()
		p.name = "UiVoice%02d" % i
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_ui_players.append(p)
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BgmPlayer"
	_bgm_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_player.bus = &"BGM"
	_bgm_player.volume_db = -2.0
	add_child(_bgm_player)
	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbiencePlayer"
	_ambience_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_ambience_player.bus = &"Ambience"
	_ambience_player.volume_db = -4.0
	add_child(_ambience_player)
	SaveManager.settings_changed.connect(_on_setting_changed)
	refresh_volumes()


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")


func refresh_volumes() -> void:
	_set_bus_volume("Master", float(SaveManager.get_setting("master_volume")))
	_set_bus_volume("BGM", float(SaveManager.get_setting("bgm_volume")))
	_set_bus_volume("SFX", float(SaveManager.get_setting("sfx_volume")))
	_set_bus_volume("UI", float(SaveManager.get_setting("ui_volume")))
	_set_bus_volume("Ambience", float(SaveManager.get_setting("ambience_volume")))


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	linear = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(index, linear <= 0.001)
	if linear > 0.001:
		AudioServer.set_bus_volume_db(index, linear_to_db(linear))


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key.ends_with("_volume"):
		refresh_volumes()


func _load_stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	if not ResourceLoader.exists(path):
		if not _missing_logged.has(path):
			_missing_logged[path] = true
			push_warning("音频资源缺失：%s" % path)
		_cache[path] = null
		return null
	var stream: AudioStream = load(path)
	_cache[path] = stream
	return stream


func _looping_stream(path: String) -> AudioStream:
	var stream := _load_stream(path)
	if stream == null:
		return null
	if stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream.duplicate()
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var rate: int = wav.mix_rate if wav.mix_rate > 0 else 44100
		wav.loop_end = int(wav.get_length() * rate)
		return wav
	if stream is AudioStreamOggVorbis:
		var ogg: AudioStreamOggVorbis = stream.duplicate()
		ogg.loop = true
		return ogg
	return stream


func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0,
		pitch_variation: float = 0.0, bus: String = "SFX") -> void:
	if sfx_name == "":
		return
	var stream := _load_stream(SFX_DIR + sfx_name + ".wav")
	if stream == null:
		return
	var player: AudioStreamPlayer
	if bus == "UI":
		player = _ui_players[_ui_cursor % _ui_players.size()]
		_ui_cursor += 1
	else:
		player = _find_free_sfx_player()
	player.bus = StringName(bus)
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = clampf(pitch + randf_range(-pitch_variation, pitch_variation), 0.45, 2.0)
	player.play()


func _find_free_sfx_player() -> AudioStreamPlayer:
	for i in _sfx_players.size():
		var idx := (_sfx_cursor + i) % _sfx_players.size()
		if not _sfx_players[idx].playing:
			_sfx_cursor = (idx + 1) % _sfx_players.size()
			return _sfx_players[idx]
	var fallback := _sfx_players[_sfx_cursor % _sfx_players.size()]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	return fallback


func play_ui(ui_name: String = "ui_click", volume_db: float = -5.0) -> void:
	play_sfx(ui_name, volume_db, 1.0, 0.0, "UI")


func play_swing(sfx_name: String) -> void:
	if sfx_name == "":
		return
	play_sfx(sfx_name, -3.0, 1.0, 0.06)


func play_hit(level: int, is_kill: bool, is_critical: bool, explicit_impact: StringName = &"") -> void:
	var impact_name := String(explicit_impact)
	var low_name := "low_end_light"
	var include_debris := false
	match level:
		GameConstants.HitLevel.LIGHT:
			if impact_name == "":
				impact_name = "hit_light_%d" % (randi_range(1, 2))
			low_name = "low_end_light"
		GameConstants.HitLevel.HEAVY:
			if impact_name == "":
				impact_name = "hit_heavy_%d" % (randi_range(1, 2))
			low_name = "low_end_heavy"
			include_debris = true
		GameConstants.HitLevel.BREAK:
			if impact_name == "":
				impact_name = "hit_break"
			low_name = "low_end_break"
			include_debris = true
		GameConstants.HitLevel.KILL:
			if impact_name == "":
				impact_name = "hit_kill"
			low_name = "low_end_heavy"
			include_debris = true
		GameConstants.HitLevel.FINISHER:
			if impact_name == "":
				impact_name = "hit_finisher"
			low_name = "low_end_finisher"
			include_debris = true
		_:
			if impact_name == "":
				impact_name = "hit_light_1"
	play_sfx(impact_name, 0.0, 1.0, 0.045)
	play_sfx(low_name, -1.0, 1.0, 0.025)
	if include_debris:
		play_sfx("debris", -7.0, 1.0, 0.08)
	if level == GameConstants.HitLevel.FINISHER:
		play_sfx("tail_hit", -3.0, 1.0, 0.04)
	if is_critical:
		play_sfx("hit_light_2", -5.0, 1.42, 0.03)
	if is_kill and level != GameConstants.HitLevel.KILL:
		play_sfx("hit_kill", -5.0, 1.05, 0.03)


func play_bgm(track_name: String) -> void:
	if track_name == _current_bgm and _bgm_player.playing:
		return
	_current_bgm = track_name
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_player.stop()
	if track_name == "":
		return
	var stream := _looping_stream(BGM_DIR + track_name + ".wav")
	if stream == null:
		return
	_bgm_player.stream = stream
	_bgm_player.volume_db = -26.0
	_bgm_player.play()
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", -2.0, 1.0)


func stop_bgm(fade: float = 0.5) -> void:
	_current_bgm = ""
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	if not _bgm_player.playing:
		return
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", -40.0, fade)
	_bgm_tween.tween_callback(_bgm_player.stop)


func play_ambience(track_name: String = "abyss_ambience") -> void:
	if _ambience_player.playing and _ambience_player.stream != null:
		return
	var stream := _looping_stream(AMBIENCE_DIR + track_name + ".wav")
	if stream == null:
		return
	_ambience_player.stream = stream
	_ambience_player.play()


func stop_ambience() -> void:
	_ambience_player.stop()
