extends Node
# Autoload (added via override.cfg): turns the left stick / arcade joystick
# into d-pad button presses (Godot buttons 12-15).
#
# Donut Dodo's controller remap screen only accepts joypad *buttons*, and its
# default directions are d-pad buttons 12-15. Arcade sticks (e.g. RGB-Pi
# JAMMA) and many pads report directions as axes, so they could never be
# assigned. This Godot build ignores half-axis-to-button SDL mappings, so the
# conversion is done here instead.

const THRESHOLD = 0.5
var state = {}

func _ready():
	pause_mode = PAUSE_MODE_PROCESS

func _physics_process(_delta):
	for dev in Input.get_connected_joypads():
		var x = Input.get_joy_axis(dev, JOY_AXIS_0)
		var y = Input.get_joy_axis(dev, JOY_AXIS_1)
		_emit(dev, JOY_DPAD_UP, y < -THRESHOLD)
		_emit(dev, JOY_DPAD_DOWN, y > THRESHOLD)
		_emit(dev, JOY_DPAD_LEFT, x < -THRESHOLD)
		_emit(dev, JOY_DPAD_RIGHT, x > THRESHOLD)

func _emit(dev, button, pressed):
	var key = str(dev) + ":" + str(button)
	if state.get(key, false) == pressed:
		return
	state[key] = pressed
	var ev = InputEventJoypadButton.new()
	ev.device = dev
	ev.button_index = button
	ev.pressed = pressed
	ev.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
