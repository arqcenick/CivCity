class_name SiteMarkers
extends Node2D
## Settlement names (constant size on screen) and the unclaimed rival sites and off-map links.

var game: Game
var layer: TileMapLayer
var zoom := 1.0


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var s := 1.0 / zoom
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for link in game.world.edge_links:
		_dot(link.pos, Color(0.3, 0.9, 0.95), 5.0 * s)
	for site in game.world.rival_sites:
		if game.settlement_at(site) == null:
			_dot(site, Color(0.9, 0.2, 0.2), 5.0 * s)
	for e in game.events:
		if e.kind == "raid" and game.tick - e.tick <= 3:
			_dot(e.pos + Vector2i(2, -2), Color(1.0, 0.15, 0.1), 9.0 * s)
	for st in game.settlements:
		if st.abandoned:
			continue
		var p := layer.map_to_local(st.center) + Vector2(0, -40)
		var text := "%s (%s, %d)" % [st.name, Defs.TIER_NAMES[st.tier], int(st.pop)]
		draw_set_transform(p, 0.0, Vector2(s, s))
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_rect(Rect2(-w / 2 - 4, -14, w + 8, 19), Color(0, 0, 0, 0.55))
		draw_string(font, Vector2(-w / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, game.polities[st.polity].color)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _dot(cell: Vector2i, color: Color, r: float) -> void:
	var p := layer.map_to_local(cell)
	draw_circle(p, r * 1.4, Color.BLACK)
	draw_circle(p, r, color)
