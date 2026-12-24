class_name RTGLog
extends RefCounted
## Diagnostics for the plugin. Every message is gated by RTG_DEBUG=1 (or the
## deprecated GRT_DEBUG=1) in the environment, so a normal run prints nothing and pays one environment lookup
## only where a caller already does something noteworthy.

static func debug(message: String) -> void:
	if OS.get_environment("RTG_DEBUG") == "1" or OS.get_environment("GRT_DEBUG") == "1":
		print("RTG DEBUG: " + message)
