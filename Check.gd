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
	# Touch controls, simulated with synthetic events.
	game.start()
	game.set_physics_process(false)
	game.begin_walk()
	game.ui.mobile=true
	var touch=func(index,at,down=true):
		var e=InputEventScreenTouch.new()
		e.index=index
		e.position=at
		e.pressed=down
		game.ui.touchscreen(e)
	var drag=func(index,at,by):
		var e=InputEventScreenDrag.new()
		e.index=index
		e.position=at
		e.relative=by
		game.ui.touchscreen(e)
	var yaw_before=game.yaw
	touch.call(0,Vector2(200,500))
	drag.call(0,Vector2(200,420),Vector2(0,-80))
	touch.call(1,Vector2(800,300))
	drag.call(1,Vector2(850,300),Vector2(50,0))
	check(game.ui.stick.y>.9 and game.yaw>yaw_before,"Move and look with two fingers")
	touch.call(0,Vector2(200,420),false)
	check(game.ui.stick==Vector2.ZERO,"Stick released")
	touch.call(2,game.ui.BONUS_AT)
	check(game.clue,"Touch ornament search")
	touch.call(3,game.ui.PAUSE_AT)
	check(game.mode=="paused","Touch pause")
	game.go_back()
	check(game.mode=="home","Back button resumes")
	game.ui.mobile=false
	# Retrying a failed stage must not keep the counters of the failed attempt.
	game.start()
	game.set_physics_process(false)
	game.parking()
	game.hits=7
	game.lose()
	game.retry()
	check(game.mode=="parking" and game.hits==0,"Retry restores counters")
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(game.mode=="paused","Focus loss pauses")
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(game.mode=="paused","Second focus loss keeps the pause")
	game.pause()
	check(game.mode=="parking","Resume after focus loss")
	# Save and continue: a new game clears progress, leaving a stage stores it.
	game.clear_progress()
	game.menu()
	check(game.progress_stage=="" and game.ui.list.get_child_count()==4,"Menu without continue")
	game.drive()
	check(game.mode=="drive" and game.progress_stage=="drive","Progress saved on drive")
	game.menu()
	check(game.ui.list.get_child_count()==5 and game.ui.list.get_child(0).text.begins_with("KONTYNUUJ"),"Continue button shown")
	game.continue_game()
	check(game.mode=="drive","Continue resumes drive")
	game.pause()
	game.restart_stage()
	check(game.mode=="drive" and game.road.safe==0,"Restart stage from pause")
	# Difficulty scales hearts and the tug window. Default is normal.
	game.difficulty=0
	game.start()
	game.set_physics_process(false)
	check(game.max_hp()==6 and game.tug_limit()>5.0,"Easy difficulty")
	game.difficulty=2
	check(game.max_hp()==4 and game.tug_limit()<4.0,"Hard difficulty")
	game.difficulty=1
	check(game.max_hp()==5 and is_equal_approx(game.tug_limit(),4.4),"Normal difficulty")
	# Volume cycle changes a bus and goes back.
	var before=game.volume_levels[0]
	game.cycle_volume(0)
	check(game.volume_levels[0]==(before+1)%4,"Volume cycle")
	while game.volume_levels[0]!=before:game.cycle_volume(0)
	# Gamepad buttons work in dialogs and in play.
	var pad=func(button):
		var e=InputEventJoypadButton.new()
		e.button_index=button
		e.pressed=true
		game._input(e)
	game.menu()
	pad.call(JOY_BUTTON_DPAD_DOWN)
	check(game.ui.choice==1,"Pad moves dialog choice")
	pad.call(JOY_BUTTON_DPAD_UP)
	game.start()
	game.set_physics_process(false)
	game.begin_walk()
	pad.call(JOY_BUTTON_X)
	check(game.clue,"Pad ornament search")
	pad.call(JOY_BUTTON_B)
	check(game.mode=="paused","Pad pause")
	pad.call(JOY_BUTTON_B)
	check(game.mode=="home","Pad resume")
	for page in 3:
		game.graphics(page)
		check(game.ui.list.get_child_count()==5,"Graphics page "+str(page+1))
	game.menu()
	for id in ["Player","Wife","Person0","Person1","Person2","Person3","Rival0","Rival1","Trolley"]:
		var model=load("res://models/%s.tscn"%id).instantiate()
		root.add_child(model)
		var r=preload("res://scripts/rig.gd").new(model)
		var thigh=r.skeleton.find_bone("thigh_L")
		r.step(PI/2,.5)
		check(r.skeleton.get_bone_count()==19 and r.skeleton.get_bone_pose_rotation(thigh).get_angle()>.2,"Animated skeleton "+id)
		model.free()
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
