class_name M3Look
extends RefCounted
## Shared materials so the M3 props match the M2 characters: stylized grain plus a warm/cool
## Fresnel rim (adventurer shader), and a translucent rim-lit spirit look. Materials are cached
## per colour so every frog, ram or ghost of the same look shares one material.

const TOON := preload("res://m2/adventurer.gdshader")
const SPIRIT := preload("res://m3/spirit.gdshader")

static var _cache := {}

static func toon(color: Color) -> ShaderMaterial:
	var key := "toon:%s" % color.to_html()
	if not _cache.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = TOON
		mat.set_shader_parameter("base_color", color)
		_cache[key] = mat
	return _cache[key]

static func spirit(body: Color, rim: Color, strength: float = 1.6) -> ShaderMaterial:
	var key := "spirit:%s:%s:%.2f" % [body.to_html(), rim.to_html(), strength]
	if not _cache.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = SPIRIT
		mat.set_shader_parameter("body_color", body)
		mat.set_shader_parameter("rim_color", rim)
		mat.set_shader_parameter("rim_strength", strength)
		_cache[key] = mat
	return _cache[key]
