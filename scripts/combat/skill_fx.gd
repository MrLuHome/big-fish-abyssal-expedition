class_name SkillFX
extends RefCounted
## Presentation-only director for skill events and area detonation FX.
## Reads context produced by AttackResolver; never performs hit tests and
## never modifies damage. All generated visuals borrow pooled resources.


static func _camera(ctx: Dictionary) -> CameraRig:
	var room: Node = GameManager.current_room
	if room != null and is_instance_valid(room):
		var rig: CameraRig = room.get("camera_rig")
		if rig != null and is_instance_valid(rig):
			return rig
	return null


static func _safe_point(p: Vector3) -> Vector3:
	return GameConstants.clamp_to_arena(Vector3(p.x, 0.0, p.z), 0.8)


static func play_event(ev: Dictionary, ctx: Dictionary) -> void:
	var fx := str(ev.get("fx", ""))
	var args: Dictionary = ev.get("args", {})
	var skill: SkillData = ctx["skill"]
	var caster: Node3D = ctx["caster"]
	var dir: Vector3 = ctx["dir"]
	var color: Color = ctx["color"]
	var accent: Color = ctx["accent"]
	var center: Vector3 = caster.global_position if is_instance_valid(caster) else ctx["start"]
	match fx:
		"sfx":
			var sfx_name := str(args.get("name", ""))
			if sfx_name != "":
				AudioManager.play_sfx(sfx_name, -3.5, float(args.get("pitch", 1.0)), 0.045)
		"light_flash":
			var p := center + dir * 1.45 + Vector3(0, 1.1, 0)
			VFXPoolManager.spawn_flare(p, accent, float(args.get("radius", 3.0)) * 0.62, 0.17, float(args.get("energy", 2.2)), 1, "glow")
			VFXPoolManager.flash_light(p, color, float(args.get("energy", 2.2)) * 1.15, float(args.get("radius", 3.0)) + 1.0, 0.16, 1)
		"sword_arc":
			_sword_arc(center, dir, color, accent, args)
		"charge_aura":
			_charge_aura(center, dir, color, accent, args, skill)
		"dash_ghosts":
			AudioManager.play_sfx(str(skill.sfx_cast), -4.0, 1.0, 0.05)
			VFXPoolManager.spawn_afterimage(caster, color, 0.3)
		"slash_line":
			_slash_line(center, dir, color, accent, args)
		"arc_barrage":
			_arc_barrage(center, dir, color, accent, args)
		"ground_crack":
			_ground_crack(center, dir, color, accent, args, skill)
		"shockwave":
			_shockwave(center, color, accent, args)
		"sword_summon":
			_sword_summon(ctx, args)
		"air_ring":
			_air_ring(center, dir, color, accent, args)
		"airburst_rings":
			_airburst_rings(center, color, accent, args)
		"dust_ring":
			_dust_ring(center, color, accent, args)
		"ground_scrape":
			_ground_scrape(center, dir, color, accent, args)
		"rail_aim":
			_rail_aim(center, dir, color, accent, args, skill)
		"rail_fire":
			_rail_fire(center, dir, color, accent, args)
		"muzzle":
			_muzzle(center, dir, color, accent, args)
		"shell":
			VFXPoolManager.emit_shells(center + dir * 0.45 + Vector3(0, 1.02, 0), dir, 1.35 if args.get("large", false) else 1.0)
		"grenade_arc":
			_grenade_arc(ctx, args, skill)
		"rocket_charge":
			var rp := center + dir * 1.0 + Vector3(0, 1.0, 0)
			VFXPoolManager.spawn_flare(rp, accent, 1.3, 0.25, 2.8, 1, "glow")
			VFXPoolManager.emit_motes(rp, color, 0.35)
			VFXPoolManager.flash_light(rp, color, 1.6, 3.6, 0.22, 1)
		"flare":
			_flare(center, color, accent, args)
		"ultimate_banner":
			_ultimate_banner(ctx, args)
		"radial_blur":
			PostProcessDirector.request_radial_blur(float(args.get("strength", 0.5)), float(args.get("duration", 0.2)), int(args.get("priority", 2)))
		"heat":
			PostProcessDirector.request_heat(float(args.get("strength", 0.25)), 0.32, 3)
		"shake":
			var rig := _camera(ctx)
			if rig != null:
				rig.add_shake(float(args.get("strength", 0.15)))
		"meteor_leap_fx":
			_meteor_leap_fx(center, color, accent, args)
		"star_rift":
			_star_rift(ctx, args)
		"sky_barrage":
			_sky_barrage(ctx, args)
		"screen_ultimate":
			_screen_ultimate(ctx, args)
		_:
			pass


static func _sword_arc(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var radius := float(args.get("radius", 3.0))
	var width := float(args.get("width", 0.9))
	var angle := float(args.get("angle", 130.0))
	var tilt := float(args.get("tilt", 0.0))
	var mirror := bool(args.get("mirror", false))
	var big := bool(args.get("big", false))
	VFXPoolManager.slash_arc(center, dir, radius, width, angle, accent.lerp(Color.WHITE, 0.4), color,
		tilt, mirror, 0.31, 1.04, 2 if big else 1)
	# Secondary mist edge; sits behind the HDR core and trails slightly.
	VFXPoolManager.slash_arc(center, dir, radius * 1.015, width * 0.34, angle * 0.9, color.lerp(Color.WHITE, 0.25),
		color.darkened(0.1), tilt + (0.1 if mirror else -0.1), mirror, 0.36, 1.07, 1)
	VFXPoolManager.flash_light(center + dir * radius * 0.55 + Vector3(0, 1.0, 0), color,
		2.8 if big else 1.7, radius + 1.3 if big else 3.8, 0.17 if big else 0.13, 2 if big else 1)
	VFXPoolManager.emit_sparks(center + dir * radius * 0.62 + Vector3(0, 0.9, 0), accent, dir + Vector3.UP * 0.2,
		0.42 if big else 0.18, 0.72)
	if big:
		PostProcessDirector.request_heat(0.16, 0.24, 1)


static func _charge_aura(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary, skill: SkillData) -> void:
	var duration := float(args.get("duration", 0.3))
	var radius := float(args.get("radius", 1.1))
	var c := center + Vector3(0, 1.0, 0)
	VFXPoolManager.shockwave(Vector3(center.x, 0.04, center.z), Color(args.get("color", accent)), radius * 2.2, duration, 1)
	VFXPoolManager.spawn_flare(c, accent, radius * 1.2, duration, 1.4, 1, "glow")
	VFXPoolManager.flash_light(c, color, 1.6, 3.8, duration, 1)
	VFXPoolManager.emit_particles("mote", c, accent, Vector3.UP, 0.28, 0.6, 0.8)
	AudioManager.play_sfx(str(skill.sfx_cast), -4.0, 1.0, 0.03)
	for i in 3:
		VFXPoolManager.delayed_call(duration * float(i + 1) / 4.0, func() -> void:
			VFXPoolManager.spawn_flare(c + Vector3(randf_range(-0.3, 0.3), randf_range(-0.4, 0.4), randf_range(-0.3, 0.3)),
				accent, radius * 0.85, 0.12, 2.1, 1, "glow")
			VFXPoolManager.flash_light(c, color, 1.4, 3.0, 0.09, 1)
			VFXPoolManager.emit_sparks(c, accent, dir + Vector3.UP * 0.4, 0.12, 0.35))


static func _slash_line(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var length := float(args.get("length", 6.0))
	var width := float(args.get("width", 0.22))
	var duration := float(args.get("duration", 0.4))
	var right := Vector3(dir.z, 0.0, -dir.x)
	var from := center + Vector3(0, 0.95, 0) + dir * 0.8 - right * 0.45
	var to := center + Vector3(0, 0.95, 0) + dir * length + right * 0.35
	VFXPoolManager.tracer(from, to, accent, width, duration, 2, 5.0)
	VFXPoolManager.tracer(from, to, color, width * 0.45, duration * 1.1, 3, 3.6)
	for i in 4:
		var p := from.lerp(to, float(i) / 3.0)
		VFXPoolManager.delayed_call(duration * 0.12 * i, func() -> void:
			VFXPoolManager.spawn_flare(p, accent, 0.95, 0.24, 2.8, 2, "glow")
			VFXPoolManager.flash_light(p, color, 1.9, 3.4, 0.12, 2))


static func _arc_barrage(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var count := int(args.get("count", 6))
	var radius := float(args.get("radius", 3.6))
	var duration := float(args.get("duration", 0.7))
	var spin := float(args.get("spin", 0.6))
	var kick := bool(args.get("kick", false))
	for i in count:
		var idx := i
		var d := float(duration) / float(maxi(count, 1))
		VFXPoolManager.delayed_call(float(i) * d, func() -> void:
			var dd := dir.rotated(Vector3.UP, float(idx) / float(maxi(count, 1)) * TAU * spin / maxf(spin, 0.01))
			var r := radius * (0.93 + 0.09 * float(idx % 2))
			if kick:
				VFXPoolManager.slash_arc(center, dd, r, 0.48, 136.0, accent.lerp(Color.WHITE, 0.25), color, 1.25, idx % 2 == 0, 0.27, 0.62, 1)
				VFXPoolManager.shockwave(Vector3(center.x, 0.06, center.z), accent, r * 0.7, 0.22, 1)
			else:
				VFXPoolManager.slash_arc(center, dd, r, 0.74, 156.0, accent, color, 0.26 if idx % 2 == 0 else -0.36, idx % 2 == 1, 0.28, 0.98, 1)
				VFXPoolManager.flash_light(center + dd * r * 0.5 + Vector3(0, 1.0, 0), color, 1.5, 4.0, 0.1, 1)
			VFXPoolManager.emit_sparks(center + dd * r * 0.7 + Vector3(0, 0.8, 0), accent, dd + Vector3.UP * 0.25, 0.13, 0.8))


static func _ground_crack(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary, _skill: SkillData) -> void:
	var decal := str(args.get("decal", "crack_blue"))
	var yaw := atan2(dir.x, -dir.z)
	if bool(args.get("ring", false)):
		var radius := float(args.get("radius", 4.0))
		DecalManager.spawn(decal, Vector3(center.x, 0, center.z), yaw, radius * 1.55, color, 4, 11.5, 1.0, 4.8)
		DecalManager.spawn("scorch", Vector3(center.x, 0, center.z), yaw, radius * 1.2, color, 2, 9.0, 1.0, 2.6)
		VFXPoolManager.shockwave(Vector3(center.x, 0.04, center.z), accent, radius * 1.1, 0.4, 3)
		VFXPoolManager.shockwave(Vector3(center.x, 0.05, center.z), color, radius * 0.72, 0.28, 2)
		for i in 6:
			var ang := float(i) / 6.0 * TAU + randf() * 0.3
			var p := center + Vector3(cos(ang), 0, sin(ang)) * radius * randf_range(0.28, 0.85)
			var delay := 0.035 * float(i)
			VFXPoolManager.delayed_call(delay, func() -> void:
				VFXPoolManager.spawn_flare(Vector3(p.x, 0.16, p.z), accent.lerp(color, 0.3), 1.7, 0.28, 3.0, 2, "glow")
				VFXPoolManager.emit_sparks(Vector3(p.x, 0.1, p.z), accent, Vector3.UP, 0.5, 1.0))
		VFXPoolManager.emit_rocks(Vector3(center.x, 0.12, center.z), dir, color, 10, 1.15)
	else:
		var length := float(args.get("length", 7.5))
		var width := float(args.get("width", 2.6))
		for i in 4:
			var f := 0.16 + float(i) * 0.235
			var p := _safe_point(center + dir * length * f)
			DecalManager.spawn(decal, Vector3(p.x, 0, p.z), yaw + randf_range(-0.12, 0.12), width * randf_range(1.35, 1.65),
				color, 3, 10.5, 1.15, 4.3)
			VFXPoolManager.emit_rocks(Vector3(p.x, 0.1, p.z), dir, color, 4, 0.8)
			var delay2 := 0.045 * float(i)
			VFXPoolManager.delayed_call(delay2, func() -> void:
				VFXPoolManager.shockwave(Vector3(p.x, 0.04, p.z), accent, width * 1.3, 0.3, 2)
				VFXPoolManager.spawn_flare(Vector3(p.x, 0.2, p.z), accent, 1.9, 0.28, 3.0, 2, "glow"))
		DecalManager.spawn("scorch", Vector3(center.x, 0, center.z + 0.0), yaw, width * 0.6, color, 2, 9.0, 1.0, 2.4)
		PostProcessDirector.request_heat(0.28, 0.32, 3)


static func _shockwave(center: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var radius := float(args.get("radius", 3.5))
	var duration := float(args.get("duration", 0.34))
	VFXPoolManager.shockwave(Vector3(center.x, 0.04, center.z), accent, radius, duration, 2, 1.0)
	VFXPoolManager.delayed_call(duration * 0.12, func() -> void:
		VFXPoolManager.shockwave(Vector3(center.x, 0.05, center.z), color, radius * 0.72, duration * 0.9, 1, 0.85))


static func _sword_summon(ctx: Dictionary, args: Dictionary) -> void:
	var aim: Vector3 = ctx["aim"]
	var count := int(args.get("count", 12))
	var duration := float(args.get("duration", 1.3))
	var color: Color = ctx["color"]
	var accent: Color = ctx["accent"]
	for i in count:
		var idx := i
		var delay := float(i) * duration / float(maxi(count, 1)) * 0.72
		var ang := float(i) * 2.399963
		var rad := 0.8 + float(i % 5) * 1.22
		var p := _safe_point(aim + Vector3(cos(ang) * rad, 0, sin(ang) * rad))
		VFXPoolManager.delayed_call(delay, func() -> void:
			var top := p + Vector3(0, 6.0, 0)
			var tip := p + Vector3(0, 2.7, 0)
			VFXPoolManager.tracer(top, tip, accent, 0.24, 0.75, 2, 4.6)
			VFXPoolManager.tracer(top - Vector3(0, 0.1, 0), tip - Vector3(0, 0.3, 0), color, 0.66, 0.55, 1, 1.5)
			VFXPoolManager.spawn_flare(tip, accent.lerp(Color.WHITE, 0.4), 1.25, 0.32, 3.2, 2, "cross")
			VFXPoolManager.flash_light(tip, color, 2.0, 3.8, 0.22, 1)
			VFXPoolManager.emit_particles("mote", tip, color, Vector3.UP, 0.2, 0.6, 0.8))


static func _air_ring(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var radius := float(args.get("radius", 1.0))
	var forward := float(args.get("forward", 1.9))
	var duration := float(args.get("duration", 0.22))
	var p := center + dir * forward + Vector3(0, 0.9, 0)
	VFXPoolManager.shockwave(p, accent.lerp(color, 0.4), radius * 1.15, duration, 1, 1.0)
	VFXPoolManager.delayed_call(0.035, func() -> void:
		VFXPoolManager.shockwave(p, color, radius * 1.5, duration * 1.15, 1, 0.8))
	VFXPoolManager.slash_arc(center, dir, forward + 0.55, 0.27, 96.0, accent, color, float(args.get("tilt", 0.0)) * 0.55, false, duration + 0.04, 0.95, 1)
	VFXPoolManager.spawn_flare(p, accent, 0.95, 0.18, 2.6, 1, "glow")


static func _airburst_rings(center: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var count := int(args.get("count", 3))
	var radius := float(args.get("radius", 1.9))
	var height := float(args.get("height", 1.1))
	var duration := float(args.get("duration", 0.36))
	for i in count:
		var idx := i
		VFXPoolManager.delayed_call(float(i) * 0.045, func() -> void:
			var p := center + Vector3(0, height + float(idx) * 0.34, 0)
			VFXPoolManager.shockwave(p, accent.lerp(Color.WHITE, 0.3 - 0.08 * float(idx)), radius * (1.0 - 0.2 * float(idx)), duration, 2, 1.0)
			VFXPoolManager.flash_light(p, accent, 2.5, 4.4, 0.16, 2)
			VFXPoolManager.spawn_flare(p, accent, 1.3, 0.2, 3.5, 2, "glow"))
	VFXPoolManager.emit_particles("mote", center + Vector3(0, 1.2, 0), accent, Vector3.UP, 0.4, 1.0, 0.8)


static func _dust_ring(center: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var radius := float(args.get("radius", 3.6))
	var duration := float(args.get("duration", 0.7))
	AudioManager.play_sfx("hurricane", -4.0, 1.0, 0.03)
	for i in 5:
		var idx := i
		VFXPoolManager.delayed_call(duration * float(i) / 5.0, func() -> void:
			VFXPoolManager.shockwave(Vector3(center.x, 0.05, center.z), accent if idx % 2 == 0 else color,
				radius * (0.9 + 0.04 * float(idx)), 0.34, 1, 1.0)
			VFXPoolManager.emit_dust(Vector3(center.x + randf_range(-0.5, 0.5), 0.1, center.z + randf_range(-0.5, 0.5)),
				Color(0.44, 0.39, 0.48), 0.7))


static func _ground_scrape(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var duration := float(args.get("duration", 0.26))
	for i in 6:
		var idx := i
		VFXPoolManager.delayed_call(duration * float(i) / 6.0, func() -> void:
			var right := Vector3(dir.z, 0, -dir.x)
			var p := center + dir * randf_range(-0.7, 1.2) + right * randf_range(-0.35, 0.35) + Vector3(0, 0.16, 0)
			VFXPoolManager.spawn_flare(p, accent, 0.62, 0.15, 2.7, 1, "glow")
			VFXPoolManager.emit_sparks(p, accent, -dir + Vector3.UP * 0.4, 0.24, 1.15)
			VFXPoolManager.emit_dust(Vector3(p.x, 0.06, p.z), Color(0.45, 0.39, 0.42), 0.28))


static func _rail_aim(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary, skill: SkillData) -> void:
	var duration := float(args.get("duration", 0.43))
	var length := float(args.get("length", 19.0))
	var origin := center + dir * 1.15 + Vector3(0, 1.06, 0)
	var endp := origin + dir * length
	VFXPoolManager.tracer(origin, endp, Color(1.0, 0.13, 0.19), 0.052, duration, 2, 4.6)
	VFXPoolManager.tracer(origin, origin + dir * 5.0, Color(1.0, 0.44, 0.3), 0.03, duration, 2, 4.2)
	VFXPoolManager.spawn_flare(origin, Color(1.0, 0.3, 0.24), 0.95, 0.2, 3.0, 2, "cross")
	VFXPoolManager.flash_light(origin, Color(1.0, 0.26, 0.22), 1.5, 3.6, 0.2, 2)
	AudioManager.play_sfx(str(skill.sfx_cast), -3.0, 1.0, 0.02)
	for i in 2:
		VFXPoolManager.delayed_call(duration * (0.32 + 0.34 * float(i)), func() -> void:
			VFXPoolManager.spawn_flare(origin + dir * 0.35, Color(1.0, 0.35, 0.25), 1.5, 0.09, 3.6, 2, "glow")
			VFXPoolManager.emit_sparks(origin + dir * 0.4, Color(1.0, 0.5, 0.3), dir + Vector3.UP * 0.2, 0.18, 0.5))


static func _rail_fire(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var length := float(args.get("length", 19.0))
	var width := float(args.get("width", 1.5))
	var origin := center + dir * 1.15 + Vector3(0, 1.04, 0)
	var endp := origin + dir * length
	VFXPoolManager.tracer(origin, endp, accent, width, 0.34, 4, 7.0)
	VFXPoolManager.tracer(origin, endp, color, width * 0.46, 0.46, 3, 5.0)
	VFXPoolManager.tracer(origin, origin + dir * length * 1.02, Color.WHITE, width * 0.14, 0.25, 4, 7.0)
	VFXPoolManager.spawn_flare(origin, accent, 3.4, 0.28, 6.0, 4, "cross")
	VFXPoolManager.spawn_flare(origin + dir * 1.0, color, 4.6, 0.3, 4.0, 3, "glow")
	VFXPoolManager.flash_light(origin + dir * 2.0, accent, 5.5, 8.0, 0.3, 4)
	VFXPoolManager.shockwave(Vector3(origin.x, 0.04, origin.z), color, 3.2, 0.32, 3)
	VFXPoolManager.shockwave(Vector3(endp.x, 0.04, endp.z), accent, 2.2, 0.28, 2)
	for i in 6:
		var p := origin + dir * (2.5 + float(i) * 2.6)
		VFXPoolManager.delayed_call(0.035 * float(i) + 0.015, func() -> void:
			VFXPoolManager.spawn_flare(p, accent, 1.3, 0.24, 3.5, 2, "glow")
			VFXPoolManager.emit_sparks(p, accent, Vector3.UP, 0.4, 1.25))
	PostProcessDirector.request_heat(0.32, 0.34, 3)


static func _muzzle(center: Vector3, dir: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var length := float(args.get("length", 1.0))
	var origin := center + dir * 1.12 + Vector3(0, 1.02, 0)
	VFXPoolManager.spawn_flare(origin, accent, 0.9 * length, 0.075, float(args.get("energy", 2.4)) * 1.45, 1, "cross")
	VFXPoolManager.flash_light(origin + dir * 0.35, color, float(args.get("energy", 2.4)) * 1.3, 4.5, 0.085, 1)
	VFXPoolManager.tracer(origin, origin + dir * (1.25 + length * 0.45), color, 0.12 * length, 0.06, 1, 4.6)
	VFXPoolManager.emit_sparks(origin, accent, dir + Vector3.UP * 0.15, 0.1, 0.6)
	var sfx_name := str(args.get("sfx", ""))
	if sfx_name != "":
		AudioManager.play_sfx(sfx_name, -2.5, float(args.get("pitch", 1.0)), 0.06)


static func _grenade_arc(ctx: Dictionary, args: Dictionary, skill: SkillData) -> void:
	var caster: Node3D = ctx["caster"]
	var start: Vector3 = caster.global_position + Vector3(0, 1.3, 0)
	var endp: Vector3 = ctx["aim"]
	var duration := float(args.get("duration", 0.4))
	var color: Color = ctx["color"]
	var accent: Color = ctx["accent"]
	AudioManager.play_sfx(str(skill.sfx_cast), -3.0, 1.0, 0.04)
	for i in 8:
		var u := float(i + 1) / 8.0
		var idx := i
		VFXPoolManager.delayed_call(duration * u, func() -> void:
			var p := start.lerp(endp, u) + Vector3(0, sin(u * PI) * 2.7, 0)
			VFXPoolManager.spawn_flare(p, accent, 0.72, 0.13, 2.7, 1, "glow")
			VFXPoolManager.tracer(p - Vector3(0, 0.1, 0), p, accent, 0.16, 0.11, 1, 3.0)
			if idx % 2 == 0:
				VFXPoolManager.emit_sparks(p, color, Vector3.UP, 0.085, 0.45))


static func _flare(center: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var duration := float(args.get("duration", 0.5))
	for i in 6:
		var idx := i
		VFXPoolManager.delayed_call(duration * float(i) / 6.0, func() -> void:
			var p := center + Vector3(0, 1.3 + float(idx) * 1.35, 0) + Vector3(sin(float(idx) * 1.2) * 0.25, 0, 0)
			VFXPoolManager.spawn_flare(p, accent, 1.35, 0.24, 4.0, 2, "glow")
			VFXPoolManager.tracer(p, p + Vector3(0, 1.8, 0), color, 0.13, 0.28, 2, 4.8)
			VFXPoolManager.flash_light(p, color, 2.0, 4.2, 0.14, 2)
			VFXPoolManager.emit_sparks(p, accent, Vector3.UP, 0.25, 1.1))
	VFXPoolManager.delayed_call(duration, func() -> void:
		var top := center + Vector3(0, 9.6, 0)
		VFXPoolManager.spawn_flare(top, accent.lerp(Color.WHITE, 0.4), 7.0, 0.5, 5.0, 3, "cross")
		VFXPoolManager.flash_light(top, color, 4.2, 9.0, 0.45, 3)
		VFXPoolManager.shockwave(top, accent, 3.6, 0.45, 3))


static func _ultimate_banner(ctx: Dictionary, args: Dictionary) -> void:
	CombatFeedbackManager.cinematic_banner.emit(str(args.get("title", "")), str(args.get("subtitle", "")), ctx["color"])
	var rig := _camera(ctx)
	if rig != null:
		rig.pulse_fov(3.3, 0.62, 4)
		rig.add_shake(0.18)
	AudioManager.play_sfx("cast_charge", -7.0, 0.82)
	PostProcessDirector.request_radial_blur(0.42, 0.42, 2)
	var c: Vector3 = ctx["caster"].global_position
	VFXPoolManager.shockwave(Vector3(c.x, 0.04, c.z), ctx["accent"], 4.6, 0.55, 2)
	VFXPoolManager.flash_light(c + Vector3(0, 1.0, 0), ctx["color"], 3.4, 6.5, 0.55, 3)
	VFXPoolManager.emit_particles("mote", c + Vector3(0, 1.0, 0), ctx["accent"], Vector3.UP, 0.7, 1.3, 1.0)


static func _meteor_leap_fx(center: Vector3, color: Color, accent: Color, args: Dictionary) -> void:
	var duration := float(args.get("duration", 0.82))
	for i in 5:
		var idx := i
		VFXPoolManager.delayed_call(duration * float(i) / 5.0, func() -> void:
			var p := center + Vector3(0, 0.15 + float(idx) * 0.5, 0)
			VFXPoolManager.spawn_flare(p, accent if idx % 2 == 0 else color, 1.8 + float(idx) * 0.35, 0.2, 2.6, 2, "glow")
			VFXPoolManager.emit_particles("mote", p, accent, Vector3.UP, 0.25, 0.8, 0.8)
			VFXPoolManager.shockwave(Vector3(center.x, 0.04, center.z), color, 1.2 + float(idx) * 0.65, 0.3, 1))


# ─── High-tier skill FX (8–12) ────────────────────────────────────────────────
static func _star_rift(ctx: Dictionary, args: Dictionary) -> void:
	## Three (or more) angled sword-rifts slicing forward along the facing line.
	var caster: Node3D = ctx["caster"]
	var dir: Vector3 = ctx["dir"]
	var color: Color = ctx["color"]
	var accent: Color = ctx["accent"]
	var center: Vector3 = caster.global_position
	var count := int(args.get("count", 3))
	var length := float(args.get("length", 11.0))
	var duration := float(args.get("duration", 0.52))
	var spread := float(args.get("spread", 10.0))
	for i in count:
		var idx := i
		var angle := deg_to_rad((float(i) - float(count - 1) * 0.5) * spread)
		var d := dir.rotated(Vector3.UP, angle)
		var start := center + dir * 1.2 + Vector3(0.0, 0.97, 0.0)
		var endp := center + d * length + Vector3(0.0, 0.35, 0.0)
		var p_mid := center + d * (length * 0.58) + Vector3(0.0, 0.2, 0.0)
		VFXPoolManager.delayed_call(duration * float(i) / float(maxi(count, 1)), func() -> void:
			VFXPoolManager.tracer(start, endp, accent.lerp(Color.WHITE, 0.28), 0.44, 0.46, 4, 7.0)
			VFXPoolManager.tracer(start, endp, color, 1.05, 0.38, 2, 2.2)
			VFXPoolManager.slash_arc(center, d, length * 0.62, 1.05, 118.0, accent, color,
				-0.48 + float(idx) * 0.32, idx % 2 == 0, 0.36, 0.98, 2)
			VFXPoolManager.spawn_flare(p_mid + Vector3(0, 0.4, 0), accent, 2.3, 0.28, 4.2, 3, "cross")
			VFXPoolManager.shockwave(Vector3(p_mid.x, 0.05, p_mid.z), color, 2.5, 0.32, 2)
			VFXPoolManager.flash_light(p_mid + Vector3(0, 0.8, 0), color, 3.2, 5.6, 0.22, 2)
			VFXPoolManager.emit_sparks(p_mid + Vector3(0, 0.3, 0), accent, d + Vector3.UP * 0.25, 0.55, 1.2)
			DecalManager.spawn("slash", Vector3(p_mid.x, 0.0, p_mid.z), atan2(d.x, -d.z) + 0.5,
				5.2, color, 3, 9.5, 1.6, 4.4)
		)
	VFXPoolManager.emit_motes(center + dir * 3.0 + Vector3(0, 1.0, 0), accent, 0.45)


static func _sky_barrage(ctx: Dictionary, args: Dictionary) -> void:
	## Vertical sky-beams / fire columns raking the arena (or around the facing
	## anchor). Purely presentational; any damaging areas carry their own
	## authoritative telegraphs.
	var caster: Node3D = ctx["caster"]
	var dir: Vector3 = ctx["dir"]
	var color: Color = ctx["color"]
	var accent: Color = ctx["accent"]
	var count := int(args.get("count", 7))
	var duration := float(args.get("duration", 1.0))
	var intensity := float(args.get("intensity", 1.0))
	var mode := str(args.get("mode", "arena"))
	var base: Vector3 = ctx["aim"]
	for i in count:
		var idx := i
		var p := Vector3.ZERO
		if mode == "front":
			var right := Vector3(dir.z, 0.0, -dir.x)
			p = base + dir * randf_range(-3.0, 4.5) + right * randf_range(-4.5, 4.5)
		else:
			p = Vector3(randf_range(-10.4, 10.4), 0.0, randf_range(-6.4, 6.4))
		p.x = clampf(p.x, -GameConstants.ROOM_HALF_EXTENTS.x + 0.8, GameConstants.ROOM_HALF_EXTENTS.x - 0.8)
		p.z = clampf(p.z, -GameConstants.ROOM_HALF_EXTENTS.y + 0.8, GameConstants.ROOM_HALF_EXTENTS.y - 0.8)
		var t := duration * (float(i) + 0.5) / float(maxi(count, 1))
		VFXPoolManager.delayed_call(t, func() -> void:
			var top := Vector3(p.x, 12.5, p.z)
			var bottom := Vector3(p.x, 0.25, p.z)
			var w := 0.56 * intensity
			VFXPoolManager.tracer(top, bottom, accent.lerp(Color.WHITE, 0.3), w, 0.30, 4, 6.8)
			VFXPoolManager.tracer(top, bottom, color, w * 2.4, 0.36, 2, 2.2)
			VFXPoolManager.tracer(top, bottom, Color.WHITE, w * 0.32, 0.24, 4, 7.2)
			VFXPoolManager.spawn_flare(bottom + Vector3(0, 0.35, 0), accent, 2.5 * intensity, 0.26, 4.4, 3, "cross")
			VFXPoolManager.flash_light(bottom + Vector3(0, 0.8, 0), color, 4.2 * intensity, 7.2, 0.26, 3)
			VFXPoolManager.shockwave(Vector3(p.x, 0.05, p.z), accent, 3.4 * intensity, 0.36, 3, 0.95)
			VFXPoolManager.shockwave(Vector3(p.x, 0.04, p.z), color, 2.1 * intensity, 0.26, 2, 0.8)
			VFXPoolManager.emit_sparks(bottom, accent, Vector3.UP, 0.9 * intensity, 1.25)
			VFXPoolManager.emit_rocks(Vector3(p.x, 0.1, p.z), Vector3.UP, color, 5, 0.85)
			VFXPoolManager.emit_smoke(bottom + Vector3(0, 0.5, 0), Color(0.18, 0.19, 0.24), 0.45, 0.75)
			DecalManager.spawn("scorch", Vector3(p.x, 0.0, p.z), randf() * TAU, 2.6, color, 2, 10.0, 1.0, 4.2)
			if idx % 2 == 0:
				AudioManager.play_sfx("explosion", -7.5, randf_range(0.86, 1.08), 0.035)
		)


static func _screen_ultimate(ctx: Dictionary, args: Dictionary) -> void:
	## 终式全屏 presentation: screen-space energy sigil + arena-wide 3D
	## punctuation. Damage is still decided only by AttackResolver hit windows.
	var style := str(args.get("style", "sword"))
	var duration := float(args.get("duration", 2.2))
	var color: Color = ctx["color"]
	var accent: Color = ctx["accent"]
	var caster: Node3D = ctx["caster"]
	var center: Vector3 = caster.global_position
	var dir: Vector3 = ctx["dir"]
	PostProcessDirector.request_ultimate_visual(style, color, duration)
	var rig := _camera(ctx)
	if rig != null:
		rig.pulse_fov(4.8, duration * 0.72, 4)
		rig.add_shake(0.26)
	_sky_barrage(ctx, {"count": 7 if style != "fist" else 5, "mode": "arena",
		"duration": duration * 0.68, "intensity": 0.92 if style != "fist" else 0.85})
	match style:
		"gun":
			for i in 3:
				var idx := i
				VFXPoolManager.delayed_call(duration * (0.22 + 0.17 * float(i)), func() -> void:
					VFXPoolManager.shockwave(Vector3(center.x, 0.04, center.z), accent if idx % 2 == 0 else color,
						7.0 + float(idx) * 3.0, 0.52, 4, 0.95)
					VFXPoolManager.spawn_flare(Vector3(center.x, 2.2 + float(idx) * 1.4, center.z), accent,
						5.0 + float(idx) * 1.4, 0.42, 4.2, 4, "cross")
					VFXPoolManager.emit_motes(Vector3(center.x, 1.0, center.z), color, 0.6)
				)
		"fist":
			for i in 4:
				var idx := i
				VFXPoolManager.delayed_call(duration * (0.15 + 0.16 * float(i)), func() -> void:
					var r := 5.0 + float(idx) * 2.2
					VFXPoolManager.shockwave(Vector3(center.x, 0.05, center.z), accent if idx % 2 == 0 else color, r, 0.5, 4, 0.95)
					for k in 6:
						var ang := float(k) / 6.0 * TAU + float(idx) * 0.4
						var p := center + Vector3(cos(ang), 0.0, sin(ang)) * r * 0.78
						VFXPoolManager.spawn_flare(Vector3(p.x, 0.6, p.z), color.lerp(accent, 0.4), 2.2, 0.34, 3.8, 3, "glow")
					VFXPoolManager.emit_rocks(Vector3(center.x, 0.2, center.z), Vector3.UP, color, 10, 1.3)
					VFXPoolManager.emit_embers(Vector3(center.x, 0.4, center.z), accent, 0.8)
				)
		_:
			for i in 7:
				var idx := i
				var d := dir.rotated(Vector3.UP, float(i) * 0.93 + randf_range(-0.16, 0.16))
				VFXPoolManager.delayed_call(duration * (0.10 + 0.095 * float(i)), func() -> void:
					VFXPoolManager.slash_arc(center, d, 9.5 + float(idx % 3) * 1.7, 1.35, 220.0,
						accent, color, randf_range(-0.55, 0.55), idx % 2 == 0, 0.4, 1.0, 3)
					VFXPoolManager.shockwave(Vector3(center.x, 0.05, center.z), color, 7.0 + float(idx) * 1.2, 0.4, 3, 0.7)
					VFXPoolManager.emit_sparks(center + d * 4.0 + Vector3(0, 1.0, 0), accent, d + Vector3.UP * 0.3, 0.85, 1.3)
				)
	# Final punctuation roughly aligned with the finisher hit window (1.72s).
	VFXPoolManager.delayed_call(duration * 0.74, func() -> void:
		VFXPoolManager.shockwave(Vector3(center.x, 0.06, center.z), Color.WHITE, 11.0, 0.62, 5, 0.9)
		VFXPoolManager.shockwave(Vector3(center.x, 0.04, center.z), accent, 8.0, 0.5, 4, 0.85)
		VFXPoolManager.spawn_flare(Vector3(center.x, 1.2, center.z), accent.lerp(Color.WHITE, 0.45), 7.0, 0.46, 5.0, 5, "cross")
		VFXPoolManager.flash_light(Vector3(center.x, 1.5, center.z), color, 6.0, 11.0, 0.42, 5)
		VFXPoolManager.emit_motes(Vector3(center.x, 1.2, center.z), accent, 0.9)
	)


# ─── Impact / detonation FX (called once per area or projectile) ─────────────
static func play_hit_fx(fx_name: String, ctx: Dictionary, center: Vector3, hit_def: Dictionary) -> void:
	var color: Color = ctx["color"]
	var accent: Color = ctx["accent"]
	var dir: Vector3 = ctx["dir"]
	var radius := float(hit_def.get("radius", hit_def.get("eff_radius", 3.0)))
	match fx_name:
		"rift":
			VFXPoolManager.emit_explosion(center, color, accent, radius * 1.05, true, 3)
			for k in 3:
				VFXPoolManager.slash_arc(center, dir.rotated(Vector3.UP, float(k) * 1.1 - 1.1), radius * 1.5, 0.8, 135.0,
					accent, color, (-0.9 + float(k) * 0.8) * 0.7, k % 2 == 0, 0.32, 0.9, 2)
			VFXPoolManager.tracer(center, center + Vector3(0, 4.6, 0), accent, 0.32, 0.32, 2, 4.4)
			PostProcessDirector.request_heat(0.35, 0.3, 3)
		"sword_strike":
			VFXPoolManager.tracer(center + Vector3(0, 7.2, 0), center + Vector3(0, 0.2, 0), accent, 0.26, 0.24, 3, 5.0)
			VFXPoolManager.tracer(center + Vector3(0.15, 7.2, 0), center + Vector3(0.15, 0.2, 0), color, 0.7, 0.2, 1, 1.4)
			VFXPoolManager.spawn_flare(center + Vector3(0, 0.45, 0), accent, 2.1, 0.24, 4.5, 3, "cross")
			VFXPoolManager.shockwave(Vector3(center.x, 0.05, center.z), color, radius * 1.15, 0.28, 2)
			VFXPoolManager.flash_light(center + Vector3(0, 1.0, 0), color, 3.2, 5.0, 0.2, 2)
			VFXPoolManager.emit_sparks(center + Vector3(0, 0.4, 0), accent, Vector3.UP, 0.65, 1.1)
			AudioManager.play_sfx("skill_sword_wave", -4.5, randf_range(0.94, 1.08), 0.03)
		"great_sword":
			VFXPoolManager.tracer(center + Vector3(0, 15.0, 0), center + Vector3(0, 0.2, 0), accent, 0.95, 0.44, 5, 7.0)
			VFXPoolManager.tracer(center + Vector3(0, 15.0, 0), center + Vector3(0, 0.2, 0), color, 2.05, 0.34, 3, 2.2)
			VFXPoolManager.tracer(center + Vector3(0, 15.0, 0), center + Vector3(0, 0.2, 0), Color.WHITE, 0.24, 0.5, 5, 6.0)
			VFXPoolManager.emit_explosion(center, color, accent, radius * 1.02, true, 4)
			VFXPoolManager.delayed_call(0.07, func() -> void:
				VFXPoolManager.emit_explosion(center + Vector3(randf_range(-1.4, 1.4), 0.0, randf_range(-1.4, 1.4)), accent, color, radius * 0.65, true, 3))
			for k in 4:
				VFXPoolManager.shockwave(Vector3(center.x, 0.05 + float(k) * 0.01, center.z), accent if k % 2 == 0 else color,
					radius * (0.75 + 0.42 * float(k)), 0.42 + 0.1 * float(k), 3, 0.9)
			VFXPoolManager.emit_particles("mote", center + Vector3(0, 1.0, 0), accent, Vector3.UP, 1.2, 1.8, 1.4)
			PostProcessDirector.request_heat(0.55, 0.55, 4)
		"meteor":
			VFXPoolManager.tracer(center + Vector3(4.0, 16.0, 4.0), center + Vector3(0, 0.15, 0), accent, 1.55, 0.46, 5, 6.5)
			VFXPoolManager.tracer(center + Vector3(4.0, 16.0, 4.0), center + Vector3(0, 0.15, 0), color, 3.6, 0.36, 3, 2.1)
			VFXPoolManager.emit_explosion(center, color, accent, radius * 1.08, true, 4)
			for k in 3:
				VFXPoolManager.shockwave(Vector3(center.x, 0.05 + float(k) * 0.01, center.z), accent if k % 2 == 0 else color,
					radius * (0.74 + 0.4 * float(k)), 0.4 + 0.1 * float(k), 3, 0.9)
			VFXPoolManager.emit_rocks(Vector3(center.x, 0.15, center.z), Vector3.UP, color, 24, 1.6)
			VFXPoolManager.emit_particles("spark", center + Vector3(0, 0.6, 0), accent, Vector3.UP, 2.4, 1.9, 1.35, 88.0, 0.8)
			VFXPoolManager.emit_particles("mote", center + Vector3(0, 1.0, 0), accent, Vector3.UP, 1.3, 2.0, 1.5)
			PostProcessDirector.request_heat(0.6, 0.5, 4)
			PostProcessDirector.request_radial_blur(0.55, 0.3, 3)
		"explosion":
			VFXPoolManager.emit_explosion(center, color, accent, radius, false, 2)
		"explosion_small":
			VFXPoolManager.emit_explosion(center, color, accent, radius, false, 2)
		"explosion_big":
			VFXPoolManager.emit_explosion(center, color, accent, radius, true, 4)
			VFXPoolManager.tracer(center + Vector3(0, 16, 0), center + Vector3(0, 0.2, 0), accent, 1.1, 0.32, 4, 5.4)
			VFXPoolManager.tracer(center + Vector3(0, 16, 0), center + Vector3(0, 0.2, 0), color, 2.8, 0.28, 2, 1.9)
			VFXPoolManager.delayed_call(0.08, func() -> void:
				VFXPoolManager.emit_explosion(center + Vector3(randf_range(-1.8, 1.8), 0, randf_range(-1.5, 1.5)), color, accent, radius * 0.62, false, 3))
			VFXPoolManager.delayed_call(0.17, func() -> void:
				VFXPoolManager.emit_explosion(center + Vector3(randf_range(-2.3, 2.3), 0, randf_range(-1.8, 1.8)), accent, color, radius * 0.5, false, 3))
			PostProcessDirector.request_heat(0.5, 0.45, 4)
		"lava_burst":
			VFXPoolManager.emit_explosion(center, color, accent, maxf(radius, 2.0), false, 1)
			VFXPoolManager.spawn_flare(center + Vector3(0, 0.6, 0), accent, 2.9, 0.26, 4.5, 2, "glow")
			DecalManager.spawn("scorch", Vector3(center.x, 0, center.z), randf() * TAU, 1.8, color, 1, 6.5, 1.0, 2.2)
		"shock_after":
			var r := float(hit_def.get("radius", 3.0))
			VFXPoolManager.shockwave(Vector3(center.x, 0.04, center.z), accent.lerp(Color.WHITE, 0.3), r, 0.36, 3, 1.0)
			VFXPoolManager.shockwave(Vector3(center.x, 0.05, center.z), color, r * 0.72, 0.3, 2, 0.8)
			VFXPoolManager.spawn_flare(center + Vector3(0, 0.55, 0), accent, 2.35, 0.26, 4.2, 2, "cross")
			VFXPoolManager.emit_sparks(center + Vector3(0, 0.35, 0), accent, Vector3.UP, 0.8, 1.1)
			VFXPoolManager.emit_dust(Vector3(center.x, 0.08, center.z), Color(0.46, 0.38, 0.42), 0.55)
			VFXPoolManager.flash_light(center + Vector3(0, 0.7, 0), color, 3.0, 4.6, 0.24, 2)
			AudioManager.play_sfx("airburst", -5.0, 1.12)
		"rail":
			pass
		_:
			if fx_name != "":
				VFXPoolManager.emit_explosion(center, color, accent, radius, false, 2)
