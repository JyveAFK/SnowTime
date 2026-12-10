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
var _nodOptions: OptionsMenu
var _nodRide: Button
var _nodResume: Button
var _nodSeedBox: SpinBox
var _bolOptionsFromTitle := false
var _nodRoot: Control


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

	_build_title()
	_build_menu()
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
	vbx.add_child(Ui.row("Mountain", hbxSeed, 150.0))
	vbx.add_child(Ui.row("Slope", Ui.options(["Gentle: long cruising runs", "Steep: proper speed", "Extreme: hold on", "Stylised: as set in mountain.tres"], GameSettings.slope, func(intI: int) -> void: GameSettings.slope = intI), 150.0))
	vbx.add_child(Ui.row("Trees", Ui.options(["Sparse: open snowfields", "Forest: tree runs", "Dense forest: weave through", "Stylised: as set in mountain.tres"], GameSettings.trees, func(intI: int) -> void: GameSettings.trees = intI), 150.0))
	vbx.add_child(Ui.row("Tree style", Ui.options(GameSettings.TREE_STYLE_NAMES, GameSettings.tree_style, func(intI: int) -> void: GameSettings.tree_style = intI), 150.0))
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
	vbx.add_child(Ui.text("Lean A / D · Brake S or Space (carves tighter) · W push off, or tuck when moving\nHold Ctrl to drift · C camera · Esc menu · R restart · N new mountain", 15))
	_nodTitle.custom_minimum_size = Vector2(620, 0)
	# On the left, leaving the right for the rider.
	_nodTitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 48)
	_nodTitle.grow_horizontal = Control.GROW_DIRECTION_END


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


func show_riding(bolOn: bool) -> void:
	_nodDial.visible = bolOn
	_nodStats.visible = bolOn
	_nodDebug.visible = bolOn and bolDebugVisible


func show_menu(strInfo: String) -> void:
	_nodMenuInfo.text = strInfo
	_nodMenu.visible = true
	_nodOptions.visible = false
	_focus.call_deferred(_nodResume)


func close_menu() -> void:
	_nodMenu.visible = false
	_nodOptions.visible = false


func is_menu_open() -> bool:
	return _nodMenu.visible or _nodOptions.visible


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
