extends SceneTree

const C = preload("res://scripts/constants.gd")
const CD = preload("res://scripts/cave_data.gd")
const P = preload("res://scripts/srt_physics.gd")

var _fails: int = 0
var _passes: int = 0

func _ok(cond: bool, msg: String, player: Dictionary) -> void:
	if cond:
		_passes += 1
		print("PASS: %s [state=%s pos=(%d,%d)]" % [msg, str(player["state"]), int(round(player["x"])), int(round(player["y"]))])
	else:
		_fails += 1
		print("FAIL: %s [state=%s pos=(%d,%d)]" % [msg, str(player["state"]), int(round(player["x"])), int(round(player["y"]))])

func _inp(o: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {
		"left": false, "right": false, "up": false, "down": false, "jump": false, "shift": false,
		"jump_pressed": false, "interact_pressed": false, "rope_pressed": false,
		"mode_switch_pressed": false, "lamp_pressed": false,
		"step1_pressed": false, "step2_pressed": false, "step3_pressed": false,
		"step4_pressed": false, "step5_pressed": false, "escape_pressed": false,
	}
	for k in o.keys():
		d[k] = o[k]
	return d

func _tick(world: Dictionary, player: Dictionary, o: Dictionary = {}, frames: int = 1) -> void:
	for i in range(frames):
		var cur: Dictionary
		if i == 0:
			cur = _inp(o)
		else:
			cur = _inp({
				"left": bool(o.get("left", false)),
				"right": bool(o.get("right", false)),
				"up": bool(o.get("up", false)),
				"down": bool(o.get("down", false)),
				"shift": bool(o.get("shift", false)),
			})
		P.update(world, player, cur, 1.0 / 60.0, null)

func _walk_to_x(world: Dictionary, player: Dictionary, target_x: float, max_frames: int = 600, crouch: bool = false, auto_jump: bool = false) -> bool:
	for i in range(max_frames):
		var cx: float = float(player["x"]) + float(player["w"]) * 0.5
		if abs(cx - target_x) <= 6.0:
			return true
		var dir_right: bool = target_x > cx
		var need_jump: bool = auto_jump and bool(player["on_ground"]) and abs(float(player["vx"])) < 2.0 and i > 5 and (i % 18 == 0)
		_tick(world, player, {
			"right": dir_right,
			"left": not dir_right,
			"down": crouch,
			"jump_pressed": need_jump,
		}, 1)
	return false

func _key_for_order(player: Dictionary, order_idx: int) -> int:
	var md: Dictionary = player["active_maneuver"]
	for st in md.get("steps", []):
		var sd: Dictionary = st
		if int(sd.get("order", int(sd.get("key", order_idx + 1)) - 1)) == order_idx:
			return int(sd.get("key", order_idx + 1))
	return order_idx + 1


func _complete_maneuver(world: Dictionary, player: Dictionary) -> int:
	if player["state"] != C.STATE_MANEUVER or player["active_maneuver"] == null:
		return 0
	var steps: int = (player["active_maneuver"]["steps"] as Array).size()
	var guard: int = 0
	while player["state"] == C.STATE_MANEUVER and player["active_maneuver"] != null and guard < steps + 5:
		var md: Dictionary = player["active_maneuver"]
		var cur: int = int(md.get("current_step", 0))
		var key: int = _key_for_order(player, cur)
		var o: Dictionary = {}
		o["step%d_pressed" % key] = true
		_tick(world, player, o, 1)
		guard += 1
	return steps

func _initialize() -> void:
	var world: Dictionary = CD.build_cave()
	var player: Dictionary = P.create_player(world)
	player["assist_mode"] = false

	# 0. Shallow entrance puddle walk on foot
	_walk_to_x(world, player, 44.0, 120)
	_ok(bool(player["on_ground"]) and player["state"] == C.STATE_GROUND, "Walked shallow entrance water on foot", player)

	# 1. S-crouch through 1-tile squeeze + auto-stand
	_walk_to_x(world, player, 406.0, 500)
	_walk_to_x(world, player, 510.0, 400, true)
	_ok(float(player["x"]) > 495.0, "Crawled through 1-tile squeeze using S", player)
	_tick(world, player, {}, 5)
	_ok(player["state"] == C.STATE_GROUND and float(player["h"]) == C.PLAYER_H, "Auto-stood up after releasing S", player)

	# 2. Survey #1
	_walk_to_x(world, player, 536.0, 120)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(bool(world["surveys"][0]["scanned"]), "Survey #1 scanned", player)

	# 3. Rope 1 + 5-step Rebelay + Cumar climb + ascending Rebelay + Safe Pitch-Head Exit
	_walk_to_x(world, player, 696.0, 300)
	_tick(world, player, {"rope_pressed": true}, 1)
	_ok(player["state"] == C.STATE_RAPPEL_STOP and player["rope_id"] == "rope_1", "Attached to Rope 1", player)
	for _i in range(400):
		if player["state"] != C.STATE_RAPPEL_STOP:
			break
		_tick(world, player, {"down": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "rebelay_down" and (player["active_maneuver"]["steps"] as Array).size() == 5,
		"Rope 1 Rebelay triggered with 5 steps", player)
	_ok(bool(player["active_maneuver"].get("randomized", false)), "Rope 1 Rebelay bolt order is randomized", player)
	var _bolt_key0: int = _key_for_order(player, 0)
	var _bolt_key1: int = _key_for_order(player, 1)
	_tick(world, player, {"step%d_pressed" % _bolt_key0: true}, 1)
	_ok(int(player["active_maneuver"]["current_step"]) == 1 and str(player["cowstail_anchor_id"]) == str(player["active_maneuver"].get("anchor_id", "")),
		"Correct shuffled key for bolt step 0 advances and clips cowstail", player)
	var _wrong_key: int = 1 if _bolt_key1 != 1 else 2
	_tick(world, player, {"step%d_pressed" % _wrong_key: true}, 1)
	var _all_undone: bool = true
	for _st in player["active_maneuver"]["steps"]:
		if bool((_st as Dictionary).get("done", false)):
			_all_undone = false
	_ok(int(player["active_maneuver"]["current_step"]) == 0 and _all_undone and str(player["cowstail_anchor_id"]) == "",
		"Wrong bolt key resets pass to step 0 (done cleared, cowstail cleared)", player)
	_complete_maneuver(world, player)
	_ok(player["state"] == C.STATE_RAPPEL_STOP and int(player["seg_index"]) == 1, "Completed 5-step Rebelay on Rope 1", player)

	_tick(world, player, {"mode_switch_pressed": true}, 1)
	_ok(player["state"] == C.STATE_ASCEND_FROG, "Switched to Cumar ascend (Q)", player)
	for _i in range(60):
		if player["state"] == C.STATE_MANEUVER:
			break
		_tick(world, player, {"up": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "rebelay_up", "Ascending hit rebelay_up", player)
	_complete_maneuver(world, player)
	for _i in range(500):
		if float(player["rope_t"]) <= 0.01:
			break
		_tick(world, player, {"up": true}, 1)
	_tick(world, player, {"rope_pressed": true}, 1)
	_tick(world, player, {}, 20)
	_ok(player["state"] == C.STATE_GROUND and bool(player["on_ground"]) and float(player["y"]) < 230.0, "Safe pitch-head exit at top of Rope 1", player)

	# Back down Rope 1 to bottom
	_walk_to_x(world, player, 696.0, 200)
	_tick(world, player, {"rope_pressed": true}, 1)
	for _i in range(400):
		if player["state"] != C.STATE_RAPPEL_STOP:
			break
		_tick(world, player, {"down": true}, 1)
	_complete_maneuver(world, player)
	for _i in range(400):
		if float(player["rope_t"]) >= 0.99:
			break
		_tick(world, player, {"down": true}, 1)
	_tick(world, player, {"rope_pressed": true}, 1)
	_tick(world, player, {}, 25)
	_ok(player["state"] == C.STATE_GROUND and bool(player["on_ground"]), "Landed at bottom of Rope 1", player)

	# 4. Survey #2
	_walk_to_x(world, player, 760.0, 120)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(bool(world["surveys"][1]["scanned"]), "Survey #2 scanned", player)

	# 5. Boat 1 across Yeralti Deresi -> Camp 1
	_walk_to_x(world, player, 808.0, 150)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(player["state"] == C.STATE_BOAT and player["boat_id"] == "boat_1", "Boarded Boat 1", player)
	for _i in range(300):
		if float(world["boats"][0]["x"]) >= float(world["boats"][0]["max_x"]) - 2.0:
			break
		_tick(world, player, {"right": true}, 1)
	_tick(world, player, {"interact_pressed": true}, 1)
	_tick(world, player, {}, 15)
	_ok(player["state"] == C.STATE_GROUND and float(player["x"]) > 955.0, "Disembarked Boat 1 on east bank", player)

	# 6. Camp 1 battery recharge
	_walk_to_x(world, player, 996.0, 150)
	player["battery"] = 45.0
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(float(player["battery"]) == 100.0, "Camp 1 recharged battery to 100%", player)

	# 7. Rope 2 Y-Belay rig -> Deviation -> Traverse 1 -> Survey #3 -> Traverse 1 back to Rope 2
	_walk_to_x(world, player, 1172.0, 500, false, true)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "rig_yhang", "Started Rope 2 Y-Belay rig", player)
	_complete_maneuver(world, player)
	_ok(player["state"] == C.STATE_RAPPEL_STOP and player["rope_id"] == "rope_2" and int(player["seg_index"]) == 0 and float(player["y"]) < 490.0,
		"Rope 2 Y-Belay auto-attached at top", player)
	for _i in range(400):
		if player["state"] != C.STATE_RAPPEL_STOP:
			break
		_tick(world, player, {"down": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "deviation", "Hit Rope 2 Deviation", player)
	_complete_maneuver(world, player)
	for _i in range(200):
		if float(player["y"]) >= 642.0:
			break
		_tick(world, player, {"down": true}, 1)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "enter_traverse" and (player["active_maneuver"]["steps"] as Array).size() == 2,
		"Rope 2 -> Traverse 1 (2-step enter_traverse)", player)
	_complete_maneuver(world, player)
	_ok(player["state"] == C.STATE_TRAVERSE and player["traverse_id"] == "traverse_1", "Entered Traverse 1", player)
	for _i in range(160):
		if player["state"] != C.STATE_TRAVERSE:
			break
		_tick(world, player, {"left": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "traverse_loop" and (player["active_maneuver"]["steps"] as Array).size() == 3,
		"Traverse 1 intermediate bolt (3-step el cumari loop)", player)
	_complete_maneuver(world, player)
	for _i in range(160):
		if float(player["traverse_t"]) <= 0.03:
			break
		_tick(world, player, {"left": true}, 1)
	_tick(world, player, {"rope_pressed": true}, 1)
	_ok(player["state"] == C.STATE_GROUND and bool(player["on_ground"]), "Traverse 1 exit lands grounded immediately (feet on floor, no drop)", player)
	_tick(world, player, {}, 20)
	_walk_to_x(world, player, 1112.0, 160)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(bool(world["surveys"][2]["scanned"]), "Survey #3 (Selale Balkonu) scanned", player)

	# Return Traverse 1 -> Rope 2 (vice versa!)
	_walk_to_x(world, player, 1148.0, 160)
	_tick(world, player, {"rope_pressed": true}, 1)
	for _i in range(160):
		if player["state"] != C.STATE_TRAVERSE:
			break
		_tick(world, player, {"right": true}, 1)
	_complete_maneuver(world, player)
	for _i in range(160):
		if float(player["traverse_t"]) >= 0.97:
			break
		_tick(world, player, {"right": true}, 1)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "exit_traverse_to_rope" and (player["active_maneuver"]["steps"] as Array).size() == 2,
		"Traverse 1 -> Rope 2 (2-step vice versa)", player)
	_complete_maneuver(world, player)
	_ok(player["state"] == C.STATE_RAPPEL_STOP and player["rope_id"] == "rope_2", "Back on Rope 2 smoothly", player)

	# Finish Rope 2 + walk shallow splash pool
	for _i in range(300):
		if player["state"] != C.STATE_RAPPEL_STOP:
			break
		_tick(world, player, {"down": true}, 1)
	_complete_maneuver(world, player)
	for _i in range(350):
		if float(player["rope_t"]) >= 0.99:
			break
		_tick(world, player, {"down": true}, 1)
	_tick(world, player, {"rope_pressed": true}, 1)
	_tick(world, player, {}, 25)
	_walk_to_x(world, player, 1320.0, 200)
	_ok(bool(player["on_ground"]) and float(player["x"]) > 1305.0, "Walked Shaft 2 shallow pool on foot", player)

	# 8. Rope 3 -> Knot -> Rebelay -> bottom on foot -> Survey #4 (no Takilgec) -> Camp 2 -> stepping stones Survey #5
	_walk_to_x(world, player, 1576.0, 600, false, true)
	_tick(world, player, {"rope_pressed": true}, 1)
	_ok(player["state"] == C.STATE_RAPPEL_STOP and player["rope_id"] == "rope_3", "Attached to Rope 3", player)
	for _i in range(300):
		if player["state"] != C.STATE_RAPPEL_STOP:
			break
		_tick(world, player, {"down": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "knot", "Hit Rope 3 Butterfly Knot", player)
	_complete_maneuver(world, player)
	for _i in range(300):
		if player["state"] != C.STATE_RAPPEL_STOP:
			break
		_tick(world, player, {"down": true}, 1)
	_complete_maneuver(world, player)
	for _i in range(350):
		if float(player["rope_t"]) >= 0.99:
			break
		_tick(world, player, {"down": true}, 1)
	_tick(world, player, {"rope_pressed": true}, 1)
	_tick(world, player, {}, 25)
	_ok(player["state"] == C.STATE_GROUND and bool(player["on_ground"]), "Landed at bottom of Rope 3 on foot (no Takilgec)", player)
	_walk_to_x(world, player, 1736.0, 500, false, true)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(bool(world["surveys"][3]["scanned"]), "Survey #4 scanned on foot from Rope 3 (no Takilgec)", player)

	# 9. East along row 71 underneath stepping stones -> Camp 2 recharge -> hop stones up -> Survey #5
	_walk_to_x(world, player, 1880.0, 500)
	player["battery"] = 40.0
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(float(player["battery"]) == 100.0, "Camp 2 recharged battery 40 -> 100", player)
	_walk_to_x(world, player, 1752.0, 500, false, true)
	_tick(world, player, {}, 15)
	_walk_to_x(world, player, 1752.0, 300, false, true)
	_tick(world, player, {}, 15)
	for _hop_target in [1784.0, 1800.0, 1816.0, 1832.0]:
		_tick(world, player, {"right": true, "jump_pressed": true}, 1)
		for _hi in range(120):
			if bool(player["on_ground"]) and float(player["x"]) + float(player["w"]) * 0.5 >= float(_hop_target) - 4.0:
				break
			_tick(world, player, {"right": true}, 1)
	_walk_to_x(world, player, 1896.0, 400)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(bool(world["surveys"][4]["scanned"]), "Survey #5 scanned via stepping stones (no Takilgec)", player)

	# 10. Rope 4 Y-Belay -> Deviation -> Boat 2 -> Survey #6 -> Victory!
	_walk_to_x(world, player, 1502.0, 700, false, true)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(player["state"] == C.STATE_MANEUVER and player["active_maneuver"]["type"] == "rig_yhang", "Started Rope 4 Y-Belay rig", player)
	_complete_maneuver(world, player)
	for _i in range(400):
		if player["state"] != C.STATE_RAPPEL_STOP:
			break
		_tick(world, player, {"down": true}, 1)
	_complete_maneuver(world, player)
	for _i in range(450):
		if float(player["rope_t"]) >= 0.99:
			break
		_tick(world, player, {"down": true}, 1)
	_tick(world, player, {"rope_pressed": true}, 1)
	_tick(world, player, {}, 25)
	_walk_to_x(world, player, 1542.0, 300)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(player["state"] == C.STATE_BOAT and player["boat_id"] == "boat_2", "Boarded Boat 2 at Buyuk Sifon", player)
	for _i in range(400):
		if float(world["boats"][1]["x"]) >= float(world["boats"][1]["max_x"]) - 2.0:
			break
		_tick(world, player, {"right": true}, 1)
	_tick(world, player, {"interact_pressed": true}, 1)
	_tick(world, player, {}, 20)
	_walk_to_x(world, player, 1784.0, 150)
	_tick(world, player, {"interact_pressed": true}, 1)
	_ok(bool(world["surveys"][5]["scanned"]), "Survey #6 (Buyuk Sifon) scanned", player)
	_ok(int(player["stats"]["surveys_done"]) == 6 and bool(player["victory_shown"]), "ALL 6/6 SURVEYS -> VICTORY IN GODOT 4.8!", player)

	print("SUMMARY: PASS=%d FAIL=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
