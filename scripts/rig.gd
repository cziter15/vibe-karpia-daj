extends RefCounted
# Plays the clips baked into models/human/*.glb on a Skeleton3D and layers hand IK on top.
# Clips are sampled by hand, so their phase follows the distance walked or pushed.
# Index 0 is the -X side ("L"), index 1 the +X side ("R").

const ARM=["clavicle","upperarm","forearm","hand"]
var skeleton:Skeleton3D
var clips={}
var arm_bones=[]

func _init(model):
	skeleton=model.find_child("Skeleton3D",true,false)
	var player:AnimationPlayer=model.find_child("AnimationPlayer",true,false)
	for id in ["idle","walk","run","wave"]:
		var clip=player.get_animation(id)
		var tracks={}
		for t in clip.get_track_count():
			var bone=skeleton.find_bone(clip.track_get_path(t).get_concatenated_subnames())
			if not tracks.has(bone):tracks[bone]={}
			tracks[bone][clip.track_get_type(t)]=t
		clips[id]={"clip":clip,"tracks":tracks}
	for s in ["L","R"]:
		arm_bones.append(ARM.map(func(b):return skeleton.find_bone(b+"_"+s)))

# Clips play reversed (end to start), so sample at 1-at.
func turn(id,bone,at):
	var c=clips[id]
	var tracks=c.tracks.get(bone,{})
	if not tracks.has(Animation.TYPE_ROTATION_3D):return Quaternion.IDENTITY
	return c.clip.rotation_track_interpolate(tracks[Animation.TYPE_ROTATION_3D],(1.0-at)*c.clip.length)

func place(id,bone,at):
	var c=clips[id]
	var tracks=c.tracks.get(bone,{})
	if not tracks.has(Animation.TYPE_POSITION_3D):return skeleton.get_bone_rest(bone).origin
	return c.clip.position_track_interpolate(tracks[Animation.TYPE_POSITION_3D],(1.0-at)*c.clip.length)

# free=false leaves the arms alone, because grip() is driving them.
func step(phase,power,lean=0.0,free=true):
	var at=fposmod(phase/TAU,1.0)
	var still=fposmod(Time.get_ticks_msec()/3200.0+skeleton.get_instance_id()%97/97.0,1.0)
	var moving=smoothstep(.02,.45,power)
	var running=smoothstep(.62,1.0,power)
	for bone in skeleton.get_bone_count():
		var held=false
		for arm in arm_bones:held=held or bone in arm
		if held and not free:continue
		var q=turn("idle",bone,still).slerp(turn("walk",bone,at).slerp(turn("run",bone,at),running),moving)
		var bone_name=skeleton.get_bone_name(bone)
		if bone_name=="spine":q=Quaternion(Vector3.RIGHT,lean)*q
		if bone_name=="head":q=Quaternion(Vector3.RIGHT,-lean*.7)*q
		skeleton.set_bone_pose_rotation(bone,q)
		if bone_name=="hips":
			skeleton.set_bone_pose_position(bone,place("idle",bone,still).lerp(place("walk",bone,at).lerp(place("run",bone,at),running),moving))

func wave(side,amount,time):
	var at=fposmod(time/clips.wave.clip.length,1.0)
	for bone in [arm_bones[side][1],arm_bones[side][2]]:
		var q=skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone,q.slerp(turn("wave",bone,at),amount))

func look(pitch,yaw):
	var head=skeleton.find_bone("head")
	skeleton.set_bone_pose_rotation(head,Quaternion.from_euler(Vector3(pitch,yaw,0)))

# Two-link IK with a lateral elbow pole. Targets are supplied in world space.
func grip(target,offset,side=-1.0,blend=1.0):
	for i in 2:
		var s=i*2-1
		var bones=arm_bones[i]
		var shoulder=skeleton.get_bone_rest(bones[1]).origin
		var elbow=skeleton.get_bone_rest(bones[2]).origin
		var hand=skeleton.get_bone_rest(bones[3]).origin
		var upper=elbow.length()
		# The palm, not the wrist, should land on the target.
		var lower=hand.length()+.065
		var parent=skeleton.global_transform*skeleton.get_bone_global_pose(bones[0])
		var goal=target.to_global(Vector3(offset.x*s*side,offset.y,offset.z))
		var axis=parent.affine_inverse()*goal-shoulder
		var reach=clampf(axis.length(),.09,upper+lower-.004)
		axis=axis.normalized()
		var pole=Vector3(s*.58,-1,-.3).slide(axis).normalized()
		var along=(reach*reach+upper*upper-lower*lower)/(2*reach)
		var joint=axis*along+pole*sqrt(maxf(0,upper*upper-along*along))
		var q=Quaternion(elbow.normalized(),joint.normalized())
		var forearm=q.inverse()*(axis*reach-joint).normalized()
		skeleton.set_bone_pose_rotation(bones[1],skeleton.get_bone_pose_rotation(bones[1]).slerp(q,blend))
		skeleton.set_bone_pose_rotation(bones[2],skeleton.get_bone_pose_rotation(bones[2]).slerp(Quaternion(hand.normalized(),forearm),blend))
