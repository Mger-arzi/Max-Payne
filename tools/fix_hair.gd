extends SceneTree
## Делает короткие волосы на текстуре головы матовыми: иначе мокрая макушка блестит, как пластик.
## godot --headless --path . -s res://tools/fix_hair.gd   (повторный запуск ничего не портит)

func _init() -> void:
	for id in DirAccess.get_directories_at("res://assets/characters"):
		var dir := "res://assets/characters/%s/" % id
		var color := Image.load_from_file(dir + "head_color.png")
		var orm := Image.load_from_file(dir + "head_orm.png")
		if color == null or orm == null:
			continue
		color.convert(Image.FORMAT_RGB8)
		orm.convert(Image.FORMAT_RGB8)
		color.resize(orm.get_width(), orm.get_height(), Image.INTERPOLATE_BILINEAR)
		var n := 0
		for y in int(orm.get_height() * 0.45):
			for x in orm.get_width():
				var l := color.get_pixel(x, y).get_luminance()
				var hair := 1.0 - smoothstep(0.16, 0.3, l)
				if hair > 0.0:
					var o := orm.get_pixel(x, y)
					o.g = maxf(o.g, lerpf(o.g, 0.96, hair))
					orm.set_pixel(x, y, o)
					n += 1
		orm.save_png(dir + "head_orm.png")
		print(id, " ", orm.get_size(), " волос: ", n)
	quit()
