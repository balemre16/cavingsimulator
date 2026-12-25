class_name PixelArt
extends RefCounted

## 1:1 GDScript port of src/pixelArt.js — crisp integer-pixel CanvasItem drawing.

const C = preload("res://scripts/constants.gd")


static func _pal(key: String) -> Color:
	return CaveConstants.PALETTE[key]


static func _col(hex: String) -> Color:
	return Color(hex)


static func _alpha(c: Color, a: float) -> Color:
	var o: Color = c
	o.a = clampf(a, 0.0, 1.0)
	return o


static func _hash2(a: int, b: int) -> int:
	var h: int = ((a * 73856093) ^ (b * 19349663)) & 0xFFFFFFFF
	h = (h ^ (h >> 13)) & 0xFFFFFFFF
	return h


static func _px(canvas: CanvasItem, x: float, y: float, w: float, h: float, color: Color) -> void:
	canvas.draw_rect(Rect2(roundf(x), roundf(y), roundf(w), roundf(h)), color)


static func _line(canvas: CanvasItem, x1: float, y1: float, x2: float, y2: float, color: Color, thick: int = 1) -> void:
	var dx: float = x2 - x1
	var dy: float = y2 - y1
	var steps: int = maxi(1, int(ceil(maxf(absf(dx), absf(dy)))))
	var t: int = maxi(1, thick)
	var off: float = float(t - 1) * 0.5
	for i in range(steps + 1):
		var f: float = float(i) / float(steps)
		_px(canvas, x1 + dx * f - off, y1 + dy * f - off, float(t), float(t), color)


static func _tile_at(world: Dictionary, col: int, row: int) -> int:
	return CaveData.get_tile_at(world, col, row)


static func _is_solid(id: int) -> bool:
	return CaveData.is_solid_tile(id)


static func _pf(d: Dictionary, camel: String, snake: String, fallback: float) -> float:
	if d.has(camel):
		return float(d[camel])
	if d.has(snake):
		return float(d[snake])
	return fallback


static func _paint_rock(canvas: CanvasItem, dx: float, dy: float, col: int, row: int, up: bool, down: bool, left: bool, right: bool) -> void:
	_px(canvas, dx, dy, 16, 16, _pal("rockBase"))
	var h: int = _hash2(col, row)
	for i in range(7):
		var sx: float = dx + float((h >> (i * 3)) & 15)
		var sy: float = dy + float((h >> (i * 4 + 2)) & 15)
		_px(canvas, sx, sy, 1, 1, _pal("rockLight") if i % 3 == 0 else _pal("rockDark"))
	_px(canvas, dx + float(h & 15), dy + float((h >> 5) & 15), 2, 1, _pal("rockDark"))
	if up:
		_px(canvas, dx, dy, 16, 2, _pal("rockEdge"))
		_px(canvas, dx, dy + 2, 16, 1, _pal("rockLight"))
		for t in range(4):
			_px(canvas, dx + float((h >> (t * 2 + 4)) & 15), dy + 3, 1, 1, _pal("rockEdge"))
	if down:
		_px(canvas, dx, dy + 13, 16, 3, _pal("rockDark"))
	if left:
		_px(canvas, dx, dy, 2, 16, _pal("rockLight"))
	if right:
		_px(canvas, dx + 14, dy, 2, 16, _pal("rockDark"))
	_px(canvas, dx, dy + 15, 16, 1, _pal("rockDark"))


static func _paint_flow(canvas: CanvasItem, dx: float, dy: float, col: int, row: int, up: bool, down: bool, left: bool, right: bool) -> void:
	_px(canvas, dx, dy, 16, 16, _pal("flowMid"))
	_px(canvas, dx, dy + 4, 16, 2, _pal("flowDark"))
	_px(canvas, dx, dy + 10, 16, 2, _pal("flowDark"))
	_px(canvas, dx, dy + 1, 16, 1, _pal("flowLight"))
	_px(canvas, dx + float((_hash2(col, row) >> 3) & 13), dy + 6, 2, 5, _pal("flowLight"))
	if up:
		_px(canvas, dx, dy, 16, 2, _pal("flowLight"))
	if down:
		_px(canvas, dx, dy + 14, 16, 2, _pal("flowDark"))
	if left:
		_px(canvas, dx, dy, 2, 16, _pal("flowLight"))
	if right:
		_px(canvas, dx + 14, dy, 2, 16, _pal("flowDark"))


static func _paint_rub(canvas: CanvasItem, dx: float, dy: float, col: int, row: int, exposed: bool, up: bool) -> void:
	_px(canvas, dx, dy, 16, 16, _pal("rockDark"))
	var h: int = _hash2(col * 3, row * 5)
	for i in range(6):
		_px(canvas, dx + float((h >> (i * 3)) & 15), dy + float((h >> (i * 4 + 1)) & 15), 1, 1, _col("#7a3b3b"))
	if exposed:
		var tx: int = 0
		while tx < 16:
			var th: int = 1 + ((h >> (tx % 8)) & 1)
			if up:
				_px(canvas, dx + float(tx), dy, 1, float(th + 1), _pal("rubEdge"))
				_px(canvas, dx + float(tx), dy, 1, 1, _col("#d9a0a0"))
			else:
				_px(canvas, dx + float(tx), dy + float(13 - th), 1, float(th + 2), _pal("rubEdge"))
			tx += 2


static func _paint_water(canvas: CanvasItem, dx: float, dy: float, phase: float, col: int, row: int, world: Dictionary) -> void:
	var above_is_water: bool = false
	if not world.is_empty():
		above_is_water = _tile_at(world, col, row - 1) == C.Tile.WATER
	var off: int = int(round(sin(phase * 6.28) * 2.0))
	if above_is_water:
		_px(canvas, dx, dy, 16, 16, _col("#0b2638"))
		_px(canvas, dx, dy + 3, 16, 3, _col("#164e6b"))
		for d in range(3):
			var dcx: float = dx + float((d * 6 + off + (col & 3)) & 13)
			_px(canvas, dcx, dy + 4 + float(d * 4), 3, 1, _col("#3aa6c4"))
		_px(canvas, dx + float((_hash2(col, row) >> 3) & 12), dy + 13, 3, 1, _col("#164e6b"))
	else:
		_px(canvas, dx, dy, 16, 5, _alpha(_col("#164e6b"), 0.92))
		_px(canvas, dx, dy + 5, 16, 5, _alpha(_col("#164e6b"), 0.92))
		_px(canvas, dx, dy + 10, 16, 6, _alpha(_col("#0d2f45"), 0.92))
		_px(canvas, dx, dy, 16, 1, _col("#7be0ef"))
		_px(canvas, dx, dy + 1, 16, 1, _col("#3aa6c4"))
		_px(canvas, dx + float((off + 2) & 12), dy, 4, 1, _col("#c9f6ff"))
		for i in range(3):
			var rx: float = dx + float((i * 6 + off + (col & 3)) & 13)
			_px(canvas, rx, dy + 4 + float(i * 3), 3, 1, _pal("waterFoam"))
		_px(canvas, dx + float((off + 5) & 13), dy + 7, 3, 1, _col("#7be0ef"))
		_px(canvas, dx + float((13 - off) & 13), dy + 11, 2, 1, _col("#3aa6c4"))


static func _paint_waterfall(canvas: CanvasItem, dx: float, dy: float, phase: float, row: int) -> void:
	_px(canvas, dx, dy, 16, 16, _alpha(_pal("waterTop"), 0.75))
	var off: int = int(floor(phase * 16.0)) % 16
	for s in range(3):
		var sx: float = dx + 2 + float(s * 6)
		var yy: int = 0
		while yy < 16:
			_px(canvas, sx, dy + float((yy + off + s * 2) & 15), 2, 2, _pal("waterFoam"))
			yy += 4
	if (row & 3) == 0:
		_px(canvas, dx + float((_hash2(row, 7) >> 2) & 12), dy + 14, 4, 2, _pal("waterFoam"))


static func _paint_crystal(canvas: CanvasItem, dx: float, dy: float, phase: float, seed_v: int, time_sec: float) -> void:
	var glow: float = 0.55 + 0.45 * sin(phase * 6.28 + float(seed_v))
	_px(canvas, dx - 1, dy - 1, 18, 18, _alpha(_pal("crystalGlow"), 0.16 + 0.16 * glow))
	var shards: Array = [[2, 9, 3], [6, 4, 4], [11, 8, 3]]
	for i in range(shards.size()):
		var sh_arr: Array = shards[i]
		var sx: float = dx + float(int(sh_arr[0]))
		var sh: int = int(sh_arr[1])
		var wdt: int = int(sh_arr[2])
		for r in range(sh):
			var shrink: int = int(floor(float(r) / 3.0))
			var w: int = maxi(1, wdt - shrink)
			_px(canvas, sx + float(shrink), dy + float(16 - sh + r), float(w), 1, _pal("crystalGlow") if i == 1 else _pal("crystalDark"))
		_px(canvas, sx + 1, dy + float(16 - sh), 1, 1, _pal("crystalHi"))
	var tw: bool = sin(time_sec * 1000.0 / 300.0 + float(seed_v)) > 0.75
	if phase > 0.4 and tw:
		_px(canvas, dx + 7, dy + 3, 2, 2, _pal("crystalHi"))


static func _paint_stalactite(canvas: CanvasItem, dx: float, dy: float) -> void:
	for r in range(14):
		var w: int = maxi(1, 9 - int(floor(float(r) * 0.62)))
		var lx: float = dx + float(8 - int(ceil(float(w) * 0.5)))
		var colr: Color = _pal("rockEdge") if r < 3 else (_pal("rockLight") if r % 4 == 0 else _pal("rockBase"))
		_px(canvas, lx, dy + float(r), float(w), 1, colr)
		_px(canvas, lx, dy + float(r), 1, 1, _pal("rockDark"))
	_px(canvas, dx + 7, dy + 14, 2, 2, _pal("rockLight"))


static func _paint_stalagmite(canvas: CanvasItem, dx: float, dy: float) -> void:
	for r in range(12):
		var w: int = maxi(1, 2 + int(floor(float(r) * 0.55)))
		var lx: float = dx + float(8 - int(ceil(float(w) * 0.5)))
		var colr: Color = _pal("rockEdge") if r > 9 else (_pal("rockLight") if r % 4 == 0 else _pal("rockBase"))
		_px(canvas, lx, dy + float(15 - r), float(w), 1, colr)


static func _paint_bivouac(canvas: CanvasItem, dx: float, dy: float, time_sec: float) -> void:
	var tt: float = time_sec
	for r in range(14):
		var inset: int = 7 - int(floor(float(r) * 0.5))
		var wdt: int = 16 - inset * 2
		var row_y: float = dy + 2 + float(r)
		_px(canvas, dx + float(inset), row_y, float(wdt), 1, _col("#6e7887"))
		var half: int = int(floor(float(wdt) * 0.5))
		_px(canvas, dx + float(inset), row_y, float(half), 1, _col("#8d97a6"))
		_px(canvas, dx + float(inset + half), row_y, float(wdt - half), 1, _col("#505968"))
	_px(canvas, dx + 7, dy + 2, 2, 1, _col("#b0b9c7"))
	for r in range(14):
		var inset2: int = 7 - int(floor(float(r) * 0.5))
		_px(canvas, dx + float(inset2), dy + 2 + float(r), 1, 1, _col("#b0b9c7"))
		_px(canvas, dx + float(15 - inset2), dy + 2 + float(r), 1, 1, _col("#b0b9c7"))
	_px(canvas, dx + 1, dy + 15, 14, 1, _col("#505968"))
	var door_w: Array = [2, 2, 4, 4, 6, 6, 6]
	for r in range(7):
		var dw: int = int(door_w[r])
		_px(canvas, dx + 5 + float(6 - dw) * 0.5, dy + 8 + float(r), float(dw), 1, _col("#121620"))
	var flick: float = 0.7 + 0.3 * sin(tt * 10.0) * sin(tt * 3.7 + dx * 0.3)
	_px(canvas, dx + 4, dy + 7, 8, 8, _alpha(_col("#ff9e2c"), 0.10 + 0.14 * flick))
	_px(canvas, dx + 7, dy + 11, 2, 4, _col("#f5eedc"))
	_px(canvas, dx + 8, dy + 12, 1, 2, _col("#d8ceb8"))
	_px(canvas, dx + 7, dy + 11, 1, 1, _col("#ffffff"))
	_px(canvas, dx + 7, dy + 10, 1, 1, _col("#121620"))
	var sway: int = int(round(sin(tt * 10.0)))
	var flame_x: float = dx + 7 + float(sway)
	_px(canvas, flame_x, dy + 8, 2, 2, _col("#ff9e2c"))
	_px(canvas, flame_x, dy + 9, 1, 1, _col("#fff3a1"))
	_px(canvas, dx, dy + 15, 16, 1, _pal("rockDark"))


static func draw_tile(canvas: CanvasItem, world: Dictionary, col: int, row: int, dx: float, dy: float, time_sec: float) -> void:
	var t: int = _tile_at(world, col, row)
	var up_solid: bool = _is_solid(_tile_at(world, col, row - 1))
	var down_solid: bool = _is_solid(_tile_at(world, col, row + 1))
	var left_solid: bool = _is_solid(_tile_at(world, col - 1, row))
	var right_solid: bool = _is_solid(_tile_at(world, col + 1, row))
	match t:
		C.Tile.ROCK:
			_paint_rock(canvas, dx, dy, col, row, not up_solid, not down_solid, not left_solid, not right_solid)
		C.Tile.FLOWSTONE:
			_paint_flow(canvas, dx, dy, col, row, not up_solid, not down_solid, not left_solid, not right_solid)
		C.Tile.RUB_ROCK:
			_paint_rub(canvas, dx, dy, col, row, not up_solid or not left_solid, not up_solid)
		C.Tile.WATER:
			_paint_water(canvas, dx, dy, time_sec * 0.35 + float(col) * 0.3, col, row, world)
		C.Tile.WATERFALL:
			_paint_waterfall(canvas, dx, dy, fmod(time_sec * 0.9 + float(row) * 0.25, 1.0), row)
		C.Tile.STALACTITE:
			_paint_stalactite(canvas, dx, dy)
		C.Tile.STALAGMITE:
			_paint_stalagmite(canvas, dx, dy)
		C.Tile.CRYSTAL:
			_paint_crystal(canvas, dx, dy, fmod(time_sec * 0.5 + float(col) * 0.37 + float(row) * 0.11, 1.0), col + row * 3, time_sec)
		C.Tile.BIVOUAC:
			_paint_bivouac(canvas, dx, dy, time_sec)
		C.Tile.ENTRANCE_LIGHT:
			_px(canvas, dx, dy, 16, 16, _alpha(_col("#bfe3ff"), 0.10 + 0.04 * sin(time_sec * 0.8 + float(col))))
			if (_hash2(col, row) & 7) == 0:
				_px(canvas, dx + 4 + float(_hash2(row, col) & 7), dy + 8, 1, 2, _col("#dff2ff"))
		_:
			pass


static func _arm(canvas: CanvasItem, sx: float, sy: float, ex: float, ey: float) -> void:
	_line(canvas, sx, sy, ex, ey, _pal("suitRed"), 2)
	_px(canvas, ex, ey, 2, 2, _col("#e8b48c"))


static func _leg(canvas: CanvasItem, hip_x: float, knee_x: float, knee_y: float, foot_x: float, foot_y: float) -> void:
	_line(canvas, hip_x, -5, knee_x, knee_y, _pal("suitDark"), 2)
	_line(canvas, knee_x, knee_y, foot_x, foot_y, _pal("suitDark"), 2)
	_px(canvas, foot_x - 1, foot_y, 4, 2, _col("#1c2029"))


static func _draw_caver_body(canvas: CanvasItem, st: String, time_sec: float, anim: float, frog_cycle: float, vx: float, on_ground: bool) -> void:
	_px(canvas, -7, -13, 4, 8, _pal("gearOrange"))
	_px(canvas, -7, -13, 4, 2, _col("#b45a24"))
	_px(canvas, -6, -10, 2, 2, _pal("harnessBlack"))
	_px(canvas, -3, -12, 6, 7, _pal("suitRed"))
	_px(canvas, -3, -12, 6, 1, _pal("suitDark"))
	_px(canvas, -3, -7, 6, 2, _pal("harnessBlack"))
	_px(canvas, -1, -12, 2, 4, _pal("harnessBlack"))
	if st == C.STATE_ASCEND_FROG:
		_px(canvas, 0, -10, 3, 3, _pal("gearCyan"))
	_px(canvas, -2, -15, 5, 3, _col("#e8b48c"))
	_px(canvas, -3, -18, 7, 4, _pal("helmetYellow"))
	_px(canvas, -3, -15, 7, 1, _pal("helmetShade"))
	_px(canvas, 3, -17, 2, 2, _col("#fff3c4"))
	_px(canvas, 2, -18, 3, 1, _pal("harnessBlack"))
	if st == C.STATE_GROUND:
		if not on_ground:
			_leg(canvas, -2, -3, -2, -4, 0)
			_leg(canvas, 2, 4, -3, 3, -1)
			_arm(canvas, -2, -11, -5, -15)
			_arm(canvas, 2, -11, 5, -14)
		elif absf(vx) > 5.0:
			var f: int = int(floor(anim * 7.0)) % 4
			var swings: Array = [3, 0, -3, 0]
			var lifts: Array = [0, 1, 0, 1]
			var swing: int = int(swings[f])
			var lift: int = int(lifts[f])
			_leg(canvas, -2, -2 + swing, -3, -2 + swing * 2, -lift)
			_leg(canvas, 2, 2 - swing, -3, 2 - swing * 2, -1 + lift)
			_arm(canvas, -2, -11, -2 - swing, -6 + lift)
			_arm(canvas, 2, -11, 3 - swing, -6 - lift)
		else:
			var bob: int = 1 if sin(time_sec * 2.2) > 0.6 else 0
			_leg(canvas, -2, -2, -2, -3, 0)
			_leg(canvas, 2, 2, -2, 3, 0)
			_arm(canvas, -2, -11, -4, -6 - bob)
			_arm(canvas, 2, -11, 4, -6)
	elif st == C.STATE_RAPPEL_STOP:
		_leg(canvas, -2, 2, -3, 6, -1)
		_leg(canvas, 2, 3, -2, 6, 0)
		_px(canvas, 2, -7, 3, 4, _pal("gearCyan"))
		_arm(canvas, 2, -11, 4, -7)
		_arm(canvas, -2, -11, -1, -17)
		_line(canvas, 0, -19, 2, -8, _pal("ropeMain"), 1)
	elif st == C.STATE_ASCEND_FROG:
		var reach: int = 2 if sin(frog_cycle) > 0.0 else 0
		var knee: int = int(round(sin(frog_cycle) * 2.0))
		_arm(canvas, 2, -11, 5, -18 + reach)
		_px(canvas, 4, -19 + reach, 3, 3, _pal("gearCyan"))
		_arm(canvas, -2, -11, -3, -8)
		_leg(canvas, -2, -3 - knee, -3, -2 - knee, -1)
		_leg(canvas, 2, 3 - knee, -3, 3 - knee, 0)
		_line(canvas, -4, -2, 6, -4, _pal("ropeShadow"), 1)
		_line(canvas, 1, -19 + reach, 1, -9, _pal("ropeMain"), 1)
	elif st == C.STATE_MANEUVER:
		_leg(canvas, -2, -3, -2, -4, 0)
		_leg(canvas, 2, 3, -3, 5, -1)
		_arm(canvas, 2, -11, 7, -14)
		_arm(canvas, -2, -11, 5, -12)
		_px(canvas, 6, -15, 3, 3, _pal("gearCyan"))
		_line(canvas, 0, -7, 7, -13, _pal("gearOrange"), 2)
		_line(canvas, 0, -6, 7, -11, _pal("gearCyan"), 1)
	elif st == C.STATE_TRAVERSE:
		var t_swing: int = int(round(sin(anim * 8.0) * 2.0)) if absf(vx) > 2.0 else 0
		_line(canvas, 0, -7, 2, -18, _col("#f2873f"), 2)
		_line(canvas, 0, -6, -3, -18, _col("#4de1d6"), 1)
		_arm(canvas, 2, -11, 6, -18)
		_arm(canvas, -2, -11, -4, -18)
		_leg(canvas, -2, -3 + t_swing, -2, -4 + t_swing, 1)
		_leg(canvas, 2, 3 - t_swing, -2, 4 - t_swing, 0)
	elif st == C.STATE_BOAT:
		var dip: int = int(round(sin(anim * 6.0) * 2.0))
		_px(canvas, -3, -6, 6, 3, _pal("suitDark"))
		_leg(canvas, -2, 3, -3, 6, -2)
		_leg(canvas, 2, 4, -2, 7, -1)
		_arm(canvas, 2, -11, 6, -8 + dip)
		_arm(canvas, -2, -11, 5, -5 - dip)
		_line(canvas, 7, -9 + dip, -4, -3 - dip, _col("#9aa5b5"), 2)
		_px(canvas, 7, -10 + dip, 3, 3, _col("#4de1d6"))
		_px(canvas, -5, -4 - dip, 3, 3, _col("#4de1d6"))
	elif st == C.STATE_FALLING:
		var fl: int = 2 if sin(time_sec * 22.0) > 0.0 else -1
		_arm(canvas, -2, -11, -6, -16 + fl)
		_arm(canvas, 2, -11, 6, -13 - fl)
		_leg(canvas, -2, -4, -2, -5, 1)
		_leg(canvas, 2, 4, -2, 5, 0)
	else:
		_leg(canvas, -2, -2, -2, -3, 0)
		_leg(canvas, 2, 2, -2, 3, 0)
		_arm(canvas, -2, -11, -4, -6)
		_arm(canvas, 2, -11, 4, -6)


static func _draw_caver_crawl(canvas: CanvasItem, time_sec: float, anim: float) -> void:
	var f: int = int(floor(anim * 6.0)) % 2
	_px(canvas, -8, -8, 4, 6, _pal("gearOrange"))
	_px(canvas, -5, -7, 8, 4, _pal("suitRed"))
	_px(canvas, -4, -7, 3, 4, _pal("harnessBlack"))
	_px(canvas, 3, -9, 4, 3, _col("#e8b48c"))
	_px(canvas, 2, -11, 6, 3, _pal("helmetYellow"))
	_px(canvas, 7, -10, 2, 2, _col("#fff3c4"))
	var a1: int = 5 if f == 1 else 8
	var a2: int = 8 if f == 1 else 5
	_line(canvas, 2, -4, a1, 0, _pal("suitRed"), 2)
	_px(canvas, a1, 0, 2, 1, _col("#e8b48c"))
	_line(canvas, -3, -4, -5, 0, _pal("suitDark"), 2)
	_line(canvas, -4, -4, a2 - 10, 0, _pal("suitDark"), 2)
	_px(canvas, a2 - 11, 0, 3, 1, _col("#1c2029"))
	if sin(time_sec * 6.0) > 0.7:
		_px(canvas, 8, -11, 1, 1, _col("#fff3c4"))


static func draw_caver(canvas: CanvasItem, player: Dictionary, time_sec: float) -> void:
	if player.is_empty():
		return
	var cx: float = float(player.get("x", 0.0)) + _pf(player, "w", "w", 10.0) * 0.5
	var feet_y: float = float(player.get("y", 0.0)) + _pf(player, "h", "h", 15.0)
	var facing: int = -1 if int(player.get("facing", 1)) == -1 else 1
	var st: String = str(player.get("state", C.STATE_GROUND))
	var anim: float = _pf(player, "animTimer", "anim_timer", 0.0)
	var frog_cycle: float = _pf(player, "frogCycle", "frog_cycle", 0.0)
	var vx: float = _pf(player, "vx", "vx", 0.0)
	var on_ground: bool = bool(player.get("on_ground", player.get("onGround", false)))
	canvas.draw_set_transform(Vector2(roundf(cx), roundf(feet_y)), 0.0, Vector2(float(facing), 1.0))
	if st == C.STATE_CRAWL:
		_draw_caver_crawl(canvas, time_sec, anim)
	else:
		_draw_caver_body(canvas, st, time_sec, anim, frog_cycle, vx, on_ground)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _carabiner(canvas: CanvasItem, x: float, y: float, color: Color) -> void:
	_px(canvas, x - 2, y - 4, 5, 1, color)
	_px(canvas, x - 2, y + 3, 5, 1, color)
	_px(canvas, x - 2, y - 3, 1, 6, color)
	_px(canvas, x + 2, y - 3, 1, 6, color)
	_px(canvas, x + 2, y - 1, 1, 2, _pal("harnessBlack"))


static func _bolt(canvas: CanvasItem, x: float, y: float) -> void:
	_px(canvas, x - 2, y - 2, 5, 5, _col("#9aa5b5"))
	_px(canvas, x - 1, y - 1, 3, 3, _col("#d7dee8"))
	_px(canvas, x, y, 1, 1, _pal("harnessBlack"))


static func draw_anchor(canvas: CanvasItem, anchor: Dictionary, is_nearby: bool, time_sec: float) -> void:
	if anchor.is_empty():
		return
	var x: float = roundf(float(anchor.get("x", 0.0)))
	var y: float = roundf(float(anchor.get("y", 0.0)))
	var type: String = str(anchor.get("type", ""))
	if type == C.ANCHOR_Y_HANG:
		_bolt(canvas, x - 7, y - 5)
		_bolt(canvas, x + 7, y - 5)
		_line(canvas, x - 7, y - 3, x, y + 3, _pal("helmetYellow"), 2)
		_line(canvas, x + 7, y - 3, x, y + 3, _pal("suitRed"), 2)
		_px(canvas, x - 2, y + 2, 5, 5, _col("#c8d2de"))
		_px(canvas, x - 1, y + 3, 3, 3, _col("#8b98a8"))
		_line(canvas, x, y + 7, x, y + 12, _pal("ropeMain"), 2)
	elif type == C.ANCHOR_DEVIATION:
		_bolt(canvas, x - 8, y - 2)
		_line(canvas, x - 6, y, x + 3, y + 4, _pal("gearOrange"), 2)
		_line(canvas, x - 6, y + 2, x + 3, y + 5, _pal("gearOrange"), 2)
		_carabiner(canvas, x + 5, y + 4, _col("#c8d2de"))
		_line(canvas, x + 5, y + 8, x + 5, y + 12, _pal("ropeMain"), 2)
	elif type == C.ANCHOR_KNOT:
		_line(canvas, x, y - 12, x, y + 12, _pal("ropeMain"), 3)
		_px(canvas, x - 4, y - 4, 9, 9, _pal("ropeMain"))
		_px(canvas, x - 4, y - 1, 9, 2, _pal("ropeShadow"))
		_px(canvas, x - 2, y - 5, 5, 2, _pal("ropeShadow"))
		_px(canvas, x - 5, y + 1, 2, 4, _pal("ropeMain"))
		_px(canvas, x + 4, y + 1, 2, 4, _pal("ropeMain"))
	elif type == C.ANCHOR_BOTTOM_END:
		_line(canvas, x, y - 12, x, y - 2, _pal("ropeMain"), 2)
		_px(canvas, x - 3, y - 2, 7, 6, _pal("ropeMain"))
		_px(canvas, x - 3, y, 7, 2, _pal("ropeShadow"))
		_px(canvas, x + 1, y + 4, 4, 2, _pal("ropeMain"))
	elif type == C.ANCHOR_REBELAY:
		_bolt(canvas, x, y - 7)
		_line(canvas, x, y - 5, x, y - 1, _col("#c8d2de"), 2)
		_carabiner(canvas, x, y + 2, _pal("gearCyan"))
		canvas.draw_arc(Vector2(x + 1, y + 11), 7.0, 0.12 * PI, 0.88 * PI, 20, _pal("ropeShadow"), 2.0)
		canvas.draw_arc(Vector2(x, y + 10), 7.0, 0.12 * PI, 0.88 * PI, 20, _pal("ropeMain"), 2.0)
	elif type == C.ANCHOR_TRAVERSE_BOLT:
		_bolt(canvas, x, y - 2)
		_line(canvas, x - 3, y + 1, x + 3, y + 1, _col("#4de1d6"), 1)
		_carabiner(canvas, x, y + 4, _col("#4de1d6"))
		canvas.draw_arc(Vector2(x, y + 9), 5.0, 0.15 * PI, 0.85 * PI, 16, _pal("ropeMain"), 2.0)
	elif type == C.ANCHOR_TRAVERSE_END:
		_bolt(canvas, x, y - 2)
		_px(canvas, x - 3, y + 1, 7, 5, _pal("ropeMain"))
		_px(canvas, x - 3, y + 3, 7, 2, _pal("ropeShadow"))
		_px(canvas, x - 2, y + 6, 5, 4, _pal("ropeMain"))
		_px(canvas, x - 2, y + 8, 5, 2, _pal("ropeShadow"))
		_line(canvas, x, y + 10, x + 3, y + 13, _pal("ropeMain"), 1)
	if is_nearby:
		var bob: float = roundf(sin(time_sec * 4.2) * 2.0)
		var ax: float = x
		var ay: float = y - 16 + bob
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(ax - 4, ay), Vector2(ax + 4, ay), Vector2(ax, ay + 5)]), _col("#f5b942"))
		var pr: float = 8.0 + roundf(sin(time_sec * 5.1) * 1.5)
		canvas.draw_arc(Vector2(x, y), maxf(6.0, pr), 0.0, TAU, 32, _col("#4de1d6"), 1.0)


static func draw_survey_station(canvas: CanvasItem, station: Dictionary, time_sec: float) -> void:
	if station.is_empty():
		return
	var x: float = roundf(float(station.get("x", 0.0)))
	var base_y: float = roundf(float(station.get("y", 0.0))) + 6.0
	_px(canvas, x - 6, base_y - 2, 13, 3, _col("#5b6678"))
	_px(canvas, x - 4, base_y - 5, 9, 3, _col("#6e7b94"))
	_px(canvas, x - 3, base_y - 8, 7, 3, _col("#58637a"))
	_px(canvas, x - 4, base_y - 2, 3, 1, _col("#232836"))
	_px(canvas, x + 2, base_y - 5, 2, 1, _col("#232836"))
	_px(canvas, x, base_y - 17, 1, 9, _col("#c8d2de"))
	_line(canvas, x, base_y - 14, x - 4, base_y - 8, _col("#9aa5b5"), 1)
	_line(canvas, x, base_y - 14, x + 4, base_y - 8, _col("#9aa5b5"), 1)
	var scanned: bool = bool(station.get("scanned", false))
	var blink_on: bool = sin(time_sec * 4.4) > -0.2
	var plate_col: Color = _col("#35e0b0") if scanned else (_col("#ffb347") if blink_on else _col("#8c5a1d"))
	_px(canvas, x - 4, base_y - 22, 9, 6, plate_col)
	_px(canvas, x - 2, base_y - 20, 5, 2, _col("#083b2e") if scanned else _col("#4a2c08"))
	_px(canvas, x - 1, base_y - 19, 2, 1, _col("#ffffff"))
	if scanned:
		_px(canvas, x - 7, base_y - 25, 15, 12, _alpha(_col("#35e0b0"), 0.18))
	elif blink_on:
		_px(canvas, x - 6, base_y - 24, 13, 10, _alpha(_col("#ffb347"), 0.20))


static func draw_boat(canvas: CanvasItem, boat: Dictionary, occupied: bool, time_sec: float) -> void:
	if boat.is_empty():
		return
	var bob: float = roundf(sin(time_sec * 2.6) * 0.8)
	var bx: float = roundf(float(boat.get("x", 0.0))) - 13.0
	var surf_y: float = roundf(_pf(boat, "surfaceY", "surface_y", float(boat.get("y", 0.0))))
	var top_y: float = surf_y - 8.0 + bob
	var facing: int = -1 if int(boat.get("facing", 1)) == -1 else 1
	var rip_off: float = roundf(sin(time_sec * 3.1) * 2.0)
	for i in range(4):
		_px(canvas, bx + 1 + float(i * 6) + rip_off, surf_y + 2 + bob + float(i % 2), 4, 1, _col("#8ee6f5"))
	_px(canvas, bx - 2 + rip_off, surf_y + 3 + bob, 3, 1, _col("#8ee6f5"))
	_px(canvas, bx + 24 - rip_off, surf_y + 3 + bob, 3, 1, _col("#8ee6f5"))
	_px(canvas, bx + 2, top_y, 22, 2, _col("#e8a838"))
	_px(canvas, bx + 2, top_y, 22, 1, _col("#ffd275"))
	_px(canvas, bx, top_y + 2, 26, 3, _col("#e8a838"))
	_px(canvas, bx, top_y + 5, 26, 2, _col("#b8761d"))
	_px(canvas, bx + 2, top_y + 7, 22, 1, _col("#2a3140"))
	_px(canvas, bx + 5, top_y + 2, 16, 3, _col("#424d61"))
	_px(canvas, bx + 5, top_y + 2, 16, 1, _col("#5a6779"))
	_px(canvas, bx, top_y + 2, 4, 5, _col("#b8761d"))
	_px(canvas, bx + 22, top_y + 2, 4, 5, _col("#b8761d"))
	_px(canvas, bx + 1, top_y + 2, 2, 1, _col("#ffd275"))
	_px(canvas, bx + 23, top_y + 2, 2, 1, _col("#ffd275"))
	_px(canvas, bx + 8, top_y + 2, 1, 5, _col("#b8761d"))
	_px(canvas, bx + 13, top_y + 2, 1, 5, _col("#b8761d"))
	_px(canvas, bx + 18, top_y + 2, 1, 5, _col("#b8761d"))
	if occupied:
		var dip_y: float = roundf(sin(time_sec * 4.2) * 2.0)
		var hand_x: float = bx + 13 + float(facing * 2)
		var blade_x: float = hand_x + float(facing * 11)
		_line(canvas, hand_x - float(facing * 6), top_y - 3 - dip_y, blade_x, surf_y + 2 + bob - dip_y, _col("#9aa5b5"), 2)
		_px(canvas, blade_x - 1, surf_y + 1 + bob - dip_y, 3, 3, _col("#4de1d6"))
		_px(canvas, hand_x - float(facing * 7), top_y - 4 - dip_y, 3, 2, _col("#4de1d6"))
		_px(canvas, blade_x - 2, surf_y + 3 + bob - dip_y, 5, 1, _col("#8ee6f5"))
