extends SceneTree
## Gerüst für UI-Tests in diesem Ordner: startet das echte Spiel mit einer neuen Runde, drückt Tasten, prüft und endet mit 1 bei Fehlern.
## Ein Test erbt von hier und schreibt nur test(). Nie ohne eigenes XDG_DATA_HOME starten, tests/ci.sh ui NAME sorgt dafür.
const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const C = preload("res://scripts/controls.gd")

var main
var bad: Array = []
var count := 0

func _initialize() -> void:
	create_timer(280.0, true, false, true).timeout.connect(func() -> void: print("FEHLER: Zeitgrenze"); quit(1))
	if OS.get_environment("XDG_DATA_HOME") == "": print("FEHLER: XDG_DATA_HOME fehlt, der Test würde echte Spielstände überschreiben"); quit(1); return
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	await frames(30)
	await test()
	print("%s, %d Prüfungen" % ["in Ordnung" if bad.is_empty() else "FEHLER: %s" % [bad], count])
	quit(int(not bad.is_empty() or count == 0))

func test() -> void:
	check(false, "test() fehlt")

func check(cond: bool, what: String) -> void:
	count += 1
	if not cond: bad.append(what)

func frames(n: int) -> void:
	for i in n: await process_frame

## Echter Tastendruck: Person 0 mit der Tastatur, Person 1 mit Controller oder Ersatztaste. action wie in scripts/controls.gd.
func press(p: int, action: String) -> void:
	for down in [true, false]:
		var e: InputEvent
		if p == 1 and C.has_pad() and C.PAD_BUTTONS.has(action): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]
		else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]
		e.pressed = down; Input.parse_input_event(e); await frames(2)

## Klick an eine Stelle einer Ansicht, in deren eigenen Koordinaten.
func click(c: Control, at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down
		e.position = root.get_final_transform() * c.get_global_transform() * at; root.push_input(e)
	await frames(2)

## Neue Runde, die Besprechung ist noch offen.
func fresh(seed_value := 7) -> void:
	main._close_menu(); main.camp = Campaign.new(seed_value)
	for v in main.views: v.camp = main.camp; v.reset(); v.messages.list.clear()

## Für Testflüge, die nach den alten Ansagen und Haltepunkten fliegen: beide mit dem klassischen Bordcomputer.
func classic() -> void:
	for p in 2: main.set_computer(p, "klassisch")

## Beschließt die Vorschläge der Besprechung und öffnet die Werkstatt.
func begin() -> void:
	main.camp.decide()
	for p in 2: main.camp.agree(p)
	main._start(); await frames(12)

## Legt ein Bild in den Ordner SHOTS, wenn er gesetzt ist. Bilder brauchen im Test die Zeile „## lauf: takt bild“.
func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	if OS.has_environment("SHOTS"): root.get_texture().get_image().save_png(OS.get_environment("SHOTS").path_join(name + ".png"))
