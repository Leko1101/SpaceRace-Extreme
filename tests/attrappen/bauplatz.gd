extends "res://scripts/yard.gd"
## Attrappe für tests/hangar.gd: zeigt überall den Grundriss der Station, weil die späteren Projekte noch keine Module haben.

func st() -> Project:
	look = Views.of("station")
	return hangar.view.camp.team.station
