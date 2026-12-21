extends RefCounted
static var ui
static func attach(host) -> bool:
	if not is_instance_valid(ui) or ui.host != host:
		var script = load("res://guide/panel.gd")
		if script and script.can_instantiate():
			ui = script.new()
			ui.host = host
			host.call_deferred("add_child",ui)
	return true
static func ok() -> bool:
	return is_instance_valid(ui) and ui.is_inside_tree() and ui.local_play()
static func key_input(host,event) -> bool:
	if ok() and ui.host == host:
		return ui.handle_key(event)
	return false
static func start(state,value:bool) -> bool:
	if ok() and ui.host.state == state:
		ui.reset_run()
	return value
static func found(gem:Dictionary,state,notify:bool) -> Dictionary:
	if notify:
		got(gem.key,state)
	return gem
static func got(key:String,state) -> String:
	if ok() and ui.host.state == state:
		ui.call_deferred("pickup",key)
	return key
static func options(old:Array,state,pool:Array,exclude:Array) -> Array:
	if ok() and ui.host.state == state:
		return ui.choose(old,state,pool,exclude)
	return old
static func deal(old:Array,state,pool:Array) -> Array:
	if ok() and ui.host.state == state and state.forge_slot == "" and (ui.pool_on or not ui.active.is_empty()):
		var result=ui.choose(old,state,pool,[])
		if result!=old:old.assign(result)
	return old
static func pick(old:String,state,pool:Array) -> String:
	if ok() and ui.host.state == state and old != "":
		var out = ui.choose([old],state,pool,[])
		if out.size(): return out[0]
	return old
static func editing(panel) -> bool:
	return ok() and ui.station_panel==panel and is_instance_valid(ui.drawer) and ui.drawer.visible

static func crafted(result:Dictionary,slot:String) -> Dictionary:
	if ok() and slot!="":ui.apply_choice(result.entry,slot)
	return result

static func grade(original:int,base:String,steps:Array) -> int:
	if ok():
		var val = ui.grades.get(ui.slot_for(base),-1)
		if val >= 0:
			steps.fill(val)
			return val
	return original
static func wing(entry:Dictionary) -> Dictionary:
	if ok():
		ui.apply_choice(entry,"wings")
		if ui.grades.wings >= 0:entry.grade=ui.grades.wings
	return entry
static func quality(value:int) -> int:
	if ok() and ui.rune_grade >= 0: return ui.rune_grade
	return value
static func rune(entry:Dictionary) -> Dictionary:
	if ok() and ui.rune_on and ui.rune_key != "": entry.key = ui.rune_key
	return entry
static func shards(value:int) -> int:
	return value*2 if value > 0 and ok() and ui.boost and ui.flags.shards else value
static func material(value:int,id:String) -> int:
	if not ok() or not ui.boost or value <= 0: return value
	var kind = "set"
	if id.begins_with("blaze_"): kind = "blaze"
	elif id.begins_with("fang_") or id.begins_with("scale_"): kind = "punch"
	elif id.begins_with("bit:"): kind = "bits"
	elif id.contains(":") or id in ["fine","rare","epic","dark"]: return value
	return value*2 if ui.flags[kind] else value

static func normal_size() -> bool:
	return not FileAccess.file_exists(OS.get_executable_path().get_base_dir().path_join("RuneGuide.windowed"))
static func rect(value:Rect2i) -> Rect2i:
	if normal_size(): return value
	return Rect2i(value.position.clamp(Vector2i(8,32),Vector2i(60,72)),Vector2i(960,540))
static func screen_size(value:Vector2i) -> Vector2i:
	return value if normal_size() else Vector2i(960,540)
static func restore_wing(entry:Dictionary,raw:Dictionary) -> Dictionary:
	if raw.has("grade"):entry.grade=clampi(int(raw.grade),0,4)
	return entry
static func embers(value:int) -> int:
	return value*2 if value>0 and ok() and ui.boost and ui.flags.embers else value
static func station(panel):
	if ok():ui.attach_station(panel)
	return panel
static func effects(pool:Array,slot:String,taken:Array) -> Array:
	if ok() and ui.effects_on:
		for id in ui.effect_list:
			if id in pool and not taken.any(func(line):return line.get("id","")==id):return [id]
		for id in ui.effect_list:
			if id in pool:return [id]
	return pool
static func tower(entry:Dictionary,trial) -> Dictionary:
	if ok() and ui.host.state==trial.state:ui.tower_pick(entry)
	return entry
static func banked(entry:Dictionary,melted:int) -> Dictionary:
	if ok() and melted==0:ui.call_deferred("pickup",entry.key)
	return entry
