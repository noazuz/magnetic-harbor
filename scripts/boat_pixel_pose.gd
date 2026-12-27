extends RefCounted
## Eleven native hull/cabin poses x five source-pixel buoy poses.
## The same integer three-shear geometry built the authored frames.
const PIVOT := Vector2(86,92)
const ROLL_DEGREES := 0.36
const ROLL_COUNT := 11
const BUOY_COUNT := 5
const NEUTRAL_ROLL := 5
const NEUTRAL_BUOY := 2
# Keep the selected original hull raster rigid during the swell. Row 4 is the
# installed boat_04_2 pose; its exact socket/winch geometry remains in use.
const DISPLAY_ROLL := 4
const FRAMES := [
	preload("res://art/scene/boat_poses_r41/boat_00_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_00_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_00_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_00_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_00_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_01_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_01_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_01_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_01_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_01_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_02_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_02_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_02_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_02_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_02_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_03_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_03_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_03_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_03_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_03_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_04_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_07_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_07_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_07_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_07_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_07_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_08_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_08_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_08_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_08_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_08_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_09_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_09_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_09_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_09_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_09_4.png"),
	preload("res://art/scene/boat_poses_r41/boat_10_0.png"),
	preload("res://art/scene/boat_poses_r41/boat_10_1.png"),
	preload("res://art/scene/boat_poses_r41/boat_10_2.png"),
	preload("res://art/scene/boat_poses_r41/boat_10_3.png"),
	preload("res://art/scene/boat_poses_r41/boat_10_4.png"),
]

static func hysteresis(value:float,prior:int,maximum:int) -> int:
	var selected:=clampi(prior,0,maximum)
	while value>float(selected)+.56 and selected<maximum:selected+=1
	while value<float(selected)-.56 and selected>0:selected-=1
	return selected

static func map_point(point:Vector2,pose:int) -> Vector2:
	var angle:=deg_to_rad(float(pose-NEUTRAL_ROLL)*ROLL_DEGREES)
	var t:=tan(angle*.5)
	var s:=sin(angle)
	var x:=point.x+floorf(-(point.y-PIVOT.y)*t+.5)
	var y:=point.y+floorf((x-PIVOT.x)*s+.5)
	x+=floorf(-(y-PIVOT.y)*t+.5)
	return Vector2(x,y)

static func origin_for_pose(smooth:Transform2D) -> Vector2:
	return (smooth*PIVOT).round()-PIVOT

static func texture_for(roll:int,buoy:int) -> Texture2D:
	return FRAMES[clampi(roll,0,ROLL_COUNT-1)*BUOY_COUNT+clampi(buoy,0,BUOY_COUNT-1)]
