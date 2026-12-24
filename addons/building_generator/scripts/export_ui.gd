# inspector_plugin.gd
@tool
extends EditorInspectorPlugin

func _can_handle(object):
	return object is Building

func _parse_begin(object):
	var btn = Button.new()
	btn.text = "Export"
	btn.tooltip_text = "Export this building as MultiMeshInstance 3D"
	# Nothing to export until at least one facade exists
	btn.disabled = not object.get_children().any(func(c): return c is Facade)
	btn.pressed.connect(func():
		object.export_mesh()
	)

	var sep := HSeparator.new()
	add_custom_control(btn)
	add_custom_control(sep)
