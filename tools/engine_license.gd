extends SceneTree
## Собирает лицензии движка в один файл: их нужно прикладывать к игре.
## godot --headless --path . -s res://tools/engine_license.gd -- <файл>

func _init() -> void:
	var out := "Godot Engine\nhttps://godotengine.org/license\n\n" + Engine.get_license_text() + "\n\n=== Сторонние компоненты движка ===\n"
	for c in Engine.get_copyright_info():
		out += "\n" + c["name"] + "\n"
		for p in c["parts"]:
			for line in p["copyright"]:
				out += "  (c) " + line + "\n"
			out += "  License: " + p["license"] + "\n"
	out += "\n=== Тексты лицензий ===\n"
	var info := Engine.get_license_info()
	for k in info:
		out += "\n--- %s ---\n%s\n" % [k, info[k]]
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(out)
	f.close()
	print("лицензии движка: ", out.length(), " символов")
	quit()
