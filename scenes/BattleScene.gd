extends Node2D

const UNIT_SCENE = preload("res://scenes/UnitNode.tscn")

@onready var player_slots_node: Node2D = $PlayerSlots
@onready var enemy_slots_node: Node2D = $EnemySlots
@onready var status_label: Label = $UI/BottomPanel/VBoxContainer/StatusLabel
@onready var skill_buttons_box: HBoxContainer = $UI/BottomPanel/VBoxContainer/SkillButtons

@export var test_unit: UnitData

var all_units: Array[UnitNode] = []
var turn_queue: Array[UnitNode] = []
var active_unit: UnitNode = null
var selected_skill: SkillData = null
var battle_over: bool = false

func _ready() -> void:
	_spawn_player_squad()
	_spawn_enemies()
	_start_next_turn()

# Создаём тестовый бой без ручного создания .tres файлов на старте
func _spawn_player_squad() -> void:
	
	var slot_coords: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(0, 1),
		Vector2i(1, 0),
		Vector2i(1, 1)
	]
	
	for i in range(GameState.player_squad.size()):
		var unit_res: UnitData = GameState.player_squad[i]
		if unit_res != null:
			var coords: Vector2i = slot_coords[i]
			_spawn_unit(unit_res, coords.x, coords.y)
	

	
func _spawn_enemies() -> void:	
	# Отряд врага (включая полк крестьян x20!)
	var enemy_strike = _make_skill("Удар копьём", 1.0, SkillData.TargetType.SINGLE)
	var volley = _make_skill("Залп стрел", 0.8, SkillData.TargetType.BACK_ROW)
	
	var e1 = _make_unit("Латник", false, 70, 12, 5, 1, [enemy_strike])
	var e2 = _make_unit("Ополчение крестьян", false, 8, 2, 3, 20, [enemy_strike]) # 20 чел. по 8 HP = 160 HP
	var e3 = _make_unit("Арбалетчик", false, 40, 15, 6, 1, [volley])
	
	_spawn_unit(e1, 0, 0) # Фронт-верх
	

func _make_skill(s_name: String, mult: float, t_type: SkillData.TargetType) -> SkillData:
	var s = SkillData.new()
	s.skill_name = s_name
	s.damage_multiplier = mult
	s.target_type = t_type
	return s

func _make_unit(u_name: String, is_pl: bool, hp: int, atk: int, spd: int, count: int, sk: Array[SkillData]) -> UnitData:
	var u = UnitData.new()
	u.unit_name = u_name
	u.is_player = is_pl
	u.hp_per_unit = hp
	u.atk_per_unit = atk
	u.speed = spd
	u.squad_count = count
	u.skills = sk
	return u

func _spawn_unit(u_data: UnitData, row: int, slot: int) -> void:
	var node: UnitNode = UNIT_SCENE.instantiate()
	var container = player_slots_node if u_data.is_player else enemy_slots_node
	var marker_name = "Slot_%d_%d" % [row, slot]
	var marker = container.get_node(marker_name)
	
	marker.add_child(node)
	node.setup(u_data, row, slot)
	node.unit_clicked.connect(_on_unit_clicked)
	all_units.append(node)

# --- ОЧЕРЕДЬ ХОДОВ ---
func _start_next_turn() -> void:
	if battle_over:
		return
		
	_clear_highlights()
	
	# Проверка победы/поражения
	var players_alive = all_units.filter(func(u): return u.data.is_player and u.current_hp > 0)
	var enemies_alive = all_units.filter(func(u): return not u.data.is_player and u.current_hp > 0)
	
	if enemies_alive.is_empty():
		battle_over = true
		status_label.text = "ПОБЕДА! Все враги повержены."
		_clear_skill_buttons()
		return
	elif players_alive.is_empty():
		battle_over = true
		status_label.text = "ПОРАЖЕНИЕ! Отряд уничтожен."
		_clear_skill_buttons()
		return
		
	# Если раунд кончился — формируем новую очередь по скорости
	turn_queue = turn_queue.filter(func(u): return u.current_hp > 0)
	if turn_queue.is_empty():
		turn_queue = all_units.filter(func(u): return u.current_hp > 0)
		turn_queue.sort_custom(func(a, b): return a.data.speed > b.data.speed)
		
	active_unit = turn_queue.pop_front()
	active_unit.set_highlighted(true, Color(0.2, 1.0, 0.4, 0.8)) # Зелёная рамка активного бойца
	
	if active_unit.data.is_player:
		status_label.text = "Ход: %s — выбери способность и цель" % active_unit.data.unit_name
		_build_skill_buttons(active_unit)
		if active_unit.data.skills.size() > 0:
			_select_skill(active_unit.data.skills[0])
	else:
		status_label.text = "Ход врага: %s..." % active_unit.data.unit_name
		_clear_skill_buttons()
		await get_tree().create_timer(0.8).timeout
		_execute_enemy_ai()

func _build_skill_buttons(unit: UnitNode) -> void:
	_clear_skill_buttons()
	for skill in unit.data.skills:
		var btn = Button.new()
		btn.text = skill.skill_name
		btn.custom_minimum_size = Vector2(200, 50)
		btn.pressed.connect(func(): _select_skill(skill))
		skill_buttons_box.add_child(btn)

func _clear_skill_buttons() -> void:
	for child in skill_buttons_box.get_children():
		child.queue_free()

func _select_skill(skill: SkillData) -> void:
	selected_skill = skill
	_clear_highlights()
	active_unit.set_highlighted(true, Color(0.2, 1.0, 0.4, 0.8))
	
	# Подсвечиваем допустимые цели на стороне врага
	var enemies = _get_alive_side(false)
	for enemy in enemies:
		if _is_valid_primary_target(enemy, skill):
			enemy.set_highlighted(true, Color(1.0, 0.3, 0.2, 0.85))

# Правило сетки 2x2: можно ли выбрать эту цель основной
func _is_valid_primary_target(target: UnitNode, skill: SkillData) -> bool:
	if target.data.is_player:
		return false
	# Для ближних атак по одиночной цели/фронту — нельзя бить тыл, если жив хоть один враг во фронте
	if skill.target_type in [SkillData.TargetType.SINGLE, SkillData.TargetType.FRONT_ROW]:
		var front_alive = _get_alive_side(false).filter(func(u): return u.grid_row == 0)
		if not front_alive.is_empty() and target.grid_row == 1:
			return false
	# Для удара строго по заднему ряду — подсвечиваем только тыл
	if skill.target_type == SkillData.TargetType.BACK_ROW:
		return target.grid_row == 1
	return true

# Собираем все цели, которые заденет AoE в сетке 2x2
func _get_affected_targets(primary: UnitNode, skill: SkillData) -> Array[UnitNode]:
	var side_units = _get_alive_side(primary.data.is_player)
	match skill.target_type:
		SkillData.TargetType.SINGLE:
			return [primary]
		SkillData.TargetType.FRONT_ROW:
			return side_units.filter(func(u): return u.grid_row == 0)
		SkillData.TargetType.BACK_ROW:
			return side_units.filter(func(u): return u.grid_row == 1)
		SkillData.TargetType.COLUMN:
			return side_units.filter(func(u): return u.grid_slot == primary.grid_slot)
		SkillData.TargetType.ALL_2X2:
			return side_units
	return [primary]

func _on_unit_clicked(clicked_unit: UnitNode) -> void:
	if battle_over or active_unit == null or not active_unit.data.is_player:
		return
	if selected_skill == null or not _is_valid_primary_target(clicked_unit, selected_skill):
		return
		
	var targets = _get_affected_targets(clicked_unit, selected_skill)
	var dmg = int(round(active_unit.get_total_attack() * selected_skill.damage_multiplier))
	
	for t in targets:
		t.take_damage(dmg)
		
	_start_next_turn()

func _execute_enemy_ai() -> void:
	if battle_over or active_unit == null:
		return
	var players = _get_alive_side(true)
	if players.is_empty():
		return
		
	var skill = active_unit.data.skills[0]
	# Враг старается бить передний ряд игрока, если он жив
	var front = players.filter(func(u): return u.grid_row == 0)
	var pool = front if not front.is_empty() else players
	var primary_target = pool.pick_random()
	
	var targets = _get_affected_targets(primary_target, skill)
	var dmg = int(round(active_unit.get_total_attack() * skill.damage_multiplier))
	
	for t in targets:
		t.take_damage(dmg)
		
	_start_next_turn()

func _get_alive_side(is_player_side: bool) -> Array[UnitNode]:
	return all_units.filter(func(u): return u.data.is_player == is_player_side and u.current_hp > 0)

func _clear_highlights() -> void:
	for u in all_units:
		u.set_highlighted(false)
