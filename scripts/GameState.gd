extends Node

const STARTER_TANK = preload("res://resources/units/bone_shieldbeare.tres")
const STARTER_ARCHER = preload("res://resources/units/kosti_luchnik.tres")

var player_squad: Array[UnitData] = [null, null, null, null]

var resources: Dictionary = {
	"bones": 10,
	"dust": 5,
	"meat_paste": 0,
	"intact_bodies": 0,
	"awakening_shards": 1,
}

# Ключ — уникальный unit_id бойца: {"unit_name": String, "level": int, "xp": int, "skill_points": int}
var unit_progress: Dictionary = {}

func _ready() -> void:
	if STARTER_TANK != null:
		player_squad[0] = _create_unique_unit_instance(STARTER_TANK)
	if STARTER_ARCHER != null:
		player_squad[2] = _create_unique_unit_instance(STARTER_ARCHER)

	# Если есть сохранение — восстанавливаем ресурсы, прогресс и отряд с прокачкой
	SaveManager.load_game(self)

func save_now() -> void:
	SaveManager.save_game(self)

func _create_unique_unit_instance(template: UnitData) -> UnitData:
	var copy: UnitData = template.duplicate(true)
	var uid := ProgressionManager.ensure_unique_unit_id(copy)
	ProgressionManager.ensure_progress_entry(unit_progress, uid, copy.unit_name)
	return copy

func get_unit_id(unit: UnitData) -> String:
	if unit == null:
		return ""
	var uid := ProgressionManager.ensure_unique_unit_id(unit)
	ProgressionManager.ensure_progress_entry(unit_progress, uid, unit.unit_name)
	return uid

func ensure_unit_progress(unit_or_id) -> Dictionary:
	if unit_or_id is UnitData:
		var uid := get_unit_id(unit_or_id)
		return ProgressionManager.ensure_progress_entry(unit_progress, uid, unit_or_id.unit_name)
	var key := str(unit_or_id)
	return ProgressionManager.ensure_progress_entry(unit_progress, key)

func apply_battle_outcome(
	outcome: String,
	all_units: Array[UnitNode],
	loot_data: Dictionary,
	stats_tracker: BattleStatsTracker,
	surviving_unit_ids: Array[String] = []
) -> Dictionary:
	var res := ProgressionManager.apply_battle_outcome(
		outcome,
		all_units,
		loot_data,
		stats_tracker,
		resources,
		unit_progress,
		surviving_unit_ids
	)
	SaveManager.save_game(self)
	return res

func get_resources_summary_text() -> String:
	return (
		"Ресурсы Оплота:\n"
		+ "• Кости: %d  |  Прах: %d  |  Мясная паста: %d  |  Целые тела: %d\n"
		+ "• Осколки пробуждения (редкие): %d"
	) % [
		int(resources.get("bones", 0)),
		int(resources.get("dust", 0)),
		int(resources.get("meat_paste", 0)),
		int(resources.get("intact_bodies", 0)),
		int(resources.get("awakening_shards", 0)),
	]
