extends Control

@onready var resources_label: Label = $MarginContainer/VBoxContainer/ResourcesLabel
@onready var squad_label: Label = $MarginContainer/VBoxContainer/SquadLabel
@onready var battle_button: Button = $MarginContainer/VBoxContainer/BattleButton
@onready var main_vbox: VBoxContainer = $MarginContainer/VBoxContainer

var upgrades_container: VBoxContainer = null

func _ready() -> void:
	if not battle_button.pressed.is_connected(_on_battle_pressed):
		battle_button.pressed.connect(_on_battle_pressed)
	_setup_upgrades_ui()
	_refresh_ui()

func _setup_upgrades_ui() -> void:
	var header := Label.new()
	header.text = "\nТочечная прокачка способностей и пробуждение элементов:"
	main_vbox.add_child(header)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	upgrades_container = VBoxContainer.new()
	upgrades_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(upgrades_container)
	main_vbox.add_child(scroll)

	# Держим кнопку «В бой» в самом низу
	main_vbox.move_child(battle_button, main_vbox.get_child_count() - 1)

func _refresh_ui() -> void:
	resources_label.text = GameState.get_resources_summary_text()

	var lines: Array[String] = []
	for unit in GameState.player_squad:
		if unit != null:
			var prog: Dictionary = GameState.ensure_unit_progress(unit)
			var lvl: int = int(prog.get("level", 1))
			var cur_xp: int = int(prog.get("xp", 0))
			var need_xp: int = ProgressionManager.get_xp_for_next_level(lvl)
			var sp: int = int(prog.get("skill_points", 0))
			lines.append("• %s [Ур. %d] (HP: %d, Атака: %d) — XP: %d/%d | Очки навыков: %d" % [
				unit.unit_name,
				lvl,
				unit.hp_per_unit * max(1, unit.squad_count),
				unit.atk_per_unit,
				cur_xp,
				need_xp,
				sp,
			])

	squad_label.text = "Основной отряд:\n" + ("\n".join(lines) if not lines.is_empty() else "пусто")
	_rebuild_upgrades_list()

func _rebuild_upgrades_list() -> void:
	if upgrades_container == null:
		return
	for child in upgrades_container.get_children():
		child.queue_free()

	var branches: Array[Dictionary] = SkillUpgradeManager.get_upgrade_branches()
	var can_awaken: bool = int(GameState.resources.get("awakening_shards", 0)) >= 1 and int(GameState.resources.get("bones", 0)) >= 5

	for unit in GameState.player_squad:
		if unit == null:
			continue
		var prog: Dictionary = GameState.ensure_unit_progress(unit.unit_name)
		var sp: int = int(prog.get("skill_points", 0))

		var u_title := Label.new()
		u_title.text = "▶ %s (Доступно очков навыков: %d)" % [unit.unit_name, sp]
		upgrades_container.add_child(u_title)

		if unit.skills.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = "  Нет базовых способностей в ресурсе."
			upgrades_container.add_child(empty_lbl)
			continue

		for skill in unit.skills:
			if skill == null:
				continue
			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

			var card_vbox := VBoxContainer.new()
			card.add_child(card_vbox)

			var info_lbl := Label.new()
			info_lbl.text = SkillUpgradeManager.build_skill_upgrade_summary(skill)
			info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			card_vbox.add_child(info_lbl)

			var btns_flow := HFlowContainer.new()
			btns_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL

			for b in branches:
				var b_id: String = str(b["id"])
				var btn := Button.new()
				btn.text = str(b["label"])
				btn.disabled = sp < int(b["cost_sp"])
				btn.pressed.connect(func():
					if SkillUpgradeManager.apply_stat_upgrade(unit, skill, b_id):
						_refresh_ui()
				)
				btns_flow.add_child(btn)

			var aw_btn := Button.new()
			var already_aw: bool = bool(skill.custom_params.get("awakened", false))
			aw_btn.text = "Усилить элемент (1 Осколок + 5 Костей)" if already_aw else "Пробудить элемент (1 Осколок + 5 Костей)"
			aw_btn.disabled = not can_awaken
			aw_btn.pressed.connect(func():
				if SkillUpgradeManager.awaken_or_boost_element(skill):
					_refresh_ui()
			)
			btns_flow.add_child(aw_btn)

			card_vbox.add_child(btns_flow)
			upgrades_container.add_child(card)

func _on_battle_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/BattleScene.tscn")
