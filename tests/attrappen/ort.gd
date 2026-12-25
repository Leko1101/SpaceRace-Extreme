extends "res://scripts/scenes/scene.gd"
## Ein erfundener Ort nur für tests/ui/szenen.gd: Er benutzt jede Funktion einmal, zum Abschauen.

var calls := {}      # Name der Funktion -> wie oft gefragt
var mine := false    # gehört ihm gerade das Bild?

func _saw(what: String) -> bool: calls[what] = calls.get(what, 0) + 1; return true

func begin() -> void: _saw("begin")
func step(_ship: Ship, _delta: float) -> void: _saw("step")
func input(_ship: Ship) -> bool: _saw("input"); return mine
func event(_ship: Ship, what: String) -> bool:
	if what != "sturm": return false
	view.toast("Ein Sturm zieht auf"); return _saw("event")
func owns(_ship: Ship) -> bool: return mine
func center(ship: Ship) -> Array: _saw("center"); return [ship.x, ship.y + 20.0]
func aim(_ship: Ship) -> Array: return [7.0, 400.0] if mine else []
func draw_ship(ship: Ship, cam: Array) -> void: _saw("draw_ship"); flight.draw_circle(at(cam, ship.x, ship.y), 20.0, Style.TARGET)
func rough(_ship: Ship) -> bool: return _saw("rough")
func height(_ship: Ship, off: float) -> float: _saw("height"); return 3.0 * sin(off / 9.0)
func light(_ship: Ship, off: float) -> float: _saw("light"); return 0.4 if off < 0.0 else 1.0
func draw_back(_ship: Ship, _cam: Array) -> void: _saw("draw_back")
func draw_front(_ship: Ship, _cam: Array) -> void: _saw("draw_front")
func size(target: String) -> float: return 12.0 if target == "wrack" else 0.0
func draw_target(target: String, _pos: Vector2, _k: float) -> bool: return target == "wrack" and _saw("draw_target")
func phase(_ship: Ship) -> String: return "sturm"
func help() -> Dictionary: return {"sturm": [["thr", "festhalten"]]}
func hint(_ship: Ship, _l: Dictionary) -> Array: _saw("hint"); return ["", "Haltet euch fest"]
func strip(_ship: Ship, x0: float, _col: float) -> bool: hud._value(x0, "Wind", "80 km/h"); return _saw("strip")
func rows(_ship: Ship) -> Array: _saw("rows"); return [["Wind", "80 km/h", Style.TEXT]]
func bottom(_ship: Ship) -> void: hud._gauge("Wind", 0.8, Style.BAD); _saw("bottom")
func title(_ship: Ship) -> Array: _saw("title"); return ["Vom Winde verweht", Style.BAD, "kreuz"]
static func sign(ci: CanvasItem, kind: String, c: Vector2, r: float, col: Color, _w: float) -> bool:
	if kind != "sturm": return false
	ci.draw_circle(c, r, col); return true
