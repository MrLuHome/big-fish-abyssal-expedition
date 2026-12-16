class_name InputSetup
extends RefCounted
## Runtime input map construction and keyboard/mouse rebinding helpers.
## SaveManager persists bindings; InputSetup translates them into InputMap.

const ACTIONS: Array[String] = [
	"move_up", "move_down", "move_left", "move_right",
	"attack", "heavy", "dodge",
	"skill_1", "skill_2", "skill_3", "ultimate",
	"interact", "pause",
]

const ACTION_LABELS: Dictionary = {
	"move_up": "向上移动",
	"move_down": "向下移动",
	"move_left": "向左移动",
	"move_right": "向右移动",
	"attack": "普通攻击",
	"heavy": "重击 / 派生",
	"dodge": "闪避",
	"skill_1": "技能 1",
	"skill_2": "技能 2",
	"skill_3": "技能 3",
	"ultimate": "终极技能",
	"interact": "交互 / 进入传送门",
	"pause": "暂停 / 设置",
}

const DEFAULT_BINDINGS: Dictionary = {
	"move_up": {"kind": "key", "code": KEY_W},
	"move_down": {"kind": "key", "code": KEY_S},
	"move_left": {"kind": "key", "code": KEY_A},
	"move_right": {"kind": "key", "code": KEY_D},
	"attack": {"kind": "mouse", "code": MOUSE_BUTTON_LEFT},
	"heavy": {"kind": "mouse", "code": MOUSE_BUTTON_RIGHT},
	"dodge": {"kind": "key", "code": KEY_SPACE},
	"skill_1": {"kind": "key", "code": KEY_Q},
	"skill_2": {"kind": "key", "code": KEY_E},
	"skill_3": {"kind": "key", "code": KEY_SHIFT},
	"ultimate": {"kind": "key", "code": KEY_R},
	"interact": {"kind": "key", "code": KEY_F},
	"pause": {"kind": "key", "code": KEY_ESCAPE},
}


static func default_bindings() -> Dictionary:
	var result: Dictionary = {}
	for action in ACTIONS:
		result[action] = DEFAULT_BINDINGS[action].duplicate()
	return result


static func make_event(binding: Dictionary) -> InputEvent:
	if binding.get("kind", "key") == "mouse":
		var mb := InputEventMouseButton.new()
		mb.button_index = int(binding.get("code", MOUSE_BUTTON_LEFT))
		mb.device = -1
		return mb
	var key := InputEventKey.new()
	key.physical_keycode = int(binding.get("code", 0)) as Key
	key.device = -1
	return key


static func setup_all(bindings: Dictionary) -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.25)
		else:
			InputMap.action_erase_events(action)
		var binding: Dictionary = bindings.get(action, DEFAULT_BINDINGS[action])
		InputMap.action_add_event(action, make_event(binding))
		for gamepad_event in _gamepad_events(action):
			InputMap.action_add_event(action, gamepad_event)


static func _gamepad_events(action: String) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	match action:
		"move_up":
			events.append(_axis(JOY_AXIS_LEFT_Y, -1.0))
		"move_down":
			events.append(_axis(JOY_AXIS_LEFT_Y, 1.0))
		"move_left":
			events.append(_axis(JOY_AXIS_LEFT_X, -1.0))
		"move_right":
			events.append(_axis(JOY_AXIS_LEFT_X, 1.0))
		"attack":
			events.append(_button(JOY_BUTTON_A))
		"heavy":
			events.append(_button(JOY_BUTTON_X))
		"dodge":
			events.append(_button(JOY_BUTTON_B))
		"skill_1":
			events.append(_button(JOY_BUTTON_LEFT_SHOULDER))
		"skill_2":
			events.append(_button(JOY_BUTTON_RIGHT_SHOULDER))
		"skill_3":
			events.append(_axis(JOY_AXIS_TRIGGER_LEFT, 1.0))
		"ultimate":
			events.append(_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0))
		"interact":
			events.append(_button(JOY_BUTTON_Y))
		"pause":
			events.append(_button(JOY_BUTTON_START))
	return events


static func _axis(axis: int, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


static func _button(button: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


static func binding_from_event(event: InputEvent) -> Dictionary:
	if event is InputEventKey and event.pressed and not event.echo:
		var code := int(event.physical_keycode)
		if code == 0:
			code = int(event.keycode)
		if code == 0:
			return {}
		return {"kind": "key", "code": code}
	if event is InputEventMouseButton and event.pressed:
		return {"kind": "mouse", "code": int(event.button_index)}
	return {}


static func binding_text(binding: Dictionary) -> String:
	if binding.get("kind", "key") == "mouse":
		match int(binding.get("code", 0)):
			MOUSE_BUTTON_LEFT:
				return "鼠标左键"
			MOUSE_BUTTON_RIGHT:
				return "鼠标右键"
			MOUSE_BUTTON_MIDDLE:
				return "鼠标中键"
			MOUSE_BUTTON_WHEEL_UP:
				return "滚轮上"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "滚轮下"
			_:
				return "鼠标键 %d" % int(binding.get("code", 0))
	var code := int(binding.get("code", 0))
	if code == 0:
		return "未绑定"
	var text := OS.get_keycode_string(code as Key)
	if text == "":
		text = "键 %d" % code
	return text


static func action_binding_text(action: String) -> String:
	if SaveManager == null:
		return binding_text(DEFAULT_BINDINGS.get(action, {}))
	return binding_text(SaveManager.get_binding(action))
