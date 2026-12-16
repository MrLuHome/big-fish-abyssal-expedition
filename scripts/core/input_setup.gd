class_name InputSetup
extends RefCounted
## Runtime input map construction and keyboard rebinding helpers.
## Default scheme is keyboard-only:
##   Arrow keys  — move; the pressed direction also turns the fish.
##   A S D F G H Q W E R T Y — twelve skills, ordered from beginner to ultimate.
##   Space — dodge.  Enter — interact.  Esc — pause.
## Mouse buttons remain supported as optional remaps for accessibility, but the
## default game never reads the mouse for aiming or attacking.

const SKILL_ACTIONS: Array[String] = [
	"skill_1", "skill_2", "skill_3", "skill_4", "skill_5", "skill_6",
	"skill_7", "skill_8", "skill_9", "skill_10", "skill_11", "skill_12",
]

const ACTIONS: Array[String] = [
	"move_up", "move_down", "move_left", "move_right",
	"dodge",
	"skill_1", "skill_2", "skill_3", "skill_4", "skill_5", "skill_6",
	"skill_7", "skill_8", "skill_9", "skill_10", "skill_11", "skill_12",
	"interact", "pause",
]

const ACTION_LABELS: Dictionary = {
	"move_up": "向上移动",
	"move_down": "向下移动",
	"move_left": "向左移动",
	"move_right": "向右移动",
	"dodge": "闪避（空格）",
	"skill_1": "技能 1 · 初阶",
	"skill_2": "技能 2 · 初阶",
	"skill_3": "技能 3 · 初阶",
	"skill_4": "技能 4 · 进阶",
	"skill_5": "技能 5 · 进阶",
	"skill_6": "技能 6 · 进阶",
	"skill_7": "技能 7 · 高阶",
	"skill_8": "技能 8 · 高阶",
	"skill_9": "技能 9 · 高阶",
	"skill_10": "技能 10 · 禁式",
	"skill_11": "技能 11 · 禁式",
	"skill_12": "技能 12 · 全屏终式",
	"interact": "交互 / 进入传送门",
	"pause": "暂停 / 设置",
}

const DEFAULT_BINDINGS: Dictionary = {
	"move_up": {"kind": "key", "code": KEY_UP},
	"move_down": {"kind": "key", "code": KEY_DOWN},
	"move_left": {"kind": "key", "code": KEY_LEFT},
	"move_right": {"kind": "key", "code": KEY_RIGHT},
	"dodge": {"kind": "key", "code": KEY_SPACE},
	"skill_1": {"kind": "key", "code": KEY_A},
	"skill_2": {"kind": "key", "code": KEY_S},
	"skill_3": {"kind": "key", "code": KEY_D},
	"skill_4": {"kind": "key", "code": KEY_F},
	"skill_5": {"kind": "key", "code": KEY_G},
	"skill_6": {"kind": "key", "code": KEY_H},
	"skill_7": {"kind": "key", "code": KEY_Q},
	"skill_8": {"kind": "key", "code": KEY_W},
	"skill_9": {"kind": "key", "code": KEY_E},
	"skill_10": {"kind": "key", "code": KEY_R},
	"skill_11": {"kind": "key", "code": KEY_T},
	"skill_12": {"kind": "key", "code": KEY_Y},
	"interact": {"kind": "key", "code": KEY_ENTER},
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
		"dodge":
			events.append(_button(JOY_BUTTON_LEFT_STICK))
		"skill_1":
			events.append(_button(JOY_BUTTON_A))
		"skill_2":
			events.append(_button(JOY_BUTTON_X))
		"skill_3":
			events.append(_button(JOY_BUTTON_Y))
		"skill_4":
			events.append(_button(JOY_BUTTON_B))
		"skill_5":
			events.append(_button(JOY_BUTTON_LEFT_SHOULDER))
		"skill_6":
			events.append(_button(JOY_BUTTON_RIGHT_SHOULDER))
		"skill_7":
			events.append(_axis(JOY_AXIS_TRIGGER_LEFT, 1.0))
		"skill_8":
			events.append(_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0))
		"skill_9":
			events.append(_button(JOY_BUTTON_DPAD_UP))
		"skill_10":
			events.append(_button(JOY_BUTTON_DPAD_DOWN))
		"skill_11":
			events.append(_button(JOY_BUTTON_DPAD_LEFT))
		"skill_12":
			events.append(_button(JOY_BUTTON_DPAD_RIGHT))
		"interact":
			events.append(_button(JOY_BUTTON_BACK))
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
	match code:
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
		KEY_SPACE:
			return "空格"
		KEY_ENTER:
			return "Enter"
		KEY_KP_ENTER:
			return "小键盘 Enter"
		KEY_ESCAPE:
			return "Esc"
		KEY_TAB:
			return "Tab"
		KEY_SHIFT:
			return "Shift"
		KEY_CTRL:
			return "Ctrl"
		KEY_ALT:
			return "Alt"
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


static func default_skill_key_text(slot: StringName) -> String:
	var index := SKILL_ACTIONS.find(str(slot))
	if index < 0:
		return str(slot)
	return binding_text(DEFAULT_BINDINGS[SKILL_ACTIONS[index]])
