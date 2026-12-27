extends Node
## The CrazyGames SDK v3 (autoload "Portal"). Rule 3: nothing else calls the
## SDK. Active only in the CrazyGames web build (feature "crazygames"), and
## only where the page's SDK reports environment "crazygames" (their site) or
## "local" (localhost tests); on itch.io and everywhere else the SDK is
## "disabled" and this does nothing, so the game saves exactly as before.
## The SDK script and its init() live in the CrazyGames preset's head_include
## (window.petriCg.state = "pending" until init finishes).
##
## What it does:
## - gameplay_start / gameplay_stop when play starts or breaks (Main calls
##   set_playing every frame; only changes reach the SDK). The first
##   gameplayStart also marks the end of the "initial download" CrazyGames
##   measures for the mobile homepage.
## - happytime() on a win.
## - Cloud saves (Data module, "Progress Save" in the portal): the whole
##   Profile is one key. Once the SDK is ready, cloud_profile(p) hands Main the
##   cloud copy to merge with the local one (Profile.merge: nothing is lost);
##   every Save.write afterwards copies the save to the Data module too.
##   With no cloud copy yet, the local save is uploaded (migration).

signal cloud_profile(p: Profile)  # the cloud copy, once (null if there is none)
signal resolved  # the SDK finished starting (active or not)

const KEY := "petri_profile"
const READ_ERROR := "!error"  # what the page returns when reading the cloud save throws
const TIMEOUT_S := 6.0  # a slow or blocked SDK never holds the game longer than this

var state := "off"  # off (not this build) / pending / ready / disabled
var env := ""  # the SDK's environment once ready: crazygames or local
var _playing := false
var _wait := 0.0
var _hold := false  # don't write to the cloud: its copy isn't merged yet, or couldn't be read


func _ready() -> void:
	if not (OS.has_feature("web") and OS.has_feature("crazygames")):
		set_process(false)
		return
	state = "pending"
	Save.written.connect(_on_written)


func _process(delta: float) -> void:
	if state != "pending":
		set_process(false)
		return
	_wait += delta
	var s := str(JavaScriptBridge.eval("(window.petriCg && window.petriCg.state) || 'error'", true))
	if s == "pending" and _wait < TIMEOUT_S:
		return
	if s == "crazygames" or s == "local":
		state = "ready"
		env = s
		_load_cloud()
	else:
		state = "disabled"  # itch.io, other domains, no network, or init failed
	set_process(false)
	resolved.emit()


func active() -> bool:
	return state == "ready"


## Main calls this every frame with "the player is in control right now".
func set_playing(on: bool) -> void:
	if not active() or on == _playing:
		return
	_playing = on
	_call("game." + ("gameplayStart" if on else "gameplayStop") + "()")


## A big moment (a win). CrazyGames asks for it sparingly.
func happytime() -> void:
	if active():
		_call("game.happytime()")


func _call(expr: String) -> void:
	JavaScriptBridge.eval("(function(){try{window.CrazyGames.SDK.%s}catch(e){}})()" % expr, true)


func _load_cloud() -> void:
	var text: Variant = JavaScriptBridge.eval("(function(){try{return window.CrazyGames.SDK.data.getItem(%s)}catch(e){return '%s'}})()" % [JSON.stringify(KEY), READ_ERROR], true)
	var cloud: Profile = null
	if text is String and text != "" and text != READ_ERROR:
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			cloud = Profile.from_dict(parsed)
	# A failed or unreadable read is not "no save yet": uploading the local one over it could
	# wipe the player's progress (B-034), so this session leaves the cloud copy alone.
	var unread: bool = cloud == null and text is String and text != ""
	_hold = cloud != null or unread
	if unread:
		Analytics.event("cloud_unreadable", {"error": text == READ_ERROR})
	cloud_profile.emit(cloud)
	if cloud == null and not unread:
		_push(JSON.stringify(Save.profile.to_dict()))  # first time on the SDK: upload the local progress


## Main merged the cloud copy into the save: writes go to the cloud again.
func cloud_merged() -> void:
	_hold = false


func _on_written(json: String) -> void:
	if active() and not _hold:
		_push(json)


func _push(json: String) -> void:
	JavaScriptBridge.eval("(function(){try{window.CrazyGames.SDK.data.setItem(%s, %s)}catch(e){}})()" % [JSON.stringify(KEY), JSON.stringify(json)], true)
