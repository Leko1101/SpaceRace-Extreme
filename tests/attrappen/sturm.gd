extends "res://scripts/challenges/challenge.gd"
## Eine erfundene Herausforderung nur für tests/bots/herausforderungen.gd: Sie benutzt jede Funktion einmal, zum Abschauen.
const READY := true
const GOALS := {"sturm": {"name": "Sturm", "r": 175000.0, "start": 0.9}}

var calls := {}      # Name der Funktion -> wie oft gefragt
var left := 1.0      # so lange hält sie das Schiff am Ziel fest

func _saw(what: String) -> void: calls[what] = calls.get(what, 0) + 1

func begin(s, view) -> void: _saw("begin"); left = view.hold; s.targets.append("sturm")
func push(_s, _dt: float) -> Vector2: _saw("push"); return Vector2(0.5, 0.0)
func steer(_s, turn: float) -> float: _saw("steer"); return turn * 0.5
func warmth(_s) -> float: _saw("warmth"); return 0.01
func check(s, _dt: float) -> void:
	_saw("check")
	if s.t > 500.0: s.outcome = "crash"
func ground(_s) -> float: return 30.0
func slope(_s) -> float: _saw("slope"); return 0.1
func landed(_s) -> bool: _saw("landed"); return true
func wall(_s) -> bool: _saw("wall"); return true
func wants(s, id: String) -> bool: return id == "sturm" and not s.flags.has("sturm")
func arrive(s, id: String) -> bool:
	if id != "sturm": return false
	s.flags["sturm"] = true; s.busy = self; return true
func step(s, dt: float) -> void:
	_saw("step"); left -= dt
	if left <= 0.0: s.busy = null
func up(_s) -> float: return 1.25
func quiet(s, id: String) -> bool: return id == "sturm" and s.flags.has("sturm")
func plan(_s) -> Array: return ["Sturm", "Festhalten", true]
func marks(s) -> Array: return [["Sturm", s.t + 60.0]]
func forecast(_s, b: int, _px: float, _py: float) -> void: _saw("trifft" if b >= 0 else "neu")
func fulfils(s, contract: Dictionary) -> bool: return contract["type"] == "sturm" and s.flags.has("sturm")
func loss(_s) -> Array: return ["Weggeweht", "im Sturm", " im Sturm"]
func result(_s, _view) -> Array: return [["Sturm", "überstanden"]]
