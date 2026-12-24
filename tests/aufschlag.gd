extends SceneTree
## Wer schnell genug fällt, ist nach einem Rechenschritt schon tief unter dem Boden. Trotzdem muss er dort zerschellen.
## godot --headless --path . -s tests/aufschlag.gd   endet mit 1, wenn eine Rakete durch den Boden fällt
const Ship = preload("res://scripts/ship.gd")
const ANGLES := {"": PI / 2.0, "suedpol": -PI / 2.0, "ebene": PI / 4.0, "hoehle": PI * 0.9}      # Orte der Mondbasis

func _init() -> void:
	var bad: Array = []; var count := 0
	for place in [[0, ""], [1, ""], [1, "ebene"], [1, "suedpol"], [1, "hoehle"]]:
		for v in [50.0, 150.0, 199.0, 201.0, 245.0, 330.0, 610.0, 1490.0]:
			for slant in [0.0, 3.0, 60.0]:
				for high in [200.0, 203.7, 211.3]:
					var s = Ship.new(["kapsel", "tank_s", "funke"], {}); s.grounded = false; s.heat_proof = true; s.max_alt = 9000.0; s.body = place[0]; s.site = place[1]
					var up: float = ANGLES[place[1]]; var r: float = Ship.RADIUS[place[0]] + high; var n := 0
					s.x = cos(up) * r; s.y = sin(up) * r; s.vx = -cos(up) * v + sin(up) * slant; s.vy = -sin(up) * v - cos(up) * slant
					while s.outcome == "" and n < 1200: s._step(1.0 / 60.0); n += 1
					count += 1
					if s.outcome != "crash": bad.append("%s mit %d m/s, seitlich %d, aus %.1f m: „%s“ in Höhe %d" % [place, v, slant, high, s.outcome, s.altitude()])
	print("AUFSCHLAG %d Prüfungen %s" % [count, "in Ordnung" if bad.is_empty() else "FEHLER: %d, zum Beispiel %s" % [bad.size(), bad[0]]])
	quit(0 if bad.is_empty() else 1)
