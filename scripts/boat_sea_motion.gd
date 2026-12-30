extends RefCounted
## Time-correlated wind/swell sampled continuously. No per-frame RNG and no
## looped key sequence. Quintic interpolation is C2 continuous across knots.
## The GPU receives the same four numbers as the CPU to prevent wave drift.
static func _knot(index: int, salt: int) -> float:
	var n := (index * 1103515245 + salt * 123456789 + 1664525) & 0x7fffffff
	n = ((n ^ (n >> 16))*73244475) & 0x7fffffff
	n = ((n ^ (n >> 15))*73244475) & 0x7fffffff
	n = n ^ (n >> 16)
	return float(n)/1073741823.5 - 1.0

static func correlated(time: float, spacing: float, salt: int) -> float:
	var t := time / maxf(.01,spacing)
	var i := floori(t)
	var f := t-float(i)
	var curve := f*f*f*(f*(f*6.0-15.0)+10.0)
	return lerpf(_knot(i,salt),_knot(i+1,salt),curve)

## (advective drift, crest strength, crossing swell phase, long-swell phase)
static func field(time: float) -> Vector4:
	return Vector4(
		10.0*correlated(time,7.3,13)+4.4*correlated(time,2.9,29),
		1.38+.45*correlated(time,9.7,71)+.22*correlated(time,3.4,47),
		1.2*correlated(time,6.3,53)+.38*correlated(time,2.3,11),
		1.9*correlated(time,12.2,83)+.62*correlated(time,4.9,31)
	)

## Exact CPU twin of ocean_tidal_edge in tidal_surface.gdshaderinc.
static func height(x:float,time:float,speed:float,amplitude:float,wave:Vector4) -> float:
	var heavy:=maxf(0.0,amplitude-3.4)
	var chop:=amplitude-heavy
	return chop*(
		.80*wave.y*sin((x-time*speed*1.95-wave.x)*.057)
		+ .43*sin((x+time*speed*.88)*.131+1.6+wave.z))\
		+ (amplitude+heavy*.45)*(
		1.45*sin((x-time*speed*1.45)*.013+wave.w)
		+ .48*sin((x-time*speed*1.7)*.031+3.1+wave.z*.4)
		+ 1.55*sin(x*.034-time*1.25)*wave.y*.72)\
		+ chop*(.72*sin(x*.058-time*1.9+.8)+.24*sin(x*.115+time*2.3))*wave.y*.72

## Rolling swell with a 3-5 second beat: what a small boat visibly rides.
static func swell(x:float,time:float) -> float:
	return 1.55*sin(x*.034-time*1.25)+.72*sin(x*.058-time*1.9+.8)+.24*sin(x*.115+time*2.3)

## Mean sea level is raised so crests stand above the horizon; the smooth
## limit keeps the deepest troughs from uncovering the painted water edge.
static func sea_line(height_px:float,lift:float) -> float:
	return -log(1.0+exp((lift-height_px)*1.4))/1.4

static func surge(time:float,frequency:float) -> float:
	return .69*correlated(time*frequency,4.9,19)+.31*correlated(time*frequency,2.35,37)

## Tiny continuous variability in the reflected lantern, not a blink cycle.
static func lamp(time:float) -> float:
	return .95+.032*correlated(time,.84,101)+.018*correlated(time,2.7,7)
