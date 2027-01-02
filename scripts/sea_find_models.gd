extends RefCounted
## The sixteen finds of the open sea as 3D models, in the order of
## expedition_log.gd: OPEN_SEA. tools/expedition_models.gd bakes them with "-- sea".
const F = preload("res://scripts/find_models.gd")
## Every model is scaled to the same reach, so none leaves its atlas cell.
const REACH := 1.13

static func build(index: int) -> Node3D:
	var root:=Node3D.new()
	var model:=Node3D.new()
	root.add_child(model)
	match index:
		0: _mask(model)
		1: _amphora(model)
		2: _trident(model)
		3: _seahorse(model)
		4: _wheel(model)
		5: _bottle(model)
		6: _hourglass(model)
		7: _spyglass(model)
		8: _cannon(model)
		9: _helmet(model)
		10: _telegraph(model)
		11: _periscope(model)
		12: _gauge(model)
		13: _gramophone(model)
		14: _crab(model)
		15: _shell(model)
	model.scale=Vector3.ONE*REACH/maxf(.1,_reach(model,Transform3D.IDENTITY))
	return root

static func _reach(node: Node3D, above: Transform3D) -> float:
	var far:=0.0
	for child in node.get_children():
		var place: Transform3D=above*child.transform
		if child is MeshInstance3D:
			for surface in range(child.mesh.get_surface_count()):
				for point: Vector3 in child.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]: far=maxf(far,(place*point).length())
		far=maxf(far,_reach(child,place))
	return far

# --- Materials ------------------------------------------------------------
static func _gold() -> ShaderMaterial: return F._finish(Color("#d9a93f"),Color("#8a6a30"),.45,.30,.4)
static func _copper() -> ShaderMaterial: return F._finish(Color("#b5663d"),Color("#4f8f7c"),.75,.42,.35)
static func _bright() -> ShaderMaterial: return F._finish(Color("#d3ab62"),Color("#6b7f5c"),.35,.35,.35)
static func _dark() -> ShaderMaterial: return F._finish(Color("#16262b"),Color("#2c4a4c"),.4,.25)
static func _ivory() -> ShaderMaterial: return F._finish(Color("#e3d6b0"),Color("#a08a5c"),.4,.5)
static func _glass(alpha:float=.20) -> ShaderMaterial:
	var sh:=Shader.new()
	sh.code="shader_type spatial; render_mode blend_mix,depth_draw_never,cull_back; uniform float a; void fragment(){ float f=pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),1.7); ALBEDO=mix(vec3(.30,.62,.56),vec3(.80,.97,.91),f); ALPHA=clamp(a+f*.85,0.0,.95); ROUGHNESS=.06; SPECULAR=.9; EMISSION=vec3(.10,.17,.16)*f; }"
	var m:=ShaderMaterial.new(); m.shader=sh; m.set_shader_parameter("a",alpha); return m

# --- Models ---------------------------------------------------------------
## The same tube through a soft curve instead of straight pieces.
static func _bend(points:Array,radii:Array,sides:int=12) -> ArrayMesh:
	if points.size()<3: return F._tube(points,radii,sides)
	var ps:=[]; var rs:=[]; var n:=points.size()
	for i in range(n-1):
		var a:Vector3=points[maxi(i-1,0)]; var b:Vector3=points[i]; var c:Vector3=points[i+1]; var d:Vector3=points[mini(i+2,n-1)]
		for k in range(6):
			var t:=k/6.0
			ps.append(b.cubic_interpolate(c,a,d,t)); rs.append(maxf(.004,lerpf(radii[i],radii[i+1],smoothstep(0,1,t) if n>3 else t)))
	ps.append(points[n-1]); rs.append(radii[n-1])
	return F._tube(ps,rs,sides)

static func _mask(r: Node3D) -> void:
	var g=_gold(); var hi=F._finish(Color("#edc763"),Color("#a07c38"),.3,.28,.4); var teal=F._finish(Color("#2b8f8a"),Color("#1d5b60"),.4,.3)
	# A shell of a face: an egg cut flat, with brow, nose and lips on it.
	F._add(r,F._ball(1.0),g,Vector3(0,-.06,-.08),Vector3.ZERO,Vector3(.62,.84,.36))
	F._add(r,_bend([Vector3(0,.22,.24),Vector3(0,.0,.34),Vector3(0,-.17,.40),Vector3(0,-.22,.30)],[.05,.07,.10,.04]),hi)
	for s: float in [-1.0,1.0]:
		F._add(r,_bend([Vector3(s*.05,.24,.28),Vector3(s*.25,.33,.25),Vector3(s*.46,.20,.12)],[.045,.05,.025]),hi)
		F._add(r,F._ball(.13),_dark(),Vector3(s*.25,.10,.215),Vector3(0,0,s*.12),Vector3(1.15,.50,.5))
		F._add(r,F._ball(.05),teal,Vector3(s*.25,.10,.275))
		F._add(r,F._ball(.24),g,Vector3(s*.29,-.15,.135),Vector3(0,0,s*-.5),Vector3(1.05,.62,.42))
		F._add(r,F._ring(.11,.035),hi,Vector3(s*.64,-.16,-.06),Vector3(PI*.5,s*.5,0))
		F._add(r,F._ball(.075),teal,Vector3(s*.66,-.36,-.04),Vector3.ZERO,Vector3(1,1.5,1))
	F._add(r,F._ball(.17),g,Vector3(0,-.70,.10),Vector3.ZERO,Vector3(1.1,.75,.6))
	F._add(r,_bend([Vector3(-.17,-.43,.20),Vector3(0,-.415,.27),Vector3(.17,-.43,.20)],[.02,.045,.02]),hi)
	F._add(r,_bend([Vector3(-.14,-.50,.18),Vector3(0,-.52,.25),Vector3(.14,-.50,.18)],[.02,.05,.02]),hi)
	F._add(r,_bend([Vector3(-.60,.36,-.02),Vector3(-.34,.53,.17),Vector3(0,.58,.24),Vector3(.34,.53,.17),Vector3(.60,.36,-.02)],[.07,.08,.085,.08,.07]),hi)
	# A crown of rays that end in waves.
	for i in range(9):
		var a:=lerpf(-1.12,1.12,i/8.0); var l:=.50 if i%2==0 else .34
		var d:=Vector3(sin(a),cos(a),0); var c:=Vector3(0,.10,-.06)
		F._add(r,_bend([c+d*.52,c+d*(.52+l*.6),c+d*(.52+l)],[.085,.06,.012]),g if i%2 else hi,Vector3.ZERO)
	F._add(r,F._ball(.10),teal,Vector3(0,.60,.31),Vector3.ZERO,Vector3(.9,1.1,.6))

static func _amphora(r: Node3D) -> void:
	var clay=F._finish(Color("#b5683f"),Color("#8d9a86"),.55,.8); var black=F._finish(Color("#2a2322"),Color("#6a5a4c"),.45,.6)
	F._add(r,F._lathe([Vector2(0,-1.02),Vector2(.09,-1.0),Vector2(.11,-.90),Vector2(.17,-.76),Vector2(.34,-.44),Vector2(.49,-.08),Vector2(.52,.16),Vector2(.44,.36),Vector2(.24,.50),Vector2(.17,.58),Vector2(.16,.86),Vector2(.25,.92),Vector2(.26,1.0),Vector2(.18,1.0),Vector2(.11,.86),Vector2(.10,.5)],30),clay)
	for p in [[-.30,.424],[.02,.518],[.30,.487]]: F._add(r,F._lathe([Vector2(p[1]-.03,-.03),Vector2(p[1]+.006,-.022),Vector2(p[1]+.006,.022),Vector2(p[1]-.03,.03)],30),black,Vector3(0,p[0],0))
	F._add(r,F._lathe([Vector2(.16,.60),Vector2(.178,.62),Vector2(.172,.80),Vector2(.16,.84)],24),black)
	# A frieze of running waves between the two bands.
	for i in range(11):
		var a:=TAU*i/11.0; var q:=Vector3(cos(a),0,sin(a)); var t:=Vector3(-sin(a),0,cos(a))
		F._add(r,_bend([q*.515-t*.13+Vector3(0,.07,0),q*.525-t*.03+Vector3(0,.20,0),q*.515+t*.06+Vector3(0,.20,0),q*.525+t*.05+Vector3(0,.12,0)],[.018,.026,.022,.010],6),black)
	for s: float in [-1.0,1.0]: F._add(r,_bend([Vector3(s*.16,.80,0),Vector3(s*.38,.84,0),Vector3(s*.50,.66,0),Vector3(s*.46,.34,0)],[.05,.055,.055,.06]),clay)
	var sh=F._finish(Color("#cfc7ac"),Color("#9fa590"),.4,.8)
	for p in [Vector3(.30,-.34,.24),Vector3(.38,-.24,.20),Vector3(.24,-.46,.20),Vector3(-.36,.28,.30)]: F._add(r,F._lathe([Vector2(.07,0),Vector2(.04,.06),Vector2(.02,.06),Vector2(.02,.02)],8),sh,p,Vector3(1.1,.9,0))

static func _trident(r: Node3D) -> void:
	var b=F._finish(Color("#a98a4c"),Color("#3f8a78"),.95,.45,.35); var g=_gold()
	F._add(r,_bend([Vector3(0,-1.15,0),Vector3(0,-.2,0),Vector3(0,.12,0)],[.065,.07,.09]),b)
	for y in [-.95,-.55,-.15]: F._add(r,F._ring(.085,.03),g,Vector3(0,y,0))
	F._add(r,_bend([Vector3(0,.05,0),Vector3(0,.62,0),Vector3(0,.80,0)],[.07,.055,.05]),b)
	F._add(r,_bend([Vector3(0,.72,0),Vector3(0,.84,0),Vector3(0,1.18,0)],[.03,.15,.008]),g,Vector3.ZERO,Vector3.ZERO,Vector3(1,1,.45))
	for s: float in [-1.0,1.0]:
		F._add(r,_bend([Vector3(0,.04,0),Vector3(s*.26,.02,0),Vector3(s*.46,.18,0),Vector3(s*.44,.44,0),Vector3(s*.47,.66,0)],[.06,.065,.065,.055,.045]),b)
		F._add(r,_bend([Vector3(s*.47,.58,0),Vector3(s*.475,.70,0),Vector3(s*.50,1.02,0)],[.03,.13,.008]),g,Vector3.ZERO,Vector3.ZERO,Vector3(1,1,.45))
		F._add(r,_bend([Vector3(s*.10,-.02,0),Vector3(s*.26,-.16,0),Vector3(s*.20,-.28,0),Vector3(s*.11,-.20,0)],[.045,.04,.03,.015]),g)
	F._add(r,F._ball(.13),F._finish(Color("#2f9a95"),Color("#1c5c62"),.3,.18),Vector3(0,.07,.08))

static func _seahorse(r: Node3D) -> void:
	var j=F._finish(Color("#4f9f7c"),Color("#a9cfae"),.55,.22); var d=F._finish(Color("#2f7560"),Color("#6fae8e"),.5,.3); var g=_gold()
	var pts=[Vector3(-.30,.62,0),Vector3(-.02,.70,0),Vector3(.20,.52,0),Vector3(.20,.24,0),Vector3(.02,-.04,0),Vector3(-.02,-.32,0),Vector3(.12,-.58,0),Vector3(.12,-.82,0),Vector3(-.08,-.92,0),Vector3(-.22,-.78,0),Vector3(-.12,-.66,0)]
	F._add(r,_bend(pts,[.17,.23,.19,.20,.29,.24,.16,.11,.085,.06,.03],16),j,Vector3.ZERO,Vector3.ZERO,Vector3(1,1,.8))
	F._add(r,_bend([Vector3(-.30,.60,0),Vector3(-.52,.50,0),Vector3(-.74,.42,0),Vector3(-.80,.40,0)],[.14,.085,.07,.09]),j)
	# Carved rings follow the bend of the body.
	for k in range(13):
		var t:=2.6+k*.46; var i:=int(t); var u:=t-i
		if i+1>=pts.size(): break
		var a:Vector3=pts[i]; var b:Vector3=pts[i+1]; var c:=a.cubic_interpolate(b,pts[maxi(i-1,0)],pts[mini(i+2,pts.size()-1)],u); var w:float=lerpf([.17,.23,.19,.20,.29,.24,.16,.11,.085,.06,.03][i],[.17,.23,.19,.20,.29,.24,.16,.11,.085,.06,.03][i+1],u)
		F._add(r,F._ring(w*1.0,.022),d,c,Vector3(0,0,(b-a).angle_to(Vector3.UP)*(1 if (b-a).x<0 else -1)),Vector3(1,1,.8))
	for s: float in [-1.0,1.0]: F._add(r,F._ball(.06),g,Vector3(-.16,.70,s*.155)); F._add(r,F._ball(.03),_dark(),Vector3(-.175,.70,s*.205))
	for p in [[-.06,.90,.02,1.12],[.10,.86,.24,1.06],[.24,.74,.42,.88],[.36,.56,.56,.62]]: F._add(r,_bend([Vector3(p[0]-.02,p[1]-.14,0),Vector3(p[0],p[1],0),Vector3(p[2],p[3],0)],[.09,.055,.01]),d)
	for i in range(5): F._add(r,_bend([Vector3(.22,.14-i*.07,0),Vector3(.44,.24-i*.10,0),Vector3(.60,.22-i*.13,0)],[.03,.03,.008],8),d)
	F._add(r,F._ring(.215,.035),g,Vector3(.22,.36,0),Vector3(0,0,.05),Vector3(1,1,.82))

static func _wheel(r: Node3D) -> void:
	var w=F._finish(Color("#8a5630"),Color("#55604a"),.45,.75,0,F.Pattern.WOOD); var b=F._brass(); var h=_bright(); var flat:=Vector3(PI*.5,0,0)
	F._add(r,F._ring(.68,.095),w,Vector3.ZERO,flat)
	for f: float in [-1.0,1.0]: F._add(r,F._ring(.68,.03),h,Vector3(0,0,f*.085),flat)
	for i in range(8):
		if i==5: # One spoke broke off with the handle.
			F._add(r,_bend([Vector3(cos(TAU*i/8.0),sin(TAU*i/8.0),0)*.15,Vector3(cos(TAU*i/8.0),sin(TAU*i/8.0),0)*.66],[.055,.05]),w); continue
		var d:=Vector3(cos(TAU*i/8.0),sin(TAU*i/8.0),0)
		F._add(r,_bend([d*.15,d*.34,d*.42,d*.66,d*.78,d*.84,d*.98,d*1.10,d*1.14],[.055,.06,.075,.05,.045,.065,.075,.055,.02]),w)
		F._add(r,F._ball(.035),h,d*.68+Vector3(0,0,.10))
	F._add(r,F._drum(.20,.20,.24),b,Vector3.ZERO,flat); F._add(r,F._ring(.20,.035),h,Vector3(0,0,.12),flat); F._add(r,F._ball(.11),h,Vector3(0,0,.12))
	var weed=F._finish(Color("#56733a"),Color("#33502f"),.5,.6)
	for p in [[-.52,-.44],[-.44,-.52],[.30,-.61]]: F._add(r,_bend([Vector3(p[0],p[1],.08),Vector3(p[0]-.05,p[1]-.20,.12),Vector3(p[0]+.05,p[1]-.38,.10),Vector3(p[0],p[1]-.52,.12)],[.03,.045,.035,.008],6),weed,Vector3.ZERO)

static func _bottle(r: Node3D) -> void:
	var w=F._wood(); var s=_ivory()
	var hull:=Node3D.new(); r.add_child(hull); hull.position=Vector3(-.16,-.06,.02); hull.scale=Vector3(1,.86,1)
	F._add(hull,_bend([Vector3(-.52,.06,0),Vector3(-.40,-.02,0),Vector3(0,-.06,0),Vector3(.36,-.02,0),Vector3(.56,.10,0)],[.05,.11,.13,.10,.01]),F._finish(Color("#7d3f2c"),Color("#4f3227"),.4,.6,0,F.Pattern.WOOD),Vector3.ZERO,Vector3.ZERO,Vector3(1,1,.8))
	F._add(hull,_bend([Vector3(.46,.08,0),Vector3(.72,.20,0)],[.02,.01]),w)
	for m in [[-.30,.40],[-.02,.46],[.26,.38]]:
		F._add(hull,_bend([Vector3(m[0],.02,0),Vector3(m[0],m[1]+.04,0)],[.018,.01]),w)
		for k in range(2):
			var y:float=.17+k*(m[1]-.14)*.5; var q:float=.13-k*.03; var hh:float=(m[1]-.14)*.24
			F._add(hull,_bend([Vector3(m[0]+.02,y-hh,0),Vector3(m[0]+.08,y,0),Vector3(m[0]+.02,y+hh,0)],[.02,.025,.02],8),s,Vector3.ZERO,Vector3.ZERO,Vector3(1,1,1))
			var sail:=SphereMesh.new(); sail.radius=1; sail.height=2
			F._add(hull,sail,s,Vector3(m[0]+.03,y,0),Vector3.ZERO,Vector3(.045,hh*.95,.17-k*.04))
	F._add(hull,F._box(.07,.05,.01),F._finish(Color("#a8402f"),Color("#a8402f"),0,.5),Vector3(-.055,.52,0))
	F._add(r,F._lathe([Vector2(0,-.90),Vector2(.46,-.86),Vector2(.49,-.6),Vector2(.49,.22),Vector2(.40,.42),Vector2(0,.50)],28),F._finish(Color("#2b7186"),Color("#8fc9c6"),.5,.25),Vector3(0,-.27,0),Vector3(0,0,-PI*.5),Vector3(.38,1,.86))
	var side:=Vector3(0,0,-PI*.5)
	F._add(r,F._lathe([Vector2(0,-.98),Vector2(.42,-.98),Vector2(.52,-.90),Vector2(.54,-.60),Vector2(.54,.24),Vector2(.46,.46),Vector2(.26,.62),Vector2(.17,.74),Vector2(.16,.98)],32),_glass(),Vector3.ZERO,side)
	F._add(r,F._lathe([Vector2(.16,.92),Vector2(.215,.94),Vector2(.215,1.02),Vector2(.15,1.04)],20),_glass(.6),Vector3.ZERO,side)
	F._add(r,F._drum(.16,.14,.26),F._finish(Color("#a97c4e"),Color("#6f5136"),.5,.9),Vector3(1.05,0,0),side)
	var rope=F._finish(Color("#b39a68"),Color("#6f6a4a"),.5,.9)
	for x in [.70,.76,.82]: F._add(r,F._ring(.19,.032),rope,Vector3(x,0,0),side)
	# One long highlight is what makes glass out of it.
	F._add(r,_bend([Vector3(-.66,.42,.345),Vector3(-.3,.425,.345),Vector3(.10,.42,.34)],[.004,.014,.004]),F._finish(Color("#f2fff8"),Color("#f2fff8"),0,.2))

static func _hourglass(r: Node3D) -> void:
	var b=F._brass(); var h=_bright(); var w=F._wood(); var sand=F._finish(Color("#e0b869"),Color("#b98c47"),.3,.9)
	for y: float in [-.92,.92]:
		F._add(r,F._drum(.62,.62,.12),w,Vector3(0,y,0)); F._add(r,F._ring(.62,.045),h,Vector3(0,y,0)); F._add(r,F._drum(.48,.48,.05),b,Vector3(0,y-signf(y)*.08,0))
	for i in range(4):
		var a:=TAU*i/4.0+.5; var c:=Vector3(cos(a)*.52,0,sin(a)*.52)
		F._add(r,_bend([c+Vector3(0,-.86,0),c+Vector3(0,-.5,0),c+Vector3(0,-.12,0),c,c+Vector3(0,.12,0),c+Vector3(0,.5,0),c+Vector3(0,.86,0)],[.045,.055,.04,.085,.04,.055,.045]),b)
	F._add(r,F._lathe([Vector2(0,-.80),Vector2(.37,-.78),Vector2(.37,-.64),Vector2(.22,-.50),Vector2(0,-.34)],24),sand)
	F._add(r,F._lathe([Vector2(0,.06),Vector2(.08,.12),Vector2(.24,.28),Vector2(.31,.38),Vector2(0,.33)],24),sand); F._add(r,F._drum(.014,.014,.5),sand,Vector3(0,-.14,0))
	F._add(r,F._lathe([Vector2(.36,-.84),Vector2(.42,-.68),Vector2(.38,-.44),Vector2(.20,-.20),Vector2(.06,-.04),Vector2(.06,.04),Vector2(.20,.20),Vector2(.38,.44),Vector2(.42,.68),Vector2(.36,.84)],30),_glass(.14)); F._add(r,F._ring(.075,.03),h)

static func _spyglass(r: Node3D) -> void:
	var b=F._brass(); var h=_bright(); var l=F._finish(Color("#5b3324"),Color("#3c3a2c"),.5,.8)
	F._add(r,F._drum(.25,.25,.86),l,Vector3(0,.55,0))
	F._add(r,F._lathe([Vector2(.25,.92),Vector2(.31,.96),Vector2(.31,1.12),Vector2(.25,1.13),Vector2(.24,1.04)],28),h); F._add(r,F._drum(.25,.25,.02),F._finish(Color("#4f9aa0"),Color("#b8efe6"),.5,.07),Vector3(0,1.07,0))
	F._add(r,F._lathe([Vector2(.25,.14),Vector2(.29,.12),Vector2(.29,.02),Vector2(.20,0)],28),h)
	F._add(r,F._drum(.20,.20,.50),b,Vector3(0,-.22,0)); F._add(r,F._ring(.20,.035),h,Vector3(0,-.46,0)); F._add(r,F._drum(.155,.155,.46),b,Vector3(0,-.68,0)); F._add(r,F._lathe([Vector2(.155,-.88),Vector2(.21,-.92),Vector2(.21,-1.02),Vector2(.13,-1.10),Vector2(.07,-1.06)],28),h)
	for y: float in [.28,.82]: F._add(r,F._ring(.255,.022),h,Vector3(0,y,0))
	for i in range(7): F._add(r,F._ring(.254,.012),F._finish(Color("#b39a68"),Color("#6f6a4a"),.4,.9),Vector3(0,.46+i*.03,0))
	F._add(r,_bend([Vector3(.26,.28,0),Vector3(.52,.16,.05),Vector3(.56,-.14,.05),Vector3(.44,-.36,0),Vector3(.52,-.58,0)],[.022,.022,.022,.022,.022]),F._finish(Color("#a8402f"),Color("#6f3a2c"),.4,.8)); F._add(r,_bend([Vector3(.52,-.56,0),Vector3(.53,-.68,0),Vector3(.55,-.84,0)],[.03,.06,.05]),F._finish(Color("#c8553d"),Color("#6f3a2c"),.3,.9))

static func _cannon(r: Node3D) -> void:
	var i=F._finish(Color("#3f4d4e"),Color("#8a5131"),.75,.5,.3); var w=F._finish(Color("#7f4d2c"),Color("#55604a"),.45,.8,0,F.Pattern.WOOD); var h=_bright(); var tip:=Vector3(0,0,-PI*.5+.14)
	var g:=Node3D.new(); r.add_child(g); g.position=Vector3(.02,.18,0); g.rotation=tip
	F._add(g,F._lathe([Vector2(0,-1.02),Vector2(.07,-1.0),Vector2(.09,-.92),Vector2(.05,-.84),Vector2(.20,-.80),Vector2(.31,-.70),Vector2(.32,-.40),Vector2(.28,-.36),Vector2(.27,.05),Vector2(.24,.09),Vector2(.20,.70),Vector2(.27,.84),Vector2(.27,.94),Vector2(.14,.95),Vector2(.13,.55),Vector2(0,.5)],30),i)
	for p in [[-.62,.325],[-.38,.315],[.07,.265],[.62,.215]]: F._add(g,F._ring(p[1],.028),h,Vector3(0,p[0],0))
	F._add(g,F._drum(.075,.075,.84),i,Vector3(0,-.08,0),Vector3(PI*.5,0,0))
	for z: float in [-.34,.34]:
		F._add(r,F._box(1.24,.22,.11),w,Vector3(-.18,-.36,z)); F._add(r,F._box(.78,.22,.11),w,Vector3(0,-.17,z)); F._add(r,F._box(.36,.16,.11),w,Vector3(.10,.0,z))
		for x: float in [-.60,.28]: F._add(r,F._drum(.20,.20,.12),w,Vector3(x,-.56,z*1.34),Vector3(PI*.5,0,0)); F._add(r,F._ring(.19,.028),i,Vector3(x,-.56,z*1.34+signf(z)*.06),Vector3(PI*.5,0,0)); F._add(r,F._ball(.05),h,Vector3(x,-.56,z*1.34+signf(z)*.08))
	for x: float in [-.60,.28]: F._add(r,F._drum(.05,.05,.95),i,Vector3(x,-.56,0),Vector3(PI*.5,0,0))
	F._add(r,F._box(.9,.08,.6),w,Vector3(-.16,-.44,0))

static func _helmet(r: Node3D) -> void:
	var c=_copper(); var b=_bright()
	F._add(r,F._lathe([Vector2(0,.80),Vector2(.22,.77),Vector2(.44,.66),Vector2(.60,.46),Vector2(.66,.20),Vector2(.63,-.06),Vector2(.53,-.28),Vector2(.50,-.38)],32),c)
	F._add(r,F._lathe([Vector2(.50,-.34),Vector2(.58,-.36),Vector2(.58,-.44),Vector2(.66,-.50),Vector2(.86,-.66),Vector2(.94,-.82),Vector2(.90,-.84),Vector2(.5,-.62)],32),c)
	F._add(r,F._ring(.56,.05),b,Vector3(0,-.38,0))
	for i in range(10):
		var a:=TAU*i/10.0+.2; F._add(r,F._ball(.05),b,Vector3(cos(a)*.80,-.60,sin(a)*.80))
	for w in [[0.0,.27,.15],[1.25,.20,.20],[-1.25,.20,.20]]:
		var h:=Node3D.new(); r.add_child(h); h.position=Vector3(0,w[2],0); h.rotation=Vector3(0,w[0],0)
		F._add(h,F._drum(w[1],w[1]+.05,.16),b,Vector3(0,0,.62),Vector3(PI*.5,0,0))
		F._add(h,F._drum(w[1]-.05,w[1]-.05,.02),_dark(),Vector3(0,0,.705),Vector3(PI*.5,0,0))
		F._add(h,F._ring(w[1]-.01,.04),b,Vector3(0,0,.70),Vector3(PI*.5,0,0))
		for x in [-.33,.33]: F._add(h,_bend([Vector3(x*w[1]*1.6,-w[1]*.8,.72),Vector3(x*w[1]*1.6,w[1]*.8,.72)],[.018,.018],6),b)
		F._add(h,_bend([Vector3(-w[1]*.9,0,.725),Vector3(w[1]*.9,0,.725)],[.018,.018],6),b)
		F._add(h,F._ball(.05),F._finish(Color("#dff3ee"),Color("#dff3ee"),0,.1),Vector3(-w[1]*.36,w[1]*.36,.70),Vector3(0,0,.6),Vector3(1.3,.5,.3))
	F._add(r,_bend([Vector3(.20,.66,-.30),Vector3(.32,.86,-.40),Vector3(.50,.84,-.52)],[.09,.085,.085]),b)
	F._add(r,F._ring(.11,.035),b,Vector3(0,.86,0),Vector3(PI*.5,0,0))

static func _telegraph(r: Node3D) -> void:
	var b=F._brass(); var h=_bright(); var n=F._finish(Color("#1f4352"),Color("#3b6668"),.35,.5); var red=F._finish(Color("#a8402f"),Color("#6f3a2c"),.3,.5); var flat:=Vector3(PI*.5,0,0)
	F._add(r,F._lathe([Vector2(0,-1.05),Vector2(.42,-1.05),Vector2(.44,-.98),Vector2(.24,-.90),Vector2(.13,-.78),Vector2(.11,-.45),Vector2(.17,-.38)],24),b)
	F._add(r,F._drum(.62,.62,.34),b,Vector3(0,.20,0),flat)
	for f: float in [-1.0,1.0]:
		F._add(r,F._drum(.54,.54,.03),_ivory(),Vector3(0,.20,f*.18),flat); F._add(r,F._ring(.58,.05),h,Vector3(0,.20,f*.18),flat)
		# Coloured orders around the dial, as on a real bridge.
		for i in range(8):
			var a:=TAU*(i+.5)/8.0; var m:=PrismMesh.new(); m.size=Vector3(.30,.26,.03)
			F._add(r,m,(red if i<4 else n),Vector3(sin(a)*.37,.20+cos(a)*.37,f*.195),Vector3(0,0,-a+PI))
		F._add(r,F._drum(.12,.12,.06),h,Vector3(0,.20,f*.21),flat)
		F._add(r,_bend([Vector3(0,.20,f*.235),Vector3(.20,.52,f*.235)],[.045,.012]),_dark())
		F._add(r,_bend([Vector3(f*-.05,.20,f*.27),Vector3(f*-.40,.66,f*.27),Vector3(f*-.52,.84,f*.27)],[.045,.04,.045]),h)
		F._add(r,_bend([Vector3(f*-.50,.80,f*.27),Vector3(f*-.60,.96,f*.27),Vector3(f*-.66,1.05,f*.27)],[.07,.085,.05]),F._wood())

static func _periscope(r: Node3D) -> void:
	var c=F._finish(Color("#566a68"),Color("#8a5334"),.65,.5,.3); var b=F._brass(); var h=_bright()
	F._add(r,F._drum(.17,.17,1.15),c,Vector3(0,.15,0)); F._add(r,F._drum(.24,.24,.34),c,Vector3(0,.82,0)); F._add(r,F._lathe([Vector2(.24,0),Vector2(.20,.12),Vector2(.10,.19),Vector2(0,.20)],24),b,Vector3(0,.98,0))
	F._add(r,F._drum(.19,.17,.16),h,Vector3(0,.82,.24),Vector3(PI*.5,0,0)); F._add(r,F._drum(.14,.14,.03),F._finish(Color("#3f8f96"),Color("#9fe0da"),.5,.08),Vector3(0,.82,.325),Vector3(PI*.5,0,0)); F._add(r,F._ball(.04),F._finish(Color("#f2fff8"),Color("#f2fff8"),0,.2),Vector3(-.05,.87,.34),Vector3.ZERO,Vector3(1.3,.7,.3))
	for y: float in [.60,.30,-.05,-.36]: F._add(r,F._ring(.18,.04),b,Vector3(0,y,0))
	F._add(r,F._box(.46,.44,.44),c,Vector3(0,-.62,0)); F._add(r,F._box(.50,.06,.48),b,Vector3(0,-.38,0)); F._add(r,F._box(.50,.06,.48),b,Vector3(0,-.86,0))
	for s: float in [-1.0,1.0]:
		F._add(r,F._drum(.085,.10,.18),h,Vector3(s*.115,-.54,.29),Vector3(PI*.5,0,0)); F._add(r,F._drum(.07,.07,.03),_dark(),Vector3(s*.115,-.54,.385),Vector3(PI*.5,0,0))
		F._add(r,_bend([Vector3(s*.22,-.66,0),Vector3(s*.42,-.66,0),Vector3(s*.56,-.74,0)],[.045,.045,.045]),b); F._add(r,_bend([Vector3(s*.52,-.70,0),Vector3(s*.66,-.82,0),Vector3(s*.76,-.94,0)],[.075,.085,.07]),F._finish(Color("#2a2322"),Color("#5b4a3c"),.4,.8))
	F._add(r,F._drum(.12,.12,.05),_ivory(),Vector3(0,-.76,.23),Vector3(PI*.5,0,0)); F._add(r,F._ring(.12,.025),h,Vector3(0,-.76,.25),Vector3(PI*.5,0,0))

static func _gauge(r: Node3D) -> void:
	var c=_copper(); var h=_bright(); var flat:=Vector3(PI*.5,0,0)
	F._add(r,F._drum(.72,.66,.34),c,Vector3(0,.16,0),flat)
	F._add(r,F._drum(.60,.60,.02),_ivory(),Vector3(0,.16,.18),flat); F._add(r,F._ring(.66,.075),h,Vector3(0,.16,.18),flat)
	for i in range(11):
		var a:=lerpf(-2.3,2.3,i/10.0); var d:=Vector3(sin(a),cos(a),0); var long:=.15 if i%5==0 else .09
		F._add(r,_bend([d*.52+Vector3(0,.16,.20),d*(.52-long)+Vector3(0,.16,.20)],[.022,.022],6),F._finish(Color("#a8402f"),Color("#a8402f"),0,.5) if i>7 else _dark())
	F._add(r,_bend([Vector3(-.10,.05,.225),Vector3(0,.16,.225),Vector3(.34,.44,.225)],[.02,.035,.008]),F._finish(Color("#8e2f22"),Color("#8e2f22"),0,.4)); F._add(r,F._ball(.07),h,Vector3(0,.16,.225))
	for i in range(8):
		var a:=TAU*(i+.5)/8.0; F._add(r,F._ball(.045),c,Vector3(cos(a)*.66,.16+sin(a)*.66,.255))
	F._add(r,_bend([Vector3(0,-.50,0),Vector3(0,-.72,0),Vector3(.10,-.90,0),Vector3(.42,-.94,0),Vector3(.62,-.94,0)],[.12,.11,.11,.11,.11]),c)
	F._add(r,F._drum(.17,.17,.14),h,Vector3(0,-.60,0)); F._add(r,F._drum(.17,.17,.14),h,Vector3(.60,-.94,0),Vector3(0,0,PI*.5))
	F._add(r,_bend([Vector3(.05,-.84,0),Vector3(-.28,-.84,0)],[.06,.06]),h); F._add(r,F._ring(.17,.035),F._finish(Color("#a8402f"),Color("#6f3a2c"),.5,.5),Vector3(-.30,-.84,0),Vector3(0,0,PI*.5)); F._add(r,F._box(.03,.32,.04),h,Vector3(-.30,-.84,0))

static func _gramophone(r: Node3D) -> void:
	var c=_copper(); var h=_bright(); var w=F._wood()
	F._add(r,F._ball(.11),_dark(),Vector3(-.36,.20,-.24))
	F._add(r,F._box(1.02,.34,.82),w,Vector3(0,-.74,0)); F._add(r,F._box(1.14,.07,.94),F._finish(Color("#5f3c25"),Color("#4e5a43"),.5,.8,0,F.Pattern.WOOD),Vector3(0,-.94,0)); F._add(r,F._box(1.10,.06,.90),h,Vector3(0,-.55,0))
	F._add(r,F._drum(.36,.36,.05),_dark(),Vector3(.06,-.49,.04)); for q in [.12,.22,.30]: F._add(r,F._ring(q,.008),F._finish(Color("#3f5a5c"),Color("#3f5a5c"),0,.3),Vector3(.06,-.465,.04))
	F._add(r,F._drum(.10,.10,.06),F._finish(Color("#a8402f"),Color("#6f3a2c"),.3,.5),Vector3(.06,-.47,.04))
	F._add(r,_bend([Vector3(.20,-.44,.16),Vector3(.06,-.30,-.10),Vector3(-.20,-.20,-.36),Vector3(-.40,.02,-.38),Vector3(-.36,.22,-.24)],[.03,.045,.06,.075,.10]),h)
	var horn:=Node3D.new(); r.add_child(horn); horn.position=Vector3(-.36,.20,-.24); horn.basis=Basis(Quaternion(Vector3.UP,Vector3(.50,.55,.62).normalized()))
	var rows:=[]; var prof=[[.09,0],[.10,.10],[.12,.20],[.14,.31],[.17,.42],[.21,.52],[.27,.62],[.34,.71],[.43,.78],[.52,.84],[.62,.88],[.69,.905],[.74,.90],[.745,.88]]
	for side in [0]:
		for q in (prof if side==0 else [[.72,.90],[.60,.86],[.41,.76],[.25,.60],[.14,.40],[.02,.2]]):
			var row:=[]
			for s in range(48):
				var a:=TAU*s/48.0; var petal:float=1.0+.13*absf(sin(a*4.0))*smoothstep(.2,.9,q[1]); row.append(Vector3(cos(a)*q[0]*petal,q[1],sin(a)*q[0]*petal))
			rows.append(row)
	F._add(horn,F._skin(rows,48),c)
	F._add(r,_bend([Vector3(.52,-.72,.10),Vector3(.70,-.72,.10),Vector3(.72,-.56,.10),Vector3(.84,-.54,.10)],[.03,.03,.03,.05]),h)
	for x: float in [-.28,0,.28]: F._add(r,F._ball(.035),h,Vector3(x,-.74,.42))

static func _crab(r: Node3D) -> void:
	var c=_copper(); var h=_bright(); var b=F._brass(); var eye=F._finish(Color("#46c7ba"),Color("#2b8f8a"),.3,.1,0,F.Pattern.GLOW)
	F._add(r,F._ball(1.0),c,Vector3(0,.02,0),Vector3.ZERO,Vector3(.64,.32,.48)); F._add(r,F._ring(.60,.045),h,Vector3(0,-.02,0),Vector3.ZERO,Vector3(1.02,1,.78))
	for i in range(10): var a:=TAU*i/10.0; F._add(r,F._ball(.035),h,Vector3(cos(a)*.52,.17,sin(a)*.38))
	# A window over the clockwork and the key that winds it.
	F._add(r,F._drum(.24,.24,.06),_dark(),Vector3(0,.335,.06),Vector3(.25,0,0)); F._add(r,F._ring(.24,.04),h,Vector3(0,.33,.06),Vector3(.25,0,0))
	for g in [[-.07,.0,.11],[.10,.05,.08]]:
		F._add(r,F._drum(g[2],g[2],.04),b,Vector3(g[0],.375-g[1]*.25,.06+g[1]),Vector3(.25,0,0))
		for i in range(8): var a:=TAU*i/8.0; F._add(r,F._box(.035,.04,.035),b,Vector3(g[0]+cos(a)*g[2],.375-g[1]*.25-sin(a)*g[2]*.25,.06+g[1]+sin(a)*g[2]))
	F._add(r,F._drum(.03,.03,.24),h,Vector3(0,.40,-.26)); for s: float in [-1.0,1.0]: F._add(r,F._ring(.09,.03),h,Vector3(s*.09,.56,-.26),Vector3(PI*.5,0,0))
	for s: float in [-1.0,1.0]:
		F._add(r,_bend([Vector3(s*.17,.16,.40),Vector3(s*.19,.34,.50)],[.035,.03]),b); F._add(r,F._ball(.085),h,Vector3(s*.19,.38,.51)); F._add(r,F._ball(.06),eye,Vector3(s*.19,.39,.56))
		for k in range(3):
			var z:=.20-k*.22; F._add(r,_bend([Vector3(s*.52,-.04,z*.8),Vector3(s*.80,.16-k*.02,z*1.2),Vector3(s*.96,-.12,z*1.6),Vector3(s*1.02,-.46,z*1.8)],[.05,.055,.04,.012]),c); F._add(r,F._ball(.06),h,Vector3(s*.80,.16-k*.02,z*1.2))
		F._add(r,_bend([Vector3(s*.44,0,.36),Vector3(s*.72,.02,.58),Vector3(s*.66,.10,.82)],[.065,.07,.08]),c); F._add(r,F._ball(.085),h,Vector3(s*.72,.02,.58))
		F._add(r,F._ball(.17),c,Vector3(s*.60,.14,.92),Vector3.ZERO,Vector3(1,.75,1.1))
		F._add(r,_bend([Vector3(s*.70,.15,.98),Vector3(s*.72,.20,1.14),Vector3(s*.56,.22,1.28)],[.09,.075,.012]),h); F._add(r,_bend([Vector3(s*.50,.13,.98),Vector3(s*.44,.15,1.12),Vector3(s*.50,.18,1.24)],[.065,.05,.012]),h)

static func _shell(r: Node3D) -> void:
	var out=F._finish(Color("#8b7f8f"),Color("#5f7468"),.6,.75); var inn=F._finish(Color("#ead2cc"),Color("#b9c9d6"),.6,.16); var flesh=F._finish(Color("#6c4f7c"),Color("#3d6f80"),.6,.35); var pearl=F._finish(Color("#f6efe6"),Color("#d9c8dc"),.45,.07)
	# Two fluted halves that share one hinge at the back.
	for top in [false,true]:
		var half:=Node3D.new(); r.add_child(half); half.position=Vector3(0,-.30,-.55); half.rotation=Vector3(-.95 if top else .10,0,0)
		for face in [0,1]:
			var rows:=[]
			for q in range(11):
				var t:=q/10.0; var row:=[]
				for s in range(50):
					var a:=PI*(s/49.0)
					var ridge:=1.0+.07*absf(sin(a*6.0))*t; var bow:=sin(PI*minf(1.0,t*.5+.5))*.0+(.34*sin(PI*pow(t,.75)))*(.55+.45*sin(a)); var lift:=.07*cos(a*12.0)*t
					row.append(Vector3(-cos(a)*.95*t*ridge,(bow+lift-face*.05)*(1 if top else -1),sin(a)*1.18*t*ridge))
				rows.append(row)
			F._add(half,F._skin(rows,50),out if face==0 else inn)
	F._add(r,_bend([Vector3(-.60,-.36,.10),Vector3(-.34,-.34,.36),Vector3(0,-.38,.44),Vector3(.34,-.34,.36),Vector3(.60,-.36,.10)],[.05,.10,.09,.10,.05]),flesh); F._add(r,_bend([Vector3(-.5,-.38,-.10),Vector3(0,-.40,-.22),Vector3(.5,-.38,-.10)],[.08,.13,.08]),flesh)
	F._add(r,F._ball(.25),pearl,Vector3(0,-.20,.08)); F._add(r,F._ball(.07),F._finish(Color("#ffffff"),Color("#ffffff"),0,.1),Vector3(-.09,-.06,.24),Vector3.ZERO,Vector3(1,.8,.5))
