extends CanvasLayer

signal start_requested
signal restart_requested
signal bomb_requested
signal pause_toggled
signal formation_requested
signal upgrade_chosen(upgrade_id: String)

const UPGRADE_POOL := [
	{"id": "elem_wind", "elem": "wind", "tag": "元素 · 风", "short_title": "疾风刃", "accent": Color(0.24, 0.96, 0.72), "desc": "高速穿透风刃 + 射速 +15%，与火/雷搭配引爆龙卷或磁暴"},
	{"id": "elem_fire", "elem": "fire", "tag": "元素 · 火", "short_title": "烈焰爆弹", "accent": Color(1.0, 0.45, 0.16), "desc": "范围溅射灼烧火球，与风/雷搭配引爆龙卷或超载核爆"},
	{"id": "elem_lightning", "elem": "lightning", "tag": "元素 · 雷", "short_title": "雷霆电弧", "accent": Color(0.45, 0.85, 1.0), "desc": "无视护盾连锁闪电，与风/火搭配引爆磁暴风眼或超载核爆"},
	{"id": "fire_rate", "tag": "战术 · 火力", "short_title": "超频射速", "accent": Color(0.35, 0.84, 1.0), "desc": "主炮与僚机射速永久提升 25%"},
	{"id": "dash_cd", "tag": "战术 · 机动", "short_title": "相位扩容", "accent": Color(0.38, 0.90, 0.98), "desc": "冲刺弹反冷却 -35%，吞弹力场范围 +14px"},
	{"id": "parry_overdrive", "tag": "动作 · 反噬", "short_title": "反噬超载", "accent": Color(1.0, 0.86, 0.28), "desc": "冲刺吞弹反击弹 ×2，轰飞陨石命中附加烈焰爆破"},
	{"id": "magnet", "tag": "战术 · 辅助", "short_title": "引力扩张", "accent": Color(0.65, 0.62, 1.0), "desc": "道具磁吸与擦弹范围 +55%，擦弹充能与得分提高"},
	{"id": "shield_cap", "tag": "战术 · 防御", "short_title": "护盾矩阵", "accent": Color(0.28, 0.94, 0.64), "desc": "护盾上限 +1 并立即补充 1 层（碎盾爆发清弹冲击波）"},
	{"id": "wingman", "tag": "编队 · 超频", "short_title": "僚机超频", "accent": Color(0.35, 0.96, 0.86), "desc": "副机攻速 +45%、尖刀切弹加速、浮游炮双连发"},
	{"id": "crit_rate", "tag": "核心 · 暴击", "short_title": "精准锁定", "accent": Color(1.0, 0.82, 0.28), "desc": "主炮与副机暴击率 +10%（上限 50%）"},
	{"id": "crit_dmg", "tag": "核心 · 暴伤", "short_title": "致命增幅", "accent": Color(1.0, 0.66, 0.22), "desc": "暴击伤害倍率 +35%（上限 300%）"},
]

@onready var warning_lbl: Label = $WarningLabel
@onready var upgrade_panel: Control = $UpgradeOverlay
@onready var upgrade_backdrop: ColorRect = $UpgradeOverlay/Backdrop
@onready var upgrade_header: VBoxContainer = $UpgradeOverlay/HeaderBox
@onready var upgrade_title_lbl: Label = $UpgradeOverlay/HeaderBox/UpgradeTitle
@onready var legacy_risk_btn: Button = $UpgradeOverlay/RiskContractButton
@onready var upgrade_cards: Array = [
	$UpgradeOverlay/CardRow/Card1,
	$UpgradeOverlay/CardRow/Card2,
	$UpgradeOverlay/CardRow/Card3,
]

# Custom AAA Sci-Fi HUD & Overlay Widgets
var _telemetry: HudTelemetryWidget
var _armor: HudArmorWidget
var _boss_bar: HudBossBar
var _dock_root: Control
var _bomb_btn: SciFiButton
var _form_btn: SciFiButton
var _chrono_btn: SciFiButton
var _autofire_btn: SciFiButton
var _mute_btn: SciFiButton
var _pause_btn: SciFiButton

var _title_root: Control
var _title_bg: SciFiBackdropLayer
var _pause_root: Control
var _pause_bg: SciFiBackdropLayer
var _over_root: Control
var _over_bg: SciFiBackdropLayer
var _risk_btn: SciFiButton

var _current_choices: Array[Dictionary] = []
var _focused_card: int = -1
var _selecting: bool = false
var _last_stand_text: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hide_legacy_nodes()
	_build_aaa_hud()

	GameState.score_changed.connect(_on_score_changed)
	GameState.hp_changed.connect(_on_hp_changed)
	GameState.shield_changed.connect(_on_shield_changed)
	GameState.weapon_changed.connect(_on_weapon_changed)
	GameState.bomb_charge_changed.connect(_on_bomb_changed)
	GameState.combo_changed.connect(_on_combo_changed)
	GameState.level_changed.connect(_on_level_changed)
	GameState.boss_warning_triggered.connect(_on_boss_warning)
	GameState.boss_hp_changed.connect(_on_boss_hp)
	GameState.game_mode_changed.connect(_on_mode_changed)
	GameState.overdrive_changed.connect(_on_overdrive_changed)
	GameState.element_changed.connect(_on_elements_updated)
	GameState.sub_element_changed.connect(_on_elements_updated)
	GameState.formation_changed.connect(_on_formation_changed)
	GameState.crit_changed.connect(_on_crit_changed)
	GameState.weather_changed.connect(_on_weather_changed)
	GameState.chrono_changed.connect(_on_chrono_changed)
	GameState.risk_contract_changed.connect(_on_risk_contract_changed)
	GameState.last_stand_changed.connect(_on_last_stand_changed)

	for card in upgrade_cards:
		card.card_hovered.connect(_on_card_hovered)
		card.card_clicked.connect(_pick_card)

	_on_score_changed(GameState.score, GameState.best)
	_on_elements_updated("", 0)
	_on_formation_changed(GameState.wingman_formation)
	_on_crit_changed(GameState.crit_chance, GameState.crit_damage)
	_on_weather_changed(GameState.current_weather)
	_on_chrono_changed(GameState.chrono_energy, GameState.CHRONO_MAX, false)
	_on_bomb_changed(GameState.bomb_charge, GameState.BOMB_REQUIRED_KILLS)
	_on_risk_contract_changed(GameState.risk_contract_active)
	update_mute_button()
	update_autofire_button()
	_on_mode_changed(GameState.mode)


func _hide_legacy_nodes() -> void:
	for p in ["TopBar", "BossBox", "BottomDock", "BottomBar", "MenuOverlay", "PauseOverlay", "GameOverOverlay"]:
		var n := get_node_or_null(p)
		if n:
			n.visible = false
	if legacy_risk_btn:
		legacy_risk_btn.visible = false
	# Ensure UpgradeOverlay stays above our custom layers
	if upgrade_panel:
		move_child(upgrade_panel, get_child_count() - 1)
	if warning_lbl:
		move_child(warning_lbl, get_child_count() - 1)


func _build_aaa_hud() -> void:
	# 1. Top Telemetry Layer (Score + Stage + Combo + Overdrive)
	_telemetry = HudTelemetryWidget.new()
	_telemetry.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_telemetry.offset_bottom = 110.0
	add_child(_telemetry)

	# 2. Top-Right Armor, Aegis Shields, Weapon & Dual-Element Cores
	_armor = HudArmorWidget.new()
	_armor.anchor_left = 1.0
	_armor.anchor_right = 1.0
	_armor.offset_left = -222.0
	_armor.offset_top = 8.0
	_armor.offset_right = -10.0
	_armor.offset_bottom = 78.0
	add_child(_armor)

	# 3. Cinematic Boss Dreadnought Health Bar (with damage ghost trail)
	_boss_bar = HudBossBar.new()
	_boss_bar.anchor_left = 0.5
	_boss_bar.anchor_right = 0.5
	_boss_bar.offset_left = -246.0
	_boss_bar.offset_top = 84.0
	_boss_bar.offset_right = 246.0
	_boss_bar.offset_bottom = 120.0
	add_child(_boss_bar)

	# 4. Bottom Floating Tactical Dock (Zero Emoji, all custom vector SciFiButtons)
	_dock_root = Control.new()
	_dock_root.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dock_root.offset_top = -52.0
	_dock_root.offset_bottom = -8.0
	_dock_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dock_root)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 12.0
	hbox.offset_right = -12.0
	hbox.add_theme_constant_override("separation", 8)
	_dock_root.add_child(hbox)

	_bomb_btn = SciFiButton.new()
	_bomb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bomb_btn.custom_minimum_size = Vector2(138.0, 38.0)
	_bomb_btn.icon_id = "bomb"
	_bomb_btn.hotkey_text = "B"
	_bomb_btn.font_size = 12
	_bomb_btn.accent = Color(1.0, 0.84, 0.28)
	_bomb_btn.pressed.connect(func(): bomb_requested.emit())
	hbox.add_child(_bomb_btn)

	_form_btn = SciFiButton.new()
	_form_btn.custom_minimum_size = Vector2(124.0, 38.0)
	_form_btn.icon_id = "blade"
	_form_btn.hotkey_text = "Q"
	_form_btn.font_size = 12
	_form_btn.accent = Color(0.38, 0.94, 1.0)
	_form_btn.pressed.connect(func(): formation_requested.emit())
	hbox.add_child(_form_btn)

	_chrono_btn = SciFiButton.new()
	_chrono_btn.custom_minimum_size = Vector2(146.0, 38.0)
	_chrono_btn.icon_id = "dash_cd"
	_chrono_btn.hotkey_text = "SHIFT"
	_chrono_btn.font_size = 11
	_chrono_btn.accent = Color(0.42, 0.82, 1.0)
	_chrono_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_chrono_btn)

	_autofire_btn = SciFiButton.new()
	_autofire_btn.custom_minimum_size = Vector2(72.0, 38.0)
	_autofire_btn.icon_id = "autofire"
	_autofire_btn.font_size = 11
	_autofire_btn.accent = Color(0.35, 0.95, 0.88)
	_autofire_btn.pressed.connect(func():
		GameState.auto_fire = not GameState.auto_fire
		update_autofire_button()
		AudioManager.play("ui_click", -6.0)
	)
	hbox.add_child(_autofire_btn)

	_mute_btn = SciFiButton.new()
	_mute_btn.custom_minimum_size = Vector2(40.0, 38.0)
	_mute_btn.icon_id = "sound_on"
	_mute_btn.accent = Color(0.55, 0.85, 1.0)
	_mute_btn.pressed.connect(func():
		GameState.muted = not GameState.muted
		update_mute_button()
		AudioManager.play("ui_click", -6.0)
	)
	hbox.add_child(_mute_btn)

	_pause_btn = SciFiButton.new()
	_pause_btn.custom_minimum_size = Vector2(40.0, 38.0)
	_pause_btn.icon_id = "pause"
	_pause_btn.accent = Color(0.55, 0.85, 1.0)
	_pause_btn.pressed.connect(func(): pause_toggled.emit())
	hbox.add_child(_pause_btn)

	# 5. Open Full-Screen AAA Hero Title Screen
	_title_root = Control.new()
	add_child(_title_root)
	_title_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_title_bg = SciFiBackdropLayer.new()
	_title_bg.visual_mode = "title"
	_title_root.add_child(_title_bg)
	_title_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_bg.configure_mode("title")

	var launch_btn := SciFiButton.new()
	launch_btn.anchor_left = 0.5
	launch_btn.anchor_right = 0.5
	launch_btn.anchor_top = 1.0
	launch_btn.anchor_bottom = 1.0
	launch_btn.offset_left = -152.0
	launch_btn.offset_right = 152.0
	launch_btn.offset_top = -188.0
	launch_btn.offset_bottom = -128.0
	launch_btn.label_text = "开 始 出 击"
	launch_btn.sub_text = "LAUNCH SORTIE // ENTER"
	launch_btn.primary = true
	launch_btn.font_size = 21
	launch_btn.accent = Color(0.35, 0.94, 1.0)
	launch_btn.pressed.connect(func(): start_requested.emit())
	_title_root.add_child(launch_btn)

	# 6. Cinematic Pause Overlay
	_pause_root = Control.new()
	_pause_root.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_root.visible = false
	add_child(_pause_root)
	_pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_pause_bg = SciFiBackdropLayer.new()
	_pause_bg.visual_mode = "pause"
	_pause_root.add_child(_pause_bg)
	_pause_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_bg.configure_mode("pause")

	var p_vb := VBoxContainer.new()
	p_vb.process_mode = Node.PROCESS_MODE_ALWAYS
	p_vb.anchor_left = 0.5
	p_vb.anchor_right = 0.5
	p_vb.anchor_top = 0.5
	p_vb.anchor_bottom = 0.5
	p_vb.offset_left = -148.0
	p_vb.offset_right = 148.0
	p_vb.offset_top = -54.0
	p_vb.offset_bottom = 132.0
	p_vb.add_theme_constant_override("separation", 12)
	_pause_root.add_child(p_vb)

	var resume_b := SciFiButton.new()
	resume_b.custom_minimum_size = Vector2(296.0, 48.0)
	resume_b.label_text = "继 续 战 斗"
	resume_b.hotkey_text = "P / ESC"
	resume_b.primary = true
	resume_b.font_size = 16
	resume_b.accent = Color(0.35, 0.94, 1.0)
	resume_b.pressed.connect(func(): pause_toggled.emit())
	p_vb.add_child(resume_b)

	var restart_b := SciFiButton.new()
	restart_b.custom_minimum_size = Vector2(296.0, 44.0)
	restart_b.label_text = "重新出击"
	restart_b.hotkey_text = "R"
	restart_b.font_size = 14
	restart_b.accent = Color(1.0, 0.78, 0.30)
	restart_b.pressed.connect(func(): restart_requested.emit())
	p_vb.add_child(restart_b)

	var p_menu_b := SciFiButton.new()
	p_menu_b.custom_minimum_size = Vector2(296.0, 42.0)
	p_menu_b.label_text = "返回主标题"
	p_menu_b.font_size = 13
	p_menu_b.accent = Color(0.58, 0.72, 0.92)
	p_menu_b.pressed.connect(func():
		AudioManager.play("ui_click", -5.0)
		GameState.set_mode("menu")
	)
	p_vb.add_child(p_menu_b)

	# 7. After-Action Report Game Over Overlay
	_over_root = Control.new()
	_over_root.process_mode = Node.PROCESS_MODE_ALWAYS
	_over_root.visible = false
	add_child(_over_root)
	_over_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_over_bg = SciFiBackdropLayer.new()
	_over_bg.visual_mode = "over"
	_over_root.add_child(_over_bg)
	_over_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over_bg.configure_mode("over")

	var o_row := HBoxContainer.new()
	o_row.process_mode = Node.PROCESS_MODE_ALWAYS
	o_row.anchor_left = 0.5
	o_row.anchor_right = 0.5
	o_row.anchor_top = 0.5
	o_row.anchor_bottom = 0.5
	o_row.offset_left = -202.0
	o_row.offset_right = 202.0
	o_row.offset_top = 126.0
	o_row.offset_bottom = 178.0
	o_row.add_theme_constant_override("separation", 12)
	_over_root.add_child(o_row)

	var retry_b := SciFiButton.new()
	retry_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	retry_b.custom_minimum_size = Vector2(0.0, 48.0)
	retry_b.label_text = "再 次 出 击"
	retry_b.hotkey_text = "ENTER"
	retry_b.primary = true
	retry_b.font_size = 16
	retry_b.accent = Color(0.35, 0.94, 1.0)
	retry_b.pressed.connect(func(): restart_requested.emit())
	o_row.add_child(retry_b)

	var o_menu_b := SciFiButton.new()
	o_menu_b.custom_minimum_size = Vector2(126.0, 48.0)
	o_menu_b.label_text = "返回标题"
	o_menu_b.font_size = 14
	o_menu_b.accent = Color(0.62, 0.74, 0.94)
	o_menu_b.pressed.connect(func():
		AudioManager.play("ui_click", -5.0)
		GameState.set_mode("menu")
	)
	o_row.add_child(o_menu_b)

	# 8. Custom SciFiButton for Risk Contract inside UpgradeOverlay
	_risk_btn = SciFiButton.new()
	_risk_btn.anchor_left = 0.5
	_risk_btn.anchor_right = 0.5
	_risk_btn.anchor_top = 1.0
	_risk_btn.anchor_bottom = 1.0
	_risk_btn.offset_left = -224.0
	_risk_btn.offset_right = 224.0
	_risk_btn.offset_top = -134.0
	_risk_btn.offset_bottom = -92.0
	_risk_btn.icon_id = "crit_dmg"
	_risk_btn.font_size = 12
	_risk_btn.accent = Color(0.65, 0.80, 1.0)
	_risk_btn.pressed.connect(func():
		GameState.set_risk_contract(not GameState.risk_contract_active)
		AudioManager.play("card_hover", -5.0, 1.25 if GameState.risk_contract_active else 0.85)
	)
	upgrade_panel.add_child(_risk_btn)

	# Keep UpgradeOverlay and WarningLabel on top
	move_child(upgrade_panel, get_child_count() - 1)
	move_child(warning_lbl, get_child_count() - 1)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.mode == "paused":
		if event.is_action_pressed("pause"):
			pause_toggled.emit()
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventKey and event.pressed and not event.echo:
			var kc := (event as InputEventKey).keycode
			if kc == KEY_R:
				restart_requested.emit()
				get_viewport().set_input_as_handled()
				return
			elif kc == KEY_ESCAPE or kc == KEY_P:
				pause_toggled.emit()
				get_viewport().set_input_as_handled()
				return
	if GameState.mode == "upgrade" and not _selecting and event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_1:
			_pick_card(0)
		elif kc == KEY_2:
			_pick_card(1)
		elif kc == KEY_3:
			_pick_card(2)
		elif kc == KEY_LEFT or kc == KEY_A:
			var next_idx := 2 if _focused_card <= 0 else _focused_card - 1
			_set_card_focus(next_idx)
		elif kc == KEY_RIGHT or kc == KEY_D:
			var next_idx := 0 if _focused_card < 0 or _focused_card >= 2 else _focused_card + 1
			_set_card_focus(next_idx)
		elif (kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE) and _focused_card >= 0:
			_pick_card(_focused_card)


func _on_card_hovered(idx: int) -> void:
	if GameState.mode != "upgrade" or _selecting:
		return
	if _focused_card != idx:
		_set_card_focus(idx)


func _set_card_focus(idx: int) -> void:
	_focused_card = idx
	AudioManager.play("card_hover", -7.0, 1.05)
	for i in upgrade_cards.size():
		upgrade_cards[i].set_focused_visual(i == idx, idx >= 0 and i != idx)


func show_upgrade_draft(elem_only: bool = false) -> void:
	var elem_pool: Array[Dictionary] = []
	var util_pool: Array[Dictionary] = []
	for item in UPGRADE_POOL:
		if item.has("elem"):
			elem_pool.append(item)
		else:
			if item["id"] == "crit_rate" and GameState.crit_chance >= GameState.MAX_CRIT_CHANCE - 0.001:
				continue
			if item["id"] == "crit_dmg" and GameState.crit_damage >= GameState.MAX_CRIT_DAMAGE - 0.001:
				continue
			util_pool.append(item)

	var picked: Array[Dictionary] = []
	if elem_only:
		picked = elem_pool.duplicate()
		upgrade_title_lbl.text = "元素核心觉醒 · 选择首枚主炮属性"
		_risk_btn.visible = false
	else:
		elem_pool.shuffle()
		util_pool.shuffle()
		upgrade_title_lbl.text = "首领击破 · 选择战术模块"
		_risk_btn.visible = true
		if GameState.sub_element == "none":
			picked.append(elem_pool[0])
			picked.append(elem_pool[1])
			picked.append(util_pool[0])
			picked.shuffle()
		else:
			picked.append(elem_pool[0])
			var rest: Array[Dictionary] = []
			for i in range(1, elem_pool.size()):
				rest.append(elem_pool[i])
			for u in util_pool:
				rest.append(u)
			rest.shuffle()
			picked.append(rest[0])
			picked.append(rest[1])
			picked.shuffle()

	_current_choices = picked
	_selecting = false
	_focused_card = -1

	for i in 3:
		var item: Dictionary = picked[i]
		var stat_text := ""
		if item.has("elem"):
			var elem: String = item["elem"]
			var cur_lvl := int(GameState.element_levels.get(elem, 0))
			if GameState.bullet_element == "none":
				stat_text = "主炮激活 LV.1"
			elif GameState.bullet_element == elem:
				stat_text = "主炮 LV.%d → LV.%d" % [cur_lvl, cur_lvl + 1]
			elif GameState.sub_element == "none":
				stat_text = "副机激活 LV.1 · 解锁反应"
			elif GameState.sub_element == elem:
				stat_text = "副机 LV.%d → LV.%d" % [cur_lvl, cur_lvl + 1]
			else:
				stat_text = "副机切换 · LV.%d" % (cur_lvl + 1)
		elif item["id"] == "crit_rate":
			var cur_pct := int(round(GameState.crit_chance * 100.0))
			var next_pct := int(round(minf(GameState.MAX_CRIT_CHANCE, GameState.crit_chance + 0.10) * 100.0))
			stat_text = "%d%% → %d%%" % [cur_pct, next_pct]
		elif item["id"] == "crit_dmg":
			var cur_dmg := int(round(GameState.crit_damage * 100.0))
			var next_dmg := int(round(minf(GameState.MAX_CRIT_DAMAGE, GameState.crit_damage + 0.35) * 100.0))
			stat_text = "%d%% → %d%%" % [cur_dmg, next_dmg]
		elif item["id"] == "parry_overdrive":
			stat_text = "反噬 LV.%d → LV.%d" % [GameState.parry_overdrive_level, GameState.parry_overdrive_level + 1]
		elif item["id"] == "wingman":
			stat_text = "超频 LV.%d → LV.%d" % [GameState.wingman_overclock_level, GameState.wingman_overclock_level + 1]
		upgrade_cards[i].configure(i, item, item["accent"], item["tag"], "", stat_text)
		upgrade_cards[i].set_focused_visual(false, false)

	upgrade_backdrop.modulate.a = 0.0
	upgrade_header.modulate.a = 0.0
	upgrade_header.scale = Vector2(0.92, 0.92)

	var intro := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	intro.tween_property(upgrade_backdrop, "modulate:a", 1.0, 0.22)
	intro.tween_property(upgrade_header, "modulate:a", 1.0, 0.24)
	intro.tween_property(upgrade_header, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var rot_offsets := [-5.0, 0.0, 5.0]
	for i in 3:
		var card = upgrade_cards[i]
		card.modulate = Color(1, 1, 1, 0)
		card.scale = Vector2(0.75, 0.75)
		card.rotation_degrees = rot_offsets[i]
		var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_interval(0.05 + float(i) * 0.07)
		tw.tween_callback(_play_deal_sound.bind(0.90 + float(i) * 0.12))
		var par := tw.set_parallel(true)
		par.tween_property(card, "modulate:a", 1.0, 0.20)
		par.tween_property(card, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		par.tween_property(card, "rotation_degrees", 0.0, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play_deal_sound(pitch: float) -> void:
	AudioManager.play("card_hover", -6.5, pitch)


func _pick_card(idx: int) -> void:
	if GameState.mode != "upgrade" or _selecting or idx < 0 or idx >= _current_choices.size():
		return
	_selecting = true
	var chosen: Dictionary = _current_choices[idx]
	var chosen_id: String = chosen["id"]
	var accent: Color = chosen["accent"]

	AudioManager.play("card_pick", -1.5, 1.0)
	GameState.trigger_screen_flash(0.32, accent)

	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	for i in 3:
		var card = upgrade_cards[i]
		if i == idx:
			card.z_index = 5
			tw.tween_property(card, "scale", Vector2(1.18, 1.18), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "modulate", Color(1.35, 1.35, 1.35, 0.0), 0.28).set_delay(0.05)
		else:
			tw.tween_property(card, "scale", Vector2(0.78, 0.78), 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(card, "modulate:a", 0.0, 0.18)
	tw.tween_property(upgrade_backdrop, "modulate:a", 0.0, 0.26)
	tw.tween_property(upgrade_header, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(_finish_card_pick.bind(chosen_id))


func _finish_card_pick(chosen_id: String) -> void:
	_selecting = false
	upgrade_chosen.emit(chosen_id)


func _on_score_changed(s: int, b: int) -> void:
	_telemetry.set_score(s, b)
	_title_bg.best_score = b


func _on_crit_changed(chance: float, _dmg_mult: float) -> void:
	_telemetry.set_crit_and_risk(int(round(chance * 100.0)), GameState.risk_contract_active)


func _on_hp_changed(hp: int, max_hp: int) -> void:
	_armor.set_vitals(hp, max_hp)


func _on_shield_changed(shield: int) -> void:
	_armor.set_shield(shield)


func _on_weapon_changed(lvl: int, time_left: float, dur: float) -> void:
	_armor.set_weapon(lvl, time_left, dur)


func _on_elements_updated(_elem: String, _lvl: int) -> void:
	_armor.set_elements(
		GameState.bullet_element, GameState.get_active_element_level(),
		GameState.sub_element, GameState.get_sub_element_level()
	)
	_on_weather_changed(GameState.current_weather)


func _on_formation_changed(form: String) -> void:
	match form:
		"blade":
			_form_btn.icon_id = "blade"
			_form_btn.label_text = "尖刀阵"
			_form_btn.accent = Color(0.38, 0.94, 1.0)
		"orbit":
			_form_btn.icon_id = "orbit"
			_form_btn.label_text = "环卫阵"
			_form_btn.accent = Color(0.30, 0.98, 0.72)
		_:
			_form_btn.icon_id = "drone"
			_form_btn.label_text = "浮游阵"
			_form_btn.accent = Color(1.0, 0.84, 0.34)
	_form_btn.queue_redraw()


func _on_risk_contract_changed(active: bool) -> void:
	if active:
		_risk_btn.label_text = "高危航线契约: 已签约（敌血+25% / 暴击+12% / 得分×1.5）"
		_risk_btn.accent = Color(1.0, 0.56, 0.24)
		_risk_btn.active_glow = true
	else:
		_risk_btn.label_text = "高危航线契约: 关闭（点击签约：敌血+25% / 暴击+12% / 得分×1.5）"
		_risk_btn.accent = Color(0.62, 0.82, 1.0)
		_risk_btn.active_glow = false
	_risk_btn.queue_redraw()
	_on_crit_changed(GameState.crit_chance, GameState.crit_damage)


func _on_last_stand_changed(active: bool, prog: int, needed: int) -> void:
	if active:
		_last_stand_text = "绝境超频 · 暴击+15%% · 击杀 %d/%d 复盾" % [prog, needed]
		if not GameState.overdrive_active:
			_telemetry.set_status_banner(_last_stand_text, Color(1.0, 0.44, 0.26))
	else:
		_last_stand_text = ""
		if not GameState.overdrive_active:
			_telemetry.set_status_banner("", Color.WHITE)


func _on_weather_changed(w: String) -> void:
	var res := false
	match w:
		"aurora": res = GameState.has_element_equipped("wind")
		"ion_storm": res = GameState.has_element_equipped("lightning")
		"ember_storm": res = GameState.has_element_equipped("fire")
	_telemetry.set_weather(w, res)


func _on_overdrive_changed(active: bool, time_left: float, _dur: float) -> void:
	if active:
		_telemetry.set_status_banner("OVERDRIVE 超频过载 %.1fs" % time_left, Color(0.32, 1.0, 0.90))
	elif _last_stand_text != "":
		_telemetry.set_status_banner(_last_stand_text, Color(1.0, 0.44, 0.26))
	else:
		_telemetry.set_status_banner("", Color.WHITE)


func _on_chrono_changed(energy: float, max_energy: float, active: bool) -> void:
	var ratio := energy / maxf(1.0, max_energy)
	var pct := int(round(ratio * 100.0))
	_chrono_btn.fill_ratio = ratio
	if active:
		_chrono_btn.label_text = "时缓 %d%%" % pct
		_chrono_btn.accent = Color(0.45, 0.98, 1.0)
		_chrono_btn.active_glow = true
	elif energy >= GameState.CHRONO_MIN_ACTIVATE:
		_chrono_btn.label_text = "时缓 %d%%" % pct
		_chrono_btn.accent = Color(0.42, 0.84, 1.0)
		_chrono_btn.active_glow = false
	else:
		_chrono_btn.label_text = "充能 %d%%" % pct
		_chrono_btn.accent = Color(0.45, 0.58, 0.78)
		_chrono_btn.active_glow = false
	_chrono_btn.queue_redraw()


func _on_bomb_changed(charge: int, req: int) -> void:
	var ratio := float(charge) / maxf(1.0, float(req))
	_bomb_btn.fill_ratio = ratio
	if charge >= req:
		_bomb_btn.label_text = "核爆就绪"
		_bomb_btn.disabled = false
		_bomb_btn.active_glow = true
		_bomb_btn.accent = Color(1.0, 0.86, 0.30)
	else:
		_bomb_btn.label_text = "核爆 %d/%d" % [charge, req]
		_bomb_btn.disabled = true
		_bomb_btn.active_glow = false
		_bomb_btn.accent = Color(0.55, 0.72, 0.94)
	_bomb_btn.queue_redraw()


func _on_combo_changed(combo: int, time_left: float) -> void:
	_telemetry.set_combo(combo, time_left / maxf(0.01, GameState.COMBO_DURATION))


func _on_level_changed(lvl: int) -> void:
	_telemetry.set_level(lvl)


func _on_boss_warning(active: bool) -> void:
	warning_lbl.text = "WARNING // 首领战舰接近"
	warning_lbl.modulate = Color(1, 0.28, 0.42, 1)
	warning_lbl.visible = active
	if active:
		warning_lbl.modulate.a = 1.0
		var tw := warning_lbl.create_tween().set_loops(4)
		tw.tween_property(warning_lbl, "modulate:a", 0.22, 0.24)
		tw.tween_property(warning_lbl, "modulate:a", 1.0, 0.24)


func show_event_banner(msg: String, col: Color) -> void:
	warning_lbl.text = msg
	warning_lbl.modulate = col
	warning_lbl.visible = true
	var tw := warning_lbl.create_tween()
	tw.tween_interval(1.65)
	tw.tween_property(warning_lbl, "modulate:a", 0.0, 0.35)
	tw.tween_callback(_hide_warning_label)


func _hide_warning_label() -> void:
	if is_instance_valid(warning_lbl):
		warning_lbl.visible = false


func _on_boss_hp(hp: int, max_hp: int, active: bool) -> void:
	_boss_bar.set_boss_hp(hp, max_hp, active)


func set_boss_name(bname: String) -> void:
	if _boss_bar:
		_boss_bar.boss_name = bname
		_boss_bar.queue_redraw()


func _on_mode_changed(m: String) -> void:
	_title_root.visible = (m == "menu")
	_pause_root.visible = (m == "paused")
	_over_root.visible = (m == "over")
	upgrade_panel.visible = (m == "upgrade")
	# Only show in-game floating HUD during active combat (ZERO stray corner boxes when paused/menu/over!)
	var show_combat_hud := (m == "playing")
	_telemetry.visible = show_combat_hud
	_armor.visible = show_combat_hud
	_dock_root.visible = show_combat_hud
	if not show_combat_hud:
		_boss_bar.visible = false
	elif _boss_bar.hp > 0.0 and GameState.mode == "playing":
		# Restores Boss bar cleanly when resuming from Pause if a Boss is alive!
		var has_boss := false
		for e in get_tree().get_nodes_in_group("enemy"):
			if is_instance_valid(e) and e.kind == "boss":
				has_boss = true
				break
		_boss_bar.visible = has_boss
	if m == "over":
		_over_bg.over_stats = [
			{"label": "FINAL SCORE // 本局得分", "value": str(GameState.score), "accent": Color(0.40, 0.94, 1.0)},
			{"label": "HIGH RECORD // 历史最高", "value": str(GameState.best), "accent": Color(1.0, 0.86, 0.34)},
			{"label": "STAGE REACHED // 推进进度", "value": "STAGE %02d" % GameState.level, "accent": Color(0.68, 0.82, 1.0)},
			{"label": "MAX COMBO // 最高连击", "value": "%d HIT" % GameState.max_combo, "accent": Color(1.0, 0.54, 0.28)},
			{"label": "GRAZE & PARRY // 擦弹/弹反", "value": "%d / %d" % [GameState.graze_count, GameState.parry_count], "accent": Color(0.32, 0.98, 0.76)},
			{"label": "REACTIONS // 元素反应", "value": "%d 次" % GameState.reaction_count, "accent": Color(0.78, 0.56, 1.0)},
		]
		_over_bg.queue_redraw()


func update_mute_button() -> void:
	_mute_btn.icon_id = "sound_off" if GameState.muted else "sound_on"
	_mute_btn.accent = Color(0.95, 0.42, 0.52) if GameState.muted else Color(0.55, 0.88, 1.0)
	_mute_btn.queue_redraw()


func update_autofire_button() -> void:
	_autofire_btn.label_text = "连射" if GameState.auto_fire else "手动"
	_autofire_btn.accent = Color(0.32, 0.98, 0.86) if GameState.auto_fire else Color(0.55, 0.64, 0.80)
	_autofire_btn.active_glow = GameState.auto_fire
	_autofire_btn.queue_redraw()
