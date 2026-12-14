class_name CombatMechanics
extends RefCounted

var pending_effects: Array[Dictionary] = []
var bleeding_units: Dictionary = {}

func _damage_type_to_key(d_type: int) -> String:
	match d_type:
		SkillData.DamageType.CRUSH:
			return "crush"
		SkillData.DamageType.SLASH:
			return "slash"
		SkillData.DamageType.PIERCE:
			return "pierce"
		SkillData.DamageType.MAGIC:
			return "magic"
		SkillData.DamageType.FIRE:
			return "fire"
		SkillData.DamageType.ICE:
			return "ice"
		SkillData.DamageType.WATER:
			return "water"
		SkillData.DamageType.AIR:
			return "air"
		SkillData.DamageType.EARTH:
			return "earth"
		SkillData.DamageType.POISON:
			return "poison"
		SkillData.DamageType.DEATH, SkillData.DamageType.SOUL_BURN:
			return "death"
		SkillData.DamageType.LIFE:
			return "life"
		_:
			return "crush"

func get_target_names() -> Dictionary:
	return {
		SkillData.TargetType.SINGLE: "1 цель",
		SkillData.TargetType.FRONT_ROW: "Передний ряд (2 клетки)",
		SkillData.TargetType.BACK_ROW: "Задний ряд (2 клетки)",
		SkillData.TargetType.COLUMN: "Колонна",
		SkillData.TargetType.ALL_2X2: "Весь квадрат 2×2",
		SkillData.TargetType.THREE_CELLS: "3 клетки из 2×2",
	}

func get_damage_type_names() -> Dictionary:
	return {
		SkillData.DamageType.CRUSH: "Дробящий (сокрушение)",
		SkillData.DamageType.SLASH: "Режущий",
		SkillData.DamageType.PIERCE: "Колющий",
		SkillData.DamageType.MAGIC: "Магический",
		SkillData.DamageType.FIRE: "Огонь",
		SkillData.DamageType.ICE: "Лёд",
		SkillData.DamageType.WATER: "Вода",
		SkillData.DamageType.AIR: "Воздух",
		SkillData.DamageType.EARTH: "Земля",
		SkillData.DamageType.POISON: "Яд",
		SkillData.DamageType.DEATH: "Смерть",
		SkillData.DamageType.LIFE: "Жизнь",
		SkillData.DamageType.SOUL_BURN: "Выжигание души",
	}
	
func build_skill_description(attacker: UnitNode, skill: SkillData, tuning: Dictionary = {}) -> String:
	if skill == null:
		return ""
	var lines: Array[String] = [] # Строки итогового описания способности
	var t_names: Dictionary = get_target_names() # Названия зон охвата целей
	var d_names: Dictionary = get_damage_type_names() # Названия типов и стихий урона

	var target_label: String = str(t_names.get(skill.target_type, "1 цель")) # Охват
	var dmg_label: String = str(d_names.get(skill.damage_type, "Урон")) # Тип урона
	var rng: Vector2 = skill.get_damage_range() # Вилка множителей [мин, макс]

	var base_atk: float = float(attacker.get_total_attack()) if (attacker != null and attacker.has_method("get_total_attack")) else 10.0
	var min_d: int = maxi(1, int(round(base_atk * rng.x))) # Примерный минимальный урон
	var max_d: int = maxi(min_d, int(round(base_atk * rng.y))) # Примерный максимальный урон

	lines.append("%s | %s | Урон: %d–%d (×%.2f–×%.2f)" % [dmg_label, target_label, min_d, max_d, rng.x, rng.y])

	if skill.aim_mode == SkillData.BodyPartAimMode.FIXED_PART and skill.fixed_body_part != "":
		lines.append("Зона: %s" % skill.fixed_body_part)
	elif skill.aim_mode == SkillData.BodyPartAimMode.RADIAL_CHOICE:
		lines.append("Выбор части тела по меню")

	if skill.status_effect_id != "" and skill.base_status_chance > 0.0:
		lines.append("Статус «%s»: шанс %.0f%% на %d х." % [skill.status_effect_id, skill.base_status_chance * 100.0, maxi(1, skill.status_duration)])

	if skill.description.strip_edges() != "":
		lines.append(skill.description.strip_edges())

	return "\n".join(lines)

func _get_skill_crit_chance(skill: SkillData, tuning: Dictionary) -> float:
	var base_cc: float = float(tuning.get("test_crit_chance", 0.65)) if "крит-тест" in skill.skill_name else float(tuning.get("default_crit_chance", 0.15))
	var bonus_cc: float = float(skill.custom_params.get("bonus_crit_chance", 0.0))
	return clampf(base_cc + bonus_cc, 0.0, 1.0)

func _get_skill_crit_mult(skill: SkillData, tuning: Dictionary) -> float:
	var base_cm: float = float(tuning.get("crit_mult", 1.75))
	var bonus_cm: float = float(skill.custom_params.get("bonus_crit_mult", 0.0))
	return maxf(1.0, base_cm + bonus_cm)

# Выбор части тела: фиксированная, по весам (AoE/случай) или переданная из радиального меню
func resolve_body_part(skill: SkillData, target: UnitNode, chosen_part: String = "") -> String:
	if target == null or target.data == null:
		return "torso"
	var parts: Dictionary = target.data.body_parts

	if skill.aim_mode == SkillData.BodyPartAimMode.FIXED_PART and skill.fixed_body_part != "":
		if parts.has(skill.fixed_body_part):
			return skill.fixed_body_part

	if skill.aim_mode == SkillData.BodyPartAimMode.RADIAL_CHOICE and chosen_part != "":
		if parts.has(chosen_part):
			return chosen_part

	# Взвешенный случайный выбор части тела (для RANDOM_WEIGHTED / AoE / запасного варианта)
	var pool: Array[String] = []
	var weights: Array[float] = []
	var total_w: float = 0.0

	for part_key in skill.body_part_weights.keys():
		var k := str(part_key)
		if not parts.has(k):
			continue
		var w: float = maxf(0.0, float(skill.body_part_weights[part_key]))
		if w > 0.0:
			pool.append(k)
			weights.append(w)
			total_w += w

	if pool.is_empty() or total_w <= 0.0:
		return "torso" if parts.has("torso") else str(parts.keys()[0])

	var roll: float = randf() * total_w
	var acc: float = 0.0
	for i in range(pool.size()):
		acc += weights[i]
		if roll <= acc:
			return pool[i]
	return pool[pool.size() - 1]

# Расчёт сопротивления цели по типу урона
func _get_target_resist(target: UnitNode, d_type: int) -> float:
	if target == null or target.data == null:
		return 0.0
	var key := _damage_type_to_key(d_type)
	var res_val: float = float(target.data.resists.get(key, 0.0))
	if d_type == SkillData.DamageType.SOUL_BURN and not target.data.resists.has("soul_burn"):
		res_val = float(target.data.resists.get("death", res_val))
	return clampf(res_val, -0.75, 0.85)

# Применение урона и накопление боли / разрушения / состояния части тела
func _apply_part_and_strain(target: UnitNode, part_name: String, dmg: int, log_callback: Callable) -> void:
	if target == null or target.data == null or dmg <= 0:
		return
	var u := target.data

	# Шкала боли (живые) или разрушения (нежить / конструкции)
	var strain_mult: float = float(u.strain_meter.get("strain_per_part_dmg", 0.5))
	var max_strain: int = int(u.strain_meter.get("max_strain", 100))
	var delta_strain: int = maxi(1, int(round(float(dmg) * strain_mult)))
	if u.is_undead:
		var cur_d: int = int(u.strain_meter.get("destruction", 0))
		u.strain_meter["destruction"] = mini(max_strain, cur_d + delta_strain)
	else:
		var cur_p: int = int(u.strain_meter.get("pain", 0))
		u.strain_meter["pain"] = mini(max_strain, cur_p + delta_strain)

	if not u.body_parts.has(part_name):
		return
	var part: Dictionary = u.body_parts[part_name]
	if typeof(part) != TYPE_DICTIONARY:
		return

	if part.has("hp"):
		var cur_hp: int = int(part.get("hp", 0))
		var new_hp: int = maxi(0, cur_hp - dmg)
		part["hp"] = new_hp
		if new_hp == 0 and not bool(part.get("broken", false)):
			part["broken"] = true
			if part_name == "legs" and part.has("count"):
				var cnt: int = int(part.get("count", 0))
				var brk: int = int(part.get("broken_count", 0))
				part["broken_count"] = mini(cnt, brk + 1)
			log_callback.call("%s: часть тела «%s» повреждена до 0!" % [u.unit_name, part_name])
		u.body_parts[part_name] = part

func get_affected_targets(primary: UnitNode, skill: SkillData, alive_side: Array[UnitNode]) -> Array[UnitNode]:
	match skill.target_type:
		SkillData.TargetType.SINGLE:
			return [primary]
		SkillData.TargetType.FRONT_ROW:
			return alive_side.filter(func(u): return u.grid_row == 0)
		SkillData.TargetType.BACK_ROW:
			return alive_side.filter(func(u): return u.grid_row == 1)
		SkillData.TargetType.COLUMN:
			return alive_side.filter(func(u): return u.grid_slot == primary.grid_slot)
		SkillData.TargetType.ALL_2X2:
			return alive_side
		SkillData.TargetType.THREE_CELLS:
			var opp_row: int = 1 - primary.grid_row
			var opp_slot: int = 1 - primary.grid_slot
			return alive_side.filter(func(u):
				return not (u.grid_row == opp_row and u.grid_slot == opp_slot)
			)
	return [primary]

# Кольцо (радиус) цели от основной клетки: 0 = эпицентр, 1 = соседняя клетка, 2+ = дальше
func _get_target_ring_index(primary: UnitNode, candidate: UnitNode) -> int:
	if primary == null or candidate == null or primary == candidate:
		return 0
	var dist: int = abs(primary.grid_row - candidate.grid_row) + abs(primary.grid_slot - candidate.grid_slot)
	return maxi(1, dist)

func get_total_bleed_stacks() -> int:
	var total: int = 0
	for uid in bleeding_units.keys():
		total += int(bleeding_units[uid])
	return total

func clear_battle_state() -> void:
	pending_effects.clear()
	bleeding_units.clear()

func apply_skill_attack(
	attacker: UnitNode,
	primary_target: UnitNode,
	skill: SkillData,
	alive_side_provider: Callable,
	swap_callback: Callable,
	stats_tracker: BattleStatsTracker,
	log_callback: Callable,
	chosen_body_part: String = ""
) -> bool:
	var side_units: Array[UnitNode] = alive_side_provider.call(primary_target.data.is_player)
	var targets: Array[UnitNode] = get_affected_targets(primary_target, skill, side_units)

	var mult_range: Vector2 = skill.get_damage_range()
	var rolled_mult: float = randf_range(mult_range.x, mult_range.y)
	if skill.max_hits_per_group > 1 and skill.precision_floor_bonus > 0.0:
		rolled_mult = max(rolled_mult, mult_range.x + skill.precision_floor_bonus)

	var atk_part_mult: float = attacker.data.get_attack_part_multiplier() if (attacker != null and attacker.data != null) else 1.0
	var base_dmg: int = max(1, int(round(attacker.get_total_attack() * rolled_mult * atk_part_mult)))
	var crit_chance: float = _get_skill_crit_chance(skill, stats_tracker.tuning)
	var crit_mult: float = _get_skill_crit_mult(skill, stats_tracker.tuning)

	var max_squad_in_targets: int = 1
	for u in targets:
		if u != null and u.data != null:
			max_squad_in_targets = maxi(max_squad_in_targets, u.data.squad_count)

	var any_crit: bool = false
	var group_hits_applied: int = 0
	var total_dmg_this_action: int = 0
	var added_bleed_this_action: int = 0
	var status_applied_count: int = 0

	stats_tracker.record_skill_use(attacker, skill.skill_name)

	for t in targets:
		if t == null or t.data == null or t.current_hp <= 0:
			continue

		var ring_idx: int = _get_target_ring_index(primary_target, t)
		var ring_mult: float = skill.get_ring_multiplier(ring_idx) if targets.size() > 1 else 1.0

		var focus_mult: float = 1.0
		if targets.size() > 1 and skill.aoe_focus_mode == SkillData.AoeFocusMode.CROWD_FOCUS:
			if t.data.squad_count < max_squad_in_targets and max_squad_in_targets > 1:
				focus_mult = skill.crowd_focus_secondary_mult

		var split_mult: float = (1.0 / float(maxi(1, targets.size()))) if skill.split_damage_across_targets else 1.0

		var hits_in_slot: int = mini(max(1, t.data.squad_count), max(1, skill.max_hits_per_group))
		group_hits_applied += hits_in_slot

		var part_key: String = resolve_body_part(skill, t, chosen_body_part)
		var is_crit: bool = randf() < crit_chance
		if is_crit:
			any_crit = true

		# Редкий шанс крита по органу (особенно у точных атак / выбранной зоны)
		var part_dict: Dictionary = t.data.body_parts.get(part_key, {})
		var organ_chance: float = float(part_dict.get("organ_crit_chance", 0.0)) + skill.organ_crit_bonus
		var organ_hit: bool = organ_chance > 0.0 and randf() < clampf(organ_chance, 0.0, 0.95)

		var raw_dmg: float = float(base_dmg) * ring_mult * focus_mult * split_mult
		if is_crit:
			raw_dmg *= crit_mult
		if organ_hit:
			raw_dmg *= 1.35

		var resist_val: float = _get_target_resist(t, skill.damage_type)
		var final_dmg: int = maxi(1, int(round(raw_dmg * (1.0 - resist_val))))

		# Базовый шанс наложить статус-эффект от типа урона / способности
		if skill.status_effect_id != "" and skill.base_status_chance > 0.0:
			var eff_resist: float = resist_val * 0.5
			var status_chance: float = clampf(skill.base_status_chance * (1.0 - eff_resist), 0.0, 1.0)
			if randf() < status_chance:
				status_applied_count += 1
				t.data.battle_buffs.append({
					"id": skill.status_effect_id,
					"turns_left": maxi(1, skill.status_duration),
					"source": attacker,
				})

		var hp_before: int = t.current_hp
		t.take_damage(final_dmg)
		_apply_part_and_strain(t, part_key, final_dmg, log_callback)

		var actual_dealt: int = maxi(0, hp_before - t.current_hp)
		total_dmg_this_action += actual_dealt
		var died: bool = (hp_before > 0 and t.current_hp <= 0)

		if skill.damage_type == SkillData.DamageType.SLASH and actual_dealt > 0:
			var uid := t.get_instance_id()
			var added_bleed: int = maxi(1, mini(hits_in_slot, 8))
			bleeding_units[uid] = int(bleeding_units.get(uid, 0)) + added_bleed
			added_bleed_this_action += added_bleed

		stats_tracker.record_attack_result(
			attacker, t, skill.skill_name, actual_dealt,
			true, is_crit or organ_hit, false, 0, false, false, died,
			0, null, "", skill.damage_type
		)

	var atk_name: String = attacker.data.unit_name if (attacker != null and attacker.data != null) else "Боец"
	var crit_suffix: String = " [КРИТ!]" if any_crit else ""
	var bleed_suffix: String = " (+%d кровотечения)" % added_bleed_this_action if added_bleed_this_action > 0 else ""
	var st_suffix: String = " [статус ×%d]" % status_applied_count if status_applied_count > 0 else ""
	log_callback.call("%s: «%s» → урон %d%s%s%s." % [atk_name, skill.skill_name, total_dmg_this_action, crit_suffix, bleed_suffix, st_suffix])

	if skill.max_hits_per_group > 1:
		var m_note := "%s: задето в охвате — %d." % [skill.skill_name, group_hits_applied]
		stats_tracker.record_mechanic_note(m_note)
		log_callback.call(m_note)

	if skill.swap_chance > 0.0 and primary_target != null and primary_target.current_hp > 0:
		if randf() < skill.swap_chance:
			swap_callback.call(primary_target, log_callback)

	if skill.delayed_turns > 0 and skill.delayed_effect_id != "":
		pending_effects.append({
			"source": attacker,
			"skill_name": skill.skill_name,
			"effect_id": skill.delayed_effect_id,
			"turns_left": skill.delayed_turns,
			"damage_type": skill.damage_type,
		})
		var eff_note := "Отложенный эффект «%s» на %d р." % [skill.delayed_effect_id, skill.delayed_turns]
		stats_tracker.record_mechanic_note(eff_note)
		log_callback.call(eff_note)

	return any_crit

func tick_pending_effects(alive_enemies: Array[UnitNode], stats_tracker: BattleStatsTracker, log_callback: Callable) -> void:
	var remaining: Array[Dictionary] = []
	for eff in pending_effects:
		var t_left: int = int(eff.get("turns_left", 1)) - 1
		if t_left > 0:
			eff["turns_left"] = t_left
			remaining.append(eff)
			log_callback.call("Эффект «%s»: осталось раундов — %d." % [str(eff.get("effect_id", "")), t_left])
			continue

		var eff_id: String = str(eff.get("effect_id", ""))
		var src: UnitNode = eff.get("source", null)
		var sk_name: String = str(eff.get("skill_name", "Отложенный эффект"))
		var d_type: int = int(eff.get("damage_type", SkillData.DamageType.SLASH))

		if eff_id == "blood_fear":
			var bleed_count: int = get_total_bleed_stacks()
			var per_bleed: int = int(stats_tracker.tuning.get("blood_fear_dmg_per_bleed", 4))
			var fear_dmg: int = max(2, bleed_count * per_bleed)
			for e in alive_enemies:
				var hp_before: int = e.current_hp
				e.take_damage(fear_dmg)
				var actual: int = maxi(0, hp_before - e.current_hp)
				var died: bool = (hp_before > 0 and e.current_hp <= 0)
				stats_tracker.record_attack_result(src, e, sk_name, actual, true, false, false, 0, false, false, died, 0, null, "", d_type)
			var note := "«Боязнь крови»: кровотечений %d, урон по врагам %d." % [bleed_count, fear_dmg]
			stats_tracker.record_mechanic_note(note)
			log_callback.call(note)

	pending_effects = remaining

# Обработка активных статусов и штрафов частей тела в начале хода бойца
# Обработка активных статусов и штрафов частей тела в начале хода бойца
func tick_unit_statuses_and_parts(unit: UnitNode, log_callback: Callable) -> float:
	var speed_mult: float = 1.0 # Итоговый множитель скорости от статусов и частей тела
	if unit == null or not is_instance_valid(unit) or unit.data == null or unit.current_hp <= 0:
		return speed_mult

	var u: UnitData = unit.data
	var effective_max_hp: int = maxi(1, int(unit.max_hp) if ("max_hp" in unit and int(unit.max_hp) > 0) else int(u.hp_per_unit) * maxi(1, int(u.squad_count)))
	var remaining_buffs: Array[Dictionary] = []

	for b in u.battle_buffs:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var buff_id: String = str(b.get("id", ""))
		var turns_left: int = int(b.get("turns_left", 1))

		if buff_id == "poison":
			var poison_dmg: int = maxi(2, int(round(float(effective_max_hp) * 0.05))) # Урон ядом: 5% от макс. HP, минимум 2
			var hp_before: int = unit.current_hp
			unit.take_damage(poison_dmg)
			var dealt: int = maxi(0, hp_before - unit.current_hp)
			log_callback.call("Яд разъедает %s: %d урона (осталось ходов: %d)." % [u.unit_name, dealt, maxi(0, turns_left - 1)])
		elif buff_id == "bleed":
			var bleed_dmg: int = maxi(2, int(round(float(effective_max_hp) * 0.04))) # Урон кровотечением: 4% от макс. HP, минимум 2
			var hp_before: int = unit.current_hp
			unit.take_damage(bleed_dmg)
			var dealt: int = maxi(0, hp_before - unit.current_hp)
			log_callback.call("Кровотечение у %s: %d урона (осталось ходов: %d)." % [u.unit_name, dealt, maxi(0, turns_left - 1)])
		elif buff_id == "chill":
			speed_mult *= 0.8
			log_callback.call("Охлаждение замедляет %s (осталось ходов: %d)." % [u.unit_name, maxi(0, turns_left - 1)])
		elif buff_id == "freeze":
			speed_mult *= 0.5
			log_callback.call("Заморозка сковывает %s (осталось ходов: %d)." % [u.unit_name, maxi(0, turns_left - 1)])

		turns_left -= 1
		if turns_left > 0 and unit.current_hp > 0:
			b["turns_left"] = turns_left
			remaining_buffs.append(b)
		elif buff_id != "":
			log_callback.call("Эффект «%s» у бойца %s завершился." % [buff_id, u.unit_name])

	u.battle_buffs = remaining_buffs

	# Проверяем состояние ног (если они есть в body_parts)
	if unit.current_hp > 0 and u.body_parts.has("legs"):
		var legs: Dictionary = u.body_parts["legs"]
		var part_max_hp: int = maxi(1, int(legs.get("max_hp", 100)))
		var part_cur_hp: int = clampi(int(legs.get("hp", part_max_hp)), 0, part_max_hp)
		var pct: float = (float(part_cur_hp) / float(part_max_hp)) * 100.0
		if bool(legs.get("broken", false)) or part_cur_hp == 0:
			speed_mult *= 0.65
			log_callback.call("%s: ноги выведены из строя (0%%) — подвижность сильно падает!" % u.unit_name)
		elif pct < 50.0:
			speed_mult *= 0.85
			log_callback.call("%s: ноги серьёзно ранены (%.0f%%) — скорость снижена." % [u.unit_name, pct])

	return speed_mult
