extends Control

@onready var resources_label: Label = $MarginContainer/VBoxContainer/ResourcesLabel
@onready var squad_label: Label = $MarginContainer/VBoxContainer/SquadLabel
@onready var battle_button: Button = $MarginContainer/VBoxContainer/BattleButton

func _ready() -> void:
	battle_button.pressed.connect(_on_battle_pressed)
	_refresh_ui()

func _refresh_ui() -> void:
	var names: Array[String] = []
	for unit in GameState.player_squad:
		if unit != null:
			names.append(unit.unit_name)
	squad_label.text = "Основной отряд: " + (", ".join(names) if not names.is_empty() else "пусто")

func _on_battle_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/BattleScene.tscn")
