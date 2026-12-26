extends Control
func _process(dt):
	if is_visible_in_tree():
		rotation+=minf(dt,.033)*4.8

func _draw():
	for i in 12:
		var ray=Vector2.RIGHT.rotated(TAU*i/12.0)
		draw_line(ray*13.0,ray*22.0,Color(1.0,.85,.23,(i+1)/12.0),4.0,true)
