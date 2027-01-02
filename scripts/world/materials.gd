# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Shared, cached materials. One soft, bright look for the whole town (0.9.63): smooth painted
## surfaces, gentle sunlight, no ink outlines and no grain, in the spirit of a life-sim.
##
## The graphics level (0 Low to 3 Ultra) is set with set_quality(). Every level uses the same
## surface shader (SIMS_SURFACE with SIMS_LIGHT). The levels differ in the lights and the post effects
## (shadows, reflections, glow, multisampling), which world.gd sets.
extends RefCounted

static var _cache := {}
static var quality := 1
static var _wet := -1.0


## The one surface of the town (0.9.63): smooth paint and skin in true colours. There are no outlines
## and no grain. The mesh colour (COLOR) carries the colour of each part.
const SIMS_SURFACE := """
shader_type spatial;
uniform vec4 albedo : source_color = vec4(1.0);
// Rain: surfaces that face the sky turn darker and glossy (0 = dry, 1 = soaked)
uniform float wet = 0.0;
// The world normal, used for the sky light on the shaded side (see SIMS_LIGHT)
varying vec3 wnor;
void vertex() {
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float puddle = wet * clamp(wnor.y, 0.0, 1.0);
	ALBEDO = albedo.rgb * COLOR.rgb * mix(1.0, 0.8, puddle);
	// Mostly matte paint, with a soft gloss only where it is wet (0.9.94: was roughness 0.6 and specular 0.4)
	ROUGHNESS = mix(0.78, 0.2, puddle);
	SPECULAR = 0.28;
}
"""

## The light of the look, added to every surface shader: a wide soft edge from the sun, sky light on
## the shaded side (not black), a warm bounce from the lawn, and a faint sheen on smooth surfaces.
const SIMS_LIGHT := """
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.35) / 1.35, 0.0, 1.0);
	float lit = wrap * wrap * (3.0 - 2.0 * wrap) * ATTENUATION;
	// Sky light comes from above (cool and bright), a warm bounce from the lawn below. It is not
	// blocked by the sun's shadow, so cast shadows stay soft.
	float up = clamp(wnor.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 fill_col = mix(vec3(0.86, 0.80, 0.70), vec3(0.74, 0.86, 1.0), up);
	// The sun is the main light of the surface, so a sunlit wall and its shaded side differ in value (0.9.94)
	DIFFUSE_LIGHT += lit * LIGHT_COLOR * 1.9 / PI + fill_col * 0.30 * (1.0 - wrap) * LIGHT_COLOR;
	vec3 h = normalize(LIGHT + VIEW);
	float sheen = pow(clamp(dot(NORMAL, h), 0.0, 1.0), 24.0) * 0.1;
	SPECULAR_LIGHT += sheen * lit * LIGHT_COLOR / PI;
}
"""


## Window glass on the houses. The mesh colour is the glass (darker at the foot, paler at the
## top, like sky in a pane). Its alpha is a number from 0 to 1 that differs from window to
## window: as night falls, the windows with the lowest numbers light up first.
## Lit by SIMS_LIGHT (see window_panes()): until 0.9.74 it used Godot's default lighting, so the glass
## did not match the walls around it. METALLIC is 0 now, because a metal takes no diffuse light.
const WINDOW_SHADER := """
shader_type spatial;
uniform float night = 0.0;
varying vec3 wnor;
void vertex() {
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float on = step(COLOR.a + 0.02, night * 0.55);
	vec3 warm = vec3(1.0, 0.74, 0.42);
	ALBEDO = mix(COLOR.rgb, warm, on * 0.6);
	EMISSION = warm * on * 1.3;
	ROUGHNESS = 0.12;
	METALLIC = 0.0;
	SPECULAR = 0.7;
}
"""

## Tree crowns: a ball of leaves made lumpy, lighter on top and darker underneath, with patches of
## light and dark green, moving a little in the wind. Lit by SIMS_LIGHT (see canopy()).
const CANOPY_SHADER := """
shader_type spatial;
uniform vec4 albedo : source_color = vec4(0.36, 0.68, 0.31, 1.0);
uniform float sway = 1.0;
varying vec3 wpos;
varying vec3 wnor;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lump = sin(w.x * 2.3 + w.y * 1.7) * sin(w.z * 2.1 - w.y * 1.3);
	VERTEX += NORMAL * lump * 0.2 * length(VERTEX);
	VERTEX.x += sin(TIME * 1.3 + w.x * 0.5 + w.z * 0.3) * 0.05 * sway;
	VERTEX.z += cos(TIME * 0.9 + w.x * 0.4) * 0.04 * sway;
	wpos = w;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float leaves = sin(wpos.x * 3.1 + wpos.y * 2.3) * sin(wpos.z * 2.9 - wpos.y * 1.9);
	float top = wnor.y * 0.5 + 0.5;
	ALBEDO = albedo.rgb * COLOR.rgb * (1.0 + leaves * 0.13) * mix(0.66, 1.12, top);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
"""


## Sets the graphics level for every material: 0 Low, 1 Medium, 2 High, 3 Ultra. Since 0.9.63 every
## level uses the same surface; the level changes the lights and the post effects (world.gd) instead.
static func set_quality(q: int) -> void:
	quality = clampi(q, 0, 3)
	if _cache.has("canopy"):
		var cm: ShaderMaterial = _cache["canopy"]
		cm.set_shader_parameter("sway", 0.0 if quality == 0 else 1.0)


## A painted surface of one colour. The outline flag is still accepted by the callers, but since 0.9.63
## the town has no ink outlines, so it has no effect.
static func toon(c: Color, outline: bool = false) -> Material:
	var key := "t%s" % c.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = _sims()
	m.set_shader_parameter("albedo", c)
	_cache[key] = m
	return m


## The city's chunks: the same surface, painted white so the mesh colours show.
static func facade() -> ShaderMaterial:
	if _cache.has("facade"):
		return _cache["facade"]
	var m := ShaderMaterial.new()
	m.shader = _sims()
	m.set_shader_parameter("albedo", Color.WHITE)
	m.set_shader_parameter("wet", maxf(_wet, 0.0))
	_cache["facade"] = m
	return m


## White surface that takes its colours from the mesh (merged meshes). The outline flag has no effect (0.9.63).
static func vertex_colored(outline: bool) -> Material:
	var key := "vc"
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = _sims()
	m.set_shader_parameter("albedo", Color.WHITE)
	_cache[key] = m
	return m


## The surface shader with its light, compiled once.
static func _sims() -> Shader:
	return _shader(SIMS_SURFACE + SIMS_LIGHT)


## The glass of the house windows (see WINDOW_SHADER). One material for the whole city.
static func window_panes() -> ShaderMaterial:
	if _cache.has("panes"):
		return _cache["panes"]
	var m := ShaderMaterial.new()
	m.shader = _shader(WINDOW_SHADER + SIMS_LIGHT)
	_cache["panes"] = m
	return m


## Tree crowns (see CANOPY_SHADER). The mesh or the instance gives each crown its green.
static func canopy() -> ShaderMaterial:
	if _cache.has("canopy"):
		return _cache["canopy"]
	var m := ShaderMaterial.new()
	m.shader = _shader(CANOPY_SHADER + SIMS_LIGHT)
	m.set_shader_parameter("albedo", Color.WHITE)
	m.set_shader_parameter("sway", 0.0 if quality == 0 else 1.0)
	_cache["canopy"] = m
	return m


## 0 by day, 1 at night: the house windows light up as it grows.
static func set_night(n: float) -> void:
	window_panes().set_shader_parameter("night", n)


## 0 dry, 1 soaked: the city's streets and roofs, and the town's roads, turn dark and glossy.
static func set_wet(w: float) -> void:
	if absf(w - _wet) < 0.02:
		return
	_wet = w
	var city: ShaderMaterial = vertex_colored(false)
	city.set_shader_parameter("wet", w)
	facade().set_shader_parameter("wet", w)
	asphalt().roughness = lerpf(0.9, 0.3, w)


static func _shader(code: String) -> Shader:
	var key := "shader:" + str(code.hash())
	if _cache.has(key):
		return _cache[key]
	var sh := Shader.new()
	sh.code = code
	_cache[key] = sh
	return sh


static func flat(c: Color) -> StandardMaterial3D:
	var key := "f%s" % c.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cache[key] = m
	return m


static func water(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 0.1
	m.roughness = 0.15
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Window glass: see-through, with a faint blue tint from the mesh colour. Both faces show,
## so the glass can be seen from inside a room too.
static func glass() -> Material:
	var key := "glass"
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.0, 1.0, 1.0, 0.3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.08
	m.metallic = 0.0
	_cache[key] = m
	return m


## Procedural textures (generated at start-up, no image files needed).
static func _noise_tex(noise: FastNoiseLite, c0: Color, c1: Color, size: int = 512, normal: bool = false) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = noise
	if normal:
		t.as_normal_map = true
		t.bump_strength = 6.0
	else:
		var g := Gradient.new()
		g.set_color(0, c0)
		g.set_color(1, c1)
		t.color_ramp = g
	return t


static func _textured(key: String, noise: FastNoiseLite, c0: Color, c1: Color, meters: float, bumpy: bool) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _noise_tex(noise, c0, c1)
	# Wrapped diffuse, not toon: the toon bands made the house walls look cut out, unlike the soft look
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.roughness = 0.9
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / meters
	if bumpy:
		m.normal_enabled = true
		m.normal_texture = _noise_tex(noise, c0, c1, 512, true)
	_cache[key] = m
	return m


## The lawn: a procedural shader (0.9.52) with patches of light and dark green at two sizes, and
## fine blade streaks that fade with distance so they do not shimmer far away. It is lit by the
## shared look (SIMS_LIGHT), so the grass and the buildings share the same light.
static func grass() -> Material:
	return shader_mat(GRASS_SHADER + SIMS_LIGHT)


const GRASS_SHADER := """
shader_type spatial;
// Lawns in a softer green: saturated, not neon (0.9.94)
uniform vec4 dark_grass : source_color = vec4(0.30, 0.50, 0.25, 1.0);
uniform vec4 light_grass : source_color = vec4(0.56, 0.74, 0.43, 1.0);
varying vec3 wpos;
varying vec3 wnor;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 p = wpos.xz;
	// Patches of brighter and darker grass, a large and a small pattern
	float patch = vnoise(p * 0.05) * 0.6 + vnoise(p * 0.21) * 0.4;
	vec3 base = mix(dark_grass.rgb, light_grass.rgb, smoothstep(0.25, 0.8, patch));
	// Blade streaks: two crossing sets of thin lines, bent a little by noise so they are not a regular grid
	float bend = vnoise(p * 0.7) * 6.0;
	float s1 = sin((p.x + p.y * 0.35) * 11.0 + bend);
	float s2 = sin((p.y - p.x * 0.25) * 14.0 + bend * 0.7);
	float near = 1.0 - smoothstep(60.0, 140.0, -VERTEX.z);
	float streak = (s1 * s2 * 0.5 + 0.5) * near;
	// The speckle is one hash per 2.2 cm. Beyond a few metres a cell is smaller than a pixel, and the pixels
	// then sparkle as the camera moves (QA round 6), so the speckle fades out where it would alias.
	float speck_fade = 1.0 - smoothstep(0.25, 0.6, fwidth(p.x * 45.0));
	float speck = hash(floor(p * 45.0)) * 0.1 * near * speck_fade;
	ALBEDO = base * (0.86 + 0.2 * streak + speck);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
"""


static func cobbles() -> StandardMaterial3D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = 0.045
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	return _textured("cobbles", n, Color("#8E877A"), Color("#DCD5C6"), 4.0, true)


static func asphalt() -> StandardMaterial3D:
	var n := FastNoiseLite.new()
	n.frequency = 0.2
	n.fractal_octaves = 3
	return _textured("asphalt", n, Color("#8F8C86"), Color("#B5B1A9"), 3.0, false)


static func hedge() -> StandardMaterial3D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = 0.08
	return _textured("hedge", n, Color("#2E6A2B"), Color("#58994A"), 2.0, true)


static func planks(c: Color) -> StandardMaterial3D:
	var key := "planks" + c.to_html()
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_VALUE
	n.frequency = 0.02
	n.fractal_octaves = 2
	var m := _textured(key, n, c.darkened(0.12), c.lightened(0.06), 3.0, false)
	m.uv1_scale = Vector3(1.0 / 0.3, 1.0 / 30.0, 1.0 / 0.3)   # long vertical boards
	return m


static func shader_mat(code: String) -> ShaderMaterial:
	if _cache.has(code):
		return _cache[code]
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	_cache[code] = m
	return m


## The old-town square and street: the cobblestones lit by the shared look (see COBBLE_SHADER).
static func cobble_surface() -> ShaderMaterial:
	return shader_mat(COBBLE_SHADER + SIMS_LIGHT)


const FLAG_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform vec3 field_color = vec3(0.0, 0.416, 0.655);
uniform vec3 cross_color = vec3(0.996, 0.8, 0.008);
void vertex() {
	float t = TIME * 3.2;
	float free_end = UV.x;
	VERTEX.z += (sin(UV.x * 7.0 - t) * 0.12 + sin(UV.y * 4.0 + t * 0.6) * 0.03) * free_end;
	VERTEX.y += sin(UV.x * 5.0 - t * 1.1) * 0.03 * free_end;
}
void fragment() {
	float x = UV.x * 16.0;
	float y = UV.y * 10.0;
	bool on_cross = (x > 5.0 && x < 7.0) || (y > 4.0 && y < 6.0);
	vec3 c = on_cross ? cross_color : field_color;
	ALBEDO = pow(c, vec3(2.2));
	ROUGHNESS = 0.8;
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 deep = vec3(0.16, 0.45, 0.75);
uniform vec3 light = vec3(0.55, 0.82, 0.95);
uniform float speed = 1.0;
uniform float wave = 0.08;
varying vec3 wpos;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(w.x * 0.8 + TIME * speed * 1.5) * wave + cos(w.z * 0.9 + TIME * speed) * wave;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// Three sine waves running in different directions. Their slopes tilt the surface normal,
	// so the sun catches the ripples and the sky is reflected more at grazing angles.
	float t = TIME * speed;
	vec2 p = wpos.xz;
	float a1 = p.x * 1.7 + t * 1.1;
	float a2 = p.y * 1.3 - t * 0.9 + p.x * 0.4;
	float a3 = p.x * 0.6 + p.y * 2.3 + t * 1.6;
	float h = 0.5 * sin(a1) + 0.35 * sin(a2) + 0.15 * sin(a3);
	float dx = 0.5 * 1.7 * cos(a1) + 0.35 * 0.4 * cos(a2) + 0.15 * 0.6 * cos(a3);
	float dz = 0.35 * 1.3 * cos(a2) + 0.15 * 2.3 * cos(a3);
	vec3 n_world = normalize(vec3(-dx * 0.25, 1.0, -dz * 0.25));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	vec3 view_dir = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(NORMAL, view_dir), 0.0, 1.0), 3.0);
	// Small bright glints where two ripples line up
	float glint = pow(max(0.0, sin(p.x * 5.0 + t * 2.0) * sin(p.y * 4.3 - t * 1.7)), 10.0);
	vec3 body = mix(deep, light, clamp(0.4 + 0.25 * h, 0.0, 1.0));
	vec3 sky = vec3(0.74, 0.87, 0.97);
	vec3 col = mix(body, sky, clamp(0.06 + fres * 0.9, 0.0, 1.0));
	ALBEDO = pow(col, vec3(2.2));
	EMISSION = vec3(glint * 0.5);
	ROUGHNESS = 0.07;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	ALPHA = clamp(0.84 + fres * 0.15, 0.0, 1.0);
}
"""


## Old-town cobblestones ("gatsten", like Haga in Göteborg): rows of rounded
## granite setts in grey, warm and bluish tones, with dark joints.
## Use cobble_surface(), which adds the shared light (SIMS_LIGHT) to this shader.
const COBBLE_SHADER := """
shader_type spatial;
uniform vec2 stone = vec2(0.26, 0.17);
varying vec3 wpos;
varying vec3 wnor;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	// Far away the stones would shimmer (moire): past about 14 m the cobbles fade to their average colour and flat normal (0.9.94)
	float far = smoothstep(6.0, 22.0, length(VERTEX));
	vec2 p = wpos.xz / stone;
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5 + hash(vec2(row, 7.0)) * 0.3;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float h = hash(cell);
	vec2 d = min(f, 1.0 - f) * stone;
	float edge = min(d.x, d.y);
	float rounded = smoothstep(0.006, 0.03, edge);
	vec3 grey = vec3(0.30, 0.30, 0.31);
	vec3 warm = vec3(0.40, 0.34, 0.28);
	vec3 blue = vec3(0.26, 0.29, 0.34);
	vec3 base = mix(grey, warm, h);
	base = mix(base, blue, step(0.72, hash(cell + 3.7)) * 0.8);
	base *= 0.85 + 0.3 * hash(cell + 9.1);
	// A faint speck only: the per-pixel speckle at this size shimmered like sparkles when the camera moved (0.9.94)
	float speck = hash(floor(wpos.xz * 90.0)) * 0.02;
	vec3 joint = vec3(0.07, 0.065, 0.06);
	ALBEDO = mix(mix(joint, base + speck, rounded), vec3(0.36, 0.33, 0.30), far);
	vec2 c = (f - 0.5) * 2.0;
	// A restrained bump: the stones read as shapes, not as a sparkling texture (0.9.94)
	NORMAL_MAP = mix(normalize(vec3(c.x * 0.25 * (1.0 - rounded * 0.6), c.y * 0.25 * (1.0 - rounded * 0.6), 1.0)) * 0.5 + 0.5, vec3(0.5, 0.5, 1.0), far);
	ROUGHNESS = mix(1.0, 0.75, rounded);
}
"""
