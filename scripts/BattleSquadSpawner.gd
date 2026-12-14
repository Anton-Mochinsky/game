class_name BattleSquadSpawner
extends RefCounted

var unit_scene: PackedScene = null # Сцена UnitNode.tscn
var player_slots_node: Node2D = null # Контейнер слотов отряда игрока
var enemy_slots_node: Node2D = null # Контейнер слотов врагов
var stats_tracker: BattleStatsTracker = null # Трекер статистики боя

func setup(p_unit_scene: PackedScene, p_player_slots: Node2D, p_enemy_slots: Node2D, p_stats: BattleStatsTracker) -> void:
	unit_scene = p_unit_scene
	player_slots_node = p_player_slots
	enemy_slots_node = p_enemy_slots
	stats_tracker = p_stats

func spawn_player_squad(all_units: Array[UnitNode], on_left_click: Callable, on_right_click: Callable) -> void:
	var slot_coords: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)
	]
	for i in range(mini(GameState.player_squad.size(), slot_coords.size())):
		var unit_res: UnitData = GameState.player_squad[i]
		if unit_res != null:
			var coords: Vector2i = slot_coords[i]
			spawn_unit(unit_res, coords.x, coords.y, all_units, on_left_click, on_right_click)

func spawn_enemies(all_units: Array[UnitNode], on_left_click: Callable, on_right_click: Callable) -> void:
	var enemy_strike := _make_skill("Удар копьём", 1.0, SkillData.TargetType.SINGLE, SkillData.DamageType.CRUSH)
	var volley := _make_skill("Залп стрел", 0.8, SkillData.TargetType.BACK_ROW, SkillData.DamageType.SLASH)

	var e1 := _make_unit("Латник", false, 70, 12, 5, 1, [enemy_strike])
	var e2 := _make_unit("Ополчение крестьян", false, 8, 2, 3, 25, [enemy_strike])
	var e3 := _make_unit("Арбалетчик", false, 40, 15, 6, 1, [volley])

	spawn_unit(e1, 0, 0, all_units, on_left_click, on_right_click)
	spawn_unit(e2, 0, 1, all_units, on_left_click, on_right_click)
	spawn_unit(e3, 1, 0, all_units, on_left_click, on_right_click)

func spawn_unit(
	u_data: UnitData,
	row: int,
	slot: int,
	all_units: Array[UnitNode],
	on_left_click: Callable,
	on_right_click: Callable
) -> UnitNode:
	if unit_scene == null or u_data == null:
		return null
	var node: UnitNode = unit_scene.instantiate()
	var container := player_slots_node if u_data.is_player else enemy_slots_node
	var marker := container.get_node_or_null("Slot_%d_%d" % [row, slot])
	if marker == null:
		node.queue_free()
		return null

	marker.add_child(node)
	node.setup(u_data, row, slot)
	if not node.unit_clicked.is_connected(on_left_click):
		node.unit_clicked.connect(on_left_click)
	if not node.unit_right_clicked.is_connected(on_right_click):
		node.unit_right_clicked.connect(on_right_click)

	all_units.append(node)
	if stats_tracker != null:
		stats_tracker.register_unit(node)
	return node

func swap_units(primary_target: UnitNode, side_alive: Array[UnitNode], log_callback: Callable) -> void:
	if primary_target == null or not is_instance_valid(primary_target) or primary_target.data == null:
		return
	var candidates := side_alive.filter(func(u): return u != null and is_instance_valid(u) and u != primary_target and u.current_hp > 0)
	if candidates.is_empty():
		return

	var partner: UnitNode = candidates[0]
	for cand in candidates:
		if cand.grid_row == primary_target.grid_row or cand.grid_slot == primary_target.grid_slot:
			partner = cand
			break

	var row_a: int = primary_target.grid_row
	var slot_a: int = primary_target.grid_slot
	var row_b: int = partner.grid_row
	var slot_b: int = partner.grid_slot

	var container := player_slots_node if primary_target.data.is_player else enemy_slots_node
	var marker_a := container.get_node_or_null("Slot_%d_%d" % [row_a, slot_a])
	var marker_b := container.get_node_or_null("Slot_%d_%d" % [row_b, slot_b])
	if marker_a == null or marker_b == null:
		return

	primary_target.reparent(marker_b)
	partner.reparent(marker_a)
	primary_target.position = Vector2.ZERO
	partner.position = Vector2.ZERO
	primary_target.grid_row = row_b
	primary_target.grid_slot = slot_b
	partner.grid_row = row_a
	partner.grid_slot = slot_a

	var swap_note := "Обмен позициями: %s <-> %s." % [primary_target.data.unit_name, partner.data.unit_name]
	if stats_tracker != null:
		stats_tracker.record_mechanic_note(swap_note)
	log_callback.call(swap_note)

func _make_skill(s_name: String, mult: float, t_type: SkillData.TargetType, d_type: SkillData.DamageType) -> SkillData:
	var s := SkillData.new()
	s.skill_name = s_name
	s.damage_multiplier = mult
	s.target_type = t_type
	s.damage_type = d_type
	return s

func _make_unit(u_name: String, is_pl: bool, hp: int, atk: int, spd: int, count: int, sk: Array[SkillData]) -> UnitData:
	var u := UnitData.new()
	u.unit_name = u_name
	u.is_player = is_pl
	u.hp_per_unit = hp
	u.atk_per_unit = atk
	u.speed = spd
	u.squad_count = count
	u.skills = sk
	return u
