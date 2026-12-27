extends Node3D
const Interface=preload("res://scripts/interface.gd")
const Rig=preload("res://scripts/rig.gd")
const Road=preload("res://scripts/road.gd")
const DATA=preload("res://scenes/Routes.res")
var ui
var fade
const FREE_LOOK = ["home","parking","checkout","defense"]
const SKIES = {
	"Home": preload("res://skies/Home.tres"),
	"Forest": preload("res://skies/Forest.tres"),
	"Parking": preload("res://skies/Parking.tres"),
	"Shop": preload("res://skies/Shop.tres"),
	"Return": preload("res://skies/Return.tres")
}
var mode="menu"
var previous=""
var level
var stage=""
var road
var hero
var rig
var wife
var wife_rig
var yaw=0.0
var pitch=.24
var zoom=1.0
var zoom_target=1.0
const ZOOM_MIN=.45
const ZOOM_MAX=1.55
const ZOOM_STEP=.08
const ZOOM_SMOOTHING=10.0
const MAX_WHEEL_STEP=.45
const WHEEL_RADIUS=.43
const BAG_SCALE=.62
# One factor for every person and shopping cart. Furniture and cars are built larger than life.
const PEOPLE=1.3
const PEOPLE_IDS=["Player","Wife","Person0","Person1","Person2","Person3","Rival0","Rival1","Trolley"]
var facing=0.0
var age=0.0
var clock=0.0
var walk=0.0
var item=0
var hp=5
var hits=0
var hurt=0.0
var attack=0.0
var cooldown=0.0
var notice=0.0
var line=""
var walls=[]
var actors=[]
var traffic=[]
var opponents=[]
var pickups=[]
var snow
var marker
var gate=0.0
var muted=false
var record=false
# Counters as they were when the current stage began, restored on retry.
var checkpoint=[0,0]
var quality=2
var confetti
var voices=[]
var tts_queue=[]
var tts_player
const TTS_CLIPS={
"Witaj w sklepie Lipa. Rozpocznij zakupy.":"kasa_0.wav",
"Nieoczekiwany artykuł. Spróbuj ponownie.":"kasa_1.wav",
"Odłóż produkt na wagę.":"kasa_2.wav",
"Dziękuję. Zabierz zakupy!":"kasa_3.wav",
"Płatność przyjęta. Odbierz paragon.":"kasa_4.wav",
"Janusz! Wstawaj i zasuwaj do sklepu LIPA po karpia!":"grazynka_4.wav",
"Gdzie jest karp? Coś ty robił tam?!":"grazynka_5.wav",
"Niedzielna pobudka":"janusz_0.wav",
"Już lecę, Grażynko!":"janusz_1.wav",
"W końcu wracam do mieszkania…":"janusz_2.wav",
"Mam karpia! Ostatni w całym sklepie!":"janusz_3.wav",
"Karpia nie ma, ale śledzie mam!":"janusz_4.wav",
"Hej, hej, karpia daj! Za rok znowu będzie szał!":"janusz_5.wav",
"Pokój, miłość i rodzina, a w gazetce znów przecena!":"janusz_6.wav",
"Wesołych Świąt! Dużo zdrowia i spokoju!":"janusz_7.wav",
"Jeszcze jeden za mną!":"janusz_8.wav",
"Ale ciasno!":"janusz_9.wav",
"Teraz prosto do sklepu!":"janusz_10.wav",
"Osz ty leśna świnio!":"janusz_11.wav"}
var nav=AStarGrid2D.new()
var nav_timer=0.0
var waypoint=Vector3.ZERO
var goal=Vector3.ZERO
var push=false
var carp=false
var storno=0
var selected=0
var defense=0.0
var spawn_timer=0.0
var pulls=0
var tug_delay=0.0
var thief
var enemy_rig
var tray
var prize
var rank=1
var race_s=0.0
var race_speed=0.0
var race_lane=0.0
var race_side=0.0
var steering=0.0
var lean=0.0
var energy=1.0
var archive_index=0
const Bonuses=preload("res://scripts/bonuses.gd")
var aisle: PackedVector4Array=preload("res://scenes/Slalom.tres").get_meta("course")
var finish=(aisle.size()-1)*.1-5.0
var pads=[]
var boost=0.0
var combo=0
var last_s=0.0
var best_time=0.0
var best_times=[]
var race_time=0.0
# Stage to resume in the menu. Empty when no run is in progress.
var progress_stage=""
const PROGRESS_NAMES={"drive":"Droga do sklepu","parking":"Parking LIPA","race":"Wyścig po karpia","return":"Droga powrotna"}
# 0 easy, 1 normal, 2 hard.
var difficulty=1
const DIFFICULTY_NAMES=["Łatwy","Normalny","Trudny"]
# Music, voices and sound effects. 0 is off.
var volume_levels=[3,3,3]
const BUSES=["Muzyka","Głos","Efekty"]
const VOLUME_NAMES=["wył.","35%","65%","100%"]
const VOLUME_GAIN=[1.0,.35,.65,1.0]
var ornaments=[]
var found=0
var keyring
var clue=false
var stages=DATA.get_meta("stages")
var previous_line=-1
var test_input=null
var loading=false
@onready var cam=$Camera
@onready var env=$World.environment

func _ready():
	var score=ConfigFile.new()
	if score.load("user://slalom.cfg")==OK:
		best_time=score.get_value("race","best",0.0)
		for t in score.get_value("race","times",[]):best_times.append(float(t))
		best_times.sort()
		if best_times.size()>5:best_times.resize(5)
	if best_times.is_empty() and best_time>0:best_times.append(best_time)
	read_progress()
	ui=Interface.new(self)
	read_options()
	fade=ui.fade
	tts_player=AudioStreamPlayer.new()
	add_child(tts_player)
	tts_player.finished.connect(_play_next_clip)
	setup_buses()
	if DisplayServer.get_name()!="headless":
		voices=DisplayServer.tts_get_voices_for_language("pl")
		read_sound()
	$FX.stream=load("res://audio/tone.wav")
	menu()

func menu():
	archive_index=0
	stop_speech()
	mode="menu"
	paused_audio(false)
	if is_instance_valid(level):
		remove_child(level)
		level.queue_free()
	level=null
	road=null
	$Music.stop()
	fade.color.a=0
	ui.backdrop.visible=true
	var entries=[]
	if progress_stage!="":
		entries.append(["KONTYNUUJ   •   "+PROGRESS_NAMES.get(progress_stage,"").to_upper(),continue_game])
	entries.append(["NOWA GRA",start])
	entries.append(["OPCJE",settings])
	entries.append(["O GRZE",about])
	entries.append(["WYJŚCIE",quit_game])
	ui.dialog("KARPIA DAJ!","GRUDZIEŃ 2014   /   NIEDZIELNY PORANEK\n\nGrażyna zostaje w domu. Znajdź klucze, jedź do sklepu LIPA i wygraj wyścig po ostatniego karpia!",entries,"","main")

func read_progress():
	progress_stage=""
	var cfg=ConfigFile.new()
	if cfg.load("user://progress.cfg")==OK:
		var id=str(cfg.get_value("progress","stage",""))
		if PROGRESS_NAMES.has(id):progress_stage=id

func save_progress(id):
	progress_stage=id
	var cfg=ConfigFile.new()
	cfg.set_value("progress","stage",id)
	cfg.save("user://progress.cfg")

func clear_progress():
	progress_stage=""
	var cfg=ConfigFile.new()
	cfg.set_value("progress","stage","")
	cfg.save("user://progress.cfg")

func continue_game():
	if loading:return
	match progress_stage:
		"drive":drive(false)
		"parking":parking()
		"race":race()
		"return":drive(true)
		_:start()

func quit_game():
	get_tree().quit()

func about():
	ui.dialog("O grze","Gra powstała jako test harnessu, stworzona została przez Krzysztofa Strehlau z użyciem modeli: Claude Sonnet 5.6, OpenAI Astra 5.3, Qwen4 35B A3B, Suno V6 Mini, GPT Image v2",[["Jak grać?",help_page],["Skąd ten karp?",archive],["Wróć",menu]])

func help_page():
	if ui.mobile:
		ui.dialog("Jak grać?","Lewy kciuk • ruch i jazda\nPrawy kciuk • obrót kamery\n⚡ • pchnięcie, chwyt, powrót auta\n✦ • szukaj bombek\nII • pauza\nKasa • przeciągaj produkty",[["Wróć",about]])
		return
	ui.dialog("Jak grać?","WASD lub strzałki • ruch     Shift • bieg\nMysz • obrót     Kółko • zoom     F • bombki\nSpacja • pchnięcie lub chwyt     R • powrót auta\nWózek • najedź na strzałki turbo     Kasa • przeciągaj\nEsc • pauza      F11 • pełny ekran\nPad • lewy drążek ruch, prawy obrót, A akcja, B pauza, X bombki",[["Wróć",about]])

func archive():
	var pics=["wroclaw","warszawa","parking","karpie"]
	var credits=["Wrocław  •  Julo / fotopolska.eu  •  domena publiczna","Warszawa  •  Panek  •  CC BY-SA 4.0","Tomaszów Mazowiecki  •  CC0","Karpie  •  Dezidor  •  CC BY-SA 3.0"]
	ui.dialog("Skąd ten karp?","W grudniu 2014 roku promocje na karpia przyciągnęły tłumy. W tej historii to ty stajesz w kolejce.\n\n"+credits[archive_index],[["Następne zdjęcie",next_photo],["Wróć",about]],pics[archive_index]+".jpg")

func next_photo():
	archive_index=(archive_index+1)%4
	archive()

var options=[3,2,2,1,2,2,1,2,1]
const LABELS=["Skala 3D","MSAA","Limit FPS","V-Sync","Cienie","Opady","Mgła","Widok za oknem","Ekspozycja"]
const VALUES=[["60%","75%","85%","100%","125%"],["wył.","2×","4×","8×"],["30","60","90","120","bez limitu"],["wył.","wł."],["wył.","krótkie","średnie","dalekie"],["wył.","lekkie","średnie","gęste"],["lekka","normalna","gęsta"],["480p","630p","720p","1080p"],["ciemniej","normalna","jaśniej"]]
var courtyard
var window_camera
var flakes
var graphics_page=0
var custom_profile=false

func read_options():
	# Phones start on the low profile. A saved choice overrides it.
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		quality=0
		options=[1,0,1,1,0,1,1,0,1]
	var config=ConfigFile.new()
	if config.load("user://video.cfg")==OK:
		custom_profile=config.get_value("video","custom",false)
		quality=clampi(int(config.get_value("video","quality",quality)),0,3)
		for i in options.size():
			options[i]=clampi(int(config.get_value("video",str(i),options[i])),0,VALUES[i].size()-1)
	apply_options()

func apply_options():
	var vp=get_viewport()
	vp.scaling_3d_scale=[.6,.75,.85,1.,1.25][options[0]]
	vp.msaa_3d=options[1]
	# FXAA smooths thin wires and cart grids. Anisotropy keeps the road and floor textures sharp at a distance.
	vp.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA if options[1]>0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.anisotropic_filtering_level=[Viewport.ANISOTROPY_DISABLED,Viewport.ANISOTROPY_2X,Viewport.ANISOTROPY_4X,Viewport.ANISOTROPY_8X][options[1]]
	Engine.max_fps=[30,60,90,120,0][options[2]]
	if DisplayServer.get_name()!="headless":DisplayServer.window_set_vsync_mode(options[3])
	post_effects()
	env.tonemap_exposure=[.66,.78,.94][options[8]]
	$Sun.directional_shadow_max_distance=[16,24,34,48][options[4]]
	$Sun.shadow_enabled=stage in ["Parking","Forest","Return"] and options[4]>0
	env.fog_density=(.019 if stage in ["Forest","Return"] else (.009 if stage=="Parking" else .018))*[.68,1.,1.35][options[6]]
	if is_instance_valid(level):
		for child in level.get_children():
			if child is OmniLight3D and stage=="Home":
				child.shadow_enabled=options[4]>=1
	if is_instance_valid(courtyard):
		var h=[480,630,720,1080][options[7]]
		courtyard.size=Vector2i(roundi(h*16./9.),h)
	for emitter in [snow,flakes]:
		if is_instance_valid(emitter):
			emitter.visible=options[5]>0
			emitter.multimesh.visible_instance_count=snow_count()

# Screen effects follow the profile. Low keeps them all off.
func post_effects():
	env.glow_enabled=quality>=1
	env.glow_intensity=.4
	env.glow_bloom=.03
	env.glow_hdr_threshold=1.0
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled=quality>=2
	env.ssao_radius=.8
	env.ssao_intensity=2.2
	env.adjustment_enabled=quality>=1
	env.adjustment_contrast=1.07
	env.adjustment_saturation=1.04

func save_options():
	var cfg=ConfigFile.new()
	cfg.set_value("video","quality",quality)
	cfg.set_value("video","custom",custom_profile)
	for i in options.size():cfg.set_value("video",str(i),options[i])
	cfg.save("user://video.cfg")
	apply_options()

func settings():
	ui.dialog("Ustawienia","Zmiany obrazu zapisują się automatycznie.\n\nProfil   •   "+("Własny" if custom_profile else ["Niski","Średni","Wysoki","Ultra"][quality]),[["Zmień profil",change_quality],["Grafika szczegółowa",graphics.bind(0)],["Poziom trudności   •   "+DIFFICULTY_NAMES[difficulty],change_difficulty],["Dźwięk   •   "+("wył." if muted else "wł."),toggle_settings],["Muzyka   •   "+VOLUME_NAMES[volume_levels[0]],cycle_volume.bind(0)],["Głosy   •   "+VOLUME_NAMES[volume_levels[1]],cycle_volume.bind(1)],["Efekty   •   "+VOLUME_NAMES[volume_levels[2]],cycle_volume.bind(2)],["Pełny ekran",fullscreen],["Wróć",settings_back]])

func change_difficulty():
	difficulty=(difficulty+1)%DIFFICULTY_NAMES.size()
	save_sound()
	settings()

func cycle_volume(i):
	volume_levels[i]=(volume_levels[i]+1)%VOLUME_NAMES.size()
	apply_volumes()
	save_sound()
	settings()

func settings_back():
	if mode=="paused":show_pause_menu()
	else:menu()

func graphics(page):
	graphics_page=page
	var buttons=[]
	for i in range(page*3,page*3+3):
		buttons.append([LABELS[i]+"   •   "+VALUES[i][options[i]],change_option.bind(i)])
	buttons.append(["Następna strona   →",graphics.bind((page+1)%3)])
	buttons.append(["Wróć",settings])
	ui.dialog("Grafika   %d / 3"%(page+1),["Skala dotyczy świata 3D. Interfejs pozostaje ostry. Wyższe MSAA mocniej obciąża kartę graficzną.","Krótkie cienie i lekkie opady odciążają parking. Synchronizacja pionowa może ograniczać liczbę klatek.","Rozdzielczość widoku za oknem dotyczy tylko mieszkania. Ekspozycja zmienia jasność świata gry."][page],buttons)

func change_option(i):
	custom_profile=true
	options[i]=(options[i]+1)%VALUES[i].size()
	save_options()
	graphics(graphics_page)

func change_quality():
	custom_profile=false
	quality=(quality+1)%4
	options=[[1,0,1,1,0,1,1,0,1],[2,1,1,1,1,1,1,1,1],[3,2,2,1,2,2,1,2,1],[3,3,4,1,3,3,1,3,1]][quality].duplicate()
	save_options()
	settings()

const PLAYER_LAYER = 1 << 19

func install_mirrors():
	var pair = level.get_node("Part_6_15")
	pair.visible = false
	for i in pair.multimesh.instance_count:
		var mirror = preload("res://scripts/mirror.gd").new()
		level.add_child(mirror)
		mirror.setup(pair.transform * pair.multimesh.get_instance_transform(i), cam)

func windows():
	courtyard=SubViewport.new()
	courtyard.own_world_3d=true
	courtyard.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	level.add_child(courtyard)
	var houses=preload("res://scenes/Courtyard.tscn").instantiate()
	courtyard.add_child(houses)
	houses.position.y=-4.5
	window_camera=Camera3D.new()
	courtyard.add_child(window_camera)
	window_camera.environment=env.duplicate()
	var sky=window_camera.environment
	sky.ambient_light_color=Color("c4dcff")
	sky.ambient_light_energy=0.2
	sky.fog_enabled=true
	sky.fog_density=.007
	sky.fog_sky_affect=0.0
	sky.background_mode=Environment.BG_SKY
	sky.sky=SKIES["Home"]
	window_camera.current=true
	sky.fog_light_color=Color("a7bdd3")
	sky.tonemap_exposure=1.
	var sun=DirectionalLight3D.new()
	courtyard.add_child(sun)
	sun.rotation_degrees=Vector3(-29,32,0)
	sun.light_energy=1.1
	sun.light_color=Color("fff0da")
	weather()
	flakes=snow
	snow=null
	flakes.reparent(courtyard,false)
	var glass=ShaderMaterial.new()
	glass.shader=preload("res://scripts/window.gdshader")
	glass.set_shader_parameter("courtyard",courtyard.get_texture())
	level.get_node("Part_6_80").material_override=glass

var weather_time=0.0
func _process(_dt):
	if not ui:return
	ui.animate_loading(_dt)
	if mode!="paused":
		weather_time+=_dt
		for field in [snow,flakes]:
			if is_instance_valid(field):field.material_override.set_shader_parameter("seconds",weather_time)
	if stage=="Home" and is_instance_valid(window_camera) and is_instance_valid(level):
		window_camera.transform=cam.transform
		window_camera.fov=cam.fov
		flakes.position=cam.position-cam.basis.z*15+Vector3.UP*5

func _notification(what):
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and ui:go_back()
	# Pause when the player switches to another window.
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and ui and not loading and mode!="paused":pause()

func setup_buses():
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name)<0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus_name)
	$Music.bus=BUSES[0]
	tts_player.bus=BUSES[1]
	$FX.bus=BUSES[2]
	apply_volumes()

func apply_volumes():
	for i in BUSES.size():
		var idx=AudioServer.get_bus_index(BUSES[i])
		if idx<0:continue
		AudioServer.set_bus_mute(idx,volume_levels[i]==0)
		AudioServer.set_bus_volume_db(idx,linear_to_db(VOLUME_GAIN[volume_levels[i]]))

func read_sound():
	var cfg=ConfigFile.new()
	if cfg.load("user://audio.cfg")==OK:
		if bool(cfg.get_value("audio","muted",false))!=muted:mute()
		difficulty=clampi(int(cfg.get_value("audio","difficulty",difficulty)),0,DIFFICULTY_NAMES.size()-1)
		for i in volume_levels.size():
			volume_levels[i]=clampi(int(cfg.get_value("audio","volume"+str(i),volume_levels[i])),0,VOLUME_NAMES.size()-1)
	apply_volumes()

func save_sound():
	if DisplayServer.get_name()=="headless":return
	var cfg=ConfigFile.new()
	cfg.set_value("audio","muted",muted)
	cfg.set_value("audio","difficulty",difficulty)
	for i in volume_levels.size():cfg.set_value("audio","volume"+str(i),volume_levels[i])
	cfg.save("user://audio.cfg")

func toggle_settings():
	mute()
	save_sound()
	settings()

func fullscreen():
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)

func mute():
	muted=not muted
	AudioServer.set_bus_mute(0,muted)
	if muted:stop_speech()

func say(s):
	if muted:return
	if TTS_CLIPS.has(s) and ResourceLoader.exists("res://audio/tts/"+TTS_CLIPS[s]):
		tts_queue.append(TTS_CLIPS[s])
		if not tts_player.playing:_play_next_clip()
	elif voices:DisplayServer.tts_speak(s,voices[0],78,1,1,0,true)

func _play_next_clip():
	while not tts_queue.is_empty():
		var stream=load("res://audio/tts/"+tts_queue.pop_front())
		if stream!=null:
			tts_player.stream=stream
			tts_player.play()
			return

func stop_speech():
	tts_queue.clear()
	if tts_player:
		tts_player.stop()
		tts_player.stream_paused=false
	if voices:DisplayServer.tts_stop()

func beep(rate=1.0):
	$FX.pitch_scale=rate
	$FX.play()

func music(file):
	var clip=load("res://audio/"+file+".mp3")
	if clip==$Music.stream and $Music.playing:return
	clip.loop=true
	$Music.stream=clip
	$Music.play()

# Rolls (and steers) the wheels of a car whose local +Z points to its front bumper.
# The "_90" meshes are the side windows, so wheels are rebuilt from the tyre and rim multimeshes.
func spin_wheels(car,dist,steer=0.0):
	if car==null:return
	if not car.has_meta("wheels"):car.set_meta("wheels",build_wheels(car))
	for wheel in car.get_meta("wheels"):
		# The step is capped so that fast spokes do not appear to turn backwards.
		var step=clampf(dist/WHEEL_RADIUS,-MAX_WHEEL_STEP,MAX_WHEEL_STEP)
		wheel.spin.rotation.x=fmod(wheel.spin.rotation.x+step,TAU)
		if wheel.front:wheel.pivot.rotation.y=steer

func build_wheels(car):
	var tyres=car.get_node_or_null("Part_82_239")
	var rims=car.get_node_or_null("Part_83_196")
	if tyres==null or rims==null:return []
	var metal=StandardMaterial3D.new()
	metal.albedo_color=Color("d5dde6")
	metal.metallic=.85
	metal.roughness=.22
	var spoke=BoxMesh.new()
	spoke.size=Vector3(.03,.25,.06)
	var wheels=[]
	for i in tyres.multimesh.instance_count:
		var at=tyres.multimesh.get_instance_transform(i)
		var pivot=Node3D.new()
		car.add_child(pivot)
		pivot.position=at.origin
		var spin=Node3D.new()
		pivot.add_child(spin)
		for source in [tyres,rims]:
			var part=MeshInstance3D.new()
			part.mesh=source.multimesh.mesh
			part.material_override=source.material_override
			part.basis=source.multimesh.get_instance_transform(i).basis
			spin.add_child(part)
		for k in 5:
			var bar=MeshInstance3D.new()
			bar.mesh=spoke
			bar.material_override=metal
			var turn=Basis(Vector3.RIGHT,TAU*k/5.0)
			bar.transform=Transform3D(turn,Vector3(signf(at.origin.x)*.16,0,0)+turn*Vector3(0,.13,0))
			spin.add_child(bar)
		wheels.append({"pivot":pivot,"spin":spin,"front":at.origin.z>0})
	for n in ["Part_82_239","Part_83_196","Part_3_197"]:
		var old=car.get_node_or_null(n)
		if old!=null:old.visible=false
	return wheels

func motor(parent,rate):
	var n=AudioStreamPlayer3D.new()
	parent.add_child(n)
	n.stream=load("res://audio/engine.wav")
	n.stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	n.stream.loop_end=24000
	n.pitch_scale=rate
	n.bus=BUSES[2]
	n.max_distance=38
	n.unit_size=8
	n.volume_db=-12
	n.play()
	return n

func paused_audio(paused):
	$Music.stream_paused=paused
	if tts_player:tts_player.stream_paused=paused
	if not is_instance_valid(level):return
	for n in level.find_children("*","AudioStreamPlayer3D",true,false):n.stream_paused=paused
	for n in level.find_children("*","CPUParticles3D",true,false):n.speed_scale=0.0 if paused else 1.0

func pause():
	if mode=="paused":
		mode=previous
		paused_audio(false)
		ui.play()
	elif mode not in ["menu","scan","loss","end","loading"]:
		previous=mode
		mode="paused"
		paused_audio(true)
		show_pause_menu()

func show_pause_menu():
	ui.dialog("Pauza","Dowieź zakupy do domu." if previous=="return" else ui.task.text,[["Wznów",pause],["Ponów etap",restart_stage],["Ustawienia",settings],["Menu główne",menu]])

# Restart the stage the player is in, not the whole run.
func restart_stage():
	stop_speech()
	paused_audio(false)
	hits=checkpoint[0]
	storno=checkpoint[1]
	match previous:
		"drive":drive(false)
		"return":drive(true)
		"parking":parking()
		"race","tug","checkout","defense":race()
		"final":finale()
		_:start()

func _input(e):
	if not ui or loading:return
	ui.touchscreen(e)
	if e is InputEventJoypadButton:
		if e.pressed:gamepad(e.button_index)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_F and mode=="home":toggle_clue()
		if ui.panel.visible and not ui.actions.is_empty():
			if e.keycode in [KEY_UP,KEY_DOWN,KEY_W,KEY_S]:
				ui.select_button(ui.choice+(-1 if e.keycode in [KEY_UP,KEY_W] else 1))
				get_viewport().set_input_as_handled()
				return
			if e.keycode in [KEY_ENTER,KEY_KP_ENTER]:
				ui.actions[ui.choice][1].call()
				get_viewport().set_input_as_handled()
				return
			if e.keycode==KEY_ESCAPE:
				if ui.actions[-1][0]=="Wróć":ui.actions[-1][1].call()
				elif mode=="paused":pause()
				elif mode in ["loss","end"]:menu()
				return
		if e.keycode==KEY_F11:fullscreen()
		if e.keycode==KEY_M:
			mute()
			save_sound()
			if ui.panel.visible and ui.title.text=="Ustawienia":settings()
		if e.keycode==KEY_ESCAPE:
			if mode in ["intro","final"]:action()
			elif mode=="scan":return
			elif mode=="menu":menu()
			else:pause()
		if e.keycode==KEY_R and mode in ["drive","return"]:push=true
		if e.keycode==KEY_SPACE:action()
		if mode=="scan":
			if e.keycode in [KEY_1,KEY_2,KEY_3]:choose(e.keycode-KEY_0)
			elif e.keycode in [KEY_ENTER,KEY_KP_ENTER]:ui.terminal.advance()
		elif e.keycode==KEY_ENTER and mode in ["intro","final"]:action()
	if mode in FREE_LOOK and not loading:
		if e is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and e.device!=-1:
			turn_camera(e.screen_relative)
		if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			# Touchpads report fractions of a notch in "factor".
			var step=ZOOM_STEP*(e.factor if e.factor>0 else 1.0)
			if e.button_index==MOUSE_BUTTON_WHEEL_UP:step=-step
			zoom_target=clampf(zoom_target+step,ZOOM_MIN,ZOOM_MAX)

# Gamepad: left stick moves, right stick turns the camera, A acts, B pauses or goes back.
func gamepad(button):
	if ui.panel.visible and not ui.actions.is_empty():
		if button in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
			ui.select_button(ui.choice+(-1 if button==JOY_BUTTON_DPAD_UP else 1))
		elif button==JOY_BUTTON_A:
			ui.actions[ui.choice][1].call()
		elif button in [JOY_BUTTON_B,JOY_BUTTON_START]:
			if ui.actions[-1][0]=="Wróć":ui.actions[-1][1].call()
			elif mode=="paused":pause()
			elif mode in ["loss","end"]:menu()
		return
	match button:
		JOY_BUTTON_A:
			action()
		JOY_BUTTON_B,JOY_BUTTON_START:
			if mode in ["intro","final"]:action()
			elif mode in ["loss","end"]:menu()
			elif mode!="scan":pause()
		JOY_BUTTON_X:
			if mode=="home":toggle_clue()
		JOY_BUTTON_Y:
			if mode in ["drive","return"]:push=true

func toggle_clue():
	clue=(not clue) and found<5
	nav_timer=0

func turn_camera(motion):
	if mode not in FREE_LOOK:return
	yaw+=motion.x*.0035
	pitch=clampf(pitch+motion.y*.003,-.68,.82)

# Android back button: go back in dialogs, pause during play.
func go_back():
	if loading or mode=="scan":return
	if ui.panel.visible and not ui.actions.is_empty() and ui.actions[-1][0]=="Wróć":ui.actions[-1][1].call()
	elif mode=="menu":quit_game()
	elif mode in ["loss","end"]:menu()
	else:pause()

const TOUCH_HINTS={
	"intro":"⚡ pomiń","final":"⚡ pomiń finał",
	"home":"Lewy kciuk ruch   •   Prawy obrót   •   ✦ bombki",
	"parking":"Lewy kciuk ruch   •   Prawy obrót   •   ⚡ pchnięcie",
	"checkout":"Lewy kciuk ruch   •   Prawy obrót   •   ⚡ pchnięcie",
	"defense":"Lewy kciuk ruch   •   Prawy obrót   •   ⚡ pchnięcie",
	"drive":"Lewy kciuk: kierownica i gaz   •   ⚡ powrót na drogę",
	"return":"Lewy kciuk: kierownica i gaz   •   ⚡ powrót na drogę",
	"race":"Lewy kciuk: skręt, gaz, hamulec   •   ⚡ pchnięcie",
	"tug":"Stukaj ⚡, żeby szarpać!"}

func action():
	match mode:
		"intro":begin_walk()
		"final":receipt()
		"drive","return":push=true
		"tug":
			if tug_delay<=0 and age<tug_limit() and pulls<6:
				pulls+=1
				tug_delay=.16
				beep(.85+pulls*.16)
		"race","parking","checkout","defense":
			if mode=="race" and (age<2.6 or energy<.16):return
			if cooldown<=0:
				attack=.53
				cooldown=1.05
				beep(.55)

func axis():
	if test_input!=null:return test_input
	var x=int(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-int(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	var y=int(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))-int(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
	var pad=Vector2(Input.get_joy_axis(0,JOY_AXIS_LEFT_X),-Input.get_joy_axis(0,JOY_AXIS_LEFT_Y))
	if pad.length()<.22:pad=Vector2.ZERO
	elif pad.length()>1:pad=pad.normalized()
	return (Vector2(x,y)+ui.stick+pad).clamp(Vector2(-1,-1),Vector2.ONE)

func spawn(id,pos=Vector3.ZERO,parent=null):
	var n=load("res://models/"+id+".tscn").instantiate()
	# Children of a person (the carried bag) inherit the factor already.
	if id in PEOPLE_IDS:n.scale=Vector3.ONE*PEOPLE
	(level if parent==null else parent).add_child(n)
	if id in ["Trolley","Rival0","Rival1"]:new_cart(n,id!="Trolley")
	n.position=pos
	if id in ["Car1","Car2","Car3"]:
		# Local +Z points towards the front bumper on traffic models.
		for side in [-1,1]:
			var beam=SpotLight3D.new()
			n.add_child(beam)
			beam.position=Vector3(side*.749,.88,2.29)
			beam.rotation=Vector3(-.15,PI,0)
			beam.light_color=Color("fff1d2")
			beam.light_energy=4.5 if stage=="Parking" else 10.0
			beam.light_specular=.28
			beam.spot_angle=23
			beam.spot_range=14
			beam.distance_fade_enabled=true
			beam.distance_fade_begin=30
			beam.distance_fade_length=12
	if id=="Player" and stage=="Home":
		for part in n.find_children("*","VisualInstance3D",true,false):
			part.layers=PLAYER_LAYER
	return n

# Replaces the blocky basket of the saved models. Goods, shadow and the person stay.
func new_cart(n,rival):
	for part in ["Part_2_196","Part_2_205","Part_2_163","Part_3_197"]:
		var old=n.get_node_or_null(part)
		if old!=null:old.visible=false
	var cart=preload("res://scripts/cart.gd").new()
	n.add_child(cart)
	# Rival carts face +Z and have their handle at z=-0.283.
	if rival:
		cart.rotation.y=PI
		cart.position.z=-.068

func set_zoom(value):
	zoom=value
	zoom_target=value

func look(p,target):
	cam.position=p
	cam.look_at(target)

func hud(task,hint,stats,bar=1.0,msg=""):
	ui.task.text=task
	var tips=TOUCH_HINTS.get(mode,hint) if ui.mobile else hint
	for gap in ["    ","   |   ","   •   ","   "]:tips=tips.replace(gap,"\n")
	if tips!=ui.hint.text:
		ui.hint.text=tips
		ui.place_hint.call_deferred()
	ui.stats.text=stats
	ui.progress.value=clampf(bar,0,1)
	ui.note.text=msg

func tell(s,t=2.0):
	line=s
	notice=t

# Difficulty: easy gives more hearts and time. Hard does the opposite.
func max_hp():
	return [6,5,4][difficulty]+(1 if found==5 and stage in ["Shop","Parking"] else 0)

func rival_pace():
	return [.88,1.0,1.08][difficulty]

func tug_limit():
	return [5.7,4.4,3.7][difficulty]

func defense_goal():
	return [8.0,10.0,13.0][difficulty]

func defense_interval():
	return [1.9,1.53,1.25][difficulty]

func load_level(id,card=""):
	if is_instance_valid(level):
		remove_child(level)
		level.queue_free()
	road=null
	actors.clear()
	traffic.clear()
	opponents.clear()
	pickups.clear()
	hero=null
	wife=null
	prize=null
	snow=null
	courtyard=null
	flakes=null
	window_camera=null
	marker=null
	stage=id
	cam.fov=61.0
	ui.play()
	loading=true
	ui.show_loading(id if card=="" else card)
	fade.color.a=1.0
	level=null
	var scene_path="res://scenes/"+id+".tscn"
	var packed: PackedScene
	var headless=DisplayServer.get_name()=="headless"
	var started_ms=Time.get_ticks_msec()
	if not headless and ResourceLoader.load_threaded_request(scene_path,"PackedScene")==OK:
		while ResourceLoader.load_threaded_get_status(scene_path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(scene_path)==ResourceLoader.THREAD_LOAD_LOADED:
			packed=ResourceLoader.load_threaded_get(scene_path)
	if packed==null:packed=load(scene_path)
	level=packed.instantiate()
	add_child(level)
	age=0.0
	clock=0.0
	attack=0.0
	cooldown=0.0
	hurt=0.0
	notice=0.0
	walk=0.0
	hp=max_hp()
	item=0
	gate=0.0
	push=false
	nav_timer=0
	walls=DATA.get_meta("walls").get(id,[])
	var forest=id in ["Forest","Return"]
	var outside=forest or id=="Parking"
	$Sun.visible=id!="Home"
	$Sun.light_energy=.56 if forest else (.52 if outside else .32)
	$Sun.light_color=Color("a7c7ff") if forest else (Color("acc9ff") if outside else Color("f5faff"))
	$Sun.rotation_degrees=Vector3(-32,-42,0) if outside else Vector3(-75,18,0)
	env.ambient_light_color=Color("87a5d9") if forest else (Color("fff3e4") if id=="Home" else (Color("a7c7f5") if id=="Parking" else Color("e6f1ff")))
	env.ambient_light_energy={"Home":.14,"Shop":.16}.get(id,.2)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution=0.0
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED if id=="Home" else Environment.REFLECTION_SOURCE_SKY
	env.fog_sky_affect=0.04 if forest else 0.0
	env.fog_enabled=outside and id!="Home"
	env.fog_light_color=Color("1a304f") if forest else Color("58769c")
	env.background_mode=Environment.BG_SKY
	env.ssr_enabled=outside or id=="Shop"
	env.ssr_max_steps=112
	env.ssr_depth_tolerance=0.075
	cam.set_cull_mask_value(20,true)
	env.background_color=Color("122239")
	cam.far=130 if outside else 90
	if outside:weather()
	env.sky=SKIES[id]
	env.background_energy_multiplier=1.15 if forest else 1.0
	# Lamps saved in the scenes.
	for lamp in level.find_children("*","OmniLight3D",true,false):lamp.light_energy*=.72
	if id=="Home":
		windows()
		install_mirrors()
	if headless:
		loading=false
		ui.loading.visible=false
	else:
		var tw=create_tween()
		tw.tween_interval(maxf(.15,2.2-(Time.get_ticks_msec()-started_ms)*.001))
		tw.tween_callback(func():
			loading=false
			ui.hide_loading())
	apply_options()
	if id=="Shop":
		for x in [0,11,-11,22,-22]:
			for z in [-10,2,14]:
				var ceiling=OmniLight3D.new()
				level.add_child(ceiling)
				ceiling.position=Vector3(x,4.35,z)
				ceiling.light_energy=2.4
				ceiling.light_color=Color("f1f8ff")
				ceiling.omni_range=8.6
				ceiling.distance_fade_enabled=true
				ceiling.distance_fade_begin=12
				ceiling.distance_fade_length=7
		for x in [-2,22]:
			var light=OmniLight3D.new()
			level.add_child(light)
			light.position=Vector3(x,3.55,-19.5)
			light.omni_range=7
			light.light_energy=1.7
			light.light_color=Color("fce4c5") if x>0 else Color("def2ff")

func soft_particle():
	var texture=GradientTexture2D.new()
	texture.gradient=Gradient.new()
	texture.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	texture.fill=GradientTexture2D.FILL_RADIAL
	texture.fill_from=Vector2(.5,.5)
	texture.fill_to=Vector2(.99,.5)
	texture.width=32
	texture.height=32
	return texture

func snow_count():
	return [1,1400,2400,3800][options[5]] if stage=="Parking" else [1,720,1500,2700][options[5]]

func weather():
	snow=MultiMeshInstance3D.new()
	level.add_child(snow)
	snow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=3800
	mm.visible_instance_count=snow_count()
	var rng=RandomNumberGenerator.new()
	rng.seed=24122014
	for i in mm.instance_count:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	snow.multimesh=mm
	snow.custom_aabb=AABB(Vector3(-32,-32,-32),Vector3(64,64,64))
	var m=ShaderMaterial.new()
	m.shader=preload("res://scripts/snow.gdshader")
	m.set_shader_parameter("floor_height",-5.0 if stage in ["Home","Forest","Return"] else 0.0)
	snow.material_override=m

func start():
	paused_audio(false)
	clear_progress()
	carp=false
	storno=0
	hits=0
	await load_level("Home")
	music("winter-shopping-march")
	hero=spawn("Player",Vector3(-2,0,4.77))
	rig=Rig.new(hero)
	wife=spawn("Wife",Vector3(1.14,0,-1.62))
	wife.rotation.y=-.23
	hero.rotation.y=-.45
	previous_line=-1
	mode="intro"
	intro()

func intro():
	var s=""
	var idx=0
	if age<2.1:
		look(Vector3(3.2+age*.44,2.1,-3.1),Vector3(6.51,2,-6.42))
		s="Niedzielna pobudka"
	elif age<8:
		idx=1
		look(Vector3(.1,2.25,1.9-(age-2)*.34),Vector3(1.14,2.08,-1.62))
		s="Janusz! Wstawaj i zasuwaj do sklepu LIPA po karpia!"
	else:
		idx=2
		look(Vector3(-.6,2.15,2.0+age*.09),Vector3(-2,1.9,4.77))
		s="Już lecę, Grażynko!"
	if idx!=previous_line:
		previous_line=idx
		say(s)
	hero.rotation.x=.45*maxf(0,1-age/2)
	wife.rotation.z=.09*sin(age*5)
	hud("KARPIA DAJ!","Spacja • pomiń","Grudzień 2014",age/11.0,s)
	if age>11.0:begin_walk()

func hide_ornaments():
	ornaments.clear()
	found=0
	clue=false
	var points=[Vector3(-5.3,1,3.0),Vector3(8.1,1,7.8),Vector3(17.6,1,3.0),Vector3(-13.5,1,-6.2),Vector3(-.2,1,-8.6)]
	for i in points.size():
		ornaments.append(Bonuses.ornament(level,points[i],i))
	keyring=Bonuses.keys(level,Vector3(12.4,1,4.2))

func find_ornaments():
	var nearest=null
	var distance=INF
	for i in ornaments.size():
		var ball=ornaments[i]
		if not ball.visible:continue
		ball.position.y=1+.1*sin(clock*2.6+i)
		ball.rotation.y=clock*1.6
		var d=hero.position.distance_to(Vector3(ball.position.x,0,ball.position.z))
		if d<1.17 and not solid(hero.position.lerp(ball.position,.5),.1):
			ball.visible=false
			found+=1
			beep(1.25+.13*found)
			tell("Komplet bombek! Dodatkowe serce w sklepie" if found==5 else "Bombka   %d / 5"%found)
			if found==5:clue=false
		elif d<distance:
			distance=d
			nearest=ball
	return nearest

func begin_walk():
	stop_speech()
	mode="home"
	hide_ornaments()
	age=0
	hero.rotation.x=0
	yaw=.32
	facing=.32
	pitch=.21
	set_zoom(.8)
	pickups=[spawn("ShoppingBag",Vector3(1.04,.23,2.28)),spawn("flyer",Vector3(-2.36,.23,-1.45))]
	create_guide()
	follow()

func drive(back=false):
	checkpoint=[hits,storno]
	await load_level("Return" if back else "Forest")
	mode="return" if back else "drive"
	road=Road.new(self,back)
	save_progress(mode)

func parking():
	checkpoint=[hits,storno]
	await load_level("Parking")
	music("karpia-daj")
	mode="parking"
	save_progress("parking")
	yaw=.127
	facing=yaw
	set_zoom(1.0)
	pitch=.21
	hero=spawn("Trolley",Vector3(0,0,23))
	rig=Rig.new(hero)
	for p in stages[1].crowd:customer(p[0],p[1])
	for i in 3:
		var car=spawn("Car"+str(i+1),Vector3(4,0,[15.7,2.1,-11.3][i]))
		motor(car,.8+i*.1)
		traffic.append(car)
	for i in 2:
		var car=spawn("Car"+str(i+1),Vector3((i*2-1)*36,0,0))
		car.rotation.y=PI*i
		traffic.append(car)
		motor(car,1.2)
	create_guide()
	follow()

func lose():
	previous=mode
	mode="loss"
	paused_audio(true)
	var why="Wyprzedź co najmniej cztery auta przed zjazdem do sklepu LIPA." if previous=="drive" else ("Dowieź zakupy do domu." if previous=="return" else "Klienci wygrali starcie. Spróbuj pchnąć wózek chwilę przed kontaktem.")
	ui.dialog("Za wolno!" if previous in ["drive","return"] else "A ja tylko chciałem ryb!",why,[["Jeszcze raz",retry],["Menu główne",menu]])

func retry():
	stop_speech()
	paused_audio(false)
	hits=checkpoint[0]
	storno=checkpoint[1]
	if previous=="drive":drive()
	elif previous=="return":drive(true)
	elif previous=="parking":parking()
	else:race()

func solid(p,pad=.8,y=0.0):
	if maxf(absf(p.x),absf(p.z))>(27 if stage=="Shop" else 30)-pad:return true
	if stage=="Parking" and gate<1 and absf(p.x-6)<3.7 and absf(p.z+24.12)<pad+.05:return true
	for wall in walls:
		if y<wall.h and absf(p.x-wall.x)<wall.w+pad and absf(p.z-wall.z)<wall.d+pad:return true
	return false

func radius():
	return .58 if stage=="Home" else (1.29 if stage=="Shop" else 1.12)

func create_guide():
	nav.region=Rect2i(-60,-60,121,121)
	nav.cell_size=Vector2.ONE*.5
	nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	var pad=radius()+.04
	var limit=floori(((27 if stage=="Shop" else 30)-pad)*2)
	nav.fill_solid_region(nav.region,true)
	nav.fill_solid_region(Rect2i(-limit,-limit,limit*2+1,limit*2+1),false)
	var obstacles=walls.duplicate()
	if stage=="Parking" and gate<1:obstacles.append({"x":6,"z":-24.12,"w":3.7,"d":.05})
	for w in obstacles:
		var low=Vector2i(floori((w.x-w.w-pad)*2)+1,floori((w.z-w.d-pad)*2)+1)
		var high=Vector2i(ceili((w.x+w.w+pad)*2),ceili((w.z+w.d+pad)*2))
		var rect=Rect2i(low,high-low).intersection(nav.region)
		if rect.has_area():nav.fill_solid_region(rect,true)
	if not is_instance_valid(marker):
		marker=MeshInstance3D.new()
		level.add_child(marker)
		var cone=CylinderMesh.new()
		cone.top_radius=.3
		cone.bottom_radius=0
		cone.height=.54
		var m=StandardMaterial3D.new()
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color=Color("ffce24")
		cone.material=m
		marker.mesh=cone
	nav_timer=0

func nearest_cell(p):
	var origin=Vector2i(roundi(p.x*2),roundi(p.z*2))
	var best=origin
	var best_d=999.0
	for x in range(-5,6):
		for z in range(-5,6):
			var cell=origin+Vector2i(x,z)
			var dist=Vector2(cell).distance_squared_to(Vector2(p.x*2,p.z*2))
			if dist<best_d and nav.region.has_point(cell) and not nav.is_point_solid(cell):
				best=cell
				best_d=dist
	return best

func guide(target):
	if goal!=target or nav_timer<=0:
		goal=target
		nav_timer=.15
		waypoint=target
		var path=nav.get_point_path(nearest_cell(hero.position),nearest_cell(goal))
		if path.size()>3:
			for i in range(1,mini(14,path.size())):
				var p=Vector3(path[i].x,0,path[i].y)
				var blocked=false
				for j in range(1,15):
					if solid(hero.position.lerp(p,j/14.0),radius()):blocked=true
				if blocked:break
				waypoint=p
	var d=waypoint-hero.position
	ui.arrow.rotation=atan2(d.x,-d.z)-yaw
	ui.arrow.visible=true
	marker.position=target+Vector3.UP*((2.24 if stage=="Home" else 3.25)+.14*sin(clock*4))

func follow():
	var f=Vector3(sin(yaw),0,-cos(yaw))
	var dist=5.7*zoom
	var d=.4
	while d<dist:
		if solid(hero.position-f*d*cos(pitch),.34,1.48+d*sin(pitch)):
			dist=d-.16
			break
		d+=.14
	if stage=="Home":
		cam.set_cull_mask_value(20,dist>1.18)
	else:
		hero.visible=dist>1.18
	if dist<=1.18:
		look(hero.position+Vector3.UP*2.45,hero.position+f*3+Vector3.UP*(2.45-1.6*pitch))
	else:
		var extra=maxf(0,minf(3.8,5.7*zoom)-dist)
		var cp=hero.position-f*dist*cos(pitch)
		cp.y=clampf(1.48+dist*sin(pitch)+extra*.34,.48,4.12 if stage=="Home" else 5.4)
		look(cp,hero.position+f*((1.54 if stage=="Home" else .82)+extra*.72)+Vector3.UP*(1.55+maxf(0,1-zoom)*.69+maxf(0,-pitch)*4.0))

func customer(x,z):
	var loc=Vector3(x,0,z)
	if stage=="Shop" and mode!="race" and solid(loc,.55):
		var cell=nearest_cell(loc)
		loc=Vector3(cell.x*.5,0,cell.y*.5)
	var n=spawn("Person"+str(actors.size()%4),loc)
	actors.append({"index":actors.size(),"path":[],"timer":0.0,"cursor":1,"n":n,"rig":Rig.new(n),"stun":0.0,"velocity":Vector3.ZERO,"hits":0,"gone":false,"phase":randf()*TAU})

func move_safe(n,delta,pad):
	var steps=maxi(1,ceili(delta.length()/.16))
	var step=delta/steps
	for i in steps:
		if not solid(n.position+Vector3.RIGHT*step.x,pad):n.position.x+=step.x
		if not solid(n.position+Vector3.BACK*step.z,pad):n.position.z+=step.z

func separate(n,cart,rev=false):
	var p=cart.to_local(n.position)
	if rev:p.z=-p.z
	var rear=1.48 if stage=="Shop" else .85
	if absf(p.x)>=.98 or p.z< -1.7 or p.z>rear:return false
	var side=.98-absf(p.x)
	if side<minf(p.z+1.7,rear-p.z):p.x=.985 if p.x>=0 else -.985
	else:p.z=rear+.005 if p.z>(rear-1.7)*.5 else -1.705
	if mode in ["race","checkout","defense"]:
		for test in [p,Vector3(-.99,0,p.z),Vector3(.99,0,p.z),Vector3(0,0,rear+.02),Vector3(0,0,-1.72)]:
			var pos=cart.to_global(Vector3(test.x,0,-test.z if rev else test.z))
			pos.y=0
			var free=true
			for i in range(1,9):
				if solid(n.position.lerp(pos,i/8.0),.52):
					free=false
					break
			if free:
				n.position=pos
				return true
		return true
	if rev:p.z=-p.z
	n.position=cart.to_global(p)
	n.position.y=0
	return true

func shopper_motion(e,dt):
	var n=e.n
	var aim=hero.position
	var yielding=mode=="checkout" and hero.position.distance_to(Vector3(0,0,-19.8))<7
	if yielding:
		aim=Vector3(2.15 if e.index%2 else -2.15,0,-16.6+1.35*floori(e.index/2.0))
	elif mode=="defense":
		aim+=Vector3((e.index%3-1)*1.25,0,.8)
	e.timer-=dt
	if e.timer<=0:
		e.timer=.22+e.index%3*.037
		e.path=nav.get_point_path(nearest_cell(n.position),nearest_cell(aim))
		e.cursor=1
	while e.cursor<e.path.size() and Vector2(n.position.x,n.position.z).distance_to(e.path[e.cursor])<.39:
		e.cursor+=1
	var dest=aim
	if e.cursor<e.path.size():
		var v=e.path[e.cursor]
		dest=Vector3(v.x,0,v.y)
	var desired=(dest-n.position).limit_length(1.0)*3.65
	for other in actors:
		if other==e or not other.n.visible or other.gone:continue
		var offset=n.position-other.n.position
		var dist=offset.length()
		if dist<1.38:
			var normal=offset.normalized() if dist>.001 else Vector3.RIGHT*(1 if e.index>other.index else -1)
			desired+=normal*(1.38-dist)*5
			if dist<1.02:move_safe(n,normal*(1.02-dist)*.5,.52)
	e.velocity=e.velocity.lerp(desired.limit_length(3.55),1-exp(-dt*9))
	move_safe(n,e.velocity*dt,.52)
	if e.velocity.length()>.15:n.rotation.y=lerp_angle(n.rotation.y,atan2(e.velocity.x,e.velocity.z),1-exp(-dt*10))
	e.rig.step(clock*10+e.phase,clampf(e.velocity.length()*.28,.045,1))
	return yielding

func encounters(dt):
	var impulse=sin(PI*maxf(0,attack)/.53)
	for e in actors:
		if not e.n.visible:continue
		var n=e.n
		var diff=hero.position-n.position
		var d=diff.length()
		if e.stun>0:
			e.stun-=dt
			move_safe(n,e.velocity*dt,.52)
			e.velocity*=exp(-5*dt)
			n.rotation.x=-.35*minf(1,e.stun*3)
			if e.gone:
				n.rotation.z=.08*sin(clock*9)
				if e.stun<=0:n.visible=false
			separate(n,hero)
			continue
		n.rotation.x=0
		if d>12:continue
		var dir=diff.normalized()
		var yielding=false
		if stage=="Shop":
			yielding=shopper_motion(e,dt)
		else:
			n.rotation.y=atan2(diff.x,diff.z)
			if d>.9:move_safe(n,dir*dt*2.33,.48)
			e.rig.step(clock*10+e.phase,.82 if d>1 else .08)
		var contact=separate(n,hero)
		if yielding:continue
		var fore=dir.dot(hero.basis.z)
		if d<1.68+impulse*1.52+maxf(0,fore)*.44 and impulse>.14:
			e.hits+=1
			hits+=1
			e.gone=mode=="parking" or e.hits>=2
			e.stun=.62 if e.gone else 1.16
			e.velocity=-dir*(9+6*impulse)
			beep(.66)
		elif (contact or d<1.25) and hurt<=0 and attack<=0:
			hp-=1
			hurt=1.7
			if mode!="parking":move_safe(hero,dir*.68,radius())
			beep(.28)
			if hp<=0:
				lose()
				return

# World position of a bag whose handles sit in the character's right-hand slot.
func hanging(who,size):
	var hand=who.skeleton.global_transform*who.skeleton.get_bone_global_pose(who.arm_bones[0][3])
	var out=hand.origin-who.skeleton.global_position
	out.y=0
	return hand.origin+out.normalized()*.07+Vector3.DOWN*(.84*size+.04)*(PEOPLE if size<1.0 else 1.0)

func walk_tick(dt,input):
	yaw+=(int(Input.is_key_pressed(KEY_E))-int(Input.is_key_pressed(KEY_Q)))*dt*2.35
	var power=minf(1,input.length())
	var speed=power*(8.7 if Input.is_key_pressed(KEY_SHIFT) or ui.stick.length()>.94 else 5.25)
	if power>.07:
		var direction=yaw+atan2(input.x,input.y)
		facing=lerp_angle(facing,direction,minf(1,dt*15))
		move_safe(hero,Vector3(sin(direction),0,-cos(direction))*speed*dt,radius())
	walk+=speed*dt*2.6
	hero.rotation.y=-facing
	var impulse=sin(PI*maxf(0,attack)/.53)
	rig.step(walk,minf(1,speed*.18),.14*impulse,mode=="home")
	if mode!="home":rig.grip(hero,Vector3(.39,1.11,.215))
	elif hero.has_node("Carried"):
		var bag=hero.get_node("Carried")
		bag.global_position=hanging(rig,BAG_SCALE)
		bag.global_rotation.y=hero.global_rotation.y+PI/2
	var task=""
	var target=Vector3.ZERO
	var bar=1-maxf(0,cooldown)/1.05
	var hint="WASD ruch    Shift bieg    Mysz kamera    Spacja pchnięcie"
	if mode=="home":
		var point=stages[0].objectives[mini(item,2)]
		target=Vector3(point[1],0,point[2])
		task=point[0]
		if item==2:
			target=Vector3(12.4,0,4.2)
			task="Znajdź klucze w kuchni"
		keyring.position.y=1.0+.12*sin(clock*2.6)
		keyring.rotation.y=clock*1.5
		var extra=find_ornaments()
		bar=float(item)/3
		hint="WASD ruch   •   Shift bieg   •   F szukaj bombek   •   Mysz obrót"
		wife.rotation.y=atan2(hero.position.x-wife.position.x,hero.position.z-wife.position.z)
		for p in pickups:p.position.y=.23+.14*sin(clock*4)
		if clue and extra!=null:
			task="Znajdź bombkę"
			target=Vector3(extra.position.x,0,extra.position.z)
			hint="F wróć do zadania   •   Zbierz 5 bombek, aby dostać dodatkowe serce"
		elif hero.position.distance_to(target)<(1.65 if item==3 else 1.32):
			if item==3:
				drive()
				return
			if item==2:keyring.visible=false
			else:pickups[item].visible=false
			if item==0:
				var bag=spawn("Bag",Vector3.ZERO,hero)
				bag.name="Carried"
				bag.scale=Vector3.ONE*BAG_SCALE
				for part in bag.find_children("*","VisualInstance3D",true,false):part.layers=PLAYER_LAYER
			tell(["Siatka jest!","Teraz klucze. Gdzieś w kuchni…","Klucze są! Możesz wyjść lub szukać bombek."][item])
			beep(1.5)
			item+=1
	elif mode=="parking":
		var opening=gate<1
		gate=clampf((age-5.8)/1.24,0,1)
		if opening and gate==1:create_guide()
		level.get_node("LeftDoor").position.x=4.3-3.26*gate
		level.get_node("RightDoor").position.x=7.7+3.26*gate
		for i in traffic.size():
			var n=traffic[i]
			var before=n.position
			if i<3:
				var t=clock*.82+i*2.7
				n.position.x=4.2+5.25*sin(t)
				n.rotation.y=PI/2 if cos(t)>0 else -PI/2
				if absf(n.position.x-hero.position.x)<2.9 and absf(n.position.z-hero.position.z)<1.76 and hurt<=0:
					hurt=1.35
					move_safe(hero,Vector3.BACK*1.4,radius())
					beep(.4)
			else:n.position.z=(1 if i==3 else -1)*(fmod(clock*7+i*19,62)-31)
			var moved=n.position-before
			# Skip the jump when a car wraps around to the other end.
			if moved.length()<5:spin_wheels(n,moved.dot(n.basis.z))
		target=Vector3(6,0,-27)
		task="Do wejścia" if gate<1 else "Wbiegnij do sklepu LIPA"
		if gate==1 and hero.position.distance_to(target)<2:
			race()
			return
	elif mode=="checkout":
		target=Vector3(23,0,4.17) if item==0 else Vector3(0,0,-19.8)
		task="Weź dwa słoiki śledzi" if item==0 else "Podejdź do kasy"
		if item==0 and hero.position.distance_to(target)<1.65:
			for n in pickups:n.reparent(hero,false)
			for i in 2:pickups[i].position=Vector3(i*.4-.2,.91,-.46)
			item=1
			beep(1.7)
		elif item==1 and hero.position.distance_to(target)<3.3:
			scan()
			return
	elif mode=="defense":
		defense+=dt
		spawn_timer-=dt
		if spawn_timer<=0:
			customer(1.82 if actors.size()%2 else -1.82,-13.6+actors.size()%3)
			spawn_timer=defense_interval()
		target=Vector3(0,0,-19.8)
		task="Broń zakupów   •   %d s"%ceili(defense_goal()-defense)
		bar=defense/defense_goal()
		if defense>=defense_goal():
			drive(true)
			return
	if mode!="home":encounters(dt)
	if mode=="loss":return
	guide(target)
	zoom=lerpf(zoom,zoom_target,1-exp(-dt*ZOOM_SMOOTHING))
	follow()
	var stats="Bombki %d/5   •   Cel za %d m"%[found,ceili(hero.position.distance_to(target))] if mode=="home" else "♥".repeat(hp)+"♡".repeat(maxi(0,max_hp()-hp))+"    "+str(ceili(hero.position.distance_to(target)))+" m"
	hud(task,hint,stats,bar,line if notice>0 else "")

func sample_course(s):
	var v=clampf((s+5.0)*10.0,0.0,aisle.size()-1.001)
	return aisle[int(v)].lerp(aisle[int(v)+1],v-int(v))

func track(s,lane=0.0):
	var q=sample_course(s)
	var offset=clampf(lane,-q.w,q.w)
	return [Vector3(q.x+offset*cos(q.z),0,q.y+offset*sin(q.z)),q.z]

func setup_pads():
	pads.clear()
	var guide_marks=Node3D.new()
	guide_marks.name="CourseMarks"
	level.add_child(guide_marks)
	for meter in range(3,int(finish)-1,2):
		var q=sample_course(meter)
		var turning=absf(sample_course(meter+4).z-q.z)>.22
		var stripe=Bonuses.box(guide_marks,Vector3(.095,.012,.82),Vector3(q.x,.018,q.y),Color("ffb735") if turning else Color("fff3c8"))
		stripe.rotation.y=-q.z
	combo=0
	boost=0.0
	for entry in [[9,-.85],[23,.94],[35,-.65],[60,.55],[77,-.7],[101,.92],[121,-.86],[142,.8],[166,-.38],[181,.38],[202,-.9]]:
		var loc=track(entry[0],entry[1])
		pads.append({"s":entry[0],"lane":entry[1],"node":Bonuses.pad(level,loc),"done":false})

func cross_pads():
	for pad in pads:
		if pad.done or race_s<pad.s:continue
		pad.done=true
		pad.node.visible=false
		if absf(race_lane-pad.lane)<.68:
			combo+=1
			boost=1.05+.12*mini(combo,4)
			energy=minf(1,energy+.27)
			beep(1.2+.12*mini(combo,5))
			tell("TURBO   × %d"%combo,.85)
		else:combo=0

# Keep carts in their previous order when the cross section is too narrow to pass.
func space_carts():
	var driver={"s":race_s,"lane":race_lane,"prior":last_s}
	var field=[driver,opponents[0],opponents[1]]
	field.sort_custom(func(a,b):return a.prior>b.prior)
	for i in field.size():
		var back=field[i]
		for j in i:
			var front=field[j]
			if front.s>=finish or front.s-back.s>3.9:continue
			var bend=absf(sample_course(front.s).z-sample_course(back.s).z)
			var gap=2.65*1.15+minf(1.18,bend*1.25)
			if front.s-back.s>=gap:continue
			var sign_side=1.0 if back.lane>=front.lane else -1.0
			var side=front.lane+sign_side*(1.24+minf(.55,bend))
			var limit=sample_course(back.s).w
			if absf(back.lane-front.lane)>=1.24+minf(.55,bend):continue
			if absf(side)<=limit and absf(side-back.lane)<.25:
				back.lane=side
			else:
				back.s=maxf(-3.9,front.s-gap)
				if back.has("n"):back.vel=minf(back.vel,-.7)
				else:race_speed=minf(race_speed,7.4)
		var width=sample_course(back.s).w
		back.lane=clampf(back.lane,-width,width)
	race_lane=driver.lane
	race_s=driver.s

func race():
	checkpoint=[hits,storno]
	await load_level("Shop")
	mode="race"
	save_progress("race")
	setup_pads()
	notice=0.0
	carp=false
	pulls=0
	race_s=0
	race_speed=0
	race_lane=0
	race_side=0
	steering=0
	lean=0
	energy=1
	hero=spawn("Trolley",Vector3(0,0,21))
	rig=Rig.new(hero)
	for i in 2:
		var rival=spawn("Rival"+str(i))
		opponents.append({"n":rival,"rig":Rig.new(rival),"lane":1.27 if i else -1.27,"s":1.0,"vel":0.0,"bump":0.0,"slide":0.0})
	for p in [[16,-.92],[29,.85],[65,-.67],[83,.76],[96,-.7],[115,.9],[129,-.7],[147,.91],[173,-.45],[198,.86]]:
		var loc=track(p[0],p[1])[0]
		customer(loc.x,loc.z)
		actors.back().s=p[0]
		actors.back().lane=p[1]
	thief=spawn("Person0",Vector3(23,0,-20.6))
	enemy_rig=Rig.new(thief)
	race_tick(0,Vector2.ZERO)

func race_tick(dt,input):
	last_s=race_s
	boost=maxf(0,boost-dt)
	var moving=age>2.6
	race_time=maxf(0,age-2.6)
	var turbo=clampf(boost*3,0,1)
	var pulse=sin(PI*maxf(0,attack)/.53)
	var draft=false
	for c in opponents:
		if c.s-race_s>2.2 and c.s-race_s<6 and absf(c.lane-race_lane)<.78:draft=true
	var force=pulse*(.35+.65*energy)
	energy=clampf(energy+dt*(-.81 if pulse>.08 else (.69 if draft else .29)),0,1)
	var curve=(track(race_s+2)[1]-track(race_s-1)[1])/3
	var brake=maxf(-input.y,0)
	var throttle=maxf(input.y,0)
	steering=lerpf(steering,input.x,1-exp(-dt*(6.5+brake*4)))
	var drift=curve*race_speed*race_speed*.24
	var lateral=steering*(13+race_speed*1.35+force*8)-drift
	race_side+=(lateral-race_side*(4.4+brake*3))*dt
	race_lane+=race_side*dt
	var limit=sample_course(race_s).w
	if absf(race_lane)>limit:
		race_lane=signf(race_lane)*limit
		race_speed=maxf(0,race_speed-absf(race_side)*.13)
		race_side*=-.23
	lean=lerpf(lean,clampf(race_side*.028-drift*.009,-.15,.15),1-exp(-dt*7))
	if moving:
		var accel=4.2+throttle*5.7+force*17+turbo*19+(2.1 if draft else 0)-brake*18
		var resistance=.132*race_speed*race_speed+.22*absf(race_side)+.12*absf(drift)
		race_speed=clampf(race_speed+(accel-resistance)*dt,0,13)
	race_s=minf(finish,race_s+race_speed*dt/(1+.53*absf(curve)))
	rank=1
	for i in 2:
		var c=opponents[i]
		c.prior=c.s
		var width=sample_course(c.s).w
		var target=(1.0 if i else -1.0)*width*(.87+.09*sin(age*1.57+i))
		if absf(c.s-race_s)<3.8:target=width*(1 if i else -1)
		c.slide+=((target-c.lane)*17-c.slide*5)*dt
		c.lane=clampf(c.lane+c.slide*dt,-width,width)
		c.vel*=exp(-dt*2.4)
		var turn=absf(track(c.s+2)[1]-track(c.s-1)[1])/3
		if moving:c.s=minf(finish+2.6,c.s+dt*maxf(1,(8.6 if i else 7.7)*rival_pace()+c.vel+.55*sin(c.s*.37+i))/(1+.53*turn))
	space_carts()
	cross_pads()
	for c in opponents:
		if c.s>race_s:rank+=1
		var p=track(c.s,c.lane)
		c.n.visible=c.s<finish
		c.n.position=p[0]
		c.n.rotation=Vector3(0,PI-p[1],.24*maxf(0,c.bump-age))
		c.rig.step(c.s*2.6,.9 if moving else 0,0,false)
		c.rig.grip(c.n,Vector3(.38,1.129,-.283),1)
	var p=track(race_s,race_lane)
	hero.position=p[0]
	hero.rotation=Vector3(.04*brake-.025*force,-p[1]-clampf(race_side*.026,-.075,.075),-lean*.48+curve*.12)
	rig.step(race_s*2.7,.96 if moving else 0,.14*force,false)
	rig.grip(hero,Vector3(.39,1.11,.215))
	for e in actors:
		if not e.n.visible:continue
		if e.gone:
			e.stun-=dt
			move_safe(e.n,e.velocity*dt,.52)
			e.n.rotation.z=.11*sin(e.stun*4)
			separate(e.n,hero)
			if e.stun<=0:e.n.visible=false
			continue
		if not moving:continue
		var offset=sin(clock*1.7+e.index*2.4)
		var lane=clampf(e.lane+.64*offset,-1.19,1.19)
		var step=track(e.s+.35*cos(clock+e.index),lane)
		move_safe(e.n,step[0]-e.n.position,.52)
		e.n.rotation.y=-step[1]+1.57*cos(clock*1.7+e.index*2.4)
		e.rig.step(clock*5+e.phase,.4)
		var contact=separate(e.n,hero)
		var other=false
		for c in opponents:
			if c.n.visible and separate(e.n,c.n,true):other=true
		if contact or other:
			e.gone=true
			e.stun=.8
			e.velocity=hero.basis.x*(2.5 if hero.to_local(e.n.position).x>0 else -2.5)
			if contact:
				hits+=1
				race_speed*=.74+.25*force
				beep(.38)
	var corner=sample_course(race_s+7).z-sample_course(race_s).z
	var cp=track(race_s-4.15,race_lane*.48)[0]+Vector3.UP*(3.28+minf(1.2,absf(corner))+.16*turbo)
	cam.fov=lerpf(cam.fov,61.0+turbo*7.0,1-exp(-5*dt))
	look(cp if age<.1 else cam.position.lerp(cp,1-exp(-14*dt)),track(race_s+2.9,race_lane*.4)[0]+Vector3.UP*1.1)
	var msg=str(maxi(1,ceili(2.6-age))) if not moving else ("START!" if age<3.2 else "")
	if notice>0:msg=line
	elif absf(corner)>.6 and moving:msg="←   W lewo" if corner<0 else "W prawo   →"
	elif draft and moving:msg="W tunelu   •   regeneracja"
	hud("Wyścig   •   %d/3   •   %d m do mety"%[rank,ceili(finish-race_s)],"A/D skręt    W gaz    S hamulec    Spacja pchnięcie","Seria ×%d   •   %s"%[combo,"Rekord %.2f s"%best_time if best_time>0 else "Turkusowe strzałki dają turbo"],race_s/finish,msg)
	ui.race_display(race_speed,race_time,energy)
	if race_s>=finish:tug()

func tug():
	ui.race_box.visible=false
	cam.fov=61.0
	race_side=0.0
	record=best_time==0 or race_time<best_time
	if DisplayServer.get_name()!="headless" and record:
		best_time=race_time
		best_times.append(race_time)
		best_times.sort()
		if best_times.size()>5:best_times.resize(5)
		var score=ConfigFile.new()
		score.set_value("race","best",best_time)
		score.set_value("race","times",best_times)
		score.save("user://slalom.cfg")
	level.get_node("CourseMarks").queue_free()
	for pad in pads:pad.node.queue_free()
	pads.clear()
	for c in opponents:c.n.queue_free()
	for e in actors:e.n.queue_free()
	opponents.clear()
	actors.clear()
	hero.position=Vector3(23,0,-19)
	hero.rotation=Vector3.ZERO
	mode="tug"
	age=0
	tug_delay=0
	attack=0
	pulls=3-rank
	tray=spawn("Tray",Vector3(23,1.36*PEOPLE,-19.98))
	tray.scale=Vector3.ONE*.59
	for child in tray.get_children():child.position.y-=1

func tug_tick(dt):
	var limit=tug_limit()
	tug_delay=maxf(0,tug_delay-dt)
	if pulls==6 and age<limit:age=limit
	var release=clampf((age-limit)/1.1,0,1)
	var step=smoothstep(0,.54,age)
	var effort=pulls/6.0
	var shake=.044*sin(12*age)+tug_delay*.35
	thief.position=Vector3(23-1.27*step,.045*absf(sin(clock*13)),-20.60+shake+effort*.074-release*1.52)
	thief.rotation=Vector3(.055+effort*.022-shake,release*PI,.046*sin(age*11))
	var actor=hero.get_node("Actor")
	var side=smoothstep(0,.31,age)*(1-smoothstep(limit+.78,limit+1.1,age))
	var stride=smoothstep(.3,.62,age)*(1-smoothstep(limit+.43,limit+.77,age))
	actor.position=Vector3(-1.27*side/PEOPLE,.043*absf(sin(age*16))*(side-stride),(.68-1.03*stride)/PEOPLE)
	actor.rotation.y=PI+.34*(side-stride)
	rig.step(age*16,side-stride,.062*stride+.21*tug_delay)
	enemy_rig.step(age*9,.12,.08)
	if age>=limit and pulls==6 and not carp:
		carp=true
		beep(2.2)
	var arc=clampf(release*1.32,0,1) if carp else 0.0
	var slide=smoothstep(0,1,arc)
	if tray.get_parent()==level:
		tray.position=Vector3(23-1.27*step*(1-slide),1.36*PEOPLE+.037*sin(age*7)+.33*sin(PI*arc)-.28*slide,-19.985+.105*effort+shake+(.25*slide if carp else -release*1.52))
		tray.rotation=Vector3(-.19+.07*sin(age*9),.09*sin(age*5),.084*sin(age*16)*(1-release))
		if arc>=1:
			tray.reparent(hero,false)
			tray.position=Vector3(0,1.08,-.63)
		elif not carp and release>.06:tray.reparent(thief,true)
	var tension=smoothstep(.42,.66,age)*(1-smoothstep(limit,limit+.37,age))
	rig.grip(tray,Vector3(.77,.06,.12),-1,tension)
	enemy_rig.grip(tray,Vector3(.77,.06,-.12),1,tension if carp else 1.0)
	look(Vector3(18.7+.34*sin(age*.57),2.5,-19.28),Vector3(22.07,1.65,-19.83))
	hud("Ostatni karp   •   %.1f s"%maxf(0,limit-age),"Spacja / A • szarpnij   |   Miejsce %d/3"%rank,"Chwyt   %d / 6"%pulls,pulls/6.0,"Wyrywaj!" if age<limit else ("Karp jest twój!" if carp else "Sprzed nosa!"))
	if age>=limit+1.1:
		# The thief leaves with the tray, or with empty hands. Hide him before the checkout starts.
		thief.visible=false
		mode="checkout"
		hero.position=Vector3(23,0,-18.5)
		hero.visible=true
		age=0
		facing=0
		yaw=0
		pitch=.28
		set_zoom(1.0)
		actor.position=Vector3(0,0,.83)
		actor.rotation.y=PI
		item=1 if carp else 0
		if not carp:
			for s in [-1,1]:
				var jar=spawn("Jar",Vector3(23+s*.35,.43,4.17))
				jar.scale=Vector3.ONE*.78
				pickups.append(jar)
			tell("Sprzed nosa! Bierz śledzie i do kasy!")
		else:tell("Karp zdobyty! Do kasy!")
		create_guide()
		for pos in stages[3].crowd:customer(pos[0],pos[1])

func scan():
	mode="scan"
	selected=0
	ui.info.visible=false
	ui.release_touches()
	ui.terminal.begin()
	say("Witaj w sklepie Lipa. Rozpocznij zakupy.")

func choose(num):
	if mode!="scan" or ui.terminal.state!="product" or selected:return
	if num!=(1 if carp else 3):
		storno+=1
		beep(.28)
		say("Nieoczekiwany artykuł. Spróbuj ponownie.")
		ui.terminal.show_step("product","Niezgodny produkt. Wybierz ponownie.")
	else:
		selected=num
		beep(1.9)
		say("Odłóż produkt na wagę.")
		ui.terminal.show_step("scale")

func weigh():
	if mode!="scan" or ui.terminal.state!="scale" or not selected:return
	beep(1.7)
	ui.terminal.show_step("basket")

func finish_purchase():
	if mode!="scan" or not selected or ui.terminal.visible:return
	mode="defense"
	ui.play()
	defense=0
	spawn_timer=0
	hurt=1
	say("Dziękuję. Zabierz zakupy!")

func celebration():
	var fx=CPUParticles3D.new()
	level.add_child(fx)
	fx.position=Vector3(0,3.8,-1.7)
	fx.amount=170
	fx.lifetime=2.7
	fx.direction=Vector3.UP
	fx.spread=75
	fx.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	fx.emission_box_extents=Vector3(2.6,.15,1.8)
	fx.gravity=Vector3(.06,-2.9,0)
	fx.initial_velocity_min=.1
	fx.initial_velocity_max=1.1
	fx.angular_velocity_min=-155
	fx.angular_velocity_max=195
	var q=QuadMesh.new()
	q.size=Vector2(.045,.087)
	var material=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo=true
	q.material=material
	fx.mesh=q
	var grad=Gradient.new()
	grad.colors=PackedColorArray([Color("fff3a7"),Color("e32a42")])
	grad.add_point(.45,Color("ffcc2c"))
	fx.color_ramp=grad
	return fx

func finale():
	await load_level("Home","Final")
	mode="final"
	confetti=null
	hero=spawn("Player",Vector3(-1.43,0,-1.39))
	rig=Rig.new(hero)
	wife=spawn("Wife",Vector3(1.14,0,-1.62))
	wife_rig=Rig.new(wife)
	prize=spawn("Bag",Vector3(-.51,1.13,-.65))
	prize.scale=Vector3.ONE*PEOPLE
	if carp:
		var fish=spawn("Tray",Vector3(0,.5,0),prize)
		fish.scale=Vector3.ONE*.45
		for child in fish.get_children():child.position.y-=1
	else:
		for s in [-1,1]:spawn("Jar",Vector3(s*.219,.68,0),prize).scale=Vector3.ONE*.85
	previous_line=-1
	final_tick()

func final_tick():
	var wave=smoothstep(13.6,14.6,age)
	if age>8 and not is_instance_valid(confetti):confetti=celebration()
	rig.step(0,0)
	wife_rig.step(0,0)
	rig.wave(0,wave,age)
	wife_rig.wave(1,wave,age*.9)
	rig.look(0,.23*sin(age*2))
	wife_rig.look(.096*sin(age*4),0)
	hero.rotation.y=.72+.19*sin(age*1.7)
	wife.rotation.y=-.84+.16*sin(age*1.5)
	# The bag stays in Janusz's hand, then he puts it down.
	prize.position=hanging(rig,PEOPLE).lerp(Vector3(-.51,.12,-.65),smoothstep(1.0,2.6,age))
	var idx=0
	for t in [2.12,5,8,11.1,14.4]:
		if age>=t:idx+=1
	var msg=["W końcu wracam do mieszkania…","Gdzie jest karp? Coś ty robił tam?!","Mam karpia! Ostatni w całym sklepie!" if carp else "Karpia nie ma, ale śledzie mam!","Hej, hej, karpia daj! Za rok znowu będzie szał!","Pokój, miłość i rodzina, a w gazetce znów przecena!","Wesołych Świąt! Dużo zdrowia i spokoju!"][idx]
	if idx!=previous_line:
		previous_line=idx
		say(msg)
	if idx==5:
		hero.rotation.y=2.98
		wife.rotation.y=-.18
		look(Vector3(0,2.25,3.1+(age-14.4)*.51),Vector3(0,1.8,-1.52))
	elif idx==1:look(Vector3(-.46,2.4,1.1),wife.position+Vector3.UP*2.0)
	elif idx==2:look(Vector3(.65,1.1,1.9-(age-5)*.24),Vector3(-.67,.88,-.73))
	else:look(Vector3(1.08+sin(age*.27)*1.46,2.38+sin(age*.31)*.27,5.1+cos(age*.46)*.81),Vector3(-.11,1.27,-1.29))
	hud("Wesołych Świąt!","Spacja • pomiń finał","W domu",age/17.65,msg)
	if age>=17.65:receipt()

func receipt():
	stop_speech()
	clear_progress()
	mode="end"
	var fish="KARP   ×   1" if carp else "ŚLEDZIE   ×   2"
	var top=[]
	for t in best_times.slice(0,mini(3,best_times.size())):top.append("%.2f s"%t)
	var extra="" if top.size()<2 else "\nNajlepsze czasy   •   "+"   ".join(top)
	ui.dialog("Wesołych Świąt!",fish+"\nBombki   %d / 5     •     Wyścig   %.2f s%s\nSTORNO   ×   %d\nOdepchniętych klientów   •   %d"%[found,race_time,"   •   NOWY REKORD!" if record else "",storno,hits]+extra+"\nZa rok godzinę wcześniej!",[["Zagraj jeszcze raz",start],["Menu główne",menu]])

func _physics_process(dt):
	var cursor=Input.MOUSE_MODE_VISIBLE
	if get_window().has_focus() and mode!="scan" and not ui.panel.visible and not loading:
		cursor=Input.MOUSE_MODE_CAPTURED if mode in FREE_LOOK else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode!=cursor:Input.mouse_mode=cursor
	if fade.color.a>0:fade.color.a=maxf(0,fade.color.a-dt*1.55)
	if loading:return
	if mode in ["menu","paused","scan","loss","end","loading"]:return
	age+=dt
	clock+=dt
	attack-=dt
	cooldown-=dt
	notice-=dt
	nav_timer-=dt
	hurt-=dt
	var rx=Input.get_joy_axis(0,JOY_AXIS_RIGHT_X)
	var ry=Input.get_joy_axis(0,JOY_AXIS_RIGHT_Y)
	if mode in FREE_LOOK and Vector2(rx,ry).length()>.18:turn_camera(Vector2(rx*dt*620,ry*dt*460))
	var input=axis()
	match mode:
		"intro":intro()
		"home","parking","checkout","defense":walk_tick(dt,input)
		"drive","return":
			var result=road.tick(dt,input,push)
			push=false
			if result<0:lose()
			elif result>0:
				if mode=="drive":parking()
				else:finale()
		"race":race_tick(dt,input)
		"tug":tug_tick(dt)
		"final":final_tick()
	if is_instance_valid(snow):snow.position=cam.position-cam.global_basis.z*10+Vector3.UP*6
