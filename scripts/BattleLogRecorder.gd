class_name BattleLogRecorder
extends RefCounted

const LOG_PATH := "res://battle_log.txt" # Путь к файлу лога для удобного разбора тестов

var ui_manager: BattleUIManager = null # Ссылка на UI-менеджер для вывода в экранный лог

func setup(p_ui_manager: BattleUIManager) -> void:
	ui_manager = p_ui_manager

func reset_log() -> void:
	# Перезаписываем файл в начале нового боя
	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_line("=== НОВЫЙ ТЕСТОВЫЙ БОЙ ===")
		f.close()

func write_line(msg: String) -> void:
	if ui_manager != null:
		ui_manager.push_log(msg)
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(LOG_PATH) else FileAccess.WRITE
	var f := FileAccess.open(LOG_PATH, mode)
	if f != null:
		if mode == FileAccess.READ_WRITE:
			f.seek_end() # Дописываем в конец без затирания предыдущих строк
		f.store_line(msg)
		f.close()
