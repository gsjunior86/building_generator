# Inspector plugin that adds a "Snap to Nearest Facade" button to every
# Facade, letting the user re-snap it to the nearest other facade's
# nearest corner after rotating or moving it (see Facade.snap_to_nearest()).
@tool
extends EditorInspectorPlugin

func _can_handle(object):
	return object is Facade

func _parse_begin(object):
	var btn = Button.new()
	btn.text = "Snap to Nearest Facade"
	btn.tooltip_text = "Place this facade's nearest corner at the nearest other facade's nearest corner"
	# Snapping needs at least one other facade under the same parent
	var parent = object.get_parent()
	btn.disabled = parent == null or parent.get_child_count() < 2
	btn.pressed.connect(func():
		object.snap_to_nearest()
	)

	var sep := HSeparator.new()
	add_custom_control(btn)
	add_custom_control(sep)
