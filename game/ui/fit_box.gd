## PC pages and overlays (ADR-0016): the screen always fits the window, with no scrolling.
## Children are stacked to the full rect (like a MarginContainer). If their content needs
## more room than there is, they are scaled down uniformly instead of overflowing. The PC
## layouts are designed so this stays at (or very near) 100%; it is the safety net for
## extreme cases (a long notebook, a long translation). `scale_used` is checked by tests.
##
## Stable by construction: the scale is measured once the layout has settled (never inside
## the layout pass, where wrapped text would make it oscillate), only ever goes down for a
## given page and window size, and starts over when the window is resized.
extends Container

const MIN_SCALE := 0.5
const SETTLE_FRAMES := 2

var scale_used := 1.0
var _for_size := Vector2.ZERO
var _quiet := 0           # frames since the last layout pass


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _get_minimum_size() -> Vector2:
	return Vector2.ZERO   # never pushes the window layout: it shrinks its content instead


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		if size != _for_size:
			_for_size = size
			scale_used = 1.0   # new window size: measure again from full size
		_apply()
		_quiet = 0


func _apply() -> void:
	var s := scale_used
	for c in get_children():
		if c is Control:
			var ctl := c as Control
			fit_child_in_rect(ctl, Rect2(Vector2.ZERO, size / s))
			ctl.pivot_offset = Vector2.ZERO
			if ctl.scale != Vector2(s, s):
				ctl.scale = Vector2(s, s)


## Measure again from full size (new content in a reused box, e.g. the next overlay).
func reset() -> void:
	scale_used = 1.0
	_quiet = 0
	queue_sort()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	_quiet += 1
	if _quiet < SETTLE_FRAMES or size.x < 1.0 or size.y < 1.0:
		return
	var need := Vector2.ZERO
	for c in get_children():
		if c is Control and (c as Control).visible:
			need = need.max((c as Control).get_combined_minimum_size())
	var room := size / scale_used   # what the content has at the current scale
	if need.y <= room.y + 0.5 and need.x <= room.x + 0.5:
		return
	var s := scale_used * minf(room.y / maxf(need.y, 1.0), room.x / maxf(need.x, 1.0))
	scale_used = clampf(s * 0.995, MIN_SCALE, scale_used)
	_apply()
	_quiet = 0
