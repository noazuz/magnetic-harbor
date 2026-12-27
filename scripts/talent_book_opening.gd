extends Control
## The identical journal is shown in a lightweight, reversible physical
## cover turn. Each strip projects around one fixed hinge; the paper face
## and the leather face are two sides of the same moving leaf.
@export var artwork:Texture2D
@export var closed_cover:Texture2D
const SPINE_FRACTION:=0.5794
const STRIPS:=18
var progress:float=0.0:
	set(value):
		progress=clampf(value,0.0,1.0)
		queue_redraw()

func fold_geometry()->Dictionary:
	var turn:=smoothstep(.10,.86,progress)
	var angle:=turn*PI
	var left_full:=size.x*SPINE_FRACTION
	var right_full:=size.x-left_full
	var leaf:=lerpf(right_full,left_full,smoothstep(.42,.58,turn))
	var depth:=sin(angle)
	var perspective:=1.0/(1.0-depth*.09)
	var projected:=cos(angle)*leaf*perspective
	# Perspective can otherwise extend the near-open outer corner a few
	# pixels beyond the final authored page; retain the real edge clearance.
	if projected < -left_full:
		leaf*=left_full/absf(projected)
	var outer:=cos(angle)*leaf*perspective
	# Preserve the volume's visual centre during the hinge turn. The final
	# spine lands exactly on the authored parchment dividing line.
	var left_extent:=maxf(0.0,-outer)
	var right_extent:=maxf(right_full,outer)
	var spine:=(size.x+left_extent-right_extent)*.5
	# The edge approaches the viewer, while the spine itself stays still.
	# The slight vertical compression keeps the whole leaf on screen.
	var half_height:=size.y*.5*(1.0-.09*depth)
	return {"turn":turn,"angle":angle,"leaf":leaf,"spine":spine,
		"outer":outer,"right":right_full,"depth":depth,"half_height":half_height}

func _edge(g:Dictionary,u:float,v:float)->Vector2:
	var z:=float(g.depth)*u
	var perspective:=1.0/(1.0-z*.09)
	var x:=float(g.spine)+cos(float(g.angle))*float(g.leaf)*u*perspective
	var y:=size.y*.5+(v*2.0-1.0)*float(g.half_height)*perspective
	return Vector2(x,y)

func _leaf_shade(g:Dictionary,u:float)->Color:
	# Warm, very soft directional shading; true neutral texture at rest.
	var depth:float=g.depth
	var light:=1.0-depth*(.19*(1.0-u)+.03)
	return Color(light,light,light,1.0)

func _draw()->void:
	if artwork==null or closed_cover==null or size.x<=1.0 or size.y<=1.0:return
	# Exact endpoint: no split seam or overlaid moving pixels behind the UI.
	if progress>=.86:
		draw_texture_rect(artwork,Rect2(Vector2.ZERO,size),false)
		return
	var g:=fold_geometry()
	var full:=artwork.get_size()
	var split:=full.x*SPINE_FRACTION
	var spine:float=g.spine
	var right:float=g.right
	var half:float=g.half_height
	var edge:=_edge(g,1.0,.5)
	# The stationary page block stays behind the moving front cover.
	var right_rect:=Rect2(spine,size.y*.5-half,right,half*2.0)
	draw_texture_rect_region(artwork,right_rect,Rect2(split,0.0,full.x-split,full.y))
	var cast_shadow:=float(g.depth)*.19
	var shadow_x:=clampf(edge.x,spine,spine+right)
	for i in range(6):
		var offset:=float(i)*1.75
		var width:=minf(1.8,maxf(0.0,spine+right-shadow_x-offset))
		if width>0.0:
			draw_rect(Rect2(shadow_x+offset,right_rect.position.y,width,right_rect.size.y),
				Color(.12,.07,.035,cast_shadow*(1.0-float(i)/6.0)),true)
	# Perspective-correct narrow strips avoid the affine seam of one
	# stretched rectangle: no new viewport, particles, or 3D renderer.
	var front:bool=float(g.turn)<.5
	var texture:Texture2D=closed_cover if front else artwork
	if absf(float(g.outer))<1.1:
		draw_line(_edge(g,0.0,0.0),_edge(g,1.0,1.0),Color("#856144"),1.0,true)
		return
	for i in range(STRIPS):
		var u0:=float(i)/float(STRIPS)
		var u1:=float(i+1)/float(STRIPS)
		var t0:=u0 if front else (1.0-u0)*SPINE_FRACTION
		var t1:=u1 if front else (1.0-u1)*SPINE_FRACTION
		var c0:=_leaf_shade(g,u0)
		var c1:=_leaf_shade(g,u1)
		draw_polygon(PackedVector2Array([_edge(g,u0,0.0),_edge(g,u1,0.0),
			_edge(g,u1,1.0),_edge(g,u0,1.0)]),
			PackedColorArray([c0,c1,c1,c0]),
			PackedVector2Array([Vector2(t0,0),Vector2(t1,0),Vector2(t1,1),Vector2(t0,1)]),texture)
	# Follow the real angle with a narrow, warm edge highlight, only in motion.
	var edge_alpha:=float(g.depth)*.48
	if edge_alpha>.01:
		draw_line(_edge(g,1.0,.05),_edge(g,1.0,.95),Color(.74,.52,.28,edge_alpha),1.1,true)
