class_name UnitNode
extends Node2D

signal unit_clicked(unit_node: UnitNode)

@onready var visual_box: ColorRect = $VisualBox
@onready var highlight_frame: ColorRect = $HighlightFrame
@onready var info_label: Label = $InfoLabel
@onready var click_area: Button = $Button if has_node("Button") else $ClickArea

var data: UnitData
var grid_row: int = 0   # 0 = передний ряд (ближе к центру), 1 = задний ряд
var grid_slot: int = 0  # 0 = верхний слот, 1 = нижний слот

var max_hp: int = 30
var current_hp: int = 30

func _ready() -> void:
	click_area.pressed.connect(_on_clicked)

func setup(unit_data: UnitData, row: int, slot: int) -> void:
	data = unit_data
	grid_row = row
	grid_slot = slot
	
	max_hp = data.hp_per_unit * data.squad_count
	current_hp = max_hp
	
	# Красим заглушку: сине-фиолетовый для нежити, красно-коричневый для людей
	if data.is_player:
		visual_box.color = Color(0.25, 0.45, 0.65)
	else:
		visual_box.color = Color(0.65, 0.25, 0.25)
		
	# Если это гигант на 2 клетки, делаем его визуально крупнее
	if data.cell_span > 1:
		visual_box.scale = Vector2(1.3, 1.3)
		
	update_ui()

func get_alive_count() -> int:
	if current_hp <= 0:
		return 0
	return int(ceil(float(current_hp) / float(data.hp_per_unit)))

func get_total_attack() -> int:
	# Урон полка пропорционален числу живых бойцов в нём!
	return get_alive_count() * data.atk_per_unit

func take_damage(amount: int) -> void:
	current_hp = max(0, current_hp - amount)
	update_ui()
	
	# Простая анимация отдачи при ударе
	var tween = create_tween()
	tween.tween_property(visual_box, "modulate", Color.RED, 0.08)
	tween.tween_property(visual_box, "modulate", Color.WHITE, 0.12)
	
	if current_hp <= 0:
		die()

func die() -> void:
	visible = false

func set_highlighted(active: bool, color: Color = Color(0.2, 0.9, 1.0, 0.8)) -> void:
	highlight_frame.visible = active
	highlight_frame.color = color

func update_ui() -> void:
	var alive = get_alive_count()
	if data.squad_count > 1:
		info_label.text = "%s (x%d)\nHP: %d/%d" % [data.unit_name, alive, current_hp, max_hp]
	else:
		info_label.text = "%s\nHP: %d/%d" % [data.unit_name, current_hp, max_hp]

func _on_clicked() -> void:
	unit_clicked.emit(self)
