extends RefCounted
## Small deterministic xorshift RNG. JS-style seeds keep map generation stable
## across platforms and engine versions (unlike RandomNumberGenerator, whose
## algorithm may change between engine releases).

var _state: int = 2654435769  # 0x9E3779B9; positive literal for typed int


func _init(seed_value: int = 12345) -> void:
	_state = seed_value & 0xFFFFFFFF
	if _state == 0:
		_state = 2654435769


func next_uint() -> int:
	# xorshift32 on unsigned 32-bit lanes. Left shifts must be masked, and the
	# right shift has to be logical: mask first so the sign bit never drags in
	# stray 1-bits on the arithmetic shift.
	var x: int = _state & 0xFFFFFFFF
	x = (x ^ ((x << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF
	x = (x ^ (x >> 17)) & 0xFFFFFFFF
	x = (x ^ ((x << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF
	_state = x
	return _state


## Method names deliberately avoid @GlobalScope built-ins (randf, randi_range,
## randf_range): an unqualified call to those inside a script can bind to the
## engine's *global* generator, which is seeded from the clock and therefore
## made terrain generation non-reproducible.
func next_float() -> float:
	return float(next_uint()) / 4294967296.0


func rand_int(lo: int, hi: int) -> int:
	if hi <= lo:
		return lo
	return lo + int(self.next_float() * float(hi - lo + 1))


func rand_float(lo: float, hi: float) -> float:
	return lo + self.next_float() * (hi - lo)


func chance(p: float) -> bool:
	return self.next_float() < p


func pick(arr: Array):
	if arr.is_empty():
		return null
	return arr[self.rand_int(0, arr.size() - 1)]


func shuffled(arr: Array) -> Array:
	var out := arr.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j: int = self.rand_int(0, i)
		var tmp = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## 2D value noise baked from an integer lattice seed; smooth bilinear blend.
func value_noise_2d(x: float, y: float, freq: float, seed_offset: int) -> float:
	var fx := x * freq
	var fy := y * freq
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var tx := fx - float(x0)
	var ty := fy - float(y0)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var v00 := _hash01(x0, y0, seed_offset)
	var v10 := _hash01(x0 + 1, y0, seed_offset)
	var v01 := _hash01(x0, y0 + 1, seed_offset)
	var v11 := _hash01(x0 + 1, y0 + 1, seed_offset)
	var a := lerpf(v00, v10, tx)
	var b := lerpf(v01, v11, tx)
	return lerpf(a, b, ty)


func _hash01(ix: int, iy: int, seed_offset: int) -> float:
	# Wrap every intermediate into the unsigned 32-bit lane before mixing so the
	# result is identical on every platform and engine version.
	var h: int = (ix * 374761393 + iy * 668265263 + seed_offset * 2246822519) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	h &= 0xFFFFFFFF
	return float(h) / 4294967296.0
