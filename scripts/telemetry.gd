extends RefCounted
## Playtest-Aufzeichnung: eine JSON-Zeile je Ereignis, nur lokal gespeichert.
## Ordner: user://playtest (Linux: ~/.local/share/godot/app_userdata/SpaceRace Koop Werkstatt/playtest)
## Auswertung: python3 tools/auswertung.py

static var file: FileAccess = null
static var started := 0
static var school := false          # in der Flugschule zählen nur deren Schritte, sonst stünden Übungsflüge in der Auswertung


static func open_session() -> void:
	DirAccess.make_dir_recursive_absolute("user://playtest")
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	file = FileAccess.open("user://playtest/%s.jsonl" % stamp, FileAccess.WRITE)
	started = Time.get_ticks_msec()
	note("session", -1, {"version": 2})


static func note(event: String, player := -1, data := {}) -> void:
	if file == null or school and event != "school":
		return
	var line := {"t": snappedf((Time.get_ticks_msec() - started) / 1000.0, 0.1), "ev": event, "p": player}
	line.merge(data)
	file.store_line(JSON.stringify(line))
	file.flush()


static func close() -> void:
	if file:
		note("session_end")
		file.close()
		file = null
