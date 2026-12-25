class_name CaveMain
extends Node2D

## DERIN KUYU — bootstrap, keyboard input & fixed-timestep main loop (Godot 4).
## Viewport layout is built in _ready() so Main.tscn stays a clean root + script.

const FIXED_DT: float = 1.0 / 60.0
const TOP_BAR_H: float = 48.0
const HUD_BAR_H: float = 58.0
const RENDERER_PATH: String = "res://scripts/cave_renderer.gd"

var world: Dictionary = {}
var player: Dictionary = {}

var cave_audio: CaveAudio = null
var cave_ui: CaveUI = null
var cave_renderer: Node2D = null
var _world_viewport: SubViewport = null
var _viewport_rect: TextureRect = null

var _accumulator: float = 0.0
var _elapsed: float = 0.0
var _was_in_waterfall: bool = false

var _p_jump: bool = false
var _p_interact: bool = false
var _p_rope: bool = false
var _p_mode_switch: bool = false
var _p_lamp: bool = false
var _p_step1: bool = false
var _p_step2: bool = false
var _p_step3: bool = false
var _p_step4: bool = false
var _p_step5: bool = false
var _p_escape: bool = false


func _ready() -> void:
	world = CaveData.build_cave()
	player = SRTPhysics.create_player(world)
	_build_viewport()
	cave_audio = CaveAudio.new()
	add_child(cave_audio)
	cave_ui = CaveUI.new()
	add_child(cave_ui)
	cave_ui.start_pressed.connect(_on_start)
	cave_ui.reset_pressed.connect(_respawn)
	cave_ui.toggle_assist_pressed.connect(_on_toggle_assist)
	cave_ui.toggle_mute_pressed.connect(_on_toggle_mute)
	cave_ui.continue_explore_pressed.connect(func() -> void: cave_ui.hide_victory())
	cave_ui.full_restart_pressed.connect(_full_restart)
	cave_ui.set_map_renderer(cave_renderer)
	cave_ui.update_assist_button(bool(player.get("assist_mode", true)))
	cave_ui.update_mute_button(cave_audio.is_muted())
	cave_ui.sync_hud(world, player)
	cave_ui.sync_prompt(player)


func _build_viewport() -> void:
	# Fixed 384x216 pixel-art SubViewport (never resized by container stretch!).
	_world_viewport = SubViewport.new()
	_world_viewport.name = "WorldSubViewport"
	_world_viewport.size = Vector2i(CaveConstants.VIEW_W, CaveConstants.VIEW_H)
	_world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_world_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_world_viewport.handle_input_locally = false
	add_child(_world_viewport)

	if ResourceLoader.exists(RENDERER_PATH):
		var renderer_script: GDScript = load(RENDERER_PATH) as GDScript
		if renderer_script != null:
			cave_renderer = Node2D.new()
			cave_renderer.name = "CaveRenderer"
			cave_renderer.set_script(renderer_script)
			_world_viewport.add_child(cave_renderer)

	# Full-screen CanvasLayer (layer 0) displays the 384x216 texture centered & scaled cleanly
	# across the entire play area between TOP_BAR_H and HUD_BAR_H in 1280x720 canvas_items space.
	var stage_layer := CanvasLayer.new()
	stage_layer.name = "StageLayer"
	stage_layer.layer = 0
	add_child(stage_layer)

	var bg := ColorRect.new()
	bg.color = Color("#06090f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_layer.add_child(bg)

	var play_area := Control.new()
	play_area.name = "PlayArea"
	play_area.anchor_left = 0.0
	play_area.anchor_top = 0.0
	play_area.anchor_right = 1.0
	play_area.anchor_bottom = 1.0
	play_area.offset_left = 8.0
	play_area.offset_top = TOP_BAR_H + 6.0
	play_area.offset_right = -8.0
	play_area.offset_bottom = -(HUD_BAR_H + 6.0)
	play_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_layer.add_child(play_area)

	var aspect := AspectRatioContainer.new()
	aspect.ratio = float(CaveConstants.VIEW_W) / float(CaveConstants.VIEW_H)
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	aspect.alignment_horizontal = AspectRatioContainer.ALIGNMENT_CENTER
	aspect.alignment_vertical = AspectRatioContainer.ALIGNMENT_CENTER
	aspect.set_anchors_preset(Control.PRESET_FULL_RECT)
	aspect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_area.add_child(aspect)

	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color("#05070b")
	# better-ui dark-mode 10% pure-white subtle frame outline + soft ambient elevation shadow
	frame_sb.border_color = Color(1.0, 1.0, 1.0, 0.10)
	frame_sb.set_border_width_all(1)
	frame_sb.set_corner_radius_all(4)
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	frame_sb.shadow_size = 16
	frame_sb.shadow_offset = Vector2(0, 6)
	frame_sb.set_content_margin_all(1.0)
	frame.add_theme_stylebox_override("panel", frame_sb)
	aspect.add_child(frame)

	_viewport_rect = TextureRect.new()
	_viewport_rect.name = "GameViewportDisplay"
	_viewport_rect.texture = _world_viewport.get_texture()
	_viewport_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_viewport_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_viewport_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_viewport_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_viewport_rect)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if not k.pressed or k.echo:
			return
		var code: Key = k.physical_keycode
		if code == KEY_NONE:
			code = k.keycode
		match code:
			KEY_SPACE:
				_p_jump = true
			KEY_E:
				_p_interact = true
			KEY_R:
				_p_rope = true
			KEY_Q:
				_p_mode_switch = true
			KEY_F:
				_p_lamp = true
			KEY_1, KEY_KP_1:
				_p_step1 = true
			KEY_2, KEY_KP_2:
				_p_step2 = true
			KEY_3, KEY_KP_3:
				_p_step3 = true
			KEY_4, KEY_KP_4:
				_p_step4 = true
			KEY_5, KEY_KP_5:
				_p_step5 = true
			KEY_ESCAPE:
				if cave_ui != null and (cave_ui.is_manual_open() or cave_ui.is_map_open()):
					cave_ui.close_modals()
					_clear_pressed()
				else:
					_p_escape = true
			KEY_H:
				if cave_ui != null:
					cave_ui.toggle_manual()
				_clear_pressed()
			KEY_M:
				if cave_ui != null:
					cave_ui.toggle_map()
				_clear_pressed()
			KEY_N:
				_on_toggle_mute()
				_clear_pressed()
			KEY_BACKSPACE:
				if cave_ui == null or not cave_ui.is_any_modal_open():
					_respawn()
				_clear_pressed()


func _clear_pressed() -> void:
	_p_jump = false
	_p_interact = false
	_p_rope = false
	_p_mode_switch = false
	_p_lamp = false
	_p_step1 = false
	_p_step2 = false
	_p_step3 = false
	_p_step4 = false
	_p_step5 = false
	_p_escape = false


func _held(code: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)


func _build_step_input(first_step: bool) -> Dictionary:
	return {
		"left": _held(KEY_A) or _held(KEY_LEFT),
		"right": _held(KEY_D) or _held(KEY_RIGHT),
		"up": _held(KEY_W) or _held(KEY_UP),
		"down": _held(KEY_S) or _held(KEY_DOWN),
		"jump": Input.is_physical_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SPACE),
		"shift": _held(KEY_SHIFT),
		"jump_pressed": _p_jump if first_step else false,
		"interact_pressed": _p_interact if first_step else false,
		"rope_pressed": _p_rope if first_step else false,
		"mode_switch_pressed": _p_mode_switch if first_step else false,
		"lamp_pressed": _p_lamp if first_step else false,
		"step1_pressed": _p_step1 if first_step else false,
		"step2_pressed": _p_step2 if first_step else false,
		"step3_pressed": _p_step3 if first_step else false,
		"step4_pressed": _p_step4 if first_step else false,
		"step5_pressed": _p_step5 if first_step else false,
		"escape_pressed": _p_escape if first_step else false,
	}


# ---------------------------------------------------------------- loop

func _process(delta: float) -> void:
	if world.is_empty() or player.is_empty() or cave_ui == null:
		return
	var frame_dt: float = minf(delta, 0.05)
	_elapsed += frame_dt
	var paused: bool = cave_ui.is_any_modal_open()
	if not paused:
		_accumulator += frame_dt
		var guard: int = 0
		var first: bool = true
		while _accumulator >= FIXED_DT and guard < 5:
			_step_physics(first)
			first = false
			_accumulator -= FIXED_DT
			guard += 1
		if _accumulator >= FIXED_DT:
			_accumulator = 0.0
		if first:
			_clear_pressed()
		if cave_audio != null and cave_audio.has_method("update_ambient"):
			cave_audio.update_ambient(frame_dt, bool(player.get("in_waterfall", false)))
	else:
		_clear_pressed()
		_accumulator = 0.0
	if cave_renderer != null and cave_renderer.has_method("set_state"):
		cave_renderer.call("set_state", world, player, _elapsed, frame_dt)
	cave_ui.sync_hud(world, player)
	cave_ui.sync_prompt(player)
	if cave_ui.is_map_open():
		cave_ui.refresh_map(world, player, _elapsed)


func _step_physics(first_step: bool) -> void:
	var prev_on_ground: bool = bool(player.get("on_ground", false))
	var prev_vy: float = float(player.get("vy", 0.0))
	SRTPhysics.update(world, player, _build_step_input(first_step), FIXED_DT, cave_audio)
	if first_step:
		_clear_pressed()
	_drain_events()
	if not prev_on_ground and bool(player.get("on_ground", false)) and prev_vy > 70.0:
		_burst("dust", 8)
	var in_wf: bool = bool(player.get("in_waterfall", false))
	if in_wf and not _was_in_waterfall:
		_burst("splash", 10)
	_was_in_waterfall = in_wf


func _drain_events() -> void:
	var events: Array = []
	var raw: Variant = player.get("events", [])
	if raw is Array:
		events = (raw as Array).duplicate()
	player["events"] = []
	for ev_v in events:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v
		var etype: String = str(ev.get("type", ""))
		if etype == "toast":
			var text: String = str(ev.get("text", ""))
			cave_ui.push_toast(text, str(ev.get("level", "info")))
			if text.begins_with("Ölçüm kaydedildi"):
				_burst("scan", 18)
			elif text.begins_with("Sert düşüş"):
				_burst("dust", 14)
			elif text.begins_with("Bivakta"):
				_burst("spark", 12)
		elif etype == "victory":
			_burst("spark", 30)
			cave_ui.show_victory(world, player)


func _burst(kind: String, count: int) -> void:
	if cave_renderer == null or not cave_renderer.has_method("spawn_particles") or player.is_empty():
		return
	var cx: float = float(player.get("x", 0.0)) + float(player.get("w", 10.0)) * 0.5
	var cy: float = float(player.get("y", 0.0)) + float(player.get("h", 15.0)) * 0.5
	cave_renderer.call("spawn_particles", cx, cy, kind, count)


# ---------------------------------------------------------------- actions

func _on_start() -> void:
	cave_ui.push_toast("Keşif başladı! [H] SRT El Kitabı, [M] Harita. 6 ölçümü haritala.")


func _respawn() -> void:
	if world.is_empty() or player.is_empty():
		return
	SRTPhysics.respawn_at_checkpoint(world, player)
	cave_ui.push_toast("Son istasyona dönüldü.")
	_burst("dust", 8)


func _on_toggle_assist() -> void:
	if player.is_empty():
		return
	player["assist_mode"] = not bool(player.get("assist_mode", true))
	cave_ui.update_assist_button(bool(player["assist_mode"]))
	cave_ui.push_toast("SRT Rehberli Mod: [E] veya doğru adım tuşu ilerletir." if bool(player["assist_mode"]) else "SRT Uzman Mod: adımları sırayla 1-5 ile tamamla.")


func _on_toggle_mute() -> void:
	if cave_audio == null:
		return
	cave_audio.set_muted(not cave_audio.is_muted())
	cave_ui.update_mute_button(cave_audio.is_muted())


func _full_restart() -> void:
	var keep_assist: bool = bool(player.get("assist_mode", true)) if not player.is_empty() else true
	world = CaveData.build_cave()
	player = SRTPhysics.create_player(world)
	player["assist_mode"] = keep_assist
	_was_in_waterfall = false
	_accumulator = 0.0
	_clear_pressed()
	cave_ui.hide_victory()
	cave_ui.update_assist_button(keep_assist)
	cave_ui.sync_hud(world, player)
	cave_ui.sync_prompt(player)
	cave_ui.push_toast("Yeni keşif başladı. 6 ölçüm noktasını haritala!")
