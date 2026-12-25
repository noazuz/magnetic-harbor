@tool
extends StyleBox
## High-resolution nautical enamel artwork rendered as nine independent
## logical patches. Source margins are scaled in the original 4x texture;
## border thickness stays constant on every physical display.
@export var artwork: Texture2D:
	set(value):
		artwork=value
		emit_changed()
@export_range(1.0,16.0,0.5) var slice_margin:=6.0:
	set(value):
		slice_margin=value
		emit_changed()
@export var source_scale:=4.0

func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if artwork==null or rect.size.x<=0.0 or rect.size.y<=0.0:
		return
	var pixels:=artwork.get_size()
	var source:=minf(slice_margin*source_scale,minf(pixels.x,pixels.y)*.5)
	var edge_x:=minf(slice_margin,rect.size.x*.5)
	var edge_y:=minf(slice_margin,rect.size.y*.5)
	var sx: Array[float]=[0.0,source,pixels.x-source,pixels.x]
	var sy: Array[float]=[0.0,source,pixels.y-source,pixels.y]
	var dx: Array[float]=[0.0,edge_x,rect.size.x-edge_x,rect.size.x]
	var dy: Array[float]=[0.0,edge_y,rect.size.y-edge_y,rect.size.y]
	for y in range(3):
		for x in range(3):
			var dst:=Rect2(rect.position+Vector2(dx[x],dy[y]),Vector2(dx[x+1]-dx[x],dy[y+1]-dy[y]))
			var src:=Rect2(Vector2(sx[x],sy[y]),Vector2(sx[x+1]-sx[x],sy[y+1]-sy[y]))
			if dst.size.x>0.0 and dst.size.y>0.0 and src.size.x>0.0 and src.size.y>0.0:
				RenderingServer.canvas_item_add_texture_rect_region(to_canvas_item,dst,artwork.get_rid(),src,Color.WHITE,false,true)
