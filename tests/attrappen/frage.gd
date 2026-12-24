extends "res://scripts/choices/choice.gd"
## Attrappe für tests/ui/fragen.gd: eine Frage, die ihre Datei selbst nennen würde. Zugleich eine kleine Vorlage.

func title() -> String:
	return "Was macht ihr mit den Motten?"

func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	draft.draw_circle(r.get_center(), 20.0, Style.GOLD if id == "fangen" else Style.DIM)
	return true
