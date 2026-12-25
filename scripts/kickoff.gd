extends RefCounted
## Die Entscheidungen vor den Aufträgen. Jede Frage hat ihre eigene Datei unter scripts/choices/, hier steht nur, welche offen ist.

const Choices = preload("res://scripts/choices/index.gd")

var draft                           # draft.gd (ohne Typ wegen gegenseitigem Laden)
var asked: Choices.Choice = null    # der Bildschirm der offenen Frage


## Bei jeder neuen Frage ein neuer Bildschirm, auch nach dem Laden eines Spielstands.
func current() -> Choices.Choice:
	var now: Dictionary = draft.main.camp.question()
	if asked == null or asked.stage != draft.main.camp.plan["stage"] or asked.project != now.get("project"):
		asked = Choices.open(draft)
	return asked


func step() -> void:
	current().step()


func draw() -> void:
	current().draw()
