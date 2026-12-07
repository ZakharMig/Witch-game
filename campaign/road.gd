extends Node2D

const Story = preload("res://campaign/story.gd")
const ART = "res://campaign/art/"
const SAVE = "user://thread_of_dawn_v1.cfg"
const INK = Color("#151725")
const IVORY = Color("#fff0cc")
const GOLD = Color("#f0bc70")
const AQUA = Color("#9cddd0")
const ROSE = Color("#e38990")
const NAMES = ["Пугало","Пёс","Кот"]
const ACTIONS = [["Искра","Корни","Щит"],["Хватка","Лай","Рывок"],["Когти","За спину","В тень"]]
const KEYS = [KEY_J,KEY_K,KEY_L,KEY_G,KEY_E]
var fonts = ThemeDB.fallback_font
var texture = {}
var farm_layers = []
var ambience = AudioStreamPlayer.new()
var music = AudioStreamPlayer.new()
var sounds = {}
var audio_on = true
var mode = "title"
var chapter = 0
var phase = 0
var players = 1
var active = 0
var heroes = []
var enemies = []
var shots = []
var rings = []
var sparks = []
var story = []
var page = 0
var scene_kind = ""
var clock = 0.0
var camera_x = 0.0
var banner = ""
var banner_t = 0.0
var save_data = ConfigFile.new()
var has_save = false
var ui = []
var selected = 0
var touches = {}
var touch_ui = false
var touch_seen = false
var ui_lock = 0.0
var music_key = ""
var boss_seen = false
var in_arena = false
var shock_time = 0.0
var arena_beats = 0
var audio_voices = []
var voice_cursor = 0
var scene_time = 0.0

func _ready():
	get_tree().auto_accept_quit=false
	for f in ["straw_idle","straw_walk","straw_jump","dog_idle","dog_walk","cast","actions","bossactions","minions","bosswalk1","bosswalk2","foewalk","props","scene0","scene1","scene2","scene3"]:
		if ResourceLoader.exists(ART+f+".webp"):
			texture[f] = load(ART+f+".webp")
	for i in 8:
		texture[i] = load(ART+"land%d.webp"%i)
		texture[8+i] = load(ART+"arena%d.webp"%i)
	for cue in ["hit","magic","bell","hurt","step"]:
		sounds[cue] = load("res://campaign/audio/"+cue+".wav")
	for i in 2:
		var layer=Sprite2D.new()
		layer.texture=load(ART+"farm%d.webp"%i)
		layer.centered=false
		layer.scale=Vector2(.5,.5)
		layer.z_index=-1
		layer.material=ShaderMaterial.new()
		layer.material.shader=load("res://campaign/art/farm.gdshader")
		layer.material.set_shader_parameter("half_index",float(i))
		add_child(layer)
		farm_layers.append(layer)
	add_child(ambience)
	ambience.stream=load("res://campaign/audio/insects.mp3")
	ambience.finished.connect(func(): ambience.play())
	ambience.play()
	add_child(music)
	for i in 12:
		var sound=AudioStreamPlayer.new()
		add_child(sound)
		audio_voices.append(sound)
	music.bus = "Master"
	music.finished.connect(func(): music.play())
	has_save = save_data.load(SAVE)==OK and save_data.has_section_key("journey","chapter")
	audio_on = save_data.get_value("options","audio",true)
	touch_ui = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	play_music("home")

func play_music(key):
	if key != music_key:
		music_key = key
		music.stream = load("res://campaign/audio/"+key+".ogg")
		music.play()
	music.volume_db = -13 if audio_on else -80

func cue(key):
	if not audio_on or not sounds.has(key): return
	var voice=audio_voices[voice_cursor]
	voice_cursor=(voice_cursor+1)%audio_voices.size()
	voice.stop()
	voice.stream = sounds[key]
	voice.volume_db = -11
	voice.play()

func save_game():
	save_data.set_value("journey","chapter",chapter)
	save_data.set_value("journey","phase",phase)
	save_data.set_value("journey","players",players)
	save_data.set_value("journey","finished",false)
	save_data.save(SAVE)
	has_save = true

func start_chapter(index,checkpoint=0):
	chapter = clampi(index,0,7)
	phase = checkpoint
	active = 0
	camera_x = 0
	heroes.clear()
	for i in 3:
		heroes.append({"id":i,"p":Vector2([188,116,74][i],560+i*13),"face":1,"hp":100.0,"z":0.0,"vz":0.0,"cd":0.0,"special":0.0,"guard":0.0,"ifr":0.0,"pose":0.0,"move":false,"clock":0.0,"dash":0.0,"heal":0.0,"down":0.0,"action":0})
	clear_battle()
	boss_seen = false
	in_arena=false
	shock_time=3.3
	arena_beats=0
	if phase>0:
		for h in heroes: h.p.x += 700 if phase==1 else 1320
	camera_x = clampf(heroes[0].p.x-430,0,820)
	play_music("home" if chapter==0 else "woods")
	if phase==0: dialogue("intro",Story.INTRO[chapter])
	else:
		mode = "play"
		if phase==1: spawn_pack()
		elif phase==2: enter_arena()
	save_game()

func clear_battle():
	enemies.clear()
	shots.clear()
	rings.clear()
	sparks.clear()

func dialogue(kind,lines):
	mode = "scene"
	scene_kind = kind
	story = lines
	page = 0
	scene_time=0
	selected = 0
	touches.clear()
	ui_lock = 0.16

func advance():
	if ui_lock>0: return
	page+=1
	scene_time=0
	if page < story.size(): return
	if scene_kind=="intro": mode="play"
	elif scene_kind=="outro":
		if chapter<7: start_chapter(chapter+1)
		else:
			clear_battle()
			play_music("home")
			dialogue("ending",Story.ENDING)
	else:
		mode="credits"
		save_data.set_value("journey","finished",true)
		save_data.save(SAVE)
		selected=0

func tell(s):
	banner=s
	banner_t=3.7

func spawn_unit(kind,pos,is_boss):
	var hp = (240+chapter*26) if is_boss else (20+chapter*3)
	enemies.append({"kind":kind,"p":pos,"hp":float(hp),"max":hp,"boss":is_boss,"cd":1.25,"wind":0.0,"target":pos,"face":-1,"stun":0.0,"hit":0.0,"serial":0,"pose":0.0,"moving":false,"fallen":0.0,"awakened":false})

func spawn_pack():
	for i in Story.PACKS[chapter].size():
		spawn_unit(Story.PACKS[chapter][i],Vector2(1060+i*115,505+fmod(i*69,142)),false)

func enter_arena():
	in_arena=true
	camera_x=0
	clear_battle()
	for h in heroes:
		h.p.x=130+h.id*60
		h.p.y=535+h.id*22
		h.hp=maxf(h.hp,45)
	tell(Story.ARENAS[chapter]+" · следуйте за последней нитью")
	phase=2
	save_game()

func spawn_boss():
	boss_seen=true
	spawn_unit(3+chapter,Vector2(1820,545),true)
	play_music("storm")
	tell(Story.HINTS[chapter])
	cue("bell")

func closest(p,units,hide=false):
	var target = null
	var best = INF
	for u in units:
		if u.hp<=0 or (hide and u.get("id",-1)==2 and u.guard>0): continue
		var d = p.distance_squared_to(u.p)
		if d<best:
			target=u
			best=d
	return target

func hit_enemy(e,amount,direction,push=0):
	if e.hp<=0: return
	e.hp-=amount
	if e.boss and not e.awakened and e.hp<=e.max*.55 and e.hp>0:
		e.awakened=true
		tell(Story.PULSE[chapter])
		fx(e.p,ROSE,100)
		e.cd=.24
		for i in (2 if chapter>2 else 1):
			spawn_unit(Story.PACKS[chapter][i],Vector2(clampf(e.p.x-300+i*390,35,2020),510+i*115),false)
	e.hit=0.17
	e.p.x=clampf(e.p.x+direction*push,25,2075)
	if e.hp<=0:
		e.fallen=0.48
		e.wind=0
		fx(e.p,AQUA,34)
	else: fx(e.p, GOLD,17)
	cue("hit")

func hurt(h,dmg,push):
	if h.hp<=0 or h.ifr>0 or h.z>42: return
	if h.guard>0:
		if h.id==2:
			var e=closest(h.p,enemies)
			if e!=null and e.p.distance_to(h.p)<220: hit_enemy(e,19,h.face,32)
		fx(h.p,AQUA,46)
		return
	for dog in heroes:
		if dog.id==1 and dog.hp>0 and dog.guard>0 and dog.p.distance_to(h.p)<100: return
	h.hp=maxf(0,h.hp-dmg)
	h.ifr=0.7
	h.p.x=clampf(h.p.x+push,25,2070)
	h.heal=0
	h.down=0
	fx(h.p,ROSE,30)
	cue("hurt")

func fx(p,color,r):
	sparks.append({"p":p,"color":color,"r":r,"t":0.35})

func projectile(p,v,dmg,ally,color,ttl=1.6):
	shots.append({"p":p,"v":v,"dmg":dmg,"ally":ally,"color":color,"t":ttl})

func act(index,a):
	if mode!="play" or index<0 or index>=3: return
	var h=heroes[index]
	if h.hp<=0: return
	if a==4:
		interact(h)
		return
	if a==3:
		if h.z<=0.1:
			h.vz=480 if h.id==2 else 425
			cue("step")
		return
	if (a==0 and h.cd>0) or (a!=0 and h.special>0): return
	var e=closest(h.p,enemies)
	if e!=null and abs(e.p.x-h.p.x)<290: h.face=1 if e.p.x>=h.p.x else -1
	h.action=a
	h.pose=0.34
	cue("magic" if a>0 or h.id==0 else "step")
	if a==0:
		h.cd=[0.39,0.51,0.28][h.id]
		if h.id==0:
			var aim=Vector2(h.face,0)
			if e!=null and h.p.distance_to(e.p)<625: aim=h.p.direction_to(e.p)
			projectile(h.p,aim*565,12,true,GOLD)
		else:
			for foe in enemies:
				if foe.hp>0 and abs(foe.p.y-h.p.y)<66 and abs(foe.p.x-h.p.x)<108:
					hit_enemy(foe,15 if h.id==1 else 9,h.face,9)
					if h.id==1: foe.stun=maxf(foe.stun,0.34)
	elif a==1:
		h.special=[3.2,3.7,2.5][h.id]
		if h.id==2:
			if e!=null and h.p.distance_to(e.p)<365:
				h.p=Vector2(clampf(e.p.x+e.face*-48,25,2070),e.p.y)
				h.face=e.face
				hit_enemy(e,23,h.face,12)
			h.ifr=.65
		else:
			var center=h.p
			if h.id==0 and e!=null and h.p.distance_to(e.p)<420: center=e.p
			var radius=130 if h.id==0 else 195
			fx(center,AQUA,radius)
			for foe in enemies:
				if foe.hp>0 and center.distance_to(foe.p)<radius:
					hit_enemy(foe,17,h.face,0 if h.id==0 else 32)
					foe.stun=1.15 if not foe.boss else 0.48
	else:
		h.special=[4.0,2.8,3.5][h.id]
		h.guard=[1.8,1.2,1.65][h.id]
		if h.id==1: h.dash=.27
		fx(h.p,AQUA,60)
	if phase==0 and h.p.distance_to(relic_pos())<135:
		if (chapter==4 and h.id==0 and a==0) or (chapter==5 and h.id==0 and a==2) or (chapter==6 and h.id==1 and a==1) or (chapter==7 and h.id==2 and a==0): discover()

func relic_pos():
	return Vector2(758,[552,620,490,540,600,505,637,553][chapter])

func interact(h):
	if phase!=0 or h.p.distance_to(relic_pos())>124: return
	if chapter==0 or (chapter==1 and h.id==1) or (chapter==2 and h.id==2) or (chapter==3 and h.z>22): discover()
	else: tell(Story.TASKS[chapter])

func discover():
	phase=1
	tell(Story.FOUND[chapter])
	fx(relic_pos(),GOLD,100)
	cue("bell")
	spawn_pack()
	save_game()

func player_for(slot):
	if slot==0: return active
	var list=[0,1,2]
	list.erase(active)
	return list[slot-1]

func swap():
	if mode!="play": return
	active=(active+1)%3
	tell("Ведущий · "+NAMES[active])

func held_dir(slot):
	var v=Vector2.ZERO
	if slot==0:
		v=Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		v+=Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
		for val in touches.values():
			if typeof(val)==TYPE_VECTOR2: v+=val
	var pads=Input.get_connected_joypads()
	var pad_slot=slot-1 if players>1 else 0
	if pad_slot>=0 and pad_slot<pads.size():
		var id=pads[pad_slot]
		var pad=Vector2(Input.get_joy_axis(id,JOY_AXIS_LEFT_X),Input.get_joy_axis(id,JOY_AXIS_LEFT_Y))
		if pad.length()>0.19: v+=pad
	return v.limit_length()

func tick_heroes(dt):
	for h in heroes:
		for key in ["cd","special","guard","ifr","pose","dash"]:
			h[key]=maxf(0,h[key]-dt)
		if h.hp<=0:
			var ally=closest(h.p,heroes)
			if ally!=null and ally.p.distance_to(h.p)<135:
				h.down+=dt
				if h.down>2.0:
					h.hp=40
					h.ifr=1.4
					fx(h.p,AQUA,42)
			continue
		h.heal+=dt
		if h.id==0 and h.heal>5: h.hp=minf(100,h.hp+dt*2)
		var slot=-1
		for j in players:
			if player_for(j)==h.id: slot=j
		var v=Vector2.ZERO
		if slot>=0: v=held_dir(slot)
		else:
			var target=closest(h.p,enemies)
			var leader=heroes[active]
			var goal=leader.p+Vector2(-55-h.id*24,h.id*16-12)
			var downed=null
			for member in heroes:
				if member.hp<=0 and member.p.distance_to(leader.p)<410: downed=member
			if downed!=null: goal=downed.p
			elif leader.hp<=0: goal=leader.p
			elif target!=null and abs(target.p.x-leader.p.x)<470:
				goal=target.p+Vector2(-target.face*(125 if h.id==0 else 48),0)
				if target.p.distance_to(h.p)<(550 if h.id==0 else 98):
					act(h.id,0)
					if target.wind>0 and h.special<=0: act(h.id,1)
			if h.p.distance_to(goal)>14: v=h.p.direction_to(goal)
		h.z=maxf(0,h.z+h.vz*dt)
		h.vz=h.vz-1050*dt if h.z>0 or h.vz>0 else 0.0
		h.move=v.length()>0.15
		h.clock+=dt*(1.0 if h.move else 0.72)
		if abs(v.x)>.15 and h.pose<=0: h.face=1 if v.x>0 else -1
		h.p+=Vector2(v.x*255,v.y*185)*dt
		if h.dash>0:
			h.p.x+=h.face*570*dt
			for foe in enemies:
				if foe.hp>0 and foe.hit<=0 and h.p.distance_to(foe.p)<79: hit_enemy(foe,18,h.face,45)
		h.p.x=clampf(h.p.x,35,2065)
		h.p.y=clampf(h.p.y,482,668)
		if chapter==3 and phase==0 and h.z>30 and h.p.distance_to(relic_pos())<82: discover()
	if heroes.all(func(h): return h.hp<=0):
		mode="lost"
		selected=0
	elif heroes[active].hp<=0 and players==1:
		for h in heroes:
			if h.hp>0:
				active=h.id
				break

func danger(p,r,delay,dmg):
	rings.append({"p":p,"r":r,"t":delay,"full":delay,"dmg":dmg})

func attack_enemy(e):
	var line=e.p.direction_to(e.target)
	if line==Vector2.ZERO: line=Vector2(e.face,0)
	var kind=e.kind
	e.pose=0.4
	e.serial+=1
	if kind in [3,8,13]:
		var dest=e.p+line*minf(330,e.p.distance_to(e.target)+50)
		for h in heroes:
			if Geometry2D.get_closest_point_to_segment(h.p,e.p,dest).distance_to(h.p)<48: hurt(h,16,e.face*28)
		e.p=Vector2(clampf(dest.x,24,2072),clampf(dest.y,482,668))
		if kind==8 and e.serial%2==1: e.cd=.20
	elif kind in [4,6,9,15] or (kind==10 and e.serial%2==0):
		danger(e.target,90 if e.boss else 55,.57,18)
		if kind==6: e.p=e.target
		if kind==9:
			danger(e.target+Vector2(120,42),80,.95,16)
			danger(e.target-Vector2(130,15),80,1.18,16)
	elif kind in [5,7,10,12,14]:
		var n=5 if kind in [7,10] else (3 if kind==5 else 1)
		for j in n:
			projectile(e.p,line.rotated((j-(n-1)*0.5)*0.35)*(190 if e.boss else 155),14,false,ROSE,2.8)
	else: danger(e.p+line*38,65,.15,12)

func tick_battle(dt):
	for e in enemies.duplicate():
		if e.hp<=0:
			e.fallen-=dt
			if e.fallen<=0: enemies.erase(e)
			continue
		e.hit=maxf(0,e.hit-dt)
		e.pose=maxf(0,e.pose-dt)
		e.moving=false
		if e.stun>0:
			e.stun-=dt
			continue
		if e.wind>0:
			e.wind-=dt
			if e.wind<=0: attack_enemy(e)
			continue
		var h=closest(e.p,heroes,true)
		if h==null: continue
		var d=e.p.distance_to(h.p)
		e.face=1 if h.p.x>=e.p.x else -1
		var reach=290 if e.kind in [3,4,5,6,7,8,9,10,12,14,15] else 66
		if d>reach*.77:
			e.p+=e.p.direction_to(h.p)*(75 if e.boss else 91)*dt
			e.moving=true
		e.cd-=dt
		if e.cd<=0 and d<reach+20:
			e.wind=.82 if e.boss else .57
			e.target=h.p
			e.cd=1.05 if e.boss and e.hp<e.max*.5 else 1.7
	for s in shots.duplicate():
		s.t-=dt
		s.p+=s.v*dt
		for unit in (enemies if s.ally else heroes):
			if unit.hp<=0 or unit.p.distance_to(s.p)>35: continue
			if s.ally: hit_enemy(unit,s.dmg,signf(s.v.x),8)
			else: hurt(unit,s.dmg,signf(s.v.x)*18)
			s.t=0
			break
		if s.t<=0: shots.erase(s)
	for r in rings.duplicate():
		r.t-=dt
		if r.t<=0:
			for h in heroes:
				if h.p.distance_to(r.p)<r.r: hurt(h,r.dmg,signf(h.p.x-r.p.x)*25)
			fx(r.p,ROSE,r.r)
			rings.erase(r)
	for s in sparks.duplicate():
		s.t-=dt
		if s.t<=0: sparks.erase(s)
	if mode!="play": return
	if phase==1 and enemies.is_empty():
		phase=2
		for h in heroes: h.hp=minf(100,maxf(35,h.hp)+32)
		save_game()
		tell("Путь свободен. Идите вправо, к хозяину этих мест.")
	if phase==2 and not in_arena and heroes[active].p.x>1570: enter_arena()
	if phase==2 and in_arena and not boss_seen and heroes[active].p.x>1360: spawn_boss()
	if in_arena and mode=="play":
		shock_time-=dt
		if shock_time<=0:
			arena_beats+=1
			shock_time=2.6 if boss_seen else 1.8
			var lead=heroes[active]
			var at=lead.p + Vector2(65*lead.face,20*sin(arena_beats*1.2))
			danger(at,52+(chapter%3)*13,1.05,9)
			if chapter in [2,4,6,7]: danger(at+Vector2(145,-24),55,.74,8)
	if phase==2 and boss_seen and enemies.is_empty():
		dialogue("outro",Story.OUTRO[chapter])

func _physics_process(dt):
	clock+=dt
	scene_time+=dt
	var farm_play=chapter==0 and not in_arena and mode in ["play","pause","lost"]
	for i in farm_layers.size():
		var layer=farm_layers[i]
		layer.visible=farm_play
		layer.position=Vector2(-440-camera_x+1536*i,-219)
		layer.material.set_shader_parameter("wind_seconds",clock)
	ambience.volume_db=-28 if audio_on and (farm_play or mode=="title") else -80
	ui_lock=maxf(0,ui_lock-dt)
	if mode=="play":
		if Input.is_key_pressed(KEY_J): act(active,0)
		banner_t=maxf(0,banner_t-dt)
		tick_heroes(dt)
		if mode=="play": tick_battle(dt)
		var center=0.0
		for i in players: center+=heroes[player_for(i)].p.x
		camera_x=lerpf(camera_x,clampf(center/players-485,0,820),minf(1,dt*5))
		if players>1:
			for i in players:
				var h=heroes[player_for(i)]
				h.p.x=clampf(h.p.x,camera_x+30,camera_x+1250)
	queue_redraw()

func label(s,p,size=22,col=IVORY,width=-1):
	draw_string(fonts,p,s,HORIZONTAL_ALIGNMENT_LEFT,width,size,col)

func paragraph(s,p,w,size=25,col=IVORY):
	draw_multiline_string(fonts,p,s,HORIZONTAL_ALIGNMENT_LEFT,w,size,4,col)

func panel(r,alpha=.88):
	draw_rect(r,Color(0.065,0.072,0.12,alpha))
	draw_rect(Rect2(r.position,Vector2(r.size.x,1)),Color(.92,.75,.48,.58))

func button(s,r,cmd):
	var idx=ui.size()
	var hover=r.has_point(get_local_mouse_position()) or (idx==selected and mode!="play")
	panel(r,.92 if hover else .75)
	if hover: draw_rect(Rect2(r.position,Vector2(4,r.size.y)),GOLD)
	draw_string(fonts,r.position+Vector2(14,r.size.y*.5+7),s,HORIZONTAL_ALIGNMENT_CENTER,r.size.x-28,19,IVORY if hover else Color("#dbcfb4"))
	ui.append([r,cmd])

func sprite(key,frame,cols,rows,feet,height,face=1,tint=Color.WHITE,angle=0.0):
	if not texture.has(key): return
	var tex=texture[key]
	var cell=Vector2(tex.get_width()/cols,tex.get_height()/rows)
	var src=Rect2(Vector2(frame%cols,floori(float(frame)/cols))*cell,cell)
	var w=height*cell.x/cell.y
	draw_set_transform(feet,angle,Vector2(face,1))
	draw_texture_rect_region(tex,Rect2(-w/2,-height,w,height),src,tint)
	draw_set_transform(Vector2.ZERO)

func hero_sprite(h,feet,scale_factor=1.0):
	var k=h.id
	var face=h.face
	var tint=Color(1,1,1,.48) if k==2 and h.guard>0 else Color.WHITE
	if h.ifr>.2 and int(clock*12)%2==0: tint=Color(1,.74,.72,.8)
	var height=[131,105,89][k]*scale_factor
	if h.hp<=0 or (h.pose>0.07 and h.pose<0.30):
		sprite("actions",k*4+(3 if h.hp<=0 else h.action),4,3,feet,height,face,tint)
	elif k==2:
		if h.z>0: sprite("actions",9,4,3,feet,height,face,tint)
		elif h.move: sprite("minions",int(h.clock*12)%4,4,4,feet,height,face,tint)
		else: sprite("cast",0,4,4,feet,height+sin(clock*3)*1.1,face,tint)
	else:
		var key=["straw_","dog_"][k]+("jump" if h.z>0 and k==0 else ("walk" if h.move else "idle"))
		var n=12 if key=="straw_jump" else 16
		var idx=clampi(int((425-h.vz)/850*12),0,11) if key=="straw_jump" else int(h.clock*(16 if h.move else 12))%n
		sprite(key,idx,n,1,feet,height*(1.48 if k==1 else 1.08),face,tint)

func background(i,cam):
	var img=texture[i]
	# A slow pan keeps the landmarks readable across the traversable foreground.
	var top=0.0
	var width=1420.0
	draw_texture_rect(img,Rect2(-cam/820.0*(width-1280),top,width,720),false)
	for j in 19:
		var x=fposmod(j*111.3+sin(clock*.45+j)*19-cam*.32,1290)
		var y=374+sin(j*1.6+clock*.5)*75
		var a=(.5+.5*sin(clock*1.5+j))*.7
		draw_circle(Vector2(x,y),1.6,Color(1,.81,.45,a))

func ellipse(p,r,c):
	draw_set_transform(p,0,Vector2(1,.32))
	draw_circle(Vector2.ZERO,r,c)
	draw_set_transform(Vector2.ZERO)

func draw_enemy(e):
	var pos=e.p-Vector2(camera_x,0)
	var h=177 if e.boss else 95
	ellipse(pos,47 if e.boss else 28,Color(0,0,0,.28))
	var color=Color(1,.55,.55) if e.hit>0 else Color.WHITE
	if e.hp<=0: color.a=clampf(e.fallen/.48,0,1)
	var lift=abs(sin(clock*8+e.kind))*4 if e.moving else sin(clock*2)*1.3
	var feet=pos+Vector2(0,-lift)
	var lean=(sin(clock*9)*.035*e.face if e.moving else 0.0)
	if e.boss and (e.wind>0 or e.pose>0):
		sprite("bossactions",chapter*2+int(e.pose>0),4,4,feet,h,e.face,color)
	elif not e.boss and (e.wind>0 or e.pose>0):
		var f={11:4,12:6,13:8,14:10,15:12}
		sprite("minions",f[e.kind]+int(e.pose>0),4,4,feet,h,e.face,color)
	elif e.moving and e.boss:
		sprite("bosswalk1" if chapter<4 else "bosswalk2",(chapter%4)*4+int(clock*8)%4,4,4,feet,h,e.face,color)
	elif e.moving and e.kind<15:
		sprite("foewalk",(e.kind-11)*4+int(clock*9)%4,4,4,feet,h,e.face,color)
	elif e.moving and e.kind==15:
		sprite("minions",12+int(clock*5)%2,4,4,feet,h,e.face,color)
	else: sprite("cast",e.kind,4,4,feet,h,e.face,color,lean)
	if e.wind>0:
		var t=e.target-Vector2(camera_x,0)
		draw_dashed_line(pos-Vector2(0,10),t,Color(.93,.42,.41,.8),3,9)
		draw_arc(t,31,0,TAU,32,ROSE,2,true)
	if e.stun>0: draw_arc(feet-Vector2(0,h),12,clock*4,clock*4+4,14,GOLD,3,true)
	if e.hp<e.max and not e.boss:
		draw_rect(Rect2(feet.x-24,feet.y-h-4,48,4),INK)
		draw_rect(Rect2(feet.x-24,feet.y-h-4,48*maxf(0,e.hp)/e.max,4),ROSE)

func draw_world():
	if in_arena: background(chapter+8,camera_x)
	elif chapter!=0: background(chapter,camera_x)
	else:
		for j in 13:
			var f=Vector2(901-camera_x+sin(clock*.7+j*1.7)*55,320+cos(clock*.8+j*2.2)*38)
			draw_circle(f,2,Color(1,.83,.43,.4+.35*sin(clock*2+j)))
	var offset=Vector2(camera_x,0)
	if phase==0:
		var p=relic_pos()-offset
		ellipse(p,35,Color(.89,.73,.35,.36))
		sprite("props",chapter,4,4,p-Vector2(0,4+sin(clock*2)*2),60)
		label(Story.OBJECTS[chapter],p+Vector2(-50,-67),16)
	for r in rings:
		var p=r.p-offset
		draw_circle(p,r.r,Color(.8,.23,.3,.19))
		draw_arc(p,r.r,0,TAU,54,ROSE,3,true)
		draw_arc(p,r.r*(1-r.t/r.full),0,TAU,40,ROSE,2,true)
	var units=heroes+enemies
	units.sort_custom(func(a,b):return a.p.y<b.p.y)
	for unit in units:
		if unit.has("kind"): draw_enemy(unit)
		else:
			var p=unit.p-offset
			ellipse(p,31,Color(0,0,0,.30))
			if unit.id==active: ellipse(p,24,Color(.94,.75,.42,.42))
			hero_sprite(unit,p-Vector2(0,unit.z))
			if unit.guard>0 and unit.id!=2: draw_arc(p-Vector2(0,48),55,-PI*.92,PI*.04,30,AQUA,3,true)
	for s in shots:
		var p=s.p-offset-Vector2(0,36)
		draw_line(p-s.v.normalized()*22,p,s.color,4,true)
		draw_circle(p,6,s.color)
	for s in sparks:
		var p=s.p-offset-Vector2(0,21)
		var f=1-s.t/.35
		for j in 8:
			var d=Vector2.RIGHT.rotated(j*TAU/8)
			draw_line(p+d*s.r*f,p+d*(s.r*f+6),s.color,2,true)

func hud():
	panel(Rect2(22,19,322,91),.82)
	label("ГЛАВА  %02d     /     08"%(chapter+1),Vector2(38,43),14,GOLD)
	label(Story.TITLES[chapter],Vector2(38,69),21)
	for i in 3:
		var x=39+i*96
		label(NAMES[i],Vector2(x,89),13,GOLD if i==active else IVORY)
		draw_rect(Rect2(x,95,79,4),Color("#514651"))
		draw_rect(Rect2(x,95,79*heroes[i].hp/100.0,4),AQUA)
	button("Ⅱ",Rect2(1210,20,50,43),"pause")
	var task=Story.TASKS[chapter] if phase==0 else ("Расчистите дорогу" if phase==1 else ("Идите вправо" if not boss_seen else Story.BOSSES[chapter]))
	var width=fonts.get_string_size(task,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+40
	panel(Rect2(1190-width,20,width,42),.80)
	label(task,Vector2(1209-width,48),19)
	if boss_seen and enemies.size()>0:
		var e=enemies[0]
		draw_rect(Rect2(510,77,450,7),INK)
		draw_rect(Rect2(510,77,450*maxf(e.hp,0)/e.max,7),ROSE)
	if banner_t>0:
		var w=minf(1080,fonts.get_string_size(banner,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+44)
		panel(Rect2((1280-w)/2,125,w,46),.85)
		label(banner,Vector2((1280-w)/2+22,156),21)
	if touch_ui or touch_seen:
		draw_circle(Vector2(124,595),77,Color(.06,.07,.12,.67))
		label("◀       ▶",Vector2(65,603),21)
		label("▲",Vector2(113,555),18)
		label("▼",Vector2(113,657),18)
		var names=ACTIONS[active]+["Прыжок","Осмотр","Смена"]
		for j in 6:
			var r=touch_rect(j)
			panel(r,.75)
			draw_string(fonts,r.position+Vector2(3,34),names[j],HORIZONTAL_ALIGNMENT_CENTER,r.size.x-6,15,IVORY)
	else:
		var s="J  "+ACTIONS[active][0]+"     K  "+ACTIONS[active][1]+"     L  "+ACTIONS[active][2]+"     G  Прыжок     E  Осмотр     Tab  Смена"
		panel(Rect2(20,663,900,41),.73)
		label(s,Vector2(37,690),17)

func touch_rect(j):
	return Rect2(920+(j%3)*112,570+floori(j/3.0)*61,103,52)

func portrait(id,feet,h):
	if id==-1: sprite("straw_idle",int(clock*9)%16,16,1,feet,h)
	elif id==-2: sprite("dog_idle",int(clock*9)%16,16,1,feet,h*1.25)
	else: sprite("cast",0 if id==-3 else id,4,4,feet,h)

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		set_physics_process(false)
		silence()
		await get_tree().create_timer(.25).timeout
		get_tree().quit()

func silence():
	for voice in audio_voices: voice.stop()
	music.stop()
	ambience.stop()

func _exit_tree():
	silence()

func _draw():
	if texture.is_empty():return
	ui.clear()
	if mode in ["play","pause","lost"]:
		draw_world()
		if mode=="play":
			hud()
			return
	else:
		background(0 if mode in ["title","setup","help","credits"] or scene_kind=="ending" else chapter,320+sin(clock*.13)*95)
	if mode=="scene":
		var speaker=story[page][0]
		var still=-1
		if scene_kind=="ending": still=3
		elif chapter==0 and scene_kind=="intro": still=0 if page==0 else 1
		elif chapter==7 and scene_kind=="outro": still=2
		if still>=0:
			var zoom=1.0+minf(scene_time,8)*.004
			draw_texture_rect(texture["scene%d"%still],Rect2(640-640*zoom,360-360*zoom,1280*zoom,720*zoom),false)
		else:
			portrait(speaker,Vector2(970,511),348)
			portrait(-1 if speaker!=-1 else -2,Vector2(283,511),230)
		panel(Rect2(0,521,1280,199),.94)
		var who={-1:"Пугало",-2:"Пёс",-3:"Кот",1:"Дедушка",2:"Волшебница",4:"Хранитель леса",8:"Последний рыцарь",5:"Страж",10:"Морвейн"}
		label("ЭПИЛОГ   /   ВОЗВРАЩЕНИЕ ДОМОЙ" if scene_kind=="ending" else "ГЛАВА %02d   /   %s"%[chapter+1,Story.PLACES[chapter].to_upper()],Vector2(52,558),16,GOLD)
		label(who.get(speaker,""),Vector2(52,594),24,AQUA)
		paragraph(story[page][1],Vector2(52,630),970,23)
		button("Далее  ›",Rect2(1080,625,148,51),"next")
		return
	if mode=="title":
		panel(Rect2(0,0,560,720),.82)
		label("П У Г А Л О",Vector2(72,132),27,GOLD)
		label("Нить рассвета",Vector2(65,211),58)
		draw_line(Vector2(72,239),Vector2(445,239),GOLD,1)
		var y=300
		if has_save:
			button("Продолжить",Rect2(72,y,345,53),"continue")
			y+=64
		button("Начать путь",Rect2(72,y,345,53),"setup")
		button("Управление",Rect2(72,y+64,345,53),"help")
		button("Звук   "+("вкл" if audio_on else "выкл"),Rect2(72,y+128,345,53),"sound")
		portrait(-1,Vector2(882,580),248)
		portrait(-2,Vector2(984,600),182)
		portrait(-3,Vector2(765,595),114)
		return
	draw_rect(Rect2(0,0,1280,720),Color(.04,.04,.08,.64))
	panel(Rect2(246,91,788,544),.93)
	if mode=="setup":
		label("Кто отправится в путь?",Vector2(309,177),37)
		paragraph("Вся троица путешествует вместе. В одиночной игре спутниками управляет игра.",Vector2(310,237),645,23)
		button("Один игрок",Rect2(312,310,654,51),"one")
		button("Двое · клавиатура или экран + геймпад",Rect2(312,374,654,51),"two")
		button("Трое · клавиатура или экран + два геймпада",Rect2(312,438,654,51),"three")
		button("Назад",Rect2(312,536,190,47),"title")
	elif mode=="help":
		label("Управление",Vector2(310,172),40)
		var lines=["WASD / стрелки — движение по дороге и в глубину.","G — прыжок. J — удар. K и L — способности.","E — осмотреть. Tab — сменить ведущего. Esc — пауза.","Геймпад: левый стик — ходьба, A — удар, B — прыжок,","X и Y — способности, RB — осмотр, Start — пауза.","На iPad — круг слева и кнопки справа.","Чтобы поднять упавшего, постойте рядом две секунды."]
		for j in lines.size(): label(lines[j],Vector2(310,226+j*37),20)
		button("Назад",Rect2(312,534,190,47),"title")
	elif mode=="pause":
		label("Привал",Vector2(310,181),44)
		button("Вернуться в игру",Rect2(312,240,650,54),"resume")
		button("Звук   "+("вкл" if audio_on else "выкл"),Rect2(312,309,650,54),"sound")
		button("С последней контрольной точки",Rect2(312,378,650,54),"retry")
		button("В главное меню",Rect2(312,447,650,54),"title")
	elif mode=="lost":
		label("Фонарь погас",Vector2(310,205),44)
		paragraph("Последняя искра ещё теплится. Можно вернуться к началу этой встречи.",Vector2(310,285),630)
		button("Разжечь фонарь",Rect2(312,389,650,54),"retry")
		button("В главное меню",Rect2(312,467,650,54),"title")
	elif mode=="credits":
		label("Возвращение домой",Vector2(310,213),43)
		paragraph("На следующее утро дедушка открыл ставни сам. В лесу снова пели птицы.",Vector2(310,300),630,27)
		label("Конец",Vector2(310,410),28,GOLD)
		button("В главное меню",Rect2(312,495,650,54),"title")

func command(cmd):
	selected=0
	match cmd:
		"title":
			mode="title"
			play_music("home")
		"setup","help": mode=cmd
		"pause":
			mode="pause"
			touches.clear()
		"resume":mode="play"
		"retry":start_chapter(chapter,phase)
		"sound":
			audio_on=not audio_on
			save_data.set_value("options","audio",audio_on)
			save_data.save(SAVE)
			play_music(music_key)
		"one","two","three":
			players={"one":1,"two":2,"three":3}[cmd]
			start_chapter(0)
		"continue":
			players=clampi(save_data.get_value("journey","players",1),1,3)
			if save_data.get_value("journey","finished",false):
				mode="credits"
			else: start_chapter(save_data.get_value("journey","chapter",0),save_data.get_value("journey","phase",0))
		"next":advance()
	queue_redraw()

func press_point(p):
	for item in ui:
		if item[0].has_point(p):
			command(item[1])
			return true
	if mode=="scene":advance()
	return false

func _input(event):
	if event is InputEventScreenTouch:
		touch_seen=true
		if not event.pressed:
			touches.erase(event.index)
			return
		if press_point(event.position) or mode!="play":return
		if event.position.x<255 and event.position.y>480:
			touches[event.index]=((event.position-Vector2(124,595))/60).limit_length()
		else:
			for j in 6:
				if touch_rect(j).has_point(event.position):
					if j==5:swap()
					else:act(active,j)
		return
	if event is InputEventScreenDrag and touches.has(event.index):
		touches[event.index]=((event.position-Vector2(124,595))/60).limit_length()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and event.device!=-1:
		press_point(event.position)
		return
	var key=-1
	var pad=-1
	if event is InputEventKey and event.pressed and not event.echo: key=event.keycode
	elif event is InputEventJoypadButton and event.pressed:pad=event.button_index
	else:return
	if key==KEY_ESCAPE or pad==JOY_BUTTON_START:
		if mode=="play":command("pause")
		elif mode=="pause":command("resume")
		elif mode in ["setup","help"]:command("title")
		return
	if mode!="play":
		if mode=="scene":
			if key in [KEY_ENTER,KEY_SPACE,KEY_E] or pad==JOY_BUTTON_A:advance()
		elif not ui.is_empty():
			if key in [KEY_DOWN,KEY_S] or pad==JOY_BUTTON_DPAD_DOWN:selected=posmod(selected+1,ui.size())
			elif key in [KEY_UP,KEY_W] or pad==JOY_BUTTON_DPAD_UP:selected=posmod(selected-1,ui.size())
			elif key in [KEY_ENTER,KEY_SPACE] or pad==JOY_BUTTON_A:command(ui[clampi(selected,0,ui.size()-1)][1])
		return
	if key==KEY_TAB or (pad==JOY_BUTTON_LEFT_SHOULDER and players==1):swap()
	var actor=active
	if pad>=0 and players>1:
		var slot=Input.get_connected_joypads().find(event.device)+1
		if slot>=players:return
		actor=player_for(slot)
	var a=KEYS.find(key) if key>=0 else [JOY_BUTTON_A,JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_B,JOY_BUTTON_RIGHT_SHOULDER].find(pad)
	if a>=0:act(actor,a)
