class_name Sprites
extends RefCounted
## Building and lot sprites. Uses art/buildings/<id>.png when it exists (rendered by the
## Blender pipeline), otherwise a generated placeholder block (Defs.BLOCK_STYLE).

static var _cache := {}


static func get_texture(id: String, size := 1) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var path := "res://art/buildings/%s.png" % id
	var tex: Texture2D
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		var style: Array = Defs.BLOCK_STYLE.get(id.get_slice("_", 0), [0.7, 10, Color(0.6, 0.5, 0.4), Color(0.5, 0.4, 0.3)])
		var roof: Color = style[3]
		if id.begins_with("workshop_"):
			roof = _recipe_color(id.get_slice("_", 1))
		tex = ImageTexture.create_from_image(TileArt.block(size, style[0], style[1], style[2], roof))
	_cache[id] = tex
	return tex


static func _recipe_color(rid: String) -> Color:
	return {"pottery": Color(0.75, 0.42, 0.25), "cloth": Color(0.4, 0.5, 0.75), "tools": Color(0.45, 0.45, 0.45),
		"bronze": Color(0.78, 0.55, 0.25), "weapons": Color(0.55, 0.2, 0.2), "luxuries": Color(0.65, 0.35, 0.7)}.get(rid, Color(0.5, 0.4, 0.3))


## Sprite id for a developed zone tile, or "" for flat lots.
static func lot_sprite(w: World, i: int) -> String:
	var lv := w.level[i]
	if lv == 0:
		return ""
	match w.zone[i]:
		World.Zone.HOUSING:
			return ["hut", "house", "manor"][lv - 1]
		World.Zone.WORKSHOP:
			return "workshop_" + String(Defs.RECIPES.keys()[maxi(0, w.recipe[i] - 1)])
		World.Zone.MARKET:
			return "market"
	return ""
