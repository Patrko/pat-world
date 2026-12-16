class_name ChipParticles
extends Node2D
## A fixed pool of tiny code-drawn particles (gathering chips, leaves, droplets, seed,
## embers, sparkles) in one node: struct-of-arrays in packed arrays sized once in
## _init(), so spawning and moving them never allocates. A full pool reuses the oldest
## slot. Each particle is a 1-2 px rect of one colour, or a small texture (the 2x2 chip
## art), drawn at whole pixels; it moves with its velocity and gravity, lands on its
## floor line (one small bounce, then rests) and fades out over the last FADE_PART of
## its life. Particles without a floor (embers) just fly and fade.
##
## Positions are in this node's space; put the node at the world origin above the
## y-sorted entities (z_index). `unshaded`: ignores the night tint and lights (embers,
## sparkles). Redraws only while particles live. View only.

const FADE_PART: float = 0.35
const BOUNCE: float = 0.3
const NO_FLOOR: float = 1.0e9

const DEAD: int = 0
const FLYING: int = 1
const BOUNCED: int = 2
const RESTING: int = 3

var capacity: int = 0
## Live particles.
var alive: int = 0

var _pos: PackedVector2Array = PackedVector2Array()
var _vel: PackedVector2Array = PackedVector2Array()
var _age: PackedFloat32Array = PackedFloat32Array()
var _life: PackedFloat32Array = PackedFloat32Array()
var _gravity: PackedFloat32Array = PackedFloat32Array()
var _floor: PackedFloat32Array = PackedFloat32Array()
var _size: PackedVector2Array = PackedVector2Array()
var _color: PackedColorArray = PackedColorArray()
var _tex: PackedInt32Array = PackedInt32Array()
var _state: PackedByteArray = PackedByteArray()
var _cursor: int = 0
var _textures: Array[Texture2D] = []


func _init(p_capacity: int = 192, unshaded: bool = false) -> void:
	name = "ChipParticles"
	capacity = maxi(p_capacity, 1)
	_pos.resize(capacity)
	_vel.resize(capacity)
	_age.resize(capacity)
	_life.resize(capacity)
	_gravity.resize(capacity)
	_floor.resize(capacity)
	_size.resize(capacity)
	_color.resize(capacity)
	_tex.resize(capacity)
	_state.resize(capacity)
	_state.fill(DEAD)
	if unshaded:
		var mat: CanvasItemMaterial = CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = mat


## Registers `texture` for spawn(tex) and returns its index.
func add_texture(texture: Texture2D) -> int:
	_textures.append(texture)
	return _textures.size() - 1


## Starts a particle; returns its slot. `tex` >= 0 draws that texture instead of a
## `size` rect of `color` (the texture is modulated by the colour's alpha only).
func spawn(pos: Vector2, vel: Vector2, life: float, gravity: float, floor_y: float, color: Color,
		size: Vector2 = Vector2.ONE, tex: int = -1) -> int:
	var slot: int = _free_slot()
	if _state[slot] == DEAD:
		alive += 1
	_pos[slot] = pos
	_vel[slot] = vel
	_age[slot] = 0.0
	_life[slot] = maxf(life, 0.01)
	_gravity[slot] = gravity
	_floor[slot] = floor_y
	_size[slot] = size
	_color[slot] = color
	_tex[slot] = tex
	_state[slot] = FLYING
	queue_redraw()
	return slot


## A free slot, else the next one round the ring (the oldest, roughly).
func _free_slot() -> int:
	for n: int in capacity:
		var i: int = (_cursor + n) % capacity
		if _state[i] == DEAD:
			_cursor = (i + 1) % capacity
			return i
	var reused: int = _cursor
	_cursor = (_cursor + 1) % capacity
	return reused


func _process(delta: float) -> void:
	advance(delta)


## Moves every live particle by `delta` s; frees finished slots.
func advance(delta: float) -> void:
	if alive == 0:
		return
	for i: int in capacity:
		var s: int = _state[i]
		if s == DEAD:
			continue
		var age: float = _age[i] + delta
		if age >= _life[i]:
			_state[i] = DEAD
			alive -= 1
			continue
		_age[i] = age
		if s == RESTING:
			continue
		var v: Vector2 = _vel[i]
		v.y += _gravity[i] * delta
		var p: Vector2 = _pos[i] + v * delta
		if p.y >= _floor[i] and v.y > 0.0:
			p.y = _floor[i]
			if s == BOUNCED:
				_state[i] = RESTING
				v = Vector2.ZERO
			else:
				_state[i] = BOUNCED
				v = Vector2(v.x * 0.5, -v.y * BOUNCE)
		_pos[i] = p
		_vel[i] = v
	queue_redraw()


## Position of slot `i` (tests).
func position_of(i: int) -> Vector2:
	return _pos[i]


func is_alive(i: int) -> bool:
	return _state[i] != DEAD


func _draw() -> void:
	if alive == 0:
		return
	for i: int in capacity:
		if _state[i] == DEAD:
			continue
		var t: float = _age[i] / _life[i]
		var a: float = 1.0 if t < 1.0 - FADE_PART else clampf((1.0 - t) / FADE_PART, 0.0, 1.0)
		var c: Color = _color[i]
		var p: Vector2 = _pos[i].round()
		var tex: int = _tex[i]
		if tex >= 0 and tex < _textures.size():
			draw_texture(_textures[tex], p, Color(1.0, 1.0, 1.0, c.a * a))
		else:
			c.a *= a
			draw_rect(Rect2(p, _size[i]), c)
