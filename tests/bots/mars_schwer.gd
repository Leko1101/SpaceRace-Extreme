extends "res://tests/bots/marslandung.gd"
## Ein schweres Schiff kommt aus einer hohen Umlaufbahn: Der Abstieg muss so flach sein, dass das Triebwerk rechtzeitig bremst.
const Reise = preload("res://tests/bots/mars_rundreise.gd")

## Dasselbe Schiff mit dem schwersten Modul an Bord, in derselben Runde.
func arrive_with(old: Ship, uid: String) -> Ship:
	var s: Ship = make(["kapsel", "schirm", uid] + Reise.UNTEN.slice(0, 4), {"computer": 3})[0]
	s.challenges["mars"].city = old.challenges["mars"].city; s.targets.append("mars"); send(s, 1000.0)
	return s

func t_mars_schwer() -> void:
	for turn: float in [1.0, -1.0]:
		for high: float in [60000.0, 205000.0, 400000.0, 900000.0]:
			var s := arrive(["kapsel", "schirm"] + Reise.UNTEN.slice(0, 4), 1000.0); var city: Mars = camp.team.projects["mars"]
			city.find("r0")["state"] = "gebaut"; var uid := city.add("kuppel", Vector2i(4, 2)); city.find(uid)["state"] = "bereit"; city.register(city.find(uid)); s = arrive_with(s, uid)
			var mu := Bodies.mu(Bodies.MARS); var low := Bodies.radius(Bodies.MARS) + 15000.0; var top := Bodies.radius(Bodies.MARS) + high
			s.x = -top; s.y = 0.0; s.vx = 0.0; s.vy = turn * sqrt(2.0 * mu * low / (top * (top + low))); print("%d km hoch, %s, dv %d" % [high / 1000.0, "links herum" if turn > 0.0 else "rechts herum", s.delta_v()])
			to_brake(s); var plan: Array = s.nav_plan(); check(not plan.is_empty() and plan[0] == "Kurs auf die Marsstadt", "Nach dem Bremsen: %s" % [plan])
			skip(s, "Atmos"); down(s, func(_s) -> bool: return false); check(s.outcome == "" and s.grounded and s.impact_speed < 10.0 and s.flags.has("mars_down"), "Aus %d km: %s mit %.0f m/s" % [high / 1000.0, s.outcome, s.impact_speed])
	verdict("MARS SCHWER")
