class_name SkillData
extends Resource

enum TargetType {
	SINGLE,      # Одна цель (любая доступная)
	FRONT_ROW,   # Весь передний ряд (2 клетки)
	BACK_ROW,    # Весь задний ряд (2 клетки)
	COLUMN,      # Колонна (передняя + задняя клетка в одной линии)
	ALL_2X2      # Весь квадрат врага (все 4 клетки)
}

@export var skill_name: String = "Удар кости"
@export var damage_multiplier: float = 1.0
@export var target_type: TargetType = TargetType.SINGLE
@export_multiline var description: String = "Базовая атака."
