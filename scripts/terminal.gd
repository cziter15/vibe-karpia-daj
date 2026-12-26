extends Control

var host
var font
var screen
var state = ""
var fish
var total
const BLUE=Color("123758")
const GOLD=Color("ffdc48")
const INK=Color("10273a")
const WHITE=Color("f4f8fa")

func setup(owner_game, typeface):
	host=owner_game
	font=typeface
	size=Vector2(1280,720)
	var bg=place(TextureRect.new(),0,0,1280,720)
	bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	bg.texture=preload("res://art/kiosk.webp")
	screen=place(Control.new(),0,0,1280,720)
	visible=false

func place(node,x,y,w,h):
	add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	return node

func widget(node,x,y,w,h):
	screen.add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	return node

func box(x,y,w,h,col):
	var node=widget(ColorRect.new(),x,y,w,h)
	node.color=col
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE

func caption(value,x,y,w,h,sz,col,alignment=0):
	var n=widget(Label.new(),x,y,w,h)
	n.add_theme_font_override("font",font)
	n.add_theme_font_size_override("font_size",sz)
	n.add_theme_color_override("font_color",col)
	n.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	n.horizontal_alignment=alignment
	n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	n.text=value

func key(value,x,y,w,h,fn,primary=false):
	var b=widget(Button.new(),x,y,w,h)
	b.text=value
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",font)
	b.add_theme_font_size_override("font_size",19)
	for style in ["normal","hover","pressed"]:
		var panel=StyleBoxFlat.new()
		panel.bg_color=GOLD if primary else BLUE
		if style=="hover":panel.bg_color=panel.bg_color.lightened(.16)
		if style=="pressed":panel.bg_color=panel.bg_color.darkened(.15)
		panel.set_corner_radius_all(7)
		b.add_theme_stylebox_override(style,panel)
	b.add_theme_color_override("font_color",INK if primary else WHITE)
	b.add_theme_color_override("font_hover_color",INK if primary else WHITE)
	b.add_theme_color_override("font_pressed_color",INK if primary else WHITE)
	b.pressed.connect(fn)

func begin():
	visible=true
	fish="Karp świeży" if host.carp else "Śledzie w oleju"
	total="29,99 zł" if host.carp else "16,98 zł"
	show_step("start")

func show_step(step,message=""):
	state=step
	for n in screen.get_children():
		screen.remove_child(n)
		n.queue_free()
	box(356,97,570,311,WHITE)
	box(356,97,570,48,BLUE)
	caption("LIPA",376,97,85,48,26,GOLD)
	caption("Kasa samoobsługowa   /   S3",480,97,425,48,18,WHITE,2)
	var detail="1,500 kg    ×    19,99 zł/kg" if host.carp else "2 szt.    ×    8,49 zł"
	match step:
		"start":
			caption("Witaj w LIPA!",380,170,522,56,35,INK,1)
			caption("Kasa przyjmuje wyłącznie płatności kartą.",380,227,522,40,20,BLUE,1)
			key("Rozpocznij zakupy",435,302,412,72,advance,true)
		"product":
			caption("Wybierz produkt",377,153,520,45,27,INK)
			caption("W koszyku   •   "+fish if message=="" else message,377,200,536,40,18,BLUE if message=="" else Color("ad242b"))
			for i in 3:
				key(["1   Karp\n19,99 zł/kg","2   Łosoś\n59,99 zł/kg","3   Śledzie\n8,49 zł/szt."][i],377+i*179,255,170,91,host.choose.bind(i+1))
			caption("Anulowane pozycje   "+str(host.storno),377,355,520,36,16,BLUE)
		"scale":
			caption(fish,377,166,520,40,28,INK)
			caption("Połóż karpia na wadze poniżej ekranu." if host.carp else "Połóż oba słoiki na wadze poniżej ekranu.",377,220,530,43,20,BLUE)
			key("Zmień produkt",378,323,218,58,reset_product)
			key("Połóż na wadze",477,590,326,65,host.weigh,true)
		"basket":
			caption(fish,377,156,516,42,24,INK)
			caption(detail,377,202,520,32,19,BLUE)
			box(377,246,525,2,Color("cbd7df"))
			caption("Do zapłaty",377,256,217,46,22,BLUE)
			caption(total,613,256,290,46,30,INK,2)
			key("Usuń",377,323,142,58,reset_product)
			key("Zapłać kartą",533,323,370,58,advance,true)
		"card":
			caption(total,376,175,530,62,38,INK,1)
			caption("Przyłóż kartę do terminala po prawej.",376,244,530,48,21,BLUE,1)
			key("Wróć",377,321,155,60,show_step.bind("basket",""))
			key("Przyłóż\nkartę",1008,246,110,156,advance,true)
		"receipt":
			caption("Płatność przyjęta",377,165,526,51,29,Color("087253"),1)
			caption(fish+"    •    "+total,377,222,526,41,21,INK,1)
			caption("Odbierz paragon i zabierz zakupy.",377,300,526,50,21,BLUE,1)
			key("Odbierz\nparagon",907,534,152,99,advance,true)

func reset_product():
	host.selected=0
	show_step("product")

func advance():
	if not visible:return
	host.beep(1.35)
	match state:
		"start":show_step("product")
		"scale":host.weigh()
		"basket":show_step("card")
		"card":
			show_step("receipt")
			host.say("Płatność przyjęta. Odbierz paragon.")
		"receipt":
			visible=false
			state=""
			host.finish_purchase()
