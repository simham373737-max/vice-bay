extends Node

## JSON persistence for VICE BAY at user://vice_bay_save.json (autoload: SaveManager).

const SAVE_PATH: String = "user://vice_bay_save.json"


func _ready() -> void:
	load_game()


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var raw: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed as Dictionary
	GameState.race_best_time = float(d.get("best_time", 0.0))
	GameState.graphics_preset = clampi(int(d.get("graphics_preset", GameState.GraphicsPreset.HIGH)), 0, 2)
	GameState.radio_enabled = bool(d.get("radio_enabled", true))
	GameState.camera_wide = bool(d.get("camera_wide", false))
	GameState.audio_muted = bool(d.get("audio_muted", false))


func save_game() -> void:
	var data: Dictionary = {
		"best_time": GameState.race_best_time,
		"graphics_preset": GameState.graphics_preset,
		"radio_enabled": GameState.radio_enabled,
		"camera_wide": GameState.camera_wide,
		"audio_muted": GameState.audio_muted,
	}
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func reset_save() -> void:
	GameState.race_best_time = 0.0
	GameState.graphics_preset = GameState.GraphicsPreset.HIGH
	GameState.radio_enabled = true
	GameState.camera_wide = false
	GameState.audio_muted = false
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	GameState.preset_changed.emit(GameState.PRESET_NAMES[GameState.graphics_preset])
	GameState.post_notification("SAVE RESET")
