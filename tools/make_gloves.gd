# Builds meshes/glove_l.res and glove_r.res.
# Run: godot --headless --path . --script res://tools/make_gloves.gd
extends SceneTree

# Lofts closed rings. Each profile row is [y, half width, half depth, z offset, finger groove].
func loft(st,base,rows,move:Transform3D):
	const SIDES=32
	var verts=0
	for r in rows:
		for i in SIDES+1:
			var a=TAU*i/SIDES
			var c=cos(a)
			var s=sin(a)
			# Slightly squared cross section, with grooves between four fingers.
			var x=signf(c)*pow(absf(c),.8)*r[1]
			var z=signf(s)*pow(absf(s),.8)*r[2]
			var u=clampf(x/maxf(r[1],.001),-1,1)*2.0
			z*=1.0-r[4]*pow(absf(cos(u*PI)),12.0)*(1.0 if absf(u)<1.5 else 0.0)
			st.set_uv(Vector2(float(i)/SIDES,float(verts/(SIDES+1))/rows.size()))
			st.add_vertex(move*Vector3(x,r[0],z+r[3]))
			verts+=1
	for j in rows.size()-1:
		for i in SIDES:
			var k=base+j*(SIDES+1)+i
			# Godot front faces are clockwise when seen from outside.
			for n in [k,k+SIDES+1,k+1,k+1,k+SIDES+1,k+SIDES+2]:st.add_index(n)
	return base+verts

func glove(side):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Ribbed cuff, palm, then curled fingers. Rows run from the wrist down.
	var next=loft(st,0,[
		[.112,.001,.001,0,0],[.112,.064,.058,0,0],[.100,.071,.064,0,0],
		[.088,.065,.059,0,0],[.076,.071,.064,0,0],[.064,.063,.056,0,0],
		[.045,.064,.052,0,0],[.015,.080,.058,.002,0],[-.020,.087,.060,.008,.08],
		[-.052,.086,.057,.018,.22],[-.079,.081,.050,.031,.30],[-.099,.071,.040,.044,.30],
		[-.111,.052,.026,.052,.20],[-.116,.001,.001,.055,0]],Transform3D.IDENTITY)
	var thumb=Transform3D(Basis(Vector3.BACK,side*.55)*Basis(Vector3.RIGHT,-.45),Vector3(side*.076,-.005,.030))
	loft(st,next,[
		[.052,.001,.001,0,0],[.042,.026,.028,0,0],[.012,.032,.032,0,0],
		[-.022,.029,.029,0,0],[-.047,.022,.022,0,0],[-.060,.001,.001,0,0]],thumb)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

func _initialize():
	for side in [["l",1.0],["r",-1.0]]:
		ResourceSaver.save(glove(side[1]),"res://meshes/glove_%s.res"%side[0],ResourceSaver.FLAG_COMPRESS)
	quit()
