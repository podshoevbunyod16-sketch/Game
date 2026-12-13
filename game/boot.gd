extends Node
## Entry scene. Loads the persistent shell (main menu <-> match) and applies
## command-line headless test hooks:
##   -- --test=smoke         run the deterministic simulation smoke test, quit
##   -- --test=capture       run a scripted match and save screenshots, quit
##   -- --auto-start         boot straight into a 1v1 match (screenshots/CI)

const ShellScript := preload("res://game/shell.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var test := ""
	var auto_start := false
	for a in args:
		if a.begins_with("--test="):
			test = a.trim_prefix("--test=")
		elif a == "--auto-start":
			auto_start = true
	if test == "smoke":
		var runner := preload("res://game/tests/smoke_test.gd").new()
		add_child(runner)
		await runner.run()
		get_tree().quit(0 if runner.failed == 0 else 1)
		return
	var shell = ShellScript.new()
	add_child(shell)
	if test == "capture":
		var cap := preload("res://game/tests/capture_test.gd").new()
		cap.shell = shell
		add_child(cap)
		await cap.run()
		get_tree().quit(0 if cap.failed == 0 else 1)
		return
	shell.show_menu(auto_start)
