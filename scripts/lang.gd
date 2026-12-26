extends RefCounted
## Sprache der Texte. Im ganzen Code stehen deutsche Texte, auch in den Meldungen und Spielständen. Übersetzt wird erst beim Zeichnen:
## Widgets schickt jeden Text durch t(). So bleibt die Logik in einer Sprache, und ein Wechsel wirkt sofort.
##
## Neue Texte: den deutschen Text wie im Code in eine Datei in scripts/lang/ eintragen, mit [Englisch, Spanisch] dahinter.
## %s und %d stehen für dasselbe wie im Code. Ist die Reihenfolge in der Übersetzung anders, heißen sie dort {1}, {2} und so weiter.
## Zusammengesetzte Texte brauchen meist keinen eigenen Eintrag: t() sucht erst den ganzen Satz, dann ein Muster mit %s, dann die Teile
## zwischen Satzzeichen. Was fehlt, bleibt deutsch. tests/sprache.sh spielt die Tests in einer anderen Sprache und nennt, was fehlt.

const LANGS := {"de": "Deutsch", "en": "English", "es": "Español"}
const FILES := [
	preload("res://scripts/lang/menues.gd"), preload("res://scripts/lang/werkstatt.gd"), preload("res://scripts/lang/flug.gd"),
	preload("res://scripts/lang/regeln.gd"), preload("res://scripts/lang/projekte.gd"), preload("res://scripts/lang/geschichte.gd"),
	preload("res://scripts/lang/schule.gd"),
]
const SENTENCES := [". ", "! ", "? "]   # das Satzzeichen bleibt beim ersten Teil
const SPLITS := ["\n", "  ", " · ", ". ", "! ", "? ", ": ", " (", "; ", ", ", " und ", " oder ", " + ", " / ", "/", ") "]
const ENDS := [".", "!", "?", ":", "…", ")", ",", "“", " "]
const STARTS := ["„", "(", "+ ", "· ", " ", ",", "."]
const NUM := 0xe000                 # Platzhalter für die Zahlen eines Textes, der Reihe nach
const STR := 0xe800                 # Platzhalter für %s
const MANY := 6000                  # so viele fertige Texte merkt sich t(), danach fängt es neu an
const DEPTH := 12
const NOTHING := []

static var now := "de"
static var _exact := {}             # Text mit # statt Zahlen: Übersetzung mit Platzhaltern
static var _upper := {}             # dasselbe in Großbuchstaben
static var _patterns: Array = []    # [RegEx, Übersetzung, erster fester Text, Länge des festen Textes], das Genaueste zuerst
static var _done := {}              # Text: Übersetzung, der schnelle Weg für alles, was sich nicht ändert
static var _known := {}             # Text mit Platzhaltern: [Übersetzung, Stücke ohne Eintrag]
static var _out := {}               # schon übersetzt, nicht noch einmal anfassen
static var _missing := {}
static var _number: RegEx
static var _slot: RegEx
static var _word: RegEx


static func choose(lang: String) -> void:
	now = lang if LANGS.has(lang) else "de"
	for d: Dictionary in [_exact, _upper, _done, _known, _out, _missing]:
		d.clear()
	_patterns.clear()
	if now != "de":
		_load(LANGS.keys().find(now) - 1)


## Übersetzt einen fertigen deutschen Text samt eingesetzten Zahlen und Namen.
static func t(s: String) -> String:
	if now == "de" or s.length() < 2:
		return s
	if _done.has(s):
		return _done[s]
	var nums: Array[String] = []
	var marked := _mark(s.replace(char(0xa0), " "), nums)
	var got := _find(marked, 0)
	var out: String = got[0]
	_note(got[1])
	for i in nums.size():
		if now == "en":
			out = out.replace(char(NUM + i) + " %", char(NUM + i) + "%")
		out = out.replace(char(NUM + i), nums[i].replace(",", ".") if now == "en" else nums[i])
	if _done.size() > MANY:
		_done.clear()
	_done[s] = out
	own(out)
	return out


## Merkt sich einen Text, der schon übersetzt ist, zum Beispiel weil er gekürzt wurde.
static func own(s: String) -> void:
	if now != "de" and _out.size() < MANY * 4:
		_out[_shape(_mark(s.replace(char(0xa0), " "), []))] = true


## Alle Einträge als [Deutsch, Übersetzung, Datei], für den Test.
static func entries(lang: String) -> Array:
	var out: Array = []
	for f in FILES:
		for k: String in f.TEXTS:
			out.append([k, f.TEXTS[k][LANGS.keys().find(lang) - 1], f.resource_path.get_file()])
	return out


static func _load(column: int) -> void:
	_number = RegEx.create_from_string("(?<![A-Za-zÄÖÜäöüß0-9)])[+\\-−]?\\d+(?:[.,:]\\d+)*|\\d+(?:[.,:]\\d+)*")
	_slot = RegEx.create_from_string("%[-+0-9.]*[dfs]|%%|\\{\\d\\}")
	_word = RegEx.create_from_string("[A-Za-zÄÖÜäöüßáéíóúñ]{2}")
	for f in FILES:
		for k: String in f.TEXTS:
			_add(k, f.TEXTS[k][column])
		for n: String in f.NAMES:
			_add(n, n)
	_patterns.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])


static func _add(key: String, value: String) -> void:
	var from := _slots(key)
	var to := _slots(value)
	# {n} zählt Zahlen und Texte gemeinsam, wie sie im Deutschen stehen
	var kinds: Array[String] = []
	for c in from:
		if c.unicode_at(0) >= NUM and c.unicode_at(0) < STR + 256:
			kinds.append(c)
	for i in kinds.size():
		to = to.replace("{%d}" % (i + 1), kinds[i])
	if not kinds.any(func(c: String) -> bool: return c.unicode_at(0) >= STR):
		var shape := _shape(from)
		if not _exact.has(shape):
			_exact[shape] = to
			_upper[shape.to_upper()] = to.to_upper()
		return
	var rule := "(?s)^"
	var first := ""
	var fixed := 0
	for c in from:
		var u := c.unicode_at(0)
		if u >= STR and u < STR + 256:
			rule += "(.+?)"
		elif u >= NUM and u < STR:
			rule += "([\\x{e000}-\\x{e7ff}])"
		else:
			rule += "\\" + c if c in "\\^$.|?*+()[]{}" else c
			fixed += 1
			if rule.count("(") == 1:
				first += c
	var r := RegEx.create_from_string(rule + "$")
	_patterns.append([r, to, first, fixed, kinds])


## Setzt für %d, %s und feste Zahlen im Eintrag dieselben Platzhalter ein wie für die Zahlen im fertigen Text.
static func _slots(s: String) -> String:
	var out := ""
	var at := 0
	var strings := 0
	for m in _slot.search_all(s):
		out += s.substr(at, m.get_start() - at)
		var what := m.get_string()
		if what == "%%":
			out += "%"
		elif what.begins_with("{"):
			out += "{" + char(0xf000 + what.unicode_at(1)) + "}"   # keine Zahl daraus machen
		elif what.ends_with("s"):
			out += char(STR + strings)
			strings += 1
		else:
			out += "+7" if "+" in what else "7"
		at = m.get_end()
	out = _mark(out + s.substr(at), [])
	for d in 10:
		out = out.replace(char(0xf030 + d), str(d))
	return out


static func _mark(s: String, nums: Array) -> String:
	var out := ""
	var at := 0
	for m in _number.search_all(s):
		out += s.substr(at, m.get_start() - at) + char(NUM + nums.size())
		nums.append(m.get_string())
		at = m.get_end()
	return out + s.substr(at)


static func _shape(marked: String) -> String:
	var out := ""
	for c in marked:
		var u := c.unicode_at(0)
		out += "#" if u >= NUM and u < STR else c
	return out


## Setzt in eine Übersetzung die Zahlen aus dem Text ein.
static func _fill(to: String, marked: String) -> String:
	var have: Array[String] = []
	for c in marked:
		if c.unicode_at(0) >= NUM and c.unicode_at(0) < STR:
			have.append(c)
	var out := ""
	for c in to:
		var i := c.unicode_at(0) - NUM
		out += have[i] if i >= 0 and i < have.size() else c
	return out


## Gibt [Übersetzung, Stücke ohne Übersetzung] zurück.
static func _find(s: String, depth: int) -> Array:
	if _known.has(s):
		return _known[s]
	var shape := _shape(s)
	if _exact.has(shape):
		return _keep(s, _fill(_exact[shape], s))
	if _word.search(s) == null or _out.has(shape):
		return [s, []]
	if _upper.has(shape) and shape == shape.to_upper():
		return _keep(s, _fill(_upper[shape], s))
	var small := shape.left(1).to_lower() + shape.substr(1)
	if _exact.has(small):
		var big := _fill(_exact[small], s)
		return _keep(s, big.left(1).to_upper() + big.substr(1))
	if _exact.has(shape + "."):
		return _keep(s, _fill(_exact[shape + "."], s).trim_suffix("."))
	if depth >= DEPTH:
		return [s, [s]]
	var best := NOTHING
	for p in _patterns:
		if p[2] != "" and not s.begins_with(p[2]):
			continue
		var m: RegExMatch = p[0].search(s)
		if m == null:
			continue
		best = _better(best, _insert(p, m, depth))
		if best[1].is_empty():
			break
	for way: Callable in [_split, _edges]:
		if best.is_empty() or not best[1].is_empty():
			best = _better(best, way.call(s, depth))
	return _keep(s, best[0], best[1]) if not best.is_empty() and best[0] != s else _keep(s, s, [s])


## Das Ergebnis mit weniger Lücken, bei Gleichstand das erste. NOTHING heißt: dieser Weg passt nicht.
static func _better(a: Array, b: Array) -> Array:
	if a.is_empty() or b.is_empty():
		return b if a.is_empty() else a
	return b if b[1].size() < a[1].size() else a


static func _keep(s: String, out: String, gaps := []) -> Array:
	if _known.size() > MANY:
		_known.clear()
	_known[s] = [out, gaps]
	return _known[s]


static func _insert(p: Array, m: RegExMatch, depth: int) -> Array:
	var gaps: Array = []
	var parts := {}
	for i in p[4].size():
		var part: String = m.get_string(i + 1)
		if p[4][i].unicode_at(0) >= STR:
			var got := _find(part, depth + 1)
			part = got[0]
			gaps += got[1]
		parts[p[4][i]] = part
	var out := ""
	for c: String in p[1]:
		out += parts.get(c, c)
	return [out, gaps]


## Satzzeichen am Rand gehören nicht zum Eintrag. Nimmt die Seite, bei der weniger fehlt.
static func _edges(s: String, depth: int) -> Array:
	var best := NOTHING
	for e: String in ENDS:
		if s.ends_with(e) and s.length() > e.length():
			var got := _find(s.trim_suffix(e), depth + 1)
			best = [got[0] + ("”" if e == "“" and now == "en" else "»" if e == "“" else e), got[1]]
			break
	for e: String in STARTS:
		if s.begins_with(e) and s.length() > e.length():
			var got := _find(s.trim_prefix(e), depth + 1)
			return _better(best, [("“" if e == "„" and now == "en" else "«" if e == "„" else e) + got[0], got[1]])
	return best


## Teilt am ersten oder letzten Trennzeichen einer Art, das alles erklärt. Sonst an dem mit den wenigsten Lücken.
static func _split(s: String, depth: int) -> Array:
	var best := NOTHING
	for by: String in SPLITS:
		var end := int(by in SENTENCES)
		for at: int in [s.find(by), s.rfind(by)]:
			if at <= 0 or at + by.length() >= s.length():
				continue
			var a := _find(s.left(at + end), depth + 1)
			if not best.is_empty() and a[1].size() >= best[1].size():
				continue
			var b := _find(s.substr(at + by.length()), depth + 1)
			var mid: String = {" und ": [" and ", " y "], " oder ": [" or ", " o "]}.get(by, [by, by])[int(now == "es")]
			best = _better(best, [a[0] + mid.substr(end) + b[0], a[1] + b[1]])
			if best[1].is_empty():
				return best
	return best


## Mit SPRACHE_FEHLT=DATEI schreibt das Spiel jedes Stück auf, für das ein Eintrag fehlt.
static func _note(gaps: Array) -> void:
	if gaps.is_empty() or not OS.has_environment("SPRACHE_FEHLT"):
		return
	var path := OS.get_environment("SPRACHE_FEHLT")
	for g: String in gaps:
		var shape := _shape(g)
		if _missing.has(shape):
			continue
		_missing[shape] = true
		var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		if f != null:
			f.seek_end()
			f.store_line(shape.c_escape())
