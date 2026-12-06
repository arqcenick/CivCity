class_name MapCamera
extends Camera2D
## Pan: WASD / arrows / right- or middle-drag. Zoom: mouse wheel, toward the cursor.

signal zoom_changed(z: float)

const PAN_SPEED := 900.0  # screen pixels per second
const MIN_ZOOM := 0.03
const MAX_ZOOM := 3.0
const WHEEL_STEP := 1.15

var bounds := Rect2()
var _dragging := false


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1
	if dir != Vector2.ZERO:
		position = (position + dir.normalized() * PAN_SPEED * delta / zoom.x).clamp(bounds.position, bounds.end)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE or event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(WHEEL_STEP, event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(1.0 / WHEEL_STEP, event.position)
	elif event is InputEventMouseMotion and _dragging:
		position = (position - event.relative / zoom.x).clamp(bounds.position, bounds.end)
	elif event is InputEventMagnifyGesture:  # trackpad pinch
		zoom_at(event.factor, event.position)


## Zooms while keeping the world point under screen_pos fixed.
func zoom_at(factor: float, screen_pos: Vector2) -> void:
	var off := screen_pos - get_viewport_rect().size / 2.0
	var world_pt := position + off / zoom.x
	set_zoom_level(zoom.x * factor)
	position = (world_pt - off / zoom.x).clamp(bounds.position, bounds.end)


func set_zoom_level(z: float) -> void:
	z = clampf(z, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(z, z)
	zoom_changed.emit(z)
