# 记忆港湾（Memory Harbor）— Copyright (c) 2026 张翰堃（追花开）. All rights reserved.
# 仅供查阅：未经作者书面许可，不得复制、修改、分发或商用（详见 LICENSE / NOTICE）。
extends Node

## 背景音乐 & 庆祝音 —— 全局只此一份，autoload 成 `Music`。
##
## 想换音乐：把 `src/assets/audio/bgm_calm.wav`（或 .ogg）换成你自己的曲子，
## 文件名不变就行；`fanfare.wav` 同理（达成成就 / 赢一局时那一下）。
##
## 背景音乐**不再用引擎的原生循环**（loop_mode = LOOP_FORWARD / loop_end）：
## 红米 K90 / Android 17 上连续 6 次闪退的 tombstone 全部落在
##   AudioTrackCallback::onMoreData → AudioDriverOpenSL → libgodot_android.so
## 时间每次都约等于 48 秒（正好是 bgm_calm.wav 的时长）= 原生循环跨过结尾那一帧时
## 音频线程读越界（SIGSEGV at 0xb400...）。改用 `finished` 信号在主线程重新 play()，
## 不碰原生循环点，既不闪退也不会在音频线程里读边界外的缓冲。
##
## 音量：`BGM_DB` / `FX_DB` 两个常量。手机外放偏小的话往 0 调。

const BGM := preload("res://assets/audio/bgm_calm.wav")
const FANFARE := preload("res://assets/audio/fanfare.wav")

const BGM_DB := -13.0
const FX_DB := -6.0

var _bgm: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _tween: Tween
var enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm = AudioStreamPlayer.new()
	_bgm.name = "Bgm"
	_bgm.volume_db = -60.0          # 从静音淡入，开机不"啪"一下
	# 明确关掉原生循环：哪怕导入设置被误改成循环，也不让它走进音频线程的循环边界。
	var s: AudioStream = BGM
	if s is AudioStreamWAV:
		s = s.duplicate() as AudioStreamWAV
		(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	_bgm.stream = s
	_bgm.finished.connect(_on_bgm_finished)
	add_child(_bgm)

	_fx = AudioStreamPlayer.new()
	_fx.name = "Fx"
	_fx.volume_db = FX_DB
	_fx.stream = FANFARE
	add_child(_fx)


## 背景音乐播完一遍：主线程里重新播放（避开原生 AudioTrack 循环越界崩溃）
func _on_bgm_finished() -> void:
	if not enabled or _bgm == null or not is_instance_valid(_bgm):
		return
	call_deferred("_replay_bgm")


func _replay_bgm() -> void:
	if not enabled or _bgm == null or not is_instance_valid(_bgm) or _bgm.playing:
		return
	_bgm.play()


func start() -> void:
	if _bgm == null or not enabled:
		return
	if not _bgm.playing:
		_bgm.play()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_bgm, "volume_db", BGM_DB, 1.6)


## 达成成就 / 赢一局：叠一下庆祝音，不打断背景音乐
func fanfare() -> void:
	if _fx == null or not enabled:
		return
	_fx.stop()
	_fx.play()


## 静音开关（设置里想加就调它）
func set_enabled(on: bool) -> void:
	enabled = on
	if _bgm == null:
		return
	if on:
		start()
	else:
		if _tween != null and _tween.is_valid():
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_bgm, "volume_db", -60.0, 0.6)
		_tween.tween_callback(func(): _bgm.stop())
