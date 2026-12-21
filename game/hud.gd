class_name Hud
extends CanvasLayer
## Everything on screen: the speed dial and the run's numbers while riding, the loading
## card while the mountain builds, the title card, the pause menu and the options (the
## menus and options are Downhill Surf's, in its rounded blue cards).

signal ride_pressed
signal resume_pressed
signal restart_pressed
signal new_mountain_pressed
signal title_pressed
signal next_mountain_pressed

var bolDebugVisible := false

var _nodDial: SpeedDial
var _nodStats: Label
var _nodDebug: Label
var _nodLoading: PanelContainer
var _nodLoadingText: Label
var _nodSplash: ColorRect
var _nodSplashText: Label
var _nodTitle: PanelContainer
var _nodMenu: PanelContainer
var _nodMenuInfo: Label
var _nodConfirm: PanelContainer
var _nodKeepRiding: Button
var _bolFinishBehind := false # The finish card was up when R was pressed.
var _nodOptions: OptionsMenu
var _nodRide: Button
var _nodResume: Button
var _nodSeedBox: SpinBox
var _bolOptionsFromTitle := false
var _nodRoot: Control
var _nodRace: Label
var _nodGateFlash: Label
var _nodFinish: PanelContainer
var _nodFinishTitle: Label
var _dicFinishValues := {}
var _nodFinishNext: Button
var _arrCourseRows: Array[Control] = []
var _nodStyleOptions: OptionButton
var _tweenFlash: Tween
var _nodMinimap: Minimap
## The finish card's numbers, in order (two to a row), with their icons (Downhill Surf's card).
const FINISH_STATS := {
	"total": Glyph.Kind.CLOCK, "penalty": Glyph.Kind.PENALTY, "gates": Glyph.Kind.FLAG,
	"top": Glyph.Kind.SPEED, "crashes": Glyph.Kind.STEP_OFF, "best": Glyph.Kind.STAR,
}


func _ready() -> void:
	_nodRoot = Control.new()
	_nodRoot.set_anchors_preset(Control.PRESET_FULL_RECT)
	_nodRoot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nodRoot.theme = Ui.theme()
	add_child(_nodRoot)

	_nodDial = SpeedDial.new()
	_nodDial.max_kmh = 100.0
	_nodDial.position = Vector2(28, 24)
	_nodDial.size = Vector2(150, 150)
	_nodRoot.add_child(_nodDial)
	_nodStats = Ui.text("", 20)
	_nodStats.position = Vector2(30, 182)
	_nodStats.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.2, 0.8))
	_nodStats.add_theme_constant_override("outline_size", 5)
	_nodRoot.add_child(_nodStats)
	_nodDebug = Ui.text("", 15)
	_nodDebug.position = Vector2(30, 290)
	_nodDebug.add_theme_color_override("font_outline_color", Color.BLACK)
	_nodDebug.add_theme_constant_override("outline_size", 4)
	_nodDebug.visible = false
	_nodRoot.add_child(_nodDebug)

	# The first start: the project's load screen (the boot splash) while the mountain builds.
	_nodSplash = ColorRect.new()
	_nodSplash.color = Color.BLACK
	_nodSplash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_nodRoot.add_child(_nodSplash)
	var nodImage := TextureRect.new()
	nodImage.texture = load("res://LuvDGodot.png")
	nodImage.set_anchors_preset(Control.PRESET_FULL_RECT)
	nodImage.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED # native size, as the boot splash shows it
	nodImage.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_nodSplash.add_child(nodImage)
	_nodSplashText = Ui.text("", 18)
	_nodSplashText.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 28)
	_nodSplashText.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_nodSplashText.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nodSplashText.modulate = Color(1, 1, 1, 0.6)
	_nodSplash.add_child(_nodSplashText)
	_nodSplash.visible = false

	_nodLoading = Ui.card(_nodRoot, 0.8)
	var vbxLoading := _nodLoading.get_child(0) as VBoxContainer
	vbxLoading.add_child(Ui.title("SnowTime", 44))
	_nodLoadingText = Ui.text("Building the mountain…", 22)
	_nodLoadingText.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbxLoading.add_child(_nodLoadingText)
	_nodLoading.custom_minimum_size = Vector2(460, 0)

	# The race: the clock and flags at the top, a word on each flag as you pass it.
	_nodRace = Ui.text("", 30)
	_nodRace.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)
	_nodRace.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_nodRace.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nodRace.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.2, 0.8))
	_nodRace.add_theme_constant_override("outline_size", 6)
	_nodRace.visible = false
	_nodRoot.add_child(_nodRace)
	_nodGateFlash = Ui.text("", 34)
	_nodGateFlash.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 120)
	_nodGateFlash.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_nodGateFlash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nodGateFlash.add_theme_constant_override("outline_size", 6)
	_nodGateFlash.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.2, 0.8))
	_nodGateFlash.modulate.a = 0.0
	_nodRoot.add_child(_nodGateFlash)
	_build_finish()

	_build_title()
	_build_menu()
	_build_confirm()
	_nodOptions = OptionsMenu.new()
	_nodOptions.visible = false
	_nodRoot.add_child(_nodOptions)
	_nodOptions.closed.connect(_close_options)
	show_riding(false)


func _build_title() -> void:
	_nodTitle = Ui.card(_nodRoot, 0.62)
	var vbx := _nodTitle.get_child(0) as VBoxContainer
	vbx.add_child(Ui.title("SnowTime", 56))
	var nodSub := Ui.text("Snowboard down a mountain that never ends.", 20)
	nodSub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbx.add_child(nodSub)
	var hbxSeed := HBoxContainer.new()
	hbxSeed.add_theme_constant_override("separation", 10)
	_nodSeedBox = SpinBox.new()
	_nodSeedBox.min_value = 0
	_nodSeedBox.max_value = 99999999
	_nodSeedBox.value = GameSettings.ride_seed
	_nodSeedBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nodSeedBox.value_changed.connect(func(fltValue: float) -> void: GameSettings.ride_seed = int(fltValue))
	hbxSeed.add_child(_nodSeedBox)
	hbxSeed.add_child(Ui.button("Random", func() -> void: _nodSeedBox.value = randi() % 100000))
	vbx.add_child(Ui.row("Play", Ui.options(["Freestyle: the endless mountain", "Slalom: weave round the flags", "Downhill race: between the gates"], GameSettings.play_mode, func(intI: int) -> void:
		GameSettings.play_mode = intI
		_show_course_rows()), 150.0))
	var nodLength := Ui.row("Course", Ui.options(GameSettings.LENGTH_NAMES, GameSettings.course_length, func(intI: int) -> void: GameSettings.course_length = intI), 150.0)
	vbx.add_child(nodLength)
	_nodStyleOptions = Ui.options(GameSettings.SLALOM_STYLE_NAMES, GameSettings.course_style, func(intI: int) -> void: GameSettings.course_style = intI)
	var nodStyle := Ui.row("Turns", _nodStyleOptions, 150.0)
	vbx.add_child(nodStyle)
	_arrCourseRows = [nodLength, nodStyle]
	_show_course_rows()
	vbx.add_child(Ui.row("Mountain", hbxSeed, 150.0))
	vbx.add_child(Ui.row("Slope", Ui.options(["Gentle: long cruising runs", "Steep: proper speed", "Extreme: hold on", "Stylised: as set in mountain.tres"], GameSettings.slope, func(intI: int) -> void: GameSettings.slope = intI), 150.0))
	vbx.add_child(Ui.row("Time of day", Ui.options(GameSettings.TIME_NAMES, GameSettings.time_of_day, func(intI: int) -> void:
		GameSettings.time_of_day = intI
		GameSettings.changed.emit()), 150.0))
	vbx.add_child(Ui.row("Weather", Ui.options(["Clear", "Snowing"], GameSettings.weather, func(intI: int) -> void:
		GameSettings.weather = intI
		GameSettings.changed.emit()), 150.0))
	_nodRide = Ui.button("Ride", func() -> void: ride_pressed.emit(), 60.0)
	vbx.add_child(_nodRide)
	var hbxButtons := HBoxContainer.new()
	hbxButtons.add_theme_constant_override("separation", 12)
	var nodOpt := Ui.button("Options", func() -> void: _open_options(true), 46.0)
	nodOpt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbxButtons.add_child(nodOpt)
	if not OS.has_feature("web"):
		var nodQuit := Ui.button("Quit", func() -> void: get_tree().quit(), 46.0)
		nodQuit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbxButtons.add_child(nodQuit)
	vbx.add_child(hbxButtons)
	vbx.add_child(Ui.text("Lean A / D · Brake S (carves tighter) · W push off, or tuck when moving\nSpace jump · Hold Ctrl to drift · C camera · Esc menu · R restart · N new mountain", 15))
	_nodTitle.custom_minimum_size = Vector2(620, 0)
	# On the left, leaving the right for the rider.
	_nodTitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 48)
	_nodTitle.grow_horizontal = Control.GROW_DIRECTION_END


## The course rows only show for Slalom and the Downhill race; the style names follow the mode.
func _show_course_rows() -> void:
	for nodRow in _arrCourseRows:
		nodRow.visible = GameSettings.is_race()
	if _nodStyleOptions != null:
		for intI in 4:
			_nodStyleOptions.set_item_text(intI, GameSettings.style_name(intI))
		_nodStyleOptions.selected = GameSettings.course_style


func _build_finish() -> void:
	_nodFinish = Ui.card(_nodRoot, 0.8)
	_nodFinish.mouse_filter = Control.MOUSE_FILTER_STOP
	var vbx := _nodFinish.get_child(0) as VBoxContainer
	_nodFinishTitle = Ui.title("Finish!", 40)
	vbx.add_child(_nodFinishTitle)
	var grdStats := GridContainer.new()
	grdStats.columns = 4
	grdStats.add_theme_constant_override("h_separation", 14)
	grdStats.add_theme_constant_override("v_separation", 12)
	vbx.add_child(grdStats)
	for strKey: String in FINISH_STATS:
		grdStats.add_child(Glyph.make(FINISH_STATS[strKey], 34.0))
		var nodValue := Ui.text("", 26)
		nodValue.custom_minimum_size = Vector2(150, 0)
		_dicFinishValues[strKey] = nodValue
		grdStats.add_child(nodValue)
	var hbxButtons := HBoxContainer.new()
	hbxButtons.add_theme_constant_override("separation", 12)
	hbxButtons.alignment = BoxContainer.ALIGNMENT_CENTER
	vbx.add_child(hbxButtons)
	_nodFinishNext = _icon_button(Glyph.Kind.NEXT, "Next mountain", func() -> void: next_mountain_pressed.emit())
	hbxButtons.add_child(_nodFinishNext)
	hbxButtons.add_child(_icon_button(Glyph.Kind.REPLAY, "Again", func() -> void: restart_pressed.emit()))
	hbxButtons.add_child(_icon_button(Glyph.Kind.HOME, "Title", func() -> void: title_pressed.emit()))
	_nodFinish.visible = false
	# Off to the right, so the village stays in view.
	_nodFinish.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 48)
	_nodFinish.grow_horizontal = Control.GROW_DIRECTION_BEGIN


func _icon_button(intKind: int, strText: String, cllPress: Callable) -> Button:
	var nodButton := Ui.button(strText, cllPress, 54.0)
	nodButton.custom_minimum_size.x = 215.0
	var nodIcon := Glyph.make(intKind as Glyph.Kind, 26.0)
	nodIcon.position = Vector2(10, 14)
	nodButton.add_child(nodIcon)
	nodButton.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return nodButton


func show_finish(dicStats: Dictionary) -> void:
	_nodFinishTitle.text = "New best!" if dicStats.get("new_best", false) and dicStats.get("best", -1.0) >= 0.0 else "Finish!"
	_dicFinishValues.total.text = _clock(dicStats.total)
	_dicFinishValues.penalty.text = "+%d s (%d missed)" % [int(dicStats.missed * GameSettings.MISS_PENALTY), dicStats.missed] if dicStats.missed > 0 else "clean"
	_dicFinishValues.gates.text = "%d / %d" % [dicStats.made, dicStats.gates]
	_dicFinishValues.top.text = "%d km/h" % int(dicStats.top_kmh)
	_dicFinishValues.crashes.text = str(dicStats.crashes)
	var fltBest: float = dicStats.get("best", -1.0)
	_dicFinishValues.best.text = _clock(minf(fltBest, dicStats.total)) if fltBest >= 0.0 else "first run"
	_nodFinish.visible = true
	_nodFinish.modulate.a = 0.0
	create_tween().tween_property(_nodFinish, "modulate:a", 1.0, 0.8)
	_nodRace.visible = false
	if _nodMinimap != null:
		_nodMinimap.visible = false
	_focus.call_deferred(_nodFinishNext)


func hide_finish() -> void:
	_nodFinish.visible = false


func is_finish_open() -> bool:
	return _nodFinish.visible


func update_race(nodRace: Race) -> void:
	if nodRace.phase == Race.Phase.FINISHED:
		_nodRace.visible = false
		return
	_nodRace.visible = true
	if nodRace.phase == Race.Phase.READY:
		_nodRace.text = "Push off (W) to start · %d flags" % nodRace.gateArray.size()
		return
	var strText := "%s   ·   %d / %d flags" % [_clock(nodRace.fltTime), nodRace.intMade, nodRace.gateArray.size()]
	if nodRace.intMissed > 0:
		strText += "   ·   +%d s" % int(nodRace.intMissed * GameSettings.MISS_PENALTY)
	var dicGate := nodRace.next_gate()
	if not dicGate.is_empty() and dicGate.side != 0:
		strText += "\n%s" % ("◀ pass left of the red flag" if dicGate.side < 0 else "pass right of the blue flag ▶")
	_nodRace.text = strText


## A word as each flag goes by: made it, or missed it.
func flash_gate(bolMade: bool) -> void:
	_nodGateFlash.text = "✓" if bolMade else "Missed +%d s" % int(GameSettings.MISS_PENALTY)
	_nodGateFlash.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7) if bolMade else Color(1.0, 0.55, 0.45))
	if _tweenFlash != null:
		_tweenFlash.kill()
	_nodGateFlash.modulate.a = 1.0
	_tweenFlash = create_tween()
	_tweenFlash.tween_property(_nodGateFlash, "modulate:a", 0.0, 1.2).set_delay(0.4)


static func _clock(fltSeconds: float) -> String:
	return "%d:%05.2f" % [int(fltSeconds / 60.0), fmod(fltSeconds, 60.0)]


func _build_menu() -> void:
	_nodMenu = Ui.card(_nodRoot, 0.78)
	var vbx := _nodMenu.get_child(0) as VBoxContainer
	vbx.add_child(Ui.title("Paused", 40))
	_nodMenuInfo = Ui.text("", 16)
	_nodMenuInfo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbx.add_child(_nodMenuInfo)
	_nodResume = Ui.button("Resume", func() -> void: resume_pressed.emit(), 52.0)
	vbx.add_child(_nodResume)
	vbx.add_child(Ui.button("Restart this mountain", func() -> void: restart_pressed.emit(), 46.0))
	vbx.add_child(Ui.button("New mountain", func() -> void: new_mountain_pressed.emit(), 46.0))
	vbx.add_child(Ui.button("Options", func() -> void: _open_options(false), 46.0))
	vbx.add_child(Ui.button("Title screen", func() -> void: title_pressed.emit(), 46.0))
	_nodMenu.custom_minimum_size = Vector2(420, 0)
	_nodMenu.visible = false


## The card R brings up, so a stray key can't throw a run away.
func _build_confirm() -> void:
	_nodConfirm = Ui.card(_nodRoot, 0.78)
	var vbx := _nodConfirm.get_child(0) as VBoxContainer
	vbx.add_child(Ui.title("Restart?", 40))
	var nodText := Ui.text("You'll go back to the start and lose this run.", 18)
	nodText.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbx.add_child(nodText)
	_nodKeepRiding = Ui.button("Keep riding", func() -> void: resume_pressed.emit(), 52.0)
	vbx.add_child(_nodKeepRiding)
	vbx.add_child(Ui.button("Restart", func() -> void: restart_pressed.emit(), 46.0))
	_nodConfirm.custom_minimum_size = Vector2(420, 0)
	_nodConfirm.visible = false


## The loading card (over the sky), or with bolSplash the full load screen (first start).
func set_loading(bolOn: bool, strText := "", bolSplash := false) -> void:
	_nodLoading.visible = bolOn and not bolSplash
	_nodSplash.visible = bolOn and bolSplash
	if strText != "":
		_nodLoadingText.text = strText
		_nodSplashText.text = strText


func show_title(bolOn: bool) -> void:
	_nodTitle.visible = bolOn
	_nodSeedBox.value = GameSettings.ride_seed
	if bolOn:
		_focus.call_deferred(_nodRide)


## The race map, in the top right corner (shown while riding).
func add_minimap(nodMap: Minimap) -> void:
	_nodMinimap = nodMap
	_nodRoot.add_child(nodMap)
	var vc2Size := nodMap.custom_minimum_size
	nodMap.anchor_left = 1.0
	nodMap.anchor_right = 1.0
	nodMap.anchor_top = 0.0
	nodMap.anchor_bottom = 0.0
	nodMap.offset_left = -24.0 - vc2Size.x
	nodMap.offset_right = -24.0
	nodMap.offset_top = 24.0
	nodMap.offset_bottom = 24.0 + vc2Size.y
	nodMap.visible = _nodDial.visible


func show_riding(bolOn: bool) -> void:
	_nodDial.visible = bolOn
	if _nodMinimap != null:
		_nodMinimap.visible = bolOn
	_nodRace.visible = _nodRace.visible and bolOn
	if not bolOn:
		_nodFinish.visible = false
	_nodStats.visible = bolOn
	_nodDebug.visible = bolOn and bolDebugVisible


func show_menu(strInfo: String) -> void:
	_nodMenuInfo.text = strInfo
	_nodMenu.visible = true
	_nodOptions.visible = false
	_focus.call_deferred(_nodResume)


func show_confirm() -> void:
	_bolFinishBehind = _nodFinish.visible
	_nodFinish.visible = false
	_nodConfirm.visible = true
	_focus.call_deferred(_nodKeepRiding)


func close_menu() -> void:
	_nodMenu.visible = false
	if _nodConfirm.visible and _bolFinishBehind:
		_nodFinish.visible = true
		_focus.call_deferred(_nodFinishNext)
	_nodConfirm.visible = false
	_nodOptions.visible = false


func is_menu_open() -> bool:
	return _nodMenu.visible or _nodOptions.visible or _nodConfirm.visible


## Esc in the options: back to where they were opened from. True if it did something.
func back() -> bool:
	if _nodOptions.visible:
		_close_options()
		return true
	return false


func _open_options(bolFromTitle: bool) -> void:
	_bolOptionsFromTitle = bolFromTitle
	_nodTitle.visible = false
	_nodMenu.visible = false
	_nodOptions.visible = true


func _close_options() -> void:
	_nodOptions.visible = false
	if _bolOptionsFromTitle:
		show_title(true)
	else:
		_nodMenu.visible = true
		_focus.call_deferred(_nodResume)


func update_ride(nodRider: Snowboarder) -> void:
	_nodDial.kmh = nodRider.fltSpeed * 3.6
	_nodDial.jitter = 0.0
	var strText := "%d km/h\n%s m down · %.1f km ridden" % [int(nodRider.fltSpeed * 3.6), _thousands(int(maxf(nodRider.fltDrop, 0.0))), nodRider.fltDistance / 1000.0]
	if nodRider.fltLongestAir >= 0.5:
		strText += "\nBest air %.1f s" % nodRider.fltLongestAir
	_nodStats.text = strText
	_nodDebug.visible = bolDebugVisible


func set_debug(strText: String) -> void:
	_nodDebug.text = strText


func _focus(nodControl: Control) -> void:
	if is_instance_valid(nodControl) and nodControl.is_inside_tree() and nodControl.is_visible_in_tree():
		nodControl.grab_focus()


static func _thousands(intValue: int) -> String:
	var strDigits := str(intValue)
	var strOut := ""
	while strDigits.length() > 3:
		strOut = "," + strDigits.substr(strDigits.length() - 3) + strOut
		strDigits = strDigits.substr(0, strDigits.length() - 3)
	return strDigits + strOut
