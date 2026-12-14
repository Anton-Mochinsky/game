class_name SkillData
extends Resource

enum TargetType {
	SINGLE,        # Одна цель (любая доступная)
	FRONT_ROW,     # Весь передний ряд
	BACK_ROW,      # Весь задний ряд
	COLUMN,        # Колонна (передний + задний ряд в одной линии)
	ALL_2X2,       # Весь квадрат врага (все 4 клетки)
	THREE_CELLS    # 3 клетки из 2х2
}

enum DamageType {
	CRUSH,         # Дробящий / сокрушение
	SLASH,         # Режущий
	PIERCE,        # Колющий
	MAGIC,         # Магический урон
	FIRE,          # Огонь / прах
	ICE,           # Лёд / холод
	WATER,         # Вода
	AIR,           # Воздух / молния
	EARTH,         # Земля / камень
	POISON,        # Яд
	DEATH,         # Смерть / некротика
	LIFE,          # Жизнь / свет
	SOUL_BURN      # Выжигание души
}

enum BodyPartAimMode {
	FIXED_PART,      # Строго фиксированная часть тела
	RADIAL_CHOICE,   # Выбор части тела через радиальное меню на цели
	RANDOM_WEIGHTED  # Случайный выбор части тела по весам
}

enum AoeFocusMode {
	ALL_SQUARES,     # По всем задетым клеткам
	CROWD_FOCUS      # Фокус на крупные отряды; мелкие цели рядом получают меньше урона
}

@export var skill_name: String = "Удар кости"           # Название способности
@export var damage_multiplier: float = 1.0            # Базовый множитель урона способности

# Вилка разброса множителя (если max <= 0, берётся damage_multiplier)
@export var min_damage_mult: float = 0.0              # Нижняя граница разброса урона
@export var max_damage_mult: float = 0.0              # Верхняя граница разброса урона

@export var target_type: TargetType = TargetType.SINGLE # Тип охвата целей
@export var damage_type: DamageType = DamageType.CRUSH # Основной тип / стихия урона

# Прицеливание по частям тела и радиальное меню
@export var aim_mode: BodyPartAimMode = BodyPartAimMode.RADIAL_CHOICE # Режим выбора части тела
@export var fixed_body_part: String = ""              # Фиксированная зона при FIXED_PART
@export var radial_parts: Array[String] = [           # Части тела в радиальном меню на цели
	"head", "torso", "weapon_arm", "shield_arm", "legs"
]
@export var body_part_weights: Dictionary = {         # Веса случайного попадания по частям тела
	"head": 0.05,
	"torso": 0.45,
	"weapon_arm": 0.15,
	"shield_arm": 0.10,
	"legs": 0.25,
}
@export var organ_crit_bonus: float = 0.0             # Доп. шанс поразить орган

# Настройки AoE, отрядов и радиального затухания урона
@export var aoe_focus_mode: AoeFocusMode = AoeFocusMode.ALL_SQUARES # Режим распределения AoE
@export var crowd_focus_secondary_mult: float = 0.25  # Множитель урона по малым целям при CROWD_FOCUS
@export var falloff_by_ring: Array[float] = [         # Затухание урона по кольцам от центра (0 = центр)
	1.0, 0.80, 0.65, 0.45, 0.25
]
@export var split_damage_across_targets: bool = false # Делить ли общий пул урона между целями

# Попадание, охват отряда, смещение и отложенные эффекты
@export var max_hits_per_group: int = 1               # Макс. целей внутри одного слота/отряда за удар
@export var base_hit_chance: float = 0.9              # Базовый шанс попадания (0.0..1.0)
@export var precision_floor_bonus: float = 0.0        # Влияние точности на нижнюю границу урона
@export var swap_chance: float = 0.0                  # Шанс поменять позиции целей (0.0..1.0)
@export var delayed_turns: int = 0                    # Через сколько ходов сработает отложенный эффект
@export var delayed_effect_id: String = ""            # ID отложенного эффекта

# Базовый стихийный / статус-эффект и модификаторы статов (баффы / дебаффы)
@export var status_effect_id: String = ""             # Статус от атаки/стихии
@export var base_status_chance: float = 0.0           # Базовый шанс наложить статус (0.0..1.0)
@export var status_duration: int = 0                  # Длительность статуса в ходах
@export var stat_modifiers: Array[Dictionary] = []    # Модификаторы характеристик

# Свободный словарь под любые будущие параметры, прокачку или пробуждения
@export var custom_params: Dictionary = {}

@export_multiline var description: String = "Базовая атака."

func get_damage_range() -> Vector2:
	var base_m: float = damage_multiplier
	var lo: float = min_damage_mult if min_damage_mult > 0.0 else base_m * 0.85
	var hi: float = max_damage_mult if max_damage_mult > 0.0 else base_m * 1.15
	if lo > hi:
		var tmp: float = lo
		lo = hi
		hi = tmp
	return Vector2(lo, hi)

func get_ring_multiplier(ring_index: int) -> float:
	if falloff_by_ring.is_empty():
		return 1.0
	var idx: int = clampi(ring_index, 0, falloff_by_ring.size() - 1)
	return float(falloff_by_ring[idx])
