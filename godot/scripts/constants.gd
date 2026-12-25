class_name CaveConstants
extends RefCounted

## Shared constants, enums, palette, and Turkish display labels for DERİN KUYU (Godot 4).

const VIEW_W: int = 384
const VIEW_H: int = 216
const TILE_SIZE: int = 16
const MAP_COLS: int = 120
const MAP_ROWS: int = 96

const GRAVITY: float = 460.0
const MAX_FALL_SPEED: float = 310.0
const SAFE_FALL_SPEED: float = 225.0
const WALK_SPEED: float = 62.0
const CRAWL_SPEED: float = 34.0
const JUMP_SPEED: float = -168.0
const RAPPEL_SPEED: float = 58.0
const RAPPEL_FAST_SPEED: float = 112.0
const FROG_CLIMB_SPEED: float = 44.0
const FROG_PUMP_BOOST: float = 34.0
const TRAVERSE_SPEED: float = 48.0
const BOAT_SPEED: float = 54.0
const SWING_FORCE: float = 130.0

const PLAYER_W: float = 10.0
const PLAYER_H: float = 15.0
const PLAYER_CRAWL_H: float = 8.0
const METERS_PER_TILE: float = 2.5

enum Tile {
	EMPTY = 0,
	ROCK = 1,
	FLOWSTONE = 2,
	RUB_ROCK = 3,
	WATER = 4,
	WATERFALL = 5,
	STALACTITE = 6,
	STALAGMITE = 7,
	CRYSTAL = 8,
	BIVOUAC = 9,
	ENTRANCE_LIGHT = 10,
}

const ANCHOR_Y_HANG: String = "y_hang"
const ANCHOR_REBELAY: String = "rebelay"
const ANCHOR_DEVIATION: String = "deviation"
const ANCHOR_KNOT: String = "knot"
const ANCHOR_BOTTOM_END: String = "bottom_end"
const ANCHOR_TRAVERSE_BOLT: String = "traverse_bolt"
const ANCHOR_TRAVERSE_END: String = "traverse_end"

const STATE_GROUND: String = "GROUND"
const STATE_CRAWL: String = "CRAWL"
const STATE_RAPPEL_STOP: String = "RAPPEL_STOP"
const STATE_ASCEND_FROG: String = "ASCEND_FROG"
const STATE_TRAVERSE: String = "TRAVERSE"
const STATE_BOAT: String = "BOAT"
const STATE_MANEUVER: String = "MANEUVER"
const STATE_FALLING: String = "FALLING"

const LAMP_LOW: String = "LOW"
const LAMP_HIGH: String = "HIGH"
const LAMP_SPOT: String = "SPOT"
const LAMP_OFF: String = "OFF"

const STATE_LABELS: Dictionary = {
	"GROUND": "Yürüyüş",
	"CRAWL": "Sürünme (Dar Geçit)",
	"RAPPEL_STOP": "SRT İniş (Desandör)",
	"ASCEND_FROG": "SRT Tırmanış (Cumar)",
	"TRAVERSE": "Takılgeç (Yatay Hat)",
	"BOAT": "Bot (Sulu Geçiş)",
	"MANEUVER": "SRT İstasyon Geçişi",
	"FALLING": "Serbest Düşüş!",
}

const LAMP_LABELS: Dictionary = {
	"LOW": "Düşük",
	"HIGH": "Yüksek",
	"SPOT": "Uzak Spot",
	"OFF": "Kapalı",
}

const ANCHOR_LABELS: Dictionary = {
	"y_hang": "Y-Belay (Kuyu Başı)",
	"rebelay": "Ara İstasyon (Rebelay)",
	"deviation": "Yönlendirici (Deviation)",
	"knot": "İp Düğümü (Kelebek Düğüm)",
	"bottom_end": "İp Sonu Düğümü",
	"traverse_bolt": "Takılgeç Ara Spiti (Loop)",
	"traverse_end": "Takılgeç Ucu",
}

const PALETTE: Dictionary = {
	"bgDark": Color("#06080d"),
	"bgCaveFar": Color("#0d1320"),
	"bgCaveMid": Color("#151e30"),
	"rockBase": Color("#3a4254"),
	"rockDark": Color("#232836"),
	"rockLight": Color("#58637a"),
	"rockEdge": Color("#6e7b94"),
	"flowDark": Color("#5c4328"),
	"flowMid": Color("#8f693e"),
	"flowLight": Color("#cfa263"),
	"rubEdge": Color("#9e5454"),
	"waterDeep": Color("#10354a"),
	"waterTop": Color("#2a85a8"),
	"waterFoam": Color("#84e3f2"),
	"crystalDark": Color("#1c6d7a"),
	"crystalGlow": Color("#4de1d6"),
	"crystalHi": Color("#c4fff9"),
	"ropeMain": Color("#e8e2c5"),
	"ropeShadow": Color("#9e977b"),
	"ropeFray": Color("#d9534f"),
	"suitRed": Color("#d9483b"),
	"suitDark": Color("#8c2922"),
	"helmetYellow": Color("#f5c242"),
	"helmetShade": Color("#b8821d"),
	"harnessBlack": Color("#1c2029"),
	"gearCyan": Color("#4de1d6"),
	"gearOrange": Color("#f2873f"),
}
