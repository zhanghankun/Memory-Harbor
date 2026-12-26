# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
class_name DeterministicRNG
extends RefCounted

## 确定性随机封装：FNV-1a 32 文本哈希 + SplitMix64 序列。
## 所有房屋生成的随机都从这里派生，禁止混入全局 random()/randf()，
## 保证「同一文本 → 同一 seed → 同一序列 → 同一房子」。

const FNV_OFFSET: int = 0x811c9dc5
const FNV_PRIME: int = 16777619
const MASK32: int = 0xFFFFFFFF
# SplitMix64 常量（64 位无符号值的带符号补码表示）
const GAMMA: int = -7046029254386353131  # 0x9E3779B97F4A7C15
const MUL1: int = -4658895280553007687   # 0xBF58476D1CE4E5B9
const MUL2: int = -7723592293110705685   # 0x94D049BB133111EB

var _state: int = 0


static func hash_text(text: String) -> int:
	## 对文本 UTF-8 字节做 FNV-1a 32 位哈希。
	var h: int = FNV_OFFSET
	for b in text.to_utf8_buffer():
		h = ((h ^ b) * FNV_PRIME) & MASK32
	return h


func _init(seed: int = 0) -> void:
	_state = seed


func next_u64() -> int:
	## SplitMix64 下一步（返回 64 位无符号值的带符号表示）。
	_state += GAMMA
	var z: int = _state
	z = (z ^ _lshr64(z, 30)) * MUL1
	z = (z ^ _lshr64(z, 27)) * MUL2
	return z ^ _lshr64(z, 31)


func next_float() -> float:
	## [0, 1) 均匀分布（取高 53 位）。
	return float(_lshr64(next_u64(), 11)) * (1.0 / 9007199254740992.0)


func range_int(from: int, to: int) -> int:
	## [from, to) 均匀整数。
	if to <= from:
		return from
	return from + int(next_float() * float(to - from))


func range_float(from: float, to: float) -> float:
	## [from, to) 均匀浮点。
	return from + next_float() * (to - from)


func pick_weighted(weights: Array) -> int:
	## 按权重数组随机选一个下标。
	var total := 0.0
	for w in weights:
		total += float(w)
	if total <= 0.0:
		return 0
	var r := next_float() * total
	for i in weights.size():
		r -= float(weights[i])
		if r < 0.0:
			return i
	return weights.size() - 1


func _lshr64(z: int, n: int) -> int:
	## 64 位逻辑右移（无符号右移；GDScript 的 >> 对负数做算术移位，需手动处理）。
	var r: int = (z & 0x7FFFFFFFFFFFFFFF) >> n
	if z < 0:
		r |= (1 << (63 - n))
	return r
