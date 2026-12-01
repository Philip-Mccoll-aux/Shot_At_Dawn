class_name EventQueue
extends RefCounted
## Cola de prioridad (montículo binario) ordenada por (tiempo, secuencia).
## La secuencia crece con cada inserción, así que a igual tiempo manda el orden
## de inserción: el resultado es determinista.

var _heap: Array = []  # entradas: [time:int, seq:int, type:StringName, data:Dictionary]
var _next_seq: int = 0


func size() -> int:
	return _heap.size()


func is_empty() -> bool:
	return _heap.is_empty()


func peek_time() -> int:
	return _heap[0][0]


func push(time: int, type: StringName, data: Dictionary = {}) -> int:
	var seq := _next_seq
	_next_seq += 1
	_heap.append([time, seq, type, data])
	_sift_up(_heap.size() - 1)
	return seq


func pop() -> Array:
	var top: Array = _heap[0]
	var last: Array = _heap.pop_back()
	if not _heap.is_empty():
		_heap[0] = last
		_sift_down(0)
	return top


func _less(a: Array, b: Array) -> bool:
	return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])


func _sift_up(i: int) -> void:
	while i > 0:
		var p := (i - 1) >> 1
		if _less(_heap[i], _heap[p]):
			var t = _heap[i]
			_heap[i] = _heap[p]
			_heap[p] = t
			i = p
		else:
			break


func _sift_down(i: int) -> void:
	var n := _heap.size()
	while true:
		var l := 2 * i + 1
		var r := l + 1
		var m := i
		if l < n and _less(_heap[l], _heap[m]):
			m = l
		if r < n and _less(_heap[r], _heap[m]):
			m = r
		if m == i:
			break
		var t = _heap[i]
		_heap[i] = _heap[m]
		_heap[m] = t
		i = m
