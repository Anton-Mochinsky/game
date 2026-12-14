class_name SkillUpgradeManager
extends RefCounted

# Гибкий конфиг веток прокачки — легко добавлять, убирать или менять шаги и цены
static func get_upgrade_branches() -> Array[Dictionary]:
	return [
		{
			"id": "damage",
			"label": "+Урон (+12% вилки)",
			"cost_sp": 1,
		},
		{
			"id": "accuracy",
			"label": "+Точность / Кучность",
			"cost_sp": 1,
		},
		{
			"id": "crit_chance",
			"label": "+Шанс крита (+6%)",
			"cost_sp": 1,
		},
		{
			"id": "crit_mult",
			"label": "+Крит. урон (+0.20x)",
			"cost_sp": 1,
		},
		{
			"id": "tactical",
			"label": "+Тактика (сдвиг / охват)",
			"cost_sp": 1,
		},
	]

static func ensure_skill_meta(skill: SkillData) -> void:
	if skill == null:
		return
	if not skill.custom_params.has("upgrade_levels"):
		skill.custom_params["upgrade_levels"] = {}
	if not skill.custom_params.has("bonus_crit_chance"):
		skill.custom_params["bonus_crit_chance"] = 0.0
	if not skill.custom_params.has("bonus_crit_mult"):
		skill.custom_params["bonus_crit_mult"] = 0.0
	if not skill.custom_params.has("latent_element"):
		skill.custom_params["latent_element"] = _guess_default_latent_element(skill)
	if not skill.custom_params.has("awakened"):
		skill.custom_params["awakened"] = false
	if not skill.custom_params.has("awakened_chance"):
		skill.custom_params["awakened_chance"] = 0.0

static func _guess_default_latent_element(skill: SkillData) -> String:
	match skill.damage_type:
		SkillData.DamageType.SLASH:
			return "Яд трупной гнили"
		SkillData.DamageType.CRUSH:
			return "Раскол брони"
		SkillData.DamageType.FIRE:
			return "Тлеющий пепел"
		SkillData.DamageType.SOUL_BURN:
			return "Жатва душ"
	return "Скрытая порча"

static func _trigger_save() -> void:
	var main_loop := Engine.get_main_loop()
	if main_loop == null or main_loop.root == null:
		return
	var gs: Node = main_loop.root.get_node_or_null("GameState")
	if gs != null:
		SaveManager.save_game(gs)

static func apply_stat_upgrade(unit: UnitData, skill: SkillData, branch_id: String) -> bool:
	if unit == null or skill == null:
		return false
	ensure_skill_meta(skill)

	var prog: Dictionary = GameState.ensure_unit_progress(unit)
	var sp: int = int(prog.get("skill_points", 0))
	if sp < 1:
		return false

	var levels: Dictionary = skill.custom_params["upgrade_levels"]
	var cur_lvl: int = int(levels.get(branch_id, 0))

	match branch_id:
		"damage":
			var r: Vector2 = skill.get_damage_range()
			skill.min_damage_mult = snappedf(r.x * 1.12, 0.01)
			skill.max_damage_mult = snappedf(r.y * 1.12, 0.01)
			skill.damage_multiplier = snappedf(skill.damage_multiplier * 1.12, 0.01)
		"accuracy":
			skill.base_hit_chance = minf(1.0, snappedf(skill.base_hit_chance + 0.06, 0.01))
			skill.precision_floor_bonus = snappedf(skill.precision_floor_bonus + 0.05, 0.01)
		"crit_chance":
			skill.custom_params["bonus_crit_chance"] = snappedf(float(skill.custom_params["bonus_crit_chance"]) + 0.06, 0.01)
		"crit_mult":
			skill.custom_params["bonus_crit_mult"] = snappedf(float(skill.custom_params["bonus_crit_mult"]) + 0.20, 0.01)
		"tactical":
			if skill.swap_chance > 0.0:
				skill.swap_chance = minf(0.95, snappedf(skill.swap_chance + 0.10, 0.01))
			elif skill.max_hits_per_group > 1:
				skill.max_hits_per_group += 2
			else:
				skill.swap_chance = 0.20
		_:
			return false

	levels[branch_id] = cur_lvl + 1
	prog["skill_points"] = sp - 1
	_trigger_save()
	return true

static func awaken_or_boost_element(skill: SkillData) -> bool:
	if skill == null:
		return false
	ensure_skill_meta(skill)

	var shards: int = int(GameState.resources.get("awakening_shards", 0))
	var bones: int = int(GameState.resources.get("bones", 0))
	if shards < 1 or bones < 5:
		return false

	GameState.resources["awakening_shards"] = shards - 1
	GameState.resources["bones"] = bones - 5

	var was_awakened: bool = bool(skill.custom_params.get("awakened", false))
	if not was_awakened:
		skill.custom_params["awakened"] = true
		skill.custom_params["awakened_chance"] = 0.30
	else:
		var cur_ch: float = float(skill.custom_params.get("awakened_chance", 0.30))
		skill.custom_params["awakened_chance"] = minf(0.90, snappedf(cur_ch + 0.15, 0.01))

	_trigger_save()
	return true

static func build_skill_upgrade_summary(skill: SkillData) -> String:
	ensure_skill_meta(skill)
	var r: Vector2 = skill.get_damage_range()
	var bonus_cc: int = int(round(float(skill.custom_params.get("bonus_crit_chance", 0.0)) * 100.0))
	var bonus_cm: float = float(skill.custom_params.get("bonus_crit_mult", 0.0))
	var hit_pct: int = int(round(skill.base_hit_chance * 100.0))
	var latent_name: String = str(skill.custom_params.get("latent_element", ""))
	var is_aw: bool = bool(skill.custom_params.get("awakened", false))
	var aw_pct: int = int(round(float(skill.custom_params.get("awakened_chance", 0.0)) * 100.0))

	var aw_text := "[Пробуждено: %s — %d%%]" % [latent_name, aw_pct] if is_aw else "[Скрытый элемент: %s (спит)]" % latent_name
	return "%s | Множ: %.2f–%.2f | Метк: %d%% (+%.2f дно) | Крит: +%d%% / +%.2fx | Сдвиг: %d%% | %s" % [
		skill.skill_name,
		r.x,
		r.y,
		hit_pct,
		skill.precision_floor_bonus,
		bonus_cc,
		bonus_cm,
		int(round(skill.swap_chance * 100.0)),
		aw_text,
	]
