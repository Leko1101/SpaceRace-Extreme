extends SceneTree
## Malt das Symbol der Mac-App mit den Zeichnungen des Spiels nach tools/mac/symbol.png. Nur nötig, wenn es anders aussehen soll.
## Aufruf (braucht einen Bildschirm): godot --path . -s tools/mac/symbol.gd

const Art = preload("res://scripts/art.gd")
const Parts = preload("res://scripts/parts.gd")
const Style = preload("res://scripts/style.gd")
const Tex = preload("res://scripts/textures.gd")

func _initialize() -> void:
	var main = load("res://scenes/main.tscn").instantiate()     # rechnet den Mond aus
	root.add_child(main)
	while not Tex.ready(): await process_frame
	var paper := SubViewport.new()
	paper.size = Vector2i(1024, 1024); paper.transparent_bg = true; paper.msaa_2d = Viewport.MSAA_8X; paper.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(paper)
	var c := Control.new(); c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	paper.add_child(c)
	c.draw.connect(paint.bind(c))
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	paper.get_texture().get_image().save_png("res://tools/mac/symbol.png")
	quit()

## Apple lässt rund um die abgerundete Fläche 100 Pixel Rand.
func paint(c: Control) -> void:
	var back := StyleBoxFlat.new(); back.bg_color = Style.SKIES[2][1]; back.set_corner_radius_all(185); back.corner_detail = 24
	c.draw_style_box(back, Rect2(100, 100, 824, 824))
	for s in [Vector2(220, 260), Vector2(330, 170), Vector2(190, 520), Vector2(300, 770), Vector2(800, 640), Vector2(760, 800), Vector2(480, 200)]: c.draw_circle(s, 6.0, Style.TEXT)
	var pts := PackedVector2Array(); var uvs := PackedVector2Array()
	for k in 128:
		var d := Vector2.from_angle(TAU * k / 128.0); pts.append(Vector2(690, 330) + d * 175.0); uvs.append(d * 0.5 + Vector2(0.5, 0.5))
	c.draw_colored_polygon(pts, Color.WHITE, uvs, Tex.moon())
	var segs := Parts.build_segments(["kapsel", "schirm", "tank_m", "merkur"], {})
	var tall := Parts.total_height(segs); var s := 520.0 / tall; var rot := 0.5; var at := Vector2(480, 560); var along := Vector2.UP.rotated(rot)
	c.draw_set_transform(at - along * tall * 0.5 * s, rot)
	for k in [[1.0, 1.0, Style.FLAME], [0.5, 0.6, Style.HEAT_HOT]]:
		c.draw_colored_polygon(PackedVector2Array([Vector2(-s * 0.45 * k[0], -2), Vector2(s * 0.45 * k[0], -2), Vector2(0, 190.0 * k[1])]), k[2])
	c.draw_set_transform(Vector2.ZERO)
	Art.outline(c, at, rot, s, segs, 0.0, Style.BACK_MENU, 10.0)
	Art.rocket(c, at, rot, s, segs, 0.0, 0.0, Style.PLAYERS[0])
