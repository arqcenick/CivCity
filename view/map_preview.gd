class_name MapPreview
extends Node2D
## Highlights the tiles a tool would act on: green where it works, red where it doesn't.

var layer: TileMapLayer
var cells: Array[Vector2i] = []
var ok: Array[bool] = []
var radius_at := Vector2i(-1, -1)  # building preview: coverage circle centre
var radius := 0


func show_cells(c: Array[Vector2i], valid: Array[bool], r_at := Vector2i(-1, -1), r := 0) -> void:
	cells = c
	ok = valid
	radius_at = r_at
	radius = r
	queue_redraw()


func clear() -> void:
	show_cells([], [])


func _draw() -> void:
	var hx := TileArt.TILE.x / 2.0
	var hy := TileArt.TILE.y / 2.0
	for k in cells.size():
		var p := layer.map_to_local(cells[k])
		var col := Color(0.3, 1.0, 0.4, 0.35) if ok[k] else Color(1.0, 0.25, 0.2, 0.4)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -hy), p + Vector2(hx, 0), p + Vector2(0, hy), p + Vector2(-hx, 0)]), col)
	if radius > 0:
		# Coverage radius: a circle in tile space is an ellipse on screen.
		var pts := PackedVector2Array()
		for k in 49:
			var a := TAU * k / 48.0
			var t := Vector2(radius_at) + Vector2(cos(a), sin(a)) * (radius + 0.5)
			pts.append(layer.map_to_local(Vector2i.ZERO) + Vector2((t.x - t.y) * hx, (t.x + t.y) * hy))
		draw_polyline(pts, Color(1, 1, 1, 0.8), 2.0)
