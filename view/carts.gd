class_name Carts
extends Node2D
## Porters' carts: one marker per goods flow of the last tick, walking its route.

const TRIP_SECONDS := 2.5
const MAX_CARTS := 40
const GOOD_COLORS := {"food": Color(0.95, 0.85, 0.3), "wood": Color(0.55, 0.38, 0.2), "stone": Color(0.75, 0.75, 0.72),
	"tools": Color(0.6, 0.65, 0.75)}

var layer: TileMapLayer
var trips: Array = []  # [points: PackedVector2Array, color, t]


func set_flows(g: Game) -> void:
	trips.clear()
	for f in g.flows:
		if trips.size() >= MAX_CARTS or f.amount < 1.0:
			continue
		var r := g.routes.between(g.settlements[f.from], g.settlements[f.to])
		var path: Array = r.path
		if path.size() < 2:
			continue
		var pts := PackedVector2Array()
		var from_a: bool = r.a == g.settlements[f.from].center
		for k in path.size():
			pts.append(layer.map_to_local(path[k if from_a else path.size() - 1 - k]))
		trips.append([pts, GOOD_COLORS.get(f.good, Color(0.8, 0.5, 0.8)), 0.0])


func _process(delta: float) -> void:
	if trips.is_empty():
		return
	for t in trips:
		t[2] = minf(t[2] + delta / TRIP_SECONDS, 1.0)
	queue_redraw()


func _draw() -> void:
	for t in trips:
		var pts: PackedVector2Array = t[0]
		var f: float = t[2] * (pts.size() - 1)
		var k := mini(int(f), pts.size() - 2)
		var p := pts[k].lerp(pts[k + 1], f - k) + Vector2(0, -4)
		draw_rect(Rect2(p - Vector2(5, 3), Vector2(10, 6)), Color(0.35, 0.24, 0.14))
		draw_rect(Rect2(p - Vector2(3, 6), Vector2(6, 4)), t[1])
