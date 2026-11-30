extends Node
## Scene-owned loops follow the shared master mute and are freed with Journey.
const ROOT := "res://assets/audio/"
const FIELDS := ["journey/birds", "journey/birds", "journey/wind", "ocean/waves",
	"ocean/waves", "journey/wind", "journey/birds", "journey/birds"]
var music := AudioStreamPlayer.new()
var environment := AudioStreamPlayer.new()
var music_gain := -12.0
var field_gain := -12.0

func _ready() -> void:
	add_child(music)
	add_child(environment)

func start(chapter: int, level_name: String) -> void:
	var village := chapter == 7 or level_name == "Prologue"
	music_gain = -15.0 if village else -10.0
	var field: String = FIELDS[chapter]
	if level_name == "Bamboo Raft":
		field = "journey/river"
	elif level_name == "Prologue":
		field = "sensory/rain"
	# Preserve the quieter peaks of the original field recordings in the mix.
	field_gain = 14.0 if field.begins_with("journey/") else -18.0
	_loop(music, "journey/village" if village else "journey/overworld")
	_loop(environment, field)

func _loop(player: AudioStreamPlayer, file: String) -> void:
	var stream: AudioStreamOggVorbis = load(ROOT + file + ".ogg")
	player.stream = stream.duplicate()
	player.stream.loop = true
	player.volume_db = -58.0
	player.stream_paused = false
	player.play()

func mix(delta: float, quiet: bool) -> void:
	var duck := 7.0 if quiet else 0.0
	music.volume_db = move_toward(music.volume_db, music_gain - duck, delta * 33.0)
	environment.volume_db = move_toward(environment.volume_db, field_gain - duck, delta * 36.0)

func pause(value: bool) -> void:
	music.stream_paused = value
	environment.stream_paused = value

func stop() -> void:
	music.stop()
	environment.stop()
