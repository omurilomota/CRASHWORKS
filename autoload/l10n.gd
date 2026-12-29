extends Node
## Minimal EN / PT-BR strings for the interface.

const STRINGS: Dictionary = {
	"pt": {
		"hud_camera": "Câmera",
		"hud_sound_on": "Som",
		"hud_sound_off": "Mudo",
		"hud_pause": "Pausa",
		"hud_hint": "WASD / setas dirigir  ·  Espaço freio de mão  ·  R voltar à estrada  ·  C câmera  ·  Esc pausa",
		"intro_subtitle": "Um passeio sem pressa por estradas tranquilas.",
		"intro_prompt": "Clique, toque ou pressione uma tecla para dirigir",
		"cam_chase": "Câmera",
		"cam_wide": "Ampla",
		"cam_hood": "Capô",
		"touch_gas": "GAS",
		"touch_brake": "FREIO",
		"touch_hand": "MÃO",
		"pause_title": "PAUSA",
		"pause_continue": "Continuar",
		"pause_reset_road": "Voltar para a estrada",
		"pause_restart": "Recomeçar no início",
		"pause_restore": "Restaurar cenário",
		"pause_sound": "Som ligado",
		"pause_muted": "Som desligado",
		"pause_volume": "Volume",
		"pause_controls": "Controles",
		"pause_controls_text": "WASD / setas  —  dirigir\nEspaço  —  freio de mão\nR  —  voltar para a estrada\nC  —  alternar câmera\nF4  —  alternar clima\nM  —  silenciar\nEsc  —  pausar",
		"toast_camera": "Câmera: %s",
		"toast_reset": "De volta à estrada",
		"toast_restart": "De volta ao início",
		"toast_restored": "Cenário restaurado",
		"toast_muted": "Som desligado",
		"toast_unmuted": "Som ligado",
		"toast_atmosphere": "Atmosfera: %s",
		"atm_morning": "manhã",
		"atm_golden": "dourada",
		"atm_overcast": "nublado",
		"atm_dusk": "crepúsculo",
		"atm_night": "noite",
		"toast_weather": "Clima: %s",
		"weather_clear": "Limpo",
		"weather_rain": "Chuva",
		"weather_snow": "Neve",
	},
	"en": {
		"hud_camera": "Camera",
		"hud_sound_on": "Sound",
		"hud_sound_off": "Muted",
		"hud_pause": "Pause",
		"hud_hint": "WASD / arrows drive  ·  Space handbrake  ·  R back to road  ·  C camera  ·  Esc pause",
		"intro_subtitle": "An unhurried drive along quiet roads.",
		"intro_prompt": "Click, tap or press any key to drive",
		"cam_chase": "Camera",
		"cam_wide": "Wide",
		"cam_hood": "Hood",
		"touch_gas": "GAS",
		"touch_brake": "BRAKE",
		"touch_hand": "HAND",
		"pause_title": "PAUSED",
		"pause_continue": "Resume",
		"pause_reset_road": "Back to the road",
		"pause_restart": "Restart at the start",
		"pause_restore": "Restore scenery",
		"pause_sound": "Sound on",
		"pause_muted": "Sound off",
		"pause_volume": "Volume",
		"pause_controls": "Controls",
		"pause_controls_text": "WASD / arrows  —  drive\nSpace  —  handbrake\nR  —  back to the road\nC  —  cycle camera\nF4  —  cycle weather\nM  —  mute\nEsc  —  pause",
		"toast_camera": "Camera: %s",
		"toast_reset": "Back on the road",
		"toast_restart": "Back at the start",
		"toast_restored": "Scenery restored",
		"toast_muted": "Sound off",
		"toast_unmuted": "Sound on",
		"toast_atmosphere": "Atmosphere: %s",
		"atm_morning": "morning",
		"atm_golden": "golden",
		"atm_overcast": "overcast",
		"atm_dusk": "dusk",
		"atm_night": "night",
		"toast_weather": "Weather: %s",
		"weather_clear": "Clear",
		"weather_rain": "Rain",
		"weather_snow": "Snow",
	},
}

var lang: String = "en"


func _ready() -> void:
	lang = "pt" if OS.get_locale_language().to_lower().begins_with("pt") else "en"


func t(key: String) -> String:
	var table: Dictionary = STRINGS.get(lang, STRINGS["en"]) as Dictionary
	if table.has(key):
		return str(table[key])
	return str((STRINGS["en"] as Dictionary).get(key, key))
