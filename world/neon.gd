class_name Neon
extends Node3D
## Неоновая вывеска: настоящие трубки по контуру букв, мерцание и свет.

@export var color := Color(1.0, 0.2, 0.35)
@export var energy := 5.0
@export_range(0.0, 1.0) var flicker := 0.0        # как часто сбоит
@export var light: NodePath
@export var hum := false

var _mats: Array[StandardMaterial3D] = []
var _light: Light3D
var _base := 0.0
var _off := 0.0
var _next := 1.0


func _ready() -> void:
	for c in get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).has_meta("tube"):
			var m := (c as MeshInstance3D).material_override as StandardMaterial3D
			if m:
				_mats.append(m)
				m.set_meta("e", m.emission_energy_multiplier)
	_light = get_node_or_null(light) as Light3D
	if _light:
		_base = _light.light_energy
	set_process(flicker > 0.0)


func _process(delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_off = randf_range(0.03, 0.16)
		_next = randf_range(0.05, 0.3) if randf() < 0.55 else randf_range(1.5, 7.0) * (1.1 - flicker)
		if hum and Game.player and Game.player.global_position.distance_to(global_position) < 14.0:
			Sfx.play_at("empty", global_position, -22.0, 0.5)
	_off -= delta
	var k := 0.12 if _off > 0.0 else 1.0
	for m in _mats:
		m.emission_energy_multiplier = float(m.get_meta("e")) * k
	if _light:
		_light.light_energy = _base * lerpf(0.35, 1.0, k)


# --- построение трубок (вызывает tools/build_level.gd) ------------------------

## Контуры строки с объединением соседних букв. Высота прописной буквы равна height.
static func outlines(font: FontFile, text: String, height: float, spacing := 0.0) -> Array[PackedVector2Array]:
	var ts := TextServerManager.get_primary_interface()
	var rid: RID = font.get_rids()[0]
	const SIZE := 64
	var k := height / (SIZE * 0.72)
	var pen := 0.0
	var solid: Array[PackedVector2Array] = []
	var holes: Array[PackedVector2Array] = []
	for ch in text:
		var glyph := ts.font_get_glyph_index(rid, SIZE, ch.unicode_at(0), 0)
		var d: Dictionary = ts.font_get_glyph_contours(rid, SIZE, glyph)
		var start := 0
		var polys: Array[PackedVector2Array] = []
		for end: int in d.get("contours", PackedInt32Array()):
			polys.append(_flatten(d["points"], start, end, pen, k))
			start = end + 1
		for i in polys.size():
			var inside := false
			for j in polys.size():
				if i != j and Geometry2D.is_point_in_polygon(polys[i][0], polys[j]) and _area(polys[j]) > _area(polys[i]):
					inside = not inside
			if inside:
				holes.append(polys[i])
			else:
				solid.append(polys[i])
		pen += ts.font_get_glyph_advance(rid, SIZE, glyph).x * k + spacing
	# Сливаем перекрывающиеся буквы, чтобы трубки не пересекались.
	var merged: Array[PackedVector2Array] = []
	for p in solid:
		var cur := p
		var i := 0
		while i < merged.size():
			var r := Geometry2D.merge_polygons(merged[i], cur)
			var outer: Array[PackedVector2Array] = []
			for q in r:
				if Geometry2D.is_polygon_clockwise(q):
					holes.append(q)
				else:
					outer.append(q)
			if outer.size() == 1:
				cur = outer[0]
				merged.remove_at(i)
			else:
				i += 1
		merged.append(cur)
	merged.append_array(holes)
	for i in merged.size():
		for j in merged[i].size():
			merged[i][j].x -= pen * 0.5
	return merged


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a)


static func _flatten(points: PackedVector3Array, start: int, end: int, pen: float, k: float) -> PackedVector2Array:
	var n := end - start + 1
	var out := PackedVector2Array()
	var at := func(i: int) -> Vector3: return points[start + (i % n)]
	# Начинаем с точки, лежащей на кривой.
	var first := 0
	while first < n and int((at.call(first) as Vector3).z) != TextServer.CONTOUR_CURVE_TAG_ON:
		first += 1
	var prev: Vector3 = at.call(first)
	out.append(Vector2(prev.x, prev.y))
	var i := first + 1
	while i <= first + n:
		var p: Vector3 = at.call(i)
		var tag := int(p.z)
		if tag == TextServer.CONTOUR_CURVE_TAG_ON:
			out.append(Vector2(p.x, p.y))
			prev = p
			i += 1
		elif tag == TextServer.CONTOUR_CURVE_TAG_OFF_CUBIC:
			var c2: Vector3 = at.call(i + 1)
			var e: Vector3 = at.call(i + 2)
			for s in range(1, 6):
				var t := s / 5.0
				out.append(Vector2(prev.x, prev.y).bezier_interpolate(Vector2(p.x, p.y), Vector2(c2.x, c2.y), Vector2(e.x, e.y), t))
			prev = e
			i += 3
		else:
			var nx: Vector3 = at.call(i + 1)
			var e := nx
			if int(nx.z) != TextServer.CONTOUR_CURVE_TAG_ON:
				e = Vector3((p.x + nx.x) * 0.5, (p.y + nx.y) * 0.5, 1)
				i += 1
			else:
				i += 2
			for s in range(1, 5):
				var t := s / 4.0
				var a := Vector2(prev.x, prev.y).lerp(Vector2(p.x, p.y), t)
				var b := Vector2(p.x, p.y).lerp(Vector2(e.x, e.y), t)
				out.append(a.lerp(b, t))
			prev = e
	var clean := PackedVector2Array()
	for q in out:
		var v := Vector2(q.x * k + pen, -q.y * k)
		if clean.is_empty() or clean[clean.size() - 1].distance_to(v) > 0.004:
			clean.append(v)
	if clean.size() > 2 and clean[0].distance_to(clean[clean.size() - 1]) < 0.004:
		clean.remove_at(clean.size() - 1)
	return clean


## Трубка вдоль ломаной в плоскости XY.
static func tube(paths: Array[PackedVector2Array], radius: float, closed := true, sides := 6) -> ArrayMesh:
	var lines: Array[PackedVector3Array] = []
	for p in paths:
		var q := PackedVector3Array()
		for v in p:
			q.append(Vector3(v.x, v.y, 0))
		lines.append(q)
	return tube3(lines, radius, closed, sides)


static func tube3(paths: Array[PackedVector3Array], radius: float, closed := true, sides := 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for p in paths:
		var n := p.size()
		if n < 2:
			continue
		var ref := Vector3.BACK if closed or absf((p[n - 1] - p[0]).normalized().z) < 0.8 else Vector3.UP
		for i in n:
			var a := p[(i - 1 + n) % n] if closed or i > 0 else p[i]
			var b := p[(i + 1) % n] if closed or i < n - 1 else p[i]
			var dir := (b - a).normalized()
			var u := dir.cross(ref).normalized()
			var w := u.cross(dir)
			for s in sides:
				var ang := TAU * s / sides
				var nrm := u * cos(ang) + w * sin(ang)
				st.set_normal(nrm)
				st.set_uv(Vector2(float(s) / sides, i))
				st.add_vertex(p[i] + nrm * radius)
		for i in (n if closed else n - 1):
			var j := (i + 1) % n
			for s in sides:
				var t := (s + 1) % sides
				for idx: int in [i * sides + s, i * sides + t, j * sides + s, j * sides + s, i * sides + t, j * sides + t]:
					st.add_index(base + idx)
		base += n * sides
	return st.commit()
