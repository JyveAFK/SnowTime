extends Node
## Settings that last between sessions (volumes, controls, camera, look), saved to
## user://settings.cfg, and the choices for the next run (seed, slope, time of day,
## weather), which the title screen sets and Main reads. Registered as the GameSettings
## autoload. (From Downhill Surf.)

signal changed

enum Slope { GENTLE, STEEP, EXTREME, STYLISED }
enum Weather { CLEAR, SNOWING }
## CLOCK ("Match my clock", as in Marble) blends the others by the local time.
enum TimeOfDay { CLOCK, MORNING, MIDDAY, AFTERNOON, SUNSET, NIGHT }
enum Detail { LOW, MEDIUM, HIGH }
## Freestyle: the endless mountain. Slalom: weave round red and blue flags, left and right
## in turn. Downhill race: between pairs of flags down a wide piste. Both race against the
## clock to a finish in a village, with a lift beside the course.
enum PlayMode { FREESTYLE, SLALOM, DOWNHILL }
enum CourseLength { SHORT, MEDIUM, LONG }

const SLOPE_NAMES := ["Gentle", "Steep", "Extreme", "Stylised"]
## The mountain's tilt for each, in degrees (DownhillTerrainSettings.tilt_degrees). Stylised
## keeps the tilt (and hills) set in game/mountain.tres.
const SLOPE_DEGREES := [12.0, 19.0, 27.0]
const WEATHER_NAMES := ["Clear", "Snowing"]
const TIME_NAMES := ["Match my clock", "Morning", "Midday", "Afternoon", "Sunset", "Night"]
const CAMERA_NAMES := ["Close", "Wide in tight turns", "Very close", "Tight", "Far and high"]
const DETAIL_NAMES := ["Low", "Medium", "High"]
const PLAY_NAMES := ["Freestyle", "Slalom", "Downhill race"]
const LENGTH_NAMES := ["Short", "Medium", "Long"]
## The course's shape, from gentle to wild. For Slalom it sets how the flags weave; for the
## Downhill race it also sets the slope (gentle and light up to twisty and steep).
const SLALOM_STYLE_NAMES := ["Gentle turns", "Flowing", "Twisty", "Turny"]
const DOWNHILL_STYLE_NAMES := ["Gentle, light slope", "Rolling", "Twisty and steep", "Wild"]
## Course lengths in metres along the course: [short, medium, long].
const SLALOM_LENGTHS := [600.0, 1100.0, 1800.0]
const DOWNHILL_LENGTHS := [1500.0, 3000.0, 5000.0]
## Seconds added for each flag missed.
const MISS_PENALTY := 3.0
## Actions the player can rebind, with their names on the options screen.
const ACTIONS := {
	"lean_left": "Lean left", "lean_right": "Lean right", "brake": "Brake",
	"push": "Push off / tuck", "jump": "Jump", "drift": "Drift (hold)", "camera": "Change camera", "pause": "Menu",
}
const BUSES := ["Wind"]
const PATH := "user://settings.cfg"
## Bumped when the default keys change, so older saved keys are not loaded over them.
## 2: jump moved from Shift to Space, and Space came off brake.
const CONTROLS_VERSION := 2
const RECORDS_PATH := "user://records.cfg"

# --- Kept between sessions ---
var volume := {"Master": 0.9, "Wind": 0.8}
var camera_style := 0 # Close
var detail: int = Detail.MEDIUM
var fullscreen := false

# --- The next run ---
var play_mode: int = PlayMode.FREESTYLE
var course_length: int = CourseLength.MEDIUM
## 0..3, see SLALOM_STYLE_NAMES / DOWNHILL_STYLE_NAMES.
var course_style := 1
## Set from the date and time at launch (launch_seed).
var ride_seed := 2026
var slope: int = Slope.STEEP
var weather: int = Weather.CLEAR
var time_of_day: int = TimeOfDay.CLOCK
## Set when the scene reloads for a new run: skip the title and ride straight away.
var ride_on_load := false
## True until the first mountain is ready: that wait shows the load screen (not saved).
var first_load := true

var _default_events := {}


func _ready() -> void:
	_add_action("camera", [KEY_C], [JOY_BUTTON_Y])
	_add_action("pause", [KEY_ESCAPE], [JOY_BUTTON_START])
	_add_action("drift", [KEY_CTRL], [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER])
	_add_action("jump", [KEY_SPACE], [JOY_BUTTON_B])
	for a in ACTIONS:
		_default_events[a] = InputMap.action_get_events(a).duplicate()
	_make_buses()
	load_settings()
	# Every launch starts on a fresh seed: the time, HHMMSS (local time).
	ride_seed = launch_seed()
	apply()


## The seed for a fresh launch: the time now, as HHMMSS (as Marble does).
static func launch_seed() -> int:
	var t := Time.get_time_dict_from_system()
	return int(t.hour) * 10000 + int(t.minute) * 100 + int(t.second)


## True for Slalom and the Downhill race.
func is_race() -> bool:
	return play_mode != PlayMode.FREESTYLE


## The name of the current course style for the current play mode.
func style_name(intStyle := -1) -> String:
	var arrNames: Array = DOWNHILL_STYLE_NAMES if play_mode == PlayMode.DOWNHILL else SLALOM_STYLE_NAMES
	return arrNames[clampi(course_style if intStyle < 0 else intStyle, 0, 3)]


## Best times, kept between sessions: user://records.cfg, one per mountain, mode, length and
## style. Returns -1 when there is none yet.
func best_time(strKey: String) -> float:
	var cf := ConfigFile.new()
	if cf.load(RECORDS_PATH) != OK:
		return -1.0
	return float(cf.get_value("best", strKey, -1.0))


## Saves a time if it beats the best (true when it does).
func record_time(strKey: String, fltSeconds: float) -> bool:
	var cf := ConfigFile.new()
	cf.load(RECORDS_PATH)
	var fltBest := float(cf.get_value("best", strKey, -1.0))
	if fltBest >= 0.0 and fltBest <= fltSeconds:
		return false
	cf.set_value("best", strKey, fltSeconds)
	cf.save(RECORDS_PATH)
	return true


## The Detail setting against the terrain as set up in the inspector (Medium): Low draws less
## far, coarser and with fewer trees; High a little more. Applies to a DownhillTerrain before it starts.
func apply_detail(nodTerrain: DownhillTerrain) -> void:
	match detail:
		Detail.LOW:
			nodTerrain.view_cells = maxi(nodTerrain.view_cells - 2, 2)
			nodTerrain.cell_resolution = maxi(int(nodTerrain.cell_resolution * 2.0 / 3.0), 16)
			nodTerrain.tree_grid = maxi(int(nodTerrain.tree_grid * 0.625), 8)
		Detail.HIGH:
			nodTerrain.view_cells += 1
			nodTerrain.cell_resolution = int(nodTerrain.cell_resolution * 7.0 / 6.0)
			nodTerrain.tree_grid = int(nodTerrain.tree_grid * 1.25)


func apply() -> void:
	for bus: String in volume:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			var v: float = volume[bus]
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
			AudioServer.set_bus_mute(i, v <= 0.001)
	if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)
	changed.emit()


func save_settings() -> void:
	var cf := ConfigFile.new()
	for bus: String in volume:
		cf.set_value("volume", bus, volume[bus])
	cf.set_value("view", "camera_style", camera_style)
	cf.set_value("view", "detail", detail)
	cf.set_value("view", "fullscreen", fullscreen)
	cf.set_value("ride", "slope", slope)
	cf.set_value("ride", "weather", weather)
	cf.set_value("ride", "play_mode", play_mode)
	cf.set_value("ride", "course_length", course_length)
	cf.set_value("ride", "course_style", course_style)
	# A new key: the old one counted from Morning (before Match my clock came first).
	cf.set_value("ride", "time_choice", time_of_day)
	cf.set_value("controls_version", "version", CONTROLS_VERSION)
	for a in ACTIONS:
		cf.set_value("controls", a, InputMap.action_get_events(a))
	cf.save(PATH)


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for bus: String in volume:
		volume[bus] = float(cf.get_value("volume", bus, volume[bus]))
	camera_style = clampi(int(cf.get_value("view", "camera_style", camera_style)), 0, CAMERA_NAMES.size() - 1)
	detail = clampi(int(cf.get_value("view", "detail", detail)), 0, DETAIL_NAMES.size() - 1)
	fullscreen = bool(cf.get_value("view", "fullscreen", fullscreen))
	slope = clampi(int(cf.get_value("ride", "slope", slope)), 0, SLOPE_NAMES.size() - 1)
	weather = clampi(int(cf.get_value("ride", "weather", weather)), 0, WEATHER_NAMES.size() - 1)
	play_mode = clampi(int(cf.get_value("ride", "play_mode", play_mode)), 0, PLAY_NAMES.size() - 1)
	course_length = clampi(int(cf.get_value("ride", "course_length", course_length)), 0, LENGTH_NAMES.size() - 1)
	course_style = clampi(int(cf.get_value("ride", "course_style", course_style)), 0, 3)
	time_of_day = clampi(int(cf.get_value("ride", "time_choice", time_of_day)), 0, TIME_NAMES.size() - 1)
	if int(cf.get_value("controls_version", "version", 1)) < CONTROLS_VERSION:
		return
	for a in ACTIONS:
		var events = cf.get_value("controls", a, null) if cf.has_section_key("controls", a) else null
		if events is Array and not events.is_empty():
			InputMap.action_erase_events(a)
			for e in events:
				if e is InputEvent:
					InputMap.action_add_event(a, e)


## Replace the keyboard (or pad) binding of an action with `event`, keeping the other kind.
func rebind(action: String, event: InputEvent) -> void:
	var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	for e in InputMap.action_get_events(action):
		var e_pad := e is InputEventJoypadButton or e is InputEventJoypadMotion
		if e_pad == pad:
			InputMap.action_erase_event(action, e)
	InputMap.action_add_event(action, event)


## True for an input event that means someone is playing (not the mouse resting, nor a
## stick drifting near its centre).
func is_player_input(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		return event.is_pressed()
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return true
	if event is InputEventMouseMotion:
		return (event as InputEventMouseMotion).relative.length() > 2.0
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) > 0.35
	return false


func reset_controls() -> void:
	for a in ACTIONS:
		InputMap.action_erase_events(a)
		for e in _default_events[a]:
			InputMap.action_add_event(a, e)


## Readable names of an action's bindings, e.g. "A, Left, Pad stick".
func binding_text(action: String) -> String:
	var parts := []
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var code: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
			parts.append(OS.get_keycode_string(code))
		elif e is InputEventJoypadButton:
			var names := {0: "A", 1: "B", 2: "X", 3: "Y", 4: "Back", 5: "Guide", 6: "Start", 7: "L3", 8: "R3", 9: "LB", 10: "RB", 11: "Up", 12: "Down", 13: "Left", 14: "Right"}
			parts.append("Pad %s" % names.get(e.button_index, str(e.button_index)))
		elif e is InputEventJoypadMotion:
			parts.append("Pad trigger" if e.axis >= 4 else "Pad stick")
	return ", ".join(parts)


func _add_action(action: String, keys: Array, buttons: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for k: int in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k as Key
		InputMap.action_add_event(action, e)
	for b: int in buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b as JoyButton
		InputMap.action_add_event(action, j)


func _make_buses() -> void:
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Master")
