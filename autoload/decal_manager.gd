extends Node
## Ring-pooled persistent battlefield marks. Decals glow with HDR emission on
## impact, cool to a dark scorch over ~1.5s, then remain for 8–15 seconds.
## Capacity follows the PC quality preset (24 / 48 / 80). Cleared on room change.

var _root: Node3D
var _decals: Array[Decal] = []
var _states: Array[Dictionary] = []
var _textures: Dictionary = {}
var _cursor := 0
var _limit := 48
var _quality_id := "high"


func _ready() -> void:
	_root = Node3D.new()
	_root.name = "DecalWorld"
	add_child(_root)
	_quality_id = str(SaveManager.get_setting("quality"))
	_limit = int(GameConstants.QUALITY_INFO.get(_quality_id, {}).get("decal_limit", 48))
	SaveManager.settings_changed.connect(_on_setting_changed)
	for i in 80:
		var d := Decal.new()
		d.name = "FieldDecal%02d" % i
		d.size = Vector3(3.0, 2.0, 3.0)
		d.visible = false
		d.cull_mask = 1
		d.upper_fade = 0.3
		d.lower_fade = 0.3
		d.normal_fade = 0.4
		d.albedo_mix = 0.85
		_root.add_child(d)
		_decals.append(d)
		_states.append({"active": false, "t": 0.0, "life": 0.0, "hot": 0.0, "priority": 1,
			"hot_color": Color.WHITE, "cool_color": Color.BLACK, "hot_energy": 3.5, "cool_energy": 0.05, "size": Vector3.ONE})


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == "quality":
		_quality_id = str(SaveManager.get_setting("quality"))
		_limit = int(GameConstants.QUALITY_INFO.get(_quality_id, {}).get("decal_limit", 48))
		# Hide decals outside the smaller budget immediately.
		for i in range(_limit, _decals.size()):
			_states[i]["active"] = false
			_decals[i].visible = false


func _texture(kind: String) -> Texture2D:
	if not _textures.has(kind):
		var path := "res://art/vfx/decal_%s.png" % kind
		if ResourceLoader.exists(path):
			_textures[kind] = load(path)
		else:
			_textures[kind] = null
			push_warning("贴花贴图缺失：" + path)
	return _textures[kind]


func spawn(kind: String, pos: Vector3, yaw: float, size: float, color: Color,
		priority: int = 1, lifetime: float = 11.0, length_scale: float = 1.0,
		hot_energy: float = 4.2, forced_impact: bool = false) -> bool:
	if _limit <= 0:
		return false
	var tex := _texture(kind)
	if tex == null:
		return false
	var slot := _pick_slot()
	var d := _decals[slot]
	d.texture_albedo = tex
	d.texture_emission = tex
	var footprint := Vector3(size * length_scale, 2.4, size)
	d.size = footprint
	d.position = pos + Vector3(0, 1.15, 0)
	d.rotation = Vector3(0, yaw, 0)
	d.visible = true
	var hot_col := color.lerp(Color.WHITE, 0.32)
	var cool_col := Color(color.r * 0.26 + 0.025, color.g * 0.2 + 0.022, color.b * 0.19 + 0.02, 1.0)
	if kind == "scorch":
		hot_col = Color(1.0, 0.52, 0.18, 1.0)
		cool_col = Color(0.035, 0.032, 0.038, 1.0)
		size = maxf(size, 2.0)
		d.size = Vector3(size, 2.4, size)
	elif kind == "ring":
		hot_col = color
	d.modulate = Color(hot_col.r * 0.25, hot_col.g * 0.25, hot_col.b * 0.25, 1.0)
	d.emission_energy = hot_energy
	var st: Dictionary = _states[slot]
	st["active"] = true
	st["t"] = 0.0
	st["life"] = maxf(lifetime, 2.0)
	st["hot"] = 1.35
	st["priority"] = priority
	st["hot_color"] = hot_col
	st["cool_color"] = cool_col
	st["hot_energy"] = hot_energy
	st["cool_energy"] = 0.10
	st["size"] = size
	return true


func _pick_slot() -> int:
	for i in _limit:
		if not bool(_states[i]["active"]):
			return i
	# Ring pool: when full overwrite the oldest low-priority mark.
	var best := _cursor % _limit
	var oldest := -1.0
	for i in _limit:
		var st: Dictionary = _states[i]
		var age := float(st["t"]) / maxf(float(st["life"]), 0.01)
		# Prefer to overwrite older, lower-priority marks; higher priority lasts.
		var score := age - float(st["priority"]) * 0.08
		if score > oldest:
			oldest = score
			best = i
	_cursor = (best + 1) % _limit
	return best


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	for i in _limit:
		var st: Dictionary = _states[i]
		if not st["active"]:
			continue
		var t: float = st["t"] + delta
		st["t"] = t
		var life: float = st["life"]
		var d := _decals[i]
		if t >= life:
			st["active"] = false
			d.visible = false
			continue
		# Cooling phase: fast HDR decay over ~1.4s → long dark residue → fade out.
		var hot: float = st["hot"]
		var hot_k := clampf(t / hot, 0.0, 1.0)
		var ease_k := 1.0 - pow(1.0 - hot_k, 2.2)
		var col: Color = (st["cool_color"] as Color).lerp(st["hot_color"], 1.0 - ease_k)
		var energy := lerpf(float(st["cool_energy"]), float(st["hot_energy"]), pow(1.0 - hot_k, 3.0))
		var fade := 1.0
		if t > life - 1.0:
			fade = clampf((life - t) / 1.0, 0.0, 1.0)
		col.a = fade
		d.modulate = col
		d.emission_energy = energy * fade


func clear_all() -> void:
	for i in _decals.size():
		_states[i]["active"] = false
		_decals[i].visible = false
	_cursor = 0


func active_count() -> int:
	var c := 0
	for i in _limit:
		if _states[i]["active"]:
			c += 1
	return c


func pool_limit() -> int:
	return _limit
