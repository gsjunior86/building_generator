# Inspector plugin that adds a "Snap to Previous Facade" button to every
# Facade, letting the user re-snap it to the previous sibling's end corner
# after rotating or moving it (see Facade.snap_to_previous()).
@tool
extends EditorInspectorPlugin

func _can_handle(object):
	return object is Facade

func _parse_begin(object):
	var btn = Button.new()
	btn.text = "Snap to Previous Facade"
	btn.tooltip_text = "Place this facade's start corner at the previous facade's end corner"
	# The first facade has no previous sibling to snap to
	btn.disabled = object.get_index() == 0
	btn.pressed.connect(func():
		object.snap_to_previous()
	)

	var sep := HSeparator.new()
	add_custom_control(btn)
	add_custom_control(sep)
