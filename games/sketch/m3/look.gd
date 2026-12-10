class_name M3Look
extends RefCounted
## Shared materials so the M3 props match the M2 characters: stylized grain plus a warm/cool
## Fresnel rim (adventurer shader), and a translucent rim-lit spirit look.

const TOON := preload("res://m2/adventurer.gdshader")
const SPIRIT := preload("res://m3/spirit.gdshader")

static func toon(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TOON
	mat.set_shader_parameter("base_color", color)
	return mat

static func spirit(body: Color, rim: Color, strength: float = 1.6) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SPIRIT
	mat.set_shader_parameter("body_color", body)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("rim_strength", strength)
	return mat
