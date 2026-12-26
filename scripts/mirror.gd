extends MeshInstance3D

const MIRRORS = 1 << 18
var target: SubViewport
var eye: Camera3D
var viewer: Camera3D
var height: float

func setup(source: Transform3D, camera: Camera3D):
	viewer = camera
	transform = source.orthonormalized()
	var width := source.basis.x.length()
	height = source.basis.y.length()
	var surface := QuadMesh.new()
	surface.size = Vector2(width, height)
	mesh = surface
	layers = MIRRORS
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	target = SubViewport.new()
	target.size = Vector2i(roundi(768 * width / height), 768)
	target.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(target)
	eye = Camera3D.new()
	eye.cull_mask = ((1 << 20) - 1) & ~MIRRORS
	target.add_child(eye)
	eye.current = true
	var silver := ShaderMaterial.new()
	silver.shader = preload("res://scripts/mirror.gdshader")
	silver.set_shader_parameter("reflection", target.get_texture())
	material_override = silver
	_process(0.0)

func _process(_delta):
	var local_eye := to_local(viewer.global_position)
	visible = local_eye.z > 0.025
	if not visible:
		return
	# Reflect the eye through local Z. The mirror bounds define the near plane.
	eye.global_transform = global_transform * Transform3D(
		Basis(Vector3.UP, PI), Vector3(local_eye.x, local_eye.y, -local_eye.z))
	eye.set_frustum(height, Vector2(local_eye.x, -local_eye.y), local_eye.z, local_eye.z + viewer.far)
