class_name DriveRegion
extends RefCounted
## Region presets for OPEN DRIVE. A region only changes palettes and the
## suggested weather/atmosphere; geography, roads and props stay the same.

const ORDER: Array[String] = ["vale_sereno", "alta_montanha", "costa_dourada"]
const DEFAULT_ID: String = "vale_sereno"

const PROFILES: Dictionary = {
	"vale_sereno": {
		"grass_a": Color("6f9c4b"),
		"grass_b": Color("527f3e"),
		"dry": Color("9aa55c"),
		"sand": Color("cdbb8c"),
		"slope": Color("8f8877"),
		"high": Color("a3a085"),
		"pine_foliage": [Color("2f6b4a"), Color("3a7d52"), Color("2a5f43")],
		"oak_foliage": [Color("4e8d46"), Color("5c9b4d"), Color("6ba652")],
		"trunk": Color("6b4f37"),
		"rock": Color("8a8377"),
		"pine_ratio": 0.44,
		"walls": [Color("f0e4cd"), Color("e7cfa9"), Color("cfdcd2"), Color("e8c9b0"), Color("dbd3c1")],
		"roofs": [Color("b5533c"), Color("7d4b3a"), Color("5e6a6d"), Color("8f5a3c"), Color("4f5d52")],
		"shutters": [Color("5f7d6d"), Color("778a9c"), Color("8c6a4f"), Color("6b7f5a"), Color("9a6b55")],
		"stone": Color("a8a195"),
		"stone_dark": Color("8d877b"),
		"stone_light": Color("c6c0b2"),
		"wood": Color("7d6247"),
		"wood_dark": Color("5f4a36"),
		"wood_light": Color("a08158"),
		"trim": Color("f6efe0"),
		"brick": Color("9c6a52"),
		"default_atmosphere": "golden",
		"default_weather": "clear",
	},
	"alta_montanha": {
		"grass_a": Color("6c7f5e"),
		"grass_b": Color("4f6350"),
		"dry": Color("8b9377"),
		"sand": Color("a9a692"),
		"slope": Color("8b8d8c"),
		"high": Color("b9c0c6"),
		"pine_foliage": [Color("234d3c"), Color("2b5d49"), Color("1f4434")],
		"oak_foliage": [Color("3f6b4a"), Color("4a7a52"), Color("578a5b")],
		"trunk": Color("5b4531"),
		"rock": Color("93979c"),
		"pine_ratio": 0.74,
		"walls": [Color("eee9df"), Color("e2d6c0"), Color("d8d2c4"), Color("dcd6cc"), Color("e9e1d2")],
		"roofs": [Color("6e3c2e"), Color("59463a"), Color("4a4f52"), Color("5c4436"), Color("3f4a44")],
		"shutters": [Color("4d5f58"), Color("5a6470"), Color("6a5646"), Color("55604e"), Color("7c6a58")],
		"stone": Color("9a9791"),
		"stone_dark": Color("7f7c77"),
		"stone_light": Color("b9b6ad"),
		"wood": Color("6b5039"),
		"wood_dark": Color("4f3a29"),
		"wood_light": Color("8a6e4c"),
		"trim": Color("f1ece2"),
		"brick": Color("8d5f4c"),
		"default_atmosphere": "overcast",
		"default_weather": "snow",
	},
	"costa_dourada": {
		"grass_a": Color("b4a35b"),
		"grass_b": Color("8f8a4a"),
		"dry": Color("c2a864"),
		"sand": Color("e0cfa2"),
		"slope": Color("a3957b"),
		"high": Color("b5a98d"),
		"pine_foliage": [Color("3f6b46"), Color("4a7a4f"), Color("355c3d")],
		"oak_foliage": [Color("7d8a4c"), Color("93985a"), Color("a3a063")],
		"trunk": Color("6a513a"),
		"rock": Color("b0a68f"),
		"pine_ratio": 0.30,
		"walls": [Color("f7f1e6"), Color("f2e7d2"), Color("fbf4e8"), Color("efe1c8"), Color("f4ecdf")],
		"roofs": [Color("c25a34"), Color("d0673f"), Color("a94b2c"), Color("b85432"), Color("8f4126")],
		"shutters": [Color("4f7f96"), Color("5d8fa4"), Color("3f6d84"), Color("7a8f5e"), Color("96693f")],
		"stone": Color("c7b299"),
		"stone_dark": Color("ab9680"),
		"stone_light": Color("dccdb6"),
		"wood": Color("8a6744"),
		"wood_dark": Color("64482e"),
		"wood_light": Color("a8875c"),
		"trim": Color("fbf5e9"),
		"brick": Color("b0714f"),
		"default_atmosphere": "morning",
		"default_weather": "clear",
	},
}

const ALIASES: Dictionary = {
	"vale": "vale_sereno",
	"sereno": "vale_sereno",
	"vale sereno": "vale_sereno",
	"montanha": "alta_montanha",
	"alta montanha": "alta_montanha",
	"alpine": "alta_montanha",
	"costa": "costa_dourada",
	"dourada": "costa_dourada",
	"costa dourada": "costa_dourada",
	"coast": "costa_dourada",
}


static func ids() -> Array[String]:
	return ORDER.duplicate()


static func has(id: String) -> bool:
	return PROFILES.has(resolve(id))


## Maps an id or a loose name/alias to a canonical region id.
static func resolve(id: String) -> String:
	var key: String = id.strip_edges().to_lower()
	if PROFILES.has(key):
		return key
	if ALIASES.has(key):
		return ALIASES[key] as String
	var slug: String = key.replace("-", "_").replace(" ", "_")
	if PROFILES.has(slug):
		return slug
	return DEFAULT_ID


static func profile(id: String) -> Dictionary:
	return PROFILES[resolve(id)] as Dictionary


static func colors(id: String, key: String) -> Array[Color]:
	var result: Array[Color] = []
	var source: Array = profile(id).get(key, []) as Array
	for item: Color in source:
		result.append(item)
	return result


static func color(id: String, key: String) -> Color:
	return profile(id).get(key, Color.WHITE) as Color


static func float_value(id: String, key: String, fallback: float = 0.0) -> float:
	return float(profile(id).get(key, fallback))


static func default_atmosphere(id: String) -> String:
	return str(profile(id).get("default_atmosphere", "golden"))


static func default_weather(id: String) -> String:
	return str(profile(id).get("default_weather", "clear"))


## True when the CLI asked for an explicit region (--region=<id>).
static func cli_override() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--region="):
			return resolve(arg.substr(9))
	return ""
