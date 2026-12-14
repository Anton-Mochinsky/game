class_name UnitData
extends Resource

@export var unit_name: String = "Костяшка"               # Отображаемое имя юнита или формы
@export var is_player: bool = true                      # Принадлежит отряду игрока (false = враг)
@export var is_undead: bool = true                      # Нежить / костяной конструкт (true = нежить, false = живое/иное)
@export var is_monster: bool = false                    # Чудище / монстр (особые правила критических зон и конечностей)
@export var allow_headless: bool = true                 # Может ли существовать при 0 прочности головы (для нежити обычно true)
@export var can_survive_torso_zero: bool = false        # Исключение: может ли жить/держаться при 0 прочности корпуса
@export var tier: int = 1                               # Тир (уровень мощи) юнита
@export var evolution_stage: int = 1                    # Стадия эволюции (1 = базовая, 2+ = эволюция)
@export var faction: String = "ash_undead"              # Фракция (определяет окружение, лор и синергии)

# Базовые поля (совместимость со старыми скриптами и сохранениями)
@export var hp_per_unit: int = 30                       # Базовый запас здоровья на 1 бойца (ядро)
@export var use_body_parts_for_max_hp: bool = true      # Считать ли макс. ХП как ядро + сумма прочности частей тела
@export var atk_per_unit: int = 10                      # Базовая атака 1 бойца
@export var speed: int = 5                              # Базовая скорость / инициатива хода
@export var squad_count: int = 1                        # Количество бойцов в ячейке/полку
@export var cell_span: int = 1                          # Размер в клетках сетки 2x2 (1 = обычная, 2 = крупная)
@export var skills: Array[SkillData] = []               # Список способностей юнита

# Ресурсы и живучесть
@export var vitals: Dictionary = {
	"shield": 0,                                        # Щит сверх макс. ХП (впитывает урон первым)
	"hp_regen": 0.0,                                    # Регенерация ХП
	"resource_type": "death_energy",                    # Тип ресурса: "mana", "energy" или "death_energy"
	"resource": 0,                                      # Текущий запас ресурса
	"max_resource": 100,                                # Максимальный запас ресурса
	"resource_regen": 0.0,                              # Восстановление ресурса
}

# Боевые статы, психология и лут
@export var combat_stats: Dictionary = {
	"armor": 0,                                         # Броня (снижение входящего урона)
	"accuracy": 1.0,                                    # Точность (попадания, увороты, редкий крит по органам)
	"block_chance": 0.0,                                # Шанс блока щитом (0.0..1.0)
	"block_amount": 0,                                  # Величина блокируемого урона
	"evasion": 0.0,                                     # Шанс уклонения (0.0..1.0)
	"crit_chance": 0.10,                                # Базовый шанс крита (0.0..1.0)
	"crit_mult": 1.5,                                   # Множитель крита
	"crit_resist": 0.0,                                 # Сопротивление криту
	"morale": 50,                                       # Мораль / боевой дух
	"horror": 0,                                        # Ужас / стресс
	"degradation": 0.0,                                 # Деградация / износ
	"loot_mult": 1.0,                                   # Коэффициент лута
}

# Урон по типам и стихиям
@export var damage_by_type: Dictionary = {
	"crush": 0.0,                                       # Дробящий / сокрушение
	"slash": 0.0,                                       # Режущий
	"pierce": 0.0,                                      # Колющий
	"magic": 0.0,                                       # Магия
	"fire": 0.0,                                        # Огонь
	"ice": 0.0,                                         # Лёд
	"water": 0.0,                                       # Вода
	"air": 0.0,                                         # Воздух
	"earth": 0.0,                                       # Земля
	"poison": 0.0,                                      # Яд
	"death": 0.0,                                       # Смерть
	"life": 0.0,                                        # Жизнь
}

# Сопротивления по типам и стихиям (0.0 = нет, >0 = защита, <0 = уязвимость)
@export var resists: Dictionary = {
	"crush": 0.0,                                       # Резист к дробящему
	"slash": 0.0,                                       # Резист к режущему
	"pierce": 0.0,                                      # Резист к колющему
	"magic": 0.0,                                       # Резист к магии
	"fire": 0.0,                                        # Резист к огню
	"ice": 0.0,                                         # Резист ко льду
	"water": 0.0,                                       # Резист к воде
	"air": 0.0,                                         # Резист к воздуху
	"earth": 0.0,                                       # Резист к земле
	"poison": 0.0,                                      # Резист к яду
	"death": 0.0,                                       # Резист к смерти
	"life": 0.0,                                        # Резист к жизни
}

# Части тела: прочность, поломка при 0%, шанс крита по органу и стоимость восстановления
# Пороги прочности:
# 100% -> 1.0 (норма)
# 99..70% -> лёгкий штраф
# 70..50% -> средний штраф
# 50..20% -> сильный штраф
# 20..1% -> очень сильный штраф (ремонт в Оплоте дешевле, чем с 0%)
# 0% -> утрата/невозможность использования, восстановление дороже (через рецепт/пересборку)
@export var body_parts: Dictionary = {
	"head": {
		"hp": 20, "max_hp": 20, "broken": false,
		"organ_crit_chance": 0.02,                    # Редкий шанс критического удара по органу/глазам/мозгу
		"acc_99_70": 0.95,                              # Точность при 99..70% прочности головы
		"acc_70_50": 0.85,                              # Точность при 70..50%
		"acc_50_20": 0.65,                              # Точность при 50..20%
		"acc_20_1": 0.35,                               # Точность при 20..1%
		"acc_zero_undead": 0.05,                        # Точность нежити при 0% головы (почти в 0, но нежить ещё в строю)
		"repair_cost_mult": 1.0,                        # Базовая цена ремонта (1..99%)
		"zero_rebuild_cost_mult": 3.0,                  # Цена восстановления с 0% (по рецепту/пересборке)
	},
	"torso": {
		"hp": 40, "max_hp": 40, "broken": false,
		"organ_crit_chance": 0.05,                    # Редкий шанс поразить внутренний орган в корпусе
		"hp_99_70": 0.96,                               # Влияние состояния корпуса на порогах
		"hp_70_50": 0.88,
		"hp_50_20": 0.75,
		"hp_20_1": 0.55,
		"repair_cost_mult": 1.2,
		"zero_rebuild_cost_mult": 3.5,
	},
	"weapon_arm": {
		"hp": 20, "max_hp": 20, "broken": false,
		"atk_99_70": 0.94,                              # Урон при 99..70% прочности руки с оружием
		"atk_70_50": 0.80,                              # Урон при 70..50%
		"atk_50_20": 0.60,                              # Урон при 50..20%
		"atk_20_1": 0.35,                               # Урон при 20..1%
		"atk_zero": 0.10,                               # Урон при 0% (рука нерабочая / нужен рецепт на новую руку)
		"repair_cost_mult": 1.0,
		"zero_rebuild_cost_mult": 3.0,
	},
	"shield_arm": {
		"hp": 20, "max_hp": 20, "broken": false,
		"block_99_70": 0.90,                            # Эффективность блока при 99..70%
		"block_70_50": 0.72,                            # Эффективность блока при 70..50%
		"block_50_20": 0.45,                            # Эффективность блока при 50..20%
		"block_20_1": 0.20,                             # Эффективность блока при 20..1%
		"block_zero": 0.0,                              # При 0% блока нет совсем, пока не восстановишь руку
		"repair_cost_mult": 1.0,
		"zero_rebuild_cost_mult": 3.0,
	},
	"legs": {
		"count": 2,                                     # Число ног/лап (2 у человека, 8 у паука и т.д.)
		"broken_count": 0,                              # Сколько ног/лап выведено из строя / сломано
		"hp": 20, "max_hp": 20,
		"speed_99_70": 0.92,
		"speed_70_50": 0.78,
		"speed_50_20": 0.55,
		"speed_20_1": 0.30,
		"evasion_99_70": 0.94,
		"evasion_70_50": 0.80,
		"evasion_50_20": 0.55,
		"evasion_20_1": 0.25,
		"repair_cost_mult": 1.0,
		"zero_rebuild_cost_mult": 2.8,
	},
}

# Шкалы боли (для живых) и разрушения (для нежити / конструкций)
@export var strain_meter: Dictionary = {
	"pain": 0,                                          # Шкала боли (для живых существ)
	"destruction": 0,                                   # Шкала разрушения (для нежити / конструкций)
	"max_strain": 100,                                  # Предел шкалы боли / разрушения
	"strain_per_part_dmg": 0.5,                         # Насколько урон по части тела двигает боль/разрушение
}

# Материалы сборки, экипировка и модификаторы Оплота
@export var build_materials: Array[String] = ["old_bone"] # Материалы сборки (кости, сухожилия, железо и т.д.)
@export var equipped_set_id: String = ""                    # ID надетого комплекта брони
@export var fortress_mods: Array[Dictionary] = []           # Бонусы зданий Оплота

# Временные эффекты только на текущий бой (очищаются после боя)
var battle_buffs: Array[Dictionary] = []                    # Временные баффы/дебаффы боя

func get_parts_hp_sum() -> int:
	var sum_hp: int = 0
	for part_key in body_parts.keys():
		var p = body_parts[part_key]
		if typeof(p) == TYPE_DICTIONARY:
			var p_max: int = maxi(0, int(p.get("max_hp", 0)))
			var p_cur: int = clampi(int(p.get("hp", p_max)), 0, p_max)
			sum_hp += p_cur
	return sum_hp

func get_parts_max_hp_sum() -> int:
	var sum_max: int = 0
	for part_key in body_parts.keys():
		var p = body_parts[part_key]
		if typeof(p) == TYPE_DICTIONARY:
			sum_max += maxi(0, int(p.get("max_hp", 0)))
	return sum_max

func get_max_hp() -> int:
	var cnt: int = maxi(1, squad_count)
	if not use_body_parts_for_max_hp:
		return maxi(1, hp_per_unit * cnt)
	return maxi(1, (hp_per_unit + get_parts_max_hp_sum()) * cnt)

func clear_battle_buffs() -> void:
	battle_buffs.clear()

# Возвращает множитель по 5 порогам: 100%, 99-70%, 70-50%, 50-20%, 20-1%
func get_threshold_mult(part: Dictionary, m_99_70: float, m_70_50: float, m_50_20: float, m_20_1: float) -> float:
	var max_p: float = maxf(1.0, float(part.get("max_hp", 1)))
	var cur_p: float = clampf(float(part.get("hp", max_p)), 0.0, max_p)
	if cur_p <= 0.0:
		return 0.0
	var ratio: float = cur_p / max_p
	if ratio >= 0.999:
		return 1.0
	if ratio >= 0.70:
		return m_99_70
	if ratio >= 0.50:
		return m_70_50
	if ratio >= 0.20:
		return m_50_20
	return m_20_1

func get_leg_speed_multiplier() -> float:
	var legs_info: Dictionary = body_parts.get("legs", {})
	var total_legs: int = int(legs_info.get("count", 0))
	if total_legs <= 0:
		return 1.0
	var broken_legs: int = clampi(int(legs_info.get("broken_count", 0)), 0, total_legs)
	var ratio_lost: float = float(broken_legs) / float(total_legs)
	# У человека (2 ноги) потеря 1 ноги сильно режет скорость; у 8-лапого — мягкий штраф (~10% за ногу)
	if total_legs <= 2:
		return clampf(1.0 - ratio_lost * 0.80, 0.20, 1.0)
	var per_leg_loss: float = 0.10 if total_legs >= 6 else (0.80 / float(total_legs))
	return clampf(1.0 - float(broken_legs) * per_leg_loss, 0.10, 1.0)

func get_attack_part_multiplier() -> float:
	var arm: Dictionary = body_parts.get("weapon_arm", {})
	if bool(arm.get("broken", false)) or int(arm.get("hp", 1)) <= 0:
		return float(arm.get("atk_zero", 0.10))
	return get_threshold_mult(
		arm,
		float(arm.get("atk_99_70", 0.94)),
		float(arm.get("atk_70_50", 0.80)),
		float(arm.get("atk_50_20", 0.60)),
		float(arm.get("atk_20_1", 0.35))
	)

func get_block_part_multiplier() -> float:
	var sh_arm: Dictionary = body_parts.get("shield_arm", {})
	if bool(sh_arm.get("broken", false)) or int(sh_arm.get("hp", 1)) <= 0:
		return float(sh_arm.get("block_zero", 0.0))
	return get_threshold_mult(
		sh_arm,
		float(sh_arm.get("block_99_70", 0.90)),
		float(sh_arm.get("block_70_50", 0.72)),
		float(sh_arm.get("block_50_20", 0.45)),
		float(sh_arm.get("block_20_1", 0.20))
	)

func get_accuracy_part_multiplier() -> float:
	var head: Dictionary = body_parts.get("head", {})
	if bool(head.get("broken", false)) or int(head.get("hp", 1)) <= 0:
		if is_undead and allow_headless:
			return float(head.get("acc_zero_undead", 0.05))
		return 0.0
	return get_threshold_mult(
		head,
		float(head.get("acc_99_70", 0.95)),
		float(head.get("acc_70_50", 0.85)),
		float(head.get("acc_50_20", 0.65)),
		float(head.get("acc_20_1", 0.35))
	)
