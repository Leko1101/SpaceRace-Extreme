extends "res://scripts/tabs/tab.gd"
## Reiter für alle Bauplätze. Gibt es nur die Station, heißt er so. Ab dem zweiten Bauplatz steht oben eine Leiste zum Umschalten,
## damit die Reiter auch mit sieben Projekten lesbar bleiben. Der Editor selbst steht in yard.gd.

const Yard = preload("res://scripts/yard.gd")
const BAR := 30.0                   # Höhe der Leiste

var yard := Yard.new()
var site := "station"               # Schlüssel des gezeigten Projekts


func attach(h: Control) -> void:
	super(h)
	yard.hangar = h


func reset() -> void:
	site = "station"
	_tell()
	yard.reset()


## Beim Schmücken gilt jede Wahl sofort, gespeichert wird erst beim Beenden. Wer dabei weggeht, beendet es.
func leave() -> void:
	if yard.mode == "schmuck":
		view.saved_state.emit()
	yard.mode = "raster"


## Schlüssel der Projekte mit einem Bauplatz: die Station immer, andere sobald sie spielbar sind und dort etwas liegt.
func open() -> Array:
	if not "site" in yard:
		return ["station"]
	var all: Dictionary = view.camp.team.projects
	return all.keys().filter(func(k: String) -> bool: return k == "station" or Parts.playable.get(k, false) and not all[k].modules.is_empty())


func title(k: String) -> String:
	return view.camp.team.projects[k].name


## Der Editor erfährt über seine Variable site, welches Projekt er zeigt. Solange yard.gd sie nicht hat, gibt es nur die Station (Issue 17).
func _tell() -> void:
	if "site" in yard:
		yard.set("site", site)


func choose(k: String) -> void:
	if k == site:
		return
	leave()
	site = k
	_tell()
	yard.reset()
	view.sound("click")


func step() -> void:
	var all := open()
	if not site in all:
		site = all[0]
	_tell()
	var dir := int(view.pressed("slot_next")) - int(view.pressed("slot_prev"))
	if dir != 0 and all.size() > 1 and yard.mode == "raster":
		choose(all[posmod(all.find(site) + dir, all.size())])
		return
	yard.step()


func draw(top: float, bottom: float) -> void:
	_tell()
	var all := open()
	if all.size() < 2:
		yard.draw(top, bottom)
		return
	# Jeder Name bekommt seine Breite, der Rest wird gleich verteilt.
	var words := all.map(func(k: String) -> float: return Widgets.text_width(title(k), Style.SMALL))
	var pad: float = (ci.size.x - 2.0 * M + 4.0 - words.reduce(func(a: float, b: float) -> float: return a + b, 0.0)) / all.size()
	var x := M
	for i in all.size():
		var r := Rect2(x, top, words[i] + pad - 4.0, BAR - 6.0)
		x += words[i] + pad
		var on: bool = all[i] == site
		Widgets.button(ci, hangar.hits, r, Widgets.fit(title(all[i]), Style.SMALL, r.size.x - 4.0), Style.SMALL, 17.0, Color(view.color, 0.3) if on else PANEL, view.color if on else Style.DIVIDER, choose.bind(all[i]), TEXT if on else DIM)
	yard.draw(top + BAR, bottom)


func help(l: Dictionary) -> Array:
	var out: Array = yard.help(l)
	if open().size() > 1 and yard.mode == "raster":
		out.append([l["slot"], "Bauplatz"])
	return out


func hint() -> String:
	return yard.hint()
