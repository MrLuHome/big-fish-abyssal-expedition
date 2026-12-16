extends Node
## Persistent settings + meta progression. One versioned JSON file under
## user://, written atomically. Unknown/missing keys are merged from defaults.

signal settings_changed(key: String, value: Variant)
signal bindings_changed
signal meta_changed

const SAVE_PATH := "user://abyss_expedition_save.json"
const SAVE_VERSION := 3
const UPGRADE_ORDER: Array[String] = ["vitality", "might", "fortitude"]
const UPGRADES: Dictionary = {
	"vitality": {"name": "生命刻印", "description": "最大生命 +12 / 级", "base_cost": 40, "step": 25, "max": 5},
	"might": {"name": "战意刻印", "description": "全部伤害 +5% / 级", "base_cost": 50, "step": 30, "max": 5},
	"fortitude": {"name": "壁垒刻印", "description": "初始与清房护盾 +10 / 级", "base_cost": 35, "step": 25, "max": 5},
}

var data: Dictionary = {}
var _settings_defaults: Dictionary = {}
var _meta_defaults: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_defaults()
	_migrate_legacy_save_location()
	load_data()
	InputSetup.setup_all(data["settings"]["bindings"])


func _migrate_legacy_save_location() -> void:
	## The game was renamed from 《火柴人：深渊远征》 to 《大肥鱼：深渊远征》, which
	## changes Godot's default user:// directory. Carry the previous save over
	## once (progress preserved, action bindings are migrated by _migrate()).
	if FileAccess.file_exists(SAVE_PATH):
		return
	var user_dir := OS.get_user_data_dir()
	var old_dir := user_dir.get_base_dir().path_join("火柴人：深渊远征")
	if old_dir == user_dir:
		return
	var old_path := old_dir.path_join("abyss_expedition_save.json")
	if not FileAccess.file_exists(old_path):
		return
	var text := FileAccess.get_file_as_string(old_path)
	if text.is_empty():
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _init_defaults() -> void:
	_settings_defaults = {
		"master_volume": 0.9,
		"bgm_volume": 0.62,
		"sfx_volume": 0.88,
		"ui_volume": 0.78,
		"ambience_volume": 0.52,
		"quality": "high",
		"bloom": 1.0,
		"screen_shake": 1.0,
		"impact_frames_mode": "all",
		"chromatic_enabled": true,
		"radial_blur_enabled": true,
		"fullscreen": false,
		"show_hitboxes": false,
		"bindings": InputSetup.default_bindings(),
	}
	_meta_defaults = {
		"essence": 0,
		"vitality": 0,
		"might": 0,
		"fortitude": 0,
		"runs": 0,
		"wins": 0,
		"total_kills": 0,
		"best_time": 0.0,
		"best_grade": "",
	}


func _default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"settings": _settings_defaults.duplicate(true),
		"meta": _meta_defaults.duplicate(true),
	}


func load_data() -> void:
	data = _default_data()
	if FileAccess.file_exists(SAVE_PATH):
		var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				data = _migrate(parsed)
			else:
				push_warning("存档解析失败，已回退到默认存档。")
	_deep_merge(data, _default_data())
	_sanitize()
	_sync_bindings()


func _migrate(raw: Dictionary) -> Dictionary:
	# v1 stored flat audio keys and had no bindings block. Keep it lossless.
	# v2 → v3 replaces the old mouse/WASD/QER scheme with the 12-skill keyboard
	# scheme, so old action bindings are intentionally reset while meta
	# progression and settings are preserved.
	var migrated := raw.duplicate(true)
	var version := int(migrated.get("version", 1))
	if version < 2:
		if not migrated.has("settings"):
			migrated["settings"] = {}
		var settings: Dictionary = migrated["settings"]
		for legacy_key in ["master_volume", "bgm_volume", "sfx_volume", "ui_volume", "ambience_volume"]:
			if migrated.has(legacy_key) and not settings.has(legacy_key):
				settings[legacy_key] = migrated[legacy_key]
		if not migrated.has("meta"):
			migrated["meta"] = {}
		migrated["version"] = 2
		version = 2
	if version < 3:
		if not migrated.has("settings"):
			migrated["settings"] = {}
		var settings: Dictionary = migrated["settings"]
		settings["bindings"] = InputSetup.default_bindings()
		migrated["version"] = SAVE_VERSION
	return migrated


func _deep_merge(target: Dictionary, defaults: Dictionary) -> void:
	for key in defaults.keys():
		if not target.has(key):
			target[key] = defaults[key].duplicate(true) if defaults[key] is Dictionary or defaults[key] is Array else defaults[key]
		elif target[key] is Dictionary and defaults[key] is Dictionary:
			_deep_merge(target[key], defaults[key])


func _sync_bindings() -> void:
	var settings: Dictionary = data["settings"]
	if not settings.has("bindings") or not settings["bindings"] is Dictionary:
		settings["bindings"] = InputSetup.default_bindings()
	var bindings: Dictionary = settings["bindings"]
	for action in InputSetup.ACTIONS:
		var binding: Variant = bindings.get(action, null)
		if not binding is Dictionary or not binding.has("kind") or not binding.has("code"):
			bindings[action] = InputSetup.DEFAULT_BINDINGS[action].duplicate()


func _sanitize() -> void:
	var settings: Dictionary = data["settings"]
	for key in ["master_volume", "bgm_volume", "sfx_volume", "ui_volume", "ambience_volume", "bloom", "screen_shake"]:
		settings[key] = clampf(float(settings.get(key, _settings_defaults[key])), 0.0, 1.5)
	if not GameConstants.QUALITY_INFO.has(settings.get("quality", "high")):
		settings["quality"] = "high"
	if not ["all", "ultimate", "off"].has(settings.get("impact_frames_mode", "all")):
		settings["impact_frames_mode"] = "all"
	var meta: Dictionary = data["meta"]
	for key in ["essence", "runs", "wins", "total_kills"]:
		meta[key] = maxi(int(meta.get(key, 0)), 0)
	for key in UPGRADE_ORDER:
		meta[key] = clampi(int(meta.get(key, 0)), 0, int(UPGRADES[key]["max"]))
	meta["best_time"] = maxf(float(meta.get("best_time", 0.0)), 0.0)


func save_data() -> bool:
	var tmp_path := SAVE_PATH + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("无法写入存档：%s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_path := ProjectSettings.globalize_path(SAVE_PATH)
	var err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK:
		push_warning("存档重命名失败：%s" % error_string(err))
		return false
	return true


func get_setting(key: String) -> Variant:
	if data.is_empty():
		return _settings_defaults.get(key)
	return data["settings"].get(key, _settings_defaults.get(key))


func set_setting(key: String, value: Variant) -> void:
	if data.is_empty():
		return
	var settings: Dictionary = data["settings"]
	if settings.get(key) == value:
		return
	settings[key] = value
	_sanitize()
	save_data()
	settings_changed.emit(key, value)


func get_binding(action: String) -> Dictionary:
	var bindings: Dictionary = data.get("settings", {}).get("bindings", {})
	return bindings.get(action, InputSetup.DEFAULT_BINDINGS.get(action, {}))


func set_binding(action: String, binding: Dictionary) -> void:
	if binding.is_empty():
		return
	var bindings: Dictionary = data["settings"]["bindings"]
	var old_binding: Dictionary = bindings.get(action, {}).duplicate()
	for other in InputSetup.ACTIONS:
		if other == action:
			continue
		var b: Dictionary = bindings.get(other, {})
		if int(b.get("code", -9999)) == int(binding.get("code", -9998)) and b.get("kind", "") == binding.get("kind", ""):
			if not old_binding.is_empty():
				bindings[other] = old_binding
			break
	bindings[action] = binding.duplicate()
	InputSetup.setup_all(bindings)
	save_data()
	bindings_changed.emit()


func reset_bindings() -> void:
	data["settings"]["bindings"] = InputSetup.default_bindings()
	InputSetup.setup_all(data["settings"]["bindings"])
	save_data()
	bindings_changed.emit()


func meta_value(key: String, fallback: Variant = 0) -> Variant:
	if data.is_empty():
		return fallback
	return data["meta"].get(key, fallback)


func upgrade_cost(key: String) -> int:
	if not UPGRADES.has(key):
		return 0
	var rank := int(meta_value(key, 0))
	var info: Dictionary = UPGRADES[key]
	return int(info["base_cost"]) + int(info["step"]) * rank


func can_buy_upgrade(key: String) -> bool:
	if not UPGRADES.has(key):
		return false
	var rank := int(meta_value(key, 0))
	return rank < int(UPGRADES[key]["max"]) and int(meta_value("essence", 0)) >= upgrade_cost(key)


func buy_upgrade(key: String) -> bool:
	if not can_buy_upgrade(key):
		return false
	var cost := upgrade_cost(key)
	data["meta"]["essence"] = int(meta_value("essence", 0)) - cost
	data["meta"][key] = int(meta_value(key, 0)) + 1
	save_data()
	meta_changed.emit()
	return true


func record_run(result: Dictionary) -> void:
	var meta: Dictionary = data["meta"]
	meta["runs"] = int(meta.get("runs", 0)) + 1
	meta["total_kills"] = int(meta.get("total_kills", 0)) + int(result.get("kills", 0))
	meta["essence"] = int(meta.get("essence", 0)) + int(result.get("essence_earned", 0))
	if bool(result.get("victory", false)):
		meta["wins"] = int(meta.get("wins", 0)) + 1
		var time_sec := float(result.get("time", 0.0))
		var best := float(meta.get("best_time", 0.0))
		if best <= 0.0 or time_sec < best:
			meta["best_time"] = time_sec
			meta["best_grade"] = str(result.get("grade", "C"))
	save_data()
	meta_changed.emit()
