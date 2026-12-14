extends Node2D

const UNIT_SCENE := preload("res://scenes/UnitNode.tscn")

@onready var player_slots_node: Node2D = $PlayerSlots # Контейнер слотов отряда игрока
@onready var enemy_slots_node: Node2D = $EnemySlots # Контейнер слотов врагов
@onready var status_label: Label = $UI/BottomPanel/VBoxContainer/StatusLabel # Статусная строка хода
@onready var skill_buttons_box: HBoxContainer = $UI/BottomPanel/VBoxContainer/SkillButtons # Контейнер кнопок скиллов
@onready var bottom_vbox: VBoxContainer = $UI/BottomPanel/VBoxContainer # Нижняя панель интерфейса

@onready var result_panel: Control = $UI/ResultPanel # Панель итогов боя
@onready var result_title_label: Label = $UI/ResultPanel/VBoxContainer/TitleLabel # Заголовок победы/поражения
@onready var result_tabs: TabContainer = $UI/ResultPanel/VBoxContainer/ResultTabs # Вкладки итогов
@onready var summary_tab: VBoxContainer = $UI/ResultPanel/VBoxContainer/ResultTabs/SummaryTab # Вкладка сводки
@onready var analytics_tab: VBoxContainer = $UI/ResultPanel/VBoxContainer/ResultTabs/AnalyticsTab # Вкладка аналитики
@onready var return_hub_button: Button = $UI/ResultPanel/VBoxContainer/ReturnHubButton # Кнопка возврата в Оплот

@export var test_unit: UnitData # Тестовый ресурс юнита для проверки в редакторе

var all_units: Array[UnitNode] = [] # Все бойцы на поле
var turn_queue: Array[UnitNode] = [] # Очередь ходов текущего раунда
var active_unit: UnitNode = null # Активный боец
var selected_skill: SkillData = null # Выбранная способность игрока
var battle_over: bool = false # Признак окончания боя
var round_number: int = 1 # Текущий раунд
var last_victory: bool = false # Итог последнего боя

var stats_tracker: BattleStatsTracker = BattleStatsTracker.new() # Сбор боевой статистики
var mechanics: CombatMechanics = CombatMechanics.new() # Расчёты урона, зон и статусов
var ui_manager: BattleUIManager = BattleUIManager.new() # Интерфейс и окно осмотра
var log_recorder: BattleLogRecorder = BattleLogRecorder.new() # Запись лога в файл
var spawner: BattleSquadSpawner = BattleSquadSpawner.new() # Спавн и перестановка бойцов

func _ready() -> void:
	ui_manager.setup_bottom_panels(bottom_vbox, skill_buttons_box)
	log_recorder.setup(ui_manager)
	spawner.setup(UNIT_SCENE, player_slots_node, enemy_slots_node, stats_tracker)

	var ui_root := get_node_or_null("UI")
	if ui_root != null:
		ui_manager.setup_unit_inspector(ui_root)

	result_panel.visible = false
	if not return_hub_button.pressed.is_connected(_on_return_hub_pressed):
		return_hub_button.pressed.connect(_on_return_hub_pressed)

	_setup_debug_buttons()
	log_recorder.reset_log()
	spawner.spawn_player_squad(all_units, _on_unit_clicked, _on_unit_right_clicked)
	spawner.spawn_enemies(all_units, _on_unit_clicked, _on_unit_right_clicked)

	log_recorder.write_line("Бой начался. Раунд 1.")
	_start_next_turn()

func _setup_debug_buttons() -> void:
	var bar := HBoxContainer.new()
	bar.name = "DebugButtonsBar"
	bar.position = Vector2(16, 16)

	var win_btn := Button.new()
	win_btn.text = "[ТЕСТ] Авто-победа"
	win_btn.pressed.connect(func():
		for u in _get_alive_side(false):
			u.take_damage(u.current_hp + 999)
		_check_battle_end_after_tick()
	)
	bar.add_child(win_btn)

	var lose_btn := Button.new()
	lose_btn.text = "[ТЕСТ] Авто-поражение"
	lose_btn.pressed.connect(func():
		for u in _get_alive_side(true):
			u.take_damage(u.current_hp + 999)
		_check_battle_end_after_tick()
	)
	bar.add_child(lose_btn)
	add_child(bar)

func _process(delta: float) -> void:
	if not battle_over and stats_tracker != null:
		stats_tracker.tick(delta)

func _set_unit_highlight(unit: UnitNode, enabled: bool, color: Color = Color(1.0, 1.0, 1.0, 0.8)) -> void:
	if unit != null and is_instance_valid(unit):
		unit.set_highlighted(enabled, color)

func _clear_highlights() -> void:
	for u in all_units:
		_set_unit_highlight(u, false)

func _start_next_turn() -> void:
	if battle_over:
		return

	_clear_highlights()
	if _check_battle_end_after_tick():
		return

	turn_queue = turn_queue.filter(func(u): return u != null and is_instance_valid(u) and u.data != null and u.current_hp > 0)
	if turn_queue.is_empty():
		if active_unit != null and is_instance_valid(active_unit):
			round_number += 1
			stats_tracker.on_new_round(round_number)
			log_recorder.write_line("Наступил раунд %d." % round_number)
			mechanics.tick_pending_effects(_get_alive_side(false), stats_tracker, log_recorder.write_line)
			if _check_battle_end_after_tick():
				return

		turn_queue = all_units.filter(func(u): return u != null and is_instance_valid(u) and u.data != null and u.current_hp > 0)
		turn_queue.sort_custom(func(a, b): return a.data.speed > b.data.speed)

	if turn_queue.is_empty():
		return

	active_unit = turn_queue.pop_front()
	if active_unit == null or not is_instance_valid(active_unit) or active_unit.data == null:
		_start_next_turn()
		return

	mechanics.tick_unit_statuses_and_parts(active_unit, log_recorder.write_line)
	if _check_battle_end_after_tick():
		return
	if active_unit.current_hp <= 0:
		_start_next_turn()
		return

	_set_unit_highlight(active_unit, true, Color(0.2, 1.0, 0.4, 0.8))

	if active_unit.data.is_player:
		status_label.text = "Ход: %s — выбери способность и цель" % active_unit.data.unit_name
		_build_skill_buttons(active_unit)
		if not active_unit.data.skills.is_empty():
			_select_skill(active_unit.data.skills[0])
		else:
			selected_skill = null
			ui_manager.set_skill_info_text("У бойца пока нет способностей.")
	else:
		status_label.text = "Ход врага: %s..." % active_unit.data.unit_name
		_clear_skill_buttons()
		ui_manager.set_skill_info_text("Ход противника: %s" % active_unit.data.unit_name)
		await get_tree().create_timer(0.8).timeout
		_execute_enemy_ai()

func _check_battle_end_after_tick() -> bool:
	if _get_alive_side(false).is_empty():
		_finish_battle(true, "ПОБЕДА! Все враги повержены.")
		return true
	if _get_alive_side(true).is_empty():
		_finish_battle(false, "ПОРАЖЕНИЕ! Отряд уничтожен.")
		return true
	return false

# Очищает панель кнопок способностей
func _clear_skill_buttons() -> void:
	if skill_buttons_box == null:
		return
	for child in skill_buttons_box.get_children():
		if is_instance_valid(child):
			child.queue_free()

func _build_skill_buttons(unit: UnitNode) -> void:
	_clear_skill_buttons()
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return

	for skill in unit.data.skills:
		if skill == null:
			continue
		var btn := Button.new()
		btn.text = skill.skill_name
		btn.custom_minimum_size = Vector2(210, 44)
		btn.pressed.connect(func(): _select_skill(skill))
		btn.mouse_entered.connect(func():
			if active_unit != null and is_instance_valid(active_unit):
				ui_manager.set_skill_info_text(mechanics.build_skill_description(active_unit, skill, stats_tracker.tuning))
		)
		skill_buttons_box.add_child(btn)

func _select_skill(skill: SkillData) -> void:
	selected_skill = skill
	if active_unit != null and is_instance_valid(active_unit) and skill != null:
		ui_manager.set_skill_info_text(mechanics.build_skill_description(active_unit, skill, stats_tracker.tuning))

	_clear_highlights()
	_set_unit_highlight(active_unit, true, Color(0.2, 1.0, 0.4, 0.8))

	if skill == null:
		return
	for enemy in _get_alive_side(false):
		if _is_valid_primary_target(enemy, skill):
			_set_unit_highlight(enemy, true, Color(1.0, 0.3, 0.2, 0.85))

func _is_valid_primary_target(target: UnitNode, skill: SkillData) -> bool:
	if target == null or not is_instance_valid(target) or target.data == null or target.data.is_player or skill == null:
		return false
	if skill.target_type in [SkillData.TargetType.SINGLE, SkillData.TargetType.FRONT_ROW]:
		var front_alive := _get_alive_side(false).filter(func(u): return u.grid_row == 0)
		if not front_alive.is_empty() and target.grid_row == 1:
			return false
	if skill.target_type == SkillData.TargetType.BACK_ROW:
		return target.grid_row == 1
	return true

func _on_unit_clicked(clicked_unit: UnitNode) -> void:
	if battle_over or active_unit == null or not is_instance_valid(active_unit) or active_unit.data == null or not active_unit.data.is_player:
		return
	if selected_skill == null or not _is_valid_primary_target(clicked_unit, selected_skill):
		return

	# На следующем шаге сюда подключим радиальное меню выбора части тела при RADIAL_CHOICE
	var any_crit: bool = mechanics.apply_skill_attack(
		active_unit, clicked_unit, selected_skill,
		_get_alive_side,
		func(target: UnitNode, log_cb: Callable): spawner.swap_units(target, _get_alive_side(target.data.is_player), log_cb),
		stats_tracker, log_recorder.write_line
	)
	if any_crit and active_unit.data != null:
		status_label.text = "%s нанёс КРИТИЧЕСКИЙ удар!" % active_unit.data.unit_name
	_start_next_turn()

func _on_unit_right_clicked(clicked_unit: UnitNode) -> void:
	print("ПКМ по бойцу: ", clicked_unit.data.unit_name if clicked_unit and clicked_unit.data else "null")
	if clicked_unit == null or not is_instance_valid(clicked_unit):
		return
	if ui_manager.inspector_panel != null and ui_manager.inspector_panel.visible and ui_manager.inspected_unit == clicked_unit:
		ui_manager.hide_unit_inspector()
	else:
		ui_manager.show_unit_inspector(clicked_unit)

func _execute_enemy_ai() -> void:
	if battle_over or active_unit == null or not is_instance_valid(active_unit) or active_unit.data == null:
		return
	var players := _get_alive_side(true)
	if players.is_empty() or active_unit.data.skills.is_empty():
		_start_next_turn()
		return

	var skill: SkillData = active_unit.data.skills[0]
	var front := players.filter(func(u): return u.grid_row == 0)
	var pool := front if not front.is_empty() else players
	var primary_target: UnitNode = pool.pick_random()

	mechanics.apply_skill_attack(
		active_unit, primary_target, skill,
		_get_alive_side,
		func(target: UnitNode, log_cb: Callable): spawner.swap_units(target, _get_alive_side(target.data.is_player), log_cb),
		stats_tracker, log_recorder.write_line
	)
	_start_next_turn()

func _finish_battle(victory: bool, status_text: String) -> void:
	battle_over = true
	last_victory = victory
	stats_tracker.stop()
	status_label.text = status_text
	log_recorder.write_line(status_text)
	for child in skill_buttons_box.get_children():
		if is_instance_valid(child):
			child.queue_free()
	_clear_highlights()
	ui_manager.populate_result_window(victory, result_title_label, summary_tab, analytics_tab, all_units, stats_tracker)
	result_panel.visible = true

func _on_return_hub_pressed() -> void:
	var outcome := "victory" if last_victory else "wipe"
	var loot_data: Dictionary = stats_tracker.calculate_anatomical_loot(last_victory) if last_victory else {}
	var surviving_ids: Array[String] = []
	for u in _get_alive_side(true):
		surviving_ids.append(GameState.get_unit_id(u.data))

	GameState.apply_battle_outcome(outcome, all_units, loot_data, stats_tracker, surviving_ids)
	get_tree().change_scene_to_file("res://scenes/HubScene.tscn")

func _get_alive_side(is_player_side: bool) -> Array[UnitNode]:
	return all_units.filter(func(u): return u != null and is_instance_valid(u) and u.data != null and u.data.is_player == is_player_side and u.current_hp > 0)
