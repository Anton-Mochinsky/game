class_name UnitNode
extends Node2D

signal unit_clicked(unit_node: UnitNode)
signal unit_right_clicked(unit_node: UnitNode) # Правый клик для открытия окна осмотра бойца/отряда

@onready var visual_box: ColorRect = $VisualBox # Визуальный бокс/заглушка бойца
@onready var highlight_frame: ColorRect = $HighlightFrame # Рамка подсветки бойца
@onready var info_label: Label = $InfoLabel # Подпись имени и HP бойца
@onready var click_area: Button = $Button if has_node("Button") else $ClickArea # Интерактивная область кликов

var data: UnitData # Ресурс данных бойца или отряда
var grid_row: int = 0   # 0 = передний ряд (ближе к центру), 1 = задний ряд
var grid_slot: int = 0  # 0 = верхний слот, 1 = нижний слот

var max_hp: int = 30 # Максимальное здоровье бойца или всего отряда
var current_hp: int = 30 # Текущее здоровье бойца или всего отряда

func _ready() -> void:
	if click_area != null:
		if not click_area.pressed.is_connected(_on_clicked):
			click_area.pressed.connect(_on_clicked)
		if not click_area.gui_input.is_connected(_on_click_area_gui_input):
			click_area.gui_input.connect(_on_click_area_gui_input)

func setup(unit_data: UnitData, row: int, slot: int) -> void:
	data = unit_data
	grid_row = row
	grid_slot = slot

	max_hp = data.hp_per_unit * data.squad_count
	current_hp = max_hp

	# Красим заглушку: сине-фиолетовый для своих, красно-коричневый для врагов
	if data.is_player:
		visual_box.color = Color(0.25, 0.45, 0.65)
	else:
		visual_box.color = Color(0.65, 0.25, 0.25)

	# Если это крупный юнит на несколько клеток, масштабируем визуал
	if data.cell_span > 1:
		visual_box.scale = Vector2(1.3, 1.3)

	update_ui()

func get_alive_count() -> int:
	if current_hp <= 0:
		return 0
	return int(ceil(float(current_hp) / float(data.hp_per_unit)))

func get_total_attack() -> int:
	# Урон отряда зависит от числа оставшихся бойцов
	return get_alive_count() * data.atk_per_unit

func take_damage(amount: int) -> void:
	current_hp = max(0, current_hp - amount)
	update_ui()

	# Короткая вспышка при получении урона
	var tween = create_tween()
	tween.tween_property(visual_box, "modulate", Color.RED, 0.08)
	tween.tween_property(visual_box, "modulate", Color.WHITE, 0.12)

	if current_hp <= 0:
		die()

func die() -> void:
	visible = false

func set_highlighted(active: bool, color: Color = Color(0.2, 0.9, 1.0, 0.8)) -> void:
	if highlight_frame != null:
		highlight_frame.visible = active
		highlight_frame.color = color

func update_ui() -> void:
	if data == null or info_label == null:
		return
	var alive = get_alive_count()
	if data.squad_count > 1:
		info_label.text = "%s (x%d)\nHP: %d/%d" % [data.unit_name, alive, current_hp, max_hp]
	else:
		info_label.text = "%s\nHP: %d/%d" % [data.unit_name, current_hp, max_hp]

func _on_clicked() -> void:
	unit_clicked.emit(self)

func _on_click_area_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			unit_right_clicked.emit(self)
			if click_area != null:
				click_area.accept_event()
