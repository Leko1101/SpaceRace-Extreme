extends RefCounted
## Eine erfundene Stufe der Produktion nur für tests/bots/produktion.gd: ändert alles, was eine Stufe ändern kann.

static var used := 0


static func change(_c, chains: Dictionary) -> void:
	var chain: Dictionary = chains["bauteile"]
	chain["price"] *= 2.0      # malnehmen statt ersetzen, sonst gehen die Boni der anderen verloren
	chain["factor"] *= 3.0
	chain["extra"] += 2.0
	chain["name"] = "Rümpfe"
	chain["alone"] = true


static func week(_c, made: Dictionary) -> void:
	used += made["bauteile"]
