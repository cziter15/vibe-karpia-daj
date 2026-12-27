extends RefCounted

var layer
var game
var panel
var backdrop
var title
var text
var list
var photo
var info
var task
var hint
var stats
var note
var arrow
var progress
var fade
var loading
var terminal
var loading_art
var loading_title
var loading_caption
var loading_tween
var zoom_time=0.0
var zoom_material=ShaderMaterial.new()
var actions=[]
var choice=0
var race_box
var speed_text
var charge
var timer_text
const CARDS={
	"Home":["Pobudka","Grudzień 2014   /   Niedzielny poranek"],
	"Forest":["Droga do sklepu","Wyprzedź cztery auta przed zjazdem."],
	"Parking":["Parking LIPA","Uważaj na samochody przy wejściu."],
	"Shop":["Wyścig po karpia","Jedź po turkusowych strzałkach, żeby przyspieszyć."],
	"Return":["Droga powrotna","Na poboczu łatwo wpaść w poślizg."],
	"Final":["Przy wspólnym stole","W domu czeka już Grażyna."]
}
var touches={}
var stick=Vector2.ZERO
var touch_pad
var pause_button
var bonus_button
var look_touches={}
# Touch button centres in 1280x720 canvas coordinates.
const PAUSE_AT=Vector2(1000,56)
const BONUS_AT=Vector2(1160,350)
const ACTION_AT=Vector2(1160,555)
var mobile=false
var heading_font
var body_font
const HUD_WIDTH=300.0
const METER=HUD_WIDTH-28
var hint_card
var navy=Color("091936")
var gold=Color("ffda49")
var column
var sheet
var big=false

func rect(parent,n,x,y,w,h):
	parent.add_child(n)
	var pos=Vector2(x,y)
	var anchor=pos
	# Keep screen overlays full size. Each widget has its own layout origin.
	if parent==info:
		if y>=650:anchor=Vector2(640,698)
		elif y>=490:anchor=Vector2(640,535)
		elif x>=600:anchor=Vector2(640,47)
		else:anchor=Vector2(24,24)
	elif parent==panel:
		anchor=Vector2(1227,90) if x>600 else Vector2(50,60)
	elif parent==loading:anchor=Vector2(640,320)
	elif parent==touch_pad:anchor=pos+Vector2(w,h)*0.5
	if parent is Container:
		n.size=Vector2(w,h)*0.8
		return n
	if not (w==1280 and h==720):
		pos=anchor+(pos-anchor)*0.8
		if n is Container:
			n.size=Vector2(w,h)*0.8
			n.position=pos
			return n
		n.scale=Vector2(0.8,0.8)
	n.position=pos
	n.size=Vector2(w,h)
	return n

func fill(parent,color,x,y,w,h):
	var n=rect(parent,ColorRect.new(),x,y,w,h)
	n.color=color
	n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return n

func label(parent,value,x,y,w,h,sz,tint=Color.WHITE,align=0):
	var n=rect(parent,Label.new(),x,y,w,h)
	n.text=value
	if sz<=35:n.add_theme_font_override("font",body_font)
	n.horizontal_alignment=align
	n.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	n.add_theme_font_size_override("font_size",sz)
	n.add_theme_color_override("font_color",tint)
	n.add_theme_color_override("font_shadow_color",Color(0,0,0,.7))
	n.add_theme_constant_override("shadow_offset_y",2)
	n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return n

func button(parent,value,action):
	var b=Button.new()
	parent.add_child(b)
	b.text=value
	b.custom_minimum_size=Vector2(296,34)
	b.add_theme_font_override("font",body_font)
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",14)
	for state in ["normal","hover","pressed"]:
		b.add_theme_stylebox_override(state,skin(Color("17335a"),7,.18))
		b.get_theme_stylebox(state).shadow_size=0
	b.pressed.connect(action)
	return b

# Rounded translucent card with a thin golden edge.
func skin(color,radius=10,edge=0.28):
	var style=StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1)
	style.border_color=Color(gold,edge)
	style.shadow_color=Color(0,0,0,.35)
	style.shadow_size=8
	return style

func card(parent,pad_x=14,pad_y=10,color=Color(0.03,0.08,0.16,.86)):
	var box=PanelContainer.new()
	parent.add_child(box)
	var style=skin(color)
	style.content_margin_left=pad_x
	style.content_margin_right=pad_x
	style.content_margin_top=pad_y
	style.content_margin_bottom=pad_y
	box.add_theme_stylebox_override("panel",style)
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return box

func stack(parent,gap):
	var box=VBoxContainer.new()
	parent.add_child(box)
	box.add_theme_constant_override("separation",gap)
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return box

func line(parent,size,tint=Color.WHITE,width=0.0):
	var n=Label.new()
	parent.add_child(n)
	n.add_theme_font_override("font",body_font)
	n.add_theme_font_size_override("font_size",size)
	n.add_theme_color_override("font_color",tint)
	n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if width>0:
		n.custom_minimum_size.x=width
		n.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return n

func meter(parent,width,color):
	var bar=ProgressBar.new()
	parent.add_child(bar)
	bar.max_value=1
	bar.step=.001
	bar.show_percentage=false
	bar.custom_minimum_size=Vector2(width,4)
	bar.add_theme_font_size_override("font_size",1)
	for part in [["background",Color(1,1,1,.14)],["fill",color]]:
		var style=StyleBoxFlat.new()
		style.bg_color=part[1]
		style.set_corner_radius_all(2)
		bar.add_theme_stylebox_override(part[0],style)
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return bar

func touch_disc(parent,centre,radius):
	var n=Panel.new()
	parent.add_child(n)
	n.position=centre-Vector2.ONE*radius
	n.size=Vector2.ONE*radius*2
	var style=StyleBoxFlat.new()
	style.bg_color=Color(0.03,0.09,0.18,.62)
	style.set_corner_radius_all(radius)
	n.add_theme_stylebox_override("panel",style)
	n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return n

func _init(owner):
	game=owner
	body_font=load("res://fonts/barlow.ttf")
	body_font.fallbacks=[load("res://fonts/barlow-pl.ttf"),ThemeDB.fallback_font]
	heading_font=load("res://fonts/luckiest-guy.ttf")
	heading_font.fallbacks=[load("res://fonts/luckiest-guy-pl.ttf"),body_font]
	layer=owner.get_node("Interface")
	backdrop=rect(layer,TextureRect.new(),0,0,1280,720)
	backdrop.texture=load("res://art/start.webp")
	backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	info=rect(layer,Control.new(),0,0,1280,720)
	info.mouse_filter=Control.MOUSE_FILTER_IGNORE
	# Task card top left, control hints top right.
	var goal_card=card(info)
	goal_card.position=Vector2(16,16)
	var goal=stack(goal_card,3)
	task=line(goal,18,Color.WHITE,HUD_WIDTH-28)
	stats=line(goal,14,gold)
	progress=meter(goal,METER,gold)
	hint_card=card(info,12,8)
	hint=line(hint_card,13,Color("dbe7f5"))
	hint_card.resized.connect(place_hint)
	note=label(info,"",65,495,1150,80,30,gold,1)
	note.add_theme_constant_override("outline_size",7)
	arrow=label(info,"▲",610,47,60,55,42,gold,1)
	arrow.pivot_offset=Vector2(30,27)
	arrow.position-=arrow.pivot_offset*0.2
	arrow.add_theme_constant_override("outline_size",5)
	mobile=OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	touch_pad=rect(info,Control.new(),0,0,1280,720)
	touch_pad.mouse_filter=Control.MOUSE_FILTER_IGNORE
	touch_pad.visible=mobile
	race_box=card(info)
	race_box.visible=false
	var race=stack(race_box,2)
	speed_text=line(race,28,gold)
	timer_text=line(race,14)
	charge=meter(race,172,Color("40efd7"))
	for disc in [[PAUSE_AT,40],[ACTION_AT,62]]:touch_disc(touch_pad,disc[0],disc[1])
	label(touch_pad,"◉",45,480,150,150,105,Color(1,1,1,.56),1)
	label(touch_pad,"⚡",1085,480,150,150,86,gold,1)
	pause_button=label(touch_pad,"II",950,16,100,80,44,Color(1,1,1,.8),1)
	bonus_button=label(touch_pad,"✦",1110,300,100,100,72,gold,1)
	var bonus_disc=touch_disc(bonus_button,Vector2(50,50),50)
	bonus_disc.show_behind_parent=true
	panel=rect(layer,Control.new(),0,0,1280,720)
	fill(panel,Color("04102655"),0,0,1280,720)
	# The card grows with its content and stays vertically centred.
	column=VBoxContainer.new()
	panel.add_child(column)
	column.position=Vector2(48,0)
	column.size=Vector2(340,720)
	column.alignment=BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sheet=card(column,22,18,Color(0.025,0.07,0.15,.94))
	var body=stack(sheet,10)
	title=line(body,30,gold)
	text=line(body,14,Color("dbe7f5"),296)
	list=stack(body,5)
	photo=rect(panel,TextureRect.new(),627,90,600,540)
	photo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fade=fill(layer,Color(0,0,0,0),0,0,1280,720)
	loading=rect(layer,ColorRect.new(),0,0,1280,720)
	loading.color=Color("041026f2")
	loading.mouse_filter=Control.MOUSE_FILTER_IGNORE
	terminal=preload("res://scripts/terminal.gd").new()
	layer.add_child(terminal)
	terminal.setup(game,body_font)
	loading_art=rect(loading,TextureRect.new(),0,0,1280,720)
	loading_art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	loading_art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	zoom_material.shader=preload("res://scripts/loading.gdshader")
	loading_art.material=zoom_material
	loading_art.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	var strip=rect(loading,Control.new(),0,0,1280,720)
	fill(strip,Color("04132aee"),0,590,1280,130).scale=Vector2.ONE
	fill(strip,gold,48,617,5,74).scale=Vector2.ONE
	loading_title=label(strip,"",72,608,920,58,43,Color.WHITE)
	loading_title.add_theme_font_override("font",heading_font)
	loading_caption=label(strip,"",73,662,960,38,22,gold)
	label(strip,"Ładowanie",1050,638,145,42,22,Color.WHITE,2)
	var spinner=preload("res://scripts/spinner.gd").new()
	strip.add_child(spinner)
	spinner.position=Vector2(1212,655)
	loading.visible=false


func select_button(index):
	if actions.is_empty():return
	choice=posmod(index,actions.size())
	for i in list.get_child_count():
		var b=list.get_child(i)
		for state in ["normal","hover","pressed"]:
			var style=b.get_theme_stylebox(state)
			var color=gold if i==choice else Color("17335a")
			style.bg_color=color.lightened(.18) if state=="hover" else (color.darkened(.16) if state=="pressed" else color)
			b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",navy if i==choice else Color.WHITE)

func dialog(heading,description,options,image="",variant=""):
	var old_choice=choice if panel.visible and title.text==heading else 0
	# The main menu uses a wider column, larger type and taller buttons.
	big=variant=="main"
	actions=options
	panel.visible=true
	info.visible=false
	var width=390 if big else 296
	column.position=Vector2(70,0) if big else Vector2(48,0)
	column.size=Vector2(440,720) if big else Vector2(340,720)
	var frame=sheet.get_theme_stylebox("panel")
	frame.content_margin_left=24 if big else 22
	frame.content_margin_right=24 if big else 22
	frame.content_margin_top=24 if big else 18
	frame.content_margin_bottom=24 if big else 18
	text.text=description
	text.add_theme_font_size_override("font_size",17 if big else 14)
	text.custom_minimum_size.x=width
	title.text=heading
	title.add_theme_font_override("font",heading_font)
	var sz=(64 if big else 40) if heading=="KARPIA DAJ!" else (30 if big else 28)
	while sz>22 and heading_font.get_string_size(heading,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>width:sz-=1
	title.add_theme_font_size_override("font_size",sz)
	photo.visible=image!=""
	if photo.visible:photo.texture=load("res://art/"+image)
	for b in list.get_children():
		list.remove_child(b)
		b.queue_free()
	for i in options.size():
		var b=button(list,options[i][0],options[i][1])
		if big:
			b.custom_minimum_size=Vector2(width,54)
			b.add_theme_font_size_override("font_size",23)
		b.mouse_entered.connect(select_button.bind(i))
	select_button(old_choice)
	release_touches()

func show_loading(id):
	if loading_tween and loading_tween.is_valid():loading_tween.kill()
	loading_art.texture=load("res://art/loading/"+id+".webp")
	loading_title.text=CARDS[id][0]
	loading_caption.text=CARDS[id][1]
	zoom_time=0.0
	zoom_material.set_shader_parameter("zoom",1.0)

	loading.visible=true
	loading.modulate.a=1


func animate_loading(dt):
	if not loading.visible:return
	# Cap visual time after GPU uploads. Keep the same UV transform through the fade.
	zoom_time+=minf(dt,1.0/30.0)
	zoom_material.set_shader_parameter("zoom",1.0+.045*smoothstep(0.0,3.0,zoom_time))

func hide_loading():
	if loading_tween and loading_tween.is_valid():loading_tween.kill()
	loading_tween=loading.create_tween()
	var tw=loading_tween
	tw.tween_property(loading,"modulate:a",0,0.45)
	tw.tween_callback(func():
		loading.visible=false
		loading.modulate.a=1)

func race_display(speed,elapsed,energy):
	race_box.visible=true
	speed_text.text="%02d km/h"%roundi(speed*3.6)
	timer_text.text="%02d:%05.2f   •   %d%%"%[floori(elapsed/60.0),fmod(elapsed,60.0),roundi(100*energy)]
	charge.value=energy
	place_hint()

# Right-aligned; moves below the pause button on phones and below the race meter.
func place_hint():
	if hint_card==null or race_box==null:return
	var top=104.0 if mobile else 16.0
	race_box.position=Vector2(1264-race_box.size.x,top)
	if race_box.visible:top+=race_box.size.y+8
	hint_card.reset_size()
	hint_card.position=Vector2(1264-hint_card.size.x,top)

func play():
	race_box.visible=false
	actions=[]
	panel.visible=false
	backdrop.visible=false
	info.visible=true
	arrow.visible=false
	place_hint()

func release_touches():
	touches.clear()
	look_touches.clear()
	stick=Vector2.ZERO

func touchscreen(e):
	if not mobile:return
	# Releases must be seen even when a dialog already covers the controls.
	if e is InputEventScreenTouch and not e.pressed:
		look_touches.erase(e.index)
		if touches.erase(e.index):stick=Vector2.ZERO
		return
	if not info.visible:return
	bonus_button.visible=game.mode=="home"
	if e is InputEventScreenTouch:
		if e.position.distance_to(PAUSE_AT)<60:game.pause()
		elif game.mode=="home" and e.position.distance_to(BONUS_AT)<60:game.toggle_clue()
		elif e.position.distance_to(ACTION_AT)<95:game.action()
		elif e.position.x<500 and e.position.y>305:
			if touches.is_empty():touches[e.index]=e.position
		else:look_touches[e.index]=true
	elif e is InputEventScreenDrag:
		if touches.has(e.index):
			stick=((e.position-touches[e.index])*Vector2(1,-1)/76.0).limit_length(1)
		elif look_touches.has(e.index):game.turn_camera(e.relative*2.0)
