class_name Strings
extends RefCounted
## Textos de la interfaz en español e inglés (Iteración 1: tabla mínima).
## Más adelante pasará a archivos de traducción de Godot.

static var lang: String = "es"

const T := {
	"es": {
		"clock": "%d Jul 1916 · %s",
		"pause": "Pausa", "speed1": "1x", "speed10": "10x", "speed60": "60x",
		"tray": "Reportes",
		"tab_unit": "Unidad", "tab_fronts": "Frentes", "tab_settings": "Ajustes",
		"orders": "Órdenes",
		"lvl_0": "Mapa", "lvl_1": "Batalla", "lvl_2": "Escaramuza",
		"set_joystick": "Joystick", "set_debug": "Depuración", "set_quality": "Calidad", "set_lang": "Idioma",
		"on": "sí", "off": "no",
		"pending_chip": "orden sin acuse",
		"chan_chip": "Canal: %s",
		"unit_chip": "%s · %s",
		"tray_new": "%d nuevos",
		"routine_group": "%d informes rutinarios",
		"routine_latest": "último: %s, %d hombres",
		"overview": "Vista general",
		"menu_for": "Orden para: %s",
		"channel": "Canal",
		"debug": "Debug",
		"soon": "próximamente",
		"sel_none": "Toca una unidad en el mapa",
		"strat_contact": "contacto hace %s",
		"tray_empty": "Sin reportes todavía.",
		"report_meta": "dato de %s · vía %s",
		"wire": "línea", "runner": "corredor",
		"holding": "en posición", "advancing": "avanzando", "retreating": "retirándose",
		"r_ack": "Acuse de orden: %s",
		"r_arrived": "Objetivo alcanzado",
		"r_sitrep": "Informe: %s, %d hombres",
		"r_casualties": "Bajas: %d. Quedan %d hombres",
		"r_line_cut": "Patrulla: la línea estaba cortada y fue reparada",
		"r_line_ok": "Patrulla: la línea está intacta",
		"o_advance": "avanzar", "o_hold": "mantener", "o_retreat": "retirarse",
		"btn_advance": "Avanzar", "btn_hold": "Mantener", "btn_retreat": "Retirar",
		"btn_wire": "Línea", "btn_runner": "Corredor",
		"btn_patrol": "Patrulla línea",
		"btn_debug_cut": "[dbg] Cortar línea 2",
		"card_known": "Último dato: %s, %d hombres",
		"card_contact": "Último contacto: hace %s",
		"card_age": "Dato de hace %s",
		"card_visible": "A la vista",
		"card_order_pending": "Orden «%s» enviada a las %s por %s: SIN ACUSE desde hace %s",
		"card_order_acked": "Orden «%s» enviada a las %s por %s: acusada",
		"card_no_order": "Sin órdenes enviadas",
		"ago_s": "%d s", "ago_m": "%d min", "ago_h": "%d h %d min",
		"lang": "EN",
		"hint": "Un dedo: mover · dos dedos: zoom/girar · toca un reporte para ir a su zona",
	},
	"en": {
		"clock": "%d Jul 1916 · %s",
		"pause": "Pause", "speed1": "1x", "speed10": "10x", "speed60": "60x",
		"tray": "Reports",
		"tab_unit": "Unit", "tab_fronts": "Fronts", "tab_settings": "Settings",
		"orders": "Orders",
		"lvl_0": "Map", "lvl_1": "Battle", "lvl_2": "Skirmish",
		"set_joystick": "Joystick", "set_debug": "Debug", "set_quality": "Quality", "set_lang": "Language",
		"on": "on", "off": "off",
		"pending_chip": "order unacknowledged",
		"chan_chip": "Channel: %s",
		"unit_chip": "%s · %s",
		"tray_new": "%d new",
		"routine_group": "%d routine reports",
		"routine_latest": "latest: %s, %d men",
		"overview": "Overview",
		"menu_for": "Order for: %s",
		"channel": "Channel",
		"debug": "Debug",
		"soon": "coming soon",
		"sel_none": "Tap a unit on the map",
		"strat_contact": "contact %s ago",
		"tray_empty": "No reports yet.",
		"report_meta": "data from %s · via %s",
		"wire": "wire", "runner": "runner",
		"holding": "holding", "advancing": "advancing", "retreating": "retreating",
		"r_ack": "Order acknowledged: %s",
		"r_arrived": "Objective reached",
		"r_sitrep": "Sitrep: %s, %d men",
		"r_casualties": "Casualties: %d. %d men left",
		"r_line_cut": "Patrol: the line was cut and has been repaired",
		"r_line_ok": "Patrol: the line is intact",
		"o_advance": "advance", "o_hold": "hold", "o_retreat": "withdraw",
		"btn_advance": "Advance", "btn_hold": "Hold", "btn_retreat": "Withdraw",
		"btn_wire": "Wire", "btn_runner": "Runner",
		"btn_patrol": "Line patrol",
		"btn_debug_cut": "[dbg] Cut line 2",
		"card_known": "Last data: %s, %d men",
		"card_contact": "Last contact: %s ago",
		"card_age": "Data is %s old",
		"card_visible": "In sight",
		"card_order_pending": "Order \"%s\" sent at %s by %s: NO ACKNOWLEDGEMENT for %s",
		"card_order_acked": "Order \"%s\" sent at %s by %s: acknowledged",
		"card_no_order": "No orders sent",
		"ago_s": "%d s", "ago_m": "%d min", "ago_h": "%d h %d min",
		"lang": "ES",
		"hint": "One finger: pan · two fingers: zoom/rotate · tap a report to jump to its area",
	},
}


static func t(key: String) -> String:
	return T[lang].get(key, key)


static func duration(seconds: int) -> String:
	if seconds < 120:
		return t("ago_s") % seconds
	if seconds < 3600:
		return t("ago_m") % (seconds / 60)
	return t("ago_h") % [seconds / 3600, (seconds % 3600) / 60]


static func clock(sim_seconds: int) -> String:
	var s := DemoScenario.START_CLOCK + sim_seconds
	return "%02d:%02d" % [(s / 3600) % 24, (s % 3600) / 60]
