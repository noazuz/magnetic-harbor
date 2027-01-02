extends Control
## The end of part one. Behind the sunken lighthouse there is another world: the
## player's magnet comes down out of the sea that hangs there for a sky, the
## father takes hold of it and is drawn up, the light dims, something stirs
## below, and he lets go. Only a silhouette is ever shown of him.
signal finished
const FATHER := preload("res://art/scene/abyss-father.png")
const ARM := preload("res://art/scene/abyss-arm.png")
const MAGNET := preload("res://art/wreckwater-magnet-rig-smooth-r41.png")
const PAINT := preload("res://scripts/abyss_finale.gdshader")
const FACE := preload("res://assets/ui/fonts/source_serif4/SourceSerif4-Variable.ttf")
## Poses in the sheet of the father.
const HANG := Rect2(0,0,420,760)
const FALL := Rect2(420,0,620,620)
const STAND := Rect2(1040,0,360,760)
const HAND := Vector2(262,78)
# The beats in seconds; abyss_finale.wav is written to them (tools/abyss_sound.mjs).
const SPEAK := [3.2,9.0,20.5,28.0,35.0]
const SPAN := [4.8,5.6,5.8,5.2,4.4]
const REACH := 15.5
const PULL := 17.0
const STIR := 24.0
const LET_GO := 40.0
const DARK := 46.0
const RELIT := 48.5
const TITLE := 51.5
const END := 58.0
var texts
var age := 0.0
var _sky: ColorRect
var _soft: GradientTexture2D
var _ended := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	process_mode=PROCESS_MODE_ALWAYS
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sky=ColorRect.new()
	_sky.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_sky.mouse_filter=MOUSE_FILTER_IGNORE
	_sky.show_behind_parent=true
	var paint:=ShaderMaterial.new()
	paint.shader=PAINT
	paint.set_shader_parameter("noise",_cloud(5,.012,false))
	paint.set_shader_parameter("ripples",_cloud(9,.018,true))
	_sky.material=paint
	add_child(_sky)
	var ramp:=Gradient.new()
	ramp.set_color(0,Color.WHITE)
	ramp.set_color(1,Color(1,1,1,0))
	ramp.add_point(.35,Color(1,1,1,.42))
	_soft=GradientTexture2D.new()
	_soft.gradient=ramp
	_soft.fill=GradientTexture2D.FILL_RADIAL
	_soft.fill_from=Vector2(.5,.5)
	_soft.fill_to=Vector2(1,.5)
	_soft.width=128
	_soft.height=128

static func _cloud(seed_of: int, pace: float, slopes: bool) -> Texture2D:
	var noise:=FastNoiseLite.new()
	noise.seed=seed_of
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency=pace
	noise.fractal_octaves=4
	var picture:=noise.get_seamless_image(256,256)
	if slopes:
		picture.convert(Image.FORMAT_RGBA8)
		picture.bump_map_to_normal_map(6.0)
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)

func _process(dt: float) -> void:
	age+=minf(dt,.1)
	var paint:=_sky.material as ShaderMaterial
	var frame:=size
	paint.set_shader_parameter("time",age)
	paint.set_shader_parameter("rise",_rise())
	paint.set_shader_parameter("aspect",frame.x/maxf(1.0,frame.y))
	var lamp:=_lamp()/frame
	paint.set_shader_parameter("lamp",Vector2((lamp.x-.5)*frame.x/maxf(1.0,frame.y),lamp.y))
	paint.set_shader_parameter("power",_power())
	queue_redraw()
	if age>=END and not _ended:
		_ended=true
		finished.emit()

func _unit() -> float:
	return size.y/720.0

## How far up he has been drawn, in heights of the frame.
func _rise() -> float:
	return 1.15*smoothstep(PULL,LET_GO,age)+.05*smoothstep(REACH,PULL,age)-.35*smoothstep(LET_GO+.3,DARK,age)

func _power() -> float:
	var fading:=1.0-.90*smoothstep(PULL+1.0,LET_GO-1.0,age)
	fading*=1.0-smoothstep(LET_GO+2.0,DARK,age)
	var again:=1.35*smoothstep(RELIT,RELIT+1.6,age)+.5*exp(-pow((age-RELIT-.5)*3.0,2.0))
	return maxf(0.0,fading*(1.0+.04*sin(age*9.0)*float(age>PULL))+again)

func _tower() -> Vector2:
	return Vector2(size.x*.5+215.0*_unit(),size.y*(.66+_rise()))

func _lamp() -> Vector2:
	# After the fall one sees it from high above, small and far.
	var far:=smoothstep(DARK-.5,RELIT-.3,age)
	return (_tower()+Vector2(0,-112.0*_unit())).lerp(Vector2(size.x*.5,size.y*.76),far)

func _shake() -> Vector2:
	var hard:=.8*smoothstep(PULL,PULL+1.0,age)+3.2*smoothstep(STIR+6.0,LET_GO,age)
	hard*=1.0-smoothstep(LET_GO,LET_GO+.5,age)
	hard+=7.0*exp(-pow((age-PULL)*5.0,2.0))
	return Vector2(sin(age*47.0)+.6*sin(age*83.0),sin(age*53.0)+.6*sin(age*71.0))*hard*_unit()

func _draw() -> void:
	var u:=_unit()
	var jolt:=_shake()
	draw_set_transform(jolt)
	_draw_arms(u)
	if age<DARK+1.0: _draw_tower(u)
	elif age>RELIT: _draw_far_tower(u)
	_draw_people(u)
	draw_set_transform(Vector2.ZERO)
	# The lens of the lamp over everything.
	var lamp:=_lamp()+jolt
	var wide:=(150.0 if age<DARK else 74.0)*u
	_glow(lamp,wide*(.7+.5*_power()),Color(1.0,.72,.36,minf(.9,.5*_power())))
	_glow(lamp,wide*.32,Color(1.0,.95,.80,minf(1.0,_power())))
	# The light of the crossing dies away; the last fall ends in the dark.
	var white:=1.0-smoothstep(0.0,2.6,age)
	if white>0.0: draw_rect(Rect2(Vector2.ZERO,size),Color(1,1,1,white))
	var black:=.94*smoothstep(LET_GO+2.6,DARK,age)*(1.0-.55*smoothstep(RELIT,RELIT+2.0,age))
	black=maxf(black,smoothstep(END-1.8,END-.2,age))
	if black>0.0: draw_rect(Rect2(Vector2.ZERO,size),Color(0,.004,.01,black))
	if age>RELIT and age<END-.2:
		var calm:=1.0-smoothstep(END-1.8,END-.3,age)
		_glow(lamp,wide*(.9+.1*sin(age*2.0)),Color(1.0,.74,.38,.75*smoothstep(RELIT,RELIT+1.4,age)*calm))
		_glow(lamp,wide*.28,Color(1.0,.96,.84,smoothstep(RELIT,RELIT+.8,age)*calm))
	_draw_words(u)

func _glow(at: Vector2, radius: float, ink: Color) -> void:
	draw_texture_rect(_soft,Rect2(at-Vector2.ONE*radius,Vector2.ONE*radius*2.0),false,ink)

# --- The gallery ------------------------------------------------------------
func _draw_tower(u: float) -> void:
	var at:=_tower()
	var dark:=Color(.020,.026,.034)
	var lit:=Color(.30,.19,.10)*(.25+.75*_power())
	lit.a=1.0
	var p:=func(x: float, y: float) -> Vector2: return at+Vector2(x,y)*u
	# The wall goes down into the murk.
	for i in range(14):
		var a:=i/14.0
		var b:=(i+1)/14.0
		var tone:=dark.lerp(Color(.035,.055,.062),b*.8)
		tone.a=1.0-smoothstep(.45,1.0,b)*.9
		draw_colored_polygon(PackedVector2Array([p.call(-88-26*a,20+620*a),p.call(88+26*a,20+620*a),p.call(88+26*b,20.5+620*b),p.call(-88-26*b,20.5+620*b)]),tone)
	# The floor of the gallery runs out to the left, where he stands.
	draw_colored_polygon(PackedVector2Array([p.call(-330,0),p.call(140,0),p.call(112,30),p.call(-300,26)]),dark)
	draw_line(p.call(-330,0),p.call(140,0),lit,2.4*u,true)
	for i in range(5): draw_line(p.call(-280+i*44,26),p.call(-92,110),dark,6.0*u,true)
	# His shadow falls towards the light, not away from it.
	if age<PULL+.6: draw_colored_polygon(PackedVector2Array([p.call(-214,-1),p.call(-196,-1),p.call(-58,3),p.call(-66,8),p.call(-212,4)]),Color(0,0,0,.85*(1.0-smoothstep(PULL,PULL+.6,age))))
	for i in range(11):
		var x:=-322.0+i*26.0
		draw_line(p.call(x,0),p.call(x,-62),dark,3.0*u,true)
	draw_line(p.call(-326,-62),p.call(-60,-62),dark,4.5*u,true)
	draw_line(p.call(-326,-34),p.call(-60,-34),dark,2.2*u,true)
	draw_line(p.call(-326,-63.5),p.call(-60,-63.5),lit*Color(1,1,1,.7),1.2*u,true)
	# The lamp room: posts, the lens, the cap.
	draw_colored_polygon(PackedVector2Array([p.call(-62,0),p.call(62,0),p.call(58,-52),p.call(-58,-52)]),dark)
	var burn:=_power()
	for i in range(7):
		var w:=[20,31,37,39,37,31,20][i] as float
		var y:=-66.0-i*15.0
		draw_rect(Rect2(p.call(-w,y-12),Vector2(w*2.0,12.5)*u),Color(.16,.10,.06).lerp(Color(1.0,.86,.55),clampf(burn,0.0,1.0)*(.75+.25*(i%2))))
	for x in [-55,-28,0,28,55]: draw_line(p.call(x,-52),p.call(x*.94,-176),dark,(4.5 if absf(x)>40 else 2.4)*u,true)
	draw_colored_polygon(PackedVector2Array([p.call(-68,-174),p.call(68,-174),p.call(46,-206),p.call(16,-226),p.call(-16,-226),p.call(-46,-206)]),dark)
	draw_line(p.call(0,-226),p.call(0,-262),dark,3.0*u,true)
	draw_circle(p.call(0,-232),8.0*u,dark)

func _draw_far_tower(u: float) -> void:
	var at:=_lamp()
	draw_colored_polygon(PackedVector2Array([at+Vector2(-4,5)*u,at+Vector2(4,5)*u,at+Vector2(9,150)*u,at+Vector2(-9,150)*u]),Color(.02,.03,.04,.9))

# --- What is below -----------------------------------------------------------
func _draw_arms(u: float) -> void:
	var woken:=smoothstep(STIR,LET_GO-3.0,age)*(1.0-smoothstep(DARK-1.5,DARK,age))
	if woken<=0.0: return
	for k in range(6):
		var side:=-1.0 if k%2 else 1.0
		var root:=Vector2(size.x*.5+side*(190.0+150.0*k)*u,size.y+160.0*u)
		var tall:=(260.0+430.0*woken+46.0*k)*u
		var tip:=root+Vector2(-side*(90.0+50.0*sin(age*.5+k*1.7))*u,-tall)
		var a:=root+Vector2(side*120.0*u*sin(age*.37+k),-tall*.45)
		var b:=tip+Vector2(side*170.0*u*cos(age*.43+k*2.0),tall*.18)
		var points:=PackedVector2Array()
		var inks:=PackedColorArray()
		var uvs:=PackedVector2Array()
		var order:=PackedInt32Array()
		for i in range(31):
			var t:=i/30.0
			var at:=root.bezier_interpolate(a,b,tip,t)
			var out:=root.bezier_derivative(a,b,tip,t).normalized().orthogonal()*side*(74.0-4.0*k)*u
			points.append(at+out)
			points.append(at-out)
			uvs.append(Vector2(t,0))
			uvs.append(Vector2(t,1))
			# Almost black: one is to guess at it, not to see it.
			var ink:=Color(.11,.22,.26,(.30+.34*woken)*smoothstep(0.0,.4,woken)*(1.0-.75*t))
			inks.append(ink)
			inks.append(ink)
			if i>0: order.append_array(PackedInt32Array([i*2-2,i*2,i*2+1,i*2-2,i*2+1,i*2-1]))
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),order,points,inks,uvs,PackedInt32Array(),PackedFloat32Array(),ARM.get_rid())

# --- The two magnets and the man ----------------------------------------------
func _draw_people(u: float) -> void:
	var scale:=.30*u
	var tower:=_tower()
	var hold:=Vector2(size.x*.5+5.0*u,size.y*.44)
	var place:=tower+Vector2(-205,0)*u
	# Down from the hanging sea, to his hand.
	var hand:=Vector2(place.x+(HAND.x-210.0)*scale,tower.y-(748.0-HAND.y)*scale)
	var down:=smoothstep(7.5,REACH,age)
	var magnet:=hand.lerp(Vector2(hand.x,-80.0*u),1.0-down)+Vector2(sin(age*1.3)*16.0*(1.0-down)*u,0)
	if age>=REACH:
		var lift:=smoothstep(PULL,PULL+3.0,age)
		magnet=hand.lerp(hold,lift)+Vector2(sin(age*1.1)*9.0,sin(age*.8)*5.0)*u*lift
	var loose:=maxf(0.0,age-LET_GO)
	if loose>0.0: magnet.y-=(60.0*loose+260.0*loose*loose)*u
	if age<REACH:
		_figure(STAND,place,Vector2(190,728),scale,0.0,1.0)
	elif age<LET_GO:
		var swing:=.10*sin(age*1.1+.5)*smoothstep(PULL,PULL+2.0,age)
		_figure(HANG,magnet+Vector2(0,34.0*u),HAND,scale,swing,1.0)
	elif age<DARK:
		var drop:=Vector2(-14.0*loose,40.0*loose+92.0*loose*loose)*u
		var small:=1.0/(1.0+.34*loose*loose)
		_figure(FALL,hold+Vector2(-10.0,120.0)*u+drop,Vector2(310,330),scale*small,.28*loose,1.0-smoothstep(3.2,5.2,loose))
	if magnet.y>-90.0*u and age>7.0:
		draw_line(Vector2(magnet.x+10.0*u*sin(age*.6),-10),magnet+Vector2(0,-20)*u,Color(.66,.76,.76,.75),1.8*u,true)
		var tall:=Vector2(24,26)*1.9*u
		if age>=REACH:
			# His old magnet: it clings to ours to the very end.
			var at:=magnet+Vector2(0,15.0*u)
			for ink: Array in [[Color(.03,.035,.045),9.0],[Color(.42,.20,.13),5.5]]: draw_arc(at+Vector2(0,10.0*u),12.0*u,0.0,PI,20,ink[0],float(ink[1])*u,true)
			for x in [-12.0,12.0]: draw_line(at+Vector2(x*u,10.0*u),at+Vector2(x*u,-1.0*u),Color(.70,.72,.68),5.5*u)
		draw_texture_rect_region(MAGNET,Rect2(magnet-tall*.5-Vector2(0,6.0*u),tall),Rect2(216,0,24,26),Color(.66,.74,.80))
		# The pearl holds on to it, and goes out.
		var spark:=1.0-smoothstep(LET_GO-5.0,LET_GO+.6,age)
		_glow(magnet+Vector2(15,2)*u,44.0*u,Color(.72,.93,1.0,.55*spark))
		_glow(magnet+Vector2(15,2)*u,13.0*u,Color(.96,1.0,1.0,.95*spark))

func _figure(pose: Rect2, at: Vector2, pivot: Vector2, scale: float, turn: float, seen: float) -> void:
	var jolt:=_shake()
	draw_set_transform(at+jolt,turn,Vector2.ONE*scale)
	var warm:=.35+.65*clampf(_power(),0.0,1.0)
	draw_texture_rect_region(FATHER,Rect2(-pivot,pose.size),pose,Color(1.25*warm,1.25*warm,1.35,seen))
	draw_set_transform(jolt)

# --- His words ---------------------------------------------------------------
func _draw_words(u: float) -> void:
	for i in range(mini(SPEAK.size(),texts.батько.size())):
		var t: float=age-SPEAK[i]
		if t<0.0 or t>SPAN[i]: continue
		_line(texts.батько[i],size.y*.885,roundi(34.0*u),Color(.95,.90,.77,smoothstep(0.0,.5,t)*(1.0-smoothstep(SPAN[i]-.6,SPAN[i],t))))
	if age>TITLE: _line(texts.кінець,size.y*.40,roundi(64.0*u),Color(.95,.90,.77,smoothstep(TITLE,TITLE+1.6,age)*(1.0-smoothstep(END-1.8,END-.4,age))))

func _line(text: String, y: float, tall: int, ink: Color) -> void:
	var wide:=FACE.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,tall).x
	var at:=Vector2((size.x-wide)*.5,y)
	draw_string_outline(FACE,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,tall,maxi(4,tall/5),Color(0,.02,.03,ink.a*.85))
	draw_string(FACE,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,tall,ink)
