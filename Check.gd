extends SceneTree
# Automated campaign driver. Run with godot --headless --path . --script res://Check.gd
var game
var failures=0
var modes=[]
func _initialize():
	call_deferred("run")
func check(ok,what):
	if not ok:
		push_error(what)
		failures+=1
	else: print("OK  ",what)
func run():
	game=load("res://Main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.mute()
	for page in 3:
		game.graphics(page)
		check(game.ui.list.get_child_count()==5,"Graphics page "+str(page+1))
	game.menu()
	for win in [true,false]:
		game.start()
		game.set_physics_process(false)
		check(game.level.find_children("*","OmniLight3D",true,false).size()==5,"Five home fixtures")
		for tick in 700:
			if game.mode=="intro":game._physics_process(1.0/60)
		check(game.mode=="home","Opening")
		check(game.ornaments.size()==5,"Five ornaments")
		for ball in game.ornaments:
			check(not game.solid(ball.position,.55),"Reachable ornament floor")
		game.pause()
		game.settings()
		game.settings_back()
		game.pause()
		check(game.window_camera.get_world_3d()!=game.cam.get_world_3d() and game.flakes.get_viewport()==game.courtyard,"Isolated snowy courtyard")
		check(game.mode=="home","Pause and resume")
		var old=""
		var frames=0
		var attempt=0
		for i in 27000:
			if old!=game.mode:
				print(i,"  ",game.mode)
				old=game.mode
				modes.append(old)
				frames=0
				await process_frame
			frames+=1
			var input=Vector2.ZERO
			match game.mode:
				"home","parking","checkout":
					if frames>1:
						var d=game.waypoint-game.hero.position
						game.yaw=atan2(d.x,-d.z)
						input.y=1.0 if d.length()>.12 else 0.0
					if game.mode!="home":
						for e in game.actors:
							if e.n.visible and not e.gone and game.hero.position.distance_to(e.n.position)<3.1:game.action()
					if frames>3600:
						print("Stalled ",game.hero.position," goal ",game.goal," waypoint ",game.waypoint)
						break
				"drive","return":
					var c=game.road
					if c.stuck:
						print(c.stuck," ",c.distance)
						attempt+=1
						game.action()
						if attempt>6:break
					var p=c.sample(c.distance+7)[0]
					var a=wrapf(atan2(p.x-c.pos.x,c.pos.z-p.z)-c.yaw,-PI,PI)-c.steer*.062
					input.x=signf(a) if absf(a)>.018 else 0.0
					input.y=1.0 if c.speed<15.5 else 0.0
					if frames>8500:break
				"race":
					if frames%6==0:
						for cart in [game.hero,game.opponents[0].n,game.opponents[1].n]:
							if cart.visible and game.solid(cart.position,.55):
								check(false,"Cart in rack")
								quit(1)
								return
					input.y=1
					if not win:input.x=sin(frames*.05)*.64
					if frames>=156 and (frames-156)%65==0:game.action()
				"tug":
					if win and frames>45 and frames%13==0:game.action()
				"scan":
					check(game.carp==win,"Correct fish")
					game.ui.terminal.advance()
					game.choose(2)
					check(game.storno==1,"Incorrect item")
					game.choose(1 if win else 3)
					game.weigh()
					check(game.ui.terminal.state=="basket","Basket ready")
					game.ui.terminal.advance()
					check(game.ui.terminal.state=="card","Card terminal")
					game.ui.terminal.advance()
					check(game.ui.terminal.state=="receipt","Receipt")
					game.ui.terminal.advance()
				"defense":
					game.action()
					for shopper in game.actors:
						if shopper.n.visible and game.solid(shopper.n.position,.41):
							check(false,"Customer in wall")
							quit(1)
							return
				"loss","end":break
			game.test_input=input
			game._physics_process(1.0/60)
			if i%240==0:await process_frame
		check(game.mode=="end" and game.carp==win,"Campaign completed "+str(win))
		game.menu()
		await process_frame
	game.queue_free()
	await process_frame
	await process_frame
	print("RESULT: ",failures)
	quit(failures)
