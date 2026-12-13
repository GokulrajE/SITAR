extends RefCounted
## Developer settings: what a developer may change on a laptop without a new build.
## Saved as JSON in <data folder>/neurodash/settings.json. The NeuroDash agent and
## sender (neurodash/*.py) read the same file, so the network settings reach them too.
##   server_ip, server_port   the NeuroDash server
##   agent_port               the laptop agent's local port (127.0.0.1)
##   device_id                the kind of device the server knows ("SITAR")
##   client_id                this laptop; "" = the computer's name
##   ghost_gap_ms, ghost_near_mm, copy_window_ms, confirm_ms   the IR frame touch filter
##   debug_readout            a small line at the bottom: agent, server, patient, last upload
##   bubble_float             number games: answer bubbles float gently (on) or stay still
##   agent_script, sender_script, patients_file   where agent.py, sender.py and patients.json are
##                            patients_file "" = one per device: C:/NeuroDash/<device_id>/patients.json,
##                            so SITAR never overwrites the list of PLUTO or MARS on the same laptop
## Not shown on the developer screen, but kept in the file: which Python runs them.
const Store = preload("res://scripts/core/store.gd")
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")

const FILE := "neurodash/settings.json"

const DEFAULTS := {
	"server_ip": "192.168.0.104",
	"server_port": 5000,
	"agent_port": 5055,
	"device_id": "SITAR",
	"client_id": "",
	"ghost_gap_ms": 40.0,
	"ghost_near_mm": 50.0,
	"copy_window_ms": 800.0,
	"confirm_ms": 35.0,
	"debug_readout": false,
	"bubble_float": true,
	"agent_script": "C:/agent.py",
	"sender_script": "C:/sender.py",
	"patients_file": "",
	"python": "python",
}
## The settings a change of which needs the agent started again.
const AGENT_KEYS := ["server_ip", "server_port", "agent_port", "device_id", "client_id",
	"agent_script", "sender_script", "patients_file"]
const INTS := ["server_port", "agent_port"]
const FLOATS := ["ghost_gap_ms", "ghost_near_mm", "copy_window_ms", "confirm_ms"]
const PATHS := ["agent_script", "sender_script", "patients_file"]

static var _values := {}
static var _loaded_root := ""


## All settings (defaults for anything missing).
static func all() -> Dictionary:
	_ensure()
	return _values.duplicate()


static func value(key: String) -> Variant:
	_ensure()
	return _values.get(key, DEFAULTS.get(key))


## Where the agent keeps this device's patient list: the setting, or one folder per device.
static func patients_file() -> String:
	var path := str(value("patients_file")).strip_edges()
	return path if path != "" else "C:/NeuroDash/%s/patients.json" % str(value("device_id")).strip_edges().to_upper()


## The laptop ID the server sees: the setting, or the computer's name.
static func client_id() -> String:
	var id := str(value("client_id")).strip_edges()
	return id if id != "" else Store.device_name()


## Why a value cannot be used ("" when it can).
static func problem(key: String, text: String) -> String:
	text = text.strip_edges()
	if key in INTS:
		if not text.is_valid_int() or text.to_int() < 1 or text.to_int() > 65535: return "a port is 1 to 65535"
	elif key in FLOATS:
		if not text.is_valid_float() or text.to_float() < 0.0: return "a number, 0 or more"
	elif key == "server_ip":
		if text == "" or " " in text: return "an address like 192.168.0.104"
	elif key == "device_id":
		if text == "": return "the device name the server knows"
	elif key in ["agent_script", "sender_script"]:
		if not FileAccess.file_exists(text): return "no such file on this laptop"
	elif key == "patients_file":
		# The agent writes it on its first sync: the folder is enough.
		if text != "" and not text.to_lower().ends_with(".json"): return "a .json file, or empty for C:/NeuroDash/<device>/patients.json"
	return ""


## Saves changed settings (texts from the developer screen are turned into numbers) and
## applies them. Returns the keys whose value changed.
static func save(changes: Dictionary) -> Array:
	_ensure()
	var changed := []
	for key in changes:
		var v: Variant = changes[key]
		if key in INTS: v = int(str(v).to_int())
		elif key in FLOATS: v = float(str(v).to_float())
		elif key in ["debug_readout", "bubble_float"]: v = bool(v)
		else: v = str(v).strip_edges()
		if key in PATHS: v = str(v).replace("\\", "/")
		if _values.get(key) != v:
			_values[key] = v
			changed.append(key)
	write()
	apply()
	return changed


## Writes the file, with where SITAR's data is, for the Python side.
static func write() -> void:
	_ensure()
	Store.ensure_dir(FILE.get_base_dir())
	var out := _values.duplicate()
	out["data_root"] = ProjectSettings.globalize_path(Store.root)
	# What the Python side uses, with "automatic" worked out (the settings themselves stay as set).
	out["client_name"] = client_id()
	out["patients_path"] = patients_file()
	var f := FileAccess.open(Store.path(FILE), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()


## The settings file as a path the Python side can open.
static func file_path() -> String:
	return ProjectSettings.globalize_path(Store.path(FILE))


## Puts the touch filter values into use.
static func apply() -> void:
	_ensure()
	TouchButtons.GHOST_GAP_MS = float(_values.ghost_gap_ms)
	TouchButtons.GHOST_NEAR_MM = float(_values.ghost_near_mm)
	TouchButtons.COPY_WINDOW_MS = float(_values.copy_window_ms)
	var guard := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("TouchGuard") if Engine.get_main_loop() is SceneTree else null
	if guard:
		guard.confirm_ms = int(_values.confirm_ms)
		guard.ghost_gap_ms = int(_values.ghost_gap_ms)
		guard.ghost_near_mm = float(_values.ghost_near_mm)


## Forgets what was read (tests point the data folder somewhere else).
static func reload() -> void:
	_loaded_root = ""
	_ensure()


static func _ensure() -> void:
	if _loaded_root == Store.root and not _values.is_empty(): return
	_loaded_root = Store.root
	_values = DEFAULTS.duplicate()
	var f := FileAccess.open(Store.path(FILE), FileAccess.READ) if Store.exists(FILE) else null
	if f == null: return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if data is Dictionary:
		for key in DEFAULTS:
			if data.has(key):
				var v: Variant = data[key]
				if key in INTS: v = int(v)
				elif key in FLOATS: v = float(v)
				elif key in ["debug_readout", "bubble_float"]: v = bool(v)
				else: v = str(v)
				_values[key] = v
