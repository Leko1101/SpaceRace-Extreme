extends SceneTree
## Startet einen Bot. Die Bots fliegen mit dem echten Spielcode und stehen als Funktionen t_* in tests/bots/, eine Datei je Bereich.
## Aufruf: godot --headless --path . -s tests/bots.gd -- <Name ohne t_> [Angaben]
## Ein neuer Bot braucht hier keinen Eintrag, siehe tests/bots/beispiel.gd.
const FOLDER := "res://tests/bots/"
const Campaign = preload("res://scripts/campaign.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var what: String = args[0] if args.size() > 0 else "start"
	var found: Array = []
	for f in DirAccess.get_files_at(FOLDER):
		if f.ends_with(".gd") and ("\nfunc t_%s(" % what) in FileAccess.get_file_as_string(FOLDER + f): found.append(f)
	if found.size() != 1:
		print("FEHLER: Bot '%s' %s" % [what, "gibt es nicht" if found.is_empty() else "steht in mehreren Dateien: %s" % [found]])
		quit(1); return
	var bot = load(FOLDER + found[0]).new()
	bot.camp = Campaign.new(5)
	for c in bot.camp.contracts:
		if c["id"] in ["s_space", "s_orbit", "s_sat", "s_flyby", "s_station"]: c["done"] = 1
	for id in ["s_station", "s_flyby", "s_sat"]: bot.camp.find(id)["done"] = 0
	bot.call("t_" + what)
	quit(bot.failed)
