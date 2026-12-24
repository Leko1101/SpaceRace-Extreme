extends RefCounted
## Steuerung: Spieler 1 = Tastatur, Spieler 2 = Controller.
## Ohne Controller gelten für Spieler 2 Ersatztasten auf der rechten Tastaturhälfte.

const KEYS := [
	{
		"up": [KEY_W], "down": [KEY_S], "left": [KEY_A], "right": [KEY_D], "ok": [KEY_SPACE],
		"tab_prev": [KEY_Q], "tab_next": [KEY_E], "remove": [KEY_X], "dup": [KEY_F],
		"menu": [KEY_ESCAPE], "start": [KEY_T], "day": [KEY_V], "slot_prev": [KEY_1], "slot_next": [KEY_2],
		"thr_up": [KEY_W], "thr_down": [KEY_S], "sas": [KEY_Q], "skip": [KEY_E], "hold": [KEY_C],
		"map": [KEY_F], "abort": [KEY_R], "payload": [KEY_V], "target": [KEY_TAB], "help": [KEY_H],
		"zoom_out": [KEY_1], "zoom_in": [KEY_2],
		"pan_up": [KEY_UP], "pan_down": [KEY_DOWN], "pan_left": [KEY_LEFT], "pan_right": [KEY_RIGHT],
	},
	{
		"up": [KEY_UP], "down": [KEY_DOWN], "left": [KEY_LEFT], "right": [KEY_RIGHT], "ok": [KEY_ENTER, KEY_KP_ENTER],
		"tab_prev": [KEY_I], "tab_next": [KEY_O], "remove": [KEY_L], "dup": [KEY_K],
		"menu": [KEY_BACKSPACE], "start": [KEY_U], "day": [KEY_J], "slot_prev": [KEY_9], "slot_next": [KEY_0],
		"thr_up": [KEY_UP], "thr_down": [KEY_DOWN], "sas": [KEY_I], "skip": [KEY_O], "hold": [KEY_L],
		"map": [KEY_K], "abort": [KEY_P], "payload": [KEY_J], "target": [KEY_N], "help": [KEY_M],
		"zoom_out": [KEY_9], "zoom_in": [KEY_0],
		"pan_up": [KEY_KP_8], "pan_down": [KEY_KP_2], "pan_left": [KEY_KP_4], "pan_right": [KEY_KP_6],
	},
]

const PAD_BUTTONS := {
	"up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT, "ok": JOY_BUTTON_A,
	"tab_prev": JOY_BUTTON_LEFT_SHOULDER, "tab_next": JOY_BUTTON_RIGHT_SHOULDER,
	"remove": JOY_BUTTON_X, "dup": JOY_BUTTON_Y, "menu": JOY_BUTTON_START, "day": JOY_BUTTON_B,
	"sas": JOY_BUTTON_X, "skip": JOY_BUTTON_RIGHT_SHOULDER, "hold": JOY_BUTTON_LEFT_SHOULDER,
	"map": JOY_BUTTON_Y, "abort": JOY_BUTTON_BACK, "payload": JOY_BUTTON_B, "target": JOY_BUTTON_RIGHT_STICK, "help": JOY_BUTTON_LEFT_STICK,
	"zoom_in": JOY_BUTTON_DPAD_UP, "zoom_out": JOY_BUTTON_DPAD_DOWN,
}

const PAD_AXES := {
	"up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0],
	"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0],
	"thr_up": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "thr_down": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"slot_next": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "slot_prev": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"pan_up": [JOY_AXIS_RIGHT_Y, -1.0], "pan_down": [JOY_AXIS_RIGHT_Y, 1.0],
	"pan_left": [JOY_AXIS_RIGHT_X, -1.0], "pan_right": [JOY_AXIS_RIGHT_X, 1.0],
}

## Kurznamen für die Tastenhilfe im Spiel und die Aktionen dahinter. Die Tasten dazu liest labels() aus der Belegung.
const SHORT := {
	"move": ["up", "left", "down", "right"], "ok": ["ok"], "tabs": ["tab_prev", "tab_next"], "remove": ["remove"], "dup": ["dup"], "start": ["start"],
	"menu": ["menu"], "day": ["day"], "slot": ["slot_prev", "slot_next"], "thr": ["thr_up", "thr_down"], "turn": ["left", "right"], "sas": ["sas"],
	"skip": ["skip"], "hold": ["hold"], "map": ["map"], "abort": ["abort"], "payload": ["payload"], "target": ["target"], "help": ["help"],
	"zoom": ["zoom_out", "zoom_in"], "pan": ["pan_up", "pan_left", "pan_down", "pan_right"],
}

## Beschriftung der Tasten und Knöpfe für die Seite „Steuerung“. Was fehlt, benennt Godot selbst.
const KEY_NAMES := {
	KEY_SPACE: "Leertaste", KEY_ESCAPE: "Esc", KEY_ENTER: "Enter", KEY_KP_ENTER: "Enter", KEY_BACKSPACE: "Rücktaste", KEY_TAB: "Tab",
	KEY_UP: "Hoch", KEY_DOWN: "Runter", KEY_LEFT: "Links", KEY_RIGHT: "Rechts",
	KEY_KP_8: "Num 8", KEY_KP_2: "Num 2", KEY_KP_4: "Num 4", KEY_KP_6: "Num 6",
}
const BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_BACK: "View-Taste", JOY_BUTTON_START: "Menü-Taste", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_DPAD_UP: "Steuerkreuz", JOY_BUTTON_DPAD_DOWN: "Steuerkreuz", JOY_BUTTON_DPAD_LEFT: "Steuerkreuz", JOY_BUTTON_DPAD_RIGHT: "Steuerkreuz",
}
const AXIS_NAMES := {
	JOY_AXIS_LEFT_X: "Stick", JOY_AXIS_LEFT_Y: "Stick", JOY_AXIS_RIGHT_X: "rechter Stick", JOY_AXIS_RIGHT_Y: "rechter Stick",
	JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT",
}
const ARROWS := ["Hoch", "Links", "Runter", "Rechts"]
const NUMPAD := ["Num 8", "Num 4", "Num 2", "Num 6"]

static var _labels := {}            # schon gebaute Kurznamen je Quelle, mit und ohne Controller
static var pad := -1                # Gerätenummer des Gamepads von Spieler 2, -1 = keins


## Sucht ein echtes Gamepad. Mäuse, Headsets und Ähnliches melden sich unter Linux teils
## auch als Joystick, haben aber keine bekannte Tastenbelegung.
static func find_pad() -> void:
	pad = -1
	for device in Input.get_connected_joypads():
		if Input.is_joy_known(device):
			pad = device
			break
	setup()


static func pad_name() -> String:
	return Input.get_joy_name(pad) if has_pad() else ""


static func setup() -> void:
	for player in 2:
		for action in KEYS[player]:
			var id := name_of(player, action)
			if InputMap.has_action(id):
				InputMap.erase_action(id)
			InputMap.add_action(id, 0.15 if action.begins_with("thr") or action.begins_with("pan") else 0.4)
			# Die Pfeiltasten gehören Spieler 2, solange er keinen Controller hat.
			var keys: Array = KEYS[player][action]
			if player == 0 and action.begins_with("pan") and not has_pad():
				keys = []
			for key in keys:
				var k := InputEventKey.new()
				k.physical_keycode = key
				InputMap.action_add_event(id, k)
			if player == 1 and has_pad():
				_add_pad_events(id, action)


static func _add_pad_events(id: String, action: String) -> void:
	if PAD_BUTTONS.has(action):
		var b := InputEventJoypadButton.new()
		b.device = pad
		b.button_index = PAD_BUTTONS[action]
		InputMap.action_add_event(id, b)
	if PAD_AXES.has(action):
		var a := InputEventJoypadMotion.new()
		a.device = pad
		a.axis = PAD_AXES[action][0]
		a.axis_value = PAD_AXES[action][1]
		InputMap.action_add_event(id, a)


static func name_of(player: int, action: String) -> String:
	return "p%d_%s" % [player, action]


static func pressed(player: int, action: String) -> bool:
	return Input.is_action_just_pressed(name_of(player, action))


static func held(player: int, action: String) -> bool:
	return Input.is_action_pressed(name_of(player, action))


static func axis(player: int, negative: String, positive: String) -> float:
	return Input.get_axis(name_of(player, negative), name_of(player, positive))


const STEER_DEADZONE := 0.10        # Anteil des Stickwegs ohne Wirkung
const STEER_CURVE := 1.6            # über 1: feinfühliger um die Mitte, voller Ausschlag bleibt voll


## Lenkung von -1 bis 1. Der Stick wird direkt gelesen, unabhängig von der Menüsteuerung.
static func steer(player: int) -> float:
	if player == 1 and has_pad():
		var pad_dir := int(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_RIGHT)) - int(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_LEFT))
		if pad_dir != 0:
			return pad_dir
		return shape(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X))
	return axis(player, "left", "right")


static func shape(raw: float) -> float:
	var v := (absf(raw) - STEER_DEADZONE) / (1.0 - STEER_DEADZONE)
	return signf(raw) * pow(v, STEER_CURVE) if v > 0.0 else 0.0


static func has_pad() -> bool:
	return pad >= 0


## Spielt dieser Spieler gerade mit dem Controller?
static func on_pad(player: int) -> bool:
	return player == 1 and has_pad()


## Was dieser Spieler gerade wirklich drücken kann, kurz genug für die Tastenhilfe.
static func labels(player: int) -> Dictionary:
	var source := "keys0" if player == 0 else ("pad" if has_pad() else "keys1")
	var id := source + str(has_pad())
	if not _labels.has(id):
		var out := {}
		for k in SHORT:
			var n := names(source, SHORT[k])
			if source == "pad" and n.size() > 1 and n[0] == "Stick":
				n = ["Stick"]
			out[k] = ("" if k == "move" else "/").join(n)
		if player == 0:
			out["zoom"] += " oder Mausrad"
			out["pan"] = "%s oder Maus" % out["pan"] if out["pan"] != "" else "Maus"
		_labels[id] = out
	return _labels[id]


static func rumble(player: int, weak: float, strong: float, time: float) -> void:
	if player == 1 and has_pad():
		Input.start_joy_vibration(pad, weak, strong, time)


## Beschriftungen aller Tasten für diese Aktionen, direkt aus der Belegung gelesen. source = keys0, keys1 oder pad.
static func names(source: String, actions: Array) -> Array:
	var out: Array = []
	# Die Pfeile gehören Spieler 2, solange kein Controller da ist, siehe setup()
	if source == "keys0" and actions[0].begins_with("pan") and not has_pad():
		return out
	for a in actions:
		var found: Array = []
		if source == "pad":
			if PAD_AXES.has(a):
				found.append(AXIS_NAMES[PAD_AXES[a][0]])
			if PAD_BUTTONS.has(a):
				found.append(BUTTON_NAMES[PAD_BUTTONS[a]])
		else:
			for k in KEYS[int(source.right(1))][a]:
				found.append(KEY_NAMES.get(k, OS.get_keycode_string(k)))
		for n in found:
			if n not in out:
				out.append(n)
	if out == ARROWS:
		return ["Pfeile"]
	return ["Ziffernblock"] if out == NUMPAD else out


## Richtungen, wenn von Stick oder Steuerkreuz nur ein Teil gemeint ist, sonst leer.
static func pad_ways(actions: Array) -> String:
	const WAYS := {JOY_BUTTON_DPAD_UP: "hoch", JOY_BUTTON_DPAD_DOWN: "runter", JOY_BUTTON_DPAD_LEFT: "links", JOY_BUTTON_DPAD_RIGHT: "rechts"}
	var out: Array = []
	for a in actions:
		if PAD_BUTTONS.has(a) and WAYS.has(PAD_BUTTONS[a]):
			out.append(WAYS[PAD_BUTTONS[a]])
	return ", ".join(out) if out.size() == 2 else ""
