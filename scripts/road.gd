extends RefCounted

const DATA=preload("res://scenes/Routes.res")
# Wymiary dzika w metrach: wysokość środka tułowia i połowa szerokości.
const BOAR_CENTER=.55
const BOAR_HALF_WIDTH=.35
var samples=DATA.get_meta("road")
var circles=DATA.get_meta("circles")
var bends=DATA.get_meta("chicanes")
var returning=false
var distance=0.0
var lane=0.0
var speed=0.0
var yaw=0.0
var cam_yaw=0.0
var steer=0.0
var slip=0.0
var pitch=0.0
var pitch_v=0.0
var roll=0.0
var roll_v=0.0
var knock=Vector3.ZERO
var twist=0.0
var safe=0.0
var pos=Vector3.ZERO
var stuck=""
var passed=0
var started=false
var elapsed=0.0
var notice=0.0
var message=""
var immune=0.0
var arrival=-1.0
var join_angle=0.0
var join_lane=0.0
var player
var body
var host
var cars=[]
var pigs=[]
var chunks=[]
var sound
var lights=[]
var gear=0

func _init(game,back):
	host=game
	returning=back
	body=game.spawn("Car0")
	body.rotation.y=PI
	player=Node3D.new()
	game.level.add_child(player)
	body.reparent(player,false)
	for s in [-1,1]:
		var lamp=SpotLight3D.new()
		player.add_child(lamp)
		lamp.position=Vector3(s*.749,.88,-2.29)
		lamp.light_color=Color("fff1d2")
		lamp.light_energy=18
		lamp.light_specular=.32
		lamp.spot_range=45
		lamp.spot_angle=25
		lamp.rotation=Vector3(-.14,-s*.045,0)
		var tail=OmniLight3D.new()
		player.add_child(tail)
		tail.position=Vector3(s*.734,.88,2.29)
		tail.light_color=Color("ff250b")
		tail.omni_range=2.3
		tail.light_specular=.22
		lights.append(tail)
	sound=game.motor(player,1.0)
	for i in 8:
		var car=game.spawn("Car"+str(1+i%3))
		var home=[-4,4,-4,4,0,-4,4,0][i]
		var engine=game.motor(car,.85+.064*(i%3))
		cars.append({"node":car,"s":28.0+i*46,"lane":float(home),"home":home,"drift":0.0,"kick":0.0,"passed":false,"engine":engine})
	for i in 4:
		var boar=game.spawn("Boar")
		boar.visible=false
		pigs.append({"node":boar,"s":[99,305,416,599][i]+randf()*9,"side":1 if i%2==0 else -1,"t":0.0,"hit":false,"warn":false,"done":false,"vel":Vector3.ZERO,"roll":0.0,"spin":0.0,"floor":0.0,"pos":Vector3.ZERO,"yaw":0.0,"settle":0.0,"getup":0.0,"away":Vector3.ZERO})
	for n in game.level.get_children():
		if str(n.name).begins_with("Forest_"):
			chunks.append([n,float(str(n.name).trim_prefix("Forest_"))])
	reset()
	immune=0
	tick(0,Vector2.ZERO,false)

func sample(s,offset=0.0):
	var idx=clampf(((680.0-s if returning else s)+100.0)*4,0,samples.size()-1.001)
	var j=int(idx)
	var a=samples[j]
	var b=samples[j+1]
	var t=idx-j
	var angle=lerpf(a[3],b[3],t)+(PI if returning else 0.0)
	var dir=-1 if returning else 1
	var p=Vector3(lerpf(a[0],b[0],t),lerpf(a[1],b[1],t),lerpf(a[2],b[2],t))
	p+=Vector3(cos(angle),0,sin(angle))*offset
	p.y-=offset*sin(angle)*tan(a[5]*dir)/maxf(.1,cos(a[3]))
	return [p,angle,a[4]*dir,a[5]*dir]

func elevation(z):
	var d=INF
	for c in circles:d=minf(d,absf(c.center[1]-z))
	var u=smoothstep(36,92,d)
	return u*(2.65*sin(z*.036)+.8*sin(z*.071))

func locate():
	for i in 4:
		var p=sample(distance)
		var delta=pos-p[0]
		lane=delta.x*cos(p[1])+delta.z*sin(p[1])
		distance+=(delta.x*sin(p[1])-delta.z*cos(p[1]))/maxf(.45,1-p[2]*lane)
	pos.y=elevation(pos.z)

func reset():
	distance=maxf(0,safe-4)
	var p=sample(distance)
	pos=p[0]
	yaw=p[1]
	cam_yaw=yaw
	speed=0
	steer=0
	slip=0
	pitch=0
	pitch_v=0
	roll=0
	roll_v=0
	knock=Vector3.ZERO
	twist=0
	stuck=""
	lane=0
	immune=1.6
	notice=0

func exit_lane():
	for c in circles:
		var x=pos.x-c.center[0]
		if x>24.5 and x<104 and absf(pos.z-c.center[1])<4.5:return true
	return false

func near(segment,lead):
	var s=680-distance if returning else distance
	return (s>=segment.start and s<=segment.end+lead) if returning else (s>=segment.start-lead and s<=segment.end)

func move(dt,input):
	var snow=absf(lane)>5.5 and not exit_lane()
	var gas=input.y
	var braking=gas*speed<0
	var drag=(4.8+.1*speed*speed) if snow else (1.1+.006*speed*speed)
	var accel=15.0 if braking else (9.0 if gas>0 else 5.8)
	var grip=.49 if snow else 1.0
	var old=speed
	var v=speed+gas*accel*dt*(grip if braking else 1-minf(.35,absf(speed)*.009))
	speed=0 if braking and old*v<=0 else clampf(move_toward(v,0,drag*dt),-6,33)
	steer=lerpf(steer,input.x,1-exp(-dt*(9 if input.x else 15)))
	var turn=steer*signf(speed)*minf(.145*absf(speed),minf(1.42,(9.0 if snow else 19.0)/maxf(1,absf(speed))))
	slip=lerpf(slip,-turn*minf(.22,absf(speed)*.004)*(1.6 if braking else 1.0)/grip,1-exp(-dt*grip*12))
	# Suspension: damped springs for dive/squat and for leaning out of bends.
	if dt>0:
		var h=minf(dt,.033)
		pitch_v+=((clampf((speed-old)/dt*.0026,-.05,.05)-pitch)*90-pitch_v*11)*h
		pitch+=pitch_v*h
		roll_v+=((clampf(turn*speed*.0032,-.065,.065)-roll)*75-roll_v*9)*h
		roll+=roll_v*h
	var mid=yaw+turn*dt*.5+slip
	yaw+=(turn+twist)*dt
	pos+=(Vector3(sin(mid),0,-cos(mid))*speed+knock)*dt
	knock*=exp(-dt*5)
	twist*=exp(-dt*6)
	locate()
	if absf(lane)>7.55 and not exit_lane():stuck="W zaspie!"
	if distance< -6 or distance>684:stuck="Koniec drogi!"
	for c in circles:
		if Vector2(pos.x-c.center[0],pos.z-c.center[1]).length()<13.6:stuck="Wyspa ronda!"
	for b in bends:
		if near(b,0) and absf(lane)>4.65:stuck="Bariera szykany!"
	if stuck:
		speed=0
		host.beep(.4)
	elif absf(lane)<4.4 and distance>=0:safe=distance

func traffic(dt):
	for i in cars.size():
		var c=cars[i]
		var s0=c.s
		# Distance to the car ahead, measured along the direction of travel.
		# On the way home the player drives towards lower road coordinates, so the sign flips.
		var gap=(distance-c.s) if returning else (c.s-distance)
		var outward=signf(c.home) if c.home else (1 if i%2 else -1)
		var target=(outward*4.05 if gap<30 and gap>5 and speed>7 else c.home*.74+.68*sin(elapsed*.57+i*2))
		for g in bends:
			if absf((680-c.s if returning else c.s)-g.start-20)<38:target=outward*3.43
		c.drift=lerpf(c.drift,(target-c.lane)*1.25,1-exp(-dt*3))
		if started and absf(gap)>5:c.lane+=clampf(c.drift,-1.6,1.6)*dt
		c.lane=clampf(c.lane+c.kick*dt,-5.0,5.0)
		c.kick*=exp(-dt*4)
		if started and not stuck and not (gap<0 and gap> -5.4 and absf(c.lane-lane)<2.25):c.s+=dt*(6.2+.22*i)
		c.node.visible=gap> -30 and gap<105 and c.s<699 and arrival<0
		c.engine.volume_db=-10 if c.node.visible else -80
		if c.node.visible:
			host.spin_wheels(c.node,c.s-s0,clampf(-c.drift*.12,-.22,.22))
			var p=sample(c.s,c.lane)
			c.node.position=p[0]+Vector3.UP*.03
			c.node.rotation=Vector3(-p[3],PI-p[1]-atan2(clampf(c.drift,-1.6,1.6),7),0)
			if not stuck and immune<=0 and absf(gap)<8:
				var push=Vector3.ZERO
				for f in [-1.25,0,1.25]:
					for r in [-1.25,0,1.25]:
						var delta=pos+Vector3(sin(yaw),0,-cos(yaw))*f-c.node.position-c.node.basis.z*r
						delta.y=0
						var amount=2.18-delta.length()
						if amount>push.length():push=delta.normalized()*amount
				if push.length()>.001:
					pos+=push
					locate()
					# Momentum exchange: both cars are shoved apart in proportion to the closing speed.
					var normal=push.normalized()
					var heading=Vector3(sin(yaw),0,-cos(yaw))
					var other=sample(c.s,c.lane)[1]
					var closing=(Vector3(sin(other),0,-cos(other))*(6.2+.22*i)-heading*speed).dot(normal)
					if closing>.5:
						var along=heading.dot(normal)
						knock=(knock+normal*minf(closing,12)*.3).limit_length(5)
						twist=clampf(twist+heading.cross(normal).y*-minf(closing,12)*.05,-.7,.7)
						speed*=1-minf(.55,absf(along)*closing*.07)
						c.kick=clampf(c.kick-normal.dot(Vector3(cos(other),0,sin(other)))*closing*.3,-4,4)
						roll_v+=normal.dot(Vector3(cos(yaw),0,sin(yaw)))*.25
						host.beep(.45)
					if notice<=0:
						message=["Jeszcze jeden za mną!","Ale ciasno!","Teraz prosto do sklepu!"][passed%3]
						host.say(message)
						notice=2.5
		if not returning and not c.passed and c.s<distance-4.83 and absf(lane)<5.55 and not stuck:
			c.passed=true
			passed+=1
			host.beep(1.5)

func wildlife(dt,hint):
	for b in pigs:
		var gap=b.s-distance
		if b.done or (not b.t and (gap>48 or speed<=0 or stuck)):continue
		if not b.warn:
			host.beep(1.9)
			b.warn=true
		if gap>3 and not b.hit and b.t<2.35:hint="Dzik z lewej →" if b.side<0 else "← Dzik z prawej"
		if not b.t and gap>maxf(14,speed*1.45):continue
		b.t+=dt
		b.node.visible=true
		if b.hit:
			ragdoll(b,dt)
		else:
			var side=b.side*(11-b.t*7.6)
			var p=sample(b.s,side)
			b.node.position=p[0]+Vector3.UP*(.04+.15*absf(sin(b.t*13)))
			b.node.rotation.y=-p[1]+(PI if b.side>0 else 0.0)
			for j in 4:b.node.get_node("Leg"+str(j)).rotation.z=.55*sin(b.t*17+j*PI/2)
			if absf(side-lane)<2.05 and absf(gap)<2.75:
				b.hit=true
				var away=Vector3(cos(p[1]),0,sin(p[1]))*b.side
				var forward=Vector3(sin(p[1]),0,-cos(p[1]))
				# Dzik przejmuje część pędu auta (prędkość sprzed hamowania).
				b.vel=forward*speed*.55+away*2.3+Vector3.UP*(2.6+absf(speed)*.07)
				b.away=away
				b.pos=b.node.position
				b.yaw=b.node.rotation.y
				# Wysokość gruntu względem elevation(), bo dzik się przemieszcza.
				b.floor=p[0].y-elevation(p[0].z)
				b.spin=b.side*6.5
				speed*=.32
				message="Osz ty leśna świnio!"
				notice=1.5
				host.say(message)
		if b.t>(8.0 if b.hit else 3.1) or gap< -12:
			b.node.visible=false
			b.done=true
	return hint

func ragdoll(b,dt):
	b.vel.y-=9.8*dt
	b.pos+=b.vel*dt
	# b.s podąża za ciałem, żeby dzik nie znikał w locie.
	var heading=sample(b.s)[1]
	b.s+=(b.vel.x*sin(heading)-b.vel.z*cos(heading))*dt
	# Kąt trzymany w zakresie -PI..PI, więc dzik nie odkręca pełnych obrotów.
	b.roll=wrapf(b.roll+b.spin*dt,-PI,PI)
	b.spin*=exp(-dt*.55)
	var ground=elevation(b.pos.z)+b.floor
	if b.pos.y<=ground:
		b.pos.y=ground
		if b.vel.y< -1.0:
			# Odbicie ze stratą energii.
			b.vel.y=-b.vel.y*.38
			b.vel.x*=.7
			b.vel.z*=.7
			b.spin*=.5
			host.beep(.8)
		else:
			b.vel.y=0
			b.vel.x*=exp(-dt*3.5)
			b.vel.z*=exp(-dt*3.5)
			b.spin*=exp(-dt*12)
			b.settle+=dt
			if b.settle<=1.7:
				# Leży na bliższym boku z rozrzuconymi nogami.
				var flat=signf(b.roll if absf(b.roll)>.2 else b.side)*PI/2
				b.roll=lerpf(b.roll,flat,1-exp(-dt*5))
				for j in 4:
					var leg=b.node.get_node("Leg"+str(j))
					leg.rotation.z=lerpf(leg.rotation.z,.9 if j%2==0 else -.9,1-exp(-dt*6))
			else:
				# Wstaje, obraca się w stronę ucieczki i dopiero potem biegnie.
				b.getup+=dt
				b.roll=lerpf(b.roll,0,1-exp(-dt*4))
				b.yaw=lerp_angle(b.yaw,atan2(-b.away.z,b.away.x),1-exp(-dt*5))
				if absf(b.roll)<.35:
					b.vel.x=b.away.x*2.6
					b.vel.z=b.away.z*2.6
					for j in 4:b.node.get_node("Leg"+str(j)).rotation.z=.55*sin(b.t*17+j*PI/2)
	# Model obraca się wokół stóp, więc unosimy go, żeby nie wpadał pod ziemię.
	var c=cos(b.roll)
	var lift=BOAR_CENTER*c*c+BOAR_HALF_WIDTH*(1-c*c)-BOAR_CENTER*c
	b.node.position=b.pos+Vector3.UP*lift
	# Grzbiet leży wzdłuż lokalnej osi X. Ustawiamy kąt, zamiast go dodawać.
	b.node.rotation=Vector3(b.roll,b.yaw,0)

func tick(dt,input,recover):
	elapsed+=dt
	notice-=dt
	immune-=dt
	if arrival>=0:
		arrival+=dt
		var u=minf(1,arrival/5.5)
		var join=pow(maxf(0,1-arrival/1.1),2)
		distance=680+70.2743*(1-pow(1-u,1.37))
		var p=sample(distance,join_lane*join)
		pos=p[0]
		yaw=p[1]+join_angle*join
		speed=17.5*pow(1-u,.37)
		steer=0
		pitch=0
	elif recover:reset()
	elif not stuck:move(dt,input)
	started=started or speed>0
	var hint="A/D skręt   W gaz   S hamulec / wstecz   R powrót"
	for c in circles:
		if near(c,32):hint="Rondo • drugi zjazd • zwolnij do 55 km/h"
	for c in bends:
		if near(c,26):hint="Szykana • zwolnij do 45 km/h"
	if absf(lane)>5.5:hint="Śnieg • wracaj na asfalt"
	if cos(yaw-sample(distance)[1])<0:hint="Zły kierunek • R powrót"
	if exit_lane():hint="Zły zjazd • cofnij lub naciśnij R"
	traffic(dt)
	hint=wildlife(dt,hint)
	if stuck:hint=stuck+"   R • wróć na asfalt"
	for pair in chunks:pair[0].visible=absf(pair[1]-(680-distance if returning else distance))<155
	player.position=pos+Vector3.UP*.03
	player.rotation=Vector3(pitch+atan((elevation(pos.z-cos(yaw))-elevation(pos.z+cos(yaw)))*.5),-yaw,roll)
	host.spin_wheels(body,speed*dt,-steer*.42*(1-.6*minf(1,absf(speed)/30)))
	for l in lights:l.light_energy=3.2 if input.y<0 else .7
	var v=absf(speed)
	var shifts=[8.5,15,22,29]
	if gear<4 and v>shifts[gear]:gear+=1
	if gear>0 and v<shifts[gear-1]-1.7:gear-=1
	var rpm=810+minf(4900,v*[485,273,188,144,114][gear])+maxf(0,input.y)*250
	sound.pitch_scale=lerpf(sound.pitch_scale,rpm/1800,1-exp(-dt*12))
	sound.volume_db=-13+5*maxf(0,input.y)
	cam_yaw=lerpf(cam_yaw,yaw,1-exp(-dt*11))
	var forward=Vector3(sin(cam_yaw),0,-cos(cam_yaw))
	var cp=pos-forward*8.9
	cp.y=elevation(cp.z)+4.35
	var aim=pos+forward*3.4
	aim.y=elevation(aim.z)+.65
	var goal=sample(761.27,7.36)[0]+Vector3.UP*5.93
	host.look(cp,aim.lerp(goal,.64*smoothstep(2.1,4.6,arrival)))
	var objective="Dowieź zakupy do domu" if returning else "Wyprzedź 4 auta   %d / 4"%mini(4,passed)
	if distance>=680 and not stuck and arrival<0 and absf(lane)<6.5:
		if not returning and passed<4:return -1
		arrival=0
		join_lane=lane
		join_angle=wrapf(yaw-(PI if returning else 0),-PI,PI)
		cam_yaw=join_angle+(PI if returning else 0)
	if arrival>=0:
		objective="Już w domu!" if returning else "LIPA  •  Wjazd na parking"
		hint="Dojazd automatyczny"
		host.fade.color.a=smoothstep(4.72,5.5,arrival)
		if arrival>=5.5:return 1
	host.hud(objective,hint,"%d km/h   •   %d m"%[roundi(v*3.6),maxi(0,ceili(680-distance))],distance/680,message if notice>0 else "")
	return 0
