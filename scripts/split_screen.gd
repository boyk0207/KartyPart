extends RefCounted

static func arrange(views: Array[SubViewportContainer], count: int, screen_size: Vector2) -> void:
	var w: float = screen_size.x
	var h: float = screen_size.y
	for i in range(views.size()):
		var r: Rect2
		if count == 1:
			r = Rect2(0, 0, w, h)
		elif count == 2:
			r = Rect2(0, i * h / 2.0, w, h / 2.0)
		elif count == 3:
			if i == 2:
				r = Rect2(0, h / 2.0, w, h / 2.0)
			else:
				r = Rect2(i * w / 2.0, 0, w / 2.0, h / 2.0)
		else:
			r = Rect2((i % 2) * w / 2.0, floor(float(i) / 2.0) * h / 2.0, w / 2.0, h / 2.0)
		views[i].position = r.position
		views[i].size = r.size
		var vp: SubViewport = views[i].get_child(0) as SubViewport
		vp.size = Vector2i(maxi(1,int(r.size.x)),maxi(1,int(r.size.y)))
