class_name Icons
extends RefCounted
## Icons rasterized from the embedded SVG set (same names as the main game).

const D := preload("res://scripts/icons_data.gd")
static var _cache := {}


static func tex(name: String, px := 64) -> Texture2D:
	var k := "%s/%d" % [name, px]
	if _cache.has(k):
		return _cache[k]
	var svg: String = D.SVG.get(name, D.SVG["circle"])
	var img := Image.new()
	img.load_svg_from_string(svg, px / 24.0)
	var t := ImageTexture.create_from_image(img)
	_cache[k] = t
	return t


static func has(name: String) -> bool:
	return D.SVG.has(name)
