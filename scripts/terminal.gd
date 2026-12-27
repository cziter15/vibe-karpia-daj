extends Control
# Self-checkout played in 3D: drag the goods over the scanner, then onto the scale, then pay.

var host
var font
var screen
var state = ""
var view
var world
var cam
var items=[]
var card
var receipt
var held
var bagged=0
var needed=1
const BLUE=Color("123758")
const GOLD=Color("ffdc48")
const SCAN=Vector3(0,.9,0)
const SCALE=Vector3(2.15,.9,0)
const PAY=Vector3(2.0,.9,1.55)

func setup(owner_game, typeface):
	host=owner_game
	font=typeface
	size=Vector2(1280,720)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var holder=SubViewportContainer.new()
	holder.size=size
	holder.stretch=true
	holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	view=SubViewport.new()
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_4X
	view.size=Vector2i(1280,720)
	holder.add_child(view)
	screen=Control.new()
	screen.size=size
	screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	visible=false

func solid(parent,at,dim,color,metal=0.0,rough=.6,glow=0.0):
	var node=MeshInstance3D.new()
	var mesh=BoxMesh.new()
	mesh.size=dim
	node.mesh=mesh
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(color)
	m.metallic=metal
	m.roughness=rough
	if glow>0:
		m.emission_enabled=true
		m.emission=Color(color)
		m.emission_energy_multiplier=glow
	node.material_override=m
	node.position=at
	parent.add_child(node)
	return node

func text3d(parent,value,at,height,color=Color.WHITE,flat=true):
	var n=Label3D.new()
	n.text=value
	n.font=font
	n.font_size=64
	n.pixel_size=height/64.0
	n.modulate=color
	n.outline_size=0
	n.position=at
	if flat:n.rotation.x=-PI/2
	parent.add_child(n)
	return n

func build():
	if world:
		view.remove_child(world)
		world.queue_free()
	world=Node3D.new()
	view.add_child(world)
	var env=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("0b1626")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("b9cbe6")
	env.environment.ambient_light_energy=.45
	world.add_child(env)
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-58,-28,0)
	sun.light_energy=.85
	sun.shadow_enabled=true
	world.add_child(sun)
	cam=Camera3D.new()
	world.add_child(cam)
	cam.position=Vector3(0,5.0,3.9)
	cam.fov=47
	cam.look_at(Vector3(0,.45,-.05))
	# Counter with a steel top.
	solid(world,Vector3(0,0,0),Vector3(7.4,.8,3.9),"1b3a63",.2,.5)
	solid(world,Vector3(0,.42,0),Vector3(7.5,.06,4.0),"9aa7b4",.8,.35)
	# Basket area, scanner and scale.
	solid(world,Vector3(-2.3,.47,0),Vector3(2.0,.04,2.5),"24476f",.1,.7)
	text3d(world,"KOSZYK",Vector3(-2.3,.5,1.45),.2)
	solid(world,Vector3(0,.48,0),Vector3(1.55,.07,1.55),"10151c",.5,.15)
	solid(world,Vector3(0,.525,0),Vector3(1.3,.012,.035),"ff2a1a",0,.3,2.5)
	solid(world,Vector3(0,.525,0),Vector3(.035,.012,1.3),"ff2a1a",0,.3,2.5)
	text3d(world,"SKANER",Vector3(0,.5,1.0),.2,GOLD)
	solid(world,Vector3(2.15,.49,-.25),Vector3(2.0,.08,1.75),"c6d0d9",.85,.3)
	text3d(world,"WAGA",Vector3(2.15,.5,.82),.2)
	# Card reader.
	solid(world,Vector3(2.0,.55,1.55),Vector3(.75,.2,.62),"161b22",.3,.4)
	solid(world,Vector3(2.0,.66,1.48),Vector3(.55,.02,.3),"38d8a0",0,.3,.9)
	text3d(world,"TERMINAL",Vector3(2.95,.5,1.6),.17)
	# Back screen post.
	solid(world,Vector3(0,1.15,-1.82),Vector3(.3,1.4,.15),"2a3542",.6,.4)
	items.clear()
	needed=1 if host.carp else 2
	bagged=0
	if host.carp:
		add_item(1,Vector3(-2.3,.5,-.45))
		add_item(2,Vector3(-2.3,.5,.65))
	else:
		add_item(3,Vector3(-2.75,.5,-.55))
		add_item(3,Vector3(-1.85,.5,-.1))
		add_item(2,Vector3(-2.3,.5,.75))
	card=Node3D.new()
	world.add_child(card)
	card.position=Vector3(.25,.55,1.55)
	solid(card,Vector3.ZERO,Vector3(.72,.035,.45),"e0b52c",.5,.3)
	solid(card,Vector3(-.2,.022,-.05),Vector3(.14,.008,.11),"f3f0d8",.9,.2)
	text3d(card,"KARTA",Vector3(.08,.03,.1),.13,BLUE)
	card.visible=false
	receipt=Node3D.new()
	world.add_child(receipt)
	receipt.position=Vector3(-.2,.56,1.4)
	solid(receipt,Vector3.ZERO,Vector3(.62,.02,.95),"f7f7f2",0,.9)
	text3d(receipt,"LIPA\nPARAGON\n- - - - -\n"+("29,99 zł" if host.carp else "16,98 zł"),Vector3(0,.02,0),.13,BLUE)
	receipt.visible=false

# kind matches host.choose(): 1 carp, 2 salmon (somebody else's), 3 herring jar.
func add_item(kind,home):
	var node=Node3D.new()
	world.add_child(node)
	node.position=home
	if kind==1:
		solid(node,Vector3(0,.05,0),Vector3(1.4,.1,.75),"e8edf2",0,.6)
		var tray=load("res://models/Tray.tscn").instantiate()
		node.add_child(tray)
		tray.scale=Vector3.ONE*.7
		# The fish is modelled upright: lay it flat on its foam tray.
		tray.rotation.x=-PI/2
		tray.position=Vector3(0,.2,.7)
	elif kind==3:
		var jar=load("res://models/Jar.tscn").instantiate()
		node.add_child(jar)
		jar.scale=Vector3.ONE*1.15
	else:
		solid(node,Vector3(0,.07,0),Vector3(1.05,.14,.6),"15191f",0,.5)
		solid(node,Vector3(0,.17,0),Vector3(.9,.08,.46),"f2845c",0,.45)
		for x in [-.25,0,.25]:solid(node,Vector3(x,.215,0),Vector3(.035,.008,.44),"ffd2bd",0,.5)
	var tag=["KARP","ŁOSOŚ","ŚLEDZIE"][kind-1]
	var sign3d=text3d(node,tag,Vector3(0,1.0 if kind==3 else .5,0),.17,GOLD,false)
	sign3d.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	sign3d.no_depth_test=true
	sign3d.outline_size=14
	sign3d.outline_modulate=Color("0b1626")
	items.append({"node":node,"kind":kind,"home":home,"rest":home,"scanned":false,"bagged":false})

# ---- 2D screen above the counter ----
func panel_style(color):
	var s=StyleBoxFlat.new()
	s.bg_color=color
	s.set_corner_radius_all(10)
	s.set_border_width_all(1)
	s.border_color=Color(GOLD,.35)
	s.content_margin_left=20
	s.content_margin_right=20
	s.content_margin_top=10
	s.content_margin_bottom=10
	return s

func caption(parent,value,sz,col):
	var n=Label.new()
	n.add_theme_font_override("font",font)
	n.add_theme_font_size_override("font_size",sz)
	n.add_theme_color_override("font_color",col)
	n.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	n.text=value
	parent.add_child(n)

func begin():
	visible=true
	held=null
	build()
	show_step("start")

func show_step(step,message=""):
	state=step
	for n in screen.get_children():
		screen.remove_child(n)
		n.queue_free()
	var box=PanelContainer.new()
	box.add_theme_stylebox_override("panel",panel_style(Color(.03,.08,.16,.93)))
	box.position=Vector2(390,14)
	box.custom_minimum_size=Vector2(500,0)
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	screen.add_child(box)
	var list=VBoxContainer.new()
	list.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_child(list)
	caption(list,"LIPA   /   Kasa samoobsługowa S3",13,GOLD)
	var lines={
		"start":["Witaj w LIPA!","Płatność wyłącznie kartą."],
		"product":["Przeciągnij produkt przez skaner","Zeskanowano %d z %d"%[bagged,needed]],
		"scale":["Połóż produkt na wadze","Przeciągnij go na stalową płytę po prawej."],
		"basket":["Do zapłaty: "+("29,99 zł" if host.carp else "16,98 zł"),"1,500 kg × 19,99 zł/kg" if host.carp else "2 szt. × 8,49 zł"],
		"card":["Przyłóż kartę","Przeciągnij kartę na terminal."],
		"receipt":["Płatność przyjęta","Zabierz paragon (przeciągnij lub kliknij)."]}[step]
	caption(list,lines[0],23,Color.WHITE)
	caption(list,message if message!="" else lines[1],15,Color("ff8b80") if message!="" else Color("b8cbe4"))
	if step in ["start","basket"]:
		var b=Button.new()
		b.text="Rozpocznij zakupy" if step=="start" else "Zapłać kartą"
		b.custom_minimum_size=Vector2(220,38)
		b.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		b.focus_mode=Control.FOCUS_NONE
		b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font",font)
		for s in ["normal","hover","pressed"]:b.add_theme_stylebox_override(s,panel_style(GOLD if s=="normal" else GOLD.lightened(.2)))
		for c in ["font_color","font_hover_color","font_pressed_color"]:b.add_theme_color_override(c,BLUE)
		b.pressed.connect(advance)
		list.add_child(b)
	card.visible=step=="card"
	receipt.visible=step=="receipt"

# ---- dragging ----
func pickable():
	var out=[]
	if state in ["product","scale"]:
		for i in items:
			if not i.bagged:out.append(i.node)
	elif state=="card":out.append(card)
	elif state=="receipt":out.append(receipt)
	return out

func item_of(node):
	for i in items:
		if i.node==node:return i
	return null

func over(at,zone,reach):
	return Vector2(at.x-zone.x,at.z-zone.z).length()<reach

func _gui_input(e):
	if not visible:return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:press(e.position)
		else:drop()
	elif e is InputEventMouseMotion and held:drag(e.position)

func press(at):
	var best=85.0
	for node in pickable():
		var d=cam.unproject_position(node.position+Vector3.UP*.25).distance_to(at)
		if d<best:
			best=d
			held=node
	if held:
		host.beep(1.0)
		drag(at)

func drag(at):
	var hit=Plane(Vector3.UP,1.0).intersects_ray(cam.project_ray_origin(at),cam.project_ray_normal(at))
	if hit==null:return
	held.position=Vector3(clampf(hit.x,-3.4,3.4),1.0,clampf(hit.z,-1.6,1.9))
	var item=item_of(held)
	# Passing over the scanner reads the code, as at a real till.
	if item and state=="product" and not item.scanned and over(held.position,SCAN,.6):
		host.choose(item.kind)
		if host.selected==item.kind:item.scanned=true
		else:
			held=null
			send(item.node,item.home)

func drop():
	if not held:return
	var node=held
	held=null
	var item=item_of(node)
	if item:
		if over(node.position,SCALE,1.15):
			if item.scanned:put(item)
			else:
				show_step(state,"Najpierw zeskanuj produkt.")
				send(node,item.home)
		else:send(node,item.home)
	elif node==card:
		if over(node.position,PAY,.75):advance()
		else:send(node,Vector3(.25,.55,1.55))
	else:advance()

func send(node,to):
	node.create_tween().tween_property(node,"position",to,.25).set_trans(Tween.TRANS_CUBIC)

func put(item):
	item.bagged=true
	bagged+=1
	send(item.node,Vector3(2.15+(0.0 if needed==1 else (bagged-1.5)*.7),.54,-.25))
	if bagged<needed:
		host.beep(1.7)
		host.selected=0
		show_step("product")
	else:host.weigh()

func advance():
	if not visible:return
	host.beep(1.35)
	match state:
		"start":show_step("product")
		# Keyboard shortcut: Enter places the scanned goods on the scale.
		"scale":
			for i in items:
				if i.kind==host.selected and not i.bagged:
					i.scanned=true
					put(i)
					return
		"basket":show_step("card")
		"card":
			show_step("receipt")
			host.say("Płatność przyjęta. Odbierz paragon.")
		"receipt":
			visible=false
			state=""
			held=null
			host.finish_purchase()
