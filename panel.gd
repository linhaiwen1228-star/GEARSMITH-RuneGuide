extends CanvasLayer
var station_panel
var favorites=[]
var keep=false
var completed=false
var marks_allow=[]
var marks_deny=[]
var show_marks=true
var effects_on=false
var effect_list=[]
var affixes
var effect_rows
var effect_search=""
var host
var catalog = {}
var runes = {}
var names = {}
var crests = {}
var active = {}
var last_key = ""
var recent = []
var pickup_notice = true
var pool_on = false
var allowed = []
var denied = []
var chosen={}
var options_by_slot={}
var pieces={}
var edit_slot="weapon"
var rune_on = false
var rune_key = ""
var rune_grade = -1
var grades = {"weapon":-1,"head":-1,"body":-1,"boots":-1,"wings":-1}
var flags = {"embers":true,"shards":true,"blaze":true,"punch":true,"set":true,"bits":true}
var boost = false
var gear
var items
var sr
var gems
var gear_keys = []
var rune_keys = []
var card
var rootbox
var notice
var body
var tabs
var prev_pause = false
var old_mouse
var query = ""
var current = 0
var focus_key = ""
var list_page = 0
var list_box
var search
var msg_time = 0.0
var tick = 0.0
var last_button
var run_started = false
var pool_msg = ""
var gear_labels = ["随机","白色","蓝色","紫色","金色","暗金"]
var rlabels = ["随机","普通","稀有","传说"]
var sea = Color("78e4cc")
var gold = Color("ffcc78")
var ink = Color("e3eef9")
var dim = Color("a6c1d6")
var cfg = "user://RuneGuide.cfg"

func local_play():
	if not is_instance_valid(host): return false
	var net = host.get("net_session")
	return net == null or not net.active()

func _ready():
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://guide/catalog.json"))
	for r in catalog.runes: runes[r.k] = r
	for c in catalog.crests:
		names[c.k] = c.n.trim_suffix("纹章")
		crests[c.k] = c
	affixes=load("res://scripts/spire/spire_affixes.gd")
	gear = load("res://scripts/spire/spire_gear.gd")
	items = load("res://scripts/data/item_catalog.gd")
	sr = load("res://scripts/spire/spire_runes.gd")
	gems = load("res://scripts/data/gem_catalog.gd")
	gear_keys = gear.bases("weapon")
	rune_keys = sr.keys()
	init_atlas()
	load_pieces()
	if not rune_keys.is_empty(): rune_key = rune_keys[0]
	for j in range(gear.GRADE_KEYS.size()):
		var s = tr(gear.GRADE_KEYS[j])
		if s != gear.GRADE_KEYS[j]: gear_labels[j+1] = s
	for j in range(sr.GRADE_KEYS.size()):
		var s = tr(sr.GRADE_KEYS[j])
		if s != sr.GRADE_KEYS[j]: rlabels[j+1] = s
	var f = ConfigFile.new()
	if f.load(cfg) == OK:
		favorites=f.get_value("options","favorites",[])
		boost = f.get_value("options","boost",false)
		pickup_notice = f.get_value("options","pickup_notice",true)
		for k in flags: flags[k] = f.get_value("materials",k,true)
	rootbox = ColorRect.new()
	rootbox.color = Color(0.012,0.027,0.048,0.76)
	add_child(rootbox)
	rootbox.hide()
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel",style("102236",14,18))
	rootbox.add_child(card)
	var v = stack(card)
	var head = row(v)
	label(head,"符文向导",24,sea)
	label(head,"   /   GEARSMITH   ·   图鉴版",14,dim).size_flags_horizontal=3
	button(head,"关闭  ` / ~",close_panel)
	tabs = row(v)
	var sc = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = 3
	v.add_child(sc)
	body = stack(sc)
	body.size_flags_horizontal = 3
	notice = Label.new()
	notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
	notice.add_theme_stylebox_override("normal",style("102236ed",8,10))
	notice.add_theme_font_size_override("font_size",16)
	notice.add_theme_color_override("font_color",sea)
	add_child(notice)
	notice.hide()
	resize()
	get_viewport().size_changed.connect(resize)
	get_window().window_input.connect(early_event)
	notify("符文向导已加载   ·   ` / ~ 打开面板   /   I 角色",4.0)
	print("[RuneGuide] ready ",runes.size()," runes, ",gear_keys.size()," weapon bases, ",rune_keys.size()," tower runes")

func hotkey(event):
	return event.keycode in [96,126] or event.physical_keycode==96 or event.unicode in [96,126]

func early_event(event):
	if not is_instance_valid(rootbox):return
	if not (event is InputEventKey) or not local_play() or event.echo or not event.pressed:return
	if is_instance_valid(drawer) and drawer.visible and (hotkey(event) or event.keycode==KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		close_drawer()
		return
	if hotkey(event) and not rootbox.visible:
		handle_key(event)
	elif rootbox.visible and (hotkey(event) or event.keycode==KEY_ESCAPE):
		last_button=event
		get_viewport().set_input_as_handled()
		close_panel()

func resize():
	var sz = get_viewport().get_visible_rect().size
	var sc = minf(sz.x / 1100.0,sz.y / 650.0)
	if sc <= 0: return
	rootbox.scale = Vector2.ONE*sc
	rootbox.size = sz/sc
	card.size = Vector2(1030,606)
	card.position = (rootbox.size-card.size)*0.5
	notice.scale = Vector2.ONE*sc
	place_notice()

func place_notice():
	var sz=get_viewport().get_visible_rect().size
	notice.position=sz-(notice.size+Vector2(18,20))*notice.scale

func style(bg,r=6,m=7):
	var s = StyleBoxFlat.new()
	s.bg_color=Color(bg)
	s.set_corner_radius_all(r)
	s.set_content_margin_all(m)
	return s

func stack(parent):
	var v=VBoxContainer.new()
	v.add_theme_constant_override("separation",8)
	parent.add_child(v)
	return v

func row(parent):
	var h=HBoxContainer.new()
	h.add_theme_constant_override("separation",8)
	parent.add_child(h)
	return h

func label(parent,text,fs=17,color=Color.WHITE,wrap=false):
	var l=Label.new()
	l.text=text
	l.add_theme_font_size_override("font_size",fs)
	l.add_theme_color_override("font_color",color)
	if wrap:
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal=3
	parent.add_child(l)
	return l

func button(parent,text,fn,on=false):
	var b=Button.new()
	b.text=text
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("normal",style("146b68" if on else "223e56",6,8))
	b.add_theme_stylebox_override("hover",style("305976",6,8))
	b.add_theme_stylebox_override("pressed",style("108378",6,8))
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func clear_box(node):
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()

func save_flags():
	var f=ConfigFile.new()
	f.set_value("options","favorites",favorites)
	f.set_value("options","boost",boost)
	f.set_value("options","pickup_notice",pickup_notice)
	for k in flags: f.set_value("materials",k,flags[k])
	f.save(cfg)

func reset_run():
	active={}
	last_key=""
	recent.clear()
	focus_key=""
	completed=false
	keep=false
	if run_started:
		marks_allow.clear()
		marks_deny.clear()
		allowed.clear()
		denied.clear()
		pool_on=false
	run_started=true
	pool_msg=""

func slot_for(base):
	return str(items.ITEMS.get(base,{}).get("slot",""))
func is_weapon(base):
	return slot_for(base)=="weapon"
func rn(k):
	if runes.has(k):return runes[k].n
	return tr(gems.name_key(k)) if gems!=null else str(k)
func tags(k):
	var a=[]
	for t in atlas.get(k,{}).get("marks",[]): a.append(names.get(t,t))
	return " · ".join(a)
func counts():
	if host.state == null: return {}
	return host.state.crest_counts()
func missing(c,n):
	var d=0
	for k in c.req: d+=maxi(0,int(c.req[k])-int(n.get(k,0)))
	return d
func progress(c,n):
	var parts=[]
	for k in c.req: parts.append("%s  %d/%d" % [names.get(k,k),int(n.get(k,0)),int(c.req[k])])
	return "    +    ".join(parts)
func matches(c,key):
	if key=="": return true
	for t in atlas.get(key,{}).get("marks",[]):
		if c.req.has(t): return true
	return false

func pickup(k):
	if not local_play() or not atlas.has(k): return
	last_key=k
	recent.erase(k)
	recent.push_front(k)
	if recent.size()>24: recent.pop_back()
	var n=counts()
	if not active.is_empty() and missing(active,n)==0 and not completed:
		finish()
		return
	if not pickup_notice:return
	var best={}
	var best_score=10000
	for c in atlas[k].recipes:
		var score=missing(c,n)
		if c.n in favorites:score-=20
		if c==active:score-=50
		if score<best_score:
			best=c
			best_score=score
	var line="获得  "+rn(k)+"    "+tags(k)
	if not best.is_empty():
		var gaps=[]
		for t in best.req:
			var gap=int(best.req[t])-int(n.get(t,0))
			if gap>0:gaps.append(names.get(t,t)+"×"+str(gap))
		var badge="追踪 · " if best==active else ("★ " if best.n in favorites else "")
		line+="\n"+badge+best.n+"    "+("还缺 "+"、".join(gaps) if gaps.size() else "已激活")
	notify(line,4)

func finish():
	if keep:
		if not completed:notify("已激活 "+active.n+"  ·  继续锁定，可随时切换",4)
		completed=true
		return
	notify("已激活 "+active.n+"    ·    下一次选择将重新推荐",4)
	active={}
	pool_msg=""

func choose(old,state,pool,exclude):
	if old.is_empty(): return old
	var n=state.crest_counts()
	if not active.is_empty() and missing(active,n)==0: finish()
	if active.is_empty() and not pool_on: return old
	var choices={}
	var owned=state.owned_rune_keys()
	var kind=state.school if state.school!="" else state.weapon_kind()
	for k in pool+old:
		if choices.has(k) or k in exclude or k in owned or not atlas.has(k):continue
		if not gems.fits_weapon(k,kind) or state.rune_locked(k):continue
		var rank=rank_key(k,n)
		if rank>=0:choices[k]=rank
	var valid=choices.keys()
	if valid.is_empty():
		pool_msg="没有合法候选，保留原版以免卡关。请调整屏蔽或路线。"
		notify(pool_msg,4)
		return old
	pool_msg=""
	valid.sort_custom(func(a,b):return choices[a]>choices[b])
	if active.is_empty() and allowed.is_empty():
		var kept=old.filter(func(k):return choices.has(k))
		for k in valid:
			if kept.size()>=old.size():break
			if k not in kept:kept.append(k)
		return kept
	if not active.is_empty() and choices[valid[0]]>=100:
		valid=valid.filter(func(k):return choices[k]>=100)
	return valid.slice(0,old.size())

func rank_key(k,n):
	var marks=atlas[k].marks
	var score=0.0
	if pool_on:
		if k in denied or (allowed.size() and k not in allowed):return -1
		if marks.any(func(t):return t in marks_deny):return -1
		if marks_allow.size() and not marks.any(func(t):return t in marks_allow):return -1
		if k in allowed:score+=1.0-float(allowed.find(k))/2000.0
	if not active.is_empty():
		var related=false
		for t in marks:
			if not active.req.has(t):continue
			related=true
			score+=5
			var gap=int(active.req[t])-int(n.get(t,0))
			if gap>0:score+=100+gap
		if not related:return -1
	return score

func tower_pick(entry):
	if not pool_on and active.is_empty():return
	var n=counts()
	if not active.is_empty() and missing(active,n)==0:finish()
	if not pool_on and active.is_empty():return
	var best=-1.0
	var pick=""
	for k in [entry.key]+rune_keys:
		if not atlas.has(k):continue
		var score=rank_key(k,n)
		if score>best:
			best=score
			pick=k
	if pick=="":
		notify("本轮没有符合条件的塔内符文，保留原掉落",4)
		return
	entry.key=pick
	var extra=[]
	for t in names:
		if pool_on and (t in marks_deny or (marks_allow.size() and t not in marks_allow)):continue
		if active.is_empty() or active.req.has(t):extra.append(t)
	if extra.is_empty():return
	if not active.is_empty():extra.sort_custom(func(a,b):return active.req[a]-n.get(a,0)>active.req[b]-n.get(b,0))
	for field in ["crest","effect_crest"]:
		if entry.get(field,"")!="" and (not active.is_empty() or entry[field] not in extra):entry[field]=extra[0]

func notify(s,secs):
	if not is_instance_valid(notice):return
	notice.text=s
	notice.reset_size()
	place_notice()
	msg_time=secs
	notice.visible=not rootbox.visible and not (is_instance_valid(drawer) and drawer.visible)

func _process(delta):
	tick+=delta
	msg_time-=delta
	if tick<0.25: return
	tick=0
	refresh_station()
	if not local_play():
		if rootbox.visible: close_panel()
		notice.hide()
		return
	if rootbox.visible or (is_instance_valid(drawer) and drawer.visible): notice.hide()
	elif msg_time>0: notice.show()
	else:
		notice.hide()
		if not active.is_empty() and not completed and missing(active,counts())==0:finish()

func handle_key(event):
	if event==last_button:return true
	if rootbox.visible:return true
	if event is InputEventKey and event.pressed and not event.echo and hotkey(event):
		last_button=event
		get_viewport().set_input_as_handled()
		focus_key=""
		open_panel(0)
		return true
	return false

func open_panel(idx):
	if not rootbox.visible:
		prev_pause=get_tree().paused
		old_mouse=Input.mouse_mode
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		get_tree().paused=true
		rootbox.show()
		notice.hide()
	resize()
	switch(idx)

func close_panel():
	if not rootbox.visible:return
	rootbox.hide()
	get_tree().paused=prev_pause
	Input.mouse_mode=old_mouse

func _exit_tree():
	if is_instance_valid(rootbox) and rootbox.visible:close_panel()

func switch(idx):
	current=idx
	query=""
	list_page=0
	clear_box(tabs)
	clear_box(body)
	var tt={0:"合成路线",1:"本局符文池",4:"材料倍率",5:"符文图鉴"}
	for i in [0,1,4,5]:
		button(tabs,tt[i],switch.bind(i),current==i).size_flags_horizontal=3
	body.get_parent().scroll_vertical=0
	match idx:
		0: routes()
		1: library()
		4: materials()
		5: atlas_home()
func bookmark(c):
	if c.n in favorites:favorites.erase(c.n)
	else:favorites.append(c.n)
	save_flags()
	if current==5:atlas_detail("combo",c)
	else:switch(0)

func reserves():
	var out=[]
	var state=host.state
	if state==null:return out
	for e in state.gems+state.waiting_runes:
		if e.get("key","") in atlas:out.append(e.key)
	for piece in state.bag():
		for e in piece.get("sockets",[])+items.engravings(piece):
			if e is Dictionary and e.get("key","") in atlas:out.append(e.key)
	var trial=host.get("trial")
	if is_instance_valid(trial):
		var climb=load("res://scripts/spire/spire_run.gd").climb(trial)
		for e in climb.get("loot",{}).get("runes",[]):
			if e is Dictionary and e.get("key","") in atlas:out.append(e.key)
	if state.meta!=null and state.meta.spire!=null:
		var vault=state.meta.spire
		for e in vault.runes:
			if e.key in atlas and vault.host_of(e.uid)==0:out.append(e.key)
	return out

func routes():
	var top=row(body)
	button(top,"右下角提示  "+("开" if pickup_notice else "关"),func():
		pickup_notice=not pickup_notice
		save_flags()
		switch(0),pickup_notice)
	button(top,"全部组合",func():
		focus_key=""
		switch(0),focus_key=="")
	if not recent.is_empty():
		var opts=["最近获得"]
		for k in recent:opts.append(rn(k)+"  "+tags(k))
		select(top,opts,recent.find(focus_key)+1,func(i):
			focus_key=recent[i-1] if i else ""
			switch(0))
	if not active.is_empty():
		button(top,"取消追踪 · "+active.n,func():
			active={}
			switch(0),true)
	if focus_key!="": label(body,"当前符文   "+rn(focus_key)+"     "+tags(focus_key),18,gold)
	var n=counts()
	var stored=reserves()
	var bar=row(body)
	button(bar,"达成后 "+("继续锁定" if keep else "自动解除"),func():
		keep=not keep
		if not keep and completed:finish()
		switch(0),keep)
	button(bar,"纹章 2 / 4 / 6 点",func():
		switch(5)
		atlas_home(2))
	if stored.size():
		select(bar,["背包 / 库存 %d 枚"%stored.size()]+stored.map(func(k):return rn(k)),0,func(i):
			if i>0:view_key(stored[i-1]))
	var worn=[]
	for t in n:
		if names.has(t):worn.append(names[t]+" ×"+str(n[t]))
	label(body,"已生效   "+("  ·  ".join(worn) if worn.size() else "暂无纹章")+"    /    背包未装备不计入",15,dim,true)
	var rows=catalog.combos.filter(func(c):return matches(c,focus_key))
	rows.sort_custom(func(a,b):
		if (a.n in favorites)!=(b.n in favorites):return a.n in favorites
		var x=missing(a,n)
		var y=missing(b,n)
		if x==0: x=99
		if y==0: y=99
		return x<y)
	if not active.is_empty():label(body,"追踪中   "+active.n+"     "+progress(active,n),17,sea)
	if pool_msg!="":label(body,pool_msg,16,gold)
	label(body,"收藏优先，其余按缺口排序。追踪后优先补齐缺少的纹章，双纹章优先。",15,dim,true)
	var stock={}
	for k in stored:
		if stock.has(k):continue
		stock[k]=atlas[k].marks
	for c in rows:
		var box=PanelContainer.new()
		box.add_theme_stylebox_override("panel",style("1b344b",7,9))
		body.add_child(box)
		var v=stack(box)
		var h=row(v)
		var gap=missing(c,n)
		label(h,c.n,19,gold if gap else sea).custom_minimum_size.x=114
		label(h,progress(c,n),16,ink,true)
		button(h,"★ 收藏" if c.n in favorites else "☆ 收藏",bookmark.bind(c),c.n in favorites)
		if gap>0:button(h,"追踪   缺 %d 点"%gap,track.bind(c),active==c)
		else:button(h,"继续锁定",lock_done.bind(c),active==c)
		label(v,c.d,16,ink,true)
		var spare=stock.keys().filter(func(k):return atlas[k].marks.any(func(t):return c.req.has(t) and n.get(t,0)<c.req[t]))
		if spare.size():label(v,"可用库存   "+"、".join(spare.slice(0,6).map(func(k):return rn(k))),15,sea,true)
	if rows.is_empty(): label(body,"此符文无跨纹章组合。",17,dim)
	if focus_key!="" and atlas.has(focus_key):
		for k in atlas[focus_key].marks:
			if not crests.has(k):continue
			var c=crests[k]
			label(body,c.n+"   ·   当前 %d 点"%int(n.get(k,0)),19,sea)
			for t in c.tiers:
				for line in t.lines:
					var branch=""
					for b in c.branches:
						if b.k==line.b:branch=b.n+"   "
					label(body,"%d 点   "%int(t.n)+branch+line.x,16,ink,true)

func lock_done(c):
	keep=true
	track(c)

func track(c):
	completed=false
	active=c
	close_panel()
	notify("开始追踪  "+c.n+"     "+progress(c,counts()),3)

func select(p,values,idx,fn):
	var o=OptionButton.new()
	o.add_theme_font_size_override("font_size",17)
	o.custom_minimum_size=Vector2(110,34)
	o.focus_mode=Control.FOCUS_NONE
	for x in values:o.add_item(str(x))
	o.select(maxi(0,idx))
	o.item_selected.connect(fn)
	p.add_child(o)
	return o

var drawer
var dock
var dock_button
var dock_search
var dock_rows
var dock_mode=""
var dock_query=""
var dock_page=0
var input_was=false
var slot_names={"weapon":"武器","head":"头盔","body":"胸甲","boots":"鞋子","wings":"翅膀"}

func load_pieces():
	var styles=load("res://scripts/spire/spire_bases.gd")
	for slot in grades:
		var keys=[]
		var bases=gear.bases(slot) if slot!="wings" else items.WINGS.filter(func(k):return gear.wings_ok(k))
		for k in bases:
			var id="base/"+k
			pieces[id]={"slot":slot,"base":k,"look":"","title":tr(items.name_key(k))}
			keys.append(id)
		if slot!="wings":
			for look in styles.looks(slot):
				var key=styles.host(look)
				var id="look/"+look
				var title=tr(styles.name_key(look))
				if title.begins_with("SPIRE_BASE_"):continue
				pieces[id]={"slot":slot,"base":key,"look":look,"title":title}
				keys.append(id)
		options_by_slot[slot]=keys

func apply_choice(entry,slot):
	if not chosen.has(slot):return
	var spec=pieces[chosen[slot]]
	if spec.slot!=slot or gear.slot_of(entry)!=slot:return
	entry.base=spec.base
	if spec.look=="":entry.erase("look")
	else:entry.look=spec.look
	if slot!="wings":entry.custom=gear.clean_text(spec.title,gear.NAME_MAX)

func working_slot():
	return station_panel.set_part if station_panel.set_pick!="" else station_panel.slot()

func edit_piece(slot):
	edit_slot=slot
	dock_query=""
	dock_page=0
	render_dock()

func choose_part():
	var s=station_panel
	if s.set_pick!="":
		if edit_slot!="weapon" and edit_slot!=s.set_part:s.choose_set_part(edit_slot)
	elif edit_slot in items.SLOTS and edit_slot!=s.slot():
		s.set_slot(items.SLOTS.find(edit_slot))

func attach_station(panel):
	station_panel=panel
	dock_button=button(panel,"",toggle_drawer,true)
	dock_button.z_index=100
	dock_button.add_theme_font_size_override("font_size",13)
	dock_button.position=Vector2(326,6)
	dock_button.custom_minimum_size=Vector2(300,32)
	drawer=PanelContainer.new()
	drawer.z_index=101
	drawer.add_theme_stylebox_override("panel",style("151320",6,12))
	panel.add_child(drawer)
	drawer.position=Vector2(166,46)
	drawer.size=Vector2(628,462)
	drawer.hide()
	dock=stack(drawer)
	dock_mode=""
	refresh_station()

func refresh_station():
	if not is_instance_valid(station_panel) or not is_instance_valid(dock_button):return
	var s=station_panel
	dock_button.visible=local_play() and s.page in ["anvil","carve"] and not s.view_only
	var mode="carve" if s.page=="carve" else s.tab
	if dock_mode!=mode or not dock_button.visible:
		if drawer.visible:close_drawer()
		dock_mode=mode
	var summary="随机"
	if mode=="carve":
		summary=(rn(rune_key) if rune_on else "随机符文")+" · "+rlabels[rune_grade+1]
	elif mode=="forge":
		var slot=working_slot()
		var name=pieces[chosen[slot]].title if chosen.has(slot) else "随机"+slot_names.get(slot,slot)
		summary=name+" · "+gear_labels[grades.get(slot,-1)+1]
	else:summary="已选 %d 项"%effect_list.size() if effects_on else "随机词条"
	dock_button.text=("收起设置" if drawer.visible else {"forge":"自定义锻造","enhance":"强化词条","reroll":"洗练词条","carve":"自定义刻字"}.get(mode,"装备词条"))+"   /   "+summary

func close_drawer():
	if not is_instance_valid(drawer):return
	drawer.hide()
	station_panel.set_process_input(input_was)
	refresh_station()

func toggle_drawer():
	if drawer.visible:
		close_drawer()
		return
	if station_panel.input_blocked():return
	if dock_mode=="forge":edit_slot=working_slot()
	station_panel._tip.hide_item()
	station_panel._tip_key=""
	input_was=station_panel.is_processing_input()
	station_panel.set_process_input(false)
	dock_query=""
	dock_page=0
	notice.hide()
	drawer.show()
	render_dock()
	refresh_station()

func render_dock():
	clear_box(dock)
	var h=row(dock)
	label(h,{"forge":"黑铁砧   /   锻造","carve":"刻字台   /   刻撰","enhance":"黑铁砧   /   强化","reroll":"黑铁砧   /   洗练"}.get(dock_mode,"装备效果"),18,gold).size_flags_horizontal=3
	button(h,"完成设置",close_drawer,true)
	var w=row(dock)
	if dock_mode=="forge":
		for slot in slot_names:
			button(w,slot_names[slot]+(" ✓" if chosen.has(slot) else ""),edit_piece.bind(slot),slot==edit_slot).size_flags_horizontal=3
		button(w,"全部随机",func():
			chosen.clear()
			for k in grades:grades[k]=-1
			render_dock())
		var r=row(dock)
		var fixed=chosen.has(edit_slot)
		label(r,pieces[chosen[edit_slot]].title if fixed else "随机"+slot_names[edit_slot],16,sea,true)
		button(r,"恢复随机款式",func():
			chosen.erase(edit_slot)
			render_dock())
		label(r,"品级",15,ink)
		select(r,gear_labels,grades[edit_slot]+1,change_grade.bind(edit_slot))
		var hint="选择款式会切换锻造部位。神器模具按原版锻造。"
		if edit_slot=="wings":hint="翅膀需放入套装材料并选择翅膀部位，普通锻造无法制作。"
		elif edit_slot=="weapon" and station_panel.set_pick!="":hint="请先卸下套装材料，再锻造武器。"
		label(dock,hint,14,gold,true)
	elif dock_mode=="carve":
		button(w,"指定符文 "+("开" if rune_on else "关"),func():
			rune_on=not rune_on
			render_dock(),rune_on)
		label(w,rn(rune_key),16,sea,true)
		label(w,"品级",15,ink)
		select(w,rlabels,rune_grade+1,func(i):rune_grade=i-1)
	else:
		button(w,"指定词条 "+("开" if effects_on else "关"),func():
			effects_on=not effects_on
			render_dock(),effects_on)
		label(w,"按勾选顺序优先，保留锁定和部位限制",14,dim,true)
		button(w,"清空",func():
			effect_list.clear()
			render_dock())
		label(dock,"数值为示例。强化新增词条或洗练时生效，数值仍由游戏决定。",14,gold,true)
	dock_search=LineEdit.new()
	dock_search.placeholder_text={"forge":"搜索当前部位的装备名或类型","carve":"搜索符文名、纹章、效果"}.get(dock_mode,"搜索词条效果，例如暴击、攻速、生命")
	dock_search.text=dock_query
	dock.add_child(dock_search)
	dock_search.text_changed.connect(func(q):
		dock_query=q.strip_edges()
		dock_page=0
		render_results())
	dock_rows=stack(dock)
	render_results()

func change_grade(i,k):
	grades[k]=i-1

func goto_dock(i):
	dock_page=i
	render_results()

func dock_choose(k):
	if dock_mode=="carve":
		rune_on=true
		rune_key=k
	elif dock_mode=="forge":
		chosen[edit_slot]=k
		choose_part()
	elif k in effect_list:effect_list.erase(k)
	else:
		effect_list.append(k)
		effects_on=true
	render_dock()

func render_results():
	clear_box(dock_rows)
	var rows={}
	var src=options_by_slot[edit_slot] if dock_mode=="forge" else (rune_keys if dock_mode=="carve" else affixes.LINES.keys())
	for k in src:
		var title=""
		var details=""
		if dock_mode=="forge":
			var spec=pieces[k]
			title=spec.title
			details=str(items.ITEMS[spec.base].get("kind",""))
			if spec.look!="":title+="   ·   "+tr(items.name_key(spec.base))+"外观"
		elif dock_mode=="carve":
			title=rn(k)+"   "+tags(k)
			details=atlas[k].effect+" "+atlas[k].type
		else:
			title=affixes.text({"id":k,"roll":1.0,"element":1},2,1)
			if k==affixes.ELEMENT:title="武器元素（随机元素）"
			var slots=[]
			for s in affixes.spec(k).get("slots",items.SLOTS):slots.append(slot_names.get(s,s))
			details=" / ".join(slots)
			title+="   ·   "+details
		if dock_query=="" or (title+details+k).containsn(dock_query):rows[k]=[title,details]
	var limit=4 if dock_mode=="forge" else 5
	var pages=maxi(1,ceili(float(rows.size())/limit))
	dock_page=clampi(dock_page,0,pages-1)
	var bar=row(dock_rows)
	button(bar,"上一页",goto_dock.bind(dock_page-1))
	label(bar,"%d / %d    共 %d 项"%[dock_page+1,pages,rows.size()],14,dim)
	button(bar,"下一页",goto_dock.bind(dock_page+1))
	for k in rows.keys().slice(dock_page*limit,(dock_page+1)*limit):
		var line=row(dock_rows)
		var l=label(line,rows[k][0],15,ink)
		l.clip_text=true
		l.size_flags_horizontal=3
		l.tooltip_text=rows[k][0]+"  "+rows[k][1]
		var selected=(chosen.get(edit_slot,"")==k) if dock_mode=="forge" else ((rune_on and k==rune_key) if dock_mode=="carve" else k in effect_list)
		button(line,("优先 %d"%(effect_list.find(k)+1) if k in effect_list else "已指定") if selected else "选择",dock_choose.bind(k),selected)

func library():
	var h=row(body)
	button(h,"自定义池 "+("开" if pool_on else "关"),func():
		pool_on=not pool_on
		switch(1),pool_on)
	for mode in [true,false]:
		button(h,"纹章" if mode else "符文",func():
			show_marks=mode
			switch(1),show_marks==mode)
	button(h,"全选",func():
		if show_marks:
			marks_allow=names.keys()
			marks_deny.clear()
		else:
			allowed=runes.keys()
			denied.clear()
		pool_on=true
		switch(1))
	button(h,"清空",func():
		if show_marks:
			marks_allow.clear()
			marks_deny.clear()
		else:
			allowed.clear()
			denied.clear()
		switch(1))
	button(h,"恢复默认",func():
		marks_allow.clear()
		marks_deny.clear()
		allowed.clear()
		denied.clear()
		pool_on=false
		active={}
		switch(1))
	label(body,"本局有效。勾选后至少命中一项，屏蔽优先。未选则不限。无合法候选时保留原版以免卡关。",16,dim,true)
	search=LineEdit.new()
	search.placeholder_text="输入符文名、纹章或效果关键词"
	search.add_theme_font_size_override("font_size",18)
	body.add_child(search)
	search.text_changed.connect(func(s):
		query=s.strip_edges()
		list_page=0
		build_list())
	list_box=stack(body)
	build_list()

func build_list():
	clear_box(list_box)
	if show_marks:
		label(list_box,"已选 %d    屏蔽 %d"%[marks_allow.size(),marks_deny.size()],16,sea)
		for k in names:
			if query!="" and not crests[k].n.contains(query) and not by_crest[k].any(func(t):return rn(t).contains(query)):continue
			var r=row(list_box)
			label(r,crests[k].n+"    ·    %d 种来源"%by_crest[k].size(),17,ink,true)
			button(r,"✓ 已选" if k in marks_allow else "勾选",set_mark.bind(k,1),k in marks_allow)
			button(r,"已屏蔽" if k in marks_deny else "屏蔽",set_mark.bind(k,-1),k in marks_deny)
		return
	var keys=runes.keys()
	var matches_list=keys.filter(func(k):return query=="" or (rn(k)+tags(k)+runes.get(k,{}).get("d","")).contains(query))
	var pages=maxi(1,ceili(matches_list.size()/24.0))
	list_page=clampi(list_page,0,pages-1)
	var bar=row(list_box)
	button(bar,"上一页",flip.bind(-1))
	label(bar,"%d / %d    ·    %d 个结果"%[list_page+1,pages,matches_list.size()],16,dim)
	button(bar,"下一页",flip.bind(1))
	if current==1:
		label(bar,"允许 %d   禁止 %d"%[allowed.size(),denied.size()],16,sea)
		if not allowed.is_empty():
			var t=[]
			for k in allowed.slice(0,15):t.append(rn(k))
			label(list_box,"顺序   "+" → ".join(t)+(" …" if allowed.size()>15 else ""),15,gold,true)
	for k in matches_list.slice(list_page*24,list_page*24+24):
		var r=row(list_box)
		label(r,rn(k),18,ink).custom_minimum_size.x=180
		label(r,tags(k),16,dim,true)
		button(r,"允许 #%d"%(allowed.find(k)+1) if k in allowed else "允许",set_pool.bind(k,1),k in allowed)
		button(r,"已禁止" if k in denied else "禁止",set_pool.bind(k,-1),k in denied)
		if k in allowed:button(r,"置顶",set_pool.bind(k,0))
		button(r,"查看组合",view_key.bind(k))

func set_mark(k,mode):
	var a=k in marks_allow
	var d=k in marks_deny
	marks_allow.erase(k)
	marks_deny.erase(k)
	if mode==1 and not a:marks_allow.append(k)
	if mode==-1 and not d:marks_deny.append(k)
	if not pool_on:
		pool_on=true
		switch(1)
	else:build_list()
func flip(d):
	list_page+=d
	build_list()
	body.get_parent().scroll_vertical=0
func view_key(k):
	focus_key=k
	switch(0)
func set_pool(k,mode):
	var a=k in allowed
	var d=k in denied
	allowed.erase(k)
	denied.erase(k)
	if mode==0:allowed.push_front(k)
	if mode==1 and not a:allowed.append(k)
	if mode==-1 and not d:denied.append(k)
	if not pool_on:
		pool_on=true
		switch(1)
	else:build_list()

func materials():
	button(body,"材料双倍总开关    "+("已开启 ×2" if boost else "已关闭 ×1"),func():
		boost=not boost
		save_flags()
		switch(4),boost)
	label(body,"只影响之后的战斗及关卡材料收益。开关自动保存，库存与消耗保持不变。",16,dim,true)
	var text={"embers":"余烬   ·   橙色火焰","shards":"碎片   ·   蓝色，观星镜天赋、打造与打孔共用","blaze":"炽焰石   ·   强化","punch":"龙牙石与龙鳞石   ·   打孔与防爆孔","set":"套装打造材料","bits":"神器模具残片"}
	for k in flags:
		var h=row(body)
		label(h,text[k],18,ink,true)
		label(h,"×2" if boost and flags[k] else "×1",17,gold)
		button(h,"已选" if flags[k] else "未选",toggle_mat.bind(k),flags[k])
func toggle_mat(k):
	flags[k]=not flags[k]
	save_flags()
	switch(4)







# Catalogue data comes from the player's installed game, including tower-only entries.
var atlas = {}
var by_crest = {}
var atlas_page = 0
var atlas_query = ""
var atlas_mode = 0
var atlas_filter = ""
var atlas_rows
var atlas_history = []
var reactions = [
	["爆燃","火焰","剧毒","毒层炸开，伤害并点燃周围敌人，清空毒层。"],
	["碎裂","冰冻","雷霆","打碎冻结，造成 300% 武器伤害。"],
	["导电","潮湿","雷霆","160 像素内潮湿敌人各受 80% 武器伤害。"],
	["速冻","潮湿","寒冰","目标冻结 1.5 秒。"],
	["融化","火焰","寒冰","清除冰霜，造成 100% 武器伤害。"],
	["蒸汽","潮湿","火焰","70 像素内敌人失明 2 秒，燃烧和潮湿消失。"],
	["腐蚀","雷霆","剧毒","腐蚀持续 4 秒，受到的伤害增加 30%。"],
	["沸血","火焰","流血","沸血持续 4 秒，流血伤害翻倍。"]
]

func init_atlas():
	for k in names:by_crest[k]=[]
	var keys=runes.keys()
	for k in rune_keys+gems.BASE_GEMS.keys():
		if not runes.has(k) and not keys.has(k): keys.append(k)
	for k in keys:
		var spec=gems.BASE_GEMS.get(k,{})
		var original=runes.get(k,{})
		var title=rn(k)
		if title.begins_with("GEM_"): title=k
		var marks=spec.get("crests",original.get("c",[]))
		var cn=[]
		for t in marks:
			if by_crest.has(t):
				by_crest[t].append(k)
				cn.append(names[t])
		var desc=original.get("d","")
		if desc=="" and gems.GEMS.has(k): desc=gems.describe(k,1)
		if desc.begins_with("GEM_"):desc="当前版本未提供说明"
		var values=[]
		for num in original.get("v",[]):
			if str(num) not in values:values.append(str(num))
		var effect=desc.replace("{0}"," / ".join(values))
		var recipes=[]
		for c in catalog.combos:
			for t in marks:
				if c.req.has(t):
					recipes.append(c)
					break
		atlas[k]={"title":title,"tags":cn,"marks":marks,"effect":effect,"recipes":recipes,"type":catalog.types.get(original.get("t",spec.get("type","")),"特殊符文")}
	print("[RuneGuide] atlas ",atlas.size()," / ",by_crest.size()," / ",catalog.combos.size())

func formula(c):
	var terms=[]
	for t in c.req:terms.append(names.get(t,t)+" ×"+str(int(c.req[t])))
	return "  +  ".join(terms)

func atlas_clear():
	clear_box(body)
	body.get_parent().scroll_vertical=0

func atlas_home(mode=0,only=""):
	atlas_mode=mode
	atlas_filter=only
	atlas_page=0
	atlas_query=""
	atlas_history.clear()
	atlas_list()

func atlas_list():
	atlas_clear()
	var h=row(body)
	var titles=["符文 "+str(atlas.size()),"组合 "+str(catalog.combos.size()),"纹章 "+str(crests.size()),"元素反应 "+str(reactions.size())]
	for i in range(titles.size()):button(h,titles[i],atlas_home.bind(i),atlas_mode==i)
	if atlas_filter!="":button(h,"清除筛选 · "+names.get(atlas_filter,atlas_filter),atlas_home.bind(0))
	if not atlas_history.is_empty():button(h,"返回详情",atlas_back)
	var input=LineEdit.new()
	input.placeholder_text="搜索符文、组合名、纹章或效果，如「毒火交织」「焚毒」「暴击」"
	input.text=atlas_query
	input.add_theme_font_size_override("font_size",17)
	input.text_changed.connect(func(value):
		atlas_query=value
		atlas_page=0
		atlas_render())
	body.add_child(input)
	atlas_rows=stack(body)
	atlas_render()

func atlas_render():
	clear_box(atlas_rows)
	var q=atlas_query.strip_edges().to_lower()
	var entries=[]
	var n=counts()
	if atlas_mode==0:
		for k in atlas:
			var a=atlas[k]
			if atlas_filter!="" and atlas_filter not in a.marks:continue
			if q!="" and not (a.title+" ".join(a.tags)+a.type+a.effect+k).to_lower().contains(q) and not a.recipes.any(func(c):return c.n.contains(q)):continue
			entries.append(k)
	elif atlas_mode==1:
		for c in catalog.combos:
			if q=="" or (c.n+c.d+formula(c)).contains(q):entries.append(c)
	elif atlas_mode==2:
		for k in crests:
			var c=crests[k]
			if q=="" or JSON.stringify(c).contains(q):entries.append(k)
	else:
		for rr in reactions:
			if q=="" or "".join(rr).contains(q):entries.append(rr)
	var pages=maxi(1,ceili(entries.size()/16.0))
	atlas_page=clampi(atlas_page,0,pages-1)
	var bar=row(atlas_rows)
	button(bar,"上一页",atlas_flip.bind(-1)).disabled=atlas_page==0
	label(bar,"%d / %d   ·   共 %d 条"%[atlas_page+1,pages,entries.size()],16,dim)
	button(bar,"下一页",atlas_flip.bind(1)).disabled=atlas_page==pages-1
	label(bar,["选符文看搭配和分支","选配方查所需符文","按纹章查来源","同一目标上的元素反应"][atlas_mode],16,sea)
	if entries.is_empty():label(atlas_rows,"没有找到匹配项，试试缩短关键词。",17,dim)
	for entry in entries.slice(atlas_page*16,atlas_page*16+16):
		var line=row(atlas_rows)
		match atlas_mode:
			0:
				var a=atlas[entry]
				label(line,a.title,18,ink,true)
				label(line,a.type,15,dim).custom_minimum_size.x=104
				label(line," · ".join(a.tags) if a.tags.size() else "无固定纹章",16,sea,true)
				button(line,"搭配 %d  ›"%a.recipes.size(),atlas_open.bind("rune",entry)).custom_minimum_size.x=112
			1:
				label(line,entry.n,18,gold).custom_minimum_size.x=140
				label(line,formula(entry),17,ink,true)
				label(line,"缺 %d 点"%missing(entry,n) if missing(entry,n)>0 else "已激活",16,sea)
				button(line,"查配方  ›",atlas_open.bind("combo",entry))
			2:
				label(line,crests[entry].n,18,ink,true)
				label(line,"当前 %d 点     ·     %d 种来源符文"%[int(n.get(entry,0)),by_crest[entry].size()],16,sea,true)
				button(line,"档位与来源  ›",atlas_open.bind("crest",entry))
			3:
				label(line,entry[0],18,gold).custom_minimum_size.x=90
				label(line,entry[1]+" ＋ "+entry[2],17,sea).custom_minimum_size.x=200
				label(line,entry[3],16,ink,true)

func atlas_flip(offset):
	atlas_page+=offset
	atlas_render()
	body.get_parent().scroll_vertical=0

func atlas_open(kind,data):
	atlas_history.append([kind,data])
	atlas_detail(kind,data)

func atlas_back():
	if atlas_history.size():
		var last=atlas_history.pop_back()
		if last[0]=="sources":
			atlas_mode=last[2]
			atlas_filter=last[3]
			atlas_page=last[4]
			atlas_query=last[5]
	if atlas_history.is_empty():atlas_list()
	else:
		var prior=atlas_history.back()
		if prior[0]=="sources":atlas_list()
		else:atlas_detail(prior[0],prior[1])

func atlas_sources(k):
	atlas_history.append(["sources",k,atlas_mode,atlas_filter,atlas_page,atlas_query])
	atlas_filter=k
	atlas_mode=0
	atlas_page=0
	atlas_query=""
	atlas_list()

func atlas_detail(kind,data):
	atlas_clear()
	var top=row(body)
	button(top,"‹  返回",atlas_back)
	button(top,"全部符文",atlas_home.bind(0))
	button(top,"全部配方",atlas_home.bind(1))
	var n=counts()
	if kind=="rune":
		var a=atlas[data]
		label(body,a.title+"    /    "+a.type,23,gold,true)
		label(body,a.effect,17,ink,true)
		label(body,"此符文提供的纹章   ·   每种各计 1 点，达到配方要求后激活组合效果。",16,dim,true)
		var marks=row(body)
		for k in a.marks:
			if names.has(k):button(marks,names[k]+"  "+str(int(n.get(k,0)))+" 点",atlas_open.bind("crest",k),true)
		if a.recipes.is_empty():label(body,"没有关联的跨纹章配方。可查看上方纹章档位。",17,dim,true)
		for c in a.recipes:
			var block=PanelContainer.new()
			block.add_theme_stylebox_override("panel",style("1b344b",7,9))
			body.add_child(block)
			var v=stack(block)
			var line=row(v)
			label(line,c.n,19,gold).custom_minimum_size.x=124
			label(line,formula(c),16,sea,true)
			button(line,"查看来源",atlas_open.bind("combo",c))
			if missing(c,n)>0:button(line,"追踪",track.bind(c),active==c)
			else:label(line,"已激活",16,sea)
			label(v,c.d,16,ink,true)
	elif kind=="combo":
		var c=data
		button(top,"★ 已收藏" if c.n in favorites else "☆ 收藏",bookmark.bind(c),c.n in favorites)
		var line=row(body)
		label(line,c.n+"    /    "+formula(c),20,gold,true)
		if missing(c,n)>0:button(line,"追踪路线",track.bind(c),true)
		else:label(line,"已激活",17,sea)
		label(body,c.d,18,ink,true)
		label(body,"当前进度    "+progress(c,n),17,sea,true)
		var together=[]
		for k in atlas:
			if c.req.keys().all(func(t):return t in atlas[k].marks):together.append(atlas[k].title)
		if together.size():label(body,"一枚可同时提供各 1 点   ·   "+"、".join(together),17,gold,true)
		for t in c.req:
			var r=row(body)
			label(r,names[t]+" ×"+str(int(c.req[t]))+"     还缺 "+str(maxi(0,int(c.req[t])-int(n.get(t,0))))+" 点",18,ink,true)
			button(r,"查看全部 %d 种符文"%by_crest[t].size(),atlas_sources.bind(t))
			var samples=[]
			for k in by_crest[t].slice(0,9):samples.append(atlas[k].title)
			label(body,"、".join(samples),16,dim,true)
	else:
		var c=crests[data]
		label(body,c.n+"    /    当前 %d 点"%int(n.get(data,0)),22,gold)
		button(body,"查看全部 %d 种来源符文"%by_crest[data].size(),atlas_sources.bind(data),true)
		for tier in c.tiers:
			for line in tier.lines:
				var title="%d 点"%int(tier.n)
				for branch in c.branches:
					if line.b==branch.k:title+=" · "+branch.n
				var rr=row(body)
				label(rr,title,17,sea).custom_minimum_size.x=170
				label(rr,line.x,17,ink,true)
