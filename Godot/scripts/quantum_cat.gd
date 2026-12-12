extends RefCounted
## One cat in the level: its qubits, its ghosts on the field and its row of HUD cards.
## Ghost i and card i belong to the cat's own basis state i (|00>, |01>, |10>, |11>).
## All cats of a level share ONE joint quantum state (every cat owns a few of its qubits),
## so cats can be entangled. What is shown (ghost transparency, labels, cards) is read from it:
## a ghost's chance is the chance of its basis state, whatever the other cats are doing.

const QuantumState := preload("res://scripts/quantum/quantum_state.gd")
const CARD := preload("res://scenes/cat_card.tscn")
const MARK_COLOR := Color(0.8, 0.65, 1.0)   # the "-" above ghosts whose sign was flipped
const GONE := 0.0005                   # below this probability a ghost has vanished

var state: QuantumState                # shared with the other cats of the level
var offset := 0                        # this cat's first qubit in the joint state
var qubits := 1
var peers: Array = []                  # all cats on the same state (set by the level; includes this one)
var ghosts: Array[Node3D] = []         # index = own basis state, added by the level at the split
var cards: Array[Control] = []
var cat_name := "Cat"
var hide_signs := false                # the signs are not shown (a "hidden sign" cat)
var sprite: Texture2D                  # picture of this cat's ghosts (null = the level's default)
var marked_qubit := -1                 # qubit carrying the player's phase mark, -1 = none
var found := -1                        # basis state of the found (solid) cat, -1 = still split
var caught := false
var _labels: Array[Label3D] = []
var _signs: Array[Label3D] = []        # "-" above a ghost whose amplitude sign was flipped


func _init(n_qubits: int, card_row: Container, shared: QuantumState = null, first_qubit := 0) -> void:
	qubits = n_qubits
	offset = first_qubit
	state = shared if shared != null else QuantumState.new(n_qubits)
	peers = [self]
	for i in size():
		var c := CARD.instantiate() as Control
		card_row.add_child(c)
		cards.append(c)
	refresh(false)


## Number of basis states = number of ghosts.
func size() -> int:
	return 1 << qubits


## "01" for local basis state 1 of two qubits.
func label(i: int) -> String:
	var s := ""
	for q in range(qubits - 1, -1, -1):
		s += "1" if ((i >> q) & 1) == 1 else "0"
	return s


# ------------------------------------------------------------- preparation (the gate)

## The Hadamard gate on all of this cat's qubits: every basis state equally likely.
func split() -> void:
	for q in qubits:
		state.h(offset + q)


## An uneven split: each qubit is rotated so that it is 1 with chance p (p = 0.5 is the
## Hadamard split).
func split_uneven(p: float) -> void:
	var theta := 2.0 * asin(sqrt(clampf(p, 0.0, 1.0)))
	for q in qubits:
		state.ry(offset + q, theta)


## Entangles this cat with `leader`: a controlled NOT from each of its qubits to ours.
## Both cats then always end up in the same basis state.
func entangle_with(leader) -> void:
	for q in qubits:
		state.cnot(leader.offset + q, offset + q)


## Invisible sign pattern (Z on the qubits in `mask`); used by the hidden-sign cat.
func sign_pattern(mask: int) -> void:
	for q in qubits:
		if (mask >> q) & 1 == 1:
			state.z(offset + q)


func add_ghost(g: Node3D) -> void:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64
	l.pixel_size = 0.005
	l.outline_size = 14
	l.position = Vector3(0, 0.95, 0)
	g.add_child(l)
	var badge := Label3D.new()
	badge.text = "−"
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.font_size = 160
	badge.pixel_size = 0.006
	badge.outline_size = 24
	badge.modulate = MARK_COLOR
	badge.position = Vector3(0, 1.45, 0)
	badge.visible = false
	g.add_child(badge)
	ghosts.append(g)
	_labels.append(l)
	_signs.append(badge)


# ------------------------------------------------------------- reading the state

## Local basis state of this cat inside a basis state of the joint state.
func local(joint: int) -> int:
	return (joint >> offset) & (size() - 1)


## Chance of this cat's basis state i (all joint states with that local value added up).
func probability(i: int) -> float:
	var p := 0.0
	for j in state.size():
		if local(j) == i:
			p += state.probability(j)
	return p


## Chance that any of the given local basis states happens.
func subset_probability(subset: Array) -> float:
	var p := 0.0
	for j in state.size():
		if local(j) in subset:
			p += state.probability(j)
	return p


## Basis state of the found cat (one ghost left at 100 %), or -1.
func found_index() -> int:
	for i in size():
		if probability(i) > 0.999:
			return i
	return -1


## Probability that qubit q is 1.
func qubit_probability(q: int) -> float:
	var p := 0.0
	for j in state.size():
		if (j >> (offset + q)) & 1 == 1:
			p += state.probability(j)
	return p


## True if an X on qubit q would change what the player sees.
func x_changes(q: int) -> bool:
	for i in size():
		if absf(probability(i) - probability(i ^ (1 << q))) > GONE:
			return true
	return false


## Amplitude of ghost i: the strongest joint amplitude among its basis states.
func _amplitude(i: int) -> float:
	var best := 0.0
	for j in state.size():
		if local(j) == i and absf(state.amps[j]) > absf(best) + 1e-9:
			best = state.amps[j]
	return best


## True if the ghost's amplitude has the opposite sign of the strongest ghost (the first one
## among equals).
func is_marked(i: int) -> bool:
	if hide_signs:
		return false
	var ref := 0.0
	for k in size():
		var a := _amplitude(k)
		if absf(a) > absf(ref) + 1e-9:
			ref = a
	return probability(i) > GONE and _amplitude(i) * ref < 0.0


# ------------------------------------------------------------- acting on the state

## All joint basis states whose local value is in `subset` (or whose qubit bit is 1).
func _joint_where(test: Callable) -> Array:
	var out := []
	for j in state.size():
		if test.call(j):
			out.append(j)
	return out


## A loop: "is the cat one of these ghosts?" Rolls the answer, collapses, updates.
func measure(subset: Array, rng: RandomNumberGenerator) -> bool:
	var inside := state.measure_subset(_joint_where(func(j: int) -> bool: return local(j) in subset), rng)
	refresh_all()
	return inside


## Peek: measures one qubit only. Returns its value (0 or 1).
func measure_qubit(q: int, rng: RandomNumberGenerator) -> int:
	var one := state.measure_subset(_joint_where(func(j: int) -> bool: return (j >> (offset + q)) & 1 == 1), rng)
	refresh_all()
	return 1 if one else 0


## Shuffle: X gate on qubit q. Each ghost pair that differs in that qubit swaps odds.
func apply_x(q: int) -> void:
	state.x(offset + q)
	_after_gate()


## Phase mark: Z gate on qubit q. Nothing changes in the odds; the sign of the amplitudes does.
func apply_z(q: int) -> void:
	state.z(offset + q)
	refresh_all()


## Merge: H gate on qubit q. Amplitudes interfere: equal signs add up, opposite signs cancel.
func apply_h(q: int) -> void:
	state.h(offset + q)
	refresh_all()


## Cat trap: one Grover step towards the basis state `marked` (the treat). Only for a cat
## that has the state to itself.
func apply_grover(marked: int) -> void:
	if state.n_qubits != qubits:
		return
	state.grover_step(marked)
	_after_gate()


func _after_gate() -> void:
	if found >= 0:
		found = found_index()
	refresh_all()
	if found >= 0:
		set_note(found, "Found!")


## Overrides the text above one ghost (e.g. "Caught!").
func set_note(i: int, text: String) -> void:
	_labels[i].text = text


# ------------------------------------------------------------- display

## Refreshes every cat on the shared state (a measurement of one changes the others too).
func refresh_all() -> void:
	for c in peers:
		c.refresh()


## Shows the state: ghost and card transparency, percentages, vanished ghosts.
func refresh(animate := true) -> void:
	for i in size():
		var p := probability(i)
		var alpha := 0.2 + 0.8 * sqrt(p)          # fainter = less likely
		var gone := p < GONE
		var text := percent(p)
		var marked := is_marked(i)

		var card := cards[i]
		(card.get_node("Pct") as Label).text = text
		card.modulate.a = 0.25 if gone else 1.0
		(card.get_node("Icon") as Control).modulate.a = alpha
		(card.get_node("Ket") as Label).text = "%s|%s>" % ["−" if marked else "", label(i)]

		if i >= ghosts.size():
			continue
		var g := ghosts[i]
		var ghost_sprite := g.get_node("Sprite3D") as Sprite3D
		if i == found:                              # the found / caught cat shows a note instead
			_labels[i].text = "Caught!" if caught else "Found!"
		else:
			_labels[i].text = text
		_signs[i].visible = marked
		if gone:
			if g.visible:
				_fade(g, ghost_sprite, 0.0, animate, true)
		else:
			g.show()
			_fade(g, ghost_sprite, alpha, animate, false)


## "25%", "12.5%", "33.3%": a decimal only when the number isn't whole.
static func percent(p: float) -> String:
	var v := p * 100.0
	if absf(v - roundf(v)) < 0.05:
		return "%d%%" % roundi(v)
	return "%.1f%%" % v


func _fade(g: Node3D, ghost_sprite: Sprite3D, alpha: float, animate: bool, hide_after: bool) -> void:
	if not animate:
		ghost_sprite.modulate.a = alpha
		g.visible = not hide_after
		return
	var t := g.create_tween().set_parallel()
	t.tween_property(ghost_sprite, "modulate:a", alpha, 0.4)
	for l in g.get_children():
		if l is Label3D:
			t.tween_property(l, "modulate:a", 0.0 if hide_after else 1.0, 0.4)
	if hide_after:
		t.chain().tween_callback(g.hide)
