extends "res://scripts/choices/choice.gd"
## Die Zwickmühle der Station: Ein alter Satellit treibt heran. Texte und Folgen stehen als SATELLITE in projects/station.gd.


func title() -> String:
	return "Ein alter Satellit treibt auf eure Station zu"


## Die eigene Station, wie sie gerade ist, und der Satellit auf dem Weg vorbei oder ins Netz.
func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	for i in 30:
		var h := absi(hash(i * 31 + 7))
		draft.draw_rect(Rect2(r.position + Vector2(h % int(r.size.x - 2.0), (h >> 12) % int(r.size.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.12 + 0.05 * (h % 5)))
	var c := r.position + Vector2(r.size.x * 0.72, r.size.y * 0.5)
	var from := r.position + Vector2(r.size.x * 0.16, r.size.y * 0.5)
	if id == "weg":
		c.y += 10.0
		draft.draw_dashed_line(from, Vector2(r.end.x - 8.0, r.position.y + 8.0), Style.DIM, 1.5, 6.0)
	else:
		draft.draw_dashed_line(from, c, Style.DIM, 1.5, 6.0)
	Craft.station(draft, project.built(), c, 2.2, 0.35 if id == "weg" else 0.0)
	if id == "weg":
		# Der Pfeil zeigt, dass sie sich dreht
		draft.draw_arc(c, 34.0, -0.7, 0.7, 14, Style.TARGET, 2.0)
		var tip := c + Vector2.from_angle(0.7) * 34.0
		draft.draw_colored_polygon(PackedVector2Array([tip + Vector2(-9, 1), tip + Vector2(5, -2), tip + Vector2(-5, 10)]), Style.TARGET)
	Craft.draw(draft, "satellit", from, 7.0, Style.SCRAP)
	if id == "fangen":
		# Das Netz spannt sich zwischen Satellit und Station
		var net := from + Vector2(72, 0)
		for k in 7:
			var y := (k - 3) * 10.0
			draft.draw_line(net + Vector2(-absf(y) * 0.35, y), net + Vector2(16.0 - absf(y) * 0.35, y), Style.GOLD, 1.0)
		for k in 3:
			draft.draw_polyline(PackedVector2Array([net + Vector2(k * 8.0 - 10.0, -30), net + Vector2(k * 8.0, 0), net + Vector2(k * 8.0 - 10.0, 30)]), Style.GOLD, 1.0)
	return true
