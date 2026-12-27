extends "res://tests/bots/marslandung.gd"
## Ein schweres Schiff kommt aus einer hohen Umlaufbahn: Der Abstieg muss so flach sein, dass das Triebwerk rechtzeitig bremst.
const Reise = preload("res://tests/bots/mars_rundreise.gd")

## Dasselbe Schiff mit dem schwersten Modul an Bord, in derselben Runde.
func arrive_with(old: Ship, uid: String) -> Ship:
	var s: Ship = make(["kapsel", "schirm", uid] + Reise.UNTEN.slice(0, 4), {"computer": 3})[0]
	s.challenges["mars"].city = old.challenges["mars"].city; s.targets.append("mars"); send(s, 1000.0)
	return s

## Ein Schiff mit der Kuppel an Bord in einer Umlaufbahn von 15 bis high Meter Höhe.
func in_orbit(turn: float, high: float) -> Ship:
	var s := arrive(["kapsel", "schirm"] + Reise.UNTEN.slice(0, 4), 1000.0); var city: Mars = camp.team.projects["mars"]
	city.find("r0")["state"] = "gebaut"; var uid := city.add("kuppel", Vector2i(4, 2)); city.find(uid)["state"] = "bereit"; city.register(city.find(uid)); s = arrive_with(s, uid)
	var mu := Bodies.mu(Bodies.MARS); var low := Bodies.radius(Bodies.MARS) + 15000.0; var top := Bodies.radius(Bodies.MARS) + high
	s.x = -top; s.y = 0.0; s.vx = 0.0; s.vy = turn * sqrt(2.0 * mu * low / (top * (top + low)))
	return s

func t_mars_schwer() -> void:
	for turn: float in [1.0, -1.0]:
		for high: float in [60000.0, 205000.0, 400000.0, 900000.0]:
			var s := in_orbit(turn, high); print("%d km hoch, %s, dv %d" % [high / 1000.0, "links herum" if turn > 0.0 else "rechts herum", s.delta_v()])
			to_brake(s); var plan: Array = s.nav_plan(); check(not plan.is_empty() and plan[0] == "Kurs auf die Marsstadt", "Nach dem Bremsen: %s" % [plan])
			skip(s, "Atmos"); down(s, func(_s) -> bool: return false); check(s.outcome == "" and s.grounded and s.impact_speed < 10.0 and s.flags.has("mars_down"), "Aus %d km: %s mit %.0f m/s" % [high / 1000.0, s.outcome, s.impact_speed])
	too_much(); verdict("MARS SCHWER")

## Etwas zu viel gebremst: Das Schiff kommt zu kurz herein, und wer weiter auf die Ansagen hört, landet trotzdem heil.
func too_much() -> void:
	for high: float in [60000.0, 205000.0]:
		for extra: float in [3.0, 8.0, 12.0]:
			var s := in_orbit(-1.0, high); to_brake(s); var goal: float = s.delta_v() - extra
			while s.delta_v() > goal: burn(s, atan2(-s.vy, -s.vx))
			off(s); s.predict(); skip(s, "Atmos"); var full := false
			for n in 60 * 1200:
				if s.outcome != "" or s.grounded: break
				s.sas = 2; var plan: Array = s.nav_plan(); full = full or not plan.is_empty() and plan[0].begins_with("JETZT VOLLGAS")
				if s.chute_open > 0.0: _straight(s)
				elif full: s.throttle = 1.0 if s.speed() > 235.0 else 0.0
				if s.speed() < 249.0 and not s.chute_armed: s.next_stage()
				frame(s, n)
			print("  %d km, %d m/s zu viel: %s mit %.1f m/s, %d m daneben" % [high / 1000.0, extra, s.outcome, s.impact_speed, s.challenges["mars"].gap(s)]); check(s.grounded and s.outcome != "crash", "%d m/s zu viel aus %d km: %s mit %.0f m/s" % [extra, high / 1000.0, s.outcome, s.impact_speed])

## Am Schirm senkrecht nach unten: Wer weit weg ist, gleitet nicht mehr zur Stadt.
func _straight(s) -> void:
	var up: float = s.up_angle(); var side: float = s.vx * sin(up) - s.vy * cos(up); var lean := angle_difference(up - clampf(-side * 0.08, -0.15, 0.15), s.ang)
	s.turn_input = clampf(lean * 3.0, -1.0, 1.0) if absf(lean) > 0.02 else 0.0
	s.throttle = clampf((-s.vertical_speed() - 2.0 - s.clearance() * 0.1) * 0.4, 0.0, 1.0)
