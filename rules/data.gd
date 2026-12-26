# All numbers of the valley: items, recipes, buildings, research. Same values as check/tree.json (tested).
extends RefCounted

const VERSION := "2"               # changes whenever an old replay would end differently
const CODE := "CST2."              # first letters of the replay codes, goes with VERSION
const STEPS := 30                     # fixed steps per second
const TILE := 240                     # belt units per tile
const SPACING := 60                   # shortest distance between two items on a lane

const NONE := 0
const IRON_SAND := 1
const BLACK_SAND := 2
const COPPER_ORE := 3
const QUARTZ := 4
const BAMBOO := 5
const SAP := 6
const SALVAGE := 7
const CHARCOAL := 8
const LACQUER := 9
const JEWEL_STEEL := 10
const COPPER_BAR := 11
const TITAN_PLATE := 12
const COPPER_WIRE := 13
const LENS := 14
const SEAL := 15
const CELL := 16
const IRON_SCROLL := 17
const CLOUD_SCROLL := 18
const ARROWS := 19
const KIT := 20
const BREAKER := 21
const ROCKET := 22
const LANTERN := 23
const ITEMS := 24

const ITEM_ID: Array[String] = ["", "iron_sand", "black_sand", "copper_ore", "quartz", "bamboo", "sap", "salvage", "charcoal", "lacquer", "jewel_steel", "copper_bar",
	"titan_plate", "copper_wire", "lens", "seal", "cell", "iron_scroll", "cloud_scroll", "arrows", "kit", "breaker", "rocket", "lantern"]
const ITEM_NAME: Array[String] = ["Nothing", "Iron sand", "Black sand", "Copper ore", "Quartz", "Bamboo", "Lacquer sap", "War salvage", "Charcoal", "Lacquer", "Jewel steel", "Copper bar",
	"Black titanium plate", "Copper wire", "Lens", "Seal circuit", "Charge cell", "Iron scroll", "Cloud scroll", "Arrow bundle", "Repair kit", "Shieldbreaker arrows", "Corps rocket", "Ward lantern"]

const BELT := 1
const SPLITTER := 2
const TUNNEL_IN := 3
const TUNNEL_OUT := 4
const ARM := 5
const RIG := 6
const GROVE := 7
const KILN := 8
const TATARA := 9
const WORKSHOP := 10
const CHARGE := 11
const HALL := 12
const WHEEL := 13
const REACTOR := 14
const STORE := 15
const ACADEMY := 16
const DOCK := 17
const TYPES := 18

# name, width, height, kW used (negative: given), price in jewel steel, research needed ("" = from the start)
const BUILD := [
	["", 0, 0, 0, 0, ""],
	["Belt", 1, 1, 0, 0, ""],
	["Splitter", 1, 1, 0, 0, ""],
	["Tunnel", 1, 1, 0, 0, ""],
	["Tunnel", 1, 1, 0, 0, ""],
	["Loader arm", 1, 1, 0, 0, ""],
	["Ore rig", 3, 3, 60, 10, ""],
	["Grove harvester", 3, 3, 40, 8, ""],
	["Kiln", 2, 2, 40, 8, ""],
	["Tatara furnace", 3, 3, 90, 15, ""],
	["Fine workshop", 3, 3, 75, 15, ""],
	["Charge works", 3, 3, 200, 25, ""],
	["Assembly hall", 3, 3, 120, 25, ""],
	["Water wheel", 2, 3, -240, 20, ""],
	["Shrine reactor", 9, 9, -6000, 300, "reactor"],
	["Storehouse", 3, 3, 0, 0, "never"],
	["Academy", 5, 5, 0, 40, ""],
	["Dock", 5, 3, 0, 0, "never"],
]

# product: machine, seconds, pieces out, [ingredient, count, ...], research needed
const RECIPES := {
	IRON_SAND: [RIG, 2, 1, [], ""],
	BLACK_SAND: [RIG, 2, 1, [], ""],
	COPPER_ORE: [RIG, 2, 1, [], ""],
	QUARTZ: [RIG, 2, 1, [], ""],
	BAMBOO: [GROVE, 2, 1, [], ""],
	SAP: [GROVE, 2, 1, [], ""],
	CHARCOAL: [KILN, 4, 2, [BAMBOO, 3], ""],
	LACQUER: [KILN, 4, 1, [SAP, 2], ""],
	JEWEL_STEEL: [TATARA, 4, 2, [IRON_SAND, 4, CHARCOAL, 1], ""],
	COPPER_BAR: [TATARA, 4, 2, [COPPER_ORE, 2], ""],
	TITAN_PLATE: [TATARA, 8, 2, [BLACK_SAND, 4, CHARCOAL, 2], "titanium"],
	COPPER_WIRE: [WORKSHOP, 2, 2, [COPPER_BAR, 1], ""],
	LENS: [WORKSHOP, 4, 1, [QUARTZ, 2], ""],
	SEAL: [WORKSHOP, 4, 1, [COPPER_WIRE, 3, LACQUER, 1], "circuits"],
	CELL: [CHARGE, 4, 2, [COPPER_BAR, 1, LENS, 1], ""],
	ARROWS: [CHARGE, 4, 2, [CELL, 1, BAMBOO, 2], ""],
	IRON_SCROLL: [HALL, 8, 1, [JEWEL_STEEL, 2, COPPER_WIRE, 2], ""],
	CLOUD_SCROLL: [HALL, 8, 1, [SEAL, 1, LENS, 1, LACQUER, 1], "circuits"],
	KIT: [HALL, 4, 1, [JEWEL_STEEL, 2, LACQUER, 1], ""],
	BREAKER: [HALL, 8, 2, [ARROWS, 2, TITAN_PLATE, 1], "breaker"],
	ROCKET: [HALL, 8, 1, [JEWEL_STEEL, 2, CELL, 1, SEAL, 1], "rocket"],
	LANTERN: [HALL, 8, 1, [BAMBOO, 2, LENS, 2, CELL, 1, SEAL, 1], "lantern"],
}

# id: name, iron scrolls, cloud scrolls, salvage, needs, what it does
const TECH := {
	"titanium": ["Black titanium", 40, 0, 0, "", "The tatara smelts black sand into plates"],
	"breaker": ["Shieldbreakers", 60, 0, 0, "titanium", "Arrows that go through heavy armour"],
	"shelves": ["Storehouse shelves", 30, 0, 0, "", "The storehouse holds four times as much"],
	"circuits": ["Lacquered circuits", 40, 0, 0, "", "Seal circuits and cloud scrolls"],
	"rocket": ["Corps rockets", 40, 40, 0, "circuits", "The strongest answer to armour"],
	"lantern": ["Ward lanterns", 40, 40, 0, "circuits", "Light that shows shinobi. It lasts, it is not spent"],
	"belt2": ["Swift belts", 60, 40, 0, "circuits", "Belts carry twice as much"],
	"reactor": ["Shrine reactor", 80, 60, 0, "circuits", "6 MW from 10 charge cells a minute"],
	"arms": ["Quick arms", 0, 0, 60, "", "Loader arms swing twice as fast. Paid with salvage"],
	"benches": ["Master benches", 0, 0, 150, "", "All machines work a quarter faster. Paid with salvage"],
}
const TECH_ORDER: Array[String] = ["titanium", "breaker", "shelves", "circuits", "rocket", "lantern", "belt2", "reactor", "arms", "benches"]

const PASS_NAME: Array[String] = ["Crane Pass", "Frost Gorge", "Bamboo Vale"]
const DX: Array[int] = [0, 1, 0, -1]  # directions: 0 up, 1 right, 2 down, 3 left
const DY: Array[int] = [-1, 0, 1, 0]

# ground
const MOSS := 0
const WATER := 7
const ROCK := 8
const GROUND_ITEM: Array[int] = [0, IRON_SAND, BLACK_SAND, COPPER_ORE, QUARTZ, BAMBOO, SAP, 0, 0]
const GROUND_NAME: Array[String] = ["", "Iron sand", "Black sand", "Copper ore", "Quartz", "Bamboo grove", "Lacquer trees", "Canal", "Rock"]

static func size_of(type: int, dir: int) -> Vector2i:
	var b: Array = BUILD[type]
	return Vector2i(b[2], b[1]) if type == WHEEL and (dir & 1) == 1 else Vector2i(b[1], b[2])

static func products_of(type: int) -> Array[int]:
	var out: Array[int] = []
	for k: int in RECIPES:
		if RECIPES[k][0] == type: out.append(k)
	return out
