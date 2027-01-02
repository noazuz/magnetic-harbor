extends Resource
## The chart study and Pasha's first boat. Future boat upgrades belong here.
@export_group("Пропозиція човна")
@export_range(1,1000000,1,"suffix: монет") var ціна_човна: int = 100
@export_range(0.1,15.0,0.1,"suffix: с") var час_перегляду_мапи := 3.0
@export_multiline var перша_репліка: String = "That's no treasure map. That's your father's hand. See the cross, far out at sea? He swore there was a lighthouse there."
@export_multiline var друга_репліка: String = "You'll need a boat. I've got a small fishing boat I can spare for %d coins. You can buy it at the shop when you're ready."

func price() -> int:
	return maxi(1,ціна_човна)

func study_seconds() -> float:
	return maxf(0.1,час_перегляду_мапи)

func pages() -> Array[String]:
	var result: Array[String] = []
	if not перша_репліка.strip_edges().is_empty():
		result.append(перша_репліка)
	if not друга_репліка.strip_edges().is_empty():
		var line:=друга_репліка.replace("%d",str(price()))
		result.append(line)
	return result
