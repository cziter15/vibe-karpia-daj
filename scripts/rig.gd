extends RefCounted

var pelvis
var spine
var head
var arms=[]
var elbows=[]
var legs=[]
var knees=[]
var feet=[]

func _init(model):
	pelvis=model.find_child("Pelvis",true,false)
	spine=pelvis.get_node("Spine")
	head=spine.get_node("Chest/Neck/Head")
	for side in ["L","R"]:
		arms.append(pelvis.find_child("Shoulder_"+side,true,false))
		elbows.append(pelvis.find_child("Elbow_"+side,true,false))
		legs.append(pelvis.find_child("Thigh_"+side,true,false))
		knees.append(pelvis.find_child("Knee_"+side,true,false))
		feet.append(pelvis.find_child("Ankle_"+side,true,false))

func step(phase,power,lean=0.0,free=true):
	pelvis.position.y=.86-.037*power*abs(cos(phase))
	pelvis.rotation.z=sin(phase)*power*.052
	spine.rotation=Vector3(.095*power+lean,-.088*sin(phase)*power,0)
	head.rotation.x=-spine.rotation.x*.74
	for i in 2:
		var s=i*2-1
		var knee=.06+power*(.13+.73*maxf(0,s*cos(phase)))
		legs[i].rotation.x=s*sin(phase)*power*.65-.4*knee
		knees[i].rotation.x=knee
		feet[i].rotation.x=-legs[i].rotation.x-knee+.19*power*s*cos(phase)
		if free:
			arms[i].rotation=Vector3(-.18-s*sin(phase)*power*.42,0,.07*s)
			elbows[i].rotation=Vector3(-.51-power*.38,0,0)

# Two-link IK with a lateral elbow pole. Targets are supplied in world space.
func grip(target,offset,side=-1.0,blend=1.0):
	for i in 2:
		var s=i*2-1
		var arm=arms[i]
		var elbow=elbows[i]
		var goal=target.to_global(Vector3(offset.x*s*side,offset.y,offset.z))
		var axis=arm.get_parent().to_local(goal)-arm.position
		var reach=clampf(axis.length(),.09,.765)
		axis=axis.normalized()
		var pole=Vector3(s*.58,-1,-.3).slide(axis).normalized()
		var along=(reach*reach+.347*.347-.423*.423)/(2*reach)
		var joint=axis*along+pole*sqrt(maxf(0,.347*.347-along*along))
		var q=Quaternion(elbow.position.normalized(),joint.normalized())
		var forearm=q.inverse()*(axis*reach-joint).normalized()
		arm.quaternion=arm.quaternion.slerp(q,blend)
		elbow.quaternion=elbow.quaternion.slerp(Quaternion(Vector3.DOWN,forearm),blend)
