extends Node3D
# Supermarket cart built in code. Fixed points used by the game:
# handle at y=1.11 z=+0.215, basket towards -Z, goods rest at y>=0.55.
const RADIUS=.135
const TRAIL=.075
var casters=[]
var last=Transform3D()
var ready_to_roll=false
var time=0.0
var tools={}

func paint(id,color,metal,rough):
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(color)
	m.metallic=metal
	m.roughness=rough
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	tools[id]={"st":st,"mat":m}

# A bent tube through the points, with ball joints so that corners look welded.
func tube(id,points,r,sides=8):
	var st=tools[id].st
	for i in points.size()-1:
		var a=points[i]
		var b=points[i+1]
		var c=CylinderMesh.new()
		c.top_radius=r
		c.bottom_radius=r
		c.height=a.distance_to(b)
		c.radial_segments=sides
		c.rings=0
		c.cap_top=false
		c.cap_bottom=false
		st.append_from(c,0,Transform3D(Basis(Quaternion(Vector3.UP,(b-a).normalized())),(a+b)*.5))
	for p in points:
		var ball=SphereMesh.new()
		ball.radius=r
		ball.height=r*2
		ball.radial_segments=sides
		ball.rings=4
		st.append_from(ball,0,Transform3D(Basis(),p))

func block(id,at,dim,tilt=0.0):
	var mesh=BoxMesh.new()
	mesh.size=dim
	tools[id].st.append_from(mesh,0,Transform3D(Basis(Vector3.RIGHT,tilt),at))

func piece(parent,mesh,material,at=Vector3.ZERO):
	var node=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=material
	node.position=at
	parent.add_child(node)
	return node

# Point on a side wall. x: -1 or 1, u: rear to front, v: bottom to top.
func wall(x,u,v):
	var width=lerpf(lerpf(.38,.33,u),lerpf(.52,.43,u),v)
	var z=lerpf(lerpf(-.03,.08,v),lerpf(-1.13,-1.36,v),u)
	var y=lerpf(lerpf(.54,.64,u),lerpf(1.05,.99,u),v)
	return Vector3(x*width,y,z)

func _ready():
	paint("chrome","e8eef5",.55,.25)
	paint("frame","b6c2ce",.5,.28)
	paint("plastic","1d55c0",.1,.28)
	paint("black","16181d",0,.7)
	paint("sign","ffd23a",.1,.3)
	# Basket: dense wire grid on four walls and the floor.
	for x in [-1,1]:
		for i in 15:tube("chrome",[wall(x,i/14.0,0),wall(x,i/14.0,1)],.0055,5)
		for v in [.25,.5,.75]:tube("chrome",[wall(x,0,v),wall(x,1,v)],.0065,5)
		tube("frame",[wall(x,0,0),wall(x,1,0)],.017)
	for i in range(1,10):
		var x=i/5.0-1.0
		for u in [0.0,1.0]:tube("chrome",[wall(x,u,0),wall(x,u,1)],.0055,5)
		tube("chrome",[wall(x,0,0),wall(x,1,0)],.0055,5)
	for i in range(1,8):tube("chrome",[wall(-1,i/8.0,0),wall(1,i/8.0,0)],.0055,5)
	for u in [0.0,1.0]:
		for v in [0.0,.25,.5,.75]:tube("chrome",[wall(-1,u,v),wall(1,u,v)],.0065,5)
	# Thick rim with a plastic bumper at each corner.
	var rim=[wall(-1,0,1),wall(-1,1,1),wall(1,1,1),wall(1,0,1),wall(-1,0,1)]
	tube("frame",rim,.025,10)
	for i in 4:
		var p=rim[i]
		tube("plastic",[p.lerp(rim[i+1],.07),p,p.lerp(rim[posmod(i-1,4)],.07)],.038,10)
	# Folding child seat at the back of the basket.
	for x in range(-4,5):tube("chrome",[Vector3(x*.09,.72,-.13),Vector3(x*.095,1.0,.03)],.005,5)
	tube("plastic",[Vector3(-.4,.72,-.13),Vector3(.4,.72,-.13)],.022)
	block("plastic",Vector3(0,.88,-.04),Vector3(.62,.15,.022),.52)
	# Chassis: two bent side tubes from the handle down to the wheels.
	for x in [-1,1]:
		tube("frame",[Vector3(x*.47,1.11,.215),Vector3(x*.47,1.03,.16),Vector3(x*.45,.55,.03),Vector3(x*.45,.31,.1),Vector3(x*.37,.31,-1.1),Vector3(x*.35,.52,-1.16),wall(x,1,0)],.028,10)
		tube("frame",[Vector3(x*.45,.55,.03),wall(x,0,0)],.022)
	tube("frame",[Vector3(-.45,.31,.02),Vector3(.45,.31,.02)],.022)
	tube("frame",[Vector3(-.37,.31,-1.1),Vector3(.37,.31,-1.1)],.022)
	for i in 6:
		var x=lerpf(-.3,.3,i/5.0)
		tube("chrome",[Vector3(x,.32,.02),Vector3(x*.93,.32,-1.1)],.008,5)
	# Handle with grips, coin lock and branded plates.
	tube("chrome",[Vector3(-.55,1.11,.215),Vector3(.55,1.11,.215)],.025,12)
	for x in [-1,1]:tube("plastic",[Vector3(x*.27,1.11,.215),Vector3(x*.54,1.11,.215)],.04,14)
	block("sign",Vector3(0,1.11,.22),Vector3(.3,.095,.09))
	block("black",Vector3(.2,1.11,.235),Vector3(.075,.085,.085))
	block("chrome",Vector3(.2,1.14,.283),Vector3(.028,.012,.012))
	block("sign",Vector3(0,.87,-1.335),Vector3(.46,.18,.02),-.45)
	for id in tools:piece(self,tools[id].st.commit(),tools[id].mat)
	for z in [["LIPA",Vector3(0,1.11,.268),0.0,.0017,0.0],["LIPA",Vector3(0,.875,-1.352),PI,.0035,.45]]:
		var label=Label3D.new()
		label.text=z[0]
		label.font_size=42
		label.pixel_size=z[3]
		label.modulate=Color("12306a")
		label.outline_size=0
		label.position=z[1]
		label.rotation=Vector3(z[4],z[2],0)
		label.double_sided=false
		add_child(label)
	for x in [-1,1]:
		caster(Vector3(x*.45,.31,.1))
		caster(Vector3(x*.37,.31,-1.1))

# Swivel fork with a spoked wheel which trails behind the pivot.
func caster(at):
	var chrome=tools.frame.mat
	var dark=tools.black.mat
	var swivel=Node3D.new()
	swivel.position=at
	add_child(swivel)
	var head=CylinderMesh.new()
	head.top_radius=.045
	head.bottom_radius=.045
	head.height=.055
	piece(swivel,head,dark,Vector3(0,-.01,0))
	var plate=BoxMesh.new()
	plate.size=Vector3(.13,.025,.13)
	piece(swivel,plate,chrome,Vector3(0,-.02,TRAIL*.45))
	var leg=BoxMesh.new()
	leg.size=Vector3(.016,.17,.045)
	for side in [-1,1]:
		piece(swivel,leg,chrome,Vector3(side*.052,RADIUS-at.y+.072,TRAIL*.7)).rotation.x=-.4
	var wheel=Node3D.new()
	wheel.position=Vector3(0,RADIUS-at.y,TRAIL)
	swivel.add_child(wheel)
	var tyre=TorusMesh.new()
	tyre.inner_radius=RADIUS-.045
	tyre.outer_radius=RADIUS
	tyre.rings=24
	tyre.ring_segments=12
	piece(wheel,tyre,dark).rotation.z=PI/2
	var axle=CylinderMesh.new()
	axle.top_radius=.028
	axle.bottom_radius=.028
	axle.height=.13
	piece(wheel,axle,tools.sign.mat).rotation.z=PI/2
	var spoke=BoxMesh.new()
	spoke.size=Vector3(.028,(RADIUS-.04)*2,.024)
	for i in 3:piece(wheel,spoke,tools.chrome.mat).rotation.x=PI*i/3.0
	# One coloured valve dot makes the rotation easy to follow.
	var dot=BoxMesh.new()
	dot.size=Vector3(.052,.032,.032)
	piece(wheel,dot,tools.sign.mat,Vector3(0,RADIUS-.022,0))
	casters.append({"swivel":swivel,"wheel":wheel})

func _process(dt):
	var now=global_transform
	if ready_to_roll and dt>0:
		time+=dt
		var size=now.basis.get_scale().y
		for i in casters.size():
			var c=casters[i]
			var at=c.swivel.position
			var moved=now*at-last*at
			moved.y=0
			var dist=moved.length()/size
			if dist<.002 or dist>1.0:continue
			# The fork turns until the wheel trails the movement of its pivot.
			var local=now.basis.orthonormalized().inverse()*moved
			var heading=atan2(-local.x,-local.z)
			if i==1:heading+=.09*sin(time*34)*clampf(dist/dt/6.0,0,1)
			c.swivel.rotation.y=lerp_angle(c.swivel.rotation.y,heading,1-exp(-dist*14))
			var roll=dist*cos(angle_difference(c.swivel.rotation.y,heading))
			c.wheel.rotation.x=wrapf(c.wheel.rotation.x-clampf(roll/RADIUS,-.45,.45),-PI,PI)
	last=now
	ready_to_roll=true
