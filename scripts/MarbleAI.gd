extends RefCounted
class_name MarbleAI

const MARBLE_R := 0.58
const SIM_DT := 0.038
const SIM_STEPS := 96
const WALL_BOUNCE := 0.81
# Imperfección humana de la IA
const AIM_SIGMA := 0.045      # rad, error normal de puntería
const POWER_SIGMA := 0.08     # error relativo de fuerza
const FUMBLE_CHANCE := 0.12   # tiros que "se le van"
const FUMBLE_SIGMA := 0.13
const BANK_PENALTY := 22.0    # castiga carambolas de barda: un humano rara vez las calcula


static func _sum_weights(w: Array, n: int) -> float:
	var t := 0.0
	for i in range(n):
		t += float(w[i])
	return t


static func _speed_to_reach_distance(dist: float) -> float:
	# Calibrated inverse of d_stop(v) under linear_damp=0.48 + rolling_decel=3.5
	var d := maxf(dist, 0.3)
	return clampf(sqrt(2.0 * 4.2 * d) + 0.24 * d, 4.8, 35.0)


static func compute_shot_velocity(
	shooter: Marble,
	all_marbles: Array[Marble],
	arena: Arena,
	is_opening_throw: bool
) -> Vector3:
	var start_xz := Vector2(shooter.global_position.x, shooter.global_position.z)
	if is_opening_throw:
		# Opening throw hops over the South border wall and lands ~2.2m inside the court
		start_xz = Vector2(shooter.global_position.x, arena.half_length - 1.4)

	var candidates := _generate_candidate_velocities(shooter, start_xz, all_marbles, arena, is_opening_throw)

	# Puntúa todos los candidatos y no siempre elige el mejor: un humano duda y se equivoca
	var scored: Array = []
	for cand_v in candidates:
		scored.append([_simulate_and_score(shooter, start_xz, cand_v, all_marbles, arena, is_opening_throw), cand_v])
	scored.sort_custom(func(a, b): return a[0] > b[0])

	var best_vel := Vector2(0.0, -16.0)
	if not scored.is_empty():
		var best_score: float = scored[0][0]
		var pool: Array = []
		for item in scored:
			if pool.size() >= 4 or float(item[0]) < best_score - 45.0:
				break
			pool.append(item)
		var weights := [0.55, 0.25, 0.13, 0.07]
		var roll := randf() * _sum_weights(weights, pool.size())
		var pick := 0
		for i in range(pool.size()):
			roll -= weights[i]
			if roll <= 0.0:
				pick = i
				break
		best_vel = pool[pick][1]

	# Pulso humano: error de ángulo y de fuerza; de vez en cuando un tiro se le va
	var ang_sigma := AIM_SIGMA
	var pow_sigma := POWER_SIGMA
	if randf() < FUMBLE_CHANCE:
		ang_sigma = FUMBLE_SIGMA
		pow_sigma = POWER_SIGMA * 2.0
	var final_dir := best_vel.normalized().rotated(clampf(randfn(0.0, ang_sigma), -0.35, 0.35))
	var final_spd := best_vel.length() * clampf(1.0 + randfn(0.0, pow_sigma), 0.7, 1.3)
	if is_opening_throw:
		# Account for 0.78x throw scaling in Main._execute_launch_velocity + initial hop landing
		final_spd = clampf(final_spd / 0.78, 10.5, 31.0)

	return Vector3(final_dir.x * final_spd, 0.0, final_dir.y * final_spd)


static func _generate_candidate_velocities(
	shooter: Marble,
	start_xz: Vector2,
	all_marbles: Array[Marble],
	arena: Arena,
	is_opening_throw: bool
) -> Array[Vector2]:
	var cands: Array[Vector2] = []
	var pit_xz := arena.pit_center
	var hw := arena.half_width - MARBLE_R
	var hl := arena.half_length - MARBLE_R

	# Collect primary tactical goals (Pozo if non-Matona, alive Rivals if Matona)
	var goals: Array[Dictionary] = []
	if shooter.is_matona and not is_opening_throw:
		for m in all_marbles:
			if is_instance_valid(m) and m != shooter and not m.is_eliminated:
				var m_pos := Vector2(m.global_position.x, m.global_position.z)
				goals.append({"pos": m_pos, "want_smash": true})
	else:
		goals.append({"pos": pit_xz, "want_smash": false})
		# Also consider hitting an existing Matona toward the Pozo or hitting rivals for Carambola
		for m in all_marbles:
			if is_instance_valid(m) and m != shooter and not m.is_eliminated:
				var m_pos := Vector2(m.global_position.x, m.global_position.z)
				goals.append({"pos": m_pos, "want_smash": true})

	for g in goals:
		var g_pos: Vector2 = g["pos"]
		var want_smash: bool = g["want_smash"]
		var to_g := g_pos - start_xz
		var dist := to_g.length()
		if dist < 0.25:
			continue
		var dir := to_g / dist

		if want_smash:
			var base_atk := clampf(15.5 + dist * 0.90, 16.0, 32.0)
			# Direct + left/right skirting offsets to thread around rocks & hit Carambola cut angles!
			for ang_off: float in [0.0, -0.10, 0.10, -0.22, 0.22, -0.36, 0.36]:
				var d_rot := dir.rotated(ang_off)
				if not is_opening_throw or d_rot.y < -0.25:
					cands.append(d_rot * base_atk)
					cands.append(d_rot * minf(base_atk * 1.25, 36.0))
		else:
			# Calibrated Pozo settle speed + extra power option if crossing Mud!
			var settle_spd := _speed_to_reach_distance(maxf(dist - 0.25, 0.3))
			for spd_mult: float in [0.92, 1.0, 1.12, 1.35]:
				for ang_off: float in [0.0, -0.09, 0.09, -0.20, 0.20]:
					var d_rot := dir.rotated(ang_off)
					if not is_opening_throw or d_rot.y < -0.25:
						cands.append(d_rot * clampf(settle_spd * spd_mult, 4.8, 35.0))

		# 1-Cushion Wall Bank Shots ("Rodear obstaculos rebotando en la barda")!
		# Mirror goal across Left, Right, North, and South walls (compensating WALL_BOUNCE)
		var wall_mirrors: Array[Vector2] = [
			Vector2(-hw - (g_pos.x + hw) / WALL_BOUNCE, g_pos.y), # Left wall bank
			Vector2( hw + (hw - g_pos.x) / WALL_BOUNCE, g_pos.y), # Right wall bank
			Vector2(g_pos.x, -hl - (g_pos.y + hl) / WALL_BOUNCE), # North wall bank
		]
		if not is_opening_throw:
			wall_mirrors.append(Vector2(g_pos.x, hl + (hl - g_pos.y) / WALL_BOUNCE)) # South wall bank

		for m_target: Vector2 in wall_mirrors:
			var bank_vec: Vector2 = m_target - start_xz
			var bank_dist: float = bank_vec.length()
			if bank_dist < 1.0:
				continue
			var bank_dir: Vector2 = bank_vec / bank_dist
			if is_opening_throw and bank_dir.y > -0.28:
				continue
			# Actual geometric path length is start->wall + wall->goal
			var real_path_len := start_xz.distance_to(g_pos) * 0.35 + bank_dist * 0.72
			if want_smash:
				var b_spd := clampf(_speed_to_reach_distance(real_path_len) * 1.25, 18.0, 36.0)
				cands.append(bank_dir * b_spd)
				for b_off: float in [-0.05, 0.05]:
					cands.append(bank_dir.rotated(b_off) * b_spd)
			else:
				var b_settle := _speed_to_reach_distance(real_path_len) * 1.08
				for b_mult: float in [0.92, 1.0, 1.10, 1.22]:
					for b_off: float in [-0.04, 0.0, 0.04]:
						cands.append(bank_dir.rotated(b_off) * clampf(b_settle * b_mult, 7.0, 35.0))

	# Obstacle Tangent Waypoints ("Esquivar pasando justo al lado de piedras/costales")
	for obs in arena.obstacle_descriptors:
		var o_pos: Vector2 = obs["pos"]
		var o_rad: float = obs["radius"]
		var o_type := String(obs["type"])
		var to_obs := o_pos - start_xz
		var d_obs := to_obs.length()
		if d_obs < 0.8:
			continue

		if o_type == "bumper":
			# Test intentional Corcholata Bumper trick/pinball bank shots!
			var hit_dir := to_obs / d_obs
			for b_ang: float in [-0.18, -0.09, 0.0, 0.09, 0.18]:
				var b_dir := hit_dir.rotated(b_ang)
				if not is_opening_throw or b_dir.y < -0.28:
					cands.append(b_dir * 16.5)
		else:
			# Skirt Left & Right around Rock / Brake Bag!
			var perp := Vector2(-to_obs.y, to_obs.x).normalized()
			var clear_off := o_rad + MARBLE_R + 0.52
			for side_sign: float in [-1.0, 1.0]:
				var wp: Vector2 = o_pos + perp * (side_sign * clear_off)
				var wp_dir: Vector2 = (wp - start_xz).normalized()
				if is_opening_throw and wp_dir.y > -0.28:
					continue
				var dist_goal := start_xz.distance_to(pit_xz)
				var spd := 22.0 if shooter.is_matona else clampf(sqrt(2.0 * 5.8 * dist_goal) * 1.04, 8.0, 28.0)
				cands.append(wp_dir * spd)

	# Candidate shots aimed directly at active Power-Ups (or slightly grazing toward center/rivals)
	for pu_obj in arena.active_powerups:
		if not is_instance_valid(pu_obj):
			continue
		var pu := pu_obj as PowerUp
		if pu == null or pu.is_consumed():
			continue
		var pu_xz := Vector2(pu.position.x, pu.position.z)
		var to_pu := pu_xz - start_xz
		var d_pu := to_pu.length()
		if d_pu < 0.25:
			continue
		var pu_dir := to_pu / d_pu
		if not is_opening_throw or pu_dir.y < -0.25:
			var p_spd := clampf(_speed_to_reach_distance(d_pu + 2.5), 11.0, 29.0)
			for ang_p: float in [0.0, -0.07, 0.07]:
				cands.append(pu_dir.rotated(ang_p) * p_spd)
			if pu.powerup_type == PowerUp.Type.FLAMA:
				var p_fast := clampf(_speed_to_reach_distance(d_pu + 8.0), 15.0, 31.0)
				for ang_p2: float in [0.0, -0.07, 0.07]:
					cands.append(pu_dir.rotated(ang_p2) * p_fast)

	# Exploratory safety fan so AI always has an escape route even if boxed in by 3 obstacles!
	var fan_count := 12
	for i in range(fan_count):
		var ang := -PI + (TAU * float(i)) / float(fan_count)
		var f_dir := Vector2(cos(ang), sin(ang))
		if is_opening_throw and f_dir.y > -0.28:
			continue
		cands.append(f_dir * 18.0)

	return cands


static func _simulate_and_score(
	shooter: Marble,
	start_xz: Vector2,
	init_vel: Vector2,
	all_marbles: Array[Marble],
	arena: Arena,
	is_opening_throw: bool
) -> float:
	var pos := start_xz
	var vel := init_vel
	var hw := arena.half_width - MARBLE_R
	var hl := arena.half_length - MARBLE_R
	var pit_c := arena.pit_center
	var pit_r := arena.pit_radius
	var mud_c := arena.mud_center
	var mud_r := arena.mud_radius

	# Snapshot rival marble positions & flags for fast rollout
	var rivals: Array[Dictionary] = []
	for m in all_marbles:
		if is_instance_valid(m) and m != shooter and not m.is_eliminated and m.visible:
			rivals.append({
				"id": m.get_instance_id(),
				"pos": Vector2(m.global_position.x, m.global_position.z),
				"has_shield": m.has_shield,
				"is_matona": m.is_matona,
				"left_pit": m.has_left_pit_since_matona,
			})

	# Snapshot active power-ups for fast trajectory evaluation
	var pu_list: Array[Dictionary] = []
	for pu_obj in arena.active_powerups:
		if is_instance_valid(pu_obj):
			var pu := pu_obj as PowerUp
			if pu != null and not pu.is_consumed():
				pu_list.append({
					"id": pu.get_instance_id(),
					"pos": Vector2(pu.position.x, pu.position.z),
					"type": pu.powerup_type,
				})

	var hit_rivals: Dictionary = {}
	var picked_pus: Dictionary = {}
	var powerup_bonus := 0.0
	var sim_is_matona := shooter.is_matona
	var hit_unshielded := false
	var hit_shielded := false
	var pushed_matona_to_pit := false
	var hit_brake_bag := false
	var max_hit_speed := 0.0
	var shooter_left_pit := shooter.has_left_pit_since_matona
	var min_dist_to_pit := 999.0
	var wall_hits := 0

	for _step in range(SIM_STEPS):
		var spd := vel.length()
		if spd < 0.40:
			vel = Vector2.ZERO
			break

		pos += vel * SIM_DT

		# Wall rebounds (WALL_BOUNCE matches Jolt 0.92 * 0.88)
		if pos.x < -hw or pos.x > hw or pos.y < -hl or pos.y > hl:
			wall_hits += 1
		if pos.x < -hw:
			pos.x = -hw
			vel.x = absf(vel.x) * WALL_BOUNCE
		elif pos.x > hw:
			pos.x = hw
			vel.x = -absf(vel.x) * WALL_BOUNCE

		if pos.y < -hl:
			pos.y = -hl
			vel.y = absf(vel.y) * WALL_BOUNCE
		elif pos.y > hl:
			pos.y = hl
			vel.y = -absf(vel.y) * WALL_BOUNCE

		# Obstacle collisions (Rocks, Brake Bags, Corcholata Bumpers)
		for obs in arena.obstacle_descriptors:
			var o_pos: Vector2 = obs["pos"]
			var min_sep: float = float(obs["radius"]) + MARBLE_R
			var diff := pos - o_pos
			var d_sq := diff.length_squared()
			if d_sq < min_sep * min_sep and d_sq > 0.0001:
				var d := sqrt(d_sq)
				var out_n := diff / d
				pos = o_pos + out_n * (min_sep + 0.02)
				var o_type := String(obs["type"])
				if o_type == "bumper":
					var refl := vel.bounce(out_n)
					if refl.dot(out_n) < 0.2:
						refl = out_n
					vel = refl.normalized() * clampf(maxf(vel.length() * 1.38, 14.0), 14.0, 31.0)
				elif o_type == "brake":
					hit_brake_bag = true
					vel = out_n * clampf(vel.length() * 0.28, 0.8, 5.5)
				else:
					vel = vel.bounce(out_n) * 0.78

		# Rival marble collisions & Carambola deflection!
		for rv in rivals:
			var rid: int = rv["id"]
			if hit_rivals.has(rid):
				continue
			var r_pos: Vector2 = rv["pos"]
			var to_rv := r_pos - pos
			var d_rv := to_rv.length()
			if d_rv < (MARBLE_R * 2.04) and d_rv > 0.001:
				hit_rivals[rid] = true
				var cur_spd := vel.length()
				max_hit_speed = maxf(max_hit_speed, cur_spd)
				if sim_is_matona:
					if not bool(rv["has_shield"]):
						hit_unshielded = true
					else:
						hit_shielded = true

				var n_hit := to_rv / d_rv
				if bool(rv["is_matona"]) and bool(rv["left_pit"]):
					var rv_to_pit := (pit_c - r_pos).normalized()
					if n_hit.dot(rv_to_pit) > 0.70 and r_pos.distance_to(pit_c) < 7.0:
						pushed_matona_to_pit = true

				# Approximate post-hit shooter deflection for 2nd-hit Carambola prediction!
				var align := clampf(vel.normalized().dot(n_hit), 0.0, 1.0)
				var v_t := vel - n_hit * vel.dot(n_hit)
				if align >= 0.92 and cur_spd >= 6.5:
					vel = v_t * 0.55 + n_hit * (cur_spd * 0.08)
				else:
					vel = v_t * 1.06

		# Power-Up pickup evaluation along trajectory
		for pu_d in pu_list:
			var pid: int = pu_d["id"]
			if picked_pus.has(pid):
				continue
			if pos.distance_to(pu_d["pos"]) < (MARBLE_R + 0.90):
				picked_pus[pid] = true
				var ptype: int = int(pu_d["type"])
				if ptype == PowerUp.Type.FLAMA:
					if not sim_is_matona:
						powerup_bonus += 178.0
						sim_is_matona = true
						shooter_left_pit = true
					else:
						powerup_bonus += 25.0
				elif ptype == PowerUp.Type.ESCUDO:
					powerup_bonus += 130.0 if not shooter.has_shield else 28.0
				else:
					powerup_bonus += 72.0

		# Pozo slope gravity & tracking
		var rel_pit := pos - pit_c
		var r_p := rel_pit.length()
		min_dist_to_pit = minf(min_dist_to_pit, r_p)
		if shooter.is_matona and not shooter_left_pit and r_p > pit_r * 1.18:
			shooter_left_pit = true

		if r_p < pit_r and r_p > 0.001:
			var r_dir := rel_pit / r_p
			var pull := 25.0 * sin(PI * (r_p / pit_r))
			vel -= r_dir * (pull * SIM_DT)
			if r_p < pit_r * 0.65:
				vel = vel.move_toward(Vector2.ZERO, 3.2 * SIM_DT)

		# Linear damping + Earth / Mud rolling resistance
		vel *= maxf(0.0, 1.0 - 0.48 * SIM_DT)
		var decel := 3.5
		if pos.distance_to(mud_c) < mud_r:
			decel += 16.5
		vel = vel.move_toward(Vector2.ZERO, decel * SIM_DT)

	var final_dist_pit := pos.distance_to(pit_c)
	var final_spd := vel.length()
	var settled_in_pit := (final_dist_pit <= 0.68 and final_spd <= 4.2)
	var carambola := (hit_rivals.size() >= 2)

	var score := powerup_bonus - float(wall_hits) * BANK_PENALTY

	if sim_is_matona and not is_opening_throw:
		# Matona AI: NEVER drown in the Pozo! Hunt 1HP rivals & Carambolas!
		if shooter_left_pit and (settled_in_pit or (final_dist_pit < pit_r * 0.95 and final_spd < 5.5)):
			return -1000.0
		if shooter_left_pit and min_dist_to_pit < pit_r * 0.85 and init_vel.length() < 22.0:
			score -= 80.0

		if hit_unshielded:
			score += 135.0 + max_hit_speed * 1.4
		elif hit_shielded:
			score += 80.0 + max_hit_speed * 1.1

		if carambola:
			score += 75.0 # Huge reward for earning +1 extra turn!

		if hit_brake_bag and hit_rivals.is_empty():
			score -= 35.0

		# Tie-breaker: end closer to nearest alive rival (preferring unshielded!)
		var nearest_d := 999.0
		for rv in rivals:
			var d := pos.distance_to(rv["pos"])
			if not bool(rv["has_shield"]):
				d *= 0.65
			nearest_d = minf(nearest_d, d)
		score += maxf(0.0, 32.0 - nearest_d)
	else:
		# Non-Matona AI: Capture the Pozo (around obstacles if needed!), snipe enemy Matona, or Carambola!
		if settled_in_pit:
			score += 190.0 - final_dist_pit * 30.0
		else:
			score += maxf(0.0, 72.0 - final_dist_pit * 4.2)
			if final_dist_pit < 1.45 and final_spd < 3.0:
				score += 28.0

		if pushed_matona_to_pit:
			score += 120.0

		# Carambola as non-Matona is only useful if we STILL end up closer to the Pozo!
		if not is_opening_throw and carambola and final_dist_pit < start_xz.distance_to(pit_c):
			score += 32.0

		if hit_brake_bag and not settled_in_pit:
			score -= 32.0

		# Avoid parking right next to an active enemy Matona if we didn't capture the Pozo!
		if not settled_in_pit:
			for rv in rivals:
				if bool(rv["is_matona"]):
					var dm := pos.distance_to(rv["pos"])
					if dm < 3.4:
						score -= (3.4 - dm) * 12.0

	return score
