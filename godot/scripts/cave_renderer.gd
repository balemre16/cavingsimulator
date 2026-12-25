class_name CaveRenderer
extends Node2D

## 1:1 GDScript port of src/renderer.js — camera, parallax cave background,
## tiles via PixelArt, SRT ropes / Takılgeç traverses, dynamic headlamp
## lighting (multiplicative lightmap in a nested SubViewport), particles,
## world-space interaction tag, corner minimap and full survey map.
## Self-contained: _ready() builds the whole dual-layer node tree, so
## Main.tscn only drops one CaveRenderer inside the 384x216 SubViewport.

const C = preload("res://scripts/constants.gd")

const VIEW_W: int = CaveConstants.VIEW_W
const VIEW_H: int = CaveConstants.VIEW_H
const TS: int = CaveConstants.TILE_SIZE

# Particle kinds: colors, speed, upward bias, gravity, life range, px size.
const PARTICLE_DEFS: Dictionary = {
	"dust": {"colors": ["#9aa5b5", "#6e7b94", "#c8d2de"], "speed": 26.0, "up": -18.0, "grav": 30.0, "life_min": 0.35, "life_max": 0.7, "size": 2.0},
	"splash": {"colors": ["#84e3f2", "#2a85a8", "#dff2ff"], "speed": 42.0, "up": -42.0, "grav": 150.0, "life_min": 0.25, "life_max": 0.55, "size": 2.0},
	"spark": {"colors": ["#4de1d6", "#c4fff9", "#f5b942"], "speed": 34.0, "up": -22.0, "grav": 12.0, "life_min": 0.4, "life_max": 0.9, "size": 2.0},
	"scan": {"colors": ["#4de1d6", "#35e0b0", "#ffffff"], "speed": 60.0, "up": -10.0, "grav": -6.0, "life_min": 0.5, "life_max": 1.1, "size": 2.0},
}

var _world: Dictionary = {}
var _player: Dictionary = {}
var _time: float = 0.0
var _camera: Vector2 = Vector2.ZERO
var _camera_init: bool = false
var _player_pos: Vector2 = Vector2.ZERO

var _particles: Array = []
var _drop_state: Dictionary = {}

var _world_node: Node2D = null
var _light_vp: SubViewport = null
var _light_node: Node2D = null
var _light_overlay: TextureRect = null
var _hud_overlay_node: Node2D = null

var _glow_tex: ImageTexture = null
var _font: Font = null


class _WorldLayer extends Node2D:
	var parent_renderer: Variant = null

	func _draw() -> void:
		if parent_renderer != null:
			parent_renderer._draw_world(self)


class _LightLayer extends Node2D:
	var parent_renderer: Variant = null

	func _draw() -> void:
		if parent_renderer != null:
			parent_renderer._draw_light(self)


class _OverlayLayer extends Node2D:
	var parent_renderer: Variant = null

	func _draw() -> void:
		if parent_renderer != null:
			parent_renderer._draw_overlay(self)


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_glow_tex = _make_glow_texture()

	_world_node = _WorldLayer.new()
	_world_node.parent_renderer = self
	add_child(_world_node)

	_light_vp = SubViewport.new()
	_light_vp.size = Vector2i(VIEW_W, VIEW_H)
	_light_vp.transparent_bg = false
	_light_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_light_vp)

	_light_node = _LightLayer.new()
	_light_node.parent_renderer = self
	_light_vp.add_child(_light_node)

	_light_overlay = TextureRect.new()
	_light_overlay.position = Vector2.ZERO
	_light_overlay.size = Vector2(VIEW_W, VIEW_H)
	_light_overlay.custom_minimum_size = Vector2(VIEW_W, VIEW_H)
	_light_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_light_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	_light_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light_overlay.texture = _light_vp.get_texture()
	var mul_mat := CanvasItemMaterial.new()
	mul_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_light_overlay.material = mul_mat
	add_child(_light_overlay)

	_hud_overlay_node = _OverlayLayer.new()
	_hud_overlay_node.parent_renderer = self
	add_child(_hud_overlay_node)


# 128x128 smooth radial falloff texture, generated once and stamped with
# draw_texture_rect + modulate for every soft light in the lightmap.
static func _make_glow_texture() -> ImageTexture:
	var n: int = 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var half: float = float(n) * 0.5
	for y in range(n):
		for x in range(n):
			var dx: float = (float(x) + 0.5 - half) / half
			var dy: float = (float(y) + 0.5 - half) / half
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func _hash2(a: int, b: int) -> int:
	return ((a * 73856093) ^ (b * 19349663)) & 0xFFFFFFFF


static func _f(d: Dictionary, camel: String, snake: String, fallback: float) -> float:
	if d.has(camel):
		return float(d[camel])
	if d.has(snake):
		return float(d[snake])
	return fallback


static func _pal(key: String) -> Color:
	return CaveConstants.PALETTE[key]


# ---- public API called by main.gd (WP-G3B) ----

func set_state(world: Dictionary, player: Dictionary, elapsed_time: float, dt: float) -> void:
	_world = world
	_player = player
	_time = elapsed_time
	var step: float = clampf(dt, 0.0, 0.05) if dt > 0.0 else 0.016
	_player_pos = _update_camera(world, player, step)
	_update_particles(step)
	_update_drops(world, step)
	if _world_node != null:
		_world_node.position = -_camera
		_world_node.queue_redraw()
	if _light_node != null:
		_light_node.queue_redraw()
	if _hud_overlay_node != null:
		_hud_overlay_node.queue_redraw()


func spawn_particles(x: float, y: float, kind: String, count: int) -> void:
	var def: Dictionary = PARTICLE_DEFS.get(kind, PARTICLE_DEFS["dust"])
	var colors: Array = def["colors"]
	var n: int = clampi(count, 1, 60)
	for i in range(n):
		var ang: float = randf() * TAU
		var sp: float = float(def["speed"]) * (0.3 + randf() * 0.9)
		_particles.append({
			"x": x, "y": y,
			"vx": cos(ang) * sp,
			"vy": sin(ang) * sp * 0.6 + float(def["up"]) * (0.4 + randf() * 0.6),
			"grav": float(def["grav"]),
			"life": 0.0,
			"max_life": lerpf(float(def["life_min"]), float(def["life_max"]), randf()),
			"size": float(def["size"]),
			"color": Color(str(colors[i % colors.size()])),
			"kind": kind,
		})
	if _particles.size() > 320:
		_particles = _particles.slice(_particles.size() - 320)


func get_camera_pos() -> Vector2:
	return _camera


# ---- camera ----

func _update_camera(world: Dictionary, player: Dictionary, dt: float) -> Vector2:
	var pos: Vector2 = SRTPhysics.get_player_world_pos(world, player)
	var cols: int = int(world.get("cols", C.MAP_COLS)) if not world.is_empty() else C.MAP_COLS
	var rows: int = int(world.get("rows", C.MAP_ROWS)) if not world.is_empty() else C.MAP_ROWS
	var max_x: float = maxf(0.0, float(cols * TS - VIEW_W))
	var max_y: float = maxf(0.0, float(rows * TS - VIEW_H))
	var facing: int = -1 if int(player.get("facing", 1)) == -1 else 1
	var tx: float = clampf(pos.x - float(VIEW_W) * 0.5 + float(facing * 20), 0.0, max_x)
	var ty: float = clampf(pos.y - float(VIEW_H) * 0.5, 0.0, max_y)
	if not _camera_init:
		_camera = Vector2(tx, ty)
		_camera_init = true
	else:
		var k: float = 1.0 - exp(-6.0 * maxf(0.0, dt))
		_camera.x += (tx - _camera.x) * k
		_camera.y += (ty - _camera.y) * k
	_camera.x = clampf(roundf(_camera.x), 0.0, max_x)
	_camera.y = clampf(roundf(_camera.y), 0.0, max_y)
	return pos


func _visible_tile_range() -> Rect2i:
	var cols: int = int(_world.get("cols", C.MAP_COLS)) if not _world.is_empty() else C.MAP_COLS
	var rows: int = int(_world.get("rows", C.MAP_ROWS)) if not _world.is_empty() else C.MAP_ROWS
	var col0: int = maxi(0, int(floor(_camera.x / float(TS))) - 1)
	var col1: int = mini(cols - 1, int(floor((_camera.x + float(VIEW_W)) / float(TS))) + 1)
	var row0: int = maxi(0, int(floor(_camera.y / float(TS))) - 1)
	var row1: int = mini(rows - 1, int(floor((_camera.y + float(VIEW_H)) / float(TS))) + 1)
	return Rect2i(col0, row0, col1 - col0 + 1, row1 - row0 + 1)


# ---- particles (world space) ----

func _update_particles(dt: float) -> void:
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		var life: float = float(p["life"]) + dt
		p["life"] = life
		if life >= float(p["max_life"]):
			_particles.remove_at(i)
			continue
		p["vy"] = float(p["vy"]) + float(p["grav"]) * dt
		p["x"] = float(p["x"]) + float(p["vx"]) * dt
		p["y"] = float(p["y"]) + float(p["vy"]) * dt
		p["vx"] = float(p["vx"]) * maxf(0.0, 1.0 - 0.6 * dt)
		_particles[i] = p


func _draw_particles(canvas: CanvasItem) -> void:
	for p_v in _particles:
		var p: Dictionary = p_v
		var fade: float = clampf(1.0 - float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var col: Color = p["color"]
		col.a = fade
		var s: float = float(p["size"])
		var px: float = roundf(float(p["x"]) - s * 0.5)
		var py: float = roundf(float(p["y"]) - s * 0.5)
		canvas.draw_rect(Rect2(px, py, s, s), col)
		if str(p["kind"]) == "scan":
			canvas.draw_rect(Rect2(roundf(float(p["x"])), roundf(float(p["y"])), 1.0, 1.0), Color(1.0, 1.0, 1.0, fade))


# ---- ambient water drops ----

func _is_solid_or_water(world: Dictionary, px: float, py: float) -> bool:
	var id: int = CaveData.get_tile_at(world, int(floor(px / float(TS))), int(floor(py / float(TS))))
	return id == C.Tile.ROCK or id == C.Tile.FLOWSTONE or id == C.Tile.RUB_ROCK or id == C.Tile.WATER


func _update_drops(world: Dictionary, dt: float) -> void:
	if world.is_empty() or not world.has("ambient_drops"):
		return
	var drops: Array = world["ambient_drops"]
	for i in range(drops.size()):
		var d: Dictionary = drops[i]
		var dx: float = float(d["x"])
		var dy: float = float(d["y"])
		var phase: float = float(d.get("phase", 0.0))
		var st: Dictionary = _drop_state.get(i, {})
		if st.is_empty():
			st = {"y": dy, "wait": phase * 2.0}
		if dx < _camera.x - 40.0 or dx > _camera.x + float(VIEW_W) + 40.0 \
				or dy < _camera.y - 80.0 or dy > _camera.y + float(VIEW_H) + 80.0:
			_drop_state[i] = st
			continue
		if float(st["wait"]) > 0.0:
			st["wait"] = float(st["wait"]) - dt
			_drop_state[i] = st
			continue
		var fall_speed: float = float(d.get("speed", 24.0)) * 3.2
		var ny: float = float(st["y"]) + fall_speed * dt
		st["y"] = ny
		if _is_solid_or_water(world, dx, ny + 2.0) or ny > dy + 320.0:
			spawn_particles(dx, minf(ny, dy + 320.0), "splash", 3)
			st["y"] = dy
			st["wait"] = 0.4 + phase * 1.6 + randf() * 0.5
		_drop_state[i] = st


func _draw_drops(canvas: CanvasItem) -> void:
	if _world.is_empty() or not _world.has("ambient_drops"):
		return
	var drops: Array = _world["ambient_drops"]
	for i in range(drops.size()):
		var d: Dictionary = drops[i]
		var dx: float = float(d["x"])
		var dy: float = float(d["y"])
		var st: Dictionary = _drop_state.get(i, {})
		if st.is_empty():
			continue
		if dx < _camera.x - 40.0 or dx > _camera.x + float(VIEW_W) + 40.0 \
				or dy < _camera.y - 80.0 or dy > _camera.y + float(VIEW_H) + 80.0:
			continue
		var sx: float = roundf(dx)
		if float(st["wait"]) > 0.0:
			if float(st["wait"]) <= 0.3:
				canvas.draw_rect(Rect2(sx, roundf(dy), 2.0, 2.0), Color("#84e3f2"))
			continue
		var sy: float = roundf(float(st["y"]))
		canvas.draw_rect(Rect2(sx, sy, 2.0, 3.0), Color("#2a85a8"))
		canvas.draw_rect(Rect2(sx, sy, 1.0, 1.0), Color("#84e3f2"))


# ---- world layer (drawn in world coords; node position is -camera) ----

func _draw_world(canvas: CanvasItem) -> void:
	if _world.is_empty() or _player.is_empty():
		return
	_draw_parallax(canvas)
	var rng: Rect2i = _visible_tile_range()
	for row in range(rng.position.y, rng.position.y + rng.size.y):
		for col in range(rng.position.x, rng.position.x + rng.size.x):
			PixelArt.draw_tile(canvas, _world, col, row, float(col * TS), float(row * TS), _time)
	_draw_ropes(canvas)
	_draw_traverses(canvas)
	_draw_boats(canvas)
	_draw_surveys(canvas)
	_draw_particles(canvas)
	PixelArt.draw_caver(canvas, _player, _time)
	_draw_drops(canvas)
	_draw_cowstail(canvas)


func _draw_parallax(canvas: CanvasItem) -> void:
	var cam: Vector2 = _camera
	var view: Rect2 = Rect2(cam, Vector2(VIEW_W, VIEW_H))
	canvas.draw_rect(view, _pal("bgDark"))
	canvas.draw_rect(view, _pal("bgCaveFar"))
	var zone: Dictionary = CaveData.get_zone_at(_world, _player_pos.x, _player_pos.y)
	if not zone.is_empty() and zone.has("ambient_color"):
		var tint: Color = zone["ambient_color"]
		tint.a = 0.35
		canvas.draw_rect(view, tint)
	var layer_factors: Array = [0.25, 0.5]
	var layer_spacings: Array = [96, 64]
	var layer_colors: Array = [_pal("bgCaveFar"), _pal("bgCaveMid")]
	var layer_alphas: Array = [0.9, 0.55]
	var layer_seeds: Array = [11, 37]
	for li in range(layer_factors.size()):
		var factor: float = float(layer_factors[li])
		var spacing: float = float(layer_spacings[li])
		var col: Color = layer_colors[li]
		col.a = float(layer_alphas[li])
		var seed_v: int = int(layer_seeds[li])
		var off: float = fmod(-_camera.x * factor, spacing)
		if off > 0.0:
			off -= spacing
		var sx: float = off - spacing
		while sx < float(VIEW_W) + spacing:
			var idx: int = int(roundf((sx + _camera.x * factor) / spacing))
			var h: int = _hash2(idx, seed_v)
			var wdt: float = float(18 + (h % 26))
			var top_h: float = float(30 + (h % 60))
			var bot_h: float = float(20 + ((h >> 5) % 50))
			var px: float = roundf(sx) + cam.x
			canvas.draw_rect(Rect2(px, cam.y, wdt, top_h), col)
			canvas.draw_rect(Rect2(px + 3.0, cam.y, maxf(4.0, wdt - 6.0), top_h + 8.0), col)
			canvas.draw_rect(Rect2(px, cam.y + float(VIEW_H) - bot_h, wdt, bot_h), col)
			canvas.draw_rect(Rect2(px + 3.0, cam.y + float(VIEW_H) - bot_h - 8.0, maxf(4.0, wdt - 6.0), bot_h + 8.0), col)
			sx += spacing
	var stal_col: Color = _pal("bgCaveMid")
	stal_col.a = 0.25
	var off2: float = fmod(-_camera.x * 0.15, 48.0)
	if off2 > 0.0:
		off2 -= 48.0
	var sx2: float = off2 - 48.0
	while sx2 < float(VIEW_W) + 48.0:
		var idx2: int = int(roundf((sx2 + _camera.x * 0.15) / 48.0))
		var hh: float = float(14 + (_hash2(idx2, 91) % 26))
		var bx: float = roundf(sx2) + cam.x
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(bx, cam.y), Vector2(bx + 10.0, cam.y), Vector2(bx + 5.0, cam.y + hh),
		]), stal_col)
		sx2 += 48.0


static func _polyline(canvas: CanvasItem, pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	canvas.draw_polyline(pts, color, width)


static func _offset_pts(pts: PackedVector2Array, off: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	for i in range(pts.size()):
		out[i] = pts[i] + off
	return out


func _find_anchor_by_id(world: Dictionary, anchor_id: Variant) -> Dictionary:
	if not world.has("ropes"):
		return {}
	var ropes: Array = world["ropes"]
	for r_v in ropes:
		var rope: Dictionary = r_v
		var anchors: Array = rope.get("anchors", [])
		for a_v in anchors:
			var anchor: Dictionary = a_v
			if str(anchor.get("id", "")) == str(anchor_id):
				return anchor
	return {}


func _is_nearby_anchor(player: Dictionary, anchor: Dictionary) -> bool:
	if anchor.is_empty():
		return false
	var aid: String = str(anchor.get("id", ""))
	if str(player.get("cowstail_anchor_id", "")) == aid and aid != "":
		return true
	var man: Variant = player.get("active_maneuver", null)
	if man is Dictionary and str(man.get("anchor_id", "")) == aid:
		return true
	var ni: Variant = player.get("nearby_interactable", null)
	if ni is Dictionary:
		var obj: Variant = ni.get("obj", null)
		if obj is Dictionary and str(obj.get("id", "")) == aid and aid != "":
			return true
	return false


func _any_anchor_visible(anchors: Array) -> bool:
	for a_v in anchors:
		var a: Dictionary = a_v
		var ax: float = float(a.get("x", 0.0))
		var ay: float = float(a.get("y", 0.0))
		if ax >= _camera.x - 80.0 and ax <= _camera.x + float(VIEW_W) + 80.0 \
				and ay >= _camera.y - 80.0 and ay <= _camera.y + float(VIEW_H) + 80.0:
			return true
	return false


func _draw_ropes(canvas: CanvasItem) -> void:
	if not _world.has("ropes"):
		return
	var ropes: Array = _world["ropes"]
	for r_v in ropes:
		var rope: Dictionary = r_v
		var anchors: Array = rope.get("anchors", [])
		if anchors.is_empty() or not _any_anchor_visible(anchors):
			continue
		if not bool(rope.get("rigged", true)):
			# Dashed faint guide below the pitch-head anchor (unrigged rope).
			var head: Dictionary = anchors[0]
			var hx: float = roundf(float(head.get("x", 0.0)))
			var y0: float = roundf(float(head.get("y", 0.0)) + 10.0)
			var y1: float = roundf(float(head.get("y", 0.0)) + 58.0)
			var dash_col: Color = _pal("ropeShadow")
			dash_col.a = 0.38
			var yy: float = y0
			while yy < y1:
				canvas.draw_line(Vector2(hx, yy), Vector2(hx, minf(yy + 4.0, y1)), dash_col, 2.0)
				yy += 8.0
		else:
			var pts: PackedVector2Array = SRTPhysics.get_rope_geometry(_world, rope, _player)
			if pts.size() < 2:
				pts = PackedVector2Array()
				for a_v in anchors:
					var a: Dictionary = a_v
					pts.append(Vector2(float(a.get("x", 0.0)), float(a.get("y", 0.0))))
			var damaged: bool = rope.has("integrity") and float(rope["integrity"]) < 60.0
			_polyline(canvas, _offset_pts(pts, Vector2(1.0, 1.0)), _pal("ropeShadow"), 2.0)
			if damaged:
				for si in range(pts.size() - 1):
					var seg_col: Color = _pal("ropeFray") if si % 2 == 0 else _pal("ropeMain")
					_polyline(canvas, PackedVector2Array([pts[si], pts[si + 1]]), seg_col, 2.0)
			else:
				_polyline(canvas, pts, _pal("ropeMain"), 2.0)
			if pts.size() >= 2:
				var hi: Color = Color("#fffbe8")
				hi.a = 0.6
				_polyline(canvas, _offset_pts(pts, Vector2(0.0, -1.0)), hi, 1.0)
			# Rebelay bolt payı: extended U-shaped slack loop under each rebelay bolt.
			for ai in range(anchors.size()):
				var ranchor: Dictionary = anchors[ai]
				if str(ranchor.get("type", "")) != C.ANCHOR_REBELAY:
					continue
				var lax: float = float(ranchor.get("x", 0.0))
				var lay: float = float(ranchor.get("y", 0.0))
				var lstart: Vector2 = Vector2(lax, lay - 14.0)
				if ai > 0:
					var lprev: Dictionary = anchors[ai - 1]
					var lprev_pos: Vector2 = Vector2(float(lprev.get("x", 0.0)), float(lprev.get("y", 0.0)))
					var ldir: Vector2 = Vector2(lax, lay) - lprev_pos
					var llen: float = ldir.length()
					if llen > 0.001:
						lstart = Vector2(lax, lay) - ldir / llen * 14.0
				var loop_pts: PackedVector2Array = PackedVector2Array([
					lstart,
					Vector2(lax - 6.0, lay + 4.0),
					Vector2(lax - 7.0, lay + 9.0),
					Vector2(lax - 6.0, lay + 14.0),
					Vector2(lax - 4.0, lay + 18.0),
					Vector2(lax + 2.0, lay + 20.0),
					Vector2(lax + 5.0, lay + 18.0),
					Vector2(lax + 6.0, lay + 16.0),
					Vector2(lax + 4.0, lay + 9.0),
					Vector2(lax, lay + 2.0),
				])
				var loop_main: Color = _pal("ropeFray") if damaged else _pal("ropeMain")
				_polyline(canvas, _offset_pts(loop_pts, Vector2(1.0, 1.0)), _pal("ropeShadow"), 2.0)
				_polyline(canvas, loop_pts, loop_main, 2.0)
				var loop_hi: Color = Color("#fffbe8")
				loop_hi.a = 0.6
				_polyline(canvas, _offset_pts(loop_pts, Vector2(0.0, -1.0)), loop_hi, 1.0)
		for a_v in anchors:
			var anchor: Dictionary = a_v
			PixelArt.draw_anchor(canvas, anchor, _is_nearby_anchor(_player, anchor), _time)


func _draw_cowstail(canvas: CanvasItem) -> void:
	var cid: String = str(_player.get("cowstail_anchor_id", ""))
	if cid == "":
		return
	var ca: Dictionary = _find_anchor_by_id(_world, cid)
	if ca.is_empty():
		return
	var hx: float = _player_pos.x
	var hy: float = _player_pos.y + 2.0
	var cax: float = float(ca.get("x", 0.0))
	var cay: float = float(ca.get("y", 0.0))
	var mx: float = (hx + cax) * 0.5
	var my: float = maxf(hy, cay) + 6.0
	var pts: PackedVector2Array = PackedVector2Array([Vector2(hx, hy), Vector2(mx, my), Vector2(cax, cay)])
	_polyline(canvas, pts, _pal("gearOrange"), 2.0)
	var cy_col: Color = _pal("gearCyan")
	cy_col.a = 0.75
	_polyline(canvas, _offset_pts(pts, Vector2(0.0, -1.0)), cy_col, 1.0)


func _draw_traverses(canvas: CanvasItem) -> void:
	if not _world.has("traverses"):
		return
	var traverses: Array = _world["traverses"]
	for t_v in traverses:
		var trav: Dictionary = t_v
		var anchors: Array = trav.get("anchors", [])
		if anchors.size() < 2 or not _any_anchor_visible(anchors):
			continue
		for si in range(anchors.size() - 1):
			var pts: PackedVector2Array = PackedVector2Array()
			for k in range(13):
				pts.append(CaveData.get_traverse_point_at(trav, si, float(k) / 12.0))
			_polyline(canvas, _offset_pts(pts, Vector2(1.0, 1.0)), Color("#6c8c99"), 2.0)
			_polyline(canvas, pts, Color("#d8e8ec"), 2.0)
		for a_v in anchors:
			var anchor: Dictionary = a_v
			PixelArt.draw_anchor(canvas, anchor, _is_nearby_anchor(_player, anchor), _time)


func _draw_boats(canvas: CanvasItem) -> void:
	if not _world.has("boats"):
		return
	var boats: Array = _world["boats"]
	var pid: String = str(_player.get("boat_id", ""))
	for b_v in boats:
		var boat: Dictionary = b_v
		var bx: float = _f(boat, "x", "x", float(boat.get("spawn_x", boat.get("spawnX", 0.0))))
		var by: float = _f(boat, "surfaceY", "surface_y", float(boat.get("y", 0.0)))
		if not boat.has("x") and not boat.has("spawn_x") and not boat.has("spawnX"):
			continue
		if bx < _camera.x - 60.0 or bx > _camera.x + float(VIEW_W) + 60.0 \
				or by < _camera.y - 60.0 or by > _camera.y + float(VIEW_H) + 60.0:
			continue
		var occupied: bool = pid != "" and pid == str(boat.get("id", ""))
		PixelArt.draw_boat(canvas, boat, occupied, _time)


func _draw_surveys(canvas: CanvasItem) -> void:
	if not _world.has("surveys"):
		return
	var surveys: Array = _world["surveys"]
	for s_v in surveys:
		var s: Dictionary = s_v
		var sx: float = float(s.get("x", 0.0))
		var sy: float = float(s.get("y", 0.0))
		if sx < _camera.x - 40.0 or sx > _camera.x + float(VIEW_W) + 40.0 \
				or sy < _camera.y - 40.0 or sy > _camera.y + float(VIEW_H) + 40.0:
			continue
		PixelArt.draw_survey_station(canvas, s, _time)


# ---- light layer (screen coords inside the nested SubViewport) ----
# Multiplied over the world: dark ambient fill everywhere, bright tinted
# radial stamps where light carves through. Matches the JS destination-out
# carving + 'lighter' tint pass closely enough at this resolution.

func _stamp(canvas: CanvasItem, center: Vector2, radius: float, tint: Color, strength: float) -> void:
	if radius <= 0.0 or strength <= 0.0 or _glow_tex == null:
		return
	var mod: Color = Color(tint.r, tint.g, tint.b, clampf(strength, 0.0, 1.0))
	canvas.draw_texture_rect(_glow_tex, Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)), false, mod)


static func _lamp_preset(player: Dictionary) -> Dictionary:
	var mode: String = str(player.get("lamp_mode", player.get("lampMode", C.LAMP_HIGH)))
	if mode == C.LAMP_LOW:
		return {"radius": 34.0, "cone_len": 95.0, "half_angle": 0.42, "cone_alpha": 0.95}
	if mode == C.LAMP_SPOT:
		return {"radius": 26.0, "cone_len": 215.0, "half_angle": 0.24, "cone_alpha": 0.98}
	if mode == C.LAMP_OFF:
		return {"radius": 24.0, "cone_len": 0.0, "half_angle": 0.0, "cone_alpha": 0.0}
	return {"radius": 44.0, "cone_len": 148.0, "half_angle": 0.50, "cone_alpha": 0.97}


static func _cone_angle(player: Dictionary) -> float:
	var facing: int = -1 if int(player.get("facing", 1)) == -1 else 1
	var base: float = 0.0 if facing > 0 else PI
	var state: String = str(player.get("state", C.STATE_GROUND))
	var tilt: float = 0.06
	if state == C.STATE_RAPPEL_STOP:
		tilt = 0.22
	elif state == C.STATE_ASCEND_FROG:
		tilt = -0.18
	return base + tilt if facing > 0 else base - tilt


func _stamp_cone(canvas: CanvasItem, origin: Vector2, angle: float, length: float, half_angle: float, tint: Color, strength: float) -> void:
	if length <= 0.0 or strength <= 0.0:
		return
	# Soft sector fan: concentric stepped translucent polygons shrinking
	# toward the apex layering up like the JS radial cone gradient.
	var steps: int = 6
	for si in range(steps, 0, -1):
		var frac: float = float(si) / float(steps)
		var r_len: float = length * frac
		var fade: float = 1.0 - frac
		var a: float = strength * (0.10 + 0.16 * fade)
		var fan: PackedVector2Array = PackedVector2Array()
		fan.append(origin)
		var arc_steps: int = 10
		for k in range(arc_steps + 1):
			var ang: float = angle - half_angle + (2.0 * half_angle) * float(k) / float(arc_steps)
			fan.append(origin + Vector2(cos(ang), sin(ang)) * r_len)
		canvas.draw_colored_polygon(fan, Color(tint.r, tint.g, tint.b, clampf(a, 0.0, 1.0)))
	# Axis stamps widen the beam core and soften the rim.
	var dir_v: Vector2 = Vector2(cos(angle), sin(angle))
	for k in range(1, 8):
		var frac2: float = float(k) / 8.0
		var center: Vector2 = origin + dir_v * (length * frac2)
		var rad: float = length * (0.16 + 0.30 * frac2)
		_stamp(canvas, center, rad, tint, strength * 0.30 * (1.0 - frac2 * 0.65))


func _draw_light(canvas: CanvasItem) -> void:
	canvas.draw_rect(Rect2(0.0, 0.0, float(VIEW_W), float(VIEW_H)), Color(0.09, 0.10, 0.14, 1.0))
	if _world.is_empty() or _player.is_empty():
		return
	var rng: Rect2i = _visible_tile_range()
	for row in range(rng.position.y, rng.position.y + rng.size.y):
		for col in range(rng.position.x, rng.position.x + rng.size.x):
			var tile_id: int = CaveData.get_tile_at(_world, col, row)
			var sx: float = float(col * TS + 8) - _camera.x
			var sy: float = float(row * TS + 8) - _camera.y
			if tile_id == C.Tile.ENTRANCE_LIGHT:
				_stamp(canvas, Vector2(sx, sy), 72.0, Color(0.75, 0.90, 1.0), 0.85)
			elif tile_id == C.Tile.CRYSTAL:
				var pulse: float = 0.65 + 0.25 * sin(_time * 2.2 + float(col) * 0.7 + float(row))
				_stamp(canvas, Vector2(sx, sy), 38.0, Color(0.30, 0.92, 0.85), pulse)
				_stamp(canvas, Vector2(sx, sy), 20.0, Color(0.30, 0.92, 0.85), 0.08)
			elif tile_id == C.Tile.BIVOUAC:
				_stamp(canvas, Vector2(sx, sy), 46.0, Color(1.0, 0.62, 0.30), 0.8)
	if _world.has("camps"):
		var camps: Array = _world["camps"]
		for ci in range(camps.size()):
			var camp: Dictionary = camps[ci]
			var csx: float = float(camp.get("x", 0.0)) - _camera.x
			var csy: float = float(camp.get("y", 0.0)) - _camera.y
			if csx < -80.0 or csx > float(VIEW_W) + 80.0 or csy < -80.0 or csy > float(VIEW_H) + 80.0:
				continue
			var flick: float = 0.72 + 0.18 * sin(_time * 9.3 + float(ci) * 2.1) * sin(_time * 3.7 + float(ci))
			_stamp(canvas, Vector2(csx, csy), 58.0, Color(1.0, 0.62, 0.30), flick)
	if _world.has("surveys"):
		var surveys: Array = _world["surveys"]
		for si in range(surveys.size()):
			var survey: Dictionary = surveys[si]
			var ssx: float = float(survey.get("x", 0.0)) - _camera.x
			var ssy: float = float(survey.get("y", 0.0)) - _camera.y - 6.0
			if ssx < -40.0 or ssx > float(VIEW_W) + 40.0 or ssy < -40.0 or ssy > float(VIEW_H) + 40.0:
				continue
			var scanned: bool = bool(survey.get("scanned", false))
			var sp: float = 0.4 if scanned else 0.55 + 0.25 * sin(_time * 3.2 + float(si))
			var tint: Color = Color(0.30, 0.92, 0.85) if scanned else Color(1.0, 0.82, 0.35)
			_stamp(canvas, Vector2(ssx, ssy), 27.0, tint, sp)
	_draw_headlamp(canvas)


func _draw_headlamp(canvas: CanvasItem) -> void:
	var battery_pct: float = clampf(float(_player.get("battery", 100.0)) / 100.0, 0.0, 1.0)
	var dim: float = 0.34 + 0.66 * pow(battery_pct, 0.72)
	if battery_pct < 0.25 and battery_pct > 0.0:
		dim *= 0.90 + 0.10 * sin(_time * 14.0) * sin(_time * 5.1)
	var facing: int = -1 if int(_player.get("facing", 1)) == -1 else 1
	var ox: float = _player_pos.x + float(facing * 4) - _camera.x
	var oy: float = _player_pos.y - 6.0 - _camera.y
	var origin: Vector2 = Vector2(ox, oy)
	var dead: bool = float(_player.get("battery", 100.0)) <= 0.0
	var preset: Dictionary = _lamp_preset(_player)
	var angle: float = _cone_angle(_player)
	var low_batt: bool = battery_pct < 0.25 and battery_pct > 0.0
	var warm: Color = Color(1.0, 0.76, 0.45) if low_batt else Color(1.0, 0.90, 0.68)
	if dead:
		var ef: float = 0.82 + 0.18 * sin(_time * 23.0) * sin(_time * 7.3)
		_stamp(canvas, origin, 32.0, warm, 0.75 * ef)
		_stamp_cone(canvas, origin, angle, 65.0, 0.42, warm, 0.7 * ef)
	elif str(_player.get("lamp_mode", _player.get("lampMode", C.LAMP_HIGH))) == C.LAMP_OFF:
		_stamp(canvas, origin, float(preset["radius"]), warm, 0.45)
	else:
		_stamp(canvas, origin, maxf(10.0, float(preset["radius"]) * dim), warm, 0.92 * dim)
		_stamp_cone(canvas, origin, angle, float(preset["cone_len"]) * dim, float(preset["half_angle"]), warm, float(preset["cone_alpha"]) * dim)


# ---- overlay layer (screen coords, drawn over the lightmap, un-darkened) ----

func _draw_overlay(canvas: CanvasItem) -> void:
	if _world.is_empty() or _player.is_empty():
		return
	_draw_interact_tag(canvas)
	_draw_minimap(canvas)


static func _default_tag_text(interactable: Dictionary) -> String:
	if not interactable.is_empty() and interactable.has("hint") and str(interactable["hint"]) != "":
		return str(interactable["hint"])
	var kind: String = str(interactable.get("kind", ""))
	if kind == "survey":
		return "[E] Ölçüm Yap"
	if kind == "anchor":
		return "[E] Y-Belay Kur"
	if kind == "camp":
		return "[E] Kampta Dinlen (Pil Yenile)"
	if kind == "boat":
		return "[E] Şişme Bota Bin"
	if kind == "traverse":
		return "[R] Takılgeçe Bağlan"
	if kind == "rope":
		return "[R] İpe Bağlan"
	return "[E] Etkileşim"


func _draw_interact_tag(canvas: CanvasItem) -> void:
	var ni: Variant = _player.get("nearby_interactable", null)
	if not (ni is Dictionary) or ni.is_empty():
		return
	var state: String = str(_player.get("state", C.STATE_GROUND))
	if state == C.STATE_MANEUVER:
		return
	var kind: String = str(ni.get("kind", ""))
	# On a vertical rope the duplicate tag hides, except Takılgeç entry.
	if (state == C.STATE_RAPPEL_STOP or state == C.STATE_ASCEND_FROG) and kind != "traverse":
		return
	# In the boat, suppress the duplicate tag except the shore-exit hint.
	if state == C.STATE_BOAT:
		var boat_text: String = _default_tag_text(ni)
		if not (kind == "boat" and boat_text.contains("Bottan İn")):
			return
	# On a Takılgeç only a nearby vertical rope / anchor keeps the tag.
	if state == C.STATE_TRAVERSE and kind != "rope" and kind != "anchor":
		return
	var text: String = ""
	if state == C.STATE_TRAVERSE and kind == "rope":
		text = "[R] Dikey İpe Geç"
	elif (state == C.STATE_RAPPEL_STOP or state == C.STATE_ASCEND_FROG) and kind == "traverse":
		text = "[E] Takılgeçe Geç (Yatay Hat)"
	else:
		text = _default_tag_text(ni)
	if text == "":
		return
	var pos_x: float = _player_pos.x
	var pos_y: float = _player_pos.y
	var obj: Variant = ni.get("obj", null)
	if obj is Dictionary and obj.has("x") and obj.has("y"):
		pos_x = float(obj["x"])
		pos_y = float(obj["y"])
	var font: Font = _font if _font != null else ThemeDB.fallback_font
	var sx: float = pos_x - _camera.x
	var sy: float = pos_y - _camera.y - 26.0
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8).x
	var pad_x: float = 6.0
	var h: float = 14.0
	var w: float = tw + pad_x * 2.0
	var x: float = clampf(roundf(sx - w * 0.5), 2.0, maxf(2.0, float(VIEW_W) - w - 2.0))
	var y: float = clampf(roundf(sy - h * 0.5), 2.0, maxf(2.0, float(VIEW_H) - h - 2.0))
	var is_rope_key: bool = text.begins_with("[R]")
	var border: Color = Color("#f5b942") if is_rope_key else Color("#4de1d6")
	var text_col: Color = Color("#ffe29a") if is_rope_key else Color("#d9fffb")
	canvas.draw_rect(Rect2(x, y, w, h), Color(0.031, 0.047, 0.078, 0.92))
	canvas.draw_rect(Rect2(x + 0.5, y + 0.5, w - 1.0, h - 1.0), border, false, 1.0)
	canvas.draw_string(font, Vector2(x + pad_x, y + h * 0.5 + 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, text_col)
	canvas.draw_line(Vector2(x + w * 0.5, y + h), Vector2(roundf(sx), roundf(pos_y - _camera.y - 6.0)), border, 1.0)


static func _explored_at(world: Dictionary, col: int, row: int) -> bool:
	if not world.has("explored"):
		return false
	var explored: Array = world["explored"]
	if row < 0 or row >= explored.size():
		return false
	var erow: Variant = explored[row]
	if erow is PackedByteArray:
		var er: PackedByteArray = erow
		return col >= 0 and col < er.size() and er[col] != 0
	if erow is Array:
		var ea: Array = erow
		return col >= 0 and col < ea.size() and bool(ea[col])
	return false


func _draw_minimap(canvas: CanvasItem) -> void:
	var mw: float = 74.0
	var mh: float = 58.0
	var mx: float = float(VIEW_W) - mw - 6.0
	var my: float = 6.0
	var inner_x: float = mx + 2.0
	var inner_y: float = my + 2.0
	var map_w: float = mw - 4.0
	var map_h: float = mh - 4.0
	canvas.draw_rect(Rect2(mx, my, mw, mh), Color(0.024, 0.039, 0.071, 0.82))
	canvas.draw_rect(Rect2(mx + 0.5, my + 0.5, mw - 1.0, mh - 1.0), Color("#2e3b56"), false, 1.0)
	var cols: int = int(_world.get("cols", C.MAP_COLS))
	var rows: int = int(_world.get("rows", C.MAP_ROWS))
	var step: int = 2
	var cells_x: int = int(ceil(float(cols) / float(step)))
	var cells_y: int = int(ceil(float(rows) / float(step)))
	var ox: float = inner_x + float(int(floor((map_w - float(cells_x)) * 0.5)))
	var oy: float = inner_y + float(int(floor((map_h - float(cells_y)) * 0.5)))
	var rock_col: Color = Color("#3a4254")
	var pass_col: Color = Color("#5b718f")
	var r: int = 0
	while r < rows:
		var c: int = 0
		while c < cols:
			var explored_any: bool = false
			var solid_any: bool = false
			for dr in range(step):
				for dc in range(step):
					var rr: int = r + dr
					var cc: int = c + dc
					if rr < rows and cc < cols and _explored_at(_world, cc, rr):
						explored_any = true
						var tid: int = CaveData.get_tile_at(_world, cc, rr)
						if tid == C.Tile.ROCK or tid == C.Tile.FLOWSTONE or tid == C.Tile.RUB_ROCK:
							solid_any = true
			if explored_any:
				canvas.draw_rect(Rect2(ox + float(c) / float(step), oy + float(r) / float(step), 1.0, 1.0), rock_col if solid_any else pass_col)
			c += step
		r += step
	var to_map := func(wx: float, wy: float) -> Vector2:
		return Vector2(ox + (wx / float(cols * TS)) * float(cells_x), oy + (wy / float(rows * TS)) * float(cells_y))
	if _world.has("ropes"):
		var ropes: Array = _world["ropes"]
		for r_v in ropes:
			var rope: Dictionary = r_v
			if not bool(rope.get("rigged", false)):
				continue
			var anchors: Array = rope.get("anchors", [])
			if anchors.size() < 2:
				continue
			var pts: PackedVector2Array = PackedVector2Array()
			for a_v in anchors:
				var a: Dictionary = a_v
				pts.append(to_map.call(float(a.get("x", 0.0)), float(a.get("y", 0.0))))
			_polyline(canvas, pts, Color("#e8e2c5"), 1.0)
	if _world.has("traverses"):
		var traverses: Array = _world["traverses"]
		for t_v in traverses:
			var trav: Dictionary = t_v
			var tans: Array = trav.get("anchors", [])
			if tans.size() < 2:
				continue
			var tpts: PackedVector2Array = PackedVector2Array()
			for a_v in tans:
				var a2: Dictionary = a_v
				tpts.append(to_map.call(float(a2.get("x", 0.0)), float(a2.get("y", 0.0))))
			_polyline(canvas, tpts, Color("#d9fbff"), 1.0)
	if _world.has("surveys"):
		var surveys: Array = _world["surveys"]
		for s_v in surveys:
			var s: Dictionary = s_v
			var scanned: bool = bool(s.get("scanned", false))
			if not scanned and sin(_time * 4.0) < -0.2:
				continue
			var sp2: Vector2 = to_map.call(float(s.get("x", 0.0)), float(s.get("y", 0.0)))
			canvas.draw_rect(Rect2(roundf(sp2.x) - 1.0, roundf(sp2.y) - 1.0, 2.0, 2.0), Color("#4de1d6") if scanned else Color("#f5b942"))
	if _world.has("camps"):
		var camps: Array = _world["camps"]
		for c_v in camps:
			var camp: Dictionary = c_v
			var cp: Vector2 = to_map.call(float(camp.get("x", 0.0)), float(camp.get("y", 0.0)))
			canvas.draw_rect(Rect2(roundf(cp.x) - 1.0, roundf(cp.y) - 1.0, 2.0, 2.0), Color("#58d679"))
	if _world.has("boats"):
		var boats: Array = _world["boats"]
		for b_v in boats:
			var boat: Dictionary = b_v
			var bmx: float = _f(boat, "x", "x", float(boat.get("spawn_x", boat.get("spawnX", 0.0))))
			var bmy: float = _f(boat, "surfaceY", "surface_y", float(boat.get("y", 0.0)))
			var bmp: Vector2 = to_map.call(bmx, bmy)
			canvas.draw_rect(Rect2(roundf(bmp.x) - 2.0, roundf(bmp.y) - 1.0, 4.0, 2.0), Color("#f5b942"))
			canvas.draw_rect(Rect2(roundf(bmp.x) - 2.0, roundf(bmp.y) - 1.0, 4.0, 1.0), Color("#84e3f2"))
	if sin(_time * 5.0) > -0.4:
		var pp: Vector2 = to_map.call(_player_pos.x, _player_pos.y)
		canvas.draw_rect(Rect2(roundf(pp.x) - 1.0, roundf(pp.y) - 1.0, 2.0, 2.0), Color("#ffe252"))
		canvas.draw_rect(Rect2(roundf(pp.x), roundf(pp.y), 1.0, 1.0), Color.WHITE)


# ---- full survey map (static; drawn by CaveUI's Map Modal) ----

static func _full_map_tile_color(tile_id: int, col: int, row: int) -> Color:
	match tile_id:
		CaveConstants.Tile.ROCK:
			return Color("#3a4254") if (col + row) % 2 == 0 else Color("#343d4f")
		CaveConstants.Tile.FLOWSTONE:
			return Color("#8f693e")
		CaveConstants.Tile.RUB_ROCK:
			return Color("#9e5454")
		CaveConstants.Tile.WATER:
			return Color("#2a85a8")
		CaveConstants.Tile.WATERFALL:
			return Color("#84e3f2")
		CaveConstants.Tile.CRYSTAL:
			return Color("#4de1d6")
		CaveConstants.Tile.BIVOUAC:
			return Color("#f2873f")
		CaveConstants.Tile.ENTRANCE_LIGHT:
			return Color("#bfe3ff")
		CaveConstants.Tile.STALACTITE, CaveConstants.Tile.STALAGMITE:
			return Color("#6e7b94")
		_:
			return Color("#151e30")


static func draw_full_map(canvas: CanvasItem, rect: Rect2, world: Dictionary, player: Dictionary, time_sec: float) -> void:
	if canvas == null or world.is_empty():
		return
	var cols: int = int(world.get("cols", C.MAP_COLS))
	var rows: int = int(world.get("rows", C.MAP_ROWS))
	var map_scale: float = minf(rect.size.x / float(cols), rect.size.y / float(rows))
	if map_scale <= 0.0:
		return
	var origin: Vector2 = rect.position + Vector2((rect.size.x - float(cols) * map_scale) * 0.5, (rect.size.y - float(rows) * map_scale) * 0.5)
	canvas.draw_rect(rect, Color("#06090f"))
	var cell: float = maxf(1.0, roundf(map_scale))
	var dark_unexplored: Color = Color("#0a0e16")
	for row in range(rows):
		for col in range(cols):
			var px: float = origin.x + roundf(float(col) * map_scale)
			var py: float = origin.y + roundf(float(row) * map_scale)
			if not _explored_at(world, col, row):
				canvas.draw_rect(Rect2(px, py, cell, cell), dark_unexplored)
				continue
			var tile_id: int = CaveData.get_tile_at(world, col, row)
			canvas.draw_rect(Rect2(px, py, cell, cell), _full_map_tile_color(tile_id, col, row))
	var to_px := func(wx: float, wy: float) -> Vector2:
		return origin + Vector2((wx / float(TS)) * map_scale, (wy / float(TS)) * map_scale)
	if world.has("ropes"):
		var ropes: Array = world["ropes"]
		for r_v in ropes:
			var rope: Dictionary = r_v
			var anchors: Array = rope.get("anchors", [])
			if anchors.size() < 2:
				continue
			var colr: Color = Color("#e8e2c5")
			colr.a = 1.0 if bool(rope.get("rigged", false)) else 0.45
			var pts: PackedVector2Array = PackedVector2Array()
			for a_v in anchors:
				var a: Dictionary = a_v
				pts.append(to_px.call(float(a.get("x", 0.0)), float(a.get("y", 0.0))))
			_polyline(canvas, pts, colr, 2.0)
		for r_v2 in ropes:
			var rope2: Dictionary = r_v2
			var anchors2: Array = rope2.get("anchors", [])
			for a_v2 in anchors2:
				var a2: Dictionary = a_v2
				var ap: Vector2 = to_px.call(float(a2.get("x", 0.0)), float(a2.get("y", 0.0)))
				canvas.draw_rect(Rect2(roundf(ap.x) - 2.0, roundf(ap.y) - 2.0, 4.0, 4.0), Color("#f2873f"))
	if world.has("traverses"):
		var traverses: Array = world["traverses"]
		for t_v in traverses:
			var trav: Dictionary = t_v
			var tans: Array = trav.get("anchors", [])
			if tans.size() < 2:
				continue
			var tpts: PackedVector2Array = PackedVector2Array()
			for a_v in tans:
				var a3: Dictionary = a_v
				tpts.append(to_px.call(float(a3.get("x", 0.0)), float(a3.get("y", 0.0))))
			_polyline(canvas, tpts, Color("#d9fbff"), 2.0)
		for t_v2 in traverses:
			var trav2: Dictionary = t_v2
			var tans2: Array = trav2.get("anchors", [])
			for a_v2 in tans2:
				var a4: Dictionary = a_v2
				var tp: Vector2 = to_px.call(float(a4.get("x", 0.0)), float(a4.get("y", 0.0)))
				canvas.draw_rect(Rect2(roundf(tp.x) - 2.0, roundf(tp.y) - 2.0, 4.0, 4.0), Color("#d9fbff"))
	if world.has("camps"):
		var camps: Array = world["camps"]
		for c_v in camps:
			var camp: Dictionary = c_v
			var cp: Vector2 = to_px.call(float(camp.get("x", 0.0)), float(camp.get("y", 0.0)))
			canvas.draw_rect(Rect2(roundf(cp.x) - 3.0, roundf(cp.y) - 3.0, 6.0, 6.0), Color("#58d679"))
	if world.has("surveys"):
		var surveys: Array = world["surveys"]
		for s_v in surveys:
			var s: Dictionary = s_v
			var scanned: bool = bool(s.get("scanned", false))
			var sp3: Vector2 = to_px.call(float(s.get("x", 0.0)), float(s.get("y", 0.0)))
			var cx: float = roundf(sp3.x)
			var cy: float = roundf(sp3.y)
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(cx, cy - 4.0), Vector2(cx + 4.0, cy), Vector2(cx, cy + 4.0), Vector2(cx - 4.0, cy),
			]), Color("#4de1d6") if scanned else Color("#f5b942"))
	if world.has("boats"):
		var boats: Array = world["boats"]
		for b_v in boats:
			var boat: Dictionary = b_v
			var bfx: float = _f(boat, "x", "x", float(boat.get("spawn_x", boat.get("spawnX", 0.0))))
			var bfy: float = _f(boat, "surfaceY", "surface_y", float(boat.get("y", 0.0)))
			var bfp: Vector2 = to_px.call(bfx, bfy)
			canvas.draw_rect(Rect2(roundf(bfp.x) - 5.0, roundf(bfp.y) - 2.0, 10.0, 5.0), Color("#f5b942"))
			canvas.draw_rect(Rect2(roundf(bfp.x) - 5.0, roundf(bfp.y) - 2.0, 10.0, 2.0), Color("#84e3f2"))
	var font: Font = ThemeDB.fallback_font
	if world.has("zones"):
		var zones: Array = world["zones"]
		for z_v in zones:
			var zone: Dictionary = z_v
			var min_col: int = int(zone.get("min_col", zone.get("minCol", 0)))
			var min_row: int = int(zone.get("min_row", zone.get("minRow", 0)))
			var label: String = str(zone.get("name", ""))
			if label == "":
				continue
			var zx: float = origin.x + float(min_col) * map_scale + 4.0
			var zy: float = origin.y + float(min_row) * map_scale + 3.0
			var tw2: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8).x
			var bg: Color = Color(0.024, 0.035, 0.071, 0.75)
			canvas.draw_rect(Rect2(zx - 2.0, zy - 1.0, tw2 + 5.0, 11.0), bg)
			canvas.draw_string(font, Vector2(zx + 1.0, zy + 9.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#cdd9ee"))
	if not player.is_empty():
		var pos: Vector2 = SRTPhysics.get_player_world_pos(world, player)
		var pp3: Vector2 = to_px.call(pos.x, pos.y)
		canvas.draw_rect(Rect2(roundf(pp3.x) - 3.0, roundf(pp3.y) - 3.0, 6.0, 6.0), Color("#ffe252"))
		if sin(time_sec * 5.0) > 0.0:
			canvas.draw_rect(Rect2(roundf(pp3.x) - 4.5, roundf(pp3.y) - 4.5, 9.0, 9.0), Color.WHITE, false, 1.0)
		var f: int = -1 if int(player.get("facing", 1)) == -1 else 1
		canvas.draw_line(Vector2(roundf(pp3.x), roundf(pp3.y)), Vector2(roundf(pp3.x) + float(f * 8), roundf(pp3.y)), Color("#ffe252"), 2.0)
