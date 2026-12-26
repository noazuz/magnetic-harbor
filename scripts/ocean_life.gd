extends Node2D
## View-local ocean animation, drawn as original integer pixel clusters.
## No giant pixel uploads: particles and fauna are generated only in view.
const State=preload("res://scripts/dive_state.gd")
const Region = preload("res://scripts/voyage_region.gd")
var world: State
var time:=0.0
var camera:=Vector2.ZERO
# Creature identities and positions are world-space state, not camera/time
# formulas. Turning, pulsing, and schooling never replace their instances.
var fish_states: Array[Dictionary]=[]
var jelly_states: Array[Dictionary]=[]
var _swimmer_time:=0.0
var _ocean_active:=false
# Stable sparse world grid: only moving active members can change cells.
const CELL_SIZE:=192.0
const ACTOR_MARGIN:=52.0
var _swim_cells:Dictionary={}
var _swim_keys:Dictionary={}
var _site_cells:Dictionary={}
var _active_ids:Array[int]=[]
var _visible_crabs:Array[int]=[]
var _visible_garden:Array[int]=[]
var _crab_clock:Dictionary={}
var _kelp_clock:Dictionary={}
var _nearby_decor: Array[Rect2] = []
var _indexed_profile
var perf_stats:Dictionary={}
func _key(p:Vector2)->Vector2i:
	return Vector2i(floori(p.x/CELL_SIZE),floori(p.y/CELL_SIZE))
func _move_index(id:int,p:Vector2)->void:
	var key:=_key(p)
	if _swim_keys.get(id)==key:return
	if _swim_keys.has(id):
		var past:Vector2i=_swim_keys[id]
		var members:Array=_swim_cells[past]
		members.erase(id)
		if members.is_empty():_swim_cells.erase(past)
	if not _swim_cells.has(key):_swim_cells[key]=[]
	_swim_cells[key].append(id)
	_swim_keys[id]=key
func _query(grid:Dictionary,view:Rect2)->Array[int]:
	var out:Array[int]=[]
	var first:=_key(view.position)
	var last:=_key(view.end)
	for cy in range(first.y,last.y+1):
		for cx in range(first.x,last.x+1):
			var ids:Array=grid.get(Vector2i(cx,cy),[])
			for id in ids:out.append(id)
	return out
func _index_sites()->void:
	_site_cells.clear()
	_crab_clock.clear()
	_kelp_clock.clear()
	_indexed_profile=world.collision_region
	for type in range(2):
		var sites:PackedVector2Array=world.collision_region.crab_sites if type==0 else world.collision_region.kelp_sites
		for i in range(sites.size()):
			var key:=_key(sites[i])
			if not _site_cells.has(key):_site_cells[key]=[]
			_site_cells[key].append(i if type==0 else -i-1)
func _select_view(dt:float)->void:
	var box:=Rect2(camera,Vector2(State.VIEW)).grow(ACTOR_MARGIN)
	_nearby_decor.clear()
	for raw in world.collision_region.decor_footprints:
		var obstacle: Rect2 = world.collision_region.decor_rect(raw)
		if box.grow(95.0).intersects(obstacle):
			_nearby_decor.append(obstacle)
	_active_ids.clear()
	for id in _query(_swim_cells,box):
		var p:Vector2=fish_states[id].p if id>=0 else jelly_states[-id-1].p
		if box.has_point(p):_active_ids.append(id)
	_visible_crabs.clear()
	_visible_garden.clear()
	for id in _query(_site_cells,box):
		if id>=0:
			if not box.has_point(world.collision_region.crab_sites[id]):continue
			_visible_crabs.append(id)
			_crab_clock[id]=float(_crab_clock.get(id,0.0))+dt
		else:
			var i:=-id-1
			if not box.has_point(world.collision_region.kelp_sites[i]):continue
			_visible_garden.append(i)
			_kelp_clock[i]=float(_kelp_clock.get(i,0.0))+dt
	perf_stats={"swimmers_active":_active_ids.size(),"swimmers_total":fish_states.size()+jelly_states.size(),"crabs_active":_visible_crabs.size(),"kelp_active":_visible_garden.size()}

@export_group("Життя відкритого океану")
@export_range(0.0,1.0,.05) var світлові_промені:=.85
@export_range(0.0,1.0,.05) var завислі_частинки:=.85
@export_range(0.0,1.0,.05) var морські_істоти:=.9
func bind(state: State) -> void:
	world=state
func present(t: float, cam: Vector2i) -> void:
	var dt:=clampf(t-time,0.0,.08)
	time=t
	camera=Vector2(cam)
	if world!=null and world.is_ocean_region():
		if fish_states.is_empty(): _seed_swimmers()
		if _indexed_profile!=world.collision_region:_index_sites()
		_select_view(dt if _ocean_active else 0.0)
		if _ocean_active and dt>0.0: advance_swimmers(dt)
		_ocean_active=true
	else:
		_ocean_active=false
		perf_stats={}
	queue_redraw()
func _draw() -> void:
	if world==null or not world.is_ocean_region(): return
	var view:=Rect2(camera,Vector2(State.VIEW)).grow(24)
	_draw_bubbles(view)
	_draw_dust(view)
	_draw_swimmers(view)
	_draw_crabs(view)
	_draw_garden(view)
func _draw_bubbles(view: Rect2) -> void:
	var profile: Region = world.collision_region
	for index in range(profile.kelp_sites.size()):
		var root: Vector2 = profile.kelp_sites[index]
		if not view.intersects(Rect2(root - Vector2(32, 150), Vector2(64, 160))):
			continue
		for bubble in range(4):
			var cycle := fposmod(time * 0.10 + bubble * 0.25 + index * 0.17, 1.0)
			var point := root + Vector2(sin(time * 0.7 + index + cycle * 4.0) * 9.0, -cycle * 140.0 - 9.0)
			var span: Vector2 = world.ocean_water_span(point.y, 4.0)
			point.x = clampf(point.x, span.x + 4.0, span.y - 4.0)
			if not profile.contains_water(point, 3.0) or not profile.decor_clear(point, Vector2(3, 3)):
				continue
			var opacity := sin(cycle * PI) * profile.bubble_opacity
			var pixel := point.round()
			draw_rect(Rect2(pixel, Vector2(2, 2)), Color(0.35, 0.61, 0.65, opacity), false, 1.0)
			draw_rect(Rect2(pixel - Vector2(0, 1), Vector2.ONE), Color(0.72, 0.88, 0.85, opacity))

func _draw_dust(view: Rect2) -> void:
	for iy in range(floori(view.position.y/52),ceili(view.end.y/52)+1):
		for ix in range(floori(view.position.x/54),ceili(view.end.x/54)+1):
			var seed:=float(posmod(ix*137+iy*193,151))
			var p:=Vector2(ix*54.0+fposmod(seed*1.7,35.0)+sin(time*.45+seed)*5.0,iy*52.0+fposmod(seed*2.9,31.0)+cos(time*.3+seed)*2.0).round()
			if not view.has_point(p) or not world.collision_region.contains_water(p, 2.0):
				continue
			if not world.collision_region.decor_clear(p, Vector2(2, 2)):
				continue
			var a:=завислі_частинки*(.17+.10*sin(time*.55+seed))
			draw_rect(Rect2(p,Vector2(2,1) if int(seed)%11==0 else Vector2.ONE),Color(.68,.84,.80,maxf(0.0,a)).lerp(Color(.45,.63,.79,maxf(0.0,a)*.75),smoothstep(800.0,3600.0,p.y)))
func _seed_swimmers() -> void:
	# Tuples group fish into independent shoals and rare solitary species.
	var rnd:=RandomNumberGenerator.new()
	rnd.seed=371873
	for id in range(24):
		var group:=id/5
		var species:=0 if group<2 else (1 if group<4 else 2)
		var base_y:=230.0+float(group)*136.0
		var y:=base_y+rnd.randf_range(-24.0,24.0)
		var span:=world.ocean_water_span(y,17.0)
		var center:=lerpf(span.x,span.y,.27+float(group%3)*.19)
		var x:=clampf(center+float(id%5)*20.0+rnd.randf_range(-7.0,7.0),span.x+15.0,span.y-15.0)
		var heading:=1.0 if group%2==0 else -1.0
		var speed:=rnd.randf_range(12.0,25.0) if species==0 else rnd.randf_range(8.0,17.0)
		fish_states.append({"id":id,"species":species,"group":group,"p":Vector2(x,y),"v":Vector2(heading*speed,0),"dir":heading,"speed":speed,"phase":rnd.randf_range(0,TAU),"base_y":base_y})
	# Four small shoals explore the newly flooded galleries. The original
	# upper-ocean identities and motions are retained; deep fish are dimmer
	# independent species from the same hand-painted silhouette families.
	var deep_bands:=[1175.0,1610.0,2285.0,3040.0]
	for id in range(24,36):
		var group:=5+(id-24)/3
		var base_y:float=deep_bands[(id-24)/3]
		var y:=base_y+rnd.randf_range(-22.0,22.0)
		var span:=world.ocean_water_span(y,20.0)
		var t:=.30 if group%2 else .70
		var x:=clampf(lerpf(span.x,span.y,t)+float((id-24)%3)*21.0+rnd.randf_range(-9.0,9.0),span.x+28.0,span.y-28.0)
		var heading:=1.0 if group%2 else -1.0
		var speed:=rnd.randf_range(8.0,17.0)
		fish_states.append({"id":id,"species":1 if group%2 else 2,"group":group,"p":Vector2(x,y),"v":Vector2(heading*speed,0),"dir":heading,"speed":speed,"phase":rnd.randf_range(0,TAU),"base_y":base_y})
	for id in range(15):
		var base_y:float=350.0+float(id%4)*145.0 if id<9 else ([1135.0,1518.0,1750.0,2240.0,3015.0,3350.0][id-9])
		var y:=base_y+rnd.randf_range(-38.0,38.0)
		var span:=world.ocean_water_span(y,18.0)
		var x:=lerpf(span.x,span.y,(float(id%5)+1.0)/6.0)
		jelly_states.append({"id":id,"p":Vector2(x,y),"v":Vector2(rnd.randf_range(-4.0,4.0),0.0),"phase":rnd.randf_range(0,TAU),"base_y":base_y,"speed":rnd.randf_range(2.3,5.5),"dir":1.0 if id%2 else -1.0})

	for i in range(fish_states.size()):
		fish_states[i].p = _swimmer_origin(fish_states[i].p, 18.0)
		_move_index(i, fish_states[i].p)
	for i in range(jelly_states.size()):
		jelly_states[i].p = _swimmer_origin(jelly_states[i].p, 22.0)
		_move_index(-i - 1, jelly_states[i].p)

func _swimmer_origin(point: Vector2, radius: float) -> Vector2:
	var profile: Region = world.collision_region
	var bounded: Vector2 = world.constrain_salvage(point, radius)
	var footprint := Vector2(radius, radius)
	if profile.decor_clear(bounded, footprint):
		return bounded
	var span := world.ocean_water_span(bounded.y, radius)
	for step in range(1, 32):
		var candidate := Vector2(lerpf(span.x, span.y, float(step) / 32.0), bounded.y)
		if profile.decor_clear(candidate, footprint):
			return candidate
	return bounded

func advance_swimmers(dt:float) -> void:
	if dt<=0.0 or world==null:return
	_swimmer_time+=dt
	for i in _active_ids:
		if i<0:continue
		var f:Dictionary=fish_states[i]
		var local_time:=float(f.get("clock",0.0))+dt
		f.clock=local_time
		var p:Vector2=f.p
		var v:Vector2=f.v
		var seed:float=f.phase
		var speed:float=f.speed
		var dir:float=f.dir
		var span:=world.ocean_water_span(p.y,18.0)
		# Look ahead to curved physical cliffs. Begin a broad, slow turn in
		# free water long before the face, never wrap at a screen boundary.
		var scout:=world.ocean_water_span(p.y+v.y*1.8,18.0)
		var left:=maxf(span.x,scout.x)+35.0
		var right:=minf(span.y,scout.y)-35.0
		if p.x<left:dir=1.0
		elif p.x>right:dir=-1.0
		var school_offset:=Vector2.ZERO
		# Weak flock cohesion, separation, and alignment induce subtle
		# asynchronous changes instead of rigid copies of the same path.
		var nearby:=0
		for j in _query(_swim_cells,Rect2(p-Vector2(105,105),Vector2(210,210))):
			if j<0 or j==i or fish_states[j].group!=f.group:continue
			var other:Vector2=fish_states[j].p
			var distance:=p.distance_to(other)
			if distance<105.0:
				nearby+=1
				if distance<17.0:school_offset+=(p-other).normalized()*5.0
				elif distance>35.0:school_offset+=(other-p).normalized()*1.6
		if nearby>0:school_offset/=float(nearby)
		var wave:=sin(local_time*.39+seed)+sin(local_time*.71+seed*1.8)*.3
		var preferred_y:float=f.base_y+sin(local_time*.095+seed)*29.0
		var avoidance := _scenery_avoidance(p, v, 18.0)
		var target:=Vector2(dir*speed*(.92+.19*sin(local_time*.53+seed)),clampf((preferred_y-p.y)*.18+wave*5.0,-12.0,12.0))+school_offset + avoidance
		v=v.lerp(target,1.0-exp(-dt*1.35))
		var next:=p+v*dt
		var safe := _swimmer_step(p, next, 18.0)
		if safe.distance_to(next)>.01:
			# Never snap a creature to a distant spot: the last small motion
			# is projected to the current rock face and velocity turns inward.
			v.x=absf(v.x) if next.x<safe.x else -absf(v.x)
			dir=1.0 if next.x<safe.x else -1.0
			next=safe
		f.p=next
		f.v=v
		f.dir=dir
		fish_states[i]=f
		_move_index(i,next)
	for id in _active_ids:
		if id>=0:continue
		var i:=-id-1
		var j:Dictionary=jelly_states[i]
		var local_time:=float(j.get("clock",0.0))+dt
		j.clock=local_time
		var p:Vector2=j.p
		var v:Vector2=j.v
		var seed:float=j.phase
		var span:=world.ocean_water_span(p.y,20.0)
		var dir:float=j.dir
		if p.x<span.x+33.0:dir=1.0
		elif p.x>span.y-33.0:dir=-1.0
		var impulse:=maxf(0.0,sin(local_time*1.33+seed))
		var target:=Vector2(dir*float(j.speed)+sin(local_time*.23+seed)*1.8,clampf((float(j.base_y)-p.y)*.08+2.8-impulse*6.2,-6.0,6.0))
		target += _scenery_avoidance(p, v, 22.0) * 0.5
		v=v.lerp(target,1.0-exp(-dt*.8))
		var next:=p+v*dt
		var safe := _swimmer_step(p, next, 22.0)
		if safe.distance_to(next)>.01:
			v.x=absf(v.x) if next.x<safe.x else -absf(v.x)
			dir=1.0 if next.x<safe.x else -1.0
			next=safe
		j.p=next
		j.v=v
		j.dir=dir
		jelly_states[i]=j
		_move_index(id,next)

func _scenery_avoidance(point: Vector2, velocity: Vector2, radius: float) -> Vector2:
	var force := Vector2.ZERO
	var lookahead := point + velocity * 1.5
	for rect in _nearby_decor:
		var obstacle := rect.grow(radius + 10.0)
		if not obstacle.has_point(lookahead):
			continue
		var center := obstacle.get_center()
		var away := lookahead - center
		if away.length_squared() < 0.01:
			away = Vector2.UP
		force += away.normalized() * 24.0
	return force.limit_length(30.0)

func _swimmer_step(previous: Vector2, candidate: Vector2, radius: float) -> Vector2:
	var bounded: Vector2 = world.constrain_salvage(candidate, radius)
	var footprint := Vector2(radius, radius)
	if world.collision_region.decor_clear(bounded, footprint):
		return bounded
	# Stop at the last valid position while anticipation steers around scenery.
	return previous

func _draw_swimmers(view: Rect2) -> void:
	for id in _active_ids:
		if id>=0:
			var f:Dictionary=fish_states[id]
			var p:Vector2=f.p
			if not view.has_point(p):continue
			var v:Vector2=f.v
			var facing:=1.0 if v.x>=0.0 else -1.0
			_fish(p.round(),facing,float(f.phase),int(f.species),v.length(),float(f.get("clock",0.0)))
		else:
			var j:Dictionary=jelly_states[-id-1]
			var p:Vector2=j.p
			if view.has_point(p):_jelly(p.round(),int(j.id),float(j.get("clock",0.0)))

func _fish_row(p:Vector2,dir:float,from_x:int,to_x:int,y:int,ink:Color) -> void:
	var x:=p.x+minf(float(from_x)*dir,float(to_x)*dir)
	draw_rect(Rect2(Vector2(roundf(x),roundf(p.y+float(y))),Vector2(absf(float(to_x-from_x))+1.0,1.0)),ink)

func _fish(p:Vector2,dir:float,seed:float,species:int=0,speed:float=10.0, local_time:float=0.0) -> void:
	var alpha:float=морські_істоти*.83
	var flex:=roundi(sin(local_time*(3.8+speed*.14)+seed))
	var shade:=Color(.19,.38,.46,alpha)
	var body:=Color(.37,.62,.63,alpha)
	var gleam:=Color(.65,.81,.76,alpha)
	var belly:=Color(.49,.68,.68,alpha*.83)
	var rows:Array[Vector3i]=[]
	var head:=5
	var tail:=5
	if species==0:
		# Familiar silvery shoal: rounded head, broad curved upper flank.
		rows=[Vector3i(-2,2,-3),Vector3i(-4,4,-2),Vector3i(-5,5,-1),Vector3i(-5,5,0),Vector3i(-4,4,1),Vector3i(-2,3,2)]
	elif species==1:
		# Slender lanternfish, asymmetrical rounded nose and glowing flank.
		shade=Color(.16,.30,.41,alpha)
		body=Color(.27,.48,.58,alpha)
		gleam=Color(.50,.71,.74,alpha)
		belly=Color(.35,.61,.66,alpha*.85)
		head=6;tail=6
		rows=[Vector3i(-2,3,-2),Vector3i(-5,5,-1),Vector3i(-6,6,0),Vector3i(-5,5,1),Vector3i(-2,4,2)]
	else:
		# Gold-green deep perch: high curved back, small fin and rounded belly.
		shade=Color(.27,.40,.42,alpha)
		body=Color(.49,.61,.58,alpha)
		gleam=Color(.73,.73,.55,alpha)
		belly=Color(.60,.65,.51,alpha*.80)
		head=5;tail=5
		rows=[Vector3i(-2,2,-4),Vector3i(-4,3,-3),Vector3i(-5,4,-2),Vector3i(-5,5,-1),Vector3i(-5,5,0),Vector3i(-4,4,1),Vector3i(-3,3,2),Vector3i(-1,2,3)]
	# Each row is a real contiguous pixel cluster, layered shade/body/gleam.
	for row in rows:_fish_row(p,dir,row.x,row.y,row.z,shade)
	var mid_left:=-tail+1
	var mid_right:=head-1
	_fish_row(p,dir,mid_left,mid_right,0,body)
	_fish_row(p,dir,mid_left+1,mid_right,-1,body)
	_fish_row(p,dir,-2,head-2,-2,gleam)
	_fish_row(p,dir,mid_left+1,mid_right-1,1,belly)
	# A forked rounded tail, two lobes and a dark notch. Its pulse is
	# independent and does not change either position or facing.
	_fish_row(p,dir,-tail-2,-tail,0,shade)
	_fish_row(p,dir,-tail-4,-tail-2,-2+flex,body)
	_fish_row(p,dir,-tail-3,-tail-1,-1+flex,body)
	_fish_row(p,dir,-tail-3,-tail-1,1+flex,body)
	_fish_row(p,dir,-tail-4,-tail-2,2+flex,body)
	_fish_row(p,dir,-tail-3,-tail-2,-2+flex,gleam)
	# Dark pupil plus tiny reflective pixel, kept toward actual velocity.
	_fish_row(p,dir,head-1,head-1,-1,Color(.10,.21,.28,alpha))
	_fish_row(p,dir,head-2,head-2,-2,gleam)
	if species==1:
		for k in [-4,-2,0,2,4]:_fish_row(p,dir,k,k,1,Color(.48,.89,.84,alpha*.8))
	elif species==2:
		_fish_row(p,dir,-2,0,-4,gleam)
		_fish_row(p,dir,-1,1,-5,shade)
		for k in [-3,0,3]:_fish_row(p,dir,k,k,1,gleam)

func _jelly(p: Vector2,i: int,local_time:float=0.0) -> void:
	# Bell is a rounded pixel cluster, with darker translucent rim and
	# independently trailing tapered tentacles. Integer positions preserve
	# art resolution while movement and breathing use a continuous phase.
	var breath:=sin(local_time*(1.55+float(i%3)*.17)+float(i)*1.31)
	var scale:=1.0+breath*.12
	var alpha:float=морські_істоти*.73
	var shade:=Color(.25,.52,.62,alpha*.68)
	var body:=Color(.45,.74,.76,alpha*.72)
	var bright:=Color(.74,.87,.83,alpha*.88)
	var gleam:=Color(.87,.93,.84,alpha*.7)
	var underside:=Color(.30,.59,.68,alpha*.83)
	var bell_y:=roundf(breath)
	for row in range(7):
		var widths:=[3,7,9,11,13,13,9]
		var w:=roundi(widths[row]*scale)
		if w%2==0:w+=1
		var top:=p+Vector2(-floori(w*.5),row-5-bell_y)
		draw_rect(Rect2(top,Vector2(w,1)),shade)
		if w>=5:
			draw_rect(Rect2(top+Vector2(1,0),Vector2(w-2,1)),body if row<5 else underside)
		if row in [1,2,3]:
			draw_rect(Rect2(top+Vector2(1,0),Vector2(2,1)),bright)
			if row==2:draw_rect(Rect2(top+Vector2(3,0),Vector2(2,1)),gleam)
		if row in [4,5]:
			for xx in range(2,w-1,3):
				draw_rect(Rect2(top+Vector2(xx,0),Vector2.ONE),bright if (xx+i)%2==0 else underside)
	var bottom:=p+Vector2(0,1-bell_y)
	for j in range(6):
		var length:=10.0+float((j*5+i)%7)
		var points:=PackedVector2Array()
		for k in range(7):
			var u:=float(k)/6.0
			var dx:=sin(local_time*1.22-u*3.1+j*.83+float(i)*.9)*u*4.0+breath*u*1.6
			points.append((bottom+Vector2((j-2.5)*1.5+dx,u*length)).round())
		draw_polyline(points,body if j%2 else underside,1.0,false)
		draw_rect(Rect2(points[2],Vector2.ONE),bright)
		draw_rect(Rect2(points[-1],Vector2.ONE),Color(gleam,alpha*.25))

func _draw_crabs(view: Rect2) -> void:
	# Distant crabs on the actual authored background ledges, not a fake
	# reachable foreground sea floor. They patrol and turn at each crest.
	var sites:PackedVector2Array=world.collision_region.crab_sites
	for i in _visible_crabs:
		var local_time:=float(_crab_clock.get(i,0.0))
		var home:=sites[i]
		var p:=Vector2(roundf(home.x+sin(local_time*.53+i*1.4)*4.0),home.y)
		if not view.has_point(p): continue
		var c:=Color(.53,.37,.31,морські_істоти*.86)
		var limb:=Color(.44,.32,.29,морські_істоти*.78)
		var shadow:=Color(.28,.29,.31,морські_істоти*.86)
		var shell:=Color(.58,.42,.34,морські_істоти*.9)
		var lit:=Color(.78,.62,.45,морські_істоти*.75)
		# Rounded layered carapace with tiny plate markings and two eyes.
		draw_rect(Rect2(p+Vector2(-3,-5),Vector2(6,1)),shell)
		draw_rect(Rect2(p+Vector2(-5,-4),Vector2(10,2)),shadow)
		draw_rect(Rect2(p+Vector2(-4,-4),Vector2(8,2)),shell)
		draw_rect(Rect2(p+Vector2(-4,-2),Vector2(8,2)),c)
		draw_rect(Rect2(p+Vector2(-3,0),Vector2(6,1)),shadow)
		draw_rect(Rect2(p+Vector2(-3,-4),Vector2(3,1)),lit)
		draw_rect(Rect2(p+Vector2(1,-3),Vector2(2,1)),lit)
		draw_rect(Rect2(p+Vector2(-1,-2),Vector2(2,1)),shadow)
		draw_rect(Rect2(p+Vector2(-3,-5),Vector2.ONE),shadow)
		draw_rect(Rect2(p+Vector2(2,-5),Vector2.ONE),shadow)

		for j in range(3):
			var step:=roundf(sin(local_time*5.5+j*1.3+i))
			for side in [-1,1]:
				var joint:=p+Vector2(side*(4+j%2),j-1)
				var tip:=p+Vector2(side*(6+j%2),2+step)
				draw_line(p+Vector2(side*3,j-2),joint,shadow,1,false)
				draw_line(joint,tip,limb,1,false)
				draw_rect(Rect2(joint,Vector2.ONE),lit)
		for side in [-1,1]:
			var claw:=p+Vector2(side*7-1,-5+roundf(sin(local_time*2+i)))
			draw_line(p+Vector2(side*4,-3),claw+Vector2(1,1),limb,1,false)
			draw_rect(Rect2(claw,Vector2(3,2)),shadow)
			draw_rect(Rect2(claw+Vector2(0,-1),Vector2(2,2)),shell)
			draw_rect(Rect2(claw+Vector2(1,-1),Vector2.ONE),lit)
			draw_rect(Rect2(claw+Vector2(side,1),Vector2.ONE),lit)

func _draw_garden(view: Rect2) -> void:
	# Four sparse rooted kelp beds. Each blade has an organic rounded
	# outline, shaded spine and gradual tapered tip swaying in current.
	var sites:PackedVector2Array=world.collision_region.kelp_sites
	for i in _visible_garden:
		var local_time:=float(_kelp_clock.get(i,0.0))
		var base:=sites[i]
		var outward:float=1.0 if base.x<world.world_extent().x*.5 else -1.0
		if not view.grow(48.0).has_point(base):continue
		# Holdfast sits slightly inside stone; use the local face normal
		# and buoyant upward bias so no blade grows through the rock.
		var near:=world.ocean_water_span(base.y-3.0,0.0)
		var far:=world.ocean_water_span(base.y+3.0,0.0)
		var slope:float=(far.x-near.x)/6.0 if outward>0.0 else (far.y-near.y)/6.0
		var normal:=Vector2(outward,-outward*slope).normalized()
		var guide:Vector2=(normal*.72+Vector2.UP*.88).normalized()
		draw_rect(Rect2(base+Vector2(-3,-1),Vector2(6,2)),Color(.13,.27,.31,морські_істоти*.82))
		for stem in range(3):
			var length:=39.0-float(stem)*6.0+float(i%2)*3.0
			var blade:=PackedVector2Array()
			var tips:=PackedVector2Array()
			var spine:=PackedVector2Array()
			for k in range(12):
				var q:=float(k)/11.0
				var sway:=sin(local_time*.63+q*3.1+float(i)*.8+stem*.9)*q*7.0
				var center:=(base+Vector2(float(stem-1)*1.7+sway,0)+guide*length*q+Vector2(outward*sin(q*PI)*4.0,0)).round()
				if k>2:
					var blade_span:=world.ocean_water_span(center.y,1.8)
					center.x=maxf(center.x,blade_span.x) if outward>0.0 else minf(center.x,blade_span.y)
				var width:=maxf(.35,sin(q*PI)*2.5+1.5-q)
				spine.append(center)
				blade.append((center+Vector2(-width,0)).round())
				tips.append((center+Vector2(width,0)).round())
			for j in range(tips.size()-1,-1,-1):blade.append(tips[j])
			for k in range(1,spine.size()):
				var u:=float(k)/float(spine.size()-1)
				var breadth:=maxf(1.0,roundf(sin(u*PI)*3.1+1.0-u))
				var tone:=Color(.31+u*.06,.48+stem*.035+u*.10,.44+u*.07,морські_істоти*.82)
				draw_line(spine[k-1]+Vector2(1,0),spine[k]+Vector2(1,0),Color(.20,.36,.39,морські_істоти*.72),breadth+1.0,false)
				draw_line(spine[k-1],spine[k],tone,breadth,false)
				if k%3!=1:
					draw_line(spine[k-1]+Vector2(-outward,0),spine[k]+Vector2(-outward,0),Color(.51,.66,.50,морські_істоти*.65),1.0,false)
				if k%3==0 and breadth>2.0:
					draw_rect(Rect2(spine[k]+Vector2(outward,0),Vector2.ONE),Color(.65,.74,.53,морські_істоти*.63))
			draw_polyline(spine,Color(.43,.59,.49,морські_істоти*.48),1.0,false)
	# A couple of dark root pixels embed basal holdfast rather than floating.
