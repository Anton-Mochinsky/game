extends Node

const STARTER_TANK = preload("res://resources/units/shchitonoets.tres")
const STARTER_ARCHER = preload("res://resources/units/kosti_luchnik.tres")

var player_squad: Array[UnitData] = [null, null, null, null]

func _ready() -> void:
	player_squad[0] = STARTER_TANK
	player_squad[2] = STARTER_ARCHER
