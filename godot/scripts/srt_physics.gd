class_name SRTPhysics
extends RefCounted

## Core SRT physics: ground/crawl movement, descender rappel, Cumar ascent,
## pendulum swing, boats, traverses, and step-by-step station maneuvers.
## Player x/y is the top-left of the AABB; get_player_world_pos returns
## its center (or the harness point while on a rope / traverse).

const EPS: float = 0.01
const PENDULUM_LEN: float = 12.0  # gear point -> harness center distance

static func _dist(x1: float, y1: float, x2: float, y2: float) -> float:
	var dx: float = x2 - x1
	var dy: float = y2 - y1
	return sqrt(dx * dx + dy * dy)


static func _sfx(audio: Node, method: StringName, arg: Variant = null) -> void:
	if audio == null:
		return
	if not audio.has_method(method):
		return
	if arg == null:
		audio.call(method)
	else:
		audio.call(method, arg)


static func _toast(player: Dictionary, text: String, level: String = "info") -> void:
	if not player.has("events") or player["events"] == null:
		player["events"] = []
	var ev: Array = player["events"]
	ev.append({"type": "toast", "text": text, "level": level})
	player["events"] = ev


static func _tile_size(world: Dictionary) -> float:
	if world != null and world.has("tile_size"):
		var ts: float = float(world["tile_size"])
		if ts > 0.0:
			return ts
	return float(CaveConstants.TILE_SIZE)


static func _get_tile(world: Dictionary, col: int, row: int) -> int:
	if world == null or not world.has("grid") or world["grid"] == null:
		return CaveConstants.Tile.ROCK
	var grid: Array = world["grid"]
	if col < 0 or row < 0 or row >= grid.size():
		return CaveConstants.Tile.ROCK
	var r: Variant = grid[row]
	if r == null:
		return CaveConstants.Tile.ROCK
	var row_len: int = r.size()
	if col < 0 or col >= row_len:
		return CaveConstants.Tile.ROCK
	return int(r[col])


static func _is_solid_tile_id(tile_id: int) -> bool:
	return tile_id == CaveConstants.Tile.ROCK or tile_id == CaveConstants.Tile.FLOWSTONE or tile_id == CaveConstants.Tile.RUB_ROCK


static func _tile_at_pixel(world: Dictionary, px: float, py: float) -> int:
	var ts: float = _tile_size(world)
	return _get_tile(world, int(floor(px / ts)), int(floor(py / ts)))


static func _is_solid_at_pixel(world: Dictionary, px: float, py: float) -> bool:
	return _is_solid_tile_id(_tile_at_pixel(world, px, py))


static func _rect_collides(world: Dictionary, x: float, y: float, w: float, h: float) -> bool:
	var ts: float = _tile_size(world)
	var c0: int = int(floor(x / ts))
	var c1: int = int(floor((x + w - EPS) / ts))
	var r0: int = int(floor(y / ts))
	var r1: int = int(floor((y + h - EPS) / ts))
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			if _is_solid_tile_id(_get_tile(world, c, r)):
				return true
	return false


static func _rect_overlaps_tile(world: Dictionary, x: float, y: float, w: float, h: float, tile_id: int) -> bool:
	var ts: float = _tile_size(world)
	var c0: int = int(floor(x / ts))
	var c1: int = int(floor((x + w - EPS) / ts))
	var r0: int = int(floor(y / ts))
	var r1: int = int(floor((y + h - EPS) / ts))
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			if _get_tile(world, c, r) == tile_id:
				return true
	return false


static func _player_center(player: Dictionary) -> Vector2:
	return Vector2(float(player["x"]) + float(player["w"]) * 0.5, float(player["y"]) + float(player["h"]) * 0.5)


static func _find_rope(world: Dictionary, rope_id: Variant) -> Dictionary:
	if world == null or not world.has("ropes") or rope_id == null or str(rope_id) == "":
		return {}
	var ropes: Array = world["ropes"]
	for rope in ropes:
		var rd: Dictionary = rope
		if str(rd.get("id", "")) == str(rope_id):
			return rd
	return {}


static func _rope_point(rope: Dictionary, seg_index: int, t: float) -> Vector2:
	if rope.is_empty():
		return Vector2.ZERO
	if not rope.has("anchors"):
		return Vector2.ZERO
	var anchors: Array = rope["anchors"]
	if anchors.is_empty():
		return Vector2.ZERO
	if seg_index < 0 or seg_index >= anchors.size():
		var only: Dictionary = anchors[0]
		return Vector2(float(only["x"]), float(only["y"]))
	var a: Dictionary = anchors[seg_index]
	if seg_index + 1 >= anchors.size():
		return Vector2(float(a["x"]), float(a["y"]))
	var b: Dictionary = anchors[seg_index + 1]
	return Vector2(float(a["x"]) + (float(b["x"]) - float(a["x"])) * t, float(a["y"]) + (float(b["y"]) - float(a["y"])) * t)


static func _seg_length(line: Dictionary, seg_index: int) -> float:
	if not line.has("anchors"):
		return 1.0
	var anchors: Array = line["anchors"]
	if seg_index < 0 or seg_index + 1 >= anchors.size():
		return 1.0
	var a: Dictionary = anchors[seg_index]
	var b: Dictionary = anchors[seg_index + 1]
	return maxf(1.0, _dist(float(a["x"]), float(a["y"]), float(b["x"]), float(b["y"])))


static func _point_seg_closest(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> Dictionary:
	var dx: float = bx - ax
	var dy: float = by - ay
	var len2: float = dx * dx + dy * dy
	var t: float = ((px - ax) * dx + (py - ay) * dy) / len2 if len2 > 0.0 else 0.0
	t = clampf(t, 0.0, 1.0)
	var qx: float = ax + dx * t
	var qy: float = ay + dy * t
	return {"t": t, "x": qx, "y": qy, "d": _dist(px, py, qx, qy)}


static func _closest_on_ropes(world: Dictionary, px: float, py: float, rigged_only: bool) -> Dictionary:
	var best: Dictionary = {}
	if world == null or not world.has("ropes"):
		return best
	var ropes: Array = world["ropes"]
	for rope in ropes:
		var rd: Dictionary = rope
		if rigged_only and not bool(rd.get("rigged", false)):
			continue
		if not rd.has("anchors"):
			continue
		var anchors: Array = rd["anchors"]
		if anchors.size() < 2:
			continue
		for s in range(anchors.size() - 1):
			var a: Dictionary = anchors[s]
			var b: Dictionary = anchors[s + 1]
			var c: Dictionary = _point_seg_closest(px, py, float(a["x"]), float(a["y"]), float(b["x"]), float(b["y"]))
			if best.is_empty() or float(c["d"]) < float(best["d"]):
				best = {"rope": rd, "seg_index": s, "t": float(c["t"]), "d": float(c["d"]), "x": float(c["x"]), "y": float(c["y"])}
	return best


static func _find_traverse(world: Dictionary, traverse_id: Variant) -> Dictionary:
	if world == null or not world.has("traverses") or traverse_id == null or str(traverse_id) == "":
		return {}
	var traverses: Array = world["traverses"]
	for trav in traverses:
		var td: Dictionary = trav
		if str(td.get("id", "")) == str(traverse_id):
			return td
	return {}


static func _traverse_point(trav: Dictionary, seg_index: int, t: float) -> Vector2:
	if trav.is_empty() or not trav.has("anchors"):
		return Vector2.ZERO
	var anchors: Array = trav["anchors"]
	if anchors.is_empty():
		return Vector2.ZERO
	if seg_index < 0 or seg_index >= anchors.size():
		var only: Dictionary = anchors[0]
		return Vector2(float(only["x"]), float(only["y"]))
	var a: Dictionary = anchors[seg_index]
	if seg_index + 1 >= anchors.size():
		return Vector2(float(a["x"]), float(a["y"]))
	var b: Dictionary = anchors[seg_index + 1]
	return Vector2(float(a["x"]) + (float(b["x"]) - float(a["x"])) * t, float(a["y"]) + (float(b["y"]) - float(a["y"])) * t + sin(t * PI) * 5.0)


static func _closest_on_traverses(world: Dictionary, px: float, py: float) -> Dictionary:
	var best: Dictionary = {}
	if world == null or not world.has("traverses"):
		return best
	var traverses: Array = world["traverses"]
	for trav in traverses:
		var td: Dictionary = trav
		if not td.has("anchors"):
			continue
		var anchors: Array = td["anchors"]
		if anchors.size() < 2:
			continue
		for s in range(anchors.size() - 1):
			var a: Dictionary = anchors[s]
			var b: Dictionary = anchors[s + 1]
			var c: Dictionary = _point_seg_closest(px, py, float(a["x"]), float(a["y"]), float(b["x"]), float(b["y"]))
			if best.is_empty() or float(c["d"]) < float(best["d"]):
				best = {"traverse": td, "seg_index": s, "t": float(c["t"]), "d": float(c["d"]), "x": float(c["x"]), "y": float(c["y"])}
	return best


static func _is_deep_water_at_pixel(world: Dictionary, px: float, py: float) -> bool:
	var ts: float = _tile_size(world)
	var col: int = int(floor(px / ts))
	var row: int = int(floor(py / ts))
	if _get_tile(world, col, row) != CaveConstants.Tile.WATER:
		return false
	if _get_tile(world, col, row + 1) == CaveConstants.Tile.WATER:
		return true
	var lo: int = col
	var hi: int = col
	while _get_tile(world, lo - 1, row) == CaveConstants.Tile.WATER:
		lo -= 1
	while _get_tile(world, hi + 1, row) == CaveConstants.Tile.WATER:
		hi += 1
	return (hi - lo + 1) >= 6


static func _water_surface_at(world: Dictionary, px: float, py: float) -> float:
	var ts: float = _tile_size(world)
	var row: int = int(floor(py / ts))
	var guard: int = 0
	while row > 0 and guard < 40:
		guard += 1
		if _get_tile(world, int(floor(px / ts)), row - 1) != CaveConstants.Tile.WATER:
			break
		row -= 1
	return float(row) * ts


static func _find_boat_by_id(world: Dictionary, boat_id: Variant) -> Dictionary:
	if world == null or not world.has("boats") or boat_id == null or str(boat_id) == "":
		return {}
	var boats: Array = world["boats"]
	for b in boats:
		var bd: Dictionary = b
		if str(bd.get("id", "")) == str(boat_id):
			return bd
	return {}


static func _find_boat_near(world: Dictionary, player: Dictionary, max_d: float) -> Dictionary:
	if world == null or not world.has("boats"):
		return {}
	var c: Vector2 = _player_center(player)
	var best: Dictionary = {}
	var bd: float = max_d
	var boats: Array = world["boats"]
	for b in boats:
		var boat: Dictionary = b
		var bx: float = float(boat.get("x", boat.get("spawn_x", NAN)))
		var by: float = float(boat.get("surface_y", boat.get("y", NAN)))
		if is_nan(bx) or is_nan(by):
			continue
		var d: float = _dist(c.x, c.y, bx, by)
		if d <= bd:
			bd = d
			best = boat
	return best


static func _sync_player_to_traverse(world: Dictionary, player: Dictionary) -> Vector2:
	var trav: Dictionary = _find_traverse(world, player.get("traverse_id", ""))
	if trav.is_empty():
		return Vector2.ZERO
	var pt: Vector2 = _traverse_point(trav, int(player.get("traverse_seg_index", 0)), float(player.get("traverse_t", 0.0)))
	player["x"] = pt.x - float(player["w"]) * 0.5
	player["y"] = pt.y + 4.0
	return pt


static func _sync_player_to_rope(world: Dictionary, player: Dictionary) -> Dictionary:
	var rope: Dictionary = _find_rope(world, player.get("rope_id", ""))
	if rope.is_empty():
		return {}
	var pt: Vector2 = _rope_point(rope, int(player.get("seg_index", 0)), float(player.get("rope_t", 0.0)))
	var ang: float = float(player.get("swing_angle", 0.0))
	var cx: float = pt.x + sin(ang) * PENDULUM_LEN
	var cy: float = pt.y + cos(ang) * PENDULUM_LEN
	player["x"] = cx - float(player["w"]) * 0.5
	player["y"] = cy - float(player["h"]) * 0.5
	return {"x": cx, "y": cy, "rope_point": pt}


static func _lamp_radius_tiles(player: Dictionary) -> float:
	if float(player.get("battery", 100.0)) <= 0.0:
		return 2.5
	var mode: String = str(player.get("lamp_mode", CaveConstants.LAMP_HIGH))
	if mode == CaveConstants.LAMP_LOW:
		return 5.0
	if mode == CaveConstants.LAMP_SPOT:
		return 10.0
	if mode == CaveConstants.LAMP_OFF:
		return 2.5
	return 8.0


static func _spawn_xy(world: Dictionary) -> Vector2:
	if world == null or not world.has("spawn"):
		return Vector2.ZERO
	var s: Variant = world["spawn"]
	if s is Vector2:
		return s
	if s is Dictionary:
		return Vector2(float(s.get("x", 0.0)), float(s.get("y", 0.0)))
	return Vector2.ZERO


static func create_player(world: Dictionary) -> Dictionary:
	var sp: Vector2 = _spawn_xy(world)
	return {
		"x": sp.x, "y": sp.y, "vx": 0.0, "vy": 0.0,
		"w": float(CaveConstants.PLAYER_W), "h": float(CaveConstants.PLAYER_H),
		"facing": 1, "on_ground": false, "coyote_timer": 0.0,
		"state": CaveConstants.STATE_GROUND, "anim_timer": 0.0, "frog_cycle": 0.0,
		"step_timer": 0.0, "rappel_sound_timer": 0.0, "ratchet_timer": 0.0,
		"boat_sound_timer": 0.0, "traverse_sound_timer": 0.0,
		"stamina": 100.0, "battery": 100.0, "lamp_mode": CaveConstants.LAMP_HIGH,
		"overheat": 0.0, "battery_warn_35": false, "battery_warn_15": false,
		"assist_mode": true,
		"rope_id": "", "seg_index": 0, "rope_t": 0.0,
		"swing_angle": 0.0, "swing_vel": 0.0, "pendulum_x": 0.0, "pendulum_y": 0.0,
		"traverse_id": "", "traverse_seg_index": 0, "traverse_t": 0.0,
		"boat_id": "", "cowstail_anchor_id": "", "active_maneuver": null,
		"checkpoint": Vector2(sp.x, sp.y),
		"nearby_interactable": null,
		"in_waterfall": false, "rub_warning": false, "fall_start_y": sp.y,
		"victory_shown": false,
		"warn_timer": 0.0, "overheat_toast_timer": 0.0, "rub_toast_timer": 0.0,
		"deep_water_toast_timer": 0.0,
		"stats": {"max_depth_m": 0.0, "maneuvers_completed": 0, "ropes_rigged": 0, "falls_caught": 0, "elapsed_sec": 0.0, "surveys_done": 0},
		"events": [],
	}


static func respawn_at_checkpoint(world: Dictionary, player: Dictionary) -> void:
	var cp: Vector2 = Vector2.ZERO
	var cpv: Variant = player.get("checkpoint", Vector2.ZERO)
	if cpv is Vector2:
		cp = cpv
	elif cpv is Dictionary:
		cp = Vector2(float(cpv.get("x", 0.0)), float(cpv.get("y", 0.0)))
	player["x"] = cp.x
	player["y"] = cp.y
	for lift in range(0, 21, 4):
		if not _rect_collides(world, float(player["x"]), float(player["y"]) - float(lift), float(player["w"]), float(player["h"])):
			player["y"] = float(player["y"]) - float(lift)
			break
	player["vx"] = 0.0
	player["vy"] = 0.0
	player["rope_id"] = ""
	player["seg_index"] = 0
	player["rope_t"] = 0.0
	player["traverse_id"] = ""
	player["traverse_seg_index"] = 0
	player["traverse_t"] = 0.0
	player["boat_id"] = ""
	player["swing_angle"] = 0.0
	player["swing_vel"] = 0.0
	player["pendulum_x"] = 0.0
	player["pendulum_y"] = 0.0
	player["cowstail_anchor_id"] = ""
	player["active_maneuver"] = null
	player["overheat"] = 0.0
	if float(player["h"]) <= float(CaveConstants.PLAYER_CRAWL_H):
		player["state"] = CaveConstants.STATE_CRAWL
	else:
		player["state"] = CaveConstants.STATE_GROUND
	player["stamina"] = maxf(float(player.get("stamina", 0.0)), 60.0)
	player["in_waterfall"] = false
	player["rub_warning"] = false
	player["on_ground"] = false
	player["coyote_timer"] = 0.0
	player["fall_start_y"] = float(player["y"])


static func get_player_world_pos(world: Dictionary, player: Dictionary) -> Vector2:
	var state: String = str(player.get("state", ""))
	var maneuver: Variant = player.get("active_maneuver", null)
	var is_trav_loop: bool = state == CaveConstants.STATE_MANEUVER and maneuver is Dictionary and str(maneuver.get("type", "")) == "traverse_loop"
	if state == CaveConstants.STATE_TRAVERSE or is_trav_loop:
		var tid: Variant = player.get("traverse_id", "")
		if (tid == null or str(tid) == "") and maneuver is Dictionary:
			tid = maneuver.get("traverse_id", "")
		var trv: Dictionary = _find_traverse(world, tid)
		if not trv.is_empty():
			var tpt: Vector2 = _traverse_point(trv, int(player.get("traverse_seg_index", 0)), float(player.get("traverse_t", 0.0)))
			player["pendulum_x"] = tpt.x
			player["pendulum_y"] = tpt.y
			return Vector2(tpt.x, tpt.y + 4.0 + float(player["h"]) * 0.5)
	if str(player.get("rope_id", "")) != "" and (state == CaveConstants.STATE_RAPPEL_STOP or state == CaveConstants.STATE_ASCEND_FROG or state == CaveConstants.STATE_MANEUVER):
		var rope: Dictionary = _find_rope(world, player.get("rope_id", ""))
		if not rope.is_empty():
			var pt: Vector2 = _rope_point(rope, int(player.get("seg_index", 0)), float(player.get("rope_t", 0.0)))
			player["pendulum_x"] = pt.x
			player["pendulum_y"] = pt.y
			var ang: float = float(player.get("swing_angle", 0.0))
			return Vector2(pt.x + sin(ang) * PENDULUM_LEN, pt.y + cos(ang) * PENDULUM_LEN)
	return _player_center(player)


static func get_rope_geometry(world: Dictionary, rope: Dictionary, player: Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if rope.is_empty() or not rope.has("anchors"):
		return pts
	var anchors: Array = rope["anchors"]
	for a in anchors:
		var ad: Dictionary = a
		pts.append(Vector2(float(ad["x"]), float(ad["y"])))
	if not player.is_empty() and str(player.get("rope_id", "")) == str(rope.get("id", "")) and anchors.size() >= 2:
		var pp: Vector2 = get_player_world_pos(world, player)
		var insert_at: int = clampi(int(player.get("seg_index", 0)) + 1, 1, pts.size() - 1)
		var prev: Vector2 = pts[insert_at - 1]
		var next: Vector2 = pts[insert_at]
		if _dist(pp.x, pp.y, prev.x, prev.y) > 1.5 and _dist(pp.x, pp.y, next.x, next.y) > 1.5:
			pts.insert(insert_at, pp)
	return pts


static func _make_steps(labels: Array) -> Array:
	var steps: Array = []
	for i in range(labels.size()):
		steps.append({"key": i + 1, "order": i, "label": str(labels[i]), "done": false})
	return steps


static func _make_randomized_steps(labels: Array) -> Array:
	var n: int = labels.size()
	var perm: Array = []
	for i in range(n):
		perm.append(i)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(n - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = int(perm[i])
		perm[i] = int(perm[j])
		perm[j] = tmp
	var is_identity: bool = true
	for i in range(n):
		if int(perm[i]) != i:
			is_identity = false
			break
	if is_identity and n >= 2:
		var tmp0: int = int(perm[0])
		perm[0] = int(perm[1])
		perm[1] = tmp0
	var steps: Array = []
	for key_idx in range(n):
		var order_idx: int = int(perm[key_idx])
		steps.append({"key": key_idx + 1, "order": order_idx, "label": str(labels[order_idx]), "done": false})
	return steps


static func _maneuver_def(mtype: String) -> Dictionary:
	if mtype == "rig_yhang":
		return {"title": "Y-Belay Kurulumu", "labels": [
			"İki spiti eşitleyip Y-Belay düğümünü kur",
			"Kısa göbek bağını Y-Belay istasyonuna bağla",
			"Statik SRT ipini kuyuya bırak ve desandörü bağla"]}
	if mtype == "rebelay_down":
		return {"title": "Ara İstasyon Geçişi (5 Adım)", "labels": [
			"Göbek bağı: Kısa göbek bağını istasyona bağla",
			"El cumarı: Desandörü sökmeden el cumarını üstteki ipe bağla",
			"Desandör: Desandörü alt ipe bağla ve kilitle",
			"Göbek bağı alma: Kısa göbek bağını istasyondan al",
			"Cumar alma: El cumarını üstteki ipten al ve inişe devam et"]}
	if mtype == "rebelay_up":
		return {"title": "Ara İstasyon Tırmanış Geçişi", "labels": [
			"Kısa göbek bağını istasyona bağla",
			"El cumarını üst ipe tak",
			"Desandörü üst ipe aktar",
			"Kısa göbek bağını al ve tırmanışa devam et"]}
	if mtype == "deviation":
		return {"title": "Yönlendirici (Deviation)", "labels": [
			"Uzun göbek bağıyla yönlendiriciyi sabitle",
			"Karabin/perlonu sistemin diğer tarafına aktar",
			"İpi şelaleden uzaklaştır ve devam et"]}
	if mtype == "enter_traverse":
		return {"title": "Dikey İpten Takılgeçe Geçiş", "labels": [
			"Uzun ve kısa göbek bağlarını takılgeçe bağla",
			"Desandörden çık ve takılgeçte ilerlemeye başla"]}
	if mtype == "exit_traverse_to_rope":
		return {"title": "Takılgeçten Dikey İpe Geçiş", "labels": [
			"Desandörü dikey ipe bağla ve kilitle",
			"Uzun ve kısa göbek bağlarını takılgeçten al, dikey hatta devam et"]}
	if mtype == "traverse_loop":
		return {"title": "Takılgeç Loop Geçişi", "labels": [
			"El cumarı: Sonraki loopa geçmek için el cumarını sonraki hatta bağla",
			"Uzun göbek bağını sonraki loopa aktar",
			"Kısa göbek bağını aktar, el cumarını al ve devam et"]}
	return {"title": "İp Düğümü (Kelebek Düğüm)", "labels": [
		"Düğüm üstüne el cumarı ve kısa göbek bağı bağla",
		"Desandörü düğümün öbür tarafına geçir",
		"Göbek bağını ve el cumarını al, devam et"]}


static func _anchor_by_id(rope: Dictionary, anchor_id: Variant) -> Dictionary:
	if rope.is_empty() or not rope.has("anchors") or anchor_id == null:
		return {}
	var anchors: Array = rope["anchors"]
	for a in anchors:
		var ad: Dictionary = a
		if str(ad.get("id", "")) == str(anchor_id):
			return ad
	return {}


static func _start_maneuver(world: Dictionary, player: Dictionary, opts: Dictionary, audio: Node) -> Dictionary:
	var mtype: String = str(opts.get("type", ""))
	var def: Dictionary = _maneuver_def(mtype)
	var is_randomized_bolt: bool = mtype == "rebelay_down" or mtype == "rebelay_up"
	var m: Dictionary = {
		"type": mtype, "kind": mtype,
		"rope_id": opts.get("rope_id", ""),
		"anchor_id": opts.get("anchor_id", ""),
		"target_seg_index": opts.get("target_seg_index", 0),
		"target_t": float(opts.get("target_t", 0.0)),
		"direction": str(opts.get("direction", "down")),
		"title": str(def["title"]), "steps": _make_randomized_steps(def["labels"]) if is_randomized_bolt else _make_steps(def["labels"]),
		"randomized": is_randomized_bolt,
		"current_step": 0,
		"from_seg_index": int(player.get("seg_index", 0)),
		"from_t": float(player.get("rope_t", 0.0)),
		"from_traverse_seg_index": int(player.get("traverse_seg_index", 0)),
		"from_traverse_t": float(player.get("traverse_t", 0.0)),
		"traverse_id": opts.get("traverse_id", ""),
		"traverse_seg_index": int(opts["traverse_seg_index"]) if opts.has("traverse_seg_index") and opts["traverse_seg_index"] != null else opts.get("target_seg_index", 0),
		"traverse_t": float(opts["traverse_t"]) if opts.has("traverse_t") and opts["traverse_t"] != null else float(opts.get("target_t", 0.0)),
		"safe_x": float(player["x"]), "safe_y": float(player["y"]),
		"prev_state": str(opts.get("prev_state", CaveConstants.STATE_RAPPEL_STOP)),
	}
	player["active_maneuver"] = m
	player["state"] = CaveConstants.STATE_MANEUVER
	player["swing_vel"] = float(player.get("swing_vel", 0.0)) * 0.3
	if mtype == "rig_yhang":
		player["seg_index"] = 0
		player["rope_t"] = 0.0
		player["swing_angle"] = 0.0
		player["swing_vel"] = 0.0
	elif mtype == "traverse_loop":
		if opts.get("traverse_id", "") != null and str(opts.get("traverse_id", "")) != "":
			player["traverse_id"] = opts["traverse_id"]
	elif mtype == "enter_traverse":
		if opts.get("rope_id", "") != null and str(opts.get("rope_id", "")) != "":
			player["rope_id"] = opts["rope_id"]
			_sync_player_to_rope(world, player)
	elif mtype == "exit_traverse_to_rope":
		if opts.get("traverse_id", "") != null and str(opts.get("traverse_id", "")) != "":
			player["traverse_id"] = opts["traverse_id"]
	elif opts.get("rope_id", "") != null and str(opts.get("rope_id", "")) != "":
		player["rope_id"] = opts["rope_id"]
		_sync_player_to_rope(world, player)
	return m


static func _bump_stat(player: Dictionary, key: String) -> void:
	var stats: Dictionary = player.get("stats", {})
	stats[key] = int(stats.get(key, 0)) + 1
	player["stats"] = stats


static func _complete_maneuver(world: Dictionary, player: Dictionary) -> void:
	var m: Variant = player.get("active_maneuver", null)
	if not (m is Dictionary):
		return
	var md: Dictionary = m
	var mtype: String = str(md.get("type", ""))
	var rope: Dictionary = _find_rope(world, md.get("rope_id", ""))
	var anchor: Dictionary = _anchor_by_id(rope, md.get("anchor_id", null)) if not rope.is_empty() else {}
	if mtype == "rig_yhang":
		if not rope.is_empty():
			rope["rigged"] = true
		if not anchor.is_empty():
			anchor["engaged"] = true
		player["checkpoint"] = Vector2(float(md["safe_x"]), float(md["safe_y"]))
		_bump_stat(player, "ropes_rigged")
		_bump_stat(player, "maneuvers_completed")
		player["rope_id"] = str(rope.get("id", "")) if not rope.is_empty() else ""
		player["seg_index"] = 0
		player["rope_t"] = 0.02
		player["swing_angle"] = 0.0
		player["swing_vel"] = 0.0
		player["state"] = CaveConstants.STATE_RAPPEL_STOP
		_sync_player_to_rope(world, player)
		_toast(player, "Y-Belay kuruldu! İpe bağlandın — S ile inişe devam edebilirsin.")
	elif mtype == "enter_traverse":
		if str(md.get("traverse_id", "")) != "":
			player["traverse_id"] = md["traverse_id"]
		player["traverse_seg_index"] = int(md.get("traverse_seg_index", md.get("target_seg_index", 0)))
		player["traverse_t"] = float(md.get("traverse_t", float(md.get("target_t", 0.0))))
		player["rope_id"] = ""
		player["cowstail_anchor_id"] = ""
		_bump_stat(player, "maneuvers_completed")
		player["state"] = CaveConstants.STATE_TRAVERSE
		player["vx"] = 0.0
		player["vy"] = 0.0
		player["on_ground"] = false
		_sync_player_to_traverse(world, player)
		_toast(player, "Takılgeçe geçildi — A/D ile ilerle, ara spitlerde el cumarıyla loop geç!")
	elif mtype == "exit_traverse_to_rope":
		player["rope_id"] = md.get("rope_id", "")
		player["seg_index"] = int(md.get("target_seg_index", 0))
		player["rope_t"] = float(md.get("target_t", 0.0))
		player["traverse_id"] = ""
		player["cowstail_anchor_id"] = ""
		_bump_stat(player, "maneuvers_completed")
		player["state"] = CaveConstants.STATE_RAPPEL_STOP
		player["swing_angle"] = 0.0
		player["swing_vel"] = 0.0
		player["vx"] = 0.0
		player["vy"] = 0.0
		player["on_ground"] = false
		_sync_player_to_rope(world, player)
		_toast(player, "Dikey hatta geçildi (Desandör) — S ile inebilir veya Q ile Cumar'a geçebilirsin.")
	elif mtype == "traverse_loop":
		if str(md.get("traverse_id", "")) != "":
			player["traverse_id"] = md["traverse_id"]
		player["traverse_seg_index"] = int(md.get("target_seg_index", 0))
		player["traverse_t"] = float(md.get("target_t", 0.0))
		_bump_stat(player, "maneuvers_completed")
		_sync_player_to_traverse(world, player)
		_toast(player, "Loop geçildi! Takılgeçte ilerlemeye devam et (A/D).")
	else:
		player["seg_index"] = int(md.get("target_seg_index", 0))
		player["rope_t"] = float(md.get("target_t", 0.0))
		_bump_stat(player, "maneuvers_completed")
		if mtype == "rebelay_down" or mtype == "rebelay_up":
			if not anchor.is_empty():
				player["checkpoint"] = Vector2(float(anchor["x"]) - float(player["w"]) * 0.5, float(anchor["y"]) - float(player["h"]) * 0.5)
			_toast(player, "Ara istasyon geçildi! Emniyet tamam, geçiş başarılı.")
		elif mtype == "deviation":
			_toast(player, "Deviation geçildi — ip şelaleden uzaklaştırıldı.")
		elif mtype == "knot":
			_toast(player, "İp düğümü geçildi!")
		_sync_player_to_rope(world, player)
	player["cowstail_anchor_id"] = ""
	player["active_maneuver"] = null
	if mtype == "rig_yhang" or mtype == "exit_traverse_to_rope":
		player["state"] = CaveConstants.STATE_RAPPEL_STOP
	elif mtype == "enter_traverse":
		player["state"] = CaveConstants.STATE_TRAVERSE
	else:
		var prev: String = str(md.get("prev_state", ""))
		player["state"] = prev if prev != "" else CaveConstants.STATE_RAPPEL_STOP
	if str(player["state"]) == CaveConstants.STATE_MANEUVER:
		player["state"] = CaveConstants.STATE_RAPPEL_STOP


static func _abort_maneuver(world: Dictionary, player: Dictionary) -> void:
	var m: Variant = player.get("active_maneuver", null)
	if not (m is Dictionary):
		return
	var md: Dictionary = m
	var mtype: String = str(md.get("type", ""))
	player["cowstail_anchor_id"] = ""
	player["active_maneuver"] = null
	if mtype == "rig_yhang":
		if str(md.get("prev_state", "")) == CaveConstants.STATE_TRAVERSE and str(md.get("traverse_id", "")) != "":
			player["traverse_id"] = md["traverse_id"]
			player["traverse_seg_index"] = int(md.get("from_traverse_seg_index", 0))
			player["traverse_t"] = float(md.get("from_traverse_t", 0.0))
			player["rope_id"] = ""
			player["state"] = CaveConstants.STATE_TRAVERSE
			_sync_player_to_traverse(world, player)
		else:
			player["x"] = float(md.get("safe_x", float(player["x"])))
			player["y"] = float(md.get("safe_y", float(player["y"])))
			player["rope_id"] = ""
			player["state"] = CaveConstants.STATE_GROUND
	elif mtype == "traverse_loop" or mtype == "exit_traverse_to_rope":
		if str(md.get("traverse_id", "")) != "":
			player["traverse_id"] = md["traverse_id"]
		player["traverse_seg_index"] = int(md.get("from_traverse_seg_index", 0))
		player["traverse_t"] = float(md.get("from_traverse_t", 0.0))
		player["rope_id"] = ""
		player["state"] = CaveConstants.STATE_TRAVERSE
		_sync_player_to_traverse(world, player)
	elif mtype == "enter_traverse":
		player["seg_index"] = int(md.get("from_seg_index", 0))
		player["rope_t"] = float(md.get("from_t", 0.0))
		if str(md.get("rope_id", "")) != "":
			player["rope_id"] = md["rope_id"]
		player["traverse_id"] = ""
		var ps: String = str(md.get("prev_state", ""))
		player["state"] = ps if ps != "" else CaveConstants.STATE_RAPPEL_STOP
		_sync_player_to_rope(world, player)
	else:
		player["seg_index"] = int(md.get("from_seg_index", 0))
		player["rope_t"] = float(md.get("from_t", 0.0))
		var ps2: String = str(md.get("prev_state", ""))
		player["state"] = ps2 if ps2 != "" else CaveConstants.STATE_RAPPEL_STOP
		_sync_player_to_rope(world, player)
	_toast(player, "Geçiş iptal edildi. İpe geri dönüldü.")


static func _update_maneuver(world: Dictionary, player: Dictionary, input: Dictionary, audio: Node) -> void:
	var m: Variant = player.get("active_maneuver", null)
	if not (m is Dictionary):
		player["state"] = CaveConstants.STATE_GROUND
		return
	var md: Dictionary = m
	var mtype: String = str(md.get("type", ""))
	player["swing_vel"] = float(player.get("swing_vel", 0.0)) * 0.92
	player["swing_angle"] = float(player.get("swing_angle", 0.0)) + float(player["swing_vel"]) * 0.016
	player["swing_angle"] = float(player["swing_angle"]) * 0.98
	if mtype == "traverse_loop" or mtype == "exit_traverse_to_rope":
		_sync_player_to_traverse(world, player)
	elif mtype != "rig_yhang":
		_sync_player_to_rope(world, player)
	if bool(input.get("rope_pressed", false)) or bool(input.get("escape_pressed", false)) or bool(input.get("escape", false)):
		_abort_maneuver(world, player)
		return
	var steps: Array = md.get("steps", [])
	var idx: int = int(md.get("current_step", 0))
	var pressed_key: int = 0
	for k in range(1, 6):
		if bool(input.get("step%d_pressed" % k, false)):
			pressed_key = k
			break
	var target_index: int = -1
	var correct_key: int = idx + 1
	for si in range(steps.size()):
		var sd: Dictionary = steps[si]
		var step_order: int = int(sd.get("order", si)) if sd.has("order") else si
		if step_order == idx:
			target_index = si
			correct_key = int(sd.get("key", idx + 1))
			break
	var advance: bool = pressed_key == correct_key or (bool(player.get("assist_mode", true)) and bool(input.get("interact_pressed", false)) and pressed_key == 0)
	if advance and idx < steps.size() and target_index >= 0:
		var st: Dictionary = steps[target_index]
		st["done"] = true
		steps[target_index] = st
		md["steps"] = steps
		var is_last: bool = idx >= steps.size() - 1
		if mtype == "rebelay_down" or mtype == "rebelay_up":
			if idx == 0:
				player["cowstail_anchor_id"] = md.get("anchor_id", "")
			if idx == 3:
				player["cowstail_anchor_id"] = ""
		else:
			if mtype == "rig_yhang":
				if idx == 1:
					player["cowstail_anchor_id"] = md.get("anchor_id", "")
			elif idx == 0:
				player["cowstail_anchor_id"] = md.get("anchor_id", "")
			if is_last and mtype != "rig_yhang":
				player["cowstail_anchor_id"] = ""
		if idx == 0:
			_sfx(audio, "play_carabiner")
		elif idx == 1:
			_sfx(audio, "play_ascend_click")
			_sfx(audio, "play_carabiner")
		else:
			_sfx(audio, "play_carabiner")
		md["current_step"] = idx + 1
		player["active_maneuver"] = md
		if int(md["current_step"]) >= steps.size():
			_complete_maneuver(world, player)
	elif bool(md.get("randomized", false)) and pressed_key > 0 and pressed_key != correct_key:
		md["current_step"] = 0
		for si2 in range(steps.size()):
			var rst: Dictionary = steps[si2]
			rst["done"] = false
			steps[si2] = rst
		md["steps"] = steps
		player["active_maneuver"] = md
		player["cowstail_anchor_id"] = ""
		_sfx(audio, "play_warn")
		_toast(player, "Yanlış sıra! Emniyet için bolt geçişi baştan başlatıldı.", "warn")
	elif not bool(player.get("assist_mode", true)) and pressed_key > 0 and pressed_key != correct_key:
		if float(player.get("warn_timer", 0.0)) <= 0.0:
			_toast(player, "Sıralamayı takip et: önce " + str(correct_key) + " tuşuna bas!", "warn")
			_sfx(audio, "play_warn")
			player["warn_timer"] = 1.5
	player["vx"] = 0.0
	player["vy"] = 0.0


static func _try_stand_up(world: Dictionary, player: Dictionary) -> bool:
	var feet_y: float = float(player["y"]) + float(player["h"])
	var stand_y: float = feet_y - float(CaveConstants.PLAYER_H)
	if _rect_collides(world, float(player["x"]), stand_y, float(player["w"]), float(CaveConstants.PLAYER_H)):
		return false
	player["y"] = stand_y
	player["h"] = float(CaveConstants.PLAYER_H)
	player["state"] = CaveConstants.STATE_GROUND
	return true


static func _enter_crawl(world: Dictionary, player: Dictionary) -> void:
	var feet_y: float = float(player["y"]) + float(player["h"])
	player["h"] = float(CaveConstants.PLAYER_CRAWL_H)
	player["y"] = feet_y - float(player["h"])
	player["state"] = CaveConstants.STATE_CRAWL


static func _move_body(world: Dictionary, player: Dictionary, dx: float, dy: float) -> Dictionary:
	var ts: float = _tile_size(world)
	var vy_before: float = float(player.get("vy", 0.0))
	var was_on_ground: bool = bool(player.get("on_ground", false))
	player["x"] = float(player["x"]) + dx
	if _rect_collides(world, float(player["x"]), float(player["y"]), float(player["w"]), float(player["h"])):
		var stepped: bool = false
		if was_on_ground or float(player.get("coyote_timer", 0.0)) > 0.0:
			for lift in range(1, 5):
				if not stepped and not _rect_collides(world, float(player["x"]), float(player["y"]) - float(lift), float(player["w"]), float(player["h"])):
					player["y"] = float(player["y"]) - float(lift)
					stepped = true
		if not stepped:
			if dx > 0.0:
				player["x"] = floorf((float(player["x"]) + float(player["w"])) / ts) * ts - float(player["w"]) - EPS
			elif dx < 0.0:
				player["x"] = (floorf(float(player["x"]) / ts) + 1.0) * ts + EPS
			player["vx"] = 0.0
	var landed: bool = false
	player["y"] = float(player["y"]) + dy
	if _rect_collides(world, float(player["x"]), float(player["y"]), float(player["w"]), float(player["h"])):
		if dy > 0.0:
			player["y"] = floorf((float(player["y"]) + float(player["h"])) / ts) * ts - float(player["h"])
			landed = true
		elif dy < 0.0:
			player["y"] = (floorf(float(player["y"]) / ts) + 1.0) * ts + EPS
		player["vy"] = 0.0
	player["on_ground"] = _rect_collides(world, float(player["x"]), float(player["y"]) + 1.0, float(player["w"]), float(player["h"]))
	return {"landed": landed, "vy_before": vy_before}


static func _handle_landing(world: Dictionary, player: Dictionary, vy_before: float, audio: Node) -> bool:
	if vy_before > float(CaveConstants.SAFE_FALL_SPEED):
		_bump_stat(player, "falls_caught")
		_sfx(audio, "play_land", true)
		_sfx(audio, "play_warn")
		_toast(player, "Sert düşüş! Ekipman kontrol edildi, son istasyona dönülüyor...", "warn")
		respawn_at_checkpoint(world, player)
		return true
	if vy_before > 170.0:
		_sfx(audio, "play_land", true)
	elif vy_before > 60.0:
		_sfx(audio, "play_land", false)
	return false


static func _attach_to_rope(world: Dictionary, player: Dictionary, input: Dictionary, audio: Node) -> bool:
	var c: Vector2 = _player_center(player)
	var hit: Dictionary = _closest_on_ropes(world, c.x, c.y, true)
	if hit.is_empty():
		return false
	var anchors: Array = hit["rope"].get("anchors", [])
	if anchors.is_empty():
		return false
	var head: Dictionary = anchors[0]
	var near_head: bool = _dist(c.x, c.y, float(head["x"]), float(head["y"])) <= 34.0
	if float(hit["d"]) > 34.0 and not near_head:
		return false
	player["rope_id"] = str(hit["rope"].get("id", ""))
	player["seg_index"] = int(hit["seg_index"])
	player["rope_t"] = float(hit["t"])
	player["swing_angle"] = 0.0
	player["swing_vel"] = 0.0
	player["cowstail_anchor_id"] = ""
	if near_head or float(hit["t"]) <= 0.3:
		player["state"] = CaveConstants.STATE_RAPPEL_STOP
	elif bool(input.get("up", false)):
		player["state"] = CaveConstants.STATE_ASCEND_FROG
	else:
		player["state"] = CaveConstants.STATE_RAPPEL_STOP
	player["vx"] = 0.0
	player["vy"] = 0.0
	_sync_player_to_rope(world, player)
	_sfx(audio, "play_carabiner")
	if str(player["state"]) == CaveConstants.STATE_ASCEND_FROG:
		_sfx(audio, "play_ascend_click")
	_toast(player, "Cumar tırmanışına geçildi." if str(player["state"]) == CaveConstants.STATE_ASCEND_FROG else "İpe bağlandın: Desandör ile iniş (S: in, Q: Cumar).")
	return true


static func _find_survey_near(world: Dictionary, player: Dictionary, max_d: float) -> Dictionary:
	if not world.has("surveys"):
		return {}
	var c: Vector2 = _player_center(player)
	var best: Dictionary = {}
	var bd: float = max_d
	var surveys: Array = world["surveys"]
	for s in surveys:
		var sd: Dictionary = s
		if bool(sd.get("scanned", false)):
			continue
		var d: float = _dist(c.x, c.y, float(sd.get("x", 0.0)), float(sd.get("y", 0.0)))
		if d <= bd:
			bd = d
			best = sd
	return best


static func _find_camp_near(world: Dictionary, player: Dictionary, max_d: float) -> Dictionary:
	if not world.has("camps"):
		return {}
	var c: Vector2 = _player_center(player)
	var best: Dictionary = {}
	var bd: float = max_d
	var camps: Array = world["camps"]
	for s in camps:
		var sd: Dictionary = s
		var d: float = _dist(c.x, c.y, float(sd.get("x", 0.0)), float(sd.get("y", 0.0)))
		if d <= bd:
			bd = d
			best = sd
	return best


static func _find_yhang_near(world: Dictionary, player: Dictionary, max_d: float, rigged: bool) -> Dictionary:
	if not world.has("ropes"):
		return {}
	var c: Vector2 = _player_center(player)
	var best: Dictionary = {}
	var bd: float = max_d
	var ropes: Array = world["ropes"]
	for rope in ropes:
		var rd: Dictionary = rope
		if bool(rd.get("rigged", false)) != rigged:
			continue
		if not rd.has("anchors") or rd["anchors"].is_empty():
			continue
		var a: Dictionary = rd["anchors"][0]
		var d: float = _dist(c.x, c.y, float(a["x"]), float(a["y"]))
		if d <= bd:
			bd = d
			best = rd
	return best


static func _scan_survey(world: Dictionary, player: Dictionary, survey: Dictionary, audio: Node) -> void:
	survey["scanned"] = true
	_sfx(audio, "play_survey_scan")
	var done: int = 0
	var total: int = 0
	if world.has("surveys"):
		var surveys: Array = world["surveys"]
		total = surveys.size()
		for s in surveys:
			if bool(s.get("scanned", false)):
				done += 1
	var stats: Dictionary = player.get("stats", {})
	stats["surveys_done"] = done
	player["stats"] = stats
	player["checkpoint"] = Vector2(float(player["x"]), float(player["y"]))
	_toast(player, "Ölçüm kaydedildi: " + str(survey.get("name", "Ölçüm noktası")) + " (" + str(done) + "/" + str(total) + ")")
	if done >= 6 and total >= 6 and not bool(player.get("victory_shown", false)):
		player["victory_shown"] = true
		var ev: Array = player.get("events", [])
		ev.append({"type": "victory"})
		player["events"] = ev


static func _rest_at_camp(world: Dictionary, player: Dictionary, _camp: Dictionary) -> void:
	player["battery"] = 100.0
	player["stamina"] = 100.0
	if world.has("ropes"):
		var ropes: Array = world["ropes"]
		for rope in ropes:
			var rd: Dictionary = rope
			rd["integrity"] = float(rd.get("max_integrity", 100.0))
	player["checkpoint"] = Vector2(float(player["x"]), float(player["y"]))
	player["battery_warn_35"] = false
	player["battery_warn_15"] = false
	_toast(player, "Kampta dinlenildi (Üçgen Gri Çadır): piller %100 yenilendi, enerji doldu, ipler onarıldı!")


static func _board_boat(_world: Dictionary, player: Dictionary, boat: Dictionary, audio: Node) -> bool:
	player["boat_id"] = str(boat.get("id", ""))
	player["state"] = CaveConstants.STATE_BOAT
	player["vx"] = 0.0
	player["vy"] = 0.0
	player["on_ground"] = false
	if boat.has("surface_y"):
		player["x"] = float(boat.get("x", float(boat.get("spawn_x", 0.0)))) - float(player["w"]) * 0.5
		player["y"] = float(boat["surface_y"]) - float(player["h"]) - 2.0
	_sfx(audio, "play_footstep", true)
	_toast(player, "Bota bindin! A/D ile kürek çek, karşı kıyıda E ile in.")
	return true


static func _ground_interact(world: Dictionary, player: Dictionary, audio: Node) -> bool:
	var survey: Dictionary = _find_survey_near(world, player, 24.0)
	if not survey.is_empty():
		_scan_survey(world, player, survey, audio)
		return true
	var camp: Dictionary = _find_camp_near(world, player, 28.0)
	if not camp.is_empty():
		_rest_at_camp(world, player, camp)
		return true
	var boat: Dictionary = _find_boat_near(world, player, 44.0)
	if not boat.is_empty():
		return _board_boat(world, player, boat, audio)
	var unrigged: Dictionary = _find_yhang_near(world, player, 32.0, false)
	if not unrigged.is_empty():
		var anchors: Array = unrigged.get("anchors", [])
		var head: Dictionary = anchors[0] if not anchors.is_empty() else {}
		_start_maneuver(world, player, {"type": "rig_yhang", "rope_id": str(unrigged.get("id", "")), "anchor_id": str(head.get("id", "")), "target_seg_index": 0, "target_t": 0.0, "direction": "down", "prev_state": CaveConstants.STATE_GROUND}, audio)
		player["rope_id"] = ""
		_toast(player, "Y-Belay kurulumu: istasyon adımlarını sırayla tamamla.")
		return true
	if _attach_to_traverse(world, player, {}, audio):
		return true
	return _attach_to_rope(world, player, {}, audio)


static func _update_ground(world: Dictionary, player: Dictionary, input: Dictionary, dt: float, audio: Node) -> void:
	var crawling: bool = str(player.get("state", "")) == CaveConstants.STATE_CRAWL
	var in_water_now: bool = _rect_overlaps_tile(world, float(player["x"]), float(player["y"]), float(player["w"]), float(player["h"]), CaveConstants.Tile.WATER)
	var pc0: Vector2 = _player_center(player)
	var deep_water: bool = in_water_now and _is_deep_water_at_pixel(world, pc0.x, pc0.y)
	player["deep_water_toast_timer"] = float(player.get("deep_water_toast_timer", 0.0)) - dt
	if deep_water and float(player["deep_water_toast_timer"]) <= 0.0:
		_toast(player, "Burası derin sulu geçiş! Kıyıdaki şişme bota [E] ile binip kürek çekebilirsin.", "warn")
		player["deep_water_toast_timer"] = 6.0
	if bool(input.get("down", false)) and not crawling and (bool(player.get("on_ground", false)) or float(player.get("coyote_timer", 0.0)) > 0.0):
		_enter_crawl(world, player)
		crawling = true
		_sfx(audio, "play_footstep", true)
	elif not bool(input.get("down", false)) and crawling:
		if _try_stand_up(world, player):
			crawling = false
			_sfx(audio, "play_carabiner")
	if bool(input.get("interact_pressed", false)):
		if _ground_interact(world, player, audio):
			return
	if bool(input.get("rope_pressed", false)):
		if _attach_to_traverse(world, player, {}, audio):
			return
		if _attach_to_rope(world, player, input, audio):
			return
	var speed: float = float(CaveConstants.CRAWL_SPEED) if crawling else float(CaveConstants.WALK_SPEED)
	if deep_water:
		speed *= 0.35
	elif in_water_now:
		speed *= 0.85
	var dir: int = 0
	if bool(input.get("left", false)):
		dir -= 1
	if bool(input.get("right", false)):
		dir += 1
	var target_vx: float = float(dir) * speed
	var accel: float = 900.0 if bool(player.get("on_ground", false)) else 480.0
	if target_vx > float(player["vx"]):
		player["vx"] = minf(target_vx, float(player["vx"]) + accel * dt)
	elif target_vx < float(player["vx"]):
		player["vx"] = maxf(target_vx, float(player["vx"]) - accel * dt)
	if dir != 0:
		player["facing"] = dir
	if deep_water:
		player["vy"] = float(player["vy"]) + float(CaveConstants.GRAVITY) * 0.22 * dt
		player["vy"] = float(player["vy"]) * maxf(0.0, 1.0 - 2.4 * dt)
		player["vy"] = clampf(float(player["vy"]), -160.0, 45.0)
		if not bool(player.get("on_ground", false)) and float(player["vy"]) > -40.0:
			var surf_y: float = _water_surface_at(world, float(player["x"]) + float(player["w"]) * 0.5, float(player["y"]) + float(player["h"]) * 0.5)
			var feet_now: float = float(player["y"]) + float(player["h"])
			player["vy"] = float(player["vy"]) + clampf((surf_y + 10.0 - feet_now) * 4.0, -220.0, 220.0) * dt
	else:
		player["vy"] = minf(float(player["vy"]) + float(CaveConstants.GRAVITY) * dt, float(CaveConstants.MAX_FALL_SPEED))
	var was_falling: bool = str(player.get("state", "")) == CaveConstants.STATE_FALLING
	if not crawling and bool(input.get("jump_pressed", false)):
		if deep_water:
			player["vy"] = -148.0
			_sfx(audio, "play_jump")
		elif bool(player.get("on_ground", false)) or float(player.get("coyote_timer", 0.0)) > 0.0:
			player["vy"] = float(CaveConstants.JUMP_SPEED)
			player["on_ground"] = false
			player["coyote_timer"] = 0.0
			_sfx(audio, "play_jump")
	if not bool(player.get("on_ground", false)) and float(player["vy"]) > 70.0 and not was_falling:
		player["fall_start_y"] = float(player["y"])
	player["anim_timer"] = float(player.get("anim_timer", 0.0)) + dt * (1.0 if absf(float(player["vx"])) > 5.0 else 0.25)
	var res: Dictionary = _move_body(world, player, float(player["vx"]) * dt, float(player["vy"]) * dt)
	if bool(res["landed"]) and (was_falling or float(res["vy_before"]) > 60.0):
		if _handle_landing(world, player, float(res["vy_before"]), audio):
			return
	if bool(player.get("on_ground", false)):
		player["coyote_timer"] = 0.10
		if crawling:
			player["state"] = CaveConstants.STATE_CRAWL
		else:
			player["state"] = CaveConstants.STATE_GROUND
		if crawling and dir != 0:
			player["stamina"] = float(player["stamina"]) - 1.6 * dt
		else:
			player["stamina"] = float(player["stamina"]) + (4.5 if dir == 0 else 1.8) * dt
	else:
		player["coyote_timer"] = float(player.get("coyote_timer", 0.0)) - dt
		if float(player["vy"]) > 90.0:
			player["state"] = CaveConstants.STATE_FALLING
		elif crawling:
			player["state"] = CaveConstants.STATE_CRAWL
		elif str(player.get("state", "")) != CaveConstants.STATE_FALLING:
			player["state"] = CaveConstants.STATE_GROUND
	if (bool(player.get("on_ground", false)) or deep_water) and absf(float(player["vx"])) > 5.0:
		player["step_timer"] = float(player.get("step_timer", 0.0)) - dt
		if float(player["step_timer"]) <= 0.0:
			_sfx(audio, "play_footstep", crawling or in_water_now)
			player["step_timer"] = 0.36 if crawling else 0.24
	else:
		player["step_timer"] = 0.0


static func _ground_below_within(world: Dictionary, player: Dictionary, max_px: float) -> float:
	var feet_y: float = float(player["y"]) + float(player["h"])
	var xs: Array = [float(player["x"]) + float(player["w"]) * 0.5, float(player["x"]) + 2.0, float(player["x"]) + float(player["w"]) - 2.0]
	var d: float = 4.0
	while d <= max_px:
		for xv in xs:
			if _is_solid_at_pixel(world, float(xv), feet_y + d):
				return d
		d += 4.0
	return INF


static func _can_detach_safely(world: Dictionary, player: Dictionary, rope: Dictionary) -> bool:
	if bool(player.get("on_ground", false)):
		return true
	if _ground_below_within(world, player, 20.0) < INF:
		return true
	var c: Vector2 = _player_center(player)
	if not rope.is_empty() and rope.has("anchors") and not rope["anchors"].is_empty():
		var head: Dictionary = rope["anchors"][0]
		if _dist(c.x, c.y, float(head["x"]), float(head["y"])) <= 28.0:
			return true
	if not rope.is_empty() and rope.has("anchors") and not rope["anchors"].is_empty():
		var anchors: Array = rope["anchors"]
		var last: Dictionary = anchors[anchors.size() - 1]
		if str(last.get("type", "")) == CaveConstants.ANCHOR_BOTTOM_END and float(player.get("rope_t", 0.0)) >= 0.95 and int(player.get("seg_index", 0)) == anchors.size() - 2:
			return true
	return false


static func _detach_from_rope(world: Dictionary, player: Dictionary, leap: bool, audio: Node) -> void:
	var vx: float = sin(float(player.get("swing_angle", 0.0))) * 140.0 + float(player.get("swing_vel", 0.0)) * 18.0
	var vy: float = 0.0
	if leap:
		var dirv: int = int(player.get("facing", 1))
		if dirv == 0:
			dirv = 1
		vx = float(dirv) * 95.0 + sin(float(player.get("swing_angle", 0.0))) * 120.0
		vy = -72.0
		_sfx(audio, "play_jump")
	else:
		_sfx(audio, "play_carabiner")
	player["rope_id"] = ""
	player["swing_angle"] = 0.0
	player["swing_vel"] = 0.0
	player["cowstail_anchor_id"] = ""
	player["vx"] = clampf(vx, -160.0, 160.0)
	player["vy"] = vy
	player["fall_start_y"] = float(player["y"])
	player["state"] = CaveConstants.STATE_FALLING if leap else CaveConstants.STATE_GROUND
	player["on_ground"] = false
	player["coyote_timer"] = 0.0


static func _find_floor_spot_near(world: Dictionary, w: float, h: float, cx: float, cy: float, max_down_px: float) -> Dictionary:
	var ts: float = _tile_size(world)
	var offsets: Array = [0.0, -16.0, 16.0, -24.0, 24.0, -32.0, 32.0, -40.0, 40.0]
	for off in offsets:
		var cand_x: float = cx + float(off) - w * 0.5
		var col: int = int(floor((cx + float(off)) / ts))
		var row_top: int = int(floor(cy / ts)) - 2
		var row_bot: int = int(floor((cy + maxf(0.0, max_down_px)) / ts)) + 1
		for row in range(row_top, row_bot + 1):
			if not _is_solid_tile_id(_get_tile(world, col, row)):
				continue
			var top_y: float = float(row) * ts
			var cand_y: float = top_y - h
			if not _rect_collides(world, cand_x, cand_y, w, h):
				return {"x": cand_x, "y": cand_y}
	return {}


static func _attach_to_traverse(world: Dictionary, player: Dictionary, hit_in: Dictionary, audio: Node) -> bool:
	var c: Vector2 = _player_center(player)
	var h: Dictionary = hit_in if not hit_in.is_empty() else _closest_on_traverses(world, c.x, c.y)
	if h.is_empty() or float(h["d"]) > 34.0:
		return false
	if str(player.get("state", "")) == CaveConstants.STATE_CRAWL or float(player["h"]) <= float(CaveConstants.PLAYER_CRAWL_H):
		if not _try_stand_up(world, player):
			return false
	player["traverse_id"] = str(h["traverse"].get("id", ""))
	player["traverse_seg_index"] = int(h["seg_index"])
	player["traverse_t"] = float(h["t"])
	player["rope_id"] = ""
	player["cowstail_anchor_id"] = ""
	player["state"] = CaveConstants.STATE_TRAVERSE
	player["vx"] = 0.0
	player["vy"] = 0.0
	player["on_ground"] = false
	_sync_player_to_traverse(world, player)
	_sfx(audio, "play_carabiner")
	_toast(player, "Takılgeçe bağlandın: uzun ve kısa göbek bağları takılı (A/D: yatay hareket, R: çık).")
	return true


static func _near_traverse_end(world: Dictionary, player: Dictionary, trav: Dictionary) -> bool:
	if trav.is_empty() or not trav.has("anchors"):
		return false
	var c: Vector2 = _player_center(player)
	var anchors: Array = trav["anchors"]
	for a in anchors:
		var ad: Dictionary = a
		if str(ad.get("type", "")) == CaveConstants.ANCHOR_TRAVERSE_END and _dist(c.x, c.y, float(ad["x"]), float(ad["y"])) <= 28.0:
			return true
	return false


static func _snap_feet_to_floor(world: Dictionary, player: Dictionary, max_drop: float = 56.0) -> bool:
	var ts: float = _tile_size(world)
	var pw: float = float(CaveConstants.PLAYER_W)
	var ph: float = float(CaveConstants.PLAYER_H)
	var offsets: Array = [0.0, -6.0, 6.0, -12.0, 12.0, -18.0, 18.0]
	for off in offsets:
		var cand_x: float = float(player["x"]) + float(off)
		var feet_y: float = float(player["y"]) + float(player["h"])
		var d: float = 0.0
		while d <= max_drop:
			var probe_y: float = feet_y + d
			var probe_x: float = cand_x + pw * 0.5
			var tile_row: int = int(floor(probe_y / ts))
			var tile_col: int = int(floor(probe_x / ts))
			if _is_solid_tile_id(_get_tile(world, tile_col, tile_row)):
				var floor_y: float = float(tile_row) * ts
				var py: float = floor_y - ph
				if not _rect_collides(world, cand_x, py, pw, ph):
					player["x"] = cand_x
					player["y"] = py
					player["h"] = ph
					player["vx"] = 0.0
					player["vy"] = 0.0
					player["on_ground"] = true
					player["state"] = CaveConstants.STATE_GROUND
					player["traverse_id"] = ""
					player["cowstail_anchor_id"] = ""
					return true
			d += 2.0
	return false


static func _update_traverse(world: Dictionary, player: Dictionary, input: Dictionary, dt: float, audio: Node) -> void:
	var trav: Dictionary = _find_traverse(world, player.get("traverse_id", ""))
	if trav.is_empty():
		player["traverse_id"] = ""
		player["state"] = CaveConstants.STATE_GROUND
		return
	if bool(input.get("rope_pressed", false)) or bool(input.get("interact_pressed", false)):
		var c0: Vector2 = _player_center(player)
		if bool(input.get("rope_pressed", false)) and bool(input.get("shift", false)):
			var dirv: int = int(player.get("facing", 1))
			if dirv == 0:
				dirv = 1
			player["traverse_id"] = ""
			player["vx"] = float(dirv) * 95.0
			player["vy"] = -72.0
			player["fall_start_y"] = float(player["y"])
			player["state"] = CaveConstants.STATE_FALLING
			player["on_ground"] = false
			player["coyote_timer"] = 0.0
			_sfx(audio, "play_jump")
			return
		var rh: Dictionary = _closest_on_ropes(world, c0.x, c0.y, true)
		if not rh.is_empty() and float(rh["d"]) <= 48.0:
			var ranchors: Array = rh["rope"].get("anchors", [])
			var anchor_at_seg: Dictionary = ranchors[int(rh["seg_index"])] if int(rh["seg_index"]) < ranchors.size() else {}
			_start_maneuver(world, player, {"type": "exit_traverse_to_rope", "rope_id": str(rh["rope"].get("id", "")), "anchor_id": str(anchor_at_seg.get("id", "")), "target_seg_index": int(rh["seg_index"]), "target_t": float(rh["t"]), "traverse_id": str(trav.get("id", "")), "direction": "down", "prev_state": CaveConstants.STATE_TRAVERSE}, audio)
			_toast(player, "Dikey hatta geçiş: önce desandörü ipe bağla ve kilitle.")
			return
		if bool(input.get("interact_pressed", false)):
			var unrigged: Dictionary = _find_yhang_near(world, player, 48.0, false)
			if not unrigged.is_empty():
				var uanchors: Array = unrigged.get("anchors", [])
				var u_head: Dictionary = uanchors[0] if not uanchors.is_empty() else {}
				_start_maneuver(world, player, {"type": "rig_yhang", "rope_id": str(unrigged.get("id", "")), "anchor_id": str(u_head.get("id", "")), "target_seg_index": 0, "target_t": 0.0, "traverse_id": str(trav.get("id", "")), "direction": "down", "prev_state": CaveConstants.STATE_TRAVERSE}, audio)
				player["traverse_id"] = ""
				player["rope_id"] = ""
				_toast(player, "Y-Belay kurulumu: istasyon adımlarını sırayla tamamla.")
				return
		if bool(input.get("rope_pressed", false)) and (_near_traverse_end(world, player, trav) or _ground_below_within(world, player, 44.0) <= 44.0):
			if _snap_feet_to_floor(world, player):
				_sfx(audio, "play_carabiner")
				_toast(player, "Takılgeçten sağlam zemine çıktın.")
				return
			var spot: Dictionary = _find_floor_spot_near(world, float(player["w"]), float(player["h"]), c0.x, c0.y, 60.0)
			player["traverse_id"] = ""
			player["cowstail_anchor_id"] = ""
			if not spot.is_empty():
				player["x"] = float(spot["x"])
				player["y"] = float(spot["y"])
			player["vx"] = 0.0
			player["vy"] = 0.0
			player["state"] = CaveConstants.STATE_GROUND
			player["on_ground"] = false
			_sfx(audio, "play_carabiner")
			_toast(player, "Takılgeçten sağlam zemine çıktın.")
			return
		_toast(player, "Boşluktasın! Takılgeç ucuna, sağlam balkona veya dikey ipe ulaş (R/E: dikey hat, Shift+R: atla).", "warn")
		_sfx(audio, "play_warn")
		return
	var dir: int = 0
	if bool(input.get("left", false)):
		dir -= 1
	if bool(input.get("right", false)):
		dir += 1
	var moving: bool = dir != 0
	if moving:
		player["facing"] = dir
		var seg_len: float = _seg_length(trav, int(player.get("traverse_seg_index", 0)))
		var spd: float = float(CaveConstants.TRAVERSE_SPEED) if float(CaveConstants.TRAVERSE_SPEED) != 0.0 else 48.0
		player["traverse_t"] = float(player.get("traverse_t", 0.0)) + float(dir) * spd * dt / seg_len
		player["step_timer"] = float(player.get("step_timer", 0.0)) - dt
		if float(player["step_timer"]) <= 0.0:
			_sfx(audio, "play_ascend_click")
			_sfx(audio, "play_carabiner")
			player["step_timer"] = 0.22
	else:
		player["step_timer"] = 0.0
	player["anim_timer"] = float(player.get("anim_timer", 0.0)) + dt * (1.0 if moving else 0.2)
	var anchors2: Array = trav.get("anchors", [])
	if dir > 0 and float(player["traverse_t"]) >= 0.98:
		var a_next: Dictionary = anchors2[int(player["traverse_seg_index"]) + 1] if int(player.get("traverse_seg_index", 0)) + 1 < anchors2.size() else {}
		if not a_next.is_empty() and str(a_next.get("type", "")) == CaveConstants.ANCHOR_TRAVERSE_BOLT and int(player["traverse_seg_index"]) + 1 < anchors2.size() - 1:
			player["traverse_t"] = 0.98
			_sync_player_to_traverse(world, player)
			_start_maneuver(world, player, {"type": "traverse_loop", "traverse_id": str(trav.get("id", "")), "anchor_id": str(a_next.get("id", "")), "target_seg_index": int(player["traverse_seg_index"]) + 1, "target_t": 0.02, "direction": "right", "prev_state": CaveConstants.STATE_TRAVERSE}, audio)
			_toast(player, "Takılgeç loopu: " + str(a_next.get("label", "Ara spit")) + " — geçiş adımlarını uygula (1-5).")
			return
	elif dir < 0 and float(player["traverse_t"]) <= 0.02:
		var a_prev: Dictionary = anchors2[int(player.get("traverse_seg_index", 0))] if int(player.get("traverse_seg_index", 0)) < anchors2.size() else {}
		if not a_prev.is_empty() and str(a_prev.get("type", "")) == CaveConstants.ANCHOR_TRAVERSE_BOLT and int(player["traverse_seg_index"]) > 0:
			player["traverse_t"] = 0.02
			_sync_player_to_traverse(world, player)
			_start_maneuver(world, player, {"type": "traverse_loop", "traverse_id": str(trav.get("id", "")), "anchor_id": str(a_prev.get("id", "")), "target_seg_index": int(player["traverse_seg_index"]) - 1, "target_t": 0.98, "direction": "left", "prev_state": CaveConstants.STATE_TRAVERSE}, audio)
			_toast(player, "Takılgeç loopu: " + str(a_prev.get("label", "Ara spit")) + " — geçiş adımlarını uygula (1-5).")
			return
	player["traverse_t"] = clampf(float(player.get("traverse_t", 0.0)), 0.0, 1.0)
	_sync_player_to_traverse(world, player)
	player["vx"] = 0.0
	player["vy"] = 0.0
	player["on_ground"] = false


static func _is_intermediate(anchor: Dictionary) -> bool:
	var ty: String = str(anchor.get("type", ""))
	return ty == CaveConstants.ANCHOR_REBELAY or ty == CaveConstants.ANCHOR_DEVIATION or ty == CaveConstants.ANCHOR_KNOT


static func _check_rope_ends(world: Dictionary, player: Dictionary, rope: Dictionary, delta_t: float, audio: Node) -> void:
	var anchors: Array = rope.get("anchors", [])
	var si: int = int(player.get("seg_index", 0))
	if si < 0 or si + 1 >= anchors.size():
		return
	var a0: Dictionary = anchors[si]
	var a1: Dictionary = anchors[si + 1]
	if delta_t > 0.0 and float(player["rope_t"]) >= 0.98:
		if _is_intermediate(a1):
			player["rope_t"] = 0.98
			var mtype: String = "deviation" if str(a1.get("type", "")) == CaveConstants.ANCHOR_DEVIATION else ("knot" if str(a1.get("type", "")) == CaveConstants.ANCHOR_KNOT else "rebelay_down")
			_start_maneuver(world, player, {"type": mtype, "rope_id": str(rope.get("id", "")), "anchor_id": str(a1.get("id", "")), "target_seg_index": si + 1, "target_t": 0.02, "direction": "down", "prev_state": CaveConstants.STATE_RAPPEL_STOP}, audio)
			_toast(player, "İstasyon: " + str(a1.get("label", "")) + " — geçiş adımlarını uygula (1-5).")
		elif str(a1.get("type", "")) == CaveConstants.ANCHOR_BOTTOM_END:
			player["rope_t"] = 1.0
	elif delta_t < 0.0 and float(player["rope_t"]) <= 0.02:
		if _is_intermediate(a0):
			player["rope_t"] = 0.02
			var utype: String = "deviation" if str(a0.get("type", "")) == CaveConstants.ANCHOR_DEVIATION else ("knot" if str(a0.get("type", "")) == CaveConstants.ANCHOR_KNOT else "rebelay_up")
			_start_maneuver(world, player, {"type": utype, "rope_id": str(rope.get("id", "")), "anchor_id": str(a0.get("id", "")), "target_seg_index": si - 1, "target_t": 0.98, "direction": "up", "prev_state": CaveConstants.STATE_ASCEND_FROG}, audio)
			_toast(player, "İstasyon: " + str(a0.get("label", "")) + " — geçiş adımlarını uygula (1-5).")
		elif str(a0.get("type", "")) == CaveConstants.ANCHOR_Y_HANG:
			player["rope_t"] = 0.0
	player["rope_t"] = clampf(float(player["rope_t"]), 0.0, 1.0)


static func _update_rope(world: Dictionary, player: Dictionary, input: Dictionary, dt: float, audio: Node) -> void:
	var rope: Dictionary = _find_rope(world, player.get("rope_id", ""))
	if rope.is_empty():
		player["rope_id"] = ""
		player["state"] = CaveConstants.STATE_GROUND
		return
	if bool(input.get("interact_pressed", false)):
		var tc: Vector2 = _player_center(player)
		var th: Dictionary = _closest_on_traverses(world, tc.x, tc.y)
		if not th.is_empty() and float(th["d"]) <= 48.0:
			var tanchors: Array = th["traverse"].get("anchors", [])
			var t_anchor: Dictionary = tanchors[int(th["seg_index"])] if int(th["seg_index"]) < tanchors.size() else {}
			_start_maneuver(world, player, {"type": "enter_traverse", "rope_id": str(rope.get("id", "")), "anchor_id": str(t_anchor.get("id", "")), "target_seg_index": int(th["seg_index"]), "target_t": float(th["t"]), "traverse_id": str(th["traverse"].get("id", "")), "traverse_seg_index": int(th["seg_index"]), "traverse_t": float(th["t"]), "direction": "down", "prev_state": str(player.get("state", CaveConstants.STATE_RAPPEL_STOP))}, audio)
			_toast(player, "Takılgeçe geçiş: önce uzun ve kısa göbek bağlarını takılgeçe bağla.")
			return
	if bool(input.get("mode_switch_pressed", false)):
		if str(player.get("state", "")) == CaveConstants.STATE_RAPPEL_STOP:
			player["state"] = CaveConstants.STATE_ASCEND_FROG
			_sfx(audio, "play_carabiner")
			_sfx(audio, "play_ascend_click")
			_toast(player, "Geçiş: Cumar Tırmanış")
		else:
			player["state"] = CaveConstants.STATE_RAPPEL_STOP
			_sfx(audio, "play_carabiner")
			_toast(player, "Geçiş: Desandör ↔ Cumar")
	if bool(input.get("rope_pressed", false)):
		if bool(input.get("shift", false)):
			_detach_from_rope(world, player, true, audio)
			return
		if int(player.get("seg_index", 0)) == 0 and float(player.get("rope_t", 0.0)) <= 0.14 and rope.has("anchors") and not rope["anchors"].is_empty():
			var head_a: Dictionary = rope["anchors"][0]
			var head_spot: Dictionary = {}
			var head_offsets: Array = [-16.0, 16.0, -24.0, 24.0, -32.0, 32.0]
			for ho in head_offsets:
				if not head_spot.is_empty():
					break
				head_spot = _find_floor_spot_near(world, float(player["w"]), float(player["h"]), float(head_a["x"]) + float(ho), float(head_a["y"]), 48.0)
			if not head_spot.is_empty():
				player["x"] = float(head_spot["x"])
				player["y"] = float(head_spot["y"])
				player["rope_id"] = ""
				player["swing_angle"] = 0.0
				player["swing_vel"] = 0.0
				player["cowstail_anchor_id"] = ""
				player["vx"] = 0.0
				player["vy"] = 0.0
				player["state"] = CaveConstants.STATE_GROUND
				player["on_ground"] = false
				player["coyote_timer"] = 0.0
				player["fall_start_y"] = float(player["y"])
				_sfx(audio, "play_carabiner")
				_toast(player, "Kuyu başına güvenli balkona çıktın.")
				return
		if _can_detach_safely(world, player, rope):
			_detach_from_rope(world, player, false, audio)
			return
		_toast(player, "Boşluktasın! İpten çıkmak için sağlam bir çıkıntıya veya tabana ulaş (veya Shift+R ile atla).", "warn")
		_sfx(audio, "play_warn")
		return
	var torque: int = 0
	if bool(input.get("left", false)):
		torque -= 1
		player["facing"] = -1
	if bool(input.get("right", false)):
		torque += 1
		player["facing"] = 1
	var l_len: float = maxf(10.0, PENDULUM_LEN)
	var ang_acc: float = -(float(CaveConstants.GRAVITY) / (l_len * 9.0)) * sin(float(player.get("swing_angle", 0.0))) - 0.55 * float(player.get("swing_vel", 0.0)) + float(torque) * (float(CaveConstants.SWING_FORCE) / 130.0) * 1.9
	player["swing_vel"] = clampf(float(player["swing_vel"]) + ang_acc * dt, -2.6, 2.6)
	player["swing_angle"] = clampf(float(player["swing_angle"]) + float(player["swing_vel"]) * dt, -1.15, 1.15)
	var seg_len: float = _seg_length(rope, int(player.get("seg_index", 0)))
	var delta_t: float = 0.0
	var moving: bool = false
	var fast_descend: bool = false
	if str(player.get("state", "")) == CaveConstants.STATE_RAPPEL_STOP:
		player["overheat"] = clampf(float(player.get("overheat", 0.0)) - 16.0 * dt, 0.0, 100.0)
		if bool(input.get("down", false)):
			fast_descend = bool(input.get("shift", false))
			var sp: float = float(CaveConstants.RAPPEL_FAST_SPEED) if fast_descend else float(CaveConstants.RAPPEL_SPEED)
			delta_t = sp * dt / seg_len
			moving = true
			if fast_descend:
				player["overheat"] = clampf(float(player["overheat"]) + 26.0 * dt, 0.0, 100.0)
				if float(player["overheat"]) > 85.0 and float(player.get("overheat_toast_timer", 0.0)) <= 0.0:
					_toast(player, "Desandör ısındı! Yavaşla", "warn")
					_sfx(audio, "play_warn")
					player["overheat_toast_timer"] = 3.0
			player["rappel_sound_timer"] = float(player.get("rappel_sound_timer", 0.0)) - dt
			if float(player["rappel_sound_timer"]) <= 0.0:
				_sfx(audio, "play_rappel_tick", fast_descend)
				player["rappel_sound_timer"] = 0.11 if fast_descend else 0.20
		else:
			player["rappel_sound_timer"] = 0.0
		player["stamina"] = float(player.get("stamina", 0.0)) + 7.0 * dt
	else:
		if bool(input.get("up", false)):
			var climb: float = float(CaveConstants.FROG_CLIMB_SPEED) if float(player.get("stamina", 0.0)) > 0.0 else float(CaveConstants.FROG_CLIMB_SPEED) * 0.35
			delta_t = -(climb * dt) / seg_len
			moving = true
			player["frog_cycle"] = float(player.get("frog_cycle", 0.0)) + dt * 2.2
			player["stamina"] = float(player["stamina"]) - 4.2 * dt
			player["ratchet_timer"] = float(player.get("ratchet_timer", 0.0)) - dt
			if float(player["ratchet_timer"]) <= 0.0:
				_sfx(audio, "play_ascend_click")
				player["ratchet_timer"] = 0.17
		else:
			player["ratchet_timer"] = 0.0
			player["stamina"] = float(player["stamina"]) + 9.0 * dt
		if bool(input.get("jump_pressed", false)):
			delta_t -= (float(CaveConstants.FROG_PUMP_BOOST) * 0.45) / seg_len
			moving = true
			player["frog_cycle"] = float(player.get("frog_cycle", 0.0)) + 0.8
			player["stamina"] = float(player["stamina"]) - 1.0
			_sfx(audio, "play_ascend_click")
			_sfx(audio, "play_jump")
	if delta_t != 0.0:
		player["rope_t"] = clampf(float(player["rope_t"]) + delta_t, 0.0, 1.0)
	player["anim_timer"] = float(player.get("anim_timer", 0.0)) + dt * (1.4 if moving else 0.4)
	var ranchors: Array = rope.get("anchors", [])
	var si2: int = int(player.get("seg_index", 0))
	var a0: Dictionary = ranchors[si2] if si2 < ranchors.size() else {}
	var a1: Dictionary = ranchors[si2 + 1] if si2 + 1 < ranchors.size() else {}
	var hazard: bool = (not a0.is_empty() and bool(a0.get("rub_hazard", false))) or (not a1.is_empty() and bool(a1.get("rub_hazard", false)))
	var swinging_hard: bool = absf(float(player.get("swing_vel", 0.0))) > 0.9 or absf(float(player.get("swing_angle", 0.0))) > 0.55
	player["rub_warning"] = false
	if hazard and (fast_descend or swinging_hard) and (moving or swinging_hard):
		rope["integrity"] = clampf(float(rope.get("integrity", 100.0)) - (3.4 if fast_descend else 1.8) * dt * (1.6 if swinging_hard else 1.0), 0.0, float(rope.get("max_integrity", 100.0)))
		player["rub_warning"] = true
		if float(player.get("rub_toast_timer", 0.0)) <= 0.0:
			_toast(player, "İp sürtünme noktasında aşınıyor! Yavaşla ve sallanmayı azalt.", "warn")
			_sfx(audio, "play_warn")
			player["rub_toast_timer"] = 2.5
	_sync_player_to_rope(world, player)
	var guard: int = 0
	while guard < 6 and _rect_collides(world, float(player["x"]), float(player["y"]), float(player["w"]), float(player["h"])):
		guard += 1
		player["swing_angle"] = float(player["swing_angle"]) * 0.6
		player["swing_vel"] = float(player["swing_vel"]) * 0.4
		_sync_player_to_rope(world, player)
	_check_rope_ends(world, player, rope, delta_t, audio)
	if str(player.get("state", "")) == CaveConstants.STATE_MANEUVER:
		_sync_player_to_rope(world, player)
	player["vx"] = 0.0
	player["vy"] = 0.0
	player["on_ground"] = false


static func _boat_near_shore(boat: Dictionary) -> bool:
	return float(boat.get("x", 0.0)) <= float(boat.get("min_x", 0.0)) + 18.0 or float(boat.get("x", 0.0)) >= float(boat.get("max_x", 0.0)) - 18.0


static func _disembark_boat(world: Dictionary, player: Dictionary, boat: Dictionary, audio: Node) -> void:
	var west_dist: float = absf(float(boat.get("x", 0.0)) - float(boat.get("min_x", 0.0)))
	var east_dist: float = absf(float(boat.get("x", 0.0)) - float(boat.get("max_x", 0.0)))
	var shore_x: float = float(boat.get("min_x", 0.0)) - 16.0 if west_dist <= east_dist else float(boat.get("max_x", 0.0)) + 16.0
	var surf: float = float(boat.get("surface_y", boat.get("y", 0.0)))
	var spot: Dictionary = _find_floor_spot_near(world, float(player["w"]), float(player["h"]), shore_x, surf, 32.0)
	if not spot.is_empty():
		player["x"] = float(spot["x"])
		player["y"] = float(spot["y"])
	else:
		player["x"] = shore_x - float(player["w"]) * 0.5
		if boat.has("surface_y"):
			player["y"] = float(boat["surface_y"]) - float(player["h"]) - 2.0
	player["boat_id"] = ""
	player["state"] = CaveConstants.STATE_GROUND
	player["vx"] = 0.0
	player["vy"] = 0.0
	player["on_ground"] = false
	player["coyote_timer"] = 0.0
	player["fall_start_y"] = float(player["y"])
	_sfx(audio, "play_footstep", true)
	_toast(player, "Şişme bottan indin — sulu geçiş tamam!")


static func _update_boat(world: Dictionary, player: Dictionary, input: Dictionary, dt: float, audio: Node) -> void:
	var boat: Dictionary = _find_boat_by_id(world, player.get("boat_id", ""))
	if boat.is_empty():
		player["boat_id"] = ""
		player["state"] = CaveConstants.STATE_GROUND
		return
	var dir: int = 0
	if bool(input.get("left", false)):
		dir -= 1
	if bool(input.get("right", false)):
		dir += 1
	if dir != 0:
		player["facing"] = dir
		boat["facing"] = dir
	var spd: float = float(CaveConstants.BOAT_SPEED) if float(CaveConstants.BOAT_SPEED) != 0.0 else 54.0
	boat["x"] = clampf(float(boat.get("x", float(boat.get("spawn_x", 0.0)))) + float(dir) * spd * dt, float(boat.get("min_x", 0.0)), float(boat.get("max_x", 0.0)))
	player["anim_timer"] = float(player.get("anim_timer", 0.0)) + dt * (1.0 if dir != 0 else 0.2)
	if dir != 0:
		player["step_timer"] = float(player.get("step_timer", 0.0)) - dt
		if float(player["step_timer"]) <= 0.0:
			_sfx(audio, "play_footstep", true)
			player["step_timer"] = 0.28
	else:
		player["step_timer"] = 0.0
	if boat.has("surface_y"):
		player["x"] = float(boat["x"]) - float(player["w"]) * 0.5
		player["y"] = float(boat["surface_y"]) - float(player["h"]) - 2.0
	player["vx"] = 0.0
	player["vy"] = 0.0
	player["on_ground"] = false
	if bool(input.get("interact_pressed", false)) or (bool(input.get("jump_pressed", false)) and _boat_near_shore(boat)):
		if not _boat_near_shore(boat):
			_toast(player, "Kıyıya yaklaş (A/D) ve kıyıda E tuşuyla bottan in!", "warn")
			_sfx(audio, "play_warn")
			return
		_disembark_boat(world, player, boat, audio)


static func _update_nearby(world: Dictionary, player: Dictionary) -> void:
	player["nearby_interactable"] = null
	if str(player.get("state", "")) == CaveConstants.STATE_MANEUVER:
		return
	var c: Vector2 = _player_center(player)
	if str(player.get("state", "")) == CaveConstants.STATE_BOAT and str(player.get("boat_id", "")) != "":
		var boat_now: Dictionary = _find_boat_by_id(world, player["boat_id"])
		if not boat_now.is_empty():
			var at_shore: bool = _boat_near_shore(boat_now)
			player["nearby_interactable"] = {"kind": "boat", "obj": boat_now, "rope": null, "label": str(boat_now.get("name", "Şişme Bot")), "hint": "[E] Bottan İn (Kıyı)" if at_shore else "[A/D] Kürek Çek — kıyıda [E] in"}
			return
	if str(player.get("state", "")) == CaveConstants.STATE_TRAVERSE and str(player.get("traverse_id", "")) != "":
		var tr_now: Dictionary = _find_traverse(world, player["traverse_id"])
		var near_vert: Dictionary = _closest_on_ropes(world, c.x, c.y, true)
		if not near_vert.is_empty() and float(near_vert["d"]) <= 48.0:
			player["nearby_interactable"] = {"kind": "rope", "obj": near_vert["rope"], "rope": near_vert["rope"], "label": str(near_vert["rope"].get("name", "İp")), "hint": "[R] veya [E] Dikey İpe Geç  [A/D] Takılgeçte İlerle"}
		else:
			var u_now: Dictionary = _find_yhang_near(world, player, 48.0, false)
			if not u_now.is_empty():
				var uanchors: Array = u_now.get("anchors", [])
				player["nearby_interactable"] = {"kind": "anchor", "obj": uanchors[0] if not uanchors.is_empty() else {}, "rope": u_now, "label": "Y-Belay (Kuyu Başı)", "hint": "[E] Y-Belay Kur (Dikey Hat)"}
			else:
				player["nearby_interactable"] = {"kind": "traverse", "obj": tr_now, "rope": null, "label": str(tr_now.get("name", "Takılgeç")) if not tr_now.is_empty() else "Takılgeç", "hint": "[A/D] Takılgeçte İlerle (Uzun+Kısa Göbek Bağı)  [R] Çık"}
		return
	if str(player.get("rope_id", "")) != "" and (str(player.get("state", "")) == CaveConstants.STATE_RAPPEL_STOP or str(player.get("state", "")) == CaveConstants.STATE_ASCEND_FROG):
		var rope_now: Dictionary = _find_rope(world, player["rope_id"])
		var near_tr: Dictionary = _closest_on_traverses(world, c.x, c.y)
		if not near_tr.is_empty() and float(near_tr["d"]) <= 48.0:
			player["nearby_interactable"] = {"kind": "traverse", "obj": near_tr["traverse"], "rope": rope_now, "label": str(near_tr["traverse"].get("name", "Takılgeç")), "hint": "[E] Takılgeçe Geç (Yatay Hat)  [Q] Desandör/Cumar"}
		else:
			player["nearby_interactable"] = {"kind": "rope", "obj": rope_now, "rope": rope_now, "label": str(rope_now.get("name", "İp")) if not rope_now.is_empty() else "İp", "hint": "[Q] Desandör/Cumar  [R] İpten çık  [A/D] Sarkaç"}
		return
	var survey: Dictionary = _find_survey_near(world, player, 24.0)
	if not survey.is_empty():
		player["nearby_interactable"] = {"kind": "survey", "obj": survey, "rope": null, "label": str(survey.get("name", "Ölçüm noktası")), "hint": "[E] Ölçümü kaydet"}
		return
	var camp: Dictionary = _find_camp_near(world, player, 28.0)
	if not camp.is_empty():
		player["nearby_interactable"] = {"kind": "camp", "obj": camp, "rope": null, "label": str(camp.get("name", "Kamp")), "hint": "[E] Kampta dinlen (Pil %100 yenile)"}
		return
	var boat_near: Dictionary = _find_boat_near(world, player, 44.0)
	if not boat_near.is_empty():
		player["nearby_interactable"] = {"kind": "boat", "obj": boat_near, "rope": null, "label": str(boat_near.get("name", "Şişme Bot")), "hint": "[E] Şişme Bota Bin (Sulu Geçiş)"}
		return
	var unrigged: Dictionary = _find_yhang_near(world, player, 34.0, false)
	if not unrigged.is_empty():
		var uanchors2: Array = unrigged.get("anchors", [])
		player["nearby_interactable"] = {"kind": "anchor", "obj": uanchors2[0] if not uanchors2.is_empty() else {}, "rope": unrigged, "label": "Y-Belay (Kuyu Başı)", "hint": "[E] Y-Belay kur"}
		return
	var hit: Dictionary = _closest_on_ropes(world, c.x, c.y, true)
	if not hit.is_empty() and float(hit["d"]) <= 34.0:
		player["nearby_interactable"] = {"kind": "rope", "obj": hit["rope"], "rope": hit["rope"], "label": str(hit["rope"].get("name", "İp")), "hint": "[R] İpe bağlan"}
		return
	var tr_hit: Dictionary = _closest_on_traverses(world, c.x, c.y)
	if not tr_hit.is_empty() and float(tr_hit["d"]) <= 34.0:
		player["nearby_interactable"] = {"kind": "traverse", "obj": tr_hit["traverse"], "rope": null, "label": str(tr_hit["traverse"].get("name", "Takılgeç")), "hint": "[R] Takılgeçe bağlan (Uzun+Kısa Göbek Bağı)"}


static func _update_lamp(player: Dictionary, input: Dictionary, dt: float, audio: Node) -> void:
	if bool(input.get("lamp_pressed", false)):
		var order: Array = [CaveConstants.LAMP_LOW, CaveConstants.LAMP_HIGH, CaveConstants.LAMP_SPOT, CaveConstants.LAMP_OFF]
		var idx: int = 0
		for li in range(order.size()):
			if str(order[li]) == str(player.get("lamp_mode", "")):
				idx = li
				break
		player["lamp_mode"] = order[(idx + 1) % order.size()]
		_sfx(audio, "play_lamp_toggle")
	var drain_map: Dictionary = {"LOW": 0.14, "HIGH": 0.30, "SPOT": 0.48, "OFF": 0.0}
	var drain: float = float(drain_map.get(str(player.get("lamp_mode", "")), 0.0))
	var prev_battery: float = float(player.get("battery", 100.0))
	player["battery"] = clampf(prev_battery - drain * dt, 0.0, 100.0)
	if prev_battery > 35.0 and float(player["battery"]) <= 35.0 and not bool(player.get("battery_warn_35", false)):
		player["battery_warn_35"] = true
		_toast(player, "Kafa lambası pili azalıyor — ışık zayıflıyor, kampta yenileyebilirsin.", "warn")
	if prev_battery > 15.0 and float(player["battery"]) <= 15.0 and not bool(player.get("battery_warn_15", false)):
		player["battery_warn_15"] = true
		_toast(player, "Pil çok düşük! Kampa (gri tarp çadır) dönüp pilleri yenile.", "warn")
	player["stamina"] = clampf(float(player.get("stamina", 0.0)), 0.0, 100.0)
	player["overheat"] = clampf(float(player.get("overheat", 0.0)), 0.0, 100.0)


static func _normalize_input(input_in: Dictionary) -> Dictionary:
	var i: Dictionary = input_in if input_in != null else {}
	return {
		"left": bool(i.get("left", false)), "right": bool(i.get("right", false)),
		"up": bool(i.get("up", false)), "down": bool(i.get("down", false)),
		"jump": bool(i.get("jump", false)), "shift": bool(i.get("shift", false)),
		"jump_pressed": bool(i.get("jump_pressed", false)),
		"interact_pressed": bool(i.get("interact_pressed", false)),
		"rope_pressed": bool(i.get("rope_pressed", false)),
		"mode_switch_pressed": bool(i.get("mode_switch_pressed", false)),
		"lamp_pressed": bool(i.get("lamp_pressed", false)),
		"step1_pressed": bool(i.get("step1_pressed", false)),
		"step2_pressed": bool(i.get("step2_pressed", false)),
		"step3_pressed": bool(i.get("step3_pressed", false)),
		"step4_pressed": bool(i.get("step4_pressed", false)),
		"step5_pressed": bool(i.get("step5_pressed", false)),
		"escape_pressed": bool(i.get("escape_pressed", false)),
		"escape": bool(i.get("escape", false)),
	}


static func _reveal_around(world: Dictionary, px: float, py: float, radius_tiles: float) -> void:
	if not world.has("explored") or world["explored"] == null:
		return
	var explored: Array = world["explored"]
	var ts: float = _tile_size(world)
	var cx: int = int(floor(px / ts))
	var cy: int = int(floor(py / ts))
	var r: int = maxi(0, int(radius_tiles))
	for row in range(cy - r, cy + r + 1):
		if row < 0 or row >= explored.size():
			continue
		var erow: PackedByteArray = explored[row]
		var changed: bool = false
		for col in range(cx - r, cx + r + 1):
			if col < 0 or col >= erow.size():
				continue
			var dx: int = col - cx
			var dy: int = row - cy
			if dx * dx + dy * dy <= r * r and erow[col] == 0:
				erow[col] = 1
				changed = true
		if changed:
			explored[row] = erow
	world["explored"] = explored


static func update(world: Dictionary, player: Dictionary, input: Dictionary, dt: float, audio: Node = null) -> void:
	if world == null or player == null:
		return
	var step: float = minf(dt, 0.05) if dt > 0.0 else 0.016
	var inp: Dictionary = _normalize_input(input)
	if not player.has("events") or player["events"] == null:
		player["events"] = []
	if not player.has("stats") or player["stats"] == null:
		player["stats"] = {"max_depth_m": 0.0, "maneuvers_completed": 0, "ropes_rigged": 0, "falls_caught": 0, "elapsed_sec": 0.0, "surveys_done": 0}
	var stats: Dictionary = player["stats"]
	stats["elapsed_sec"] = float(stats.get("elapsed_sec", 0.0)) + step
	player["stats"] = stats
	for key in ["coyote_timer", "warn_timer", "rub_toast_timer", "overheat_toast_timer", "ratchet_timer", "deep_water_toast_timer"]:
		if not player.has(key) or player[key] == null:
			player[key] = 0.0
	player["warn_timer"] = float(player["warn_timer"]) - step
	player["rub_toast_timer"] = float(player["rub_toast_timer"]) - step
	player["overheat_toast_timer"] = float(player["overheat_toast_timer"]) - step
	_update_lamp(player, inp, step, audio)
	var state: String = str(player.get("state", ""))
	if state == CaveConstants.STATE_MANEUVER:
		_update_maneuver(world, player, inp, audio)
	elif state == CaveConstants.STATE_RAPPEL_STOP or state == CaveConstants.STATE_ASCEND_FROG:
		_update_rope(world, player, inp, step, audio)
	elif state == CaveConstants.STATE_TRAVERSE:
		_update_traverse(world, player, inp, step, audio)
	elif state == CaveConstants.STATE_BOAT:
		_update_boat(world, player, inp, step, audio)
	else:
		if state != CaveConstants.STATE_GROUND and state != CaveConstants.STATE_CRAWL and state != CaveConstants.STATE_FALLING:
			player["state"] = CaveConstants.STATE_GROUND
		_update_ground(world, player, inp, step, audio)
	player["in_waterfall"] = _rect_overlaps_tile(world, float(player["x"]), float(player["y"]), float(player["w"]), float(player["h"]), CaveConstants.Tile.WATERFALL)
	if bool(player["in_waterfall"]):
		player["stamina"] = clampf(float(player.get("stamina", 0.0)) - 5.0 * step, 0.0, 100.0)
	var cc: Vector2 = get_player_world_pos(world, player)
	_reveal_around(world, cc.x, cc.y, _lamp_radius_tiles(player))
	var ts2: float = _tile_size(world)
	var spawn_y: float = _spawn_xy(world).y
	var depth_m: float = maxf(0.0, ((float(player["y"]) - spawn_y) / ts2) * float(CaveConstants.METERS_PER_TILE))
	var stats2: Dictionary = player.get("stats", {})
	if depth_m > float(stats2.get("max_depth_m", 0.0)):
		stats2["max_depth_m"] = depth_m
		player["stats"] = stats2
	_update_nearby(world, player)












