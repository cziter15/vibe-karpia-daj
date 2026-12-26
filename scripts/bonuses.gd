extends RefCounted

static func part(parent,mesh,at,color,glow=.45):
	var node=MeshInstance3D.new()
	parent.add_child(node)
	node.position=at
	node.mesh=mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=.22
	mat.metallic=.28
	mat.emission_enabled=true
	mat.emission=color
	mat.emission_energy_multiplier=glow
	node.material_override=mat
	return node

static func box(parent,size,at,color):
	var block=BoxMesh.new()
	block.size=size
	return part(parent,block,at,color)

static func ornament(parent,pos,index):
	var pivot=Node3D.new()
	parent.add_child(pivot)
	pivot.position=pos
	var ball=SphereMesh.new()
	ball.radius=.21
	ball.height=.42
	ball.radial_segments=24
	ball.rings=12
	var gold=Color("ffcc4b")
	part(pivot,ball,Vector3.ZERO,Color(["ef2741","0fc9a1","4d97ff","db5ea3","ef8021"][index]))
	var ring=TorusMesh.new()
	ring.inner_radius=.199
	ring.outer_radius=.225
	part(pivot,ring,Vector3.ZERO,gold)
	box(pivot,Vector3(.12,.10,.12),Vector3.UP*.225,gold)
	var hook=TorusMesh.new()
	hook.inner_radius=.052
	hook.outer_radius=.069
	part(pivot,hook,Vector3.UP*.32,gold).rotation.x=PI*.5
	return pivot

static func keys(parent,pos):
	var pivot=Node3D.new()
	parent.add_child(pivot)
	pivot.position=pos
	var ring=TorusMesh.new()
	ring.inner_radius=.1
	ring.outer_radius=.14
	var gold=Color("ffe356")
	part(pivot,ring,Vector3.UP*.17,gold).rotation.x=PI*.5
	box(pivot,Vector3(.07,.38,.06),Vector3.DOWN*.14,gold)
	for h in [.18,.29]:box(pivot,Vector3(.13,.05,.06),Vector3(.063,-h,0),gold)
	return pivot

static func pad(parent,point):
	var pivot=Node3D.new()
	parent.add_child(pivot)
	pivot.position=point[0]+Vector3.UP*.035
	pivot.rotation.y=-point[1]
	for i in 3:
		for side in [-1,1]:
			var bar=box(pivot,Vector3(.61,.022,.125),Vector3(side*.22,0,(i-1)*.52),Color("14ffe0"))
			bar.rotation.y=-side*.6
	return pivot
