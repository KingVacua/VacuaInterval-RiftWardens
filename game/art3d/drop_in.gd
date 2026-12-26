extends RefCounted
## Drop-in 3D art for Unacceptable Online.
##
## Put 3D model files in res://art3d/models/ and textures in
## res://art3d/textures/. The 3D world loads every model file it finds in the
## models folder and adds it under its Models node. A texture named ground.*
## goes on the ground plane and one named player.* goes on the 3D player body.
## A missing or broken file is skipped and never stops the world from loading.
## See game/art3d/README.md.

const MODEL_DIR := "res://art3d/models"
const TEXTURE_DIR := "res://art3d/textures"
const MODEL_EXTENSIONS := ["glb", "gltf", "obj", "tscn", "scn"]
const TEXTURE_EXTENSIONS := ["png", "jpg", "jpeg", "webp", "svg"]


## Every file in a folder with one of the given extensions, sorted by path.
static func files_in(dir_path: String, extensions: Array) -> Array:
	var out: Array = []
	if dir_path.is_empty():
		return out
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	var names: Array = []
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and not entry.begins_with("."):
			names.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	names.sort()
	for file_name: String in names:
		var ext := String(file_name).get_extension().to_lower()
		if extensions.has(ext):
			out.append(dir_path.path_join(file_name))
	return out


## Model files ready to load from the drop-in folder.
static func model_files(dir_path := MODEL_DIR) -> Array:
	return files_in(dir_path, MODEL_EXTENSIONS)


## Texture files ready to load from the drop-in folder.
static func texture_files(dir_path := TEXTURE_DIR) -> Array:
	return files_in(dir_path, TEXTURE_EXTENSIONS)


## Loads one 3D model file as a Node, or null when the file cannot be read.
## glb and gltf files load through GLTFDocument at run time, so a new model
## works without a separate import step. Packed scenes and obj files load
## through ResourceLoader.
static func load_model(path: String) -> Node:
	if path.is_empty():
		return null
	var ext := path.get_extension().to_lower()
	if ext == "glb" or ext == "gltf":
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(path), state) == OK:
			var scene: Node = doc.generate_scene(state)
			if scene != null:
				return scene
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is PackedScene:
			return (res as PackedScene).instantiate()
	return null


## Loads one texture file as a Texture2D, or null when the file cannot be read.
## Image.load_from_file reads png, jpg and webp files at run time without an
## import step.
static func load_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res as Texture2D
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image != null and not image.is_empty():
		return ImageTexture.create_from_image(image)
	return null


## The first texture in a folder whose file name (without extension) is stem.
static func find_texture(dir_path: String, stem: String) -> Texture2D:
	if stem.is_empty():
		return null
	for path: String in texture_files(dir_path):
		if path.get_file().get_basename() == stem:
			return load_texture(path)
	return null
