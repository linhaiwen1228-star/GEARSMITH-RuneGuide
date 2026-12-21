extends Node
const B=preload("res://guide/bridge.gd")
var state
var net_session
var page="menu"
var errors=[]
func expect(x,title):
	print("PASS " if x else "FAIL ",title)
	if not x: errors.append(title)
func _ready():
	state=load("res://scripts/core/game_state.gd").new()
	B.attach(self)
	await get_tree().process_frame
	await get_tree().process_frame
	var u=B.ui
	expect(u.runes.size()==1248 and u.catalog.combos.size()==85,"catalog")
	expect(B.shards(7)==7 and B.material(3,"fang_0")==3,"default")
	u.boost=true
	expect(B.shards(7)==14 and B.material(3,"fang_0")==6 and B.material(1,"bit:test")==2 and B.material(1,"rare")==1,"material")
	u.flags.punch=false
	expect(B.material(3,"scale_0")==3 and B.material(2,"blaze_1")==4,"switch")
	u.boost=false
	var ev=InputEventKey.new()
	ev.pressed=true
	ev.keycode=KEY_TAB
	expect(not B.key_input(self,ev),"vanilla Tab")
	ev.keycode=96
	B.key_input(self,ev)
	expect(u.rootbox.visible and get_tree().paused,"open")
	for i in [0,1,4,5]:
		u.switch(i)
		await get_tree().process_frame
		print("page ",i," ",u.body.get_child_count()," card ",u.card.size)
	expect(u.atlas.size()>=1248 and u.by_crest.size()==46,"atlas loaded")
	expect(u.atlas.toxic_flame.recipes.size()>0 and u.atlas.toxic_flame.marks.has("venom"),"multi rune")
	for mode in range(4):
		u.atlas_home(mode)
		u.atlas_query=["毒火交织","焚毒","剧毒","导电"][mode]
		u.atlas_render()
		print("search ",mode," ",u.atlas_rows.get_child_count())
		expect(u.atlas_rows.get_child_count()>=2 and u.atlas_rows.get_child(1) is HBoxContainer,"filter "+str(mode))
	u.atlas_home(0)
	u.atlas_open("rune","toxic_flame")
	await get_tree().process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_executable_path().get_base_dir().path_join("atlas-detail.png"))
	u.atlas_open("combo",u.catalog.combos[0])
	if DisplayServer.get_name()!="headless":
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_executable_path().get_base_dir().path_join("atlas-combo.png"))
	u.atlas_sources("venom")
	u.atlas_back()
	u.atlas_back()
	u.atlas_open("crest","venom")
	u.atlas_back()
	expect(u.catalog.combos.all(func(c):return c.req.keys().all(func(t):return u.by_crest[t].size()>0)),"all recipes have sources")
	u.close_panel()
	expect(not get_tree().paused,"unpause")
	state.new_run(1234)
	print("run ",state.weapon_kind()," ",state.crest_counts())
	var tested=state.add_gem("poison",1,true)
	print("AUTO LOOT ",tested)
	await get_tree().process_frame
	await get_tree().process_frame
	print("AUTO TAB ",u.rootbox.visible," ",u.last_key)
	expect(not u.rootbox.visible and u.last_key=="poison","real pickup")
	expect(u.notice.visible and not get_tree().paused,"toast without pause")
	u.favorites=[u.catalog.combos[0].n]
	u.pickup("fire")
	u.pickup("toxic_flame")
	expect(not u.rootbox.visible and not get_tree().paused and u.notice.text.contains("焚毒"),"repeat pickup")
	var edge=get_viewport().get_visible_rect().size-u.notice.position-u.notice.size*u.notice.scale
	expect(edge.x>0 and edge.y>0 and edge.x<50 and edge.y<50,"bottom right")
	u._process(4.2)
	expect(not u.notice.visible,"auto hide")
	u.pickup_notice=false
	u.pickup("fire")
	expect(not u.notice.visible and not u.rootbox.visible,"mute")
	u.pickup_notice=true
	u.favorites=[]
	u.open_panel(0)
	expect(u.rootbox.visible and get_tree().paused,"manual access")
	u.close_panel()
	u.track(u.catalog.combos[0])
	var opts=u.choose(["frost","fire","thunder"],state,["poison","fire","frost","thunder","toxic_flame"],[])
	print("options ",opts)
	expect("fire" in opts and not "frost" in opts,"guide")
	state.crest_bonus={"venom":4,"flame":2}
	u.choose(["fire"],state,["fire"],[])
	expect(u.active.is_empty(),"auto release")
	state.crest_bonus={}
	u.pool_on=true
	u.allowed=["fire","frost"]
	print("choice ",u.choose(["poison","thunder"],state,["fire","frost"],[]))
	expect(u.choose(["poison","thunder"],state,["fire","frost"],[])==["fire","frost"],"ordered")
	var piece=state.equipped_item("weapon")
	print("FORGE PIECE ",piece.get("key",""))
	if not piece.is_empty():
		var options=state.forge_rune_offers(piece,1)
		print("FORGE OFFERS ",str(options).left(350))
	print("REWARD OFFERS ",state.rune_offers(3)," DROP ",state.rune_drop_key())
	u.pool_on=false
	expect(state.rune_offers(3).size()>0,"vanilla draw")
	var rng=RandomNumberGenerator.new()
	rng.seed=111
	for i in range(3):
		u.rune_on=true
		u.rune_key="fire"
		u.rune_grade=i
		var entry=u.sr.craft(rng,61,"").entry
		expect(entry.key=="fire" and entry.grade==i,"rune "+str(i))
	var vault=load("res://scripts/spire/spire_vault.gd").new()
	vault.shards=999
	var scythes=u.options_by_slot.weapon.filter(func(id):return u.pieces[id].title=="死神巨镰")
	print("scythes ",scythes)
	expect(scythes.size()>0,"死神巨镰 available")
	u.chosen.weapon=scythes[0] if scythes.size() else u.options_by_slot.weapon[-1]
	u.grades.weapon=4
	var we=vault.craft_gear(rng,"","weapon")
	print("weapon ",we)
	expect(not we.is_empty() and we.entry.grade==4 and we.entry.base==u.pieces[u.chosen.weapon].base and u.gear.name_of(we.entry)=="死神巨镰","weapon")
	for slot in ["head","body","boots"]:
		u.grades[slot]=1
		var e=u.gear.craft(rng,99,"",slot)
		expect(e.entry.grade==1,"equipment "+slot)
	var w=load("res://scripts/spire/spire_sets.gd")
	u.grades.wings=2
	var wing=w.craft(rng,22,"bloodmoon","wings")
	expect(not wing.is_empty() and wing.entry.grade==2,"wings")
	for slot in u.grades:
		var count=0
		var bad=[]
		for key in u.options_by_slot[slot]:
			u.chosen[slot]=key
			var spec=u.pieces[key]
			var made=w.craft(rng,22,"bloodmoon",slot) if slot=="wings" else u.gear.craft(rng,99,"",slot)
			var item=made.entry
			var clean=vault._clean_gear(item)
			if clean is Dictionary and clean.base==spec.base and clean.get("look","")==spec.look and clean.grade==u.grades[slot] and u.gear.name_of(clean)==spec.title and u.gear.run_name(u.gear.to_run_item(clean,{},75))==spec.title:
				count+=1
			else:bad.append([key,spec.title,u.gear.name_of(item)])
		print("CHOICE ",slot," ",count," failures ",bad.slice(0,3))
		expect(count>0 and bad.is_empty(),"all "+slot+" reload")
	u.chosen.clear()
	var vr=vault.craft_rune(rng)
	print("VAULT RUNE ",vr)
	expect(B.restore_wing({"grade":3},{"grade":2}).grade==2,"wings reload")
	u.boost=true
	var before=state.run_embers
	state.earn_embers(7)
	expect(state.run_embers==before+14,"ember payout")
	u.boost=false
	u.allowed.clear()
	u.active=u.catalog.combos[0]
	u.keep=true
	u.finish()
	expect(not u.active.is_empty(),"keep tracking")
	var sample={"key":"frost","crest":"ice","effect_crest":""}
	u.tower_pick(sample)
	expect(u.atlas[sample.key].marks.has("venom") and u.atlas[sample.key].marks.has("flame") and sample.crest=="venom","tower priority")
	u.pool_on=true
	u.marks_deny=["venom"]
	expect(u.rank_key("toxic_flame",{})<0,"block")
	u.reset_run()
	expect(not u.pool_on and u.marks_deny.is_empty(),"run reset")
	var entry=we.entry
	var ids=u.affixes.pool("weapon",u.gear.weapon_item(entry),[])
	u.effects_on=true
	u.effect_list=[ids[-1]]
	entry.enhance=1
	u.gear.fill_lines(entry,rng)
	expect(entry.lines[0].id==ids[-1],"enhance affix")
	u.effect_list=[ids[0]]
	u.gear.reroll(entry,rng)
	expect(entry.lines[0].id==ids[0],"reroll affix")
	var meta=load("res://scripts/meta/meta_progress.gd").new()
	meta.spire.shards=222
	var panel=load("res://scripts/spire/spire_forge_ui.gd").new()
	add_child(panel)
	panel.setup(meta,null,"anvil",false,"weapon")
	B.station(panel)
	for mode in ["forge","enhance","reroll","carve"]:
		if mode=="carve":panel.set_page("carve")
		else:panel.tab=mode
		u.refresh_station()
		u.toggle_drawer()
		if mode=="forge":
			for part in ["head","body","boots","weapon"]:
				u.edit_piece(part)
				u.dock_choose(scythes[0] if part=="weapon" and scythes.size() else u.options_by_slot[part][0])
				expect(panel.slot()==part,"select "+part)
			panel.update_tip()
		await get_tree().process_frame
		await get_tree().process_frame
		print("DOCK ",mode," ",u.drawer.size," ",panel.size," ",u.dock_button.text)
		expect(u.drawer.visible and u.dock_rows.get_child_count()>1 and u.drawer.size.y<=490,mode+" dock")
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OS.get_executable_path().get_base_dir().path_join("dock-"+mode+".png"))
		u.dock_search.text=["弓","暴击","攻速","毒火交织"][["forge","enhance","reroll","carve"].find(mode)]
		u.dock_search.text_changed.emit(u.dock_search.text)
		expect(u.dock_rows.get_child_count()>1,"search "+mode)
		expect(not panel.is_processing_input(),"keyboard guarded "+mode)
		u.close_drawer()
	print("RESULT ",errors)
	get_tree().quit()
