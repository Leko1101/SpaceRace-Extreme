extends "res://tests/bots/helfer.gd"
## Station, Wrack, Notruf und Satelliten anfliegen, von Hand und nach den Ansagen des Bordcomputers.

func t_station() -> void: dock("station", ["kapsel", "fracht", "tank_m", "funke", "trenner", "tank_l", "merkur"])
func t_wrack() -> void: dock("wrack", ["kapsel", "tank_m", "funke", "trenner", "tank_l", "merkur"])

func t_station2() -> void:
	print("LIEFERUNG ", camp.deliver(0)); check(camp.team.goods["bauteile"] == 2, "Fracht kommt nicht aufs Lager")
	for depot in [0.0, 0.5, 1.0]:
		var a = make(["kapsel", "duesen", "tank_m", "wespe"], COMP); var s = a[0]; s.depot = depot
		s.next_stage(); s.grounded = false; s.throttle = 0.0; s.bottom()["fuel"] = 0.2; s.bottom()["gas"] = 0.0
		var st = Ship.target_state("station", s.now()); s.x = st[0] + 500.0; s.y = st[1]; s.vx = st[2]; s.vy = st[3]
		s._step(D); check(absf(s.bottom()["fuel"] - maxf(0.2, 1.5 * depot)) < 0.01, "Station tankt falsch auf: %s" % s.bottom()["fuel"])
	verdict("STATION2")

func t_rettung() -> void:
	camp.find("s_station")["done"] = 1
	var pick := OS.get_cmdline_user_args()
	var all := [["kapsel_l", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur", "booster"], ["kapsel_l", "schirm", "tank_m", "luna", "trenner", "tank_m", "tank_m", "tank_s", "merkur", "booster"],
		["kapsel_l", "schirm", "tank_m", "tank_s", "luna", "trenner", "tank_l", "merkur", "booster"]]
	var lv := COMP.duplicate(); lv["effizienz"] = int(pick[2]) if pick.size() > 2 else 0
	heim("notruf", all[int(pick[1]) if pick.size() > 1 else 0], lv)
	print("  geld ", camp.team.money, " items ", camp.team.items.keys())

func t_ohneplatz() -> void:
	camp.find("s_station")["done"] = 1
	heim("notruf", ["kapsel", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur"])

func t_bergung() -> void:
	camp.find("s_wreck")["done"] = 1
	heim("wrack", ["sonde", "schirm", "greifarm", "tank_m", "luna", "trenner", "tank_l", "merkur"])
	print("  fund ", camp.salvage_find(0).get("name"), " zweites Mal ", camp.salvage_find(0))

func t_netz() -> void:
	var p = camp.progs[0]
	camp.find("s_sat")["done"] = 1
	for alt in [40000.0, 60000.0, 43000.0]:
		print("NETZ ", alt, " gruppe ", p.add_sat(0, alt), " einkommen ", p.weekly_sat_income())
	var a = make(["kapsel", "satellit", "tank_m", "funke"], {}); var s = a[0]; s.next_stage(); s.throttle = 0.0; s.grounded = false
	s.x = 0.0; s.y = 141000.0; s.vx = sqrt(Ship.MU[0] / 141000.0); s.vy = 0.0
	print("  ", a[1].release_satellite(s)); s._step(D); print("  gemeldet ", a[1].done, " einkommen ", p.weekly_sat_income(), " im Netz ", p.sats_in_net())
	# Mond und Erde zählen getrennt
	print("  mond gruppe ", p.add_sat(1, 41000.0))
	var c = Campaign.new(1); p.team.goods["bauteile"] = 3; p.forged = 2; c.from_dict(JSON.parse_string(JSON.stringify(camp.to_dict())))
	print("  geladen: netz ", c.progs[0].sats_in_net(), " einkommen ", c.progs[0].weekly_sat_income(), " bauteile ", c.team.goods["bauteile"], " forged ", c.progs[0].forged)

func t_duesen() -> void:
	anflug(3500.0, 2500.0, 15.0, -10.0)
	anflug(4500.0, -1500.0, -10.0, 12.0)
	anflug(-500.0, -4500.0, 12.0, 6.0)
	anflug(-4000.0, 2500.0, 8.0, 10.0)

## Fliegt nur nach den Ansagen des Bordcomputers. Aufruf: lotse <station|wrack|mond>
func t_lotse() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[1] if args.size() > 1 else "station"
	var a = make(["kapsel", "fracht", "tank_m", "luna", "trenner", "tank_l", "merkur"] if id != "mond" else ["kapsel", "messgeraet", "tank_m", "luna", "trenner", "tank_l", "merkur"], {"computer": 3}); var s = a[0]
	s.target = id
	print("LOTSE ", id, " orbit ", orbit(s), " ansage ", s.nav_plan(), " skip ", skip(s, "Startfenster"), " lage ", Ship.SAS_NAMES[s.sas])
	var g := 0
	while not s.nav_burn and g < 60 * 200: frame(s, g); g += 1
	print("  zuendung nach ", g / 60, " s: ", s.nav_plan())
	while s.nav_burn and s.delta_v() > 0.0:
		s.throttle = 1.0 if absf(s.transfer_dv()) > 15.0 else 0.2
		frame(s, g); g += 1
		if Parts.seg_fuel(s.bottom()) <= 0.0 and s.segs.size() > 1: s.next_stage()
	s.throttle = 0.0; s.update(D); s.predict()
	if id == "mond":
		print("  begegnung ", not s.encounter.is_empty(), " mond-pe ", int(s.path_moon_pe), " skip ", skip(s, "Mondbereich"), " ansage ", s.nav_plan()); return
	print("  annaeherung ", int(s.closest_dist), " m mit ", int(s.closest_speed), " m/s, skip ", skip(s, "Ann"), " lage ", Ship.SAS_NAMES[s.sas])
	s.sas = 6; g = 0; var said: Array = []
	while not s.flags.has("dock_" + id) and g < 60 * 900 and s.delta_v() > 0.0:
		var p: Array = s.dock_phase()
		var word: String = p[0] if not p.is_empty() else "nichts"
		if said.is_empty() or said[-1] != word: said.append(word)
		var rel = s.target_relative(id)
		var want := atan2(rel[1], rel[0]) if word == "hin" else atan2(-rel[3], -rel[2])
		var ready: bool = absf(angle_difference(s.ang, want)) < 0.3
		s.throttle = (1.0 if word == "bremsen" else 0.3) if word in ["bremsen", "hin"] and ready else 0.0
		frame(s, g); g += 1
	var e = s.target_relative(id)
	print("  angedockt ", s.flags.has("dock_" + id), " nach ", g / 60, " s, dist ", int(e[4]), " v ", int(e[5]), " dv ", int(s.delta_v()), " ansagen ", said.slice(0, 14), " gemeldet ", a[1].done)
