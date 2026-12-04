extends Node
# Diagnostic autoload: logs joypads, joypad button events and polled state.
var prev = {}
func _ready():
	pause_mode = PAUSE_MODE_PROCESS
	for d in Input.get_connected_joypads():
		print("DBG joy ", d, " name=", Input.get_joy_name(d), " guid=", Input.get_joy_guid(d), " known=", Input.is_joy_known(d))
func _input(e):
	if e is InputEventJoypadButton:
		print("DBG _input joybutton dev=", e.device, " idx=", e.button_index, " pressed=", e.pressed)
func _unhandled_input(e):
	if e is InputEventJoypadButton:
		print("DBG _unhandled joybutton dev=", e.device, " idx=", e.button_index, " pressed=", e.pressed)
func _physics_process(_d):
	for d in Input.get_connected_joypads():
		for b in range(16):
			var p = Input.is_joy_button_pressed(d, b)
			var k = str(d) + ":" + str(b)
			if p != prev.get(k, false):
				prev[k] = p
				print("DBG poll dev=", d, " btn=", b, " pressed=", p)
