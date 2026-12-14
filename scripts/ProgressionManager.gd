class_name ProgressionManager
extends RefCounted

# Конфиг ценности действий в XP (можно крутить под баланс без правки логики)
const XP_SINGLE_TARGET_PER_10_DMG: float = 1.0
const XP_AOE_TARGET_PER_10_DMG: float = 0.65
const XP_BLOCK_PER_8_DMG: float = 1.0
const XP_HEAL_PER_7_HP: float = 1.0
const XP_BUFF_BONUS_PER_10_DMG: float = 1.1
const XP_KILL_BONUS: float = 5.0

static var _id_counter: int = 0

static func ensure_unique_unit_id(unit: UnitData) -> String:
	if unit == null:
		return ""
	if unit.has_meta("unique_unit_id"):
		var existing := str(unit.get_meta("unique_unit_id"))
		if existing != "":
			return existing
	_id_counter += 1
	var prefix := unit.unit_name.strip_edges().to_lower().replace(" ", "_")
	if prefix == "":
		prefix = "unit"
	var new_id := "%s_%03d" % [prefix, _id_counter]
	unit.set_meta("unique_unit_id", new_id)
	return new_id

static func get_xp_for_next_level(level: int) -> int:
	var lvl: int = max(1, level)
	# Скалирование вверх: ур.1->2 = 50, ур.2->3 = 85, ур.3->4 = 130, ур.4->5 = 185...
	return int(round(50.0 + float(lvl - 1) * 35.0 + pow(float(lvl - 1), 2.0) * 5.0))

static func ensure_progress_entry(progress_map: Dictionary, unit_id: String, unit_name: String = "") -> Dictionary:
	if not progress_map.has(unit_id):
		progress_map[unit_id] = {
			"unit_name": unit_name,
			"level": 1,
			"xp": 0,
			"skill_points": 1, # Стартовое очко для первой кастомизации
		}
	elif unit_name != "":
		progress_map[unit_id]["unit_name"] = unit_name
	return progress_map[unit_id]

static func add_xp_and_level_up(entry: Dictionary, xp_gained: int) -> Dictionary:
	var gained: int = max(0, xp_gained)
	var level: int = int(entry.get("level", 1))
	var xp: int = int(entry.get("xp", 0)) + gained
	var skill_points: int = int(entry.get("skill_points", 0))
	var levels_gained: int = 0

	var needed: int = get_xp_for_next_level(level)
	while xp >= needed:
		xp -= needed
		level += 1
		levels_gained += 1
		skill_points += 1
		needed = get_xp_for_next_level(level)

	entry["level"] = level
	entry["xp"] = xp
	entry["skill_points"] = skill_points

	return {
		"xp_gained": gained,
		"levels_gained": levels_gained,
		"next_level_xp": needed,
	}

# Считает вклад каждого бойца по данным BattleStatsTracker
# Возвращает словарь { unit_id: {"xp": int, "breakdown": String} }
static func calculate_xp_by_contribution(all_units: Array[UnitNode], stats_tracker: BattleStatsTracker) -> Dictionary:
	var raw_xp: Dictionary = {}
	var notes_by_id: Dictionary = {}

	# Сначала привяжем метрики из stats_tracker к уникальным ID живых/участвовавших UnitNode
	var node_by_instance_id: Dictionary = {}
	for u in all_units:
		if u == null or u.data == null:
			continue
		var uid := ensure_unique_unit_id(u.data)
		node_by_instance_id[u.get_instance_id()] = uid
		if not raw_xp.has(uid):
			raw_xp[uid] = 0.0
			notes_by_id[uid] = []

	if stats_tracker == null:
		var out_empty: Dictionary = {}
		for uid in raw_xp.keys():
			out_empty[uid] = {"xp": 0, "breakdown": "нет данных боя"}
		return out_empty

	# 1. Прямой урон, блок, лечение и килы из units_stats
	for tracked_id in stats_tracker.units_stats.keys():
		var s: Dictionary = stats_tracker.units_stats[tracked_id]
		if not bool(s.get("is_player", false)):
			continue
		var uid := str(s.get("unit_id", ""))
		if uid == "" or not raw_xp.has(uid):
			continue

		var dmg_dealt: float = float(s.get("damage_dealt", 0))
		var kills: int = int(s.get("kills", 0))
		var blocks: float = float(s.get("blocks_absorbed", s.get("block_total", 0)))
		var healing: float = float(s.get("healing_done", s.get("healing_total", 0)))

		# Если у способности в статистике есть примечание об AoE / 3 клетках — даём мягкий коэффициент
		var is_aoe_heavy: bool = false
		var skills_dict: Dictionary = s.get("skills", {})
		for sk_name in skills_dict.keys():
			var n_low := str(sk_name).to_lower()
			if "косы" in n_low or "залп" in n_low or "3 клет" in n_low or "ряд" in n_low or "2×2" in n_low:
				is_aoe_heavy = true
				break

		var dmg_rate := XP_AOE_TARGET_PER_10_DMG if is_aoe_heavy else XP_SINGLE_TARGET_PER_10_DMG
		var xp_dmg := (dmg_dealt / 10.0) * dmg_rate
		var xp_blk := (blocks / 8.0) * XP_BLOCK_PER_8_DMG
		var xp_heal := (healing / 7.0) * XP_HEAL_PER_7_HP
		var xp_kill := float(kills) * XP_KILL_BONUS

		var total_u: float = float(raw_xp[uid]) + xp_dmg + xp_blk + xp_heal + xp_kill
		raw_xp[uid] = total_u

		var parts: Array[String] = []
		if dmg_dealt > 0.0:
			parts.append("урон %.0f (%.1f XP)" % [dmg_dealt, xp_dmg])
		if blocks > 0.0:
			parts.append("блок %.0f (%.1f XP)" % [blocks, xp_blk])
		if healing > 0.0:
			parts.append("лечение %.0f (%.1f XP)" % [healing, xp_heal])
		if kills > 0:
			parts.append("килы %d (%.1f XP)" % [kills, xp_kill])
		notes_by_id[uid] = parts

	# 2. Вклад баффов саппорта: бонусный урон от баффа идёт автору баффа
	for tracked_id in stats_tracker.units_stats.keys():
		var s: Dictionary = stats_tracker.units_stats[tracked_id]
		var buff_contribs: Dictionary = s.get("buff_contributions", {})
		for b_key in buff_contribs.keys():
			var info: Dictionary = buff_contribs[b_key]
			var bonus_dmg: float = float(info.get("bonus_damage", 0))
			if bonus_dmg <= 0.0:
				continue
			var src_uid := str(info.get("source_unit_id", ""))
			if src_uid != "" and raw_xp.has(src_uid):
				var xp_buff := (bonus_dmg / 10.0) * XP_BUFF_BONUS_PER_10_DMG
				raw_xp[src_uid] = float(raw_xp[src_uid]) + xp_buff
				var arr: Array = notes_by_id[src_uid]
				arr.append("бафф +%.0f урона (%.1f XP)" % [bonus_dmg, xp_buff])

	# Финальное округление в конце боя
	var result: Dictionary = {}
	for uid in raw_xp.keys():
		var final_xp := int(round(float(raw_xp[uid])))
		var arr: Array = notes_by_id[uid]
		var desc := ", ".join(arr) if not arr.is_empty() else "минимальный вклад"
		result[uid] = {
			"xp": final_xp,
			"breakdown": desc,
		}
	return result

# outcome: "victory" | "retreat" | "wipe"
# surviving_unit_ids: актуально для "retreat" (кто реально ушёл живым)
static func apply_battle_outcome(
	outcome: String,
	all_units: Array[UnitNode],
	loot_data: Dictionary,
	stats_tracker: BattleStatsTracker,
	resources: Dictionary,
	progress_map: Dictionary,
	surviving_unit_ids: Array[String] = []
) -> Dictionary:
	var xp_map := calculate_xp_by_contribution(all_units, stats_tracker)
	var summary := {
		"outcome": outcome,
		"loot_added": {},
		"xp_granted": {},
		"level_ups": {},
	}

	if outcome == "wipe":
		# Полное уничтожение: 0 трофеев и 0 опыта
		return summary

	var survivor_set: Dictionary = {}
	for sid in surviving_unit_ids:
		survivor_set[sid] = true

	for u in all_units:
		if u == null or u.data == null or not u.data.is_player:
			continue
		var uid := ensure_unique_unit_id(u.data)
		var entry := ensure_progress_entry(progress_map, uid, u.data.unit_name)

		var eligible := false
		if outcome == "victory":
			eligible = (u.current_hp > 0)
		elif outcome == "retreat":
			eligible = survivor_set.has(uid) and (u.current_hp > 0)

		if eligible:
			var contrib_xp: int = int(xp_map.get(uid, {}).get("xp", 0))
			# Небольшой базовый опыт за участие при победе, чтобы активный саппорт/танк всегда чувствовал рост
			var participation_bonus: int = 5 if outcome == "victory" else 0
			var total_gain: int = max(1, contrib_xp + participation_bonus) if outcome == "victory" else contrib_xp
			var lvl_res := add_xp_and_level_up(entry, total_gain)
			summary["xp_granted"][uid] = {
				"xp": total_gain,
				"breakdown": str(xp_map.get(uid, {}).get("breakdown", "")),
			}
			if int(lvl_res["levels_gained"]) > 0:
				summary["level_ups"][uid] = int(lvl_res["levels_gained"])

	# Трофеи: при победе — весь лут; при отступлении — 50% (округление вниз) за сбежавших
	var loot_mult := 1.0 if outcome == "victory" else 0.5
	for key in ["bones", "dust", "meat_paste", "intact_bodies", "awakening_shards"]:
		var raw_val: int = int(loot_data.get(key, 0))
		var gained_item: int = int(floor(float(raw_val) * loot_mult))
		if gained_item > 0:
			resources[key] = int(resources.get(key, 0)) + gained_item
			summary["loot_added"][key] = gained_item

	return summary
