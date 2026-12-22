extends CanvasLayer

## Minimal Phase 1 safe-area preview overlay so Android testers can tap to jump
## between all 5 districts and inspect the sunset shaders. Replaced in Phase 4.

@export var camera_path: NodePath

var _cam: PreviewCamera = null
var _label: Label = null


func _ready() -> void:
	_cam = get_node_or_null(camera_path) as PreviewCamera
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win_size: Vector2i = DisplayServer.window_get_size()
	var pad_left: float = maxf(16.0, float(safe.position.x) + 12.0)
	var pad_top: float = maxf(16.0, float(safe.position.y) + 12.0)
	if win_size.x <= 0:
		pad_left = 16.0
		pad_top = 16.0

	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(pad_left, pad_top)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.05, 0.16, 0.58)
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_left = 14
	style.corner_radius_bottom_right = 14
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	_label = Label.new()
	_label.text = "VICE BAY · Phase 1"
	_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.86))
	_label.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_label)

	var btn: Button = Button.new()
	btn.text = "Next District Vista"
	btn.pressed.connect(_on_next_vista_pressed)
	vbox.add_child(btn)


func _on_next_vista_pressed() -> void:
	if _cam != null and _label != null:
		var vista_name: String = _cam.cycle_vista()
		_label.text = "VICE BAY · %s" % vista_name
