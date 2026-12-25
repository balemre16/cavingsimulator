class_name CaveData
extends RefCounted

## 1:1 GDScript port of src/caveData.js — full 120x96 karst cave world.

const C = preload("res://scripts/constants.gd")


static func is_solid_tile(tile_id: int) -> bool:
	return tile_id == C.Tile.ROCK or tile_id == C.Tile.FLOWSTONE or tile_id == C.Tile.RUB_ROCK


static func get_tile_at(world: Dictionary, col: int, row: int) -> int:
	if world.is_empty() or not world.has("grid"):
		return C.Tile.ROCK
	if col < 0 or row < 0 or row >= C.MAP_ROWS or col >= C.MAP_COLS:
		return C.Tile.ROCK
	var grid: Array = world["grid"]
	if row >= grid.size():
		return C.Tile.ROCK
	var r: PackedByteArray = grid[row]
	if col < 0 or col >= r.size():
		return C.Tile.ROCK
	return r[col]


static func is_solid_at_pixel(world: Dictionary, px: float, py: float) -> bool:
	var ts: float = float(world.get("tile_size", C.TILE_SIZE)) if not world.is_empty() else float(C.TILE_SIZE)
	if ts <= 0.0:
		ts = float(C.TILE_SIZE)
	return is_solid_tile(get_tile_at(world, int(floor(px / ts)), int(floor(py / ts))))


static func is_deep_water_at_pixel(world: Dictionary, px: float, py: float) -> bool:
	var ts: float = float(world.get("tile_size", C.TILE_SIZE)) if not world.is_empty() else float(C.TILE_SIZE)
	if ts <= 0.0:
		ts = float(C.TILE_SIZE)
	var col: int = int(floor(px / ts))
	var row: int = int(floor(py / ts))
	if get_tile_at(world, col, row) != C.Tile.WATER:
		return false
	if get_tile_at(world, col, row + 1) == C.Tile.WATER:
		return true
	var span: int = 1
	var c: int = col - 1
	while get_tile_at(world, c, row) == C.Tile.WATER:
		span += 1
		c -= 1
	c = col + 1
	while get_tile_at(world, c, row) == C.Tile.WATER:
		span += 1
		c += 1
	return span >= 6


static func get_zone_at(world: Dictionary, px: float, py: float) -> Dictionary:
	if world.is_empty() or not world.has("zones"):
		return {}
	var zones: Array = world["zones"]
	if zones.is_empty():
		return {}
	var ts: float = float(world.get("tile_size", C.TILE_SIZE))
	if ts <= 0.0:
		ts = float(C.TILE_SIZE)
	var col: int = int(floor(px / ts))
	var row: int = int(floor(py / ts))
	for z in zones:
		var zone: Dictionary = z
		if col >= int(zone["min_col"]) and col <= int(zone["max_col"]) and row >= int(zone["min_row"]) and row <= int(zone["max_row"]):
			return zone
	return zones[zones.size() - 1]


static func reveal_around(world: Dictionary, px: float, py: float, radius_tiles: int) -> int:
	if world.is_empty() or not world.has("explored"):
		return 0
	var explored: Array = world["explored"]
	var ts: float = float(world.get("tile_size", C.TILE_SIZE))
	if ts <= 0.0:
		ts = float(C.TILE_SIZE)
	var cx: int = int(floor(px / ts))
	var cy: int = int(floor(py / ts))
	var r: int = maxi(0, radius_tiles)
	var newly: int = 0
	for row in range(maxi(0, cy - r), mini(C.MAP_ROWS - 1, cy + r) + 1):
		if row >= explored.size():
			continue
		var erow: PackedByteArray = explored[row]
		for col in range(maxi(0, cx - r), mini(C.MAP_COLS - 1, cx + r) + 1):
			if col >= erow.size():
				continue
			var dx: int = col - cx
			var dy: int = row - cy
			if dx * dx + dy * dy <= r * r and erow[col] == 0:
				erow[col] = 1
				newly += 1
		explored[row] = erow
	world["explored"] = explored
	return newly


static func _clamped_segment(anchors: Array, seg_index: int, t: float) -> Array:
	# Returns [a, b, tt] or [] when empty; mirrors JS guard logic.
	if anchors.is_empty():
		return []
	var tt: float = clampf(t, 0.0, 1.0)
	var s: int = seg_index
	if s < 0:
		s = 0
	if s > anchors.size() - 2:
		s = anchors.size() - 2
	if s < 0:
		var only: Dictionary = anchors[0]
		return [only, only, tt]
	var a: Dictionary = anchors[s]
	var b: Dictionary = anchors[s + 1]
	return [a, b, tt]


static func get_rope_point_at(rope: Dictionary, seg_index: int, t: float) -> Vector2:
	if rope.is_empty() or not rope.has("anchors"):
		return Vector2.ZERO
	var anchors: Array = rope["anchors"]
	if anchors.is_empty():
		return Vector2.ZERO
	var seg: Array = _clamped_segment(anchors, seg_index, t)
	var a: Dictionary = seg[0]
	var b: Dictionary = seg[1]
	var tt: float = float(seg[2])
	return Vector2(float(a["x"]) + (float(b["x"]) - float(a["x"])) * tt, float(a["y"]) + (float(b["y"]) - float(a["y"])) * tt)


static func get_traverse_point_at(traverse: Dictionary, seg_index: int, t: float) -> Vector2:
	if traverse.is_empty() or not traverse.has("anchors"):
		return Vector2.ZERO
	var anchors: Array = traverse["anchors"]
	if anchors.is_empty():
		return Vector2.ZERO
	var seg: Array = _clamped_segment(anchors, seg_index, t)
	var a: Dictionary = seg[0]
	var b: Dictionary = seg[1]
	var tt: float = float(seg[2])
	return Vector2(float(a["x"]) + (float(b["x"]) - float(a["x"])) * tt, float(a["y"]) + (float(b["y"]) - float(a["y"])) * tt + sin(tt * PI) * 5.0)


static func _anchor(id: String, type: String, x: int, y: int, label: String, rub_hazard: bool, deviation_pull_x: int, engaged: bool) -> Dictionary:
	return {
		"id": id, "type": type, "x": x, "y": y, "label": label,
		"rub_hazard": rub_hazard, "deviation_pull_x": deviation_pull_x,
		"engaged": engaged,
	}


static func _mulberry32_next(seed_in: int) -> Array:
	# JS mulberry32 step on uint32; returns [rand_float, new_seed].
	var next_seed: int = (seed_in + 0x6D2B79F5) & 0xFFFFFFFF
	var t: int = ((next_seed ^ (next_seed >> 15)) * (1 | next_seed)) & 0xFFFFFFFF
	var inner: int = ((t ^ (t >> 7)) * (61 | t)) & 0xFFFFFFFF
	t = (t + inner) & 0xFFFFFFFF
	t = t ^ (t >> 14)
	t = t & 0xFFFFFFFF
	return [float(t) / 4294967296.0, next_seed]


static func build_cave() -> Dictionary:
	var grid: Array = []
	var explored: Array = []
	for row in range(C.MAP_ROWS):
		var grow: PackedByteArray = PackedByteArray()
		grow.resize(C.MAP_COLS)
		grow.fill(C.Tile.ROCK)
		grid.append(grow)
		var erow: PackedByteArray = PackedByteArray()
		erow.resize(C.MAP_COLS)
		erow.fill(0)
		explored.append(erow)
	var e: int = C.Tile.EMPTY
	# Local carve helpers are inlined via lambdas capturing grid by reference (Array).
	var set_tile := func(col: int, row: int, t: int) -> void:
		if col >= 0 and col < C.MAP_COLS and row >= 0 and row < C.MAP_ROWS:
			var gr: PackedByteArray = grid[row]
			gr[col] = t
			grid[row] = gr
	var rect := func(c0: int, c1: int, r0: int, r1: int, t: int) -> void:
		for rr in range(r0, r1 + 1):
			for cc in range(c0, c1 + 1):
				set_tile.call(cc, rr, t)
	# ---- Zone 1: entrance chamber, daylight shaft, gallery, crawl squeeze
	rect.call(2, 15, 4, 9, e)
	rect.call(3, 6, 0, 9, C.Tile.ENTRANCE_LIGHT)
	rect.call(2, 3, 9, 9, C.Tile.WATER)
	rect.call(15, 25, 6, 9, e)
	rect.call(26, 30, 9, 9, e)
	rect.call(31, 37, 6, 9, e)
	rect.call(38, 39, 7, 10, e)
	rect.call(40, 41, 7, 11, e)
	rect.call(42, 43, 7, 12, e)
	# ---- Shaft 1 (Rope 1)
	rect.call(44, 52, 11, 32, e)
	rect.call(44, 63, 30, 32, e)
	rect.call(64, 65, 29, 31, e)
	rect.call(66, 67, 28, 30, e)
	rect.call(68, 69, 27, 29, e)
	rect.call(70, 73, 26, 28, e)
	# ---- Shaft 2 (Rope 2)
	rect.call(74, 83, 28, 53, e)
	rect.call(81, 83, 28, 49, C.Tile.WATERFALL)
	rect.call(81, 83, 53, 53, C.Tile.WATER)
	rect.call(82, 83, 44, 44, C.Tile.RUB_ROCK)
	set_tile.call(83, 45, C.Tile.RUB_ROCK)
	rect.call(68, 73, 40, 42, e)
	rect.call(73, 75, 40, 42, e)
	rect.call(74, 75, 43, 43, C.Tile.ROCK)
	rect.call(74, 87, 51, 53, e)
	rect.call(81, 83, 53, 53, C.Tile.WATER)
	rect.call(88, 89, 50, 52, e)
	rect.call(90, 91, 49, 51, e)
	rect.call(92, 98, 48, 50, e)
	# ---- Shaft 3 (Rope 3) + pendulum gallery
	rect.call(99, 110, 47, 71, e)
	rect.call(92, 119, 67, 71, e)
	rect.call(106, 109, 71, 71, C.Tile.FLOWSTONE)
	rect.call(108, 119, 63, 66, e)
	rect.call(114, 119, 66, 66, C.Tile.ROCK)
	set_tile.call(111, 69, C.Tile.ROCK)
	set_tile.call(112, 68, C.Tile.ROCK)
	set_tile.call(113, 67, C.Tile.ROCK)
	# ---- Zone 2 underground river
	rect.call(51, 59, 33, 34, C.Tile.WATER)
	# ---- Shaft 4 (Rope 4) + Kristal Salon & Buyuk Sifon
	rect.call(85, 92, 68, 71, e)
	rect.call(85, 92, 72, 89, e)
	rect.call(72, 118, 84, 89, e)
	rect.call(97, 109, 90, 91, C.Tile.WATER)
	rect.call(74, 75, 87, 89, C.Tile.FLOWSTONE)
	rect.call(112, 113, 88, 89, C.Tile.FLOWSTONE)
	# ---- Camps
	set_tile.call(62, 32, C.Tile.BIVOUAC)
	set_tile.call(117, 71, C.Tile.BIVOUAC)
	# ---- Decor
	var crystals: Array = [[76, 89], [95, 89], [116, 89], [117, 89], [118, 88], [93, 71], [96, 71], [50, 32], [85, 53]]
	for p in crystals:
		set_tile.call(int(p[0]), int(p[1]), C.Tile.CRYSTAL)
	var stalactites: Array = [[8, 4], [12, 4], [20, 6], [48, 11], [51, 11], [55, 30], [60, 30], [70, 40], [101, 47], [108, 47], [95, 67], [112, 63], [76, 84], [98, 84], [104, 84], [114, 84]]
	for p in stalactites:
		set_tile.call(int(p[0]), int(p[1]), C.Tile.STALACTITE)
	var stalagmites: Array = [[13, 9], [36, 9], [86, 53], [94, 71], [80, 89], [110, 89]]
	for p in stalagmites:
		set_tile.call(int(p[0]), int(p[1]), C.Tile.STALAGMITE)
	var ropes: Array = [
		{
			"id": "rope_1", "name": "Giriş Kuyusu İpi", "rigged": true, "integrity": 100, "max_integrity": 100,
			"anchors": [
				_anchor("r1_yhang", C.ANCHOR_Y_HANG, 712, 192, "Y-Belay (Kuyu Başı)", false, 0, true),
				_anchor("r1_rebelay", C.ANCHOR_REBELAY, 808, 360, "Ara İstasyon (Rebelay)", false, 0, false),
				_anchor("r1_bottom", C.ANCHOR_BOTTOM_END, 760, 512, "İp Sonu Düğümü", false, 0, false),
			],
		},
		{
			"id": "rope_2", "name": "Sürtünme Bacası İpi", "rigged": false, "integrity": 100, "max_integrity": 100,
			"anchors": [
				_anchor("r2_yhang", C.ANCHOR_Y_HANG, 1192, 452, "Y-Belay (Kuyu Başı)", false, 0, false),
				_anchor("r2_deviation", C.ANCHOR_DEVIATION, 1216, 576, "Yönlendirici (Şelaleden Uzak)", false, -28, false),
				_anchor("r2_rebelay", C.ANCHOR_REBELAY, 1248, 720, "Ara İstasyon (Sürtünme Kenarı)", true, 0, false),
				_anchor("r2_bottom", C.ANCHOR_BOTTOM_END, 1240, 848, "İp Sonu Düğümü", false, 0, false),
			],
		},
		{
			"id": "rope_3", "name": "Düğüm Kuyusu İpi", "rigged": true, "integrity": 100, "max_integrity": 100,
			"anchors": [
				_anchor("r3_yhang", C.ANCHOR_Y_HANG, 1592, 796, "Y-Belay (Kuyu Başı)", false, 0, true),
				_anchor("r3_knot", C.ANCHOR_KNOT, 1648, 896, "İp Düğümü (Kelebek Düğüm)", false, 0, false),
				_anchor("r3_rebelay", C.ANCHOR_REBELAY, 1672, 1008, "Ara İstasyon (Rebelay)", false, 0, false),
				_anchor("r3_bottom", C.ANCHOR_BOTTOM_END, 1648, 1136, "İp Sonu Düğümü", false, 0, false),
			],
		},
		{
			"id": "rope_4", "name": "Kristal Şaft İpi", "rigged": false, "integrity": 100, "max_integrity": 100,
			"anchors": [
				_anchor("r4_yhang", C.ANCHOR_Y_HANG, 1480, 1136, "Y-Belay (Kuyu Başı)", false, 0, false),
				_anchor("r4_deviation", C.ANCHOR_DEVIATION, 1452, 1248, "Yönlendirici (Kristal Şaft)", false, -28, false),
				_anchor("r4_bottom", C.ANCHOR_BOTTOM_END, 1432, 1424, "İp Sonu Düğümü", false, 0, false),
			],
		},
	]
	var traverses: Array = [
		{
			"id": "traverse_1", "name": "Şelale Balkonu Takılgeçi", "rigged": true,
			"anchors": [
				_anchor("t1_a0", C.ANCHOR_TRAVERSE_END, 1148, 664, "Takılgeç Ucu (Şelale Balkonu)", false, 0, true),
				_anchor("t1_a1", C.ANCHOR_TRAVERSE_BOLT, 1192, 660, "Takılgeç Ara Spiti (Loop)", false, 0, false),
				_anchor("t1_a2", C.ANCHOR_TRAVERSE_END, 1234, 656, "Takılgeç Ucu (Sürtünme Bacası)", false, 0, false),
			],
		},
	]
	var surveys: Array = [
		{"id": "survey_1", "name": "Ölçüm #1 — Giriş Dar Geçidi", "x": 536, "y": 154, "zone_name": "Giriş Galerisi", "description": "Dar geçidin hemen sonrası: giriş galerisinin ilk ölçüm noktası.", "scanned": false},
		{"id": "survey_2", "name": "Ölçüm #2 — İlk Kuyu Tabanı", "x": 760, "y": 522, "zone_name": "İlk Kuyu (25m)", "description": "Giriş Kuyusu tabanı; kristal parıltısı ve kamp alanı yakınında.", "scanned": false},
		{"id": "survey_3", "name": "Ölçüm #3 — Şelale Balkonu", "x": 1112, "y": 682, "zone_name": "Sürtünme Bacası", "description": "Şelale balkonu oyuğu: sarkaçla ulaşılan yan cep.", "scanned": false},
		{"id": "survey_4", "name": "Ölçüm #4 — Sarkaç Oyuğu", "x": 1736, "y": 1130, "zone_name": "Düğüm Kuyusu ve Sarkaç Galerisi", "description": "Sarkaç galerisindeki kalsit raf: Düğüm Kuyusu tabanından yürüyerek ulaşılır.", "scanned": false},
		{"id": "survey_5", "name": "Ölçüm #5 — Fosil Galerisi", "x": 1896, "y": 1050, "zone_name": "Düğüm Kuyusu ve Sarkaç Galerisi", "description": "Kamp 2 üstündeki fosilli yan galeri: basamaklardan çıkılarak ulaşılır.", "scanned": false},
		{"id": "survey_6", "name": "Ölçüm #6 — Büyük Sifon (Derin Nokta)", "x": 1784, "y": 1434, "zone_name": "Kristal Salon ve Büyük Sifon", "description": "Kristal Salon tabanı: büyük sifonun yanındaki en derin ölçüm.", "scanned": false},
	]
	var camps: Array = [
		{"id": "camp_1", "name": "Kamp 1 — İlk Kuyu Kampı (Gri Çadır)", "x": 1000, "y": 520},
		{"id": "camp_2", "name": "Kamp 2 — Sarkaç Kampı (Gri Çadır)", "x": 1880, "y": 1144},
	]
	var boats: Array = [
		{"id": "boat_1", "name": "Şişme Mağara Botu (Yeraltı Deresi)", "x": 832, "y": 528, "min_x": 824, "max_x": 952, "surface_y": 528, "facing": 1, "spawn_x": 832, "spawn_y": 528},
		{"id": "boat_2", "name": "Şişme Mağara Botu (Büyük Sifon)", "x": 1568, "y": 1440, "min_x": 1560, "max_x": 1744, "surface_y": 1440, "facing": 1, "spawn_x": 1568, "spawn_y": 1440},
	]
	var zones: Array = [
		{"id": "zone_1", "name": "Giriş Galerisi", "min_col": 0, "max_col": 119, "min_row": 0, "max_row": 15, "ambient_color": Color("#2a4a6b"), "description": "Gün ışığı kuyusu, giriş salonu ve ilk dar geçit (sürünme)."},
		{"id": "zone_2", "name": "İlk Kuyu (25m)", "min_col": 0, "max_col": 119, "min_row": 16, "max_row": 39, "ambient_color": Color("#1d2f4a"), "description": "Önceden kurulmuş Y-Belay ve yarı yolda rebelay ile ilk dikey şaft."},
		{"id": "zone_3", "name": "Sürtünme Bacası", "min_col": 0, "max_col": 119, "min_row": 40, "max_row": 59, "ambient_color": Color("#14333d"), "description": "Kurulmayı bekleyen Y-Belay, şelale deviationı ve sürtünme kenarı."},
		{"id": "zone_4", "name": "Düğüm Kuyusu ve Sarkaç Galerisi", "min_col": 0, "max_col": 119, "min_row": 60, "max_row": 79, "ambient_color": Color("#33254a"), "description": "Kelebek düğümlü geniş şaft, sarkaç galerisi, fosil galerisi ve bivak."},
		{"id": "zone_5", "name": "Kristal Salon ve Büyük Sifon", "min_col": 0, "max_col": 119, "min_row": 80, "max_row": 95, "ambient_color": Color("#0f3d44"), "description": "Parlayan kristaller, sarkıt sütunlar ve yeraltı sifon havuzu."},
	]
	# ---- Ambient drip spawners: seeded pick (~45)
	var seed_state: int = 20261225
	var candidates: Array = []
	for rr in range(1, C.MAP_ROWS - 1):
		var grow2: PackedByteArray = grid[rr]
		var above: PackedByteArray = grid[rr - 1]
		var below: PackedByteArray = grid[rr + 1]
		for cc in range(1, C.MAP_COLS - 1):
			var here: int = grow2[cc]
			if (here == e or here == C.Tile.STALACTITE) and is_solid_tile(above[cc]) and not is_solid_tile(below[cc]):
				candidates.append({"x": cc * C.TILE_SIZE + 8, "y": (rr + 1) * C.TILE_SIZE})
	for i in range(candidates.size() - 1, 0, -1):
		var nxt: Array = _mulberry32_next(seed_state)
		seed_state = int(nxt[1])
		var j: int = int(floor(float(nxt[0]) * float(i + 1)))
		if j < 0:
			j = 0
		elif j > i:
			j = i
		var tmp: Dictionary = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	var ambient_drops: Array = []
	for cand_v in candidates:
		if ambient_drops.size() >= 45:
			break
		var cand: Dictionary = cand_v
		var ok: bool = true
		for d_v in ambient_drops:
			var d: Dictionary = d_v
			var ddx: float = float(d["x"]) - float(cand["x"])
			var ddy: float = float(d["y"]) - float(cand["y"])
			if ddx * ddx + ddy * ddy < 48.0 * 48.0:
				ok = false
				break
		if ok:
			var nxt2: Array = _mulberry32_next(seed_state)
			seed_state = int(nxt2[1])
			ambient_drops.append({
				"x": cand["x"], "y": cand["y"],
				"phase": fmod(float(ambient_drops.size()) * 0.37, 1.0),
				"speed": 18.0 + float(nxt2[0]) * 14.0,
			})
	return {
		"cols": C.MAP_COLS, "rows": C.MAP_ROWS, "tile_size": C.TILE_SIZE,
		"grid": grid, "explored": explored,
		"spawn": Vector2(69.0, 145.0),
		"zones": zones, "ropes": ropes, "traverses": traverses,
		"surveys": surveys, "camps": camps, "boats": boats,
		"ambient_drops": ambient_drops,
	}
