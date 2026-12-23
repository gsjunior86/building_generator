@tool
extends EditorPlugin

var export_building = preload("res://addons/building_generator/scripts/export_ui.gd").new()
var snap_facade = preload("res://addons/building_generator/scripts/snap_ui.gd").new()

func _enter_tree():
	add_custom_type("Building", "Node3D",
	 preload("res://addons/building_generator/scripts/building.gd"), preload("building.png"))
	add_custom_type("Facade", "Node3D",
	 preload("res://addons/building_generator/scripts/facade.gd"), preload("facade.png"))
	add_inspector_plugin(export_building)
	add_inspector_plugin(snap_facade)
	


func _exit_tree():
	remove_custom_type("Facade")
	remove_custom_type("Building")
	remove_inspector_plugin(export_building)
	remove_inspector_plugin(snap_facade)
