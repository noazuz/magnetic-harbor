extends Node2D
## Predators of Wreckwater and, with another table and atlas, of the open sea. They are solid bodies in the same water as the magnet:
## rock stops them, they push each other and the magnet, and they hunt the line.
## The rule of the hunt: any visible part of the line may be attacked, and only
## by a fish the player can see. Beyond the screen fish swim, but never bite.
## harbor.gd advances the simulation; the renderer only asks for a redraw.
const State = preload("res://scripts/dive_state.gd")
const Hunter = preload("res://scripts/line_hunter.gd")
const HunterTuning = preload("res://scripts/line_hunter_tuning.gd")
const ATLAS := preload("res://art/scene/wreckwater-line-hunters.png")
const ACTIVE_MARGIN := 110.0
const BITE_REACH := 7.5
const GRIP_LIMIT := 26.0
## How firmly a dragging fish imposes its own speed; stronger than the reel.
const HAUL_RESPONSE := 9.0
## Teeth slip down a reeled line this fast (px/s) instead of being pulled away.
const SLIP_SPEED := 320.0
const HOME_RANGE := 260.0
## A strike starts and lands at least this far inside the picture.
const SCREEN_INSET := 12.0
const LINE_STEP := 21.0
## Fish are heavy: the magnet nudges them and slips past, it cannot carry them.
const KNOCK_SPEED := 42.0
const NUDGE_SPEED := 48.0
const KNOCK_LIFT := .35
## Species, depth fraction of the open water, side of the corridor, pack size.
const WRECK_HABITATS := [
	[Hunter.Kind.PIKE,.14,.70,1],[Hunter.Kind.SNAPPER,.30,.32,2],[Hunter.Kind.ANGLER,.45,.30,1],
	[Hunter.Kind.PIKE,.59,.48,1],[Hunter.Kind.SNAPPER,.74,.64,2],[Hunter.Kind.ANGLER,.90,.48,1],
]
## Hunters of the open sea keep to layers of water between the sunken mountains.
const OPEN_HABITATS := [
	[Hunter.Kind.BARRACUDA,.03,.30,3],[Hunter.Kind.SWORDFISH,.08,.72,1],[Hunter.Kind.HAMMERHEAD,.17,.22,2],
	[Hunter.Kind.BARRACUDA,.24,.80,3],[Hunter.Kind.TIGER_SHARK,.30,.48,1],[Hunter.Kind.SWORDFISH,.37,.20,1],
	[Hunter.Kind.HAMMERHEAD,.45,.70,2],[Hunter.Kind.VIPERFISH,.54,.36,1],[Hunter.Kind.TIGER_SHARK,.62,.78,1],
	[Hunter.Kind.VIPERFISH,.71,.58,2],[Hunter.Kind.VIPERFISH,.80,.22,1],[Hunter.Kind.TIGER_SHARK,.88,.44,1],
	# The far ends of the wide sea.
	[Hunter.Kind.BARRACUDA,.05,.82,3],[Hunter.Kind.HAMMERHEAD,.10,.12,2],[Hunter.Kind.SWORDFISH,.20,.55,1],
	[Hunter.Kind.BARRACUDA,.33,.30,3],[Hunter.Kind.HAMMERHEAD,.36,.62,2],[Hunter.Kind.TIGER_SHARK,.58,.30,1],
	# Dens at the back of the caves.
	[Hunter.Kind.VIPERFISH,.47,.06,1],[Hunter.Kind.VIPERFISH,.50,.94,2],[Hunter.Kind.VIPERFISH,.73,.05,1],[Hunter.Kind.VIPERFISH,.77,.95,1],
]
@export var налаштування: HunterTuning = preload("res://balance/line_hunters.tres")
## Picture with the bodies of this place's hunters.
@export var атлас: Texture2D = ATLAS
var game
var fish: Array[Hunter] = []
## Bends of the visible line: back = distance from the magnet, offset = pull.
var grips: Array[Dictionary] = []
var integrity := 1.0
var alert := 0.0
var bites := 0
var _active: Array[Hunter] = []
var _line := PackedVector2Array()
var _line_length := 0.0
var _line_stale := true
var _was_drawn := false
var _pause := 0.0
var _turn := 0
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _bubbles: Array[Dictionary] = []
var shock_cooldown:=0.0
var shock_left:=0.0
var shock_contacts:Array[float]=[]
const SHOCK_SECONDS:=.62

func bind(owner_game) -> void:
	game=owner_game

func populate() -> void:
	shock_cooldown=0.0
	shock_left=0.0
	shock_contacts.clear()
	fish.clear()
	grips.clear()
	_bubbles.clear()
	integrity=1.0
	alert=0.0
	if game==null or not game.is_hunting_region(): return
	_rng.seed=940217
	var low:float=State.SURFACE+налаштування.безпечна_глибина+60.0
	var high:float=game.collision_region.floor_height(game.world_extent().x*.5)-60.0
	if game.is_open_sea(): high=game.collision_region.deepest_floor()-120.0
	# Nobody has decided yet who lives beyond the pearl.
	var habitats:=[] if game.is_far_sea() else (OPEN_HABITATS if game.is_open_sea() else WRECK_HABITATS)
	for i in range(habitats.size()):
		var entry:Array=habitats[i]
		var y:=lerpf(low,high,entry[1])
		var span:Vector2=game.ocean_water_span(y,30.0)
		var center:=Vector2(lerpf(span.x,span.y,entry[2]),y)
		for member in range(int(entry[3])):
			var one:=Hunter.new()
			var at:=center+Vector2(member*66.0,(member%2)*24.0-12.0*int(entry[3]>1))
			at=game.constrain_salvage(at,Hunter.SPECIES[entry[0]].radius)
			one.setup(entry[0],at,1.0 if _rng.randf()<.5 else -1.0,_rng.randf_range(0.0,TAU))
			one.home=center
			one.pack=i if int(entry[3])>1 else -1
			one.cooldown=_rng.randf_range(0.0,2.0)
			fish.append(one)
	if game.expedition.dangers.here(): _people_labyrinth(habitats.size())

## The passages have their own hungry tenants (tools/open_sea_labyrinth.mjs).
func _people_labyrinth(packs:int) -> void:
	var maze=game.cave_line.labyrinth
	for den:Vector3 in maze.beasts:
		packs+=1
		for member in range(int(den.z)):
			var one:=Hunter.new()
			var kind:=int(den.x)
			var at:Vector2=maze.project(maze.center(int(den.y))+Vector2.from_angle(member*2.4+den.y)*26.0,Hunter.SPECIES[kind].radius)
			one.setup(kind,at,1.0 if _rng.randf()<.5 else -1.0,_rng.randf_range(0.0,TAU))
			one.home=maze.center(int(den.y))
			one.wild=true
			one.pack=packs if den.z>1.0 else -1
			fish.append(one)

func _temper(one:Hunter) -> float:
	return game.expedition.dangers.tuning.терплячість if one.wild else 1.0

func stun_near(at:Vector2,reach:float) -> void:
	for one in fish:
		if one.hidden or one.pos.distance_to(at)>reach: continue
		_let_go(one)
		one.vel=(one.pos-at).normalized()*170.0
		one.stun_duration=1.6
		one.enter(Hunter.STUNNED)

## A fresh cast carries a sound line and calms everybody down.
func begin_dive() -> void:
	shock_cooldown=0.0
	shock_left=0.0
	shock_contacts.clear()
	integrity=1.0
	alert=0.0
	_pause=.8
	grips.clear()
	for one in fish:
		one.grip={}
		one.shock_flash=0.0
		one.stun_duration=1.05
		one.interest=0.0
		one.feint=false
		one.unseen=0.0
		one.jaw_goal=0.0
		one.cooldown=minf(one.cooldown,2.0)
		if one.state!=Hunter.PATROL: one.enter(Hunter.PATROL)
		# A chase may end far away; between dives everybody returns to its den.
		var seen:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(ACTIVE_MARGIN)
		if one.pos.distance_to(one.home)>HOME_RANGE and not seen.has_point(one.pos) and not seen.has_point(one.home):
			one.pos=game.constrain_salvage(one.home+Vector2(_rng.randf_range(-90,90),_rng.randf_range(-30,30)),one.data.radius)
			one.vel=Vector2.ZERO
			one.waypoint=one.pos
			one.room=0.0
			one.rebuild()

func holding() -> bool:
	for one in fish:
		if one.state==Hunter.HOLD: return true
	return false

## Only a live, held rope can conduct a pulse. No charge is consumed by
## an invalid press, a released bend, a paused modal, or an unavailable talent.
func can_shock() -> bool:
	if game==null or not game.is_hunting_region() or not _line_exists() or not game.progression.shock_ready() or shock_cooldown>0.0 or game.debug_predators_off():return false
	if game.voyage_in_progress or game.region_ready_pending or game.title_menu.visible or game.debug_menu.visible or game.dialogue.visible or game.talent_ui.is_open or game.dock_panel_open() or game._treasure_modal() or get_tree().paused:return false
	if game.expedition.boss.gripping():return true
	for one in fish:
		if one.state==Hunter.HOLD and not one.grip.is_empty() and bool(one.grip.get("held",false)):return true
	return false

func try_shock() -> bool:
	if not can_shock():return false
	shock_contacts.clear()
	if game.expedition.boss.gripping():
		shock_contacts.append(8.0)
		game.expedition.boss.shocked()
	for one in fish:
		if one.state!=Hunter.HOLD or one.grip.is_empty() or not bool(one.grip.get("held",false)):continue
		var back:float=one.grip.back
		var contact:=one.mouth()
		shock_contacts.append(back)
		# A single physical hit per attached fish. Injury has an actual effect:
		# a wounded predator needs longer to recover before it can attack again.
		one.vitality=maxf(0.0,one.vitality-game.progression.shock_damage())
		one.shock_flash=.72
		one.stun_duration=game.progression.shock_stun()+.45*(1.0-one.vitality)
		one.wariness=minf(3.0,one.wariness+.75)
		_let_go(one)
		game.expedition.drove_off(one.kind)
		var away:Vector2=(one.pos-contact).normalized()
		if away.length_squared()<.01:away=Vector2(one.side,-.20).normalized()
		one.vel=game.vel.limit_length(20.0)+away*140.0
		one.aim=contact
		one.enter(Hunter.STUNNED)
		one.glint=1.0
		_puff(contact,10,52.0)
	shock_cooldown=game.progression.shock_recharge()
	shock_left=SHOCK_SECONDS
	game.sfx.cue("line_shock")
	queue_redraw()
	return true

func reel_factor() -> float:
	return налаштування.котушка_під_час_укусу if holding() or game.expedition.boss.gripping() else 1.0

func _strike_speed(one:Hunter) -> float:
	return float(one.data.lunge)*налаштування.швидкість_погоні

func _strike_range(one:Hunter) -> float:
	return float(one.data.range)*налаштування.дальність_кидка

func _hunting() -> bool:
	return налаштування.нападають and _line_exists()

func tick(dt:float,axis:float) -> void:
	if game==null or dt<=0.0 or not game.is_hunting_region(): return
	visible=not game.debug_predators_off()
	if not visible: return
	_time+=dt
	shock_cooldown=maxf(0.0,shock_cooldown-dt)
	shock_left=maxf(0.0,shock_left-dt)
	if shock_left<=0.0:shock_contacts.clear()
	_line_stale=true
	_pause=maxf(0.0,_pause-dt)
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(ACTIVE_MARGIN)
	# Fish ahead of a racing magnet wake up before the camera reaches them.
	if _hunting(): view=view.merge(Rect2(view.position+_lead(),view.size))
	var threat:=0.0
	_active.clear()
	# Rock lies between the caves and the open sea: nobody swims through it.
	var frame:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(45.0)
	var caved:bool=game.is_open_sea() and game.in_labyrinth(game.hook)
	_turn=(_turn+1)%4
	for one in fish:
		if caved and not one.wild and one.state==Hunter.PATROL and not frame.has_point(one.pos): continue
		if one.state!=Hunter.PATROL or view.has_point(one.pos): _active.append(one)
	if _active.is_empty() and grips.is_empty():
		alert=move_toward(alert,0.0,dt*.7)
		return
	for one in _active:
		one.clock+=dt
		one.age+=dt
		one.cooldown=maxf(0.0,one.cooldown-dt)
		if one.state==Hunter.PATROL:one.vitality=minf(1.0,one.vitality+dt*.028)
		_think(one,dt,axis)
		if one.state!=Hunter.HOLD: _swim(one,dt)
		# Out of the picture a cruising body needs no smooth spine.
		if one.state!=Hunter.PATROL or frame.has_point(one.pos): one.animate(dt)
		elif _turn==0: one.animate(dt*4.0)
		if one.state==Hunter.HOLD: _settle_grip(one)
		if one.state in [Hunter.WINDUP,Hunter.LUNGE,Hunter.HOLD]: threat=1.0
	_separate()
	_touch_magnet(dt)
	_relax_grips(dt)
	alert=move_toward(alert,threat,dt*(5.0 if threat>alert else .7))
	for i in range(_bubbles.size()-1,-1,-1):
		var b:=_bubbles[i]
		b.life-=dt
		b.v=b.v.lerp(Vector2(sin(_time*4.0+b.seed)*7.0,-26.0),1.0-exp(-dt*3.0))
		b.p+=b.v*dt
		if b.life<=0.0: _bubbles.remove_at(i)

# --- The line -------------------------------------------------------------
## Most of the time every fish is resting, so the visible line is solved only
## when something asks for it, at most once per simulation step.
func _line_exists() -> bool:
	return game.mode==State.DIVING and game.hook.y>=State.SURFACE

func _line_now() -> PackedVector2Array:
	if _line_stale: _measure_line()
	return _line

func _line_reach() -> float:
	if _line_stale: _measure_line()
	return _line_length

func _measure_line() -> void:
	_line_stale=false
	_line=PackedVector2Array()
	_line_length=0.0
	if not _line_exists(): return
	_line=game.rig.visible_line_path(game)
	for i in range(1,_line.size()): _line_length+=_line[i].distance_to(_line[i-1])

func line_point(back:float) -> Vector2:
	var path:=_line_now()
	if path.is_empty(): return game.hook
	var left:=back
	for i in range(path.size()-1,0,-1):
		var part:=path[i].distance_to(path[i-1])
		if left<=part: return path[i].lerp(path[i-1],left/maxf(.001,part))
		left-=part
	return path[0]

## x = distance from the magnet, y = separation from the given point.
func _nearest_on_line(at:Vector2) -> Vector2:
	var best:=Vector2(0,INF)
	var back:=0.0
	var path:=_line_now()
	for i in range(path.size()-1,0,-1):
		var near:=Geometry2D.get_closest_point_to_segment(at,path[i],path[i-1])
		var gap:=near.distance_to(at)
		if gap<best.y: best=Vector2(back+near.distance_to(path[i]),gap)
		back+=path[i].distance_to(path[i-1])
	return best

func _reachable(back:float) -> bool:
	if back<22.0 or back>_line_reach()-12.0: return false
	return _exposed(line_point(back))

func _exposed(at:Vector2) -> bool:
	if at.y<State.SURFACE+налаштування.безпечна_глибина: return false
	if _in_passage(at,9.0): return true
	var span:Vector2=game.ocean_water_span(at.y,10.0)
	if at.x<=span.x or at.x>=span.y: return false
	# Inside a mountain jaws need room around the line.
	return at.y<=game.collision_region.floor_height(at.x)-6.0

func _on_screen(at:Vector2,inset:float=SCREEN_INSET) -> bool:
	return Rect2(game.camera_offset,Vector2(State.VIEW)).grow(-inset).has_point(at)

## Real travel of the magnet, including the debug speed switch.
func _course() -> Vector2:
	return game.vel*float(game.debug_speed_multiplier())

func _lead() -> Vector2:
	return _course()*налаштування.випередження

## Seconds until the moving picture leaves this place behind.
func _time_in_view(at:Vector2) -> float:
	var left:=99.0
	var low:Vector2=at-game.camera_offset-Vector2.ONE*SCREEN_INSET
	var high:Vector2=Vector2(State.VIEW)-Vector2.ONE*SCREEN_INSET*2.0-low
	var course:=_course()
	for axis in range(2):
		if course[axis]>8.0: left=minf(left,low[axis]/course[axis])
		elif course[axis]<-8.0: left=minf(left,high[axis]/-course[axis])
	return maxf(0.0,left)

## 0 for an empty magnet, 1 for a full one. A roomier magnet tempts less.
func _bait() -> float:
	return clampf(float(game.cargo_count())/maxf(1.0,float(game.capacity_limit)),0.0,1.0)

## More catch, shorter rests.
func _hunger() -> float:
	return 1.0+_bait()*налаштування.принада_вантажу+game.expedition.hunger()

## Pick the place to cut: anywhere along the visible line, close to this fish,
## away from the other attackers and never twice quite the same.
func _choose_anchor(one:Hunter) -> bool:
	var path:=_line_now()
	var walked:=0.0
	# A rising magnet swallows the nearest line before the jaws could arrive.
	var next:=24.0+maxf(0.0,-_course().y)*(налаштування.попередження_перед_кидком*float(one.data.windup)+.45)
	var reach:=_line_reach()-12.0
	var best:=INF
	var found:=Vector2.ZERO
	for i in range(path.size()-1,0,-1):
		var part:=path[i].distance_to(path[i-1])
		while next<=walked+part:
			var at:=path[i].lerp(path[i-1],(next-walked)/maxf(.001,part))
			var back:=next
			next+=LINE_STEP
			if at.y<game.camera_offset.y: return _keep_anchor(one,found,best)
			if back<22.0 or back>reach or not _on_screen(at): continue
			var cost:=one.pos.distance_to(at)+34.0*sin(one.seed_phase*7.0+float(one.tries)*2.1+at.y*.031)
			for other in fish:
				if other!=one and other.state in [Hunter.STALK,Hunter.WINDUP,Hunter.LUNGE,Hunter.HOLD]: cost+=maxf(0.0,70.0-other.anchor.distance_to(at))
			if cost<best and _exposed(at) and _clear_path(one.pos,at):
				best=cost
				found=at
		walked+=part
	return _keep_anchor(one,found,best)

func _keep_anchor(one:Hunter,at:Vector2,cost:float) -> bool:
	if cost==INF: return false
	one.anchor=at
	return true

## Slide the chosen place along the living line and keep it inside the picture.
func _track_anchor(one:Hunter) -> bool:
	var frame:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(-SCREEN_INSET-4.0)
	var back:=clampf(_nearest_on_line(one.anchor.clamp(frame.position,frame.end)).x,24.0,maxf(24.0,_line_reach()-14.0))
	var at:=line_point(back)
	if not _on_screen(at,SCREEN_INSET*.5) or not _reachable(back): return false
	one.anchor=at
	one.spot=back
	return true

## A fish that is itself in the picture sees the line from any distance.
func _sense(one:Hunter,dt:float,period:float) -> void:
	one.sense_left-=dt
	if one.sense_left<=0.0:
		one.sense_left=period
		one.sees=_hunting() and _on_screen(one.pos,0.0) and _choose_anchor(one)

func _clear_path(from:Vector2,to:Vector2) -> bool:
	for k in range(1,6):
		var at:=from.lerp(to,k/6.0)
		if not _in_passage(at,6.0) and not game.collision_region.contains_water(at,6.0): return false
	return true

func _in_passage(at:Vector2,margin:float) -> bool:
	return game.cave_line.labyrinth!=null and game.cave_line.labyrinth.roughly_open(at,margin)

# --- Decisions ------------------------------------------------------------
func _attackers() -> int:
	var count:=0
	for one in fish:
		if one.state in [Hunter.WINDUP,Hunter.LUNGE,Hunter.HOLD]: count+=1
	return count

func _think(one:Hunter,dt:float,axis:float) -> void:
	if not _hunting() and one.state not in [Hunter.PATROL,Hunter.STUNNED,Hunter.RETREAT]:
		_let_go(one)
		one.enter(Hunter.RETREAT)
	if one.state not in [Hunter.HOLD,Hunter.STUNNED]:
		if one.hidden:
			_steer(one,(game.expedition.hiding_place(one)-one.pos)*2.0,3.0,dt)
			one.look=one.vel
			return
		if game.expedition.lures(one):
			_nibble(one,dt)
			return
		if game.expedition.scares(one) and one.state!=Hunter.RETREAT:
			one.aim=game.hook
			one.cooldown=maxf(one.cooldown,1.5)
			one.enter(Hunter.RETREAT)
	match one.state:
		Hunter.PATROL: _patrol(one,dt)
		Hunter.STALK: _stalk(one,dt)
		Hunter.WINDUP: _windup(one,dt)
		Hunter.LUNGE: _lunge(one,dt)
		Hunter.HOLD: _hold(one,dt,axis)
		Hunter.RECOVER:
			one.jaw_goal=0.0
			one.vel*=exp(-dt*2.6)
			# A dodged fish turns for another pass while its nerve lasts.
			if one.clock>.5:
				if one.tries>0 and _hunting() and _on_screen(one.pos): _begin_hunt(one,.35)
				else: _retire(one)
		Hunter.RETREAT:
			one.jaw_goal=0.0
			var away:=(one.pos-one.aim).normalized()
			if away==Vector2.ZERO: away=Vector2(one.side,0)
			_steer(one,(away+Vector2(0,sin(one.seed_phase)*.45)).normalized()*float(one.data.chase)*1.25,5.0,dt)
			one.look=one.vel
			if one.clock>1.35:
				one.waypoint=one.pos
				one.enter(Hunter.PATROL)
		Hunter.STUNNED:
			one.jaw_goal=.28
			one.vel*=exp(-dt*2.2)
			one.vel.y-=9.0*dt
			if one.clock>one.stun_duration:
				one.stun_duration=1.05
				_retire(one)

## A thrown bait is worth more than any line: circle it and snap at it.
func _nibble(one:Hunter,dt:float) -> void:
	if one.state!=Hunter.PATROL: one.enter(Hunter.PATROL)
	one.interest=0.0
	one.cooldown=maxf(one.cooldown,.6)
	var orbit:=Vector2.from_angle(one.age*2.2+one.seed_phase)*Vector2(30,18)
	var gap:Vector2=game.expedition.bait_pos+orbit-one.mouth()
	_steer(one,(gap*2.4).limit_length(float(one.data.chase)*1.15),4.0,dt)
	one.look=game.expedition.bait_pos-one.pos
	one.jaw_goal=.5+.5*sin(one.age*9.0)

func _patrol(one:Hunter,dt:float) -> void:
	one.jaw_goal=.07+.07*sin(one.age*2.3+one.seed_phase)
	var gap:=one.waypoint-one.pos
	if gap.length()<26.0 or one.clock>9.0:
		one.clock=0.0
		one.waypoint=_wander_point(one)
		gap=one.waypoint-one.pos
	# Burst and glide, like a real cruising predator, never a constant slide.
	var stroke:=.62+.55*pow(maxf(0.0,sin(one.age*.9+one.seed_phase)),2.0)
	var wish:=gap.normalized()*float(one.data.cruise)*stroke*(1.35 if one.pos.distance_to(one.home)>320.0 else 1.0)
	if one.pack>=0: wish+=_school(one)
	_steer(one,wish,1.6,dt)
	one.look=one.vel
	if not _hunting():
		one.interest=maxf(0.0,one.interest-dt)
		return
	# The lantern looks like prey to an angler: it rests less and decides faster.
	var drawn:bool=game.expedition.attracts(one)
	if drawn: one.cooldown=maxf(0.0,one.cooldown-dt*1.5)
	if one.cooldown>0.0: return
	_sense(one,dt,.16 if one.wild else .10)
	if one.sees:
		one.look=one.anchor-one.pos
		one.interest+=dt*(3.0 if drawn else 1.0)/maxf(.02,налаштування.час_реакції)
		if one.interest>=1.0:
			one.tries=int(one.data.tries)
			_begin_hunt(one,float(one.data.stalk)*_rng.randf_range(.45,1.0)*_temper(one)/_hunger())
	elif not _on_screen(one.pos,0.0) and (drawn or game.vel.length()>25.0):
		# Still unseen: swim to where the line is about to pass.
		_intercept(one,dt)

func _intercept(one:Hunter,dt:float) -> void:
	var meet:Vector2=game.hook+_lead()
	if absf(meet.y-one.pos.y)>420.0: return
	var beside:=1.0 if one.pos.x>meet.x else -1.0
	var gap:=Vector2(meet.x+beside*150.0,lerpf(one.pos.y,meet.y,.35))-one.pos
	if gap.length()<30.0: return
	_steer(one,gap.limit_length(float(one.data.chase)*налаштування.швидкість_погоні),2.4,dt)
	one.look=one.vel

func _begin_hunt(one:Hunter,wait:float) -> void:
	one.interest=1.0
	one.feint=false
	one.unseen=0.0
	one.sense_left=0.0
	one.side=1.0 if one.pos.x>one.anchor.x else -1.0
	one.wait=wait+.35*one.wariness
	one.enter(Hunter.STALK)

func _wander_point(one:Hunter) -> Vector2:
	var reach:=Vector2(230,70) if not one.data.has("lure") else Vector2(95,45)
	# During a dive the whole neighbourhood drifts toward the line.
	var den:=one.home
	if _hunting() and absf(game.hook.y-den.y)<700.0: den.x=lerpf(den.x,game.hook.x,.55)
	for attempt in range(8):
		var at:=den+Vector2(_rng.randf_range(-reach.x,reach.x),_rng.randf_range(-reach.y,reach.y))
		at.y=maxf(at.y,_ceiling())
		at=game.constrain_salvage(at,float(one.data.radius)+12.0)
		if at.distance_to(one.pos)>55.0 and _clear_path(one.pos,at): return at
	return one.home

func _school(one:Hunter) -> Vector2:
	var pull:=Vector2.ZERO
	for other in fish:
		if other==one or other.pack!=one.pack: continue
		var gap:=other.pos-one.pos
		if gap.length()>105.0: pull+=gap.normalized()*7.0
		pull+=(other.vel-one.vel)*.10
	return pull

## Circle the chosen place from the flank, waiting for the moment. When the
## picture is about to rush past, the wait is cut short and the fish snaps.
func _stalk(one:Hunter,dt:float) -> void:
	one.sense_left-=dt
	if one.sense_left<=0.0:
		one.sense_left=.12
		one.sees=_choose_anchor(one) if one.clock<one.wait*.6 or not one.sees else _track_anchor(one)
	elif one.sees: one.sees=_track_anchor(one)
	one.unseen=0.0 if _on_screen(one.pos,0.0) else one.unseen+dt
	if one.unseen>1.1 or one.clock>one.wait+налаштування.терпіння:
		_retire(one)
		return
	one.jaw_goal=.12
	var speed:=float(one.data.chase)*налаштування.швидкість_погоні
	if not one.sees:
		# The line slipped behind rock or out of the picture: follow the magnet.
		var follow:Vector2=game.hook+Vector2(one.side*float(one.data.standoff)*1.4,-60.0)-one.pos
		_steer(one,follow.limit_length(speed),3.0,dt)
		one.look=one.vel
		return
	var target:=one.anchor
	one.aim=target
	var ring:=float(one.data.standoff)*(1.0+.18*one.wariness)
	var post:=target+Vector2(one.side*ring,sin(one.age*1.15+one.seed_phase)*24.0-6.0)
	if one.sense_left>.10:
		var span:Vector2=game.ocean_water_span(post.y,float(one.data.radius)+4.0)
		if post.x<span.x or post.x>span.y: one.side=-one.side
	var wish:Vector2=((post-one.pos)*1.9).limit_length(speed)
	# Slip aside when the magnet itself comes straight at the fish.
	var from_magnet:Vector2=one.pos-game.hook
	if from_magnet.length()<62.0 and game.vel.dot(from_magnet)>0.0:
		wish+=from_magnet.normalized()*95.0
	_steer(one,wish,4.2,dt)
	one.look=target-one.pos
	var distance:=one.mouth().distance_to(target)
	if distance>_strike_range(one) or not _on_screen(one.mouth()): return
	var need:=_windup_time(one)+distance/_strike_speed(one)+.15
	var hurried:=_time_in_view(one.pos)<need+.55
	if (one.clock>=one.wait or hurried) and _may_attack(one,hurried): _begin_windup(one)

## Turns are shared fairly: only so many jaws at once, with a breath between.
func _may_attack(one:Hunter,hurried:bool) -> bool:
	if game.expedition.boss.fighting() or _attackers()>=налаштування.одночасних_нападників: return false
	if _pause<=0.0: return true
	return hurried and _pause<налаштування.пауза_між_нападами*.5

func _windup_time(one:Hunter) -> float:
	var length:float=налаштування.попередження_перед_кидком*float(one.data.windup)
	# Never below a readable quarter of a second, however fast the dive.
	return clampf(minf(length,_time_in_view(one.pos)*.45),.25,maxf(.25,length))

func _begin_windup(one:Hunter) -> void:
	one.glint=1.0
	one.wait=_windup_time(one)
	one.feint=_time_in_view(one.pos)>2.5 and _rng.randf()<float(one.data.feint)
	one.enter(Hunter.WINDUP)
	# A snapper's partner comes in from the other flank right behind it.
	if one.pack<0: return
	for other in fish:
		if other!=one and other.pack==one.pack and other.state==Hunter.STALK:
			other.side=-one.side
			other.wait=minf(other.wait,other.clock+.45)

func _windup(one:Hunter,dt:float) -> void:
	if not _on_screen(one.mouth(),2.0) or not _track_anchor(one):
		one.sees=false
		one.wait=.2
		one.enter(Hunter.STALK)
		return
	var target:=one.anchor
	var distance:=one.mouth().distance_to(target)
	# The wind-up is the player's chance: a line that got away is let go.
	if distance>_strike_range(one)*1.2+12.0:
		_begin_hunt(one,.5)
		return
	# The line sways sideways with the magnet; its depth stays where it is.
	one.aim=target+Vector2(game.vel.x*distance/_strike_speed(one)*.5,0.0)
	one.look=one.aim-one.pos
	one.jaw_goal=smoothstep(.15,1.0,one.clock/one.wait)
	_steer(one,-one.look.normalized()*34.0,6.0,dt)
	if one.clock>=one.wait:
		one.wait=distance/_strike_speed(one)+.22
		one.tries-=1
		one.enter(Hunter.LUNGE)
		one.vel=(one.aim-one.mouth()).normalized()*_strike_speed(one)*.55
		_puff(one.map(Vector2(one.data.tail,24)),5,28.0)

func _lunge(one:Hunter,dt:float) -> void:
	one.jaw_goal=1.0
	var mouth:=one.mouth()
	# The edge of the picture is a wall for an attack.
	if not _on_screen(mouth,2.0):
		one.enter(Hunter.RECOVER)
		return
	var near:=_nearest_on_line(mouth)
	if one.feint and near.y<46.0:
		# A bluff: veer off in front of the line and come from the other side.
		one.vel=Vector2(-one.vel.x*.25,-absf(one.vel.y)-120.0)
		one.tries+=1
		_begin_hunt(one,.55)
		one.side=-one.side
		return
	# A quick fish covers several pixels per step and must not skip the line.
	if near.y<BITE_REACH+one.vel.length()*dt*.5 and _reachable(near.x):
		_bite(one,near.x,mouth)
		return
	# Limited homing: a late sidestep makes the fish shoot past the line.
	var heading:=one.vel.angle()
	var desired:=(line_point(maxf(22.0,near.x))-mouth).angle()
	heading+=clampf(angle_difference(heading,desired),-налаштування.доворот_у_кидку*dt,налаштування.доворот_у_кидку*dt)
	var speed:=lerpf(one.vel.length(),_strike_speed(one),1.0-exp(-dt*12.0))
	one.vel=Vector2.from_angle(heading)*speed
	one.look=one.vel
	if one.clock>one.wait:
		one.wariness=minf(3.0,one.wariness+.5)
		_pause=maxf(_pause,налаштування.пауза_між_нападами*.4)
		one.enter(Hunter.RECOVER)

func _bite(one:Hunter,back:float,mouth:Vector2) -> void:
	bites+=1
	one.enter(Hunter.HOLD)
	one.hold_left=float(one.data.hold)
	one.shake=0.0
	one.last_axis=0.0
	one.last_whip=-1.0
	one.jaw_goal=.12
	one.side=-1.0 if one.vel.x>0.0 else 1.0
	one.grip={"back":back,"offset":mouth-line_point(back),"speed":one.vel*.30,"held":true}
	grips.append(one.grip)
	# One attack costs one share of the catch; chewing on only wears the line.
	if game.fish_drop_cargo()>0: _puff(game.hook,4,32.0)
	_wear(float(one.data.bite))
	_puff(mouth,8,46.0)
	game.sfx.cue("line_bite")

func _hold(one:Hunter,dt:float,axis:float) -> void:
	# A snapper cannot stand the lantern for long.
	one.hold_left-=dt*(3.0 if game.expedition.scares(one) else 1.0)
	var back:float=one.grip.back
	# Reeling alone is no escape: near the top the teeth slide toward the magnet.
	var roof:=maxf(game.camera_offset.y+SCREEN_INSET,State.SURFACE+налаштування.безпечна_глибина+6.0)
	if line_point(back).y<roof:
		back=maxf(minf(back,24.0),back-SLIP_SPEED*dt)
		one.grip.back=back
	# Out of sight, out of its jaws: nothing gnaws the line behind the picture.
	if not _reachable(back) or not _on_screen(line_point(back),0.0):
		_release(one,false)
		return
	var haul:=float(one.data.haul)*налаштування.тяга_на_дно
	if haul>0.0: game.vel.y=lerpf(game.vel.y,maxf(game.vel.y,haul),1.0-exp(-dt*HAUL_RESPONSE))
	elif game.vel.y>0.0: game.vel.y*=exp(-dt*налаштування.гальмування_спуску)
	# The fish leans away from the line and throws its head left and right.
	var thrash:=sin(one.clock*15.0+one.seed_phase)
	var pull:=Vector2(one.side,.34+.36*sin(one.clock*5.2+one.seed_phase)).normalized()
	# A dragging fish hangs below the bend and backs down with its whole weight.
	if haul>0.0: pull=Vector2(one.side*.55,1.0+.25*sin(one.clock*6.0+one.seed_phase)).normalized()
	var force:=pull*(1500.0+650.0*thrash)*налаштування.сила_ривка
	var offset:Vector2=one.grip.offset
	var speed:Vector2=one.grip.speed
	speed+=(force-offset*115.0-speed*13.0)*dt
	offset=(offset+speed*dt).limit_length(GRIP_LIMIT)
	one.grip.offset=offset
	one.grip.speed=speed
	one.vel=game.vel
	one.look=Vector2(-one.side*30.0,-pull.y*(34.0 if haul>0.0 else 16.0)+thrash*8.0)
	game.vel+=pull*float(one.data.tug)*(.8+.35*thrash)*налаштування.сила_ривка*dt
	_wear(float(one.data.gnaw)*dt)
	if game.mode!=State.DIVING: return
	# Reversing the steering whips the line. The jaws recover between whips, so
	# only a steady, committed rhythm breaks the grip.
	one.shake=maxf(0.0,one.shake-налаштування.риба_відновлює_хватку*dt)
	if absf(axis)>.4:
		var direction:=signf(axis)
		if one.last_axis!=0.0 and direction!=one.last_axis and one.clock-one.last_whip>=налаштування.проміжок_між_ривками:
			one.last_whip=one.clock
			one.shake+=1.0
			one.grip.speed+=Vector2(direction*190.0,-40.0)
			_puff(one.mouth(),3,30.0)
		one.last_axis=direction
	if one.shake>=float(налаштування.ривків_щоб_струсити)*float(one.data.grit): _release(one,true)
	elif one.hold_left<=0.0: _release(one,false)

func _settle_grip(one:Hunter) -> void:
	if one.grip.is_empty() or _line_now().size()<2: return
	one.place_mouth(line_point(one.grip.back)+one.grip.offset)

func _release(one:Hunter,shaken:bool) -> void:
	_let_go(one)
	_puff(one.mouth(),6,40.0)
	if shaken:
		game.expedition.drove_off(one.kind)
		one.wariness=minf(3.0,one.wariness+1.0)
		one.vel=Vector2(one.side*150.0,-30.0)
		one.enter(Hunter.STUNNED)
	else: _retire(one)

func _let_go(one:Hunter) -> void:
	if not one.grip.is_empty(): one.grip.held=false
	one.grip={}
	one.jaw_goal=0.0

func _retire(one:Hunter) -> void:
	_let_go(one)
	if _line_now().size()>1: one.aim=line_point(minf(60.0,_line_reach()))
	one.interest=0.0
	one.cooldown=налаштування.відпочинок_риби*_temper(one)*_rng.randf_range(.75,1.3)/_hunger()+(1.0-one.vitality)*4.0
	_pause=maxf(_pause,налаштування.пауза_між_нападами*_temper(one)/_hunger())
	one.enter(Hunter.RETREAT)

## Everybody lets go and flees; nobody comes back for that many seconds.
func scatter(calm:float) -> void:
	for one in fish:
		if one.state!=Hunter.PATROL: _retire(one)
		one.cooldown=maxf(one.cooldown,calm)

func _wear(amount:float) -> void:
	if game.debug_line_enabled(): return
	integrity=maxf(0.0,integrity-amount*налаштування.шкода_лісці*game.progression.bite_damage_factor())
	if integrity<=0.0 and game.mode==State.DIVING:
		game.line_bitten_through()

# --- Solid bodies ---------------------------------------------------------
func _ceiling() -> float:
	return State.SURFACE+maxf(24.0,налаштування.безпечна_глибина*.75)

func _steer(one:Hunter,wish:Vector2,response:float,dt:float) -> void:
	# Look ahead along the course and lean away from rock before touching it.
	var radius:float=one.data.radius
	var ahead:=one.pos+one.vel*.55
	one.lean_left-=dt
	if one.lean_left<=0.0:
		one.lean_left=.07
		one.lean=(_solid(one,ahead,radius+10.0)-ahead).limit_length(50.0)*2.6
	wish+=one.lean
	if ahead.y<_ceiling(): wish.y+=(_ceiling()-ahead.y)*2.0
	one.vel=one.vel.lerp(wish,1.0-exp(-response*dt))

## Same exact terrain answer as constrain_salvage, skipped in proven water.
func _solid(one:Hunter,at:Vector2,radius:float) -> Vector2:
	if at.distance_to(one.room_at)+radius<=one.room: return at
	if radius<29.0 and _in_passage(at,radius+1.0): return at
	if one.age>=one.room_retry:
		one.room_retry=one.age+.12
		var wide:float=float(one.data.radius)+48.0
		one.room_at=at
		one.room=wide if game.constrain_salvage(at,wide)==at else 0.0
		if radius<=one.room: return at
	return game.constrain_salvage(at,radius)

func _swim(one:Hunter,dt:float) -> void:
	var next:=one.pos+one.vel*dt
	var solid:=_solid(one,next,one.data.radius)
	var push:=solid-next
	if push.length_squared()>.0004:
		var normal:=push.normalized()
		one.vel-=normal*minf(0.0,one.vel.dot(normal))
		if one.state==Hunter.PATROL and one.clock>.8: one.clock=10.0
		elif one.state==Hunter.LUNGE: one.enter(Hunter.RECOVER)
	one.pos=solid

func _shove(one:Hunter,by:Vector2) -> void:
	one.pos=_solid(one,one.pos+by,one.data.radius)

func _separate() -> void:
	for i in range(_active.size()):
		var a:=_active[i]
		for j in range(i+1,_active.size()):
			var b:=_active[j]
			var gap:=b.pos-a.pos
			var reach:=(float(a.data.radius)+float(b.data.radius))*(2.1 if a.pack>=0 and a.pack==b.pack else 1.4)
			var distance:=gap.length()
			if distance>=reach or distance<.01: continue
			var by:=gap/distance*(reach-distance)*.05
			if a.state!=Hunter.HOLD: _shove(a,-by)
			if b.state!=Hunter.HOLD: _shove(b,by)

## Magnet against three circles of the flexible body. A hard hit stuns.
func _touch_magnet(dt:float) -> void:
	if game.mode!=State.DIVING: return
	var magnet:Vector2=game.hook
	for one in _active:
		if one.pos.distance_squared_to(magnet)>5200.0: continue
		var girth:float=one.data.girth
		one.knock_left-=dt
		for part in [Vector2(float(one.data.nose)-8.0,girth*.62),Vector2(float(one.data.nose)-24.0,girth*.9),Vector2(float(one.data.mid)+2.0,girth),Vector2(float(one.data.mid)-14.0,girth*.66)]:
			var gap:Vector2=one.map(Vector2(part.x,24))-magnet
			var reach:float=part.y+game.tuning.puck_radius
			var distance:=gap.length()
			if distance>=reach or distance<.01: continue
			var normal:=gap/distance
			var closing:float=(game.vel-one.vel).dot(normal)
			# Mostly sideways: a rising magnet must not lift the fish with it.
			var away:=normal
			if absf(away.x)<.35: away.x=.35*(signf(away.x) if absf(away.x)>.02 else one.side)
			away=away.normalized()*Vector2(1.0,KNOCK_LIFT)
			if one.state!=Hunter.HOLD: _shove(one,away*minf(reach-distance,NUDGE_SPEED*dt))
			if closing<=0.0: continue
			# The magnet pays for the contact with speed while it squeezes by.
			game.vel-=normal*closing*(1.0-exp(-dt*3.0))
			if closing>62.0 and one.state!=Hunter.STUNNED and one.knock_left<=0.0:
				if one.state==Hunter.HOLD: game.expedition.drove_off(one.kind)
				_let_go(one)
				one.knock_left=1.8
				one.vel=one.vel.limit_length(30.0)+away*KNOCK_SPEED
				one.wariness=minf(3.0,one.wariness+1.0)
				one.enter(Hunter.STUNNED)
				_puff(magnet+normal*game.tuning.puck_radius,7,44.0)
				game.sfx.cue("line_limit")
			break

## Released bends ring like a plucked string, then disappear.
func _relax_grips(dt:float) -> void:
	for i in range(grips.size()-1,-1,-1):
		var grip:=grips[i]
		if grip.held: continue
		grip.speed+=(-grip.offset*620.0-grip.speed*8.5)*dt
		grip.offset+=grip.speed*dt
		if (grip.offset.length()<.25 and grip.speed.length()<7.0) or game.mode!=State.DIVING: grips.remove_at(i)

# --- Drawing --------------------------------------------------------------
func _puff(at:Vector2,count:int,speed:float) -> void:
	for i in range(count):
		if _bubbles.size()>=48: return
		_bubbles.append({"p":at,"v":Vector2.from_angle(_rng.randf_range(0,TAU))*_rng.randf_range(.3,1.0)*speed,"life":_rng.randf_range(.5,1.15),"seed":_rng.randf_range(0,TAU),"big":_rng.randf()<.35})

func present() -> void:
	# An empty view needs one last clearing redraw and then nothing at all.
	var seen:bool=not _bubbles.is_empty() or shock_left>0.0 or (_line_exists() and game.progression.shock_ready() and (holding() or game.expedition.boss.gripping() or shock_cooldown>0.0))
	if not seen:
		var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(70.0)
		for one in fish:
			if view.has_point(one.pos):
				seen=true
				break
	if seen or _was_drawn: queue_redraw()
	_was_drawn=seen

func _tint(one:Hunter) -> Color:
	var depth:=clampf((one.pos.y-State.SURFACE)/float(game.world_extent().y),0.0,1.0)
	var base:=Color(.90,.96,.98).lerp(Color(.60,.74,.88),depth)
	if one.hidden: return Color(.30,.46,.52,.55)
	if one.shock_flash>0.0:
		var flash:=clampf(one.shock_flash/.72,0.0,1.0)*(.55+.45*absf(sin(one.shock_flash*55.0)))
		return base.lerp(Color(1.45,1.8,2.0),flash)
	return base

func _electric_at(path:PackedVector2Array,back:float)->Vector2:
	var remaining:=maxf(0.0,back)
	for i in range(path.size()-1,0,-1):
		var distance:=path[i].distance_to(path[i-1])
		if remaining<=distance:
			return path[i].lerp(path[i-1],remaining/maxf(distance,.001))
		remaining-=distance
	return path[0]

## Drawn above the darkness: lightning shines and its label must be readable.
func draw_shock(canvas:CanvasItem)->void:
	if not _line_exists() or not game.progression.shock_ready():return
	var age:=1.0-shock_left/SHOCK_SECONDS
	if shock_left>0.0 and not shock_contacts.is_empty():
		var live:PackedVector2Array=game.rig.visible_line_path(game)
		if not grips.is_empty():live=game.rig._with_grips(live,grips)
		if live.size()>=2:
			var reach:=0.0
			for i in range(1,live.size()):reach+=live[i].distance_to(live[i-1])
			var fade:=smoothstep(0.0,.12,shock_left)
			for back:float in shock_contacts:
				var radius:=12.0+age*136.0
				var first:=maxf(0.0,back-radius)
				var last:=minf(reach,back+radius)
				var points:=PackedVector2Array()
				var samples:=mini(52,maxi(2,ceili((last-first)/5.0)))
				for j in range(samples+1):
					var at:=_electric_at(live,lerpf(first,last,float(j)/samples))
					if at.y<State.SURFACE:continue
					var jitter:=sin(float(j)*4.7+age*32.0+back)*2.6*sin(PI*float(j)/samples)
					points.append((at+Vector2(jitter,0)).round())
				if points.size()<2:continue
				canvas.draw_polyline(points,Color(.08,.65,1.0,.24*fade),5.0,false)
				canvas.draw_polyline(points,Color(.18,.93,1.0,.86*fade),2.6,false)
				canvas.draw_polyline(points,Color(.89,1.0,1.0,fade),1.0,false)
				for j in range(2,points.size()-1,4):
					var at:=points[j]
					var side:=1.0 if j%8==2 else -1.0
					var fork:=PackedVector2Array([at,at+Vector2(side*6.0,-4.0),at+Vector2(side*11.0,3.0),at+Vector2(side*15.0,-2.0)])
					canvas.draw_polyline(fork,Color(.53,.97,1.0,.72*fade),1.0,false)
			for one in fish:
				if one.shock_flash<=0.0:continue
				var fade_f:=clampf(one.shock_flash/.72,0.0,1.0)
				for j in range(4):
					var at:=one.spine[clampi(j*4,0,one.spine.size()-1)]
					var angle:=float(j)*2.1+age*8.0
					var tip:=at+Vector2.from_angle(angle)*11.0
					canvas.draw_polyline(PackedVector2Array([at,(at+tip)*.5+Vector2(3,-2),tip]),Color(.65,.98,1.0,fade_f),1.0,false)
	if holding() or game.expedition.boss.gripping() or shock_cooldown>0.0:
		var label:="E  SHOCK" if shock_cooldown<=0.0 else "E  %.1f s" % shock_cooldown
		var font:=ThemeDB.fallback_font
		var size:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,11)
		var at:Vector2=game.hook.round()+Vector2(-size.x*.5,-24.0)
		canvas.draw_rect(Rect2(at-Vector2(4,11),Vector2(size.x+8,15)),Color(.035,.09,.14,.88))
		canvas.draw_rect(Rect2(at-Vector2(4,11),Vector2(size.x+8,15)),Color(.24,.73,.78,.84),false,1.0)
		canvas.draw_string(font,at,label,HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color(.78,.97,1.0))

func _draw() -> void:
	if game==null or not game.is_hunting_region(): return
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(70.0)
	for one in fish:
		if not view.has_point(one.pos): continue
		one.pose(_tint(one))
		var shape:=one.mesh()
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),shape.order,one.points,one.colors,shape.uvs,PackedInt32Array(),PackedFloat32Array(),атлас.get_rid())
	for b in _bubbles:
		var ink:=Color(.72,.88,.85,clampf(b.life*1.3,0.0,.75))
		var at:Vector2=b.p.round()
		if b.big: draw_rect(Rect2(at,Vector2(2,2)),ink,false,1.0)
		else: draw_rect(Rect2(at,Vector2.ONE),ink)

func lure_at(one:Hunter) -> Vector2:
	return one.map(one.data.lure)

## Lures and the flash in an eye before the strike shine through the dark.
func draw_shine(canvas:CanvasItem) -> void:
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(70.0)
	for one in fish:
		if not view.has_point(one.pos): continue
		if one.data.has("lure"):
			var lure:=lure_at(one)
			var glow:float=(.75+.25*sin(one.age*3.1+one.seed_phase)+one.jaw*.5)*game.expedition.lure_shine(one)
			for ring in [[15.0,.035],[9.0,.06],[4.5,.13]]:
				canvas.draw_circle(lure,ring[0],Color(.55,.95,.86,ring[1]*glow))
		if one.glint>0.0 and game.expedition.lure_shine(one)>.1:
			var eye:=one.map(one.data.eye)
			var flash:=sin(one.glint*PI)
			var arm:=2.0+6.0*flash
			var ink:=Color(1.0,.93,.70,flash)
			canvas.draw_rect(Rect2(eye-Vector2(arm,.5),Vector2(arm*2.0,1.0)),ink)
			canvas.draw_rect(Rect2(eye-Vector2(.5,arm),Vector2(1.0,arm*2.0)),ink)
	draw_shock(canvas)
