class_name SaveManager
extends RefCounted

const SAVE_PATH := "user://deti_prakha_save.json"

static func save_game(game_state: Node) -> bool:
	if game_state == null:
		return false

	var squad_dump: Array = []
	for i in range(game_state.player_squad.size()):
		var u: UnitData = game_state.player_squad[i]
		if u == null:
			squad_dump.append(null)
			continue

		var uid: String = game_state.get_unit_id(u)
		var skills_dump: Array = []
		for sk in u.skills:
			if sk == null:
				continue
			skills_dump.append({
				"skill_name": sk.skill_name,
				"damage_multiplier": sk.damage_multiplier,
				"min_damage_mult": sk.min_damage_mult,
				"max_damage_mult": sk.max_damage_mult,
				"base_hit_chance": sk.base_hit_chance,
				"precision_floor_bonus": sk.precision_floor_bonus,
				"swap_chance": sk.swap_chance,
				"max_hits_per_group": sk.max_hits_per_group,
				"delayed_turns": sk.delayed_turns,
				"delayed_effect_id": sk.delayed_effect_id,
				"target_type": sk.target_type,
				"damage_type": sk.damage_type,
				"description": sk.description,
				"custom_params": sk.custom_params.duplicate(true),
			})

		squad_dump.append({
			"slot": i,
			"unique_unit_id": uid,
			"template_path": u.resource_path,
			"unit_name": u.unit_name,
			"hp_per_unit": u.hp_per_unit,
			"atk_per_unit": u.atk_per_unit,
			"speed": u.speed,
			"squad_count": u.squad_count,
			"skills": skills_dump,
		})

	var payload := {
		"version": 1,
		"resources": game_state.resources.duplicate(true),
		"unit_progress": game_state.unit_progress.duplicate(true),
		"player_squad": squad_dump,
	}

	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: не удалось открыть файл сохранения %s" % SAVE_PATH)
		return false

	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true

static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

static func load_game(game_state: Node) -> bool:
	if game_state == null or not has_save():
		return false

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return false

	var text := file.get_as_text()
	file.close()

	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveManager: повреждён формат файла сохранения.")
		return false

	var data: Dictionary = parsed
	if data.has("resources") and typeof(data["resources"]) == TYPE_DICTIONARY:
		for k in game_state.resources.keys():
			if data["resources"].has(k):
				game_state.resources[k] = int(data["resources"][k])

	if data.has("unit_progress") and typeof(data["unit_progress"]) == TYPE_DICTIONARY:
		game_state.unit_progress = data["unit_progress"].duplicate(true)

	if data.has("player_squad") and typeof(data["player_squad"]) == TYPE_ARRAY:
		var arr: Array = data["player_squad"]
		var new_squad: Array[UnitData] = [null, null, null, null]
		for i in range(mini(4, arr.size())):
			var entry = arr[i]
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = entry
			var unit := _rebuild_unit_from_save(d, game_state, i)
			if unit != null:
				new_squad[i] = unit
		game_state.player_squad = new_squad

	return true

static func _rebuild_unit_from_save(d: Dictionary, game_state: Node, slot_idx: int) -> UnitData:
	var unit: UnitData = null
	var tpl_path := str(d.get("template_path", ""))
	if tpl_path != "" and ResourceLoader.exists(tpl_path):
		var loaded := ResourceLoader.load(tpl_path)
		if loaded is UnitData:
			unit = (loaded as UnitData).duplicate(true)

	if unit == null:
		if slot_idx == 0 and game_state.STARTER_TANK != null:
			unit = game_state.STARTER_TANK.duplicate(true)
		elif slot_idx == 2 and game_state.STARTER_ARCHER != null:
			unit = game_state.STARTER_ARCHER.duplicate(true)
		else:
			unit = UnitData.new()

	unit.unit_name = str(d.get("unit_name", unit.unit_name))
	unit.hp_per_unit = int(d.get("hp_per_unit", unit.hp_per_unit))
	unit.atk_per_unit = int(d.get("atk_per_unit", unit.atk_per_unit))
	unit.speed = int(d.get("speed", unit.speed))
	unit.squad_count = int(d.get("squad_count", unit.squad_count))
	unit.is_player = true

	var uid := str(d.get("unique_unit_id", ""))
	if uid != "":
		unit.set_meta("unique_unit_id", uid)
	else:
		uid = ProgressionManager.ensure_unique_unit_id(unit)

	ProgressionManager.ensure_progress_entry(game_state.unit_progress, uid, unit.unit_name)

	if d.has("skills") and typeof(d["skills"]) == TYPE_ARRAY:
		var saved_skills: Array = d["skills"]
		var by_name: Dictionary = {}
		for existing_sk in unit.skills:
			if existing_sk != null:
				by_name[existing_sk.skill_name] = existing_sk

		var rebuilt_skills: Array[SkillData] = []
		for s_item in saved_skills:
			if typeof(s_item) != TYPE_DICTIONARY:
				continue
			var sd: Dictionary = s_item
			var s_name := str(sd.get("skill_name", ""))
			var sk: SkillData = by_name.get(s_name, null)
			if sk == null:
				sk = SkillData.new()
				sk.skill_name = s_name
			sk.damage_multiplier = float(sd.get("damage_multiplier", sk.damage_multiplier))
			sk.min_damage_mult = float(sd.get("min_damage_mult", sk.min_damage_mult))
			sk.max_damage_mult = float(sd.get("max_damage_mult", sk.max_damage_mult))
			sk.base_hit_chance = float(sd.get("base_hit_chance", sk.base_hit_chance))
			sk.precision_floor_bonus = float(sd.get("precision_floor_bonus", sk.precision_floor_bonus))
			sk.swap_chance = float(sd.get("swap_chance", sk.swap_chance))
			sk.max_hits_per_group = int(sd.get("max_hits_per_group", sk.max_hits_per_group))
			sk.delayed_turns = int(sd.get("delayed_turns", sk.delayed_turns))
			sk.delayed_effect_id = str(sd.get("delayed_effect_id", sk.delayed_effect_id))
			sk.target_type = int(sd.get("target_type", sk.target_type))
			sk.damage_type = int(sd.get("damage_type", sk.damage_type))
			sk.description = str(sd.get("description", sk.description))
			if sd.has("custom_params") and typeof(sd["custom_params"]) == TYPE_DICTIONARY:
				sk.custom_params = sd["custom_params"].duplicate(true)
			rebuilt_skills.append(sk)

		if not rebuilt_skills.is_empty():
			unit.skills = rebuilt_skills

	return unit
