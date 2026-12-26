extends Node

const DEALER_ID: int = 99

const FIGHTERS: Array[Dictionary] = [
	{
		"id": 0,
		"glyph": "义",
		"name": "郑浩南",
		"profile": "32 岁　183 cm　澳门",
		"tagline": "他答应过，散场时要把人一个不少地带回去。",
		"story": [
			"澳门本地社团老大。早年在码头替夜班伙计看车，至今记得每个人最晚一班船的时间。如今他想把老舞厅交给山鸭看管，真正到签字时，却又把钥匙收回了口袋。",
			"他信山鸭的忠心，怕他替自己付出太多。陈瑶递来一份单独给山鸭的请帖，第一次逼他当着众人的面问一句「你自己想去吗？」",
		],
		"title": "侠肝义胆",
		"gender": "m",
		"color": Color("#ffcf3a"),
		"accent": Color("#c8102e"),
		"dark": Color("#2a0508"),
	},
	{
		"id": 1,
		"glyph": "锋",
		"name": "山鸭",
		"profile": "26 岁　175 cm　澳门",
		"tagline": "郑浩南一句「等等」，他已经替全桌拉开了椅子。",
		"story": [
			"澳门社团老大郑浩南最信任的跟班。以前在舞厅看后门，靠脚步就能分出熟客。擅长拿笑话替大哥挡尴尬，却最怕别人介绍他时只说「郑浩南身边那个」。",
			"第一次收到写着自己名字的请帖，他把信封折好塞进内袋，嘴上说没空。李国荣每次进后台都会叫他一声山鸭，他一直记着。",
		],
		"title": "义薄云天",
		"gender": "m",
		"color": Color("#2b3fa8"),
		"accent": Color("#e0162f"),
		"dark": Color("#070a1e"),
	},
	{
		"id": 2,
		"glyph": "瑶",
		"name": "陈瑶",
		"profile": "30 岁　168 cm　台日混血",
		"tagline": "她只挪了一张名牌，整桌人都得重新打招呼。",
		"story": [
			"台湾与日本混血，黑社会老大的夫人。曾在台北饭店负责宴会，习惯把每位客人的忌口写在座次表背面。丈夫缺席的今晚，她想争取由自己署名主持下一场慈善演出。",
			"她请山鸭坐上主桌，因为那晚救场的人是他。李国荣愿意登台，条件是她亲自报幕。轮到介绍自己时，她却下意识等了一秒，等别人先叫「夫人」。",
		],
		"title": "一世风华",
		"gender": "f",
		"color": Color("#d0102e"),
		"accent": Color("#ffcf3a"),
		"dark": Color("#1e0208"),
	},
	{
		"id": 3,
		"glyph": "发",
		"name": "大润发",
		"profile": "41 岁　187 cm　常年旅居海外",
		"tagline": "他能买下整晚的演出，却买不回一张用过的票。",
		"story": [
			"经营遍布全球的伪钞集团，出入各地都有人接机。年轻时和弟弟挤在舞厅最后一排听歌，如今弟弟已经不在，他的西装内袋还留着那晚的半张票根。",
			"他想把老舞厅变成只接待贵宾的私人会所，开价后郑浩南只问「那最后一排呢？」他转向李国荣点了一首旧歌，等来的却是一把空椅子。",
		],
		"title": "纵横四海",
		"gender": "m",
		"color": Color("#ff2a3c"),
		"accent": Color("#ffd34d"),
		"dark": Color("#2a0206"),
	},
	{
		"id": 4,
		"glyph": "荣",
		"name": "李国荣",
		"profile": "31 岁　175 cm　香港",
		"tagline": "掌声一停，他才听见最后一排有人在跟着唱。",
		"story": [
			"香港流行歌手，走红前在澳门的舞厅替人顶班。他每次彩排都亲自走到最后一排听音响。这次回澳门，他想在老舞厅录一首现场版，把观众的声音也留下来。",
			"他把后台通行证给了山鸭，请陈瑶用自己的名字报幕。大润发要买断整场，他把麦克风交给台下，等那位贵客自己听完第一段合唱。",
		],
		"title": "香江明月",
		"gender": "m",
		"color": Color("#e8243f"),
		"accent": Color("#ffd34d"),
		"dark": Color("#1a0208"),
	},
	{
		"id": 5,
		"glyph": "镜",
		"name": "深田很美",
		"profile": "26 岁　162 cm　日本东京",
		"tagline": "她记得每个常客坐哪一排，也记得谁在加注前会眨眼。",
		"story": ["东京地下偶像。白天在小剧场唱跳，散场后收起签名笔，换上黑针织衫去打德州。第一次有人跟她到牌桌，等了半小时，才听见她轻轻说了一声「再加」。", "陈瑶邀她来澳门暖场。彩排那晚，她发现最后一排挂着贵宾席的牌子。她把牌子翻扣在桌上，向大润发推去全部筹码。「赢了，这排留给排队买票的人。」"],
		"title": "镜里藏锋",
		"gender": "f",
		"color": Color("#ab1939"),
		"accent": Color("#ffc77b"),
		"dark": Color("#190f19"),
	},
	{
		"id": 6,
		"glyph": "芽",
		"name": "三下有芽",
		"profile": "27 岁　168 cm　日本东京",
		"tagline": "她最喜欢的表情，总在快门响过之后。",
		"story": ["三下有芽是日本时尚杂志的御用模特。拍完春季专刊，她带着一台只剩一格胶卷的相机来澳门度假。从清晨的茶楼到黄昏的海边，她一直没舍得按下快门。", "第一次坐上德州牌桌，她小声问能不能跟着学。邻座教她敲桌过牌，她却留意到，那位先生每次拿到好牌，都会先把茶杯挪远一点。散场时，她把最后一格胶卷留给了笑成一团的新朋友。"],
		"title": "镜外春风",
		"gender": "f",
		"color": Color("#984568"),
		"accent": Color("#ffdfeb"),
		"dark": Color("#251521"),
	},
]

const DEALER: Dictionary = {
	"id": 99,
	"glyph": "荷",
	"name": "莉莎",
	"title": "首席荷官",
	"gender": "f",
	"color": Color("#c8102e"),
	"accent": Color("#ffd34d"),
	"dark": Color("#160206"),
}

const BOT_LEVELS: Array[Dictionary] = [
	{"id": "easy", "label": "新手", "color": Color("#4ade80"), "desc": "看不准牌力，常犯错"},
	{"id": "normal", "label": "普通", "color": Color("#fbbf24"), "desc": "按胜率与底池赔率打"},
	{"id": "hard", "label": "高手", "color": Color("#f43f5e"), "desc": "算得准、懂位置、会诈唬"},
]

const CHARACTER_STYLE_NOTE := "每位对手按自己的性格打牌"
const BOT_STYLES: Array[Dictionary] = [
	{"id": "random", "label": "随机"},
	{"id": "solid", "label": "稳健"},
	{"id": "aggressive", "label": "激进"},
	{"id": "rock", "label": "保守"},
	{"id": "station", "label": "跟注站"},
	{"id": "maniac", "label": "疯子"},
	{"id": "character", "label": "角色牌风"},
]


const AVATARS: Array[Dictionary] = [
	{"id": 0, "glyph": "王", "from": Color("#ffe58f"), "to": Color("#b06a0c"), "accent": Color("#f6c544")},
	{"id": 1, "glyph": "龍", "from": Color("#4ff0c3"), "to": Color("#05584a"), "accent": Color("#19c39a")},
	{"id": 2, "glyph": "炎", "from": Color("#ff8a7a"), "to": Color("#8e0f22"), "accent": Color("#ff3b4e")},
	{"id": 3, "glyph": "雷", "from": Color("#7fe9ff"), "to": Color("#0a3f8c"), "accent": Color("#29e6ff")},
	{"id": 4, "glyph": "華", "from": Color("#ff9be8"), "to": Color("#8a0b6e"), "accent": Color("#ff2fd0")},
	{"id": 5, "glyph": "影", "from": Color("#c49bff"), "to": Color("#3a0f8a"), "accent": Color("#8a3cff")},
	{"id": 6, "glyph": "虎", "from": Color("#ffc36b"), "to": Color("#7a3304"), "accent": Color("#ff9d2e")},
	{"id": 7, "glyph": "月", "from": Color("#e6e9ff"), "to": Color("#3b3f6b"), "accent": Color("#c6cbff")},
	{"id": 8, "glyph": "狼", "from": Color("#c9d3df"), "to": Color("#2a3340"), "accent": Color("#a5b4c8")},
	{"id": 9, "glyph": "鳳", "from": Color("#fff08a"), "to": Color("#b3122a"), "accent": Color("#ffb02e")},
	{"id": 10, "glyph": "剣", "from": Color("#a8fff1"), "to": Color("#0b4f5c"), "accent": Color("#3df5d8")},
	{"id": 11, "glyph": "星", "from": Color("#fafafa"), "to": Color("#5a5566"), "accent": Color("#e4e4e7")},
]


func get_avatar(id: int) -> Dictionary:
	if id >= 0 and id < AVATARS.size():
		return AVATARS[id]
	return AVATARS[0]


func active_id(id: int) -> int:
	return id if id >= 0 and id < FIGHTERS.size() else 0


func get_fighter(id: int) -> Dictionary:
	if id == DEALER_ID:
		return DEALER
	if id >= 0 and id < FIGHTERS.size():
		return FIGHTERS[id]
	return FIGHTERS[0]


func bot_level_label(level_id: String) -> String:
	for item in BOT_LEVELS:
		if item["id"] == level_id:
			return String(item["label"])
	return level_id


func bot_level_color(level_id: String) -> Color:
	for item in BOT_LEVELS:
		if item["id"] == level_id:
			return item["color"]
	return Color("#fbbf24")


func bot_style_label(style_id: String) -> String:
	for item in BOT_STYLES:
		if item["id"] == style_id:
			return String(item["label"])
	return style_id


func rank_label(rank: int) -> String:
	match rank:
		14: return "A"
		13: return "K"
		12: return "Q"
		11: return "J"
		_: return str(rank)


func suit_symbol(suit: String) -> String:
	match suit:
		"spades": return "♠"
		"hearts": return "♥"
		"diamonds": return "♦"
		"clubs": return "♣"
		_: return ""


func is_red_suit(suit: String) -> bool:
	return suit == "hearts" or suit == "diamonds"
