extends RefCounted
## Sequential binary writer and bounds-checked reader for network packets.
## Eliminates manual byte-offset arithmetic across pack, unpack, and validation.

const MAX_COORD := 1024.0


static func sane(value: float) -> bool:
	return is_finite(value) and absf(value) <= MAX_COORD


static func sane_vec3(v: Vector3) -> bool:
	return sane(v.x) and sane(v.y) and sane(v.z)


class Writer:
	var _buf := PackedByteArray()
	var _pos := 0

	func _init(reserve: int = 256) -> void:
		_buf.resize(reserve)

	func _ensure(need: int) -> void:
		if _pos + need > _buf.size():
			_buf.resize(maxi(_buf.size() * 2, _pos + need))

	func u8(v: int) -> void:
		_ensure(1)
		_buf[_pos] = v & 0xFF
		_pos += 1

	func u16(v: int) -> void:
		_ensure(2)
		_buf.encode_u16(_pos, clampi(v, 0, 65535))
		_pos += 2

	func s16(v: int) -> void:
		_ensure(2)
		_buf.encode_s16(_pos, clampi(v, -32768, 32767))
		_pos += 2

	func u32(v: int) -> void:
		_ensure(4)
		_buf.encode_u32(_pos, v)
		_pos += 4

	func f16(v: float) -> void:
		_ensure(2)
		_buf.encode_half(_pos, v)
		_pos += 2

	func f32(v: float) -> void:
		_ensure(4)
		_buf.encode_float(_pos, v)
		_pos += 4

	func vec3(v: Vector3) -> void:
		_ensure(12)
		_buf.encode_float(_pos, v.x)
		_buf.encode_float(_pos + 4, v.y)
		_buf.encode_float(_pos + 8, v.z)
		_pos += 12

	func half_vec3(v: Vector3) -> void:
		_ensure(6)
		_buf.encode_half(_pos, v.x)
		_buf.encode_half(_pos + 2, v.y)
		_buf.encode_half(_pos + 4, v.z)
		_pos += 6

	func raw(data: PackedByteArray) -> void:
		var n := data.size()
		if n == 0:
			return
		_ensure(n)
		for i in n:
			_buf[_pos + i] = data[i]
		_pos += n

	func finish() -> PackedByteArray:
		_buf.resize(_pos)
		return _buf


class Reader:
	var _buf: PackedByteArray
	var _pos := 0
	var ok := true

	func _init(data: PackedByteArray, start: int = 0) -> void:
		_buf = data
		_pos = start

	func remaining() -> int:
		return _buf.size() - _pos

	func _take(need: int) -> int:
		if not ok or _pos + need > _buf.size():
			ok = false
			return -1
		var at := _pos
		_pos += need
		return at

	func u8() -> int:
		var at := _take(1)
		return _buf[at] if at >= 0 else 0

	func u16() -> int:
		var at := _take(2)
		return _buf.decode_u16(at) if at >= 0 else 0

	func s16() -> int:
		var at := _take(2)
		return _buf.decode_s16(at) if at >= 0 else 0

	func u32() -> int:
		var at := _take(4)
		return _buf.decode_u32(at) if at >= 0 else 0

	func f16() -> float:
		var at := _take(2)
		if at < 0:
			return 0.0
		var v := _buf.decode_half(at)
		if not is_finite(v) or absf(v) > MAX_COORD:
			ok = false
			return 0.0
		return v

	func f32() -> float:
		var at := _take(4)
		if at < 0:
			return 0.0
		var v := _buf.decode_float(at)
		if not is_finite(v) or absf(v) > MAX_COORD:
			ok = false
			return 0.0
		return v

	func vec3() -> Vector3:
		var at := _take(12)
		if at < 0:
			return Vector3.ZERO
		var v := Vector3(_buf.decode_float(at), _buf.decode_float(at + 4), _buf.decode_float(at + 8))
		if not is_finite(v.x) or absf(v.x) > MAX_COORD or not is_finite(v.y) or absf(v.y) > MAX_COORD or not is_finite(v.z) or absf(v.z) > MAX_COORD:
			ok = false
			return Vector3.ZERO
		return v

	func half_vec3() -> Vector3:
		var at := _take(6)
		if at < 0:
			return Vector3.ZERO
		var v := Vector3(_buf.decode_half(at), _buf.decode_half(at + 2), _buf.decode_half(at + 4))
		if not is_finite(v.x) or absf(v.x) > MAX_COORD or not is_finite(v.y) or absf(v.y) > MAX_COORD or not is_finite(v.z) or absf(v.z) > MAX_COORD:
			ok = false
			return Vector3.ZERO
		return v
