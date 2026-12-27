class_name CrashMetrics
extends RefCounted
## Tunable, deterministic crash model. Speed is m/s, mass is kg, damage is $.

static func damage(speed: float, mass: float, frontal: float, rigidity: float, coefficient: float = 0.8) -> float:
	var safe_speed: float = maxf(speed, 0.0)
	var safe_mass: float = maxf(mass, 1.0) / 1000.0
	var angle_factor: float = lerpf(0.35, 1.0, clampf(frontal, 0.0, 1.0))
	return safe_speed * safe_speed * safe_mass * coefficient * angle_factor * maxf(rigidity, 0.1)


static func peak_g(delta_v: float, delta_time: float) -> float:
	if delta_time <= 0.0001:
		return 0.0
	return absf(delta_v) / delta_time / 9.81


static func intrusion(damage_value: float, mass: float) -> float:
	return clampf(damage_value / maxf(mass * 2.0, 1.0), 0.0, 1.5)


static func crush_depth(damage_value: float, mass: float) -> float:
	return clampf(damage_value / maxf(mass * 10.0, 1.0), 0.0, 0.85)


static func stars(intrusion_value: float, threshold: float = 0.22) -> int:
	return clampi(5 - floori(intrusion_value / maxf(threshold, 0.01)), 1, 5)


static func score(speed_kmh: float, damage_value: float, obstacles: int, ejected: bool) -> int:
	return int(damage_value + speed_kmh * 10.0 + float(obstacles) * 250.0 + (200.0 if ejected else 0.0))


static func reward(damage_value: float, obstacles: int, stars_value: int) -> int:
	if damage_value <= 0.0 and obstacles == 0:
		return 0
	return maxi(0, int(damage_value * 0.12) + obstacles * 100 + stars_value * 50)
