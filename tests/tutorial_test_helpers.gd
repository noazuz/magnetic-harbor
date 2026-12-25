extends RefCounted
## Existing gameplay/UI fixtures can finish the mandatory typing normally
## while using the muted dialogue preference and deterministic time.
static func complete(dialogue, tree: SceneTree) -> bool:
	dialogue._voice_muted=true
	for page in range(50):
		if not dialogue.visible:return true
		dialogue.set_process(false)
		for i in range(800):
			if dialogue.can_advance():break
			dialogue._process(.05)
			if i%50==0:await tree.process_frame
		if not dialogue.can_advance():
			await tree.create_timer(.35).timeout
			for i in range(40):
				if dialogue.can_advance():break
				dialogue._process(.05)
		if not dialogue.can_advance():return false
		dialogue.set_process(true)
		dialogue.advance()
		await tree.process_frame
	return not dialogue.visible
