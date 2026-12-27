extends RefCounted
## Drives Hilda's return lever, line feed and carriage from the operator's hand.
## Same rules as Godiva's lever: the throw feeds the paper, further travel moves
## the carriage, and a lever let back past PAWL_RESET can feed another line.
## Throw, feed timing and reset point are estimates until filmed on Hilda.

const PAWL_RESET := 0.08
const FEED_SPAN := 0.78
const MIN_THROW := 0.12
const SNAPSHOT := ["col", "half", "platen_half", "ratchet_half", "grip_half", "margin_released"]
# Columns short of a tooth at which the dog still catches it.
const CATCH := 0.02

var host: WeakRef
var active := false
var permitted := false
var moved_carriage := false
var sounded := false
var travel_silence := 0.0
var started := {}
var stock: Image
var axis := Vector2.RIGHT
var throw_distance := MIN_THROW
var reach := 0.0
var fed := 0.0
# Carriage position relative to the stored tooth, from one column back to CATCH ahead.
var fraction := 0.0

func setup(rig) -> void:
	host = weakref(rig)

func begin(hit: Vector3) -> void:
	var rig = host.get_ref()
	var data: Dictionary = rig.writer.data
	active = true
	permitted = false
	moved_carriage = false
	sounded = false
	reach = 0.0
	fed = 0.0
	fraction = 0.0
	stock = rig.writer.raster
	started.clear()
	for field in SNAPSHOT: started[field] = data[field]
	var pivot: Node3D = rig.pivots[&"HildaReturnLever"]
	var resting: Transform3D = rig.rest[&"HildaReturnLever"]
	var grip: Vector3 = pivot.to_local(hit)
	var frame: Node3D = pivot.get_parent()
	var far: Vector3 = frame.to_global(resting.rotated_local(Vector3.UP, rig.RETURN_SWING) * grip)
	throw_distance = maxf(MIN_THROW, (far - frame.to_global(resting * grip)).x)
	axis = rig._screen_direction(hit, Vector3.RIGHT)
	# Looking almost along the rail, fall back to a rightward screen gesture.
	if axis.length() < 12.0: axis = Vector2.RIGHT * maxf(30.0, rig._screen_direction(hit, Vector3.UP).length())

func drag(offset: Vector2) -> void:
	var rig = host.get_ref()
	var writer = rig.writer
	if not active or not permitted: return
	if writer.raster != stock:
		finish(false)
		return
	var next := offset.dot(axis) / axis.length_squared()
	var travel: float = rig.return_preload * throw_distance + next - reach
	reach = next
	var sweep := clampf(travel / throw_distance, 0.0, 1.0)
	var line := 2.0 * float(writer.data.spacing)
	if fed == 0.0 and not writer.data.paper_loose and float(writer.data.half) + line > writer.max_half():
		# Enter refuses this return as well, so the last line isn't typed over.
		if sweep > PAWL_RESET: writer.message = "Bottom of sheet"
		rig.return_preload = minf(sweep, PAWL_RESET)
		rig.return_pulled.emit()
		return
	rig.return_preload = sweep
	var feed := line * clampf((sweep - PAWL_RESET) / FEED_SPAN, 0.0, 1.0)
	if feed > fed:
		writer.turn(feed - fed)
		fed = feed
	elif sweep <= PAWL_RESET and fed > 0.0:
		_seat_feed(writer)
	if travel > throw_distance: _push(writer, (travel - throw_distance) / rig.COLUMN_PITCH)
	rig.return_pulled.emit()

func _push(writer, columns: float) -> void:
	var data: Dictionary = writer.data
	var stop := float(writer.rail_left() if writer.margin_held else int(data.left))
	var here := float(data.col) + fraction
	if here <= stop: return
	var there := maxf(stop, here - columns)
	writer.move_col(ceili(there - CATCH))
	fraction = there - float(data.col)
	data.margin_released = false
	moved_carriage = true
	travel_silence = 0.095
	if not sounded:
		sounded = true
		host.get_ref().return_travel_started.emit(here - stop)

func _seat_feed(writer) -> void:
	# The detent roller completes or gives back a partial half-line.
	writer.turn(roundf(fed) - fed)
	fed = 0.0

func finish(cancel: bool) -> void:
	if not active: return
	active = false
	if sounded:
		host.get_ref().return_travel_stopped.emit()
		sounded = false
	if not permitted: return
	var rig = host.get_ref()
	if rig.writer.raster != stock:
		fraction = 0.0
	elif cancel:
		for field in SNAPSHOT: rig.writer.data[field] = started[field]
		fraction = 0.0
	elif fed > 0.0:
		_seat_feed(rig.writer)

func tick(delta: float) -> void:
	var rig = host.get_ref()
	if sounded:
		travel_silence -= delta
		if not active or travel_silence <= 0.0:
			sounded = false
			rig.return_travel_stopped.emit()
	var was := Vector2(rig.return_preload, fraction)
	# The drawband settles the carriage onto its tooth once the push eases.
	if not active or rig.return_preload < 1.0: fraction = move_toward(fraction, 0.0, delta * 30.0)
	if not active: rig.return_preload = move_toward(rig.return_preload, 0.0, delta * 9.0)
	if was != Vector2(rig.return_preload, fraction) and rig.queue.is_empty(): rig.sync()
