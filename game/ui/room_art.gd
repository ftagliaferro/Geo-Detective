## Drawn places where the thief slept (ADR-0021): one illustration per scene (800x600
## SVG in assets/rooms) and, for each place you can search, its area and where the small
## sign of something hidden appears. Coordinates are in the illustration's pixels.
extends RefCounted

const SIZE := Vector2(800, 600)

const SCENES := {
	"hotel": {
		"wardrobe": [Rect2(15, 92, 140, 380), Vector2(140, 135)],
		"coat": [Rect2(156, 106, 84, 204), Vector2(180, 262)],
		"nightstand": [Rect2(230, 300, 78, 172), Vector2(290, 405)],
		"pillow": [Rect2(324, 306, 106, 54), Vector2(420, 350)],
		"bed": [Rect2(298, 240, 254, 265), Vector2(530, 420)],
		"desk": [Rect2(562, 272, 142, 200), Vector2(684, 362)],
		"bathroom": [Rect2(674, 96, 124, 346), Vector2(704, 236)],
		"safe": [Rect2(32, 490, 108, 92), Vector2(128, 505)],
		"suitcase": [Rect2(580, 440, 100, 142), Vector2(664, 516)],
		"bin": [Rect2(712, 498, 76, 86), Vector2(752, 500)],
	},
	"train": {
		"bunk_top": [Rect2(20, 150, 280, 84), Vector2(270, 192)],
		"bunk_bottom": [Rect2(20, 330, 280, 118), Vector2(270, 398)],
		"pillow": [Rect2(36, 340, 98, 46), Vector2(126, 378)],
		"rack": [Rect2(572, 30, 220, 74), Vector2(734, 56)],
		"table": [Rect2(334, 240, 222, 62), Vector2(500, 266)],
		"coat": [Rect2(582, 130, 72, 190), Vector2(602, 262)],
		"sink": [Rect2(564, 296, 110, 174), Vector2(654, 384)],
		"door": [Rect2(680, 116, 118, 328), Vector2(774, 306)],
		"bin": [Rect2(420, 480, 64, 84), Vector2(452, 486)],
		"bag": [Rect2(48, 446, 186, 134), Vector2(212, 502)],
	},
	"boat": {
		"shelf": [Rect2(16, 150, 216, 74), Vector2(126, 176)],
		"cupboard": [Rect2(260, 38, 234, 128), Vector2(470, 62)],
		"lifejacket": [Rect2(598, 138, 82, 150), Vector2(614, 252)],
		"berth": [Rect2(14, 280, 280, 174), Vector2(272, 372)],
		"pillow": [Rect2(32, 312, 106, 46), Vector2(130, 350)],
		"galley": [Rect2(298, 224, 216, 226), Vector2(476, 330)],
		"chart": [Rect2(512, 226, 184, 222), Vector2(546, 288)],
		"hatch": [Rect2(690, 20, 108, 432), Vector2(714, 300)],
		"seabag": [Rect2(58, 474, 196, 106), Vector2(232, 502)],
		"cooler": [Rect2(512, 466, 152, 116), Vector2(642, 488)],
	},
	"hostel": {
		"bunk_top": [Rect2(24, 148, 280, 88), Vector2(280, 194)],
		"bunk_bottom": [Rect2(24, 330, 280, 114), Vector2(204, 410)],
		"pillow": [Rect2(42, 346, 104, 46), Vector2(138, 384)],
		"shelf": [Rect2(340, 244, 128, 134), Vector2(452, 298)],
		"board": [Rect2(466, 74, 144, 154), Vector2(596, 212)],
		"towel": [Rect2(466, 262, 124, 126), Vector2(562, 372)],
		"locker": [Rect2(606, 74, 188, 390), Vector2(664, 180)],
		"backpack": [Rect2(330, 436, 116, 148), Vector2(428, 520)],
		"bin": [Rect2(476, 500, 68, 84), Vector2(510, 506)],
		"laundry": [Rect2(640, 458, 128, 130), Vector2(746, 520)],
	},
	"apartment": {
		"bookshelf": [Rect2(14, 84, 140, 388), Vector2(140, 136)],
		"picture": [Rect2(204, 100, 158, 118), Vector2(352, 206)],
		"sofa": [Rect2(162, 272, 276, 198), Vector2(404, 380)],
		"coffee_table": [Rect2(210, 470, 180, 88), Vector2(380, 494)],
		"rug": [Rect2(122, 506, 356, 84), Vector2(150, 556)],
		"plant": [Rect2(438, 306, 96, 166), Vector2(500, 412)],
		"fridge": [Rect2(518, 102, 110, 370), Vector2(612, 300)],
		"cabinet": [Rect2(634, 98, 164, 102), Vector2(780, 120)],
		"counter": [Rect2(628, 250, 172, 220), Vector2(784, 330)],
		"bin": [Rect2(554, 490, 72, 96), Vector2(612, 500)],
	},
}


static func texture(scene: String) -> Texture2D:
	return load("res://assets/rooms/%s.svg" % scene)


## Place areas, smallest first: a small thing drawn over a big one wins the tap.
static func hit_order(scene: String) -> Array:
	var spots: Array = (SCENES[scene] as Dictionary).keys()
	spots.sort_custom(func(a, b): return _area(scene, a) < _area(scene, b))
	return spots


static func _area(scene: String, spot: String) -> float:
	var r: Rect2 = SCENES[scene][spot][0]
	return r.size.x * r.size.y
