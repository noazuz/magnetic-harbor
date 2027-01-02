extends Resource
## Ostap's orders: sizes, rewards and every line he says. Editable in the Inspector.
@export_group("Розмір замовлення")
@export_range(1,20,1) var брухту_від: int = 2
@export_range(1,20,1) var брухту_до: int = 3
@export_range(1,20,1) var глибоководного_від: int = 1
@export_range(1,20,1) var глибоководного_до: int = 2
## Кожні стільки виконаних замовлень додають одну річ до наступних.
@export_range(1,100,1) var замовлень_до_зростання: int = 5
@export_range(0,20,1) var найбільша_надбавка: int = 3
## Після стількох виконаних можуть траплятися замовлення на дві різні речі.
@export_range(0,100,1) var подвійні_після: int = 3
@export_range(0.0,1.0,0.05) var шанс_подвійного: float = 0.4
## Частка речей із Wreckwater після першої подорожі туди.
@export_range(0.0,1.0,0.05) var шанс_глибоководного: float = 0.6
## Частка замовлень на знахідки відкритого моря, коли туди вже відкрито шлях.
## На дошці буває лише одне таке замовлення водночас.
@export_range(0.0,1.0,0.05) var шанс_знахідки_моря: float = 0.5
@export_group("Нагорода")
## Множник до поточної ціни продажу тих самих речей.
@export_range(1.0,10.0,0.05) var множник_ціни: float = 1.6
@export_range(0,1000,1,"suffix: монет") var доплата: int = 3
@export_range(0,1000,1,"suffix: XP") var досвід_за_замовлення: int = 8
@export_range(0,1000,1,"suffix: XP") var досвід_за_річ: int = 3
@export_group("Репліки Остапа")
@export var знайомство: PackedStringArray = PackedStringArray([
	"So you're the one hauling scrap off the pier. I'm Ostap. The repair shop up the hill is mine.",
	"Folks here never throw a thing away. They bring it to me, and I'm always short of parts.",
	"I'll keep three orders pinned up for you. Fill one, and I'll pay more than the dock does.",
	"Press O or click Orders to see what I need. So don't go selling everything you find!"
])
@export var очікування: PackedStringArray = PackedStringArray([
	"Take your time. My customers are used to waiting.",
	"Keep an eye out for these, would you?",
	"Rust doesn't scare me. Bring it as you find it."
])
@export var готово: PackedStringArray = PackedStringArray([
	"Is that what I think it is? Hand it over!",
	"Now that's exactly the sort of thing I need."
])
@export var подяка: PackedStringArray = PackedStringArray([
	"Lovely. This will be good as new by supper.",
	"Ha! You've got a good eye. Here's your coin.",
	"Perfect. Somebody's going to be very happy.",
	"Much obliged. I've already pinned up another one."
])
## По одній примітці на кожен матеріал, у порядку каталогу знахідок,
## а далі на кожну знахідку відкритого моря, у порядку журналу.
@export var примітки: PackedStringArray = PackedStringArray([
	"The bell tower stairs are coming loose again.",
	"Good leather makes fine hinges for a gate.",
	"Tin patches for a leaky roof on Mill Street.",
	"Straightened out, they'll do for the tavern.",
	"The harbor radio only hums. It needs new wire.",
	"Coloured glass for the chapel window.",
	"The baker's wife wants her morning tea back.",
	"The ferry cook burned through his last one.",
	"The schoolchildren keep losing theirs.",
	"For the widow Halyna. She keeps flowers in them.",
	"Someone locked the boathouse and lost the key.",
	"The night watch wants something that won't break.",
	"The newspaper is down to one working machine.",
	"The ferry has been late for eleven years.",
	"The tailor swears by the old heavy ones.",
	"The postmistress needs somewhere dry for letters.",
	"The museum has an empty case and a big heart.",
	"The tavern keeper swears wine was better in these.",
	"The fountain statue has been empty-handed for years.",
	"A present for the schoolteacher. She loves seahorses.",
	"The ferry still steers with a broom handle.",
	"The doctor collects them. I only do the corks.",
	"The baker burns everything. This ought to help.",
	"The night watch is squinting again.",
	"For the harbor festival. Blank shots only, I promise.",
	"The well needs cleaning, and nobody will go down.",
	"The captain's widow wants to hear it ring once more.",
	"The boys on the hill want to see over the hill.",
	"My own boiler. Don't ask how I know it's broken.",
	"There hasn't been a dance here since spring.",
	"I want to see what makes it walk. Just once.",
	"A wedding gift. They asked for something from the sea."
])

func quantity(cargo: bool, completed: int) -> int:
	var low:=глибоководного_від if cargo else брухту_від
	var high:=глибоководного_до if cargo else брухту_до
	@warning_ignore("integer_division")
	var extra:=mini(найбільша_надбавка,completed/maxi(1,замовлень_до_зростання))
	# Deep cargo is slower to land, so those orders grow at half the pace.
	@warning_ignore("integer_division")
	return randi_range(low,maxi(low,high))+(extra/2 if cargo else extra)

## Quoted from today's sale prices, so an order always beats selling its items.
func coins_for(order: Array, prices: PackedInt64Array) -> int:
	var worth:=0
	for line in order: worth+=prices[line.x]*line.y
	return ceili(worth*множник_ціни)+доплата

func xp_for(order: Array) -> int:
	var total:=досвід_за_замовлення
	for line in order: total+=досвід_за_річ*line.y
	return total

func intro_pages() -> Array[String]:
	var result: Array[String]=[]
	for line in знайомство:
		if not line.strip_edges().is_empty(): result.append(line)
	return result

func note(kind: int) -> String:
	return примітки[kind] if kind<примітки.size() else ""

static func pick(lines: PackedStringArray) -> String:
	return "" if lines.is_empty() else lines[randi()%lines.size()]
