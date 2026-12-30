class_name DriveMap
extends RefCounted
## Road maps for OPEN DRIVE: the open two-lane road, a crowded highway with a
## second lane and faster traffic, and an unpaved dirt road. A map changes the
## road width, the deck surface, lane markings and the traffic density; the
## region still picks biomes and palettes on top of it.

const ORDER: Array[String] = ["open", "highway", "dirt"]
const DEFAULT_ID: String = "open"

const PROFILES: Dictionary = {
	"open": {
		"road_half": 3.6,
		"surface": "asphalt",
		"lines": true,
		"traffic": 4,
		"cruise": 10.5,
		"cruise_highway": 18.5,
		"traffic_highway": 12,
		"lanes": 1,
		"highway_lanes": 2,
		"lane_width": 3.4,
		"highway_stretch": true,
	},
	"highway": {
		"road_half": 6.4,
		"surface": "asphalt",
		"lines": true,
		"traffic": 14,
		"cruise": 18.5,
		"lanes": 2,
		"lane_width": 3.3,
		"highway_always": true,
		"police_traffic": true,
	},
	"dirt": {
		"road_half": 3.3,
		"surface": "dirt",
		"lines": false,
		"traffic": 2,
		"cruise": 9.0,
		"lanes": 1,
		"lane_width": 3.1,
	},
}


static func has(id: String) -> bool:
	return PROFILES.has(id)


static func resolve(id: String) -> String:
	var wanted: String = id.strip_edges().to_lower()
	return wanted if PROFILES.has(wanted) else DEFAULT_ID


static func ids() -> Array[String]:
	return ORDER.duplicate()


static func profile(id: String) -> Dictionary:
	return (PROFILES[resolve(id)] as Dictionary).duplicate(true)


## True when the CLI asked for an explicit map (--map=<id>).
static func cli_override() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			return resolve(arg.substr(6))
	return ""
