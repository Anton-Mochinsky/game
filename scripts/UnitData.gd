class_name UnitData
extends Resource

@export var unit_name: String = "Костяшка"
@export var is_player: bool = true
@export var tier: int = 1

# Характеристики ОДНОГО бойца в ячейке
@export var hp_per_unit: int = 30
@export var atk_per_unit: int = 10
@export var speed: int = 5

# Количество бойцов в ячейке:
# 1 для обычных монстров/героев, 20-150 для полков людей в поздней игре
@export var squad_count: int = 1

# Размер в клетках сетки 2x2 (1 для обычных, 2 для гигантов Тира 4-5)
@export var cell_span: int = 1

# Список способностей формы
@export var skills: Array[SkillData] = []
