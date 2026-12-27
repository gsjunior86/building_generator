@tool
extends Node3D

class_name Facade

@export_group("General Properties")
## Mesh used by every floor/column instance of this facade.
## Loaded from the selected model's .res file and deep-duplicated so each
## facade owns its mesh and materials (see duplicate_mesh_with_materials()).
var mesh: ArrayMesh:
	set(value):
		var mesh_path: String = selected_model_path.path_join(model).path_join(model + ".res")  # or .tres, .obj, etc.
		if ResourceLoader.exists(mesh_path):
			mesh = duplicate_mesh_with_materials(load(mesh_path).duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as ArrayMesh)
		else:
			push_warning("Mesh not found at: " + mesh_path)
			mesh = null
		_apply_material_overrides()
		notify_property_list_changed()


## Mesh used by the floor-1 instances when a model from the style's
## optional "_ground" folder is selected (see [member ground_model]).
## Loaded and deep-duplicated like [member mesh]. Clears silently when no
## ground model is selected.
var ground_mesh: ArrayMesh:
	set(value):
		var mesh_path: String = selected_ground_model_path.path_join(ground_model).path_join(ground_model + ".res")  # or .tres, .obj, etc.
		if ResourceLoader.exists(mesh_path):
			ground_mesh = duplicate_mesh_with_materials(load(mesh_path).duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as ArrayMesh)
		else:
			if ground_model != "":
				push_warning("Ground mesh not found at: " + mesh_path)
			ground_mesh = null
		_apply_material_overrides()
		notify_property_list_changed()


var models_path:= "res://addons/building_generator/models/countries/{0}"
#@export var floors: int = 1:
	#set(value):
		#value = max(1,value)
		#if is_ready:
			#if value > (get_parent() as Building).floors:
				#add_floors(value)
			#elif value < (get_parent() as Building).floors:
				#print('removing...')
				#remove_floor(abs((get_parent() as Building).floors - value))
		#floors = value
## Number of columns in the facade grid (minimum 1). Increasing it calls
## add_columns(), decreasing it calls remove_columns(); afterwards the
## following facades are shifted by the distance this facade's end corner
## moved (see _shift_followers()), so manually snapped corners survive.
@export var columns: int = 1:
	set(value):
		value = max(1,value)
		var end_before := _end_corner() if is_ready else Vector3.ZERO
		if is_ready:
			if value > columns:
				add_columns(value)
			elif value < columns:
				remove_columns(abs(columns - value))
		columns = value
		if is_ready:
			_shift_followers(_end_corner() - end_before)

## Country whose style set this facade uses. Changing it resets
## [member style] so a new style can be picked from that country's directory.
## Listed as an enum by _get_property_list() from the country directories.
var country: String = "Brazil":
	set(value):
		country = value
		style = ""
		notify_property_list_changed()
		


var misc: Dictionary = {} as Dictionary[String, bool]
## Per-surface material overrides (surface name → Material), applied to
## the facade's shared mesh and therefore to every floor/column instance.
## Editable in the inspector via the dynamic "materials/<surface>" slots.
var mesh_materials: Dictionary = {} as Dictionary[String, Material]
## Per-surface material overrides for the ground-floor mesh (surface
## name → Material). Editable via the dynamic "floor_materials/<surface>"
## slots, shown after the mesh materials.
var floor_materials: Dictionary = {} as Dictionary[String, Material]
var misc_config: MiscConfig = null
var is_building_parent: bool = true
## Set once this facade has been auto-placed after its previous sibling.
## Persisted with the scene (via @export_storage, so it is saved but never
## shown in the inspector), so reloaded facades keep their saved —
## possibly manual — transform instead of being re-snapped on _ready().
## Scenes saved before this flag existed are re-placed once (a no-op,
## since they were already snapped) and store it on the next save.
@export_storage var _placed := false

## Handles the dynamic inspector properties.
## For "materials/<surface>": stores the override in [member materials] and
## applies it to the shared mesh; clearing the slot reloads the mesh to
## restore the original material.
## For "misc_items/<name>": toggling one on stores it in [member misc] and
## adds that item as a child of every column mesh; toggling it off removes
## it again (see ItemConfig.add_item_as_children). The items themselves are
## never saved; on scene load they are rebuilt from the stored toggles by
## _reapply_misc_items().
func _set(property: StringName, value) -> bool:
	if Engine.is_editor_hint():
		if property.begins_with("mesh_materials/"):
			var surface_name := property.trim_prefix("mesh_materials/")
			if value == null:
				mesh_materials.erase(surface_name)
				# The mesh setter reloads the mesh from the model file,
				# restoring the original material before re-applying overrides
				if selected_model_path != "":
					self.mesh = mesh
			else:
				mesh_materials[surface_name] = value
				_apply_material_overrides()
			return true
		if property.begins_with("floor_materials/"):
			var surface_name := property.trim_prefix("floor_materials/")
			if value == null:
				floor_materials.erase(surface_name)
				if selected_ground_model_path != "":
					self.ground_mesh = ground_mesh
			else:
				floor_materials[surface_name] = value
				_apply_material_overrides()
			return true
		var key = property.trim_prefix("misc_items/")
		if(value == null):
			return false		
		if property.begins_with("misc_items/") && ((misc != null && misc.is_empty()) || (!misc.has(key) || misc[key] == false)):
			misc[key] = value
			if(misc_config != null):
				misc_config.sub_configs[key].add_item_as_children(key, self, false, ground_mesh != null)
			return true
		elif property.begins_with("misc_items/") && (misc_config != null && misc.has(key)):
			misc[key] = value
			misc_config.sub_configs[key].add_item_as_children(key, self, true, ground_mesh != null)
			return false
	
	
	return false

## Returns the current value of a dynamic property: the stored override
## (or the mesh's current surface material) for "materials/<surface>",
## the toggle state for "misc_items/<name>", or null otherwise.
func _get(property: StringName):
	var prop := String(property)
	if prop.begins_with("mesh_materials/"):
		var surface_name := prop.get_slice("/", 1)
		if mesh_materials.has(surface_name):
			return mesh_materials[surface_name]
		if mesh != null:
			for i in mesh.get_surface_count():
				if mesh.surface_get_name(i) == surface_name:
					return mesh.surface_get_material(i)
		return null
	if prop.begins_with("floor_materials/"):
		var surface_name := prop.get_slice("/", 1)
		if floor_materials.has(surface_name):
			return floor_materials[surface_name]
		if ground_mesh != null:
			for i in ground_mesh.get_surface_count():
				if ground_mesh.surface_get_name(i) == surface_name:
					return ground_mesh.surface_get_material(i)
		return null
	if prop.begins_with("misc_items/"):
		var key := prop.get_slice("/", 1)
		return misc.get(key)
	return null
	
## Style within the selected [member country] (e.g. "art_deco").
## Listed as an enum by _get_property_list(); cleared when country changes.
var style: String = "":
	set(value):
		#if value:
			#var formatted_base_country = models_path.format([country])
			#dir = DirAccess.open(formatted_base_country + "/{0}".format([value]))
		style = value
		notify_property_list_changed()
		
## Model within the selected [member style]. Setting it resolves the
## model's .res file, loads it into [member mesh], then refreshes every
## floor/column instance via update_instances().
var model: String = "":
	set(value):
		model = value
		if country and style and model:
			var formatted_base_country = models_path.format([country])
			var dir_path = formatted_base_country.path_join(style)
			if DirAccess.dir_exists_absolute(dir_path):
				var dir = DirAccess.open(dir_path)
				selected_model_path = dir.get_current_dir()
				
				# Try to load mesh with better error handling
				var mesh_path = selected_model_path.path_join(model).path_join(model + ".res")
				if ResourceLoader.exists(mesh_path):
					var loaded_mesh = load(mesh_path)
					if loaded_mesh is ArrayMesh:
						self.mesh = loaded_mesh
					else:
						push_warning("Loaded resource is not an ArrayMesh: " + mesh_path)
				else:
					push_warning("Mesh file not found: " + mesh_path)
			else:
				push_warning("Style directory not found: " + dir_path)
		
		update_instances()
		notify_property_list_changed()
var selected_model_path: String = ""

## Ground-floor model from the style's optional "_ground" folder. The
## ground floor is an extra floor below floor 1 (instances named floor_0)
## and follows the column count. Selecting "<Nothing>" removes it again.
var ground_model: String = "":
	set(value):
		ground_model = value
		if ground_model == "" or ground_model == "Nothing":
			ground_mesh = null
			remove_ground_instances()
		elif country and style:
			var dir_path = models_path.format([country]).path_join(style).path_join("_ground")
			if DirAccess.dir_exists_absolute(dir_path):
				var dir = DirAccess.open(dir_path)
				selected_ground_model_path = dir.get_current_dir()
				
				# Try to load mesh with better error handling
				var mesh_path = selected_ground_model_path.path_join(ground_model).path_join(ground_model + ".res")
				if ResourceLoader.exists(mesh_path):
					var loaded_mesh = load(mesh_path)
					if loaded_mesh is ArrayMesh:
						self.ground_mesh = loaded_mesh
					else:
						push_warning("Loaded resource is not an ArrayMesh: " + mesh_path)
				else:
					push_warning("Mesh file not found: " + mesh_path)
			# While the scene is loading, the saved children don't exist yet;
			# _ready() calls add_ground_instances() instead
			if is_inside_tree():
				add_ground_instances()
		
		update_instances()
		notify_property_list_changed()
var selected_ground_model_path: String = ""

## Builds the dynamic inspector properties: the country and style enums,
## the model enum for the chosen style, a read-only mesh preview, one
## "mesh_materials/<surface>" material slot per mesh surface, the
## ground_model enum plus "floor_materials/<surface>" slots when the style
## has a "_ground" folder, and one "misc_items/<name>" toggle per misc
## item the model supports.
func _get_property_list() -> Array[Dictionary]:
	var props: Array[Dictionary] = []
	if is_ready:
		var country_options := _get_countries()
		if country_options.size() > 0:
			if country == "":
				country = country_options.get(0)
			props.append({
				"name": "country",
				"type": TYPE_STRING,
				"hint": PROPERTY_HINT_ENUM,
				"hint_string": ",".join(country_options),
				"usage": PROPERTY_USAGE_DEFAULT
			})
		if country != "None":
			var style_options := _get_styles_for_country(country)
			if style_options.size() > 0:
				if style == "":
					style = style_options.get(0)
				var styles_hint_string := ",".join(style_options)\
					 if style_options.size() > 0 else "None"
				props.append({
						"name": "style",
						"type": TYPE_STRING,
						"hint": PROPERTY_HINT_ENUM,
						"hint_string": styles_hint_string,
						"usage": PROPERTY_USAGE_DEFAULT
					})
			
		
		
		if style != "":
			var models_options := _get_model_for_styles(country, style)
			if models_options.size() > 0:
				if model == "":
					self.model = models_options.get(0)
				var model_hint_string := ",".join(models_options)
				props.append({
					"name": "model",
					"type": TYPE_STRING,
					"hint": PROPERTY_HINT_ENUM,
					"hint_string": model_hint_string,
					"usage": PROPERTY_USAGE_DEFAULT
				})
				
		if model != "":
			props.append({
				"name": "mesh",
				"type": TYPE_OBJECT,
				"hint": PROPERTY_HINT_RESOURCE_TYPE,
				"hint_string": "ArrayMesh",
				#"usage": PROPERTY_USAGE_DEFAULT
				"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY
			})
			
		if mesh != null:
			for i in mesh.get_surface_count():
				var surface_name := mesh.surface_get_name(i)
				if surface_name == "":
					surface_name = "surface_" + str(i)
				props.append({
					"name": "mesh_materials/" + surface_name,
					"type": TYPE_OBJECT,
					"hint": PROPERTY_HINT_RESOURCE_TYPE,
					"hint_string": "Material",
					"usage": PROPERTY_USAGE_DEFAULT
				})
				
		if style != "":
			var ground_models_options := _get_ground_models_matching_width()
			if ground_models_options.size() > 0:
				ground_models_options.push_front("Nothing")
				if ground_model == "" or not ground_models_options.has(ground_model):
					self.ground_model = "Nothing"
				var model_hint_string := ",".join(ground_models_options)
				props.append({
					"name": "ground_model",
					"type": TYPE_STRING,
					"hint": PROPERTY_HINT_ENUM,
					"hint_string": model_hint_string,
					"usage": PROPERTY_USAGE_DEFAULT
				})
			elif ground_model != "":
				# The selected style has no "_ground" folder
				self.ground_model = ""
			
		if ground_mesh != null:
			props.append({
				"name": "ground_mesh",
				"type": TYPE_OBJECT,
				"hint": PROPERTY_HINT_RESOURCE_TYPE,
				"hint_string": "ArrayMesh",
				"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY
			})
			for i in ground_mesh.get_surface_count():
				var surface_name := ground_mesh.surface_get_name(i)
				if surface_name == "":
					surface_name = "surface_" + str(i)
				props.append({
					"name": "floor_materials/" + surface_name,
					"type": TYPE_OBJECT,
					"hint": PROPERTY_HINT_RESOURCE_TYPE,
					"hint_string": "Material",
					"usage": PROPERTY_USAGE_DEFAULT
				})
			
			
		if model !="" and style != "" and country != "None":
			misc_config = MiscConfig.new().load_config(country + "/" + style + "/" + model)
			
			if misc_config != null:
				for item in misc_config.sub_configs.keys():
					props.append({
							"name": "misc_items/" + item,
							"type": TYPE_BOOL,
							"usage": PROPERTY_USAGE_DEFAULT
						})
				

	return props
	

## Returns the sorted names of all available country directories.
func _get_countries() -> Array[String]:
	var dir = DirAccess.open("res://addons/building_generator/models/countries")
	var ret: Array[String] = []
	if dir:
		for d in dir.get_directories():
			ret.append(d)
		ret.sort()
	return ret

## Returns the names of the style directories available under the given
## country, or an empty list if the country directory can't be opened.
func _get_styles_for_country(country_name: String) -> Array[String]:
	var dir = DirAccess.open(models_path.format([country_name]))
	var ret :Array[String] = []
	if dir:
		for d in dir.get_directories():
			ret.append(d)
	return ret

## Returns the sorted names of the model directories available under the
## given country/style pair, or under its "_ground" subfolder when
## [param ground] is true. Directories starting with "_" are only listed
## in ground mode. A missing "_ground" folder is normal and
## returns an empty list silently; a missing model folder warns.
func _get_model_for_styles(country_name: String, style: String, ground: bool = false) -> Array[String]:
	var formatted_base_country = models_path.format([country_name])
	var dir_path = formatted_base_country.path_join(style).path_join("_ground") if ground else formatted_base_country.path_join(style) 
	if not DirAccess.dir_exists_absolute(dir_path):
		if not ground:
			push_warning("Directory does not exist: " + dir_path)
		return []
		
	var dir = DirAccess.open(dir_path)
	var ret: Array[String] = []
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if dir.current_is_dir() and not file_name.begins_with(".") and (ground or not file_name.begins_with("_")):
				ret.append(file_name)
			file_name = dir.get_next()
		dir.list_dir_end()
		ret.sort()
	return ret

## Cache of mesh Z widths (aabb.size.z) by .res path, so the inspector
## doesn't reload every candidate model on each property list rebuild.
static var _width_cache: Dictionary = {}

## Returns the Z width of the mesh at the given .res path, loading and
## caching it on first access. Returns -1 when the mesh can't be loaded.
static func _mesh_width(mesh_path: String) -> float:
	if _width_cache.has(mesh_path):
		return _width_cache[mesh_path]
	var width := -1.0
	if ResourceLoader.exists(mesh_path):
		var res = load(mesh_path)
		if res is ArrayMesh:
			width = res.get_aabb().size.z
	_width_cache[mesh_path] = width
	return width

## Returns the ground models whose Z width matches the selected model's
## mesh width (within a small tolerance), so only ground models that tile
## with the current columns are offered in the dropdown. Falls back to
## the full list when no model is selected.
func _get_ground_models_matching_width() -> Array[String]:
	var all := _get_model_for_styles(country, style, true)
	if mesh == null:
		return all
	const TOLERANCE := 0.01
	var target := mesh.get_aabb().size.z
	var base_path := models_path.format([country]).path_join(style).path_join("_ground")
	var ret: Array[String] = []
	for candidate in all:
		var width := _mesh_width(base_path.path_join(candidate).path_join(candidate + ".res"))
		if width < 0.0 or abs(width - target) <= TOLERANCE:
			ret.append(candidate)
	return ret


static var name_format = "column_{0}_floor_{1}"
var is_ready = true



## Connects the tree_entered signal to initialize() the first time this
## node enters the tree.
func _enter_tree():
	if not tree_entered.is_connected(initialize):
		tree_entered.connect(initialize)
	
## Builds the floor/column grid and, for a freshly added facade only,
## positions it corner-to-corner with the previous facade (see
## _place_after()). "Freshly added" is detected via the persisted
## [member _placed] flag: the floor instances are internal children (see
## [method add_floors]) and are never written to the scene file, so a
## child-count check can't tell new and reloaded facades apart. Reloaded
## facades have _placed stored and keep their saved — possibly manual —
## transform untouched.
##
## Misc items are then re-applied from the saved [member misc] toggles.
## Since saving requires an unbroken owner chain up to the scene root, the
## misc items parented to the internal floors can't be saved either. Only
## the on/off toggles persist (they are dynamic properties), and the
## "misc_items/<name>" setters run during scene instantiation, before the
## floors exist, so re-applying here is the only point where the items can
## be rebuilt. Note that the random variant/position is re-rolled on every
## reload.
func _ready() -> void:
	add_floors((get_parent() as Building).floors, true)
	add_ground_instances()
	_reapply_misc_items()
	var my_index := get_index()
	if _placed or my_index == 0:
		return
	var lastFacade: Facade = get_parent().get_child(my_index - 1) as Facade
	if lastFacade == null:
		return
	_place_after(lastFacade)
	_placed = true

## Snaps this facade to the nearest other facade under the same Building,
## in whichever direction is closest: this facade's start corner meets the
## other's end corner (see _place_after()), or this facade's end corner
## meets the other's start corner (see _place_before()) — so a facade
## dragged to the opposite side of the chain snaps there instead of being
## tied to its sibling order. When the anchor is the previous sibling,
## the following facades are shifted by however far this facade's end
## corner moved, so the chain stays attached; otherwise the other facades
## are left untouched. Called from the "Snap to Nearest Facade" inspector
## button (scripts/snap_ui.gd).
func snap_to_nearest() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var my_start: Vector3 = transform * Vector3(0, 0, get_start_z())
	var my_end := _end_corner()
	var best: Facade = null
	var best_forward := true
	var best_d := INF
	for sibling in parent.get_children():
		var f := sibling as Facade
		if f == null or f == self:
			continue
		var d_forward: float = my_start.distance_to(f._end_corner())
		if d_forward < best_d:
			best_d = d_forward
			best = f
			best_forward = true
		var d_backward: float = my_end.distance_to(f.transform * Vector3(0, 0, f.get_start_z()))
		if d_backward < best_d:
			best_d = d_backward
			best = f
			best_forward = false
	if best == null:
		return
	var end_before := _end_corner()
	if best_forward:
		_place_after(best)
	else:
		_place_before(best)
	if best_forward and best.get_index() == get_index() - 1:
		_shift_followers(_end_corner() - end_before)

## Rebuilds the misc items for every toggle stored as enabled in
## [member misc]. Called by _ready() after the floor grid exists, so
## scenes saved with active misc items are restored on load (see the
## [method _ready] documentation for why items can't be saved directly).
func _reapply_misc_items() -> void:
	if misc.is_empty():
		return
	if misc_config == null:
		misc_config = MiscConfig.new().load_config(country + "/" + style + "/" + model)
	if misc_config == null:
		return
	for key in misc:
		if misc[key] and misc_config.sub_configs.has(key):
			misc_config.sub_configs[key].add_item_as_children(key, self, false, ground_mesh != null)
		
		
## Returns true if a direct child with the given name exists.
func _has_children(name: String) -> bool:
	for child in get_children(true):
		if child.name == name:
			return true
	return false;


## Deep-duplicates a mesh and each of its surface materials, so edits to
## one facade's mesh or materials never affect other facades built from
## the same source resource.
func duplicate_mesh_with_materials(original_mesh: Mesh) -> Mesh:
	var unique_mesh: ArrayMesh = original_mesh.duplicate(true) # deep copy

	# Ensure every surface material is unique
	for surface in range(unique_mesh.get_surface_count()):
		var mat := unique_mesh.surface_get_material(surface)
		if mat:
			unique_mesh.surface_set_material(surface, mat.duplicate())
	return unique_mesh

## Applies the stored material overrides to both meshes, matching surfaces
## by name: [member mesh_materials] to [member mesh] and
## [member floor_materials] to [member ground_mesh].
func _apply_material_overrides() -> void:
	_apply_materials_to(mesh, mesh_materials)
	_apply_materials_to(ground_mesh, floor_materials)

## Applies the given material overrides (surface name → Material) to the
## target mesh. Overrides whose surface doesn't exist in the mesh
## (e.g. after a model swap) are ignored.
func _apply_materials_to(target: ArrayMesh, overrides: Dictionary) -> void:
	if target == null:
		return
	for i in target.get_surface_count():
		var surface_name := target.surface_get_name(i)
		if overrides.has(surface_name):
			target.surface_set_material(i, overrides[surface_name])

## Returns the mesh used by the given floor: the ground mesh for floor 0
## when one is selected, the main mesh otherwise (floors are 1-based).
func _mesh_for_floor(floor_num: int) -> ArrayMesh:
	return ground_mesh if floor_num == 0 and ground_mesh != null else mesh

## Returns the model path stored as metadata on each instance, used by
## Building.export_mesh() to group instances by model.
func _model_path_for_floor(floor_num: int) -> String:
	if floor_num == 0 and ground_mesh != null:
		return country + "/" + style + "/_ground/" + ground_model
	return country + "/" + style + "/" + model

## Returns the Y position of the given floor. Floors are stacked by
## vertex-snapping rather than by their bounding boxes: each floor is
## offset so its AABB bottom rests on the highest vertex of the floor
## below that lies within its footprint (see _seam_top_y()). This keeps
## parts flush even when a mesh's origin or AABB top doesn't sit at the
## visible seam — e.g. a ground model whose AABB top comes from an
## interior parapet that the wall model above never touches.
## The ground floor (floor 0) keeps its authored height (position 0).
func _floor_y(floor_num: int) -> float:
	if floor_num <= 0:
		return 0.0
	var first_floor := 0 if ground_mesh != null else 1
	var y := 0.0
	for f in range(first_floor, floor_num):
		var lower := _mesh_for_floor(f)
		var upper := _mesh_for_floor(f + 1)
		if lower == null or upper == null:
			break
		y += _seam_top_y(lower, upper) - upper.get_aabb().position.y
	return y

## Returns the highest Y among [param lower]'s vertices that lie within
## [param upper]'s X/Z footprint (slightly expanded to catch vertices
## sitting exactly on the seam plane). This is the surface the upper
## floor actually rests on; vertices outside the footprint — such as an
## interior parapet that inflates the lower mesh's AABB — are ignored.
## Falls back to the AABB top when no vertex overlaps the footprint.
func _seam_top_y(lower: ArrayMesh, upper: ArrayMesh) -> float:
	const MARGIN := 0.02
	var fp := upper.get_aabb()
	var top := -INF
	for s in lower.get_surface_count():
		var verts: PackedVector3Array = lower.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for v in verts:
			if v.y > top \
			and v.x >= fp.position.x - MARGIN and v.x <= fp.end.x + MARGIN \
			and v.z >= fp.position.z - MARGIN and v.z <= fp.end.z + MARGIN:
				top = v.y
	return top if top > -INF else lower.get_aabb().end.y

## Returns the Z position of the given column for the given mesh. The
## instance is offset so its AABB start lands exactly on the column grid
## line (col * width), rather than its origin. Meshes whose origin isn't
## at their start corner therefore still tile flush with their neighbors.
func _column_z(col: int, floor_mesh: ArrayMesh) -> float:
	var aabb := floor_mesh.get_aabb()
	return col * aabb.size.z - aabb.position.z


## Removes the top [param n] floors from every column of the grid.
## Called by Building when its floor count decreases.
func remove_floor(n: int):
	var fl = (get_parent() as Building).floors
	var offset = abs(fl - n)
	for column in columns:
		for floor in fl:
			if floor+1 > offset:
				var name = name_format.format([column,floor+1])
				remove_child(get_node(name))
	notify_property_list_changed()

## Removes the last [param n] columns (across every floor) from the grid,
## including their ground-floor instances.
func remove_columns(n: int):
	var fl = (get_parent() as Building).floors
	var offset = abs(columns - n)
	for column in columns:
		for floor in fl:
			if column >= offset:
				var name = name_format.format([column,floor+1])
				remove_child(get_node(name))
	remove_ground_instances(offset)
	notify_property_list_changed()			
		
	
	#for child in childrens:
		#if count < n:
			#remove_child(child)
			#count+=1
			
## Adds mesh instances up to [param floor_count] floors — starting at
## floor 1 on the first build, or at the building's current floor count
## when floors are added later. Floor 1 uses the ground mesh when one is
## selected (see [member ground_model]). Instances are named with
## name_format, snapped to the grid by their bounding boxes (see
## _floor_y()/_column_z()), and added as internal children so
## they stay out of the scene dock and are never saved to the scene file
## (they are rebuilt by _ready() on every load); ones that already exist
## are left untouched.
func add_floors(floor_count: int, first_time: bool = false):
	#if get_child_count() == 0:
		#floor_count = 1
	if !mesh == null:
		for floor in range(1 if first_time else (get_parent() as Building).floors, floor_count+1):
			var floor_mesh := _mesh_for_floor(floor)
			for col in columns:
				var name = name_format.format([col,floor])
				var floor3D = MeshInstance3D.new()
				floor3D.name = name
				floor3D.set_meta("model", _model_path_for_floor(floor))
				floor3D.set_mesh(floor_mesh)
				floor3D.position = Vector3(0, _floor_y(floor), _column_z(col, floor_mesh))
				var node = get_node_or_null(name)
				if node == null:
					#add_child(floor3D)
					add_child(floor3D, false, Node.INTERNAL_MODE_BACK)
		
	notify_property_list_changed()
		
## Adds columns from the current column count up to [param col_count],
## creating one mesh instance per floor in each new column. Floor-1
## instances use the ground mesh when one is selected.
func add_columns(col_count: int):
	if !mesh == null:
		for col in range(columns, col_count):
			for floor in (get_parent() as Building).floors:
				var floor_num := floor + 1
				var floor_mesh := _mesh_for_floor(floor_num)
				var name = name_format.format([col,floor_num])
				var floor3D = MeshInstance3D.new()
				floor3D.set_meta("model", _model_path_for_floor(floor_num))
				floor3D.name = name
				floor3D.set_mesh(floor_mesh)
				floor3D.position = Vector3(0, _floor_y(floor_num), _column_z(col, floor_mesh))
				#add_child(floor3D)
				add_child(floor3D, false, Node.INTERNAL_MODE_BACK)
				notify_property_list_changed()
		add_ground_instances(columns, col_count)
	
## Adds one ground-floor instance (floor 0) per column in
## [param from_col]..[param to_col] (all columns by default), skipping
## ones that already exist. Like the regular floors, instances are
## internal children and are rebuilt by _ready() on every load. Called
## when a ground model is selected and after columns are added, so the
## ground floor always follows the column count.
func add_ground_instances(from_col: int = 0, to_col: int = -1):
	if ground_mesh == null:
		return
	if to_col < 0:
		to_col = columns
	for col in range(from_col, to_col):
		var name = name_format.format([col, 0])
		if get_node_or_null(name) != null:
			continue
		var floor3D = MeshInstance3D.new()
		floor3D.name = name
		floor3D.set_meta("model", _model_path_for_floor(0))
		floor3D.set_mesh(ground_mesh)
		floor3D.position = Vector3(0, 0, _column_z(col, ground_mesh))
		add_child(floor3D, false, Node.INTERNAL_MODE_BACK)

## Removes the ground-floor (floor 0) instances, optionally only from
## [param from_col] upwards (used when columns are removed).
func remove_ground_instances(from_col: int = 0):
	for col in range(from_col, columns):
		var node = get_node_or_null(name_format.format([col, 0]))
		if node != null:
			remove_child(node)
	notify_property_list_changed()
	
		
## Swaps the mesh of every floor/column instance and recomputes each
## instance's grid position using the new mesh's size. When a ground mesh
## is selected, the ground (floor 0) instances use it and the regular
## floors stack on top of its height.
## The repositioning is needed because instance positions are derived from
## the mesh width/height: without it, picking a wider or narrower mesh
## would leave gaps or overlaps inside this facade. Finishes by shifting
## the following facades by however far this facade's end corner moved
## (see _shift_followers()).
func update_instances():
	if mesh == null:
		return
	var building := get_parent() as Building
	if building == null:
		return
	var end_before := _end_corner()
	for floor in range(0 if ground_mesh != null else 1, building.floors + 1):
		var floor_mesh := _mesh_for_floor(floor)
		for col in columns:
			var node := get_node_or_null(name_format.format([col, floor])) as MeshInstance3D
			if node == null:
				continue
			node.set_mesh(floor_mesh)
			node.set_meta("model", _model_path_for_floor(floor))
			node.position = Vector3(0, _floor_y(floor), _column_z(col, floor_mesh))
	_shift_followers(_end_corner() - end_before)
		
## Returns this facade's end corner (the far edge of its last column) in
## parent space, i.e. run through this facade's transform so rotation is
## accounted for.
func _end_corner() -> Vector3:
	return transform * Vector3(0, 0, _local_end_z())

## Translates every facade that comes after this one in the parent
## Building by [param delta]. Used instead of re-deriving follower
## positions from scratch (see _place_after()) when this facade grows or
## shrinks: straight runs stay flush because the delta is exactly the
## added/removed width, and any manual offset the user made (e.g. a
## vertex-snapped corner) is preserved because followers only translate.
func _shift_followers(delta: Vector3) -> void:
	if delta.is_zero_approx():
		return
	var parent := get_parent()
	if parent == null:
		return
	for i in range(get_index() + 1, parent.get_child_count()):
		var next := parent.get_child(i) as Facade
		if next == null:
			continue
		next.position += delta

## Returns the Z coordinate, in local space, of the far edge of this
## facade's last column. Both the top floor and the ground floor (when
## present) are considered, since their meshes may differ in width.
## Returns 0 when the grid or mesh isn't available yet (e.g. while a
## scene is still loading).
func _local_end_z() -> float:
	var building := get_parent() as Building
	if building == null:
		return 0.0
	var end_z := 0.0
	var floors_to_check := [0, building.floors] if ground_mesh != null else [building.floors]
	for floor_num in floors_to_check:
		var last_mesh := get_node_or_null(name_format.format([columns - 1, floor_num])) as MeshInstance3D
		if last_mesh != null and last_mesh.mesh != null:
			end_z = max(end_z, last_mesh.position.z + last_mesh.mesh.get_aabb().end.z)
	return end_z

## Positions this facade so its start corner coincides with the previous
## facade's end corner, in parent space. Because the corners are computed
## through each facade's transform, rotated facades (e.g. 45° corners) are
## handled: the offset follows the previous facade's facing direction.
## When the chain turns, the facades are anchored wall edge to wall edge
## instead of by the x = 0 line: the previous facade's end corner meets
## this facade's start corner. The previous facade's anchor is its
## wall-face vertices (see _wall_x()) rather than the raw bounding box,
## so protruding sills and balconies stick out past the join instead of
## inflating it; which side flips with the turn direction. This facade's
## anchor is whichever of its edges is nearest to that corner (see
## _nearest_edge_x()), so box-like meshes snap their back or front edge
## depending on where the facade was placed. Y is left untouched, and
## straight runs are unaffected. Used by _ready() and by
## snap_to_nearest(); other changes shift followers instead (see
## _shift_followers()), so manual adjustments are never overwritten.
func _place_after(prev: Facade) -> void:
	var prev_end: Vector3 = prev.transform * Vector3(0, 0, prev._local_end_z())
	var start_offset: Vector3 = transform.basis * Vector3(0, 0, get_start_z())
	position = Vector3(prev_end.x - start_offset.x, position.y, prev_end.z - start_offset.z)
	var turn := prev.transform.basis.z.cross(transform.basis.z).y
	if abs(turn) > 0.001 and mesh != null and prev.mesh != null:
		var prev_fallback := prev.mesh.get_aabb().end.x if turn > 0.0 else prev.mesh.get_aabb().position.x
		var prev_x := _wall_x(prev.mesh, prev_fallback)
		var target: Vector3 = prev_end + prev.transform.basis * Vector3(prev_x, 0, 0)
		var my_x := _nearest_edge_x(target, get_start_z())
		position += target - prev_end - transform.basis * Vector3(my_x, 0, 0)

## Returns the X coordinate, in this mesh's local space, of the edge that
## should meet the previous facade's corner (see _place_after()). The
## candidates are the mesh's AABB extremes plus its wall face (see
## _wall_x()); the winner is whichever is currently closest to
## [param target] in parent space. This lets box-like meshes (e.g.
## balcony_01) snap their back edge when placed behind the corner and
## their front edge when placed in front of it, regardless of the fixed
## turn-direction side. [param at_z] is the local Z of the corner being
## joined — the facade's start for _place_after(), its end for
## _place_before().
func _nearest_edge_x(target: Vector3, at_z: float) -> float:
	var aabb := mesh.get_aabb()
	var candidates: Array[float] = [aabb.position.x, aabb.end.x, _wall_x(mesh, aabb.position.x)]
	var best_x: float = candidates[0]
	var best_d := INF
	for x in candidates:
		var d: float = (position + transform.basis * Vector3(x, 0, at_z) - target).length()
		if d < best_d:
			best_d = d
			best_x = x
	return best_x

## Mirror of _place_after(): positions this facade so its end corner
## coincides with [param target]'s start corner, in parent space. Used by
## snap_to_nearest() when this facade was dragged to the opposite side of
## the chain. When the chain turns, the join is anchored edge to edge:
## [param target]'s wall face (see _wall_x()) meets whichever of this
## mesh's edges is nearest to that corner (see _nearest_edge_x()), with
## the target's side flipped relative to _place_after() because the turn
## direction is measured from the opposite end. Y is left untouched.
func _place_before(target: Facade) -> void:
	var target_start: Vector3 = target.transform * Vector3(0, 0, target.get_start_z())
	var end_offset: Vector3 = transform.basis * Vector3(0, 0, _local_end_z())
	position = Vector3(target_start.x - end_offset.x, position.y, target_start.z - end_offset.z)
	var turn := transform.basis.z.cross(target.transform.basis.z).y
	if abs(turn) > 0.001 and mesh != null and target.mesh != null:
		var target_fallback := target.mesh.get_aabb().position.x if turn > 0.0 else target.mesh.get_aabb().end.x
		var target_x := _wall_x(target.mesh, target_fallback)
		var anchor: Vector3 = target_start + target.transform.basis * Vector3(target_x, 0, 0)
		var my_x := _nearest_edge_x(anchor, _local_end_z())
		position += anchor - target_start - transform.basis * Vector3(my_x, 0, 0)

## Cache for _wall_x(), keyed by mesh instance; values are the detected
## wall-face x, or null when the mesh has no thin wall surface. Each
## facade owns its mesh, so this stays small; stale entries after a model
## swap are harmless.
var _wall_x_cache: Dictionary = {}

## Returns the X coordinate, in the mesh's local space, of its wall face
## — the surface a corner should be anchored to (see _place_after()).
## Model packs mark the wall face as a paper-thin quad spanning the whole
## facade (e.g. the 1e-05-thick "wall_material" surface at x = 0.125), so
## it is detected as the largest-area surface whose x thickness is below
## 1 cm. Returns [param fallback] (the AABB extreme) when the mesh has no
## such surface — e.g. balcony_01, whose back edge is its AABB min-x.
func _wall_x(m: ArrayMesh, fallback: float) -> float:
	if not _wall_x_cache.has(m):
		var wall_x = null
		var best_area := 0.0
		for s in m.get_surface_count():
			var verts: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			if verts.is_empty():
				continue
			var saabb := AABB(verts[0], Vector3.ZERO)
			for i in range(1, verts.size()):
				saabb = saabb.expand(verts[i])
			if saabb.size.x < 0.01 and saabb.size.y * saabb.size.z > best_area:
				best_area = saabb.size.y * saabb.size.z
				wall_x = saabb.get_center().x
		_wall_x_cache[m] = wall_x
	var cached = _wall_x_cache[m]
	return fallback if cached == null else cached

## Returns the Z coordinate, in local space, where this facade's geometry
## begins, read from the first column's instance. Since _column_z() snaps
## each instance's AABB start onto the column grid line, this is normally
## 0; the raw mesh offset is only a fallback for when no instance exists
## yet (e.g. no model selected). Used by _place_after() so a new facade's
## start corner lands exactly on the previous facade's end corner.
func get_start_z() -> float:
	var first := get_node_or_null(name_format.format([0, 0 if ground_mesh != null else 1])) as MeshInstance3D
	if first != null and first.mesh != null:
		return first.position.z + first.mesh.get_aabb().position.z
	return mesh.get_aabb().position.z if mesh != null else 0.0
	
			
			

## Shows an editor warning when this node is not a child of a Building,
## in which case its floors are stripped and it is marked as not ready.
func _get_configuration_warnings():
	var warnings = PackedStringArray()
	is_ready = true
	if not is_instance_valid(get_parent()) or not (get_parent() is Building):
		is_ready = false
		remove_floor(1)
		warnings.append("This node must be a child of a Building node.")
	request_ready()
	return warnings
		
## Callback connected to tree_entered; currently a no-op kept as an
## extension point.
func initialize():
	pass
