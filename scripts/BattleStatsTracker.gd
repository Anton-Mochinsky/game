class_name BattleStatsTracker
extends RefCounted

# Легко добавляй, убирай или переключай ключи — трекер и UI подхватят их
var metric_flags: Dictionary = {
	"time_and_rounds": true,
	"side_kills": true,
	"side_damage": true,
	"side_healing": true,
	"side_block": true,
	"unit_skills": true,
	"unit_crits": true,
	"unit_hits": true,
	"unit_misses": true,
	"unit_blocks": true,
	"unit_dodges": true,
	"buff_bonus_damage": true,
	"anatomy_loot": true,
	"extra_mechanics": true,
}

# Гибкие настройки баланса и лута — можно менять на лету или вынести в конфиг
var tuning: Dictionary = {
	"crit_mult": 1.75,
	"default_crit_chance": 0.15,
	"test_crit_chance": 0.65,
	"blood_fear_turns": 2,
	"blood_fear_dmg_per_bleed": 4,
	"intact_body_bones": 4,
	"intact_body_dust": 1,
	"crush_meat_paste": 10,
	"crush_bones": 3,
	"fire_dust": 8,
	"fire_bones": 2,
}

var elapsed_seconds: float = 0.0
var rounds_count: int = 1
var is_running: bool = true

var units_stats: Dictionary = {}
var mechanics_log: Array[String] = []

func register_unit(unit: Node) -> void:
	var uid := unit.get_instance_id()
	if units_stats.has(uid):
		return
	var u_name := "Боец"
	var is_player := true
	if "data" in unit and unit.data != null:
		u_name = str(unit.data.unit_name)
		is_player = bool(unit.data.is_player)
	units_stats[uid] = {
		"unit_ref": unit,
		"name": u_name,
		"is_player": is_player,
		"kills": 0,
		"damage_dealt": 0,
		"healing_done": 0,
		"blocked_damage": 0,
		"hits": 0,
		"crits": 0,
		"misses": 0,
		"blocks": 0,
		"dodges": 0,
		"buff_bonus_damage": 0,
		"skills": {},
		"buff_contributions": {},
		"damage_received_by_type": {},
		"killing_blow_type": -1,
		"is_dead": false,
	}

func tick(delta: float) -> void:
	if is_running:
		elapsed_seconds += delta

func on_new_round(new_round_number: int) -> void:
	rounds_count = max(1, new_round_number)

func stop() -> void:
	is_running = false

func record_mechanic_note(note: String) -> void:
	mechanics_log.append(note)

func record_skill_use(attacker: Node, skill_name: String) -> void:
	if attacker == null:
		return
	register_unit(attacker)
	var s: Dictionary = units_stats[attacker.get_instance_id()]
	if not s["skills"].has(skill_name):
		s["skills"][skill_name] = {"uses": 0, "damage": 0}
	s["skills"][skill_name]["uses"] += 1

func record_attack_result(
	attacker: Node,
	target: Node,
	skill_name: String,
	damage: int,
	is_hit: bool = true,
	is_crit: bool = false,
	is_miss: bool = false,
	blocked: int = 0,
	is_block: bool = false,
	is_dodge: bool = false,
	target_died: bool = false,
	buff_bonus_dmg: int = 0,
	buff_source: Node = null,
	buff_name: String = "",
	damage_type: int = SkillData.DamageType.CRUSH
) -> void:
	if attacker != null:
		register_unit(attacker)
	if target != null:
		register_unit(target)
	if buff_source != null:
		register_unit(buff_source)

	var atk_stats: Dictionary = units_stats[attacker.get_instance_id()] if attacker != null else {}
	var tgt_stats: Dictionary = units_stats[target.get_instance_id()] if target != null else {}

	if not atk_stats.is_empty():
		if not atk_stats["skills"].has(skill_name):
			atk_stats["skills"][skill_name] = {"uses": 0, "damage": 0}
		if is_hit:
			atk_stats["hits"] += 1
		if is_crit:
			atk_stats["crits"] += 1
		if is_miss:
			atk_stats["misses"] += 1
		if damage > 0:
			atk_stats["damage_dealt"] += damage
			atk_stats["skills"][skill_name]["damage"] += damage
		if target_died:
			atk_stats["kills"] += 1
		if buff_bonus_dmg > 0:
			atk_stats["buff_bonus_damage"] += buff_bonus_dmg
			var key := "%s|%s" % [str(buff_source.get_instance_id() if buff_source != null else 0), buff_name]
			var src_label := str(buff_source.data.unit_name) if (buff_source != null and "data" in buff_source and buff_source.data != null) else "Источник"
			if not atk_stats["buff_contributions"].has(key):
				atk_stats["buff_contributions"][key] = {
					"source_name": src_label,
					"buff_name": buff_name if buff_name != "" else "Бафф",
					"bonus_damage": 0,
				}
			atk_stats["buff_contributions"][key]["bonus_damage"] += buff_bonus_dmg

	if not tgt_stats.is_empty():
		if is_block:
			tgt_stats["blocks"] += 1
		if is_dodge:
			tgt_stats["dodges"] += 1
		if blocked > 0:
			tgt_stats["blocked_damage"] += blocked
		if damage > 0:
			var by_type: Dictionary = tgt_stats["damage_received_by_type"]
			by_type[damage_type] = int(by_type.get(damage_type, 0)) + damage
		if target_died:
			tgt_stats["is_dead"] = true
			tgt_stats["killing_blow_type"] = damage_type

func get_side_summary(is_player_side: bool) -> Dictionary:
	var summary := {
		"kills": 0,
		"damage": 0,
		"healing": 0,
		"block": 0,
	}
	for uid in units_stats.keys():
		var s: Dictionary = units_stats[uid]
		if bool(s["is_player"]) == is_player_side:
			summary["kills"] += int(s["kills"])
			summary["damage"] += int(s["damage_dealt"])
			summary["healing"] += int(s["healing_done"])
			summary["block"] += int(s["blocked_damage"])
	return summary

func calculate_anatomical_loot(victory: bool) -> Dictionary:
	var result := {
		"bones": 0,
		"dust": 0,
		"meat_paste": 0,
		"intact_bodies": 0,
		"notes": [] as Array[String],
	}
	if not victory:
		result["notes"].append("Поражение: трофеи не собраны.")
		return result

	for uid in units_stats.keys():
		var s: Dictionary = units_stats[uid]
		if bool(s["is_player"]) or not bool(s["is_dead"]):
			continue

		var by_type: Dictionary = s["damage_received_by_type"]
		var total_dmg: int = 0
		for k in by_type.keys():
			total_dmg += int(by_type[k])

		var crush_dmg: int = int(by_type.get(SkillData.DamageType.CRUSH, 0))
		var soul_burn_dmg: int = int(by_type.get(SkillData.DamageType.SOUL_BURN, 0))
		var fire_dmg: int = int(by_type.get(SkillData.DamageType.FIRE, 0))
		var kill_type: int = int(s["killing_blow_type"])

		var crush_ratio: float = float(crush_dmg) / float(max(1, total_dmg))
		var soul_burn_ratio: float = float(soul_burn_dmg) / float(max(1, total_dmg))
		var fire_ratio: float = float(fire_dmg) / float(max(1, total_dmg))
		var u_name: String = str(s["name"])

		if kill_type == SkillData.DamageType.SOUL_BURN or soul_burn_ratio >= 0.5:
			var b_add: int = int(tuning.get("intact_body_bones", 4))
			var d_add: int = int(tuning.get("intact_body_dust", 1))
			result["intact_bodies"] += 1
			result["bones"] += b_add
			result["dust"] += d_add
			result["notes"].append("%s: душа выжжена — целое тело (+1), кости (+%d), прах (+%d)." % [u_name, b_add, d_add])
		elif crush_ratio >= 0.65 or kill_type == SkillData.DamageType.CRUSH:
			var mp_add: int = int(tuning.get("crush_meat_paste", 10))
			var b_add: int = int(tuning.get("crush_bones", 3))
			result["meat_paste"] += mp_add
			result["bones"] += b_add
			result["notes"].append("%s: сильное сокрушение — мясная паста (+%d), кости (+%d), тело испорчено." % [u_name, mp_add, b_add])
		elif fire_ratio >= 0.5 or kill_type == SkillData.DamageType.FIRE:
			var d_add: int = int(tuning.get("fire_dust", 8))
			var b_add: int = int(tuning.get("fire_bones", 2))
			result["dust"] += d_add
			result["bones"] += b_add
			result["notes"].append("%s: останки опалены — прах (+%d), кости (+%d)." % [u_name, d_add, b_add])
		else:
			result["bones"] += 6
			result["dust"] += 3
			result["meat_paste"] += 3
			result["notes"].append("%s: смешанный урон — кости (+6), прах (+3), мясная паста (+3)." % u_name)

	return result

func format_time() -> String:
	var total_sec := int(floor(elapsed_seconds))
	var mins := total_sec / 60
	var secs := total_sec % 60
	return "%02d:%02d (%.1f с)" % [mins, secs, elapsed_seconds]
