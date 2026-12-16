class_name VfxGeometry
extends RefCounted
## Procedural mesh helpers for slashes, shock rings and ground telegraphs.
## All shapes are built so that local -Z is "forward" and UVs carry the
## coordinate system described in the shaders.


static func _mesh_from(verts: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _quad(verts: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array,
		a: int, b: int, c: int, d: int) -> void:
	# Vertices are supplied in order along a span; geometry is double-sided by
	# the materials, so a single winding is sufficient.
	indices.append(a)
	indices.append(b)
	indices.append(c)
	indices.append(a)
	indices.append(c)
	indices.append(d)


static func arc_ribbon(radius: float, width: float, angle_deg: float, segments: int = 32,
		start_angle_deg: float = 0.0, y: float = 0.0, top_taper: float = 1.0) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := deg_to_rad(angle_deg) * 0.5
	var start := deg_to_rad(start_angle_deg)
	for i in segments + 1:
		var u := float(i) / float(segments)
		var a := start - half + u * half * 2.0
		# Angle 0 is forward -Z; positive sweeps toward +X.
		var dir_x := sin(a)
		var dir_z := -cos(a)
		var profile := lerpf(1.0, top_taper, u)
		var inner := maxf(radius - width * profile, radius * 0.28)
		var outer := radius
		verts.append(Vector3(dir_x * inner, y, dir_z * inner))
		verts.append(Vector3(dir_x * outer, y, dir_z * outer))
		uvs.append(Vector2(u, 0.0))
		uvs.append(Vector2(u, 1.0))
		if i < segments:
			var base := i * 2
			_quad(verts, uvs, indices, base, base + 2, base + 3, base + 1)
	return _mesh_from(verts, uvs, indices)


static func ring(inner_ratio: float = 0.82, outer_ratio: float = 1.0, segments: int = 72,
		radial_segments: int = 4) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for r in radial_segments + 1:
		var v := float(r) / float(radial_segments)
		var rad := lerpf(inner_ratio, outer_ratio, v)
		for i in segments + 1:
			var u := float(i) / float(segments)
			var a := u * TAU
			verts.append(Vector3(sin(a) * rad, 0.0, -cos(a) * rad))
			uvs.append(Vector2(v, u))
	for r in radial_segments:
		for i in segments:
			var a := r * (segments + 1) + i
			var b := a + 1
			var d := a + segments + 1
			var c := d + 1
			_quad(verts, uvs, indices, a, d, c, b)
	return _mesh_from(verts, uvs, indices)


static func circle(segments: int = 64) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.append(Vector3(0, 0, 0))
	uvs.append(Vector2(0, 0.5))
	for i in segments + 1:
		var u := float(i) / float(segments)
		var a := u * TAU
		verts.append(Vector3(sin(a), 0, -cos(a)))
		uvs.append(Vector2(1.0, u))
	for i in segments:
		indices.append(0)
		indices.append(i + 1)
		indices.append(i + 2)
	return _mesh_from(verts, uvs, indices)


static func cone(angle_deg: float, segments: int = 18, radial_steps: int = 4) -> ArrayMesh:
	## Fan from origin toward local -Z with UV.x = radial 0..1 and UV.y = angle 0..1
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := deg_to_rad(angle_deg) * 0.5
	for r in radial_steps + 1:
		var v := float(r) / float(radial_steps)
		for i in segments + 1:
			var u := float(i) / float(segments)
			var a := -half + u * half * 2.0
			verts.append(Vector3(sin(a) * v, 0.0, -cos(a) * v))
			uvs.append(Vector2(v, u))
	for r in radial_steps:
		for i in segments:
			var a := r * (segments + 1) + i
			var b := a + 1
			var d := a + segments + 1
			var c := d + 1
			_quad(verts, uvs, indices, a, d, c, b)
	return _mesh_from(verts, uvs, indices)


static func line_rect(length: float, width: float) -> ArrayMesh:
	## Rectangle starting at local origin, extending toward -Z. UV.x=forward,
	## UV.y=across (0..1). The line shape is then scaled by the telegraph node.
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var steps := 8
	for i in steps + 1:
		var v := float(i) / float(steps)
		# widen slightly at the far end for readability, actual hits use full width
		var half_w := width * 0.5
		verts.append(Vector3(-half_w, 0.0, -length * v))
		verts.append(Vector3(half_w, 0.0, -length * v))
		uvs.append(Vector2(v, 0.0))
		uvs.append(Vector2(v, 1.0))
		if i < steps:
			var base := i * 2
			_quad(verts, uvs, indices, base, base + 2, base + 3, base + 1)
	return _mesh_from(verts, uvs, indices)


static func facing_basis(dir: Vector3) -> Basis:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return Basis.IDENTITY
	return Basis.looking_at(flat.normalized(), Vector3.UP)


static func align_y_basis(dir: Vector3) -> Basis:
	var y := dir.normalized()
	if y.is_zero_approx():
		return Basis.IDENTITY
	var ref := Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


static func dir_from_yaw(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, -cos(yaw))
