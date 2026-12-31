extends RefCounted
## Stable, independently seeded water pockets. Shared simulation and artwork.
const COUNT := 5
## A sea many screens wide has more of them.
const WIDE_COUNT := 12
var zones: Array[Vector4] = [] # center xy, ellipse radii zw
var speeds: PackedFloat32Array = PackedFloat32Array()
var seed_value := 0

func configure(profile, seed: int, extent: Vector2i) -> void:
	zones.clear()
	speeds.clear()
	seed_value=seed
	if profile==null: return
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([seed,"wreckwater_currents_r87"])
	# First pocket begins well below the starter pool. One per broad depth band.
	var low:=260.0
	var high:=float(extent.y)-390.0
	var count := WIDE_COUNT if extent.x>4000 else COUNT
	for band in range(count):
		for attempt in range(110):
			var radius:=Vector2(rng.randf_range(145.0,235.0),rng.randf_range(37.0,58.0))
			var y:=lerpf(low,high,(float(band)+rng.randf_range(.15,.85))/count)
			var left:=0.0
			var right:=float(extent.x)
			# Entire rectangle lies inside the actual navigable contour,
			# including sharp shelf corners. Edges are further faded.
			for yy in range(floori(y-radius.y-8.0),ceili(y+radius.y+8.0)+1):
				var span:Vector2=profile.water_span(float(yy),0.0)
				left=maxf(left,span.x)
				right=minf(right,span.y)
			left+=radius.x+18.0
			right-=radius.x+18.0
			if right-left<10.0: continue
			var center:=Vector2(rng.randf_range(left,right),y)
			if not profile.contains_water(center+Vector2(-radius.x,radius.y),8.0) or not profile.contains_water(center+radius,8.0):continue
			var clear:=true
			for z in zones:
				if Rect2(Vector2(z.x-z.z,z.y-z.w),Vector2(z.z,z.w)*2.0).grow(34.0).intersects(Rect2(center-radius,radius*2.0)):
					clear=false
					break
			if not clear:continue
			zones.append(Vector4(center.x,center.y,radius.x,radius.y))
			var direction:=1.0 if (band+seed)%2==0 else -1.0
			speeds.append(direction*rng.randf_range(85.0,115.0))
			break

func flow_at(point: Vector2) -> float:
	for i in range(zones.size()):
		var z:=zones[i]
		var dx:float=(point.x-z.x)/z.z
		var dy:float=(point.y-z.y)/z.w
		if absf(dx)>=1.0 or absf(dy)>=1.0:continue
		var distance:=dx*dx+dy*dy
		if distance>=1.0:continue
		return speeds[i]*(1.0-smoothstep(.18,1.0,distance))
	return 0.0
