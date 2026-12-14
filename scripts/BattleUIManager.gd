class_name BattleUIManager
extends RefCounted

var skill_info_label: RichTextLabel = null
var battle_log_box: VBoxContainer = null
var battle_log_scroll: ScrollContainer = null
var log_entries: Array[String] = []

# Элементы окна осмотра выбранного бойца или отряда
var inspector_panel: PanelContainer = null
var inspector_content: VBoxContainer = null
var inspected_unit: UnitNode = null

const BODY_PART_TITLES := {
	"head": "Голова",
	"torso": "Торс",
	"weapon_arm": "Оружейная рука",
	"shield_arm": "Рука со щитом",
	"legs": "Ноги"
}

const STATUS_TITLES := {
	"poison": "Яд",
	"bleed": "Кровотечение",
	"chill": "Охлаждение",
	"freeze": "Заморозка"
}

func setup_bottom_panels(bottom_vbox: VBoxContainer, skill_buttons_box: HBoxContainer) -> void:
	# Фиксированная карточка способности — не прыгает по высоте при выборе/наведении
	var info_panel := PanelContainer.new()
	info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_panel.custom_minimum_size = Vector2(0, 96)

	var sb_info := StyleBoxFlat.new()
	sb_info.bg_color = Color(0.11, 0.11, 0.13, 0.96)
	sb_info.border_color = Color(0.50, 0.42, 0.25, 0.9)
	sb_info.set_border_width_all(1)
	sb_info.set_corner_radius_all(4)
	sb_info.content_margin_left = 10
	sb_info.content_margin_right = 10
	sb_info.content_margin_top = 6
	sb_info.content_margin_bottom = 6
	info_panel.add_theme_stylebox_override("panel", sb_info)

	skill_info_label = RichTextLabel.new()
	skill_info_label.bbcode_enabled = true
	skill_info_label.fit_content = false
	skill_info_label.scroll_active = true
	skill_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skill_info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	skill_info_label.text = "Наведи на способность или выбери её."
	info_panel.add_child(skill_info_label)

	var btn_idx: int = skill_buttons_box.get_index()
	bottom_vbox.add_child(info_panel)
	bottom_vbox.move_child(info_panel, btn_idx)

	# Лог боя фиксированной высоты со скроллом
	var log_panel := PanelContainer.new()
	log_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_panel.custom_minimum_size = Vector2(0, 108)

	var sb_log := StyleBoxFlat.new()
	sb_log.bg_color = Color(0.08, 0.08, 0.09, 0.95)
	sb_log.border_color = Color(0.32, 0.32, 0.36, 0.85)
	sb_log.set_border_width_all(1)
	sb_log.set_corner_radius_all(4)
	sb_log.content_margin_left = 10
	sb_log.content_margin_right = 10
	sb_log.content_margin_top = 6
	sb_log.content_margin_bottom = 6
	log_panel.add_theme_stylebox_override("panel", sb_log)

	battle_log_scroll = ScrollContainer.new()
	battle_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battle_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	battle_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	battle_log_box = VBoxContainer.new()
	battle_log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battle_log_scroll.add_child(battle_log_box)
	log_panel.add_child(battle_log_scroll)
	bottom_vbox.add_child(log_panel)

# Создаёт окно осмотра бойца/отряда в правом верхнем углу экрана
# Создаёт окно осмотра бойца/отряда поверх сцены боя (не блокируя ЛКМ внутри панели)
func setup_unit_inspector(parent_node: Node) -> void:
	if parent_node == null or inspector_panel != null:
		return

	inspector_panel = PanelContainer.new()
	inspector_panel.name = "UnitInspectorPanel"
	inspector_panel.visible = false
	inspector_panel.top_level = true
	inspector_panel.z_index = 100
	inspector_panel.custom_minimum_size = Vector2(340, 280)
	inspector_panel.anchor_left = 1.0
	inspector_panel.anchor_right = 1.0
	inspector_panel.anchor_top = 0.0
	inspector_panel.anchor_bottom = 0.0
	inspector_panel.offset_left = -360
	inspector_panel.offset_right = -16
	inspector_panel.offset_top = 16
	inspector_panel.offset_bottom = 460
	inspector_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.10, 0.12, 0.97)
	sb.border_color = Color(0.62, 0.50, 0.28, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	inspector_panel.add_theme_stylebox_override("panel", sb)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	inspector_content = VBoxContainer.new()
	inspector_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_content.add_theme_constant_override("separation", 6)

	scroll.add_child(inspector_content)
	inspector_panel.add_child(scroll)
	parent_node.add_child(inspector_panel)

func hide_unit_inspector() -> void:
	inspected_unit = null
	if inspector_panel != null:
		inspector_panel.visible = false

# Открывает или обновляет окно осмотра для выбранного бойца или отряда
func show_unit_inspector(unit: UnitNode) -> void:
	if inspector_panel == null or inspector_content == null:
		return
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		hide_unit_inspector()
		return

	inspected_unit = unit
	inspector_panel.visible = true

	for child in inspector_content.get_children():
		child.queue_free()

	var u: UnitData = unit.data
	var squad_cnt: int = maxi(1, int(u.squad_count))

	# Верхняя строка: имя, сторона и кнопка закрытия
	var top_bar := HBoxContainer.new()
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var side_str := "Свой отряд" if u.is_player else "Противник"
	var title_lbl := Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.text = "%s [%s]" % [u.unit_name, side_str]
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.pressed.connect(hide_unit_inspector)

	top_bar.add_child(title_lbl)
	top_bar.add_child(close_btn)
	inspector_content.add_child(top_bar)

	# Основные характеристики и состав
	var role_str := "Отряд (×%d)" % squad_cnt if squad_cnt > 1 else "Одиночный боец"
	var atk_val: float = float(unit.get_total_attack()) if unit.has_method("get_total_attack") else float(u.atk_per_unit * squad_cnt)
	_add_label(inspector_content, "%s | HP: %d/%d | АТК: %.0f | СКР: %d" % [
		role_str, maxi(0, unit.current_hp), maxi(1, unit.max_hp), atk_val, int(u.speed)
	])

	# Шкалы боли и разрушения (если поля/методы присутствуют в узле или ресурсе)
	_add_gauge_bar("Боль", _extract_meter(unit, ["pain", "current_pain", "pain_meter"], 100.0), Color(0.85, 0.25, 0.20, 1.0))
	_add_gauge_bar("Разрушение", _extract_meter(unit, ["destruction", "current_destruction", "destruction_meter", "armor_break"], 100.0), Color(0.75, 0.55, 0.20, 1.0))

	# Активные статусы и дебаффы
	_add_label(inspector_content, "\nСтатусы и эффекты:")
	if u.battle_buffs.is_empty():
		_add_label(inspector_content, "  • Нет активных эффектов")
	else:
		for b in u.battle_buffs:
			if typeof(b) != TYPE_DICTIONARY:
				continue
			var b_id: String = str(b.get("id", "effect"))
			var b_name: String = str(STATUS_TITLES.get(b_id, b_id))
			var turns: int = int(b.get("turns_left", 0))
			var stacks: int = int(b.get("stacks", 1))
			var stack_txt := " (×%d)" % stacks if stacks > 1 else ""
			_add_label(inspector_content, "  • %s%s — осталось ходов: %d" % [b_name, stack_txt, turns])

	# Состояние частей тела: напрямую для одиночки или выпадающие списки для отряда
	_add_label(inspector_content, "\nЧасти тела:")
	if u.body_parts.is_empty():
		_add_label(inspector_content, "  • Данные о частях тела не заданы")
		return

	if squad_cnt <= 1:
		for part_key in u.body_parts.keys():
			var part_data: Dictionary = u.body_parts[part_key]
			var p_max: int = maxi(1, int(part_data.get("max_hp", 100)))
			var p_cur: int = clampi(int(part_data.get("hp", p_max)), 0, p_max)
			var pct: float = (float(p_cur) / float(p_max)) * 100.0
			var is_broken: bool = bool(part_data.get("broken", false)) or p_cur <= 0
			var state_txt := _get_part_threshold_name(pct, is_broken)
			var title: String = str(BODY_PART_TITLES.get(str(part_key), str(part_key)))
			_add_label(inspector_content, "  • %s: %.0f%% (%d/%d) — %s" % [title, pct, p_cur, p_max, state_txt])
	else:
		# Для отряда делаем выпадающий список по частям тела и сводку по численности в каждом пороге
		var part_selector := OptionButton.new()
		part_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var part_keys: Array[String] = []
		for k in u.body_parts.keys():
			var key_str := str(k)
			part_keys.append(key_str)
			part_selector.add_item(str(BODY_PART_TITLES.get(key_str, key_str)))

		var breakdown_lbl := RichTextLabel.new()
		breakdown_lbl.bbcode_enabled = true
		breakdown_lbl.fit_content = true
		breakdown_lbl.scroll_active = false
		breakdown_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var update_squad_breakdown := func(idx: int) -> void:
			if idx < 0 or idx >= part_keys.size():
				return
			var selected_key: String = part_keys[idx]
			var p_data: Dictionary = u.body_parts[selected_key]
			var p_max: int = maxi(1, int(p_data.get("max_hp", 100)))
			var p_cur: int = clampi(int(p_data.get("hp", p_max)), 0, p_max)
			var pct: float = (float(p_cur) / float(p_max)) * 100.0
			var is_broken: bool = bool(p_data.get("broken", false)) or p_cur <= 0

			# Оценка распределения бойцов отряда по ступеням прочности (как у частей/лапок)
			var intact_cnt: int = 0
			var wounded_cnt: int = 0
			var critical_cnt: int = 0
			var broken_cnt: int = 0

			if is_broken:
				broken_cnt = squad_cnt
			elif pct >= 70.0:
				intact_cnt = squad_cnt
			elif pct >= 50.0:
				wounded_cnt = maxi(1, int(round(float(squad_cnt) * 0.6)))
				critical_cnt = maxi(0, squad_cnt - intact_cnt - wounded_cnt)
			else:
				critical_cnt = maxi(1, int(round(float(squad_cnt) * 0.7)))
				broken_cnt = maxi(0, squad_cnt - critical_cnt)

			var speed_impact_pct: int = 0
			if selected_key == "legs":
				var avg_mult: float = (
					float(intact_cnt) * 1.0
					+ float(wounded_cnt) * 0.92
					+ float(critical_cnt) * 0.78
					+ float(broken_cnt) * 0.60
				) / float(squad_cnt)
				speed_impact_pct = int(round((avg_mult - 1.0) * 100.0))

			var lines: Array[String] = [
				"Общая прочность зоны: %.0f%% (%d/%d)" % [pct, p_cur, p_max],
				"• В норме (100–70%%): %d" % intact_cnt,
				"• Ранены (70–50%%): %d" % wounded_cnt,
				"• Критично (50–1%%): %d" % critical_cnt,
				"• Уничтожены (0%%): %d" % broken_cnt
			]
			if selected_key == "legs":
				lines.append("Влияние на скорость отряда: %+d%%" % speed_impact_pct)

			breakdown_lbl.text = "\n".join(lines)

		part_selector.item_selected.connect(update_squad_breakdown)
		inspector_content.add_child(part_selector)
		inspector_content.add_child(breakdown_lbl)
		if not part_keys.is_empty():
			update_squad_breakdown.call(0)

func _get_part_threshold_name(pct: float, is_broken: bool) -> String:
	if is_broken or pct <= 0.0:
		return "Уничтожено (0%)"
	if pct < 20.0:
		return "Критический порог (<20%)"
	if pct < 50.0:
		return "Тяжёлое ранение (<50%)"
	if pct < 70.0:
		return "Ранение (<70%)"
	if pct < 100.0:
		return "Лёгкий урон (<100%)"
	return "Цело (100%)"

func _extract_meter(unit: UnitNode, prop_names: Array[String], default_max: float) -> Dictionary:
	var cur_val: float = 0.0
	var max_val: float = default_max
	for p_name in prop_names:
		if p_name in unit:
			cur_val = float(unit.get(p_name))
			break
		elif unit.data != null and p_name in unit.data:
			cur_val = float(unit.data.get(p_name))
			break
	return {"cur": cur_val, "max": max_val}

func _add_gauge_bar(title: String, meter: Dictionary, fill_color: Color) -> void:
	var cur: float = float(meter.get("cur", 0.0))
	var max_v: float = maxf(1.0, float(meter.get("max", 100.0)))

	var row := VBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var lbl := Label.new()
	lbl.text = "%s: %.0f / %.0f" % [title, cur, max_v]
	row.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = max_v
	bar.value = clampf(cur, 0.0, max_v)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var sb_fill := StyleBoxFlat.new()
	sb_fill.bg_color = fill_color
	sb_fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", sb_fill)

	row.add_child(bar)
	inspector_content.add_child(row)

func set_skill_info_text(bbcode_text: String) -> void:
	if skill_info_label != null:
		skill_info_label.text = bbcode_text
		skill_info_label.scroll_to_line(0)

func push_log(msg: String) -> void:
	log_entries.append(msg)
	if log_entries.size() > 25:
		log_entries.pop_front()

	if battle_log_box == null:
		return
	for child in battle_log_box.get_children():
		child.queue_free()

	for i in range(log_entries.size()):
		var lbl := Label.new()
		lbl.text = "• " + log_entries[i]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.modulate = Color(1.0, 0.95, 0.75, 1.0) if i == log_entries.size() - 1 else Color(0.75, 0.75, 0.78, 0.85)
		battle_log_box.add_child(lbl)

	if battle_log_scroll != null:
		battle_log_scroll.call_deferred("set_v_scroll", 999999)

func populate_result_window(
	victory: bool,
	result_title_label: Label,
	summary_tab: VBoxContainer,
	analytics_tab: VBoxContainer,
	all_units: Array[UnitNode],
	stats_tracker: BattleStatsTracker
) -> void:
	result_title_label.text = "ПОБЕДА" if victory else "ПОРАЖЕНИЕ"
	_build_summary_tab(victory, summary_tab, all_units, stats_tracker)
	_build_analytics_tab(analytics_tab, stats_tracker)

func _build_summary_tab(victory: bool, summary_tab: VBoxContainer, all_units: Array[UnitNode], stats_tracker: BattleStatsTracker) -> void:
	for child in summary_tab.get_children():
		child.queue_free()

	var scroll := _wrap_in_scroll(summary_tab, 320)
	var content := scroll.get_child(0) as VBoxContainer

	_add_label(content, "Бойцы отряда:")
	for u in all_units:
		if u.data != null and u.data.is_player:
			var status_str := "Жив" if u.current_hp > 0 else "Пал"
			_add_label(content, "• %s — HP: %d/%d (%s) | Опыт: +%d" % [
				u.data.unit_name, maxi(0, u.current_hp), u.max_hp, status_str, 25 if victory else 5
			])

	_add_label(content, "\nЛут:")
	var loot_data: Dictionary = stats_tracker.calculate_anatomical_loot(victory)
	if victory:
		_add_label(content, "• Кости: +%d\n• Прах: +%d\n• Мясная паста: +%d\n• Целые тела: +%d" % [
			int(loot_data["bones"]), int(loot_data["dust"]), int(loot_data["meat_paste"]), int(loot_data["intact_bodies"])
		])
	else:
		_add_label(content, "• Трофеев нет")

	if stats_tracker.metric_flags.get("anatomy_loot", true):
		for note_txt in loot_data["notes"]:
			_add_label(content, "  — " + str(note_txt))

func _build_analytics_tab(analytics_tab: VBoxContainer, stats_tracker: BattleStatsTracker) -> void:
	for child in analytics_tab.get_children():
		child.queue_free()

	var scroll := _wrap_in_scroll(analytics_tab, 340)
	var content := scroll.get_child(0) as VBoxContainer
	var flags: Dictionary = stats_tracker.metric_flags

	if flags.get("time_and_rounds", true):
		_add_label(content, "Время боя: %s  |  Раундов: %d" % [stats_tracker.format_time(), stats_tracker.rounds_count])

	var has_side: bool = (
		bool(flags.get("side_kills", true)) or bool(flags.get("side_damage", true))
		or bool(flags.get("side_healing", true)) or bool(flags.get("side_block", true))
	)
	if has_side:
		var p_sum := stats_tracker.get_side_summary(true)
		var e_sum := stats_tracker.get_side_summary(false)
		var cols := HBoxContainer.new()
		cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var left_col := VBoxContainer.new()
		left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_add_label(left_col, "Мой отряд")

		var right_col := VBoxContainer.new()
		right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_add_label(right_col, "Противник")

		if flags.get("side_kills", true):
			_add_label(left_col, "Килы: %d" % p_sum["kills"])
			_add_label(right_col, "Килы: %d" % e_sum["kills"])
		if flags.get("side_damage", true):
			_add_label(left_col, "Урон: %d" % p_sum["damage"])
			_add_label(right_col, "Урон: %d" % e_sum["damage"])
		if flags.get("side_healing", true):
			_add_label(left_col, "Лечение: %d" % p_sum["healing"])
			_add_label(right_col, "Лечение: %d" % e_sum["healing"])
		if flags.get("side_block", true):
			_add_label(left_col, "Блок: %d" % p_sum["block"])
			_add_label(right_col, "Блок: %d" % e_sum["block"])

		cols.add_child(left_col)
		cols.add_child(right_col)
		content.add_child(cols)

	if flags.get("extra_mechanics", true) and not stats_tracker.mechanics_log.is_empty():
		_add_label(content, "\nМеханики и эффекты:")
		for m_note in stats_tracker.mechanics_log:
			_add_label(content, "  • " + m_note)

	_add_label(content, "\nИменная статистика:")
	for uid in stats_tracker.units_stats.keys():
		var s: Dictionary = stats_tracker.units_stats[uid]
		var unit_box := VBoxContainer.new()

		var row_btn := Button.new()
		var side_tag := "[Свой]" if bool(s["is_player"]) else "[Враг]"
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.text = "🖼 %s %s — Урон: %d | Килы: %d" % [
			side_tag, str(s["name"]), int(s["damage_dealt"]), int(s["kills"])
		]

		var details_box := VBoxContainer.new()
		details_box.visible = false

		if flags.get("unit_skills", true):
			var skills_dict: Dictionary = s["skills"]
			if skills_dict.is_empty():
				_add_label(details_box, "  Способности: не применялись")
			else:
				_add_label(details_box, "  Способности:")
				for sk_name in skills_dict.keys():
					var sk_info: Dictionary = skills_dict[sk_name]
					_add_label(details_box, "    • %s — применений: %d | урона: %d" % [
						str(sk_name), int(sk_info["uses"]), int(sk_info["damage"])
					])

		var combat_parts: Array[String] = []
		if flags.get("unit_crits", true):
			combat_parts.append("Криты: %d" % int(s["crits"]))
		if flags.get("unit_hits", true):
			combat_parts.append("Попадания: %d" % int(s["hits"]))
		if flags.get("unit_misses", true):
			combat_parts.append("Промахи: %d" % int(s["misses"]))
		if flags.get("unit_blocks", true):
			combat_parts.append("Блоки: %d" % int(s["blocks"]))
		if flags.get("unit_dodges", true):
			combat_parts.append("Увороты: %d" % int(s["dodges"]))
		if not combat_parts.is_empty():
			_add_label(details_box, "  " + " | ".join(combat_parts))

		if flags.get("buff_bonus_damage", true):
			var buff_contribs: Dictionary = s["buff_contributions"]
			_add_label(details_box, "  Доп. урон от баффов: %d" % int(s["buff_bonus_damage"]))
			for b_key in buff_contribs.keys():
				var b_info: Dictionary = buff_contribs[b_key]
				_add_label(details_box, "    • %s (от %s): +%d урона" % [
					str(b_info["buff_name"]), str(b_info["source_name"]), int(b_info["bonus_damage"])
				])

		row_btn.pressed.connect(func(): details_box.visible = not details_box.visible)
		unit_box.add_child(row_btn)
		unit_box.add_child(details_box)
		content.add_child(unit_box)

func _wrap_in_scroll(parent: VBoxContainer, min_h: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, min_h)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	parent.add_child(scroll)
	return scroll

func _add_label(parent: Node, txt: String) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(lbl)
