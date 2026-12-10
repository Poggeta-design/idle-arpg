class_name Sparkline
extends Control
## A tiny line chart of recent values (kills per minute, XP per hour...).

var values: Array[float] = []
var color := Color("d8b26a")
var max_points := 40


func push(v: float) -> void:
	values.append(v)
	while values.size() > max_points:
		values.pop_front()
	queue_redraw()


func clear() -> void:
	values.clear()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.3))
	if values.size() < 2:
		return
	var hi := 0.0001
	for v in values:
		hi = maxf(hi, v)
	var pts := PackedVector2Array()
	var fill := PackedVector2Array([Vector2(0, size.y)])
	for i in values.size():
		var p := Vector2(float(i) / (max_points - 1) * size.x, size.y - 2.0 - values[i] / hi * (size.y - 4.0))
		pts.append(p)
		fill.append(p)
	fill.append(Vector2(pts[-1].x, size.y))
	draw_colored_polygon(fill, Color(color, 0.18))
	draw_polyline(pts, color, 1.5, true)
	draw_circle(pts[-1], 2.5, Color.WHITE)
