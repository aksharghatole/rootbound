extends SceneTree
## Offline PCM checks; audible output still needs real-device verification.

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _run() -> void:
	var audio: Node = root.get_node("AudioManager")
	var ok: bool = true
	for key in ["tap", "event", "death", "win"]:
		var stream: AudioStreamWAV = audio._sfx_cache[key]
		var data: PackedByteArray = stream.data
		var peak: int = 0
		for i in range(0, data.size(), 2):
			peak = maxi(peak, absi(data.decode_s16(i)))
		if peak < 100 or peak > 20000 or absi(data.decode_s16(0)) > 64 or absi(data.decode_s16(data.size() - 2)) > 256:
			push_error("FAIL: unsafe or silent waveform: " + key)
			ok = false
	var music: AudioStreamWAV = audio._music_cache["ambient"]
	var pcm: PackedByteArray = music.data
	var seam: int = absi(pcm.decode_s16(0) - pcm.decode_s16(pcm.size() - 2))
	if music.loop_mode != AudioStreamWAV.LOOP_FORWARD or music.loop_end != pcm.size() / 2 or seam > 256:
		push_error("FAIL: ambient loop boundary")
		ok = false
	if ok:
		print("PASS: PCM envelopes and ambient loop seam")
	quit(0 if ok else 1)
