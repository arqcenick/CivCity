class_name SiteMarkers
extends Node2D
## Marks the start site (gold), rival town sites (red) and off-map links (cyan).
## Radius is divided by zoom so markers keep the same size on screen.

var world: World
var layer: TileMapLayer
var zoom := 1.0


func _draw() -> void:
	var r := 6.0 / zoom
	_mark(world.start_site, Color(1, 0.85, 0.2), r)
	for s in world.rival_sites:
		_mark(s, Color(0.9, 0.2, 0.2), r)
	for link in world.edge_links:
		_mark(link.pos, Color(0.3, 0.9, 0.95), r)


func _mark(cell: Vector2i, color: Color, r: float) -> void:
	var p := layer.map_to_local(cell)
	draw_circle(p, r * 1.4, Color.BLACK)
	draw_circle(p, r, color)
