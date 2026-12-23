@tool
extends EditorPlugin
## Godot запекает LightmapGI только из редактора. Помощник открывает уровень,
## нажимает кнопку запекания, сохраняет сцену и закрывает редактор.
## Срабатывает только с аргументом: godot --editor --path . -- bake

const SCENE := "res://world/level.tscn"
const DATA := "res://world/level.lmbake"


func _enter_tree() -> void:
	if "bake" in OS.get_cmdline_user_args():
		_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	while EditorInterface.get_resource_filesystem().is_scanning():
		await tree.create_timer(0.3).timeout
	await tree.create_timer(1.0).timeout
	EditorInterface.open_scene_from_path(SCENE)
	for i in 10:
		await tree.process_frame
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		print("BAKE: сцена не открылась")
		tree.quit(1)
		return
	var lm := root.get_node("Lightmap") as LightmapGI
	if lm.light_data == null:
		var d := LightmapGIData.new()
		ResourceSaver.save(d, DATA)
		d.take_over_path(DATA)
		lm.light_data = d
	EditorInterface.get_selection().clear()
	EditorInterface.edit_node(lm)
	for i in 5:
		await tree.process_frame
	var plugin: Object = null
	for n in EditorInterface.get_base_control().get_parent().find_children("*", "LightmapGIEditorPlugin", true, false):
		plugin = n
	if plugin == null:
		for n in tree.root.find_children("*", "LightmapGIEditorPlugin", true, false):
			plugin = n
	print("BAKE: плагин ", plugin)
	var t := Time.get_ticks_msec()
	if plugin:
		plugin.call("_bake")
	print("BAKE: ", (Time.get_ticks_msec() - t) / 1000.0, " с, данные ", lm.light_data, " ", lm.light_data.get_user_count() if lm.light_data else -1)
	EditorInterface.save_scene()
	await tree.create_timer(0.5).timeout
	tree.quit()
