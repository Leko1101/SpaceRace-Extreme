extends "res://scripts/views/view.gd"
## Die Mondbasis von der Seite auf echtem Boden. Gelände, Vorkommen und eigene Modulbilder kommen mit Issue 24.

func rows() -> Array:
	return [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Rampen"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"], ["ketten", "Ketten"], ["waren", "Waren/Woche"]]


func words() -> Dictionary:
	return super.words().merged({"unterwegs": "gelandet, der Rover holt es", "blocked": "Noch kein Halt: erst muss stehen, woran es hängt"}, true)


## Die Module, die es nur auf dem Mond gibt. Alle anderen sehen aus wie an der Station.
func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	var lamp := Craft.LAMP if lit else Craft.DARK.darkened(0.3)
	match type:
		"mine", "bergwerk":
			# Förderturm mit Rad, das Bergwerk hat zwei und dazu eine Halle
			for x: float in ([0.0] if type == "mine" else [-1.3, 1.3]):
				for side in [-1.0, 1.0]:
					ci.draw_line(Vector2(x + side * 1.2, 2.6), Vector2(x + side * 0.3, -1.6), Craft.SHADE, 0.35)
				for y in [0.0, 1.4]:
					ci.draw_line(Vector2(x - 0.8, y), Vector2(x + 0.8, y), Craft.SHADE.darkened(0.2), 0.2)
				ci.draw_line(Vector2(x, -1.7), Vector2(x, 2.6), Craft.DARK, 0.12)
				ci.draw_arc(Vector2(x, -1.8), 0.75, 0, TAU, 20, Craft.FOIL, 0.3)
				ci.draw_circle(Vector2(x, -1.8), 0.25, lamp)
			ci.draw_rect(Rect2(-2.6, 1.7, 5.2, 0.9), Craft.HULL.darkened(0.15))
			ci.draw_rect(Rect2(-2.6, 1.9, 5.2, 0.35), paint)
		"atelier":
			ci.draw_rect(Rect2(-2.6, -0.6, 5.2, 3.2), Craft.HULL)
			ci.draw_rect(Rect2(-2.6, 1.8, 5.2, 0.8), Craft.HULL.darkened(0.28))
			ci.draw_rect(Rect2(-2.6, 1.2, 5.2, 0.4), paint)
			for x in [-1.75, 1.75]:
				ci.draw_rect(Rect2(x - 0.4, -0.1, 0.8, 0.8), lamp)
			# Kristall unter der Glashaube
			Craft._dome(ci, 1.5, Color(Craft.GLASS, 0.35))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -0.5), Vector2(0.6, 0.2), Vector2(0, 0.9), Vector2(-0.6, 0.2)]), Style.DUEL if lit else Craft.DARK)
		"siedlung":
			# drei Kuppeln, hinter den Fenstern brennt Licht
			for d in [[-1.6, 1.0], [1.6, 1.0], [0.0, 1.7]]:
				var pts := PackedVector2Array()
				for i in 13:
					pts.append(Vector2(d[0], 1.6) + Vector2.from_angle(PI + PI * i / 12.0) * Vector2(d[1], d[1] * 1.5))
				ci.draw_colored_polygon(pts, Craft.HULL if d[0] == 0.0 else Craft.HULL.darkened(0.15))
				ci.draw_polyline(pts, Craft.SHADE.darkened(0.2), 0.14)
			for p in [Vector2(-1.9, 0.9), Vector2(-0.55, 0.0), Vector2(0.55, 0.0), Vector2(-0.55, 0.95), Vector2(0.55, 0.95), Vector2(1.9, 0.9)]:
				ci.draw_circle(p, 0.32, lamp)
			ci.draw_rect(Rect2(-2.7, 1.6, 5.4, 1.0), Craft.SHADE)
			ci.draw_rect(Rect2(-2.7, 1.8, 5.4, 0.4), paint)
		_: super(ci, type, paint, lit)
