class_name CaveUI
extends CanvasLayer

## DERIN KUYU — Turkish HUD, SRT prompt panel, toasts, guide, modals & field manual.
## Entire 1280x720 Control UI is built programmatically in _ready() (dark-slate pixel style).

signal start_pressed
signal reset_pressed
signal toggle_assist_pressed
signal toggle_mute_pressed
signal continue_explore_pressed
signal full_restart_pressed

const COL_RING: Color = Color(1.0, 1.0, 1.0, 0.08)
const COL_RING_HOVER: Color = Color(1.0, 1.0, 1.0, 0.14)
const COL_RING_10: Color = Color(1.0, 1.0, 1.0, 0.10)
const COL_DIVIDER: Color = Color(1.0, 1.0, 1.0, 0.06)
const COL_BAR: Color = Color("#0c1019")
const COL_CARD: Color = Color("#111724")
const COL_SURFACE: Color = Color("#171f30")
const COL_WELL: Color = Color("#080b12")
const COL_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.50)
const COL_BORDER: Color = COL_RING
const COL_BORDER_HI: Color = COL_RING_10
const COL_PANEL: Color = COL_BAR
const COL_PANEL2: Color = COL_SURFACE
const COL_INNER: Color = COL_WELL
const COL_TEXT: Color = Color("#e6edf7")
const COL_MUTED: Color = Color("#9eb0cf")
const COL_AMBER: Color = Color("#f5b942")
const COL_CYAN: Color = Color("#4de1d6")
const COL_GREEN: Color = Color("#58d679")
const COL_RED: Color = Color("#f05a5a")
const COL_ORANGE: Color = Color("#f2873f")
const COL_BTN_HOVER: Color = Color("#1f2b42")
const COL_PRIMARY: Color = Color("#d99526")
const COL_PRIMARY_HI: Color = Color("#ffd57a")
const COL_DIM: Color = Color(0.02, 0.03, 0.055, 0.80)
const COL_PROMPT_BG: Color = Color(0.055, 0.075, 0.12, 0.94)

const GUIDE_TEXTS: Array[String] = [
	"Dar geçitte sürün (S)",
	"İlk ölçüm noktasını tara (E)",
	"İpe bağlan (R) ve Desandör ile in (S)",
	"Ara istasyondan geç (1–5 / E)",
	"Cumar tırmanışa geç (Q + W)",
]

var _guide_started: bool = false
var _guide_dismissed: bool = false
var _guide_latched: Array[bool] = [false, false, false, false, false]
var _prompt_signature: String = ""

var _hud_zone: Label
var _hud_depth: Label
var _hud_mode: Label
var _hud_safety: Label
var _hud_survey: Label
var _bar_stamina: ProgressBar
var _bar_battery: ProgressBar
var _bar_rope: ProgressBar
var _btn_assist: Button
var _btn_mute: Button

var _prompt_panel: PanelContainer
var _prompt_title: Label
var _prompt_steps: VBoxContainer
var _prompt_hint: Label

var _guide_panel: PanelContainer
var _guide_step_labels: Array[Label] = []
var _guide_complete: VBoxContainer

var _toast_feed: VBoxContainer

var _start_overlay: Control
var _tab_intro_btn: Button
var _tab_controls_btn: Button
var _panel_intro: VBoxContainer
var _panel_controls: VBoxContainer

var _manual_overlay: Control
var _map_overlay: Control
var _map_view: Control
var _victory_overlay: Control
var _victory_summary: Label
var _victory_stats: GridContainer

var _last_world: Dictionary = {}
var _last_player: Dictionary = {}
var _last_time: float = 0.0
var _map_renderer: Node = null
var _icon_cache: Dictionary = {}
var _meter_pct: Dictionary = {}
var _hud_compass: TextureRect = null


class MapView:
	extends Control
	var ui_ref: CaveUI = null
	func _draw() -> void:
		if ui_ref != null:
			ui_ref._draw_map(self)


func _ready() -> void:
	layer = 10
	_build_top_bar()
	_build_hud_bar()
	_build_prompt()
	_build_guide()
	_build_toast_feed()
	_build_start_overlay()
	_build_manual_overlay()
	_build_map_overlay()
	_build_victory_overlay()
	_guide_panel.visible = false
	_prompt_panel.visible = false
	_manual_overlay.visible = false
	_map_overlay.visible = false
	_victory_overlay.visible = false
	_start_overlay.visible = true


# ---------------------------------------------------------------- styles

func _flat(fill: Color, border: Color, radius: int, bw: int = 1, shadow: bool = false, ml: float = 0.0, mr: float = 0.0, mt: float = 0.0, mb: float = 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = ml
	s.content_margin_right = mr
	s.content_margin_top = mt
	s.content_margin_bottom = mb
	if shadow:
		s.shadow_color = COL_SHADOW
		s.shadow_size = 18
		s.shadow_offset = Vector2(0, 8)
	return s


func _style(fill: Color, border: Color, bw: int = 1, bl: int = -1, radius: int = 8) -> StyleBoxFlat:
	var s: StyleBoxFlat = _flat(fill, border, radius, bw)
	if bl >= 0:
		s.border_width_left = bl
	s.content_margin_left = 10.0
	s.content_margin_right = 10.0
	s.content_margin_top = 6.0
	s.content_margin_bottom = 6.0
	return s


func _svg_icon(icon_key: String) -> ImageTexture:
	if _icon_cache.has(icon_key):
		return _icon_cache[icon_key] as ImageTexture
	var bodies: Dictionary = {
		"book": '<path d="M3 2.5h9.8V13H3z"/><path d="M5.6 2.5V13"/><path d="M8.2 5.4h3"/>',
		"map": '<path d="M5.5 3L2 4.5v9L5.5 12l5 1.5L14 12V3l-3.5 1.5z"/><path d="M5.5 3v9M10.5 4.5v9"/>',
		"shield_outline": '<path d="M8 1.8l5 1.8v4c0 3.2-2.1 5.4-5 6.6C5.1 13 3 10.8 3 7.6v-4z"/>',
		"shield_filled": '<path fill="white" stroke="white" d="M8 1.8l5 1.8v4c0 3.2-2.1 5.4-5 6.6C5.1 13 3 10.8 3 7.6v-4z"/>',
		"volume_on": '<path fill="white" stroke="white" d="M2.5 6v4h2.5L9 12.6V3.4L5 6z"/><path d="M11.2 5.6a3.4 3.4 0 0 1 0 4.8M12.8 4a5.8 5.8 0 0 1 0 8"/>',
		"volume_off": '<path fill="white" stroke="white" d="M2.5 6v4h2.5L9 12.6V3.4L5 6z"/><path d="M11 6l4 4M15 6l-4 4"/>',
		"reset": '<path d="M13.5 8a5.5 5.5 0 1 1-1.6-3.9"/><path d="M13.7 1.8v3h-3"/>',
		"play": '<path fill="white" stroke="white" d="M6.2 3.2v9.6L13.2 8z"/>',
		"close": '<path d="M4 4l8 8M12 4l-8 8"/>',
		"compass": '<circle cx="8" cy="8" r="6.2"/><path d="M10.5 5.5L9.2 9.2 5.5 10.5 6.8 6.8z"/>',
		"check": '<path d="M3 8.5l3.2 3.2L13 4.8"/>',
	}
	var body: String = str(bodies.get(icon_key, bodies["check"]))
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16"><g stroke="white" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" fill="none">' + body + "</g></svg>"
	var img := Image.new()
	if img.load_svg_from_string(svg, 1.0) != OK:
		return null
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[icon_key] = tex
	return tex


func _apply_icon(b: Button, icon_key: String, active_color: Color = COL_CYAN) -> void:
	if icon_key == "":
		return
	var tex: ImageTexture = _svg_icon(icon_key)
	if tex != null:
		b.icon = tex
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_constant_override("h_separation", 6)
	b.add_theme_color_override("icon_normal_color", COL_MUTED)
	b.add_theme_color_override("icon_hover_color", Color.WHITE)
	b.add_theme_color_override("icon_pressed_color", active_color)
	b.add_theme_color_override("icon_focus_color", active_color)
	b.add_theme_color_override("icon_disabled_color", COL_MUTED)


func _label(text: String, size: int = 12, color: Color = COL_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, kind: String = "", icon_key: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_font_size_override("font_size", 12)
	var ml: float = 10.0 if icon_key != "" else 12.0
	var mr: float = 12.0
	# Concentric buttons: radius 8, 1px white ring (0.08 normal / 0.14 hover).
	var normal: StyleBoxFlat = _flat(COL_SURFACE, COL_RING, 8, 1, false, ml, mr, 6.0, 6.0)
	var hover: StyleBoxFlat = _flat(COL_BTN_HOVER, COL_RING_HOVER, 8, 1, false, ml, mr, 6.0, 6.0)
	var pressed: StyleBoxFlat = _flat(COL_WELL, COL_RING_HOVER, 8, 1, false, ml, mr, 6.0, 6.0)
	var font_col: Color = COL_TEXT
	if kind == "primary":
		normal = _flat(COL_PRIMARY, Color(1.0, 1.0, 1.0, 0.14), 8, 1, true, ml, mr, 6.0, 6.0)
		hover = _flat(Color("#f0ae3c"), Color(1.0, 1.0, 1.0, 0.14), 8, 1, true, ml, mr, 6.0, 6.0)
		pressed = _flat(COL_PRIMARY, Color(1.0, 1.0, 1.0, 0.14), 8, 1, true, ml, mr, 6.0, 6.0)
		font_col = Color("#0c0e14")
	elif kind == "danger":
		hover = _flat(COL_BTN_HOVER, Color(1.0, 1.0, 1.0, 0.14), 8, 1, false, ml, mr, 6.0, 6.0)
	elif kind == "ghost":
		normal = _flat(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 6, 1, false, ml, mr, 6.0, 6.0)
		hover = _flat(COL_BTN_HOVER, COL_RING_HOVER, 6, 1, false, ml, mr, 6.0, 6.0)
		pressed = _flat(COL_WELL, COL_RING_HOVER, 6, 1, false, ml, mr, 6.0, 6.0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", _flat(Color(0.0, 0.0, 0.0, 0.0), COL_RING_HOVER, 8, 1))
	b.add_theme_stylebox_override("disabled", _flat(COL_SURFACE, COL_RING, 8, 1, false, ml, mr, 6.0, 6.0))
	b.add_theme_color_override("font_color", font_col)
	b.add_theme_color_override("font_hover_color", font_col)
	b.add_theme_color_override("font_pressed_color", font_col)
	b.add_theme_color_override("font_focus_color", font_col)
	b.add_theme_color_override("font_disabled_color", COL_MUTED)
	if icon_key != "":
		var active_col: Color = COL_AMBER if kind == "primary" else COL_CYAN
		_apply_icon(b, icon_key, active_col)
		if kind == "primary":
			b.add_theme_color_override("icon_normal_color", Color("#0c0e14"))
			b.add_theme_color_override("icon_hover_color", Color("#0c0e14"))
			b.add_theme_color_override("icon_pressed_color", Color("#0c0e14"))
	return b


func _panel(fill: Color, border: Color, bw: int = 1, radius: int = 8, shadow: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _flat(fill, border, radius, bw, shadow))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


func _vdiv(parent: Container) -> void:
	var sep := VSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_DIVIDER
	sep.add_theme_stylebox_override("separator", sb)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(sep)


func _margin(parent: Control, l: int, r: int, t: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_bottom", b)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(m)
	return m


func _bar(fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(110, 10)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Track radius 5, padding 1 -> fill radius 4 (5 = 4 + 1).
	var bg: StyleBoxFlat = _flat(COL_WELL, COL_RING, 5, 1, false, 1.0, 1.0, 1.0, 1.0)
	var fg: StyleBoxFlat = _flat(fill, fill, 4, 0, false, 1.0, 1.0, 1.0, 1.0)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _set_bar(bar: ProgressBar, value: float, warn_at: float, danger_at: float, ok: Color, warn: Color, danger: Color) -> void:
	if bar == null:
		return
	var v: float = clampf(value, 0.0, 100.0)
	bar.value = v
	var col: Color = ok
	if v <= danger_at:
		col = danger
	elif v <= warn_at:
		col = warn
	var fg: StyleBox = bar.get_theme_stylebox("fill")
	if fg is StyleBoxFlat:
		(fg as StyleBoxFlat).bg_color = col
		(fg as StyleBoxFlat).border_color = col


func _hud_item(parent: Container, caption: String) -> Label:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	box.add_child(_label(caption, 9, COL_MUTED))
	var val: Label = _label("—", 12)
	box.add_child(val)
	return val


func _meter(parent: Container, caption: String, fill: Color) -> ProgressBar:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	head.add_child(_label(caption, 9, COL_MUTED))
	var pct: Label = _label("%100", 9, COL_MUTED)
	pct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(pct)
	_meter_pct[caption] = pct
	var bar: ProgressBar = _bar(fill)
	box.add_child(bar)
	return bar


# ---------------------------------------------------------------- top & bottom bars

func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	var bar_sb: StyleBoxFlat = _flat(COL_BAR, COL_RING, 0, 0)
	bar_sb.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", bar_sb)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 48.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var m: MarginContainer = _margin(bar, 14, 14, 7, 7)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(row)
	var badge := _panel(COL_AMBER, Color(1.0, 1.0, 1.0, 0.14), 1, 6)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_lbl: Label = _label("SRT", 12, Color("#0b0e14"))
	badge_lbl.add_theme_color_override("font_color", Color("#0b0e14"))
	badge.add_child(badge_lbl)
	row.add_child(badge)
	row.add_child(_label("DERİN KUYU", 17, Color("#fff6d9")))
	var sub: Label = _label("v1.2 · Karst Mağara Keşif & Tek İp Tekniği (Godot)", 11, COL_MUTED)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(sub)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	var b_manual: Button = _button("[H] El Kitabı", "", "book")
	b_manual.tooltip_text = "SRT El Kitabı (H)"
	b_manual.pressed.connect(func() -> void: toggle_manual())
	row.add_child(b_manual)
	var b_map: Button = _button("[M] Harita", "", "map")
	b_map.tooltip_text = "Mağara Haritası (M)"
	b_map.pressed.connect(func() -> void: toggle_map())
	row.add_child(b_map)
	_btn_assist = _button("Rehberli", "", "shield_filled")
	_btn_assist.tooltip_text = "SRT Yardım Modu"
	_btn_assist.pressed.connect(func() -> void: toggle_assist_pressed.emit())
	row.add_child(_btn_assist)
	_btn_mute = _button("[N] Ses", "", "volume_on")
	_btn_mute.tooltip_text = "Sesi Aç/Kapat (N)"
	_btn_mute.pressed.connect(func() -> void: toggle_mute_pressed.emit())
	row.add_child(_btn_mute)
	var b_reset: Button = _button("Yeniden Başla", "danger", "reset")
	b_reset.tooltip_text = "Son İstasyona Dön (Backspace)"
	b_reset.pressed.connect(func() -> void: reset_pressed.emit())
	row.add_child(b_reset)


func _build_hud_bar() -> void:
	var bar := PanelContainer.new()
	var bar_sb: StyleBoxFlat = _flat(COL_BAR, COL_RING, 0, 0)
	bar_sb.border_width_top = 1
	bar.add_theme_stylebox_override("panel", bar_sb)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -58.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var m: MarginContainer = _margin(bar, 14, 14, 8, 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(row)
	_hud_zone = _hud_item(row, "BÖLGE")
	_vdiv(row)
	_hud_depth = _hud_item(row, "DERİNLİK")
	_vdiv(row)
	_hud_mode = _hud_item(row, "SRT DURUMU")
	_hud_mode.add_theme_color_override("font_color", COL_CYAN)
	_vdiv(row)
	_hud_safety = _hud_item(row, "EMNİYET")
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	_vdiv(row)
	_bar_stamina = _meter(row, "ENERJİ", COL_GREEN)
	_vdiv(row)
	_bar_battery = _meter(row, "LAMBA", COL_AMBER)
	_vdiv(row)
	_bar_rope = _meter(row, "İP SAĞLIĞI", COL_CYAN)
	_vdiv(row)
	var survey_box := VBoxContainer.new()
	survey_box.add_theme_constant_override("separation", 1)
	survey_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(survey_box)
	survey_box.add_child(_label("ÖLÇÜM", 9, COL_MUTED))
	var survey_row := HBoxContainer.new()
	survey_row.add_theme_constant_override("separation", 4)
	survey_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	survey_box.add_child(survey_row)
	_hud_compass = TextureRect.new()
	_hud_compass.texture = _svg_icon("compass")
	_hud_compass.custom_minimum_size = Vector2(16, 16)
	_hud_compass.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hud_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_compass.modulate = COL_AMBER
	survey_row.add_child(_hud_compass)
	_hud_survey = _label("0 / 6", 12, COL_AMBER)
	survey_row.add_child(_hud_survey)
	_hud_zone.text = "Giriş Galerisi"
	_hud_depth.text = "-0m"
	_hud_mode.text = "Yürüyüş"
	_hud_safety.text = "Serbest"
	_hud_survey.text = "0 / 6"


# ---------------------------------------------------------------- prompt, guide, toasts

func _build_prompt() -> void:
	# Floating panel: outer radius 12 = inner step radius 5 + padding 6 + border 1.
	_prompt_panel = _panel(COL_PROMPT_BG, COL_RING, 1, 12, true)
	var prompt_sb: StyleBoxFlat = _prompt_panel.get_theme_stylebox("panel") as StyleBoxFlat
	prompt_sb.border_color = COL_RING
	prompt_sb.border_width_top = 1
	prompt_sb.border_width_left = 1
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_prompt_panel.offset_left = -270.0
	_prompt_panel.offset_right = 270.0
	_prompt_panel.offset_top = 62.0
	_prompt_panel.offset_bottom = 62.0
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt_panel)
	var m: MarginContainer = _margin(_prompt_panel, 6, 6, 6, 6)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(box)
	_prompt_title = _label("", 13, COL_AMBER)
	box.add_child(_prompt_title)
	_prompt_steps = VBoxContainer.new()
	_prompt_steps.add_theme_constant_override("separation", 4)
	_prompt_steps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_prompt_steps)
	_prompt_hint = _label("", 11, COL_CYAN)
	box.add_child(_prompt_hint)


func _build_guide() -> void:
	_guide_panel = _panel(COL_PROMPT_BG, COL_RING, 1, 12, true)
	_guide_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_guide_panel.offset_left = 18.0
	_guide_panel.offset_top = 62.0
	_guide_panel.offset_right = 18.0 + 258.0
	_guide_panel.offset_bottom = 62.0
	add_child(_guide_panel)
	var m: MarginContainer = _margin(_guide_panel, 6, 6, 6, 6)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	m.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	var title: Label = _label("İlk Keşif Rehberi", 13, COL_AMBER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_btn: Button = _button("", "ghost", "close")
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.tooltip_text = "Rehberi gizle"
	close_btn.pressed.connect(func() -> void: _dismiss_guide())
	head.add_child(close_btn)
	for i in range(GUIDE_TEXTS.size()):
		var row := _panel(Color(1.0, 1.0, 1.0, 0.04), COL_RING, 1, 5)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rm: MarginContainer = _margin(row, 6, 6, 3, 3)
		rm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l: Label = _label("[ ]  " + GUIDE_TEXTS[i], 12, COL_TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rm.add_child(l)
		box.add_child(row)
		_guide_step_labels.append(l)
	_guide_complete = VBoxContainer.new()
	_guide_complete.add_theme_constant_override("separation", 6)
	box.add_child(_guide_complete)
	_guide_complete.add_child(_label("İlk keşif eğitimi tamamlandı!", 12, COL_GREEN))
	var hide_btn: Button = _button("Rehberi Gizle", "", "check")
	hide_btn.pressed.connect(func() -> void: _dismiss_guide())
	_guide_complete.add_child(hide_btn)
	_guide_complete.visible = false


func _build_toast_feed() -> void:
	_toast_feed = VBoxContainer.new()
	_toast_feed.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_toast_feed.offset_left = 18.0
	_toast_feed.offset_right = 418.0
	_toast_feed.offset_top = -190.0
	_toast_feed.offset_bottom = -70.0
	_toast_feed.add_theme_constant_override("separation", 6)
	_toast_feed.alignment = BoxContainer.ALIGNMENT_END
	_toast_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_feed)


func _fit_height(p: Control, top_off: float) -> void:
	if p == null:
		return
	var h: float = p.get_combined_minimum_size().y
	p.offset_top = top_off
	p.offset_bottom = top_off + maxf(h, 8.0)


# ---------------------------------------------------------------- overlays

func _make_overlay(min_size: Vector2) -> Dictionary:
	var dim := ColorRect.new()
	dim.color = COL_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)
	var card := _panel(COL_CARD, COL_RING_10, 1, 18, true)
	card.custom_minimum_size = min_size
	center.add_child(card)
	return {"root": dim, "card": card}


func _card_box(card: PanelContainer) -> VBoxContainer:
	# Modal outer radius 18 with padding 10; inner sections use radius 10 / 8.
	var m: MarginContainer = _margin(card, 10, 10, 10, 10)
	m.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	m.add_child(box)
	return box


func _scroll_box(card: PanelContainer, w: float, h: float) -> VBoxContainer:
	var m: MarginContainer = _margin(card, 10, 10, 10, 10)
	m.mouse_filter = Control.MOUSE_FILTER_STOP
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(w, h)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	m.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	return box


func _modal_head(parent: BoxContainer, title: String, close_text: String, on_close: Callable) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	parent.add_child(head)
	var t: Label = _label(title, 16, COL_AMBER)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var b: Button = _button(close_text, "", "close")
	b.tooltip_text = close_text
	b.pressed.connect(on_close)
	head.add_child(b)
	var sep := HSeparator.new()
	var sep_sb := StyleBoxFlat.new()
	sep_sb.bg_color = COL_RING
	sep.add_theme_stylebox_override("separator", sep_sb)
	parent.add_child(sep)


func _build_start_overlay() -> void:
	var o: Dictionary = _make_overlay(Vector2(680, 0))
	_start_overlay = o["root"]
	var box: VBoxContainer = _card_box(o["card"])
	var crest: Label = _label("SRT · KARST SPELEOLOJİ KEŞİF EKİBİ", 12, COL_CYAN)
	box.add_child(crest)
	box.add_child(_label("DERİN KUYU", 28, COL_AMBER))
	var lead: Label = _label("Toroslar'ın derin karstik düdeni, seni ve tek ip ekipmanını bekliyor. Karanlıkta kaybolmadan 6 ölçüm noktasını haritala ve gün ışığına güvenle geri dön.", 13, Color("#cdd9ee"))
	lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(lead)
	# Tab pill container: outer radius 10 = tab radius 6 + padding 3 + border 1.
	var tab_shell := _panel(COL_WELL, COL_RING, 1, 10)
	var tab_sb: StyleBoxFlat = tab_shell.get_theme_stylebox("panel") as StyleBoxFlat
	tab_sb.content_margin_left = 3.0
	tab_sb.content_margin_right = 3.0
	tab_sb.content_margin_top = 3.0
	tab_sb.content_margin_bottom = 3.0
	tab_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.0)
	tab_sb.shadow_size = 0
	tab_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tab_shell)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_shell.add_child(tabs)
	_tab_intro_btn = _button("Nasıl Oynanır? (Kısa Anlatım)", "ghost")
	_tab_intro_btn.pressed.connect(func() -> void: _select_start_tab(true))
	tabs.add_child(_tab_intro_btn)
	_tab_controls_btn = _button("Tuşlar & SRT İpuçları", "ghost")
	_tab_controls_btn.pressed.connect(func() -> void: _select_start_tab(false))
	tabs.add_child(_tab_controls_btn)
	_panel_intro = _build_intro_panel(box)
	_panel_controls = _build_controls_panel(box)
	_panel_controls.visible = false
	_select_start_tab(true)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)
	var b_manual: Button = _button("SRT El Kitabı", "", "book")
	b_manual.pressed.connect(func() -> void: toggle_manual(true))
	actions.add_child(b_manual)
	var b_start: Button = _button("KEŞFE BAŞLA", "primary", "play")
	b_start.add_theme_font_size_override("font_size", 14)
	b_start.pressed.connect(func() -> void:
		hide_start()
		start_pressed.emit())
	actions.add_child(b_start)


func _build_intro_panel(parent: BoxContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	var gear := FlowContainer.new()
	gear.add_theme_constant_override("h_separation", 6)
	gear.add_theme_constant_override("v_separation", 6)
	box.add_child(gear)
	for pill_text in ["Kask & Lamba", "Desandör İniş", "Cumar: Croll+El Cumarı", "Uzun/Kısa Göbek Bağı", "Takılgeç", "Şişme Bot", "DistoX Ölçüm"]:
		var pill := _panel(Color(1.0, 1.0, 1.0, 0.04), COL_RING, 1, 6)
		var pill_m: MarginContainer = _margin(pill, 8, 8, 3, 3)
		pill_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pl: Label = _label(pill_text, 11, COL_CYAN)
		pill_m.add_child(pl)
		gear.add_child(pill)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	var cards: Array = [
		["Keşfet & Sürün", "A/D ile mağarada yürü, dar tavanlı geçitlerde S basılı tutarak eğil ve sürün, E ile ölçüm noktalarını tara."],
		["İpe Bağlan & İn (Desandör)", "Kuyu başındaki ipin yanında R tuşuyla bağlan, S ile kontrollü in (Shift hızlı iniş)."],
		["SRT İstasyon Geçişleri", "Ara istasyon (Rebelay), yönlendirici ve düğümlerde ekrandaki 1–5 (Rehberli modda E) adımlarını uygula; Y-Belay kur, yatay hatta Takılgeç ile ilerle."],
		["Yukarı Çık (Cumar) & Sarkaç", "İpteyken Q ile Desandör <-> Cumar geçişi yap, W + Space (Cumar pompası) ile tırman; A/D ile sarkaç yap."],
	]
	for i in range(cards.size()):
		var card := _panel(COL_WELL, COL_RING, 1, 10)
		var inner := HBoxContainer.new()
		inner.add_theme_constant_override("separation", 8)
		var card_m: MarginContainer = _margin(card, 8, 8, 8, 8)
		card_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_m.add_child(inner)
		var num_box := _panel(COL_SURFACE, COL_RING, 1, 6)
		num_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num_box.custom_minimum_size = Vector2(26, 26)
		var num_lbl: Label = _label(str(i + 1), 14, COL_AMBER)
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num_box.add_child(num_lbl)
		inner.add_child(num_box)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		inner.add_child(col)
		col.add_child(_label(str(cards[i][0]), 12, COL_TEXT))
		var body: Label = _label(str(cards[i][1]), 12, Color("#cdd9ee"))
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(body)
		grid.add_child(card)
	return box


func _build_controls_panel(parent: BoxContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	var grid_panel := _panel(COL_WELL, COL_RING, 1, 10)
	var gp_m: MarginContainer = _margin(grid_panel, 8, 8, 8, 8)
	gp_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(grid_panel)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	gp_m.add_child(grid)
	var rows: Array = [
		["A / D", "Yürü & İpte Sarkaç"],
		["W / S", "Tırman (Cumar) / İn (Desandör)"],
		["Space", "Zıpla / Cumar Pompası"],
		["S", "Yerde Eğil / Dar Geçitte Sürün (basılı tut)"],
		["R", "İpe / Takılgeçe Bağlan & Çık"],
		["Q", "İniş (Desandör) <-> Tırmanış (Cumar)"],
		["E", "İstasyon / Göbek Bağı / Ölçüm"],
		["1 2 3 4 5", "SRT Geçiş Adımları"],
		["F", "Kafa Lambası (Düşük/Yüksek/Spot)"],
		["M | H", "Mağara Haritası | El Kitabı"],
		["N", "Ses Aç / Kapat"],
		["Backspace", "Son İstasyona Dön"],
	]
	for r in rows:
		var keycap := _panel(COL_SURFACE, COL_RING, 1, 6)
		keycap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		keycap.custom_minimum_size = Vector2(110, 0)
		var km: MarginContainer = _margin(keycap, 8, 8, 3, 3)
		km.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var key_lbl: Label = _label(str(r[0]), 12, Color("#ffe299"))
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		km.add_child(key_lbl)
		grid.add_child(keycap)
		grid.add_child(_label(str(r[1]), 12, COL_TEXT))
	var tips := VBoxContainer.new()
	tips.add_theme_constant_override("separation", 4)
	box.add_child(tips)
	tips.add_child(_label("İpucu: Üçgen Gri Çadır (Mumlu Kamp) olanında E ile pil/enerji doldur.", 12, Color("#cdd9ee")))
	tips.add_child(_label("İpucu: Kısa sığ sularda yürüyerek geç; uzun yeraltı göllerinde kıyıdaki şişme bota E ile binip A/D ile kürek çek.", 12, Color("#cdd9ee")))
	tips.add_child(_label("İpucu: Takılgeç <-> dikey hat geçişi: önce uzun ve kısa göbek bağlarını bağla, sonra desandörden çık; ara loopları el cumarıyla geç.", 12, Color("#cdd9ee")))
	tips.add_child(_label("İpucu: H ile SRT El Kitabını istediğin zaman aç.", 12, Color("#cdd9ee")))
	return box


func _select_start_tab(intro_active: bool) -> void:
	_panel_intro.visible = intro_active
	_panel_controls.visible = not intro_active
	_apply_tab_btn(_tab_intro_btn, intro_active)
	_apply_tab_btn(_tab_controls_btn, not intro_active)


func _apply_tab_btn(b: Button, active: bool) -> void:
	if b == null:
		return
	var fill: Color = Color("#1f2b42") if active else Color(0.0, 0.0, 0.0, 0.0)
	var ring: Color = COL_RING_HOVER if active else Color(0.0, 0.0, 0.0, 0.0)
	b.add_theme_stylebox_override("normal", _flat(fill, ring, 6, 1, false, 12.0, 12.0, 6.0, 6.0))
	b.add_theme_stylebox_override("hover", _flat(Color("#1f2b42") if active else Color(1.0, 1.0, 1.0, 0.06), COL_RING_HOVER, 6, 1, false, 12.0, 12.0, 6.0, 6.0))
	b.add_theme_stylebox_override("pressed", _flat(fill, ring, 6, 1, false, 12.0, 12.0, 6.0, 6.0))
	var fc: Color = Color.WHITE if active else COL_MUTED
	b.add_theme_color_override("font_color", fc)
	b.add_theme_color_override("font_hover_color", fc)
	b.add_theme_color_override("font_pressed_color", fc)


func _build_manual_overlay() -> void:
	var o: Dictionary = _make_overlay(Vector2(800, 620))
	_manual_overlay = o["root"]
	var box: VBoxContainer = _card_box(o["card"])
	_modal_head(box, "SRT Mağaracılık El Kitabı", "Kapat [H]", func() -> void: _manual_overlay.visible = false)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(752, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	scroll.add_child(body)
	for sec in _manual_sections():
		var panel := _panel(COL_WELL, COL_RING, 1, 10)
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 4)
		var sec_m: MarginContainer = _margin(panel, 8, 8, 8, 8)
		sec_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sec_m.add_child(inner)
		inner.add_child(_label(str(sec[0]), 13, COL_CYAN))
		var text_lbl: Label = _label(str(sec[1]), 12, Color("#cdd9ee"))
		text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_child(text_lbl)
		body.add_child(panel)



func _build_map_overlay() -> void:
	var o: Dictionary = _make_overlay(Vector2(560, 0))
	_map_overlay = o["root"]
	var box: VBoxContainer = _card_box(o["card"])
	_modal_head(box, "Karst Mağara Topografyası (Keşif Haritası)", "Kapat [M]", func() -> void: _map_overlay.visible = false)
	var frame := _panel(Color("#06090f"), COL_RING_10, 1, 8)
	var frame_sb: StyleBoxFlat = frame.get_theme_stylebox("panel") as StyleBoxFlat
	frame_sb.content_margin_left = 1.0
	frame_sb.content_margin_right = 1.0
	frame_sb.content_margin_top = 1.0
	frame_sb.content_margin_bottom = 1.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(frame)
	_map_view = MapView.new()
	_map_view.custom_minimum_size = Vector2(480, 384)
	_map_view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_map_view as MapView).ui_ref = self
	frame.add_child(_map_view)
	var legend := FlowContainer.new()
	legend.add_theme_constant_override("h_separation", 12)
	legend.add_theme_constant_override("v_separation", 4)
	box.add_child(legend)
	var items: Array = [
		[Color("#ffe252"), "Mağaracı"],
		[Color("#e8e2c5"), "SRT İpi"],
		[Color("#e8e2c5"), "Takılgeç"],
		[Color("#f2873f"), "İstasyon/Rebelay"],
		[Color("#4de1d6"), "Ölçüm Noktası"],
		[Color("#58d679"), "Kamp (Gri Çadır / Pil)"],
		[Color("#4de1d6"), "Şişme Bot"],
	]
	for it in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(9, 9)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ds := StyleBoxFlat.new()
		ds.bg_color = it[0]
		ds.corner_radius_top_left = 0
		ds.corner_radius_top_right = 0
		ds.corner_radius_bottom_left = 0
		ds.corner_radius_bottom_right = 0
		dot.add_theme_stylebox_override("panel", ds)
		row.add_child(dot)
		row.add_child(_label(str(it[1]), 11, COL_MUTED))
		legend.add_child(row)


func _build_victory_overlay() -> void:
	var o: Dictionary = _make_overlay(Vector2(660, 0))
	_victory_overlay = o["root"]
	var box: VBoxContainer = _card_box(o["card"])
	box.add_child(_label("* KEŞİF TAMAMLANDI *", 12, COL_CYAN))
	box.add_child(_label("DERİN KUYU HARİTALANDI!", 26, COL_AMBER))
	_victory_summary = _label("", 13, Color("#cdd9ee"))
	_victory_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_victory_summary)
	_victory_stats = GridContainer.new()
	_victory_stats.columns = 2
	_victory_stats.add_theme_constant_override("h_separation", 8)
	_victory_stats.add_theme_constant_override("v_separation", 8)
	box.add_child(_victory_stats)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)
	var b_cont: Button = _button("Mağarayı Gezmeye Devam Et", "primary")
	b_cont.pressed.connect(func() -> void:
		hide_victory()
		continue_explore_pressed.emit())
	actions.add_child(b_cont)
	var b_restart: Button = _button("Yeni Keşif Başlat")
	b_restart.pressed.connect(func() -> void: full_restart_pressed.emit())
	actions.add_child(b_restart)


# ---------------------------------------------------------------- manual text (ported 1:1)

func _manual_sections() -> Array:
	return [
		["1. Y-Belay Kurulumu", "Her kuyunun başında iki çelik spit, yükü paylaşan bir Y (V) bağlantısıyla eşlenir. Önce iki baklanın yük dengesini ayarla, kısa göbek bağını (cowstail) istasyona gövde boyunun yaklaşık yarısında tak, ardından statik SRT ipini maillon halkasından kuyuya bırak. İp yere sürtmemeli, su birikintisine değmemeli ve yarıkta keskin kenara oturmamalıdır. Bu oyunda Y-Belay, kurulu olmayan kuyu başında E ile 3 adımlı SRT geçişiyle kurulur."],
		["2. Desandör ile İniş & Fren Kontrolü", "Desandör iniş aleti ipe çift kelebek halkayla takılır; iniş hızı baskı koluyla değil serbest elin ipi tutuş şiddetiyle (fren) ayarlanır. Önce göbek bağını takılı bırak, Desandör'ü ip üzerinde aşağı kaydır, sonra fren elini gevşeterek yumuşakça akıt. Hızlı inişte Desandör gövdesi ısınır: ısınma hissi varsa dur ve soğumasını bekle. Bu oyunda iniş S (hızlı iniş için Shift), sarkaç düzeltmesi A/D ile yapılır."],
		["3. Cumar Sistemi ile Tırmanış (Croll + El Cumarı)", "Cumar sisteminde gövdenin ağırlığı Croll (göğüs ascenderi) ve bir ayak halkasına bağlı El Cumarı el ascenderi paylaşır. Oturarak geriye yaslan, ayak halkasında yüksel, El Cumarı'nı yukarı kaydır, Croll'u ipe oturt ve oturma kemeriyle paylaştır. Ritmik pompa (otur-kalk) enerjiyi korur; tırmanışta nefesini tutma. Bu oyunda Q ile Desandör<->Cumar arasında geçiş yapılır, W tırmandırır, Space Cumar pompasıdır; A/D sarkacı düzeltir."],
		["4. Ara İstasyon (Rebelay) — 5 Adımlı Güvenli Geçiş", "Ara istasyon ipi tek uzun parçadan iki bele böler; amaç sürtünmeyi ve şelale temasını azaltmaktır. Sıralama katıdır: 1. kısa göbek bağını ara istasyona tak (iki kol birden kilitlenir), 2. Desandör ya da El Cumarı/Croll'u alt ipe aktar, 3. göbek bağını çöz ve harekete devam et. Bu oyunda rebelay adımları 1–5 tuşlarıyla (Rehberli modda E) tamamlanır: kısa göbek bağı -> desandörü sökmeden üst ipe el cumarı -> desandörü alt ipe bağla ve kilitle -> kısa göbek bağını al -> el cumarını al!"],
		["5. Takılgeç (Yatay Hat) & Loop Geçişi", "Yatay hatta uzun ve kısa göbek bağları takılı ilerlersin (A/D). Dikey ipten takılgeçe geçiş sırası: önce uzun ve kısa göbek bağlarını takılgeçe bağla, sonra desandörden çık ve takılgeçte ilerlemeye başla (E, 2 adım). Takılgeçten dikey ipe dönüş: desandörü dikey ipe bağla ve kilitle, sonra uzun ve kısa göbek bağlarını takılgeçten al ve dikey hatta devam et (R veya E, 2 adım). Ara spitteki loopa geçmek için el cumarını sonraki hatta bağla, uzun göbek bağını sonraki loopa aktar, kısa göbek bağını aktar ve el cumarını al (3 adım). Yerden takılgeçe R ile bağlanabilir, takılgeç ucunda veya sağlam balkonda R ile güvenle inebilirsin."],
		["6. Yönlendirici (Deviation) & Şelale Kaçışı", "Deviation, ipin ana cıltasından ayrı bir spitten yönlendirilmesidir; şelale perdesi ve sürtünme kenarlarından uzak durmayı sağlar. Uzun göbek bağıyla yönlendiriciye sabitle, karabin/perlonu sistemin diğer tarafına aktar, ipi perde dışına al ve devam et. İp şelale içinde kalırsa mağaracı üşür ve enerjisi tükenir. Bu oyunda deviation geçişi 3 adımlıdır; şelaleyi A/D sarkacıyla yanal olarak da kaçabilirsin."],
		["7. İp Düğümü (Kelebek Düğüm) Geçişi", "İki ip parçasının birleştiği kelebek düğüm (alpine butterfly) geçiş ister: düğümün üstüne El Cumarı ve göbek bağı takılır, iniş/tırmanış aleti düğümün öbür tarafına geçirilir, emniyet çözülür. Düğümü ip üzerinde asla zorlama; ağırlığı önce göbek bağına ver. Bu oyunda düğüm geçişi de 1-2-3 (veya Rehberli modda E) adımlarıyla yapılır."],
		["8. Sarkaç (Pendulum) & Dar Geçit Sürünme", "Sarkaç: ip üzerindeyken A/D ile ritmik itme yap; aşırı savrulma ip sürtünmesini artırır, özellikle keskin sürtünme kenarlarında ipi aşındırır. Karşı duvardaki oyuğa erişmek için kısa salınımlarla hedefe yaklaş ve ip ucunda beklemeden tutun. Dar geçit: tek karo yüksekliğindeki sürünme pasajında S basılı tutarak alçal ve sürün; sırt çantasını önde iterek ilerle. S bırakıldığında tavan müsaitse otomatik ayağa kalkarsın; üstte kaya varsa sürünme sürer."],
		["9. Kafa Lambası, Üçgen Gri Çadır Kampı, Şişme Bot & Ölçüm", "F kafa lambasını Düşük -> Yüksek -> Uzak Spot -> Kapalı döngüsünde değiştirir; Spot uzak duvar ve ip hattını, Yüksek genel galeriyi aydınlatır. Pil tamamen biterse acil loş ışık devreye girerek tam karanlıkta kalmayı önler. Bivakta E ile dinlen: pil ve enerji dolar, ipler onarılır, checkpoint güncellenir. Ölçüm istasyonları (cairn + DistoX hedefi) E ile taranır; 6 ölçüm tamamlanırsa keşif biter. Harita M, el kitabı H, son istasyona dönüş Backspace / Yeniden Başla düğmesidir. Kısa sığ sularda tabanda yürüyerek rahatça geçersin (hafifçe yavaşlarsın, yüzme gerekmez). Uzun yeraltı göllerinde (derin sulu geçiş) kıyıdaki şişme bota E ile bin, A/D ile kürek çek ve karşı kıyıda E ile bottan in. Bot olmadan derin suya girersen yüzeye yakın güvenle yüzer, kıyıya geri yüzebilirsin. Üçgen Gri Çadır (Mumlu Kamp) güvenli dinlenme noktasıdır."],
	]


# ---------------------------------------------------------------- public API

func set_map_renderer(node: Node) -> void:
	_map_renderer = node


func is_any_modal_open() -> bool:
	return (_start_overlay != null and _start_overlay.visible) or (_manual_overlay != null and _manual_overlay.visible) or (_map_overlay != null and _map_overlay.visible) or (_victory_overlay != null and _victory_overlay.visible)


func is_map_open() -> bool:
	return _map_overlay != null and _map_overlay.visible


func is_manual_open() -> bool:
	return _manual_overlay != null and _manual_overlay.visible


func hide_start() -> void:
	if _start_overlay != null:
		_start_overlay.visible = false
	_guide_started = true
	if _guide_panel != null and not _guide_dismissed:
		_guide_panel.visible = true
		call_deferred("_fit_height", _guide_panel, 62.0)


func hide_victory() -> void:
	if _victory_overlay != null:
		_victory_overlay.visible = false


func close_modals() -> void:
	if _manual_overlay != null:
		_manual_overlay.visible = false
	if _map_overlay != null:
		_map_overlay.visible = false


func toggle_manual(force_open: Variant = null) -> void:
	if _manual_overlay == null:
		return
	var will_open: bool = bool(force_open) if force_open != null else not _manual_overlay.visible
	close_modals()
	_manual_overlay.visible = will_open


func toggle_map(force_open: Variant = null) -> void:
	if _map_overlay == null:
		return
	var will_open: bool = bool(force_open) if force_open != null else not _map_overlay.visible
	close_modals()
	_map_overlay.visible = will_open
	if will_open:
		refresh_map(_last_world, _last_player, _last_time)


func refresh_map(world: Dictionary, player: Dictionary, time_sec: float) -> void:
	_last_world = world
	_last_player = player
	_last_time = time_sec
	if _map_view != null:
		_map_view.queue_redraw()


func _draw_map(view: Control) -> void:
	if _map_renderer != null and _map_renderer.has_method("draw_full_map") and not _last_world.is_empty():
		_map_renderer.call("draw_full_map", view, Rect2(Vector2.ZERO, view.size), _last_world, _last_player, _last_time)
		return
	# Fallback until the renderer lands: dark field, border, player dot.
	view.draw_rect(Rect2(Vector2.ZERO, view.size), Color("#06090f"))
	if not _last_world.is_empty() and not _last_player.is_empty():
		var cols: float = float(_last_world.get("cols", CaveConstants.MAP_COLS))
		var rows: float = float(_last_world.get("rows", CaveConstants.MAP_ROWS))
		var ts: float = float(_last_world.get("tile_size", CaveConstants.TILE_SIZE))
		var px: float = float(_last_player.get("x", 0.0)) / maxf(cols * ts, 1.0) * view.size.x
		var py: float = float(_last_player.get("y", 0.0)) / maxf(rows * ts, 1.0) * view.size.y
		view.draw_circle(Vector2(px, py), 4.0, Color("#ffe252"))


func update_assist_button(assist: bool) -> void:
	if _btn_assist != null:
		_btn_assist.text = "Rehberli" if assist else "Uzman"
		_btn_assist.tooltip_text = "SRT Yardım Modu: Rehberli ([E] tüm adımları ilerletir)" if assist else "SRT Yardım Modu: Uzman (sırayla 1-5 tuşları)"
		_apply_icon(_btn_assist, "shield_filled" if assist else "shield_outline", COL_CYAN if assist else COL_MUTED)
		_btn_assist.add_theme_color_override("font_color", COL_CYAN if assist else COL_TEXT)


func update_mute_button(muted: bool) -> void:
	if _btn_mute != null:
		_btn_mute.text = "[N] Ses: Kapalı" if muted else "[N] Ses: Açık"
		_apply_icon(_btn_mute, "volume_off" if muted else "volume_on", COL_RED if muted else COL_CYAN)


func _dismiss_guide() -> void:
	_guide_dismissed = true
	if _guide_panel != null:
		_guide_panel.visible = false


func push_toast(text: String, level: String = "info") -> void:
	if _toast_feed == null or text == "":
		return
	var lvl: String = level if level in ["warn", "danger", "success"] else "info"
	var font_col: Color = COL_TEXT
	if lvl == "warn":
		font_col = Color("#ffdfbe")
	elif lvl == "danger":
		font_col = Color("#ffc7c7")
	elif lvl == "success":
		font_col = Color("#d6ffe0")
	var toast := _panel(Color(0.055, 0.078, 0.125, 0.92), COL_RING, 1, 10, true)
	var tm: MarginContainer = _margin(toast, 10, 10, 6, 6)
	tm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toast_sb: StyleBoxFlat = toast.get_theme_stylebox("panel") as StyleBoxFlat
	toast_sb.border_width_left = 3
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl: Label = _label(text, 12, font_col)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tm.add_child(tl)
	_toast_feed.add_child(toast)
	while _toast_feed.get_child_count() > 4:
		var oldest: Node = _toast_feed.get_child(0)
		_toast_feed.remove_child(oldest)
		oldest.queue_free()
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.create_timer(4.2).timeout.connect(func() -> void:
			if is_instance_valid(toast) and toast.get_parent() == _toast_feed:
				_toast_feed.remove_child(toast)
				toast.queue_free())


# ---------------------------------------------------------------- HUD sync

func _safety_label(player: Dictionary) -> String:
	var state: String = str(player.get("state", ""))
	if state == CaveConstants.STATE_BOAT:
		return "Şişme Bot"
	if state == CaveConstants.STATE_TRAVERSE:
		return "Uzun+Kısa Göbek Bağı"
	if str(player.get("cowstail_anchor_id", "")) != "":
		return "Kısa Göbek Bağı Takılı!"
	if state == CaveConstants.STATE_MANEUVER:
		return "Kısa Göbek Bağı Takılı!"
	if state == CaveConstants.STATE_RAPPEL_STOP:
		return "İpte (Desandör)"
	if state.begins_with("ASCEND"):
		return "İpte (Cumar)"
	if state == CaveConstants.STATE_FALLING:
		return "Serbest Düşüş!"
	return "Serbest"


func _rope_integrity(world: Dictionary, player: Dictionary) -> float:
	var ropes: Array = world.get("ropes", [])
	var rid: String = str(player.get("rope_id", ""))
	if rid != "":
		for r in ropes:
			var rope: Dictionary = r
			if str(rope.get("id", "")) == rid:
				return float(rope.get("integrity", 100.0))
	var worst: float = 100.0
	for r in ropes:
		var rope2: Dictionary = r
		if bool(rope2.get("rigged", false)) and rope2.has("integrity"):
			worst = minf(worst, float(rope2["integrity"]))
	return worst


func _scanned_count(world: Dictionary) -> int:
	var done: int = 0
	for s in world.get("surveys", []):
		if bool((s as Dictionary).get("scanned", false)):
			done += 1
	return done


func sync_hud(world: Dictionary, player: Dictionary) -> void:
	if world.is_empty() or player.is_empty():
		return
	_last_world = world
	_last_player = player
	var pos: Vector2 = SRTPhysics.get_player_world_pos(world, player)
	var zone: Dictionary = CaveData.get_zone_at(world, pos.x, pos.y)
	_hud_zone.text = str(zone.get("name", "Bilinmeyen Bölge")) if not zone.is_empty() else "Bilinmeyen Bölge"
	var spawn_v: Variant = world.get("spawn", Vector2.ZERO)
	var spawn_y: float = 0.0
	if spawn_v is Vector2:
		spawn_y = (spawn_v as Vector2).y
	elif spawn_v is Dictionary:
		spawn_y = float((spawn_v as Dictionary).get("y", 0.0))
	var ts: float = float(world.get("tile_size", CaveConstants.TILE_SIZE))
	var depth_m: float = maxf(0.0, ((float(player.get("y", 0.0)) - spawn_y) / ts) * float(CaveConstants.METERS_PER_TILE))
	_hud_depth.text = "-%dm" % int(round(depth_m))
	var state: String = str(player.get("state", ""))
	_hud_mode.text = str(CaveConstants.STATE_LABELS.get(state, state if state != "" else "Yürüyüş"))
	_hud_safety.text = _safety_label(player)
	var safety_col: Color = COL_GREEN
	if state == CaveConstants.STATE_FALLING:
		safety_col = COL_RED
	elif state.begins_with("ASCEND"):
		safety_col = COL_AMBER
	elif state == CaveConstants.STATE_RAPPEL_STOP:
		safety_col = COL_CYAN
	elif state == CaveConstants.STATE_BOAT or state == CaveConstants.STATE_TRAVERSE:
		safety_col = COL_CYAN
	_hud_safety.add_theme_color_override("font_color", safety_col)
	_set_bar(_bar_stamina, float(player.get("stamina", 100.0)), 35.0, 15.0, COL_GREEN, COL_AMBER, COL_RED)
	_set_bar(_bar_battery, float(player.get("battery", 100.0)), 30.0, 12.0, COL_AMBER, COL_ORANGE, COL_RED)
	_set_bar(_bar_rope, _rope_integrity(world, player), 60.0, 30.0, COL_CYAN, COL_AMBER, COL_RED)
	if _meter_pct.has("ENERJİ"):
		(_meter_pct["ENERJİ"] as Label).text = "%d%%" % int(round(float(player.get("stamina", 100.0))))
	if _meter_pct.has("LAMBA"):
		(_meter_pct["LAMBA"] as Label).text = "%d%%" % int(round(float(player.get("battery", 100.0))))
	if _meter_pct.has("İP SAĞLIĞI"):
		(_meter_pct["İP SAĞLIĞI"] as Label).text = "%d%%" % int(round(_rope_integrity(world, player)))
	var total: int = (world.get("surveys", []) as Array).size()
	_hud_survey.text = "%d / %d" % [_scanned_count(world), total if total > 0 else 6]
	_sync_guide(world, player)


func _sync_guide(world: Dictionary, player: Dictionary) -> void:
	if _guide_panel == null:
		return
	var stats: Dictionary = player.get("stats", {})
	if float(stats.get("elapsed_sec", 0.0)) < 0.2:
		_guide_latched = [false, false, false, false, false]
		_guide_dismissed = false
	var state: String = str(player.get("state", ""))
	var flags: Array[bool] = [
		state == CaveConstants.STATE_CRAWL or float(player.get("x", 0.0)) > 490.0,
		_scanned_count(world) >= 1,
		state == CaveConstants.STATE_RAPPEL_STOP,
		int(stats.get("maneuvers_completed", 0)) >= 1,
		state.begins_with("ASCEND"),
	]
	for i in range(flags.size()):
		if flags[i]:
			_guide_latched[i] = true
	var all_done: bool = true
	for i in range(_guide_latched.size()):
		if not _guide_latched[i]:
			all_done = false
		elif i < _guide_step_labels.size():
			_guide_step_labels[i].text = "[v]  " + GUIDE_TEXTS[i]
			_guide_step_labels[i].add_theme_color_override("font_color", COL_GREEN)
		if not _guide_latched[i] and i < _guide_step_labels.size():
			_guide_step_labels[i].text = "[ ]  " + GUIDE_TEXTS[i]
			_guide_step_labels[i].add_theme_color_override("font_color", COL_TEXT)
	if _guide_complete.visible != all_done:
		_guide_complete.visible = all_done
		call_deferred("_fit_height", _guide_panel, 62.0)
	if not _guide_started or _guide_dismissed or (_start_overlay != null and _start_overlay.visible):
		_guide_panel.visible = false
		return
	_guide_panel.visible = true


# ---------------------------------------------------------------- SRT prompt sync

func _make_prompt_signature(player: Dictionary) -> String:
	var state: String = str(player.get("state", ""))
	var m: Variant = player.get("active_maneuver", null)
	if state == CaveConstants.STATE_MANEUVER and m is Dictionary:
		var md: Dictionary = m
		var sig: String = "M|%s|%d|%s|%s" % [str(md.get("title", "")), int(md.get("current_step", 0)), "A" if bool(player.get("assist_mode", true)) else "U", "R" if bool(md.get("randomized", false)) else "N"]
		for st in md.get("steps", []):
			var sd: Dictionary = st
			sig += "|%s:%s:%d:%s" % [str(sd.get("key", "")), str(sd.get("order", "")), 1 if bool(sd.get("done", false)) else 0, str(sd.get("label", ""))]
		return sig
	var ni: Variant = player.get("nearby_interactable", null)
	if ni is Dictionary:
		var nd: Dictionary = ni
		return "N|%s|%s" % [str(nd.get("kind", "")), str(nd.get("hint", nd.get("label", "")))]
	return ""


func sync_prompt(player: Dictionary) -> void:
	if _prompt_panel == null or player.is_empty():
		return
	var sig: String = _make_prompt_signature(player)
	if sig == _prompt_signature:
		return
	_prompt_signature = sig
	var state: String = str(player.get("state", ""))
	var m: Variant = player.get("active_maneuver", null)
	if state == CaveConstants.STATE_MANEUVER and m is Dictionary:
		var md: Dictionary = m
		var is_randomized: bool = bool(md.get("randomized", false))
		for c in _prompt_steps.get_children():
			_prompt_steps.remove_child(c)
			c.queue_free()
		var steps: Array = md.get("steps", [])
		var cur: int = int(md.get("current_step", 0))
		if is_randomized:
			_prompt_title.text = str(md.get("title", "Ara İstasyon Geçişi")) + "  (%d/%d)" % [cur, steps.size()]
		else:
			_prompt_title.text = str(md.get("title", "SRT İstasyon Geçişi"))
		for i in range(steps.size()):
			var sd: Dictionary = steps[i]
			var done: bool = bool(sd.get("done", false))
			var active: bool = not done and i == cur
			var mark: String = ""
			if done:
				mark = "[v]" if is_randomized else "v"
			else:
				mark = "[%s]" % str(sd.get("key", i + 1))
			var row_fill: Color = Color(1, 1, 1, 0.04)
			var row_border: Color = COL_BORDER
			var row_col: Color = COL_MUTED
			if done:
				row_border = COL_GREEN
				row_col = COL_GREEN
			elif active and not is_randomized:
				row_fill = Color(0.961, 0.725, 0.259, 0.16)
				row_border = COL_AMBER
				row_col = Color.WHITE
			var row := PanelContainer.new()
			var rs := _flat(row_fill, row_border, 5, 1)
			rs.content_margin_left = 6.0
			rs.content_margin_right = 6.0
			rs.content_margin_top = 3.0
			rs.content_margin_bottom = 3.0
			row.add_theme_stylebox_override("panel", rs)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var rl: Label = _label(mark + "  " + str(sd.get("label", "")), 12, row_col)
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(rl)
			_prompt_steps.add_child(row)
		if is_randomized:
			if bool(player.get("assist_mode", true)):
				_prompt_hint.text = "Doğru SRT sırasını [1–%d] ile seç (Yanlış sıra başa döner!)  |  [E] Yardım  |  [Esc] İptal" % steps.size()
			else:
				_prompt_hint.text = "Doğru SRT sırasını [1–%d] ile seç — yanlış seçim baştan başlatır!  |  [Esc] İptal" % steps.size()
		else:
			var step_key: int = cur + 1
			_prompt_hint.text = ("Rehberli Mod: [E] veya [%d] tuşuna bas | [Esc]/[R] İptal" % step_key) if bool(player.get("assist_mode", true)) else ("Uzman Mod: Sıradaki [%d] tuşuna bas | [Esc]/[R] İptal" % step_key)
		_prompt_panel.visible = true
		call_deferred("_fit_height", _prompt_panel, 62.0)
		return
	var ni: Variant = player.get("nearby_interactable", null)
	if ni is Dictionary:
		var nd: Dictionary = ni
		_prompt_title.text = str(nd.get("hint", nd.get("label", "")))
		for c2 in _prompt_steps.get_children():
			_prompt_steps.remove_child(c2)
			c2.queue_free()
		_prompt_hint.text = ""
		_prompt_panel.visible = true
		call_deferred("_fit_height", _prompt_panel, 62.0)
		return
	_prompt_panel.visible = false


# ---------------------------------------------------------------- victory

func _format_time(sec: float) -> String:
	var s: int = maxi(0, int(floor(sec)))
	return "%d:%02d" % [int(float(s) / 60.0), s % 60]


func show_victory(world: Dictionary, player: Dictionary) -> void:
	if player.is_empty():
		return
	_last_world = world
	_last_player = player
	var stats: Dictionary = player.get("stats", {})
	var total: int = (world.get("surveys", []) as Array).size()
	_victory_summary.text = "DERİN KUYU tamamen haritalandı! 6 ölçüm noktası kaydedildi; Y-Belay, rebelay, deviation ve düğüm geçişleri tamamlandı. Keşif ekibi seni bekliyor, mağaracı."
	for c in _victory_stats.get_children():
		_victory_stats.remove_child(c)
		c.queue_free()
	var entries: Array = [
		["Ölçüm Noktası", "%d / %d" % [_scanned_count(world), total if total > 0 else 6]],
		["Keşif Süresi", _format_time(float(stats.get("elapsed_sec", 0.0)))],
		["En Derin Nokta", "-%dm" % int(round(float(stats.get("max_depth_m", 0.0))))],
		["Tamamlanan SRT Geçişi", str(int(stats.get("maneuvers_completed", 0)))],
		["Kurulan Y-Belay", str(int(stats.get("ropes_rigged", 0)))],
		["Yakalanan Düşüş", str(int(stats.get("falls_caught", 0)))],
	]
	for e in entries:
		var cell := _panel(COL_WELL, COL_RING, 1, 10)
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 2)
		var cell_m: MarginContainer = _margin(cell, 8, 8, 8, 8)
		cell_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell_m.add_child(inner)
		inner.add_child(_label(str(e[0]), 12, COL_TEXT))
		inner.add_child(_label(str(e[1]), 16, COL_AMBER))
		_victory_stats.add_child(cell)
	_victory_overlay.visible = true
