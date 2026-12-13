extends RefCounted

enum Actor { NARRATOR, SAKUYA, REMILIA, MEILING, KISUME }

const BEATS: Array[Dictionary] = [
	{
		"background": preload("res://begin story/backgrounds/scarlet_mansion_interior.png"),
		"text": "深夜的红魔馆本该是优雅而宁静的——前提是它的主人没有在凌晨两点翻到一本不知从哪飘进幻想乡的外界甜品杂志。",
	},
	{
		"poses": {Actor.REMILIA: "protest"},
		"text": "“哐当”一声，蕾米莉亚·斯卡雷特把手里那把价值不菲的银勺子扔进了空茶杯里，发出了足以让红魔馆地板震三震的威严抗议。",
	},
	{
		"speaker": Actor.REMILIA,
		"text": "没法吃了！这种东西根本没法下咽！",
	},
	{
		"text": "大小姐把头埋进天鹅绒抱枕里，两条小短腿在半空中扑腾。",
	},
	{
		"speaker": Actor.REMILIA,
		"text": "用普通木炭烤出来的焦糖布丁简直毫无灵魂！美食杂志上说了，顶级的炙烤甜点讲究的是‘瞬间的极致高温’！",
	},
	{
		"speaker": Actor.REMILIA,
		"poses": {Actor.REMILIA: "excited"},
		"text": "本小姐决定好了，今晚的宵夜必须用地灵殿最深处那只笨蛋乌鸦的太阳真火来烤！",
	},
	{
		"poses": {Actor.SAKUYA: "deadpan"},
		"text": "站在餐桌旁、正准备端上刚出炉的正常布丁的十六夜咲夜，面无表情地停住了脚步。",
	},
	{
		"text": "如果是三年前的咲夜，大概还会委婉地提醒一句：“大小姐，核聚变温度高达几千万度，我们的骨瓷碗可能会和红魔馆一起蒸发。”",
	},
	{
		"text": "但作为一名久经沙场的完美女仆长，她只是熟练地在心里的“今日待办事项”末尾加上了一条：“跳进地底熔炉抓火”。",
	},
	{
		"text": "毕竟，比起前天大小姐非要用天狗的团扇吹凉红茶，或者大前天想抓一只鬼族来帮忙踩葡萄酿酒，今天这要求甚至算得上非常合理了。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "courteous"},
		"text": "我明白了，大小姐。",
	},
	{
		"text": "咲夜优雅地欠了欠身，眼神却悄无声息地飘向了鞋柜。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "smirk"},
		"text": "宵夜会准时上桌。旧地狱那口竖井深不见底。\n我改一改鞋跟，下去容易，回来也方便。请您稍候。",
	},
	{
		"scene_cut": true,
		"background": preload("res://begin story/backgrounds/scarlet_mansion_gate_night.png"),
		"poses": {Actor.MEILING: "sleepy"},
		"text": "半小时后，红魔馆大门前。正在打瞌睡的红美铃迷迷糊糊地睁开眼。",
	},
	{
		"poses": {Actor.SAKUYA: "courteous", Actor.MEILING: "startled"},
		"text": "只见女仆长正蹲在地上，往她那双擦得锃亮的高跟女仆靴鞋底疯狂塞进成打的银制飞刀。",
	},
	{
		"text": "她还顺手在鞋跟位置焊上了两个帕秋莉刚从图书馆废纸堆里翻出来的“小型时停推进器”。",
	},
	{
		"speaker": Actor.MEILING,
		"poses": {Actor.MEILING: "puzzled"},
		"text": "咲、咲夜小姐？你这是要……",
	},
	{
		"text": "美铃揉了揉眼睛。",
	},
	{
		"speaker": Actor.SAKUYA,
		"text": "没什么，去趟地灵殿。",
	},
	{
		"text": "咲夜站起身，原地轻轻跺了跺脚，鞋底立刻发出一阵清脆又危险的金属机括声。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "smirk"},
		"text": "用向下发射飞刀的反作用力抵消重力，配合局部时间停滞实现二次滞空，落地瞬间自动回收时间完成装填——这样才能让大小姐吃上完美的布丁……",
	},
	{
		"leave": Actor.SAKUYA,
		"text": "说完，她化作一道银色的残影，直奔间歇泉附近的垂直大洞而去。",
	},
	{
		"scene_cut": true,
		"background": preload("res://begin story/backgrounds/old_hell_shaft_entrance_v2.png"),
		"poses": {Actor.SAKUYA: "courteous"},
		"text": "然而，就在咲夜站在那口漆黑深邃、不断往外冒着热气和怨灵哀嚎的巨型竖井边缘，整理好裙摆准备纵身一跃的瞬间……",
	},
	{
		"poses": {Actor.SAKUYA: "surprised"},
		"text": "怀里帕秋莉塞给她的魔导通信水晶突然“嗡”地亮了起来。里面传来了蕾米莉亚理直气壮、甚至带着点刚睡醒的含糊尾音。",
	},
	{
		"speaker": Actor.REMILIA,
		"poses": {Actor.REMILIA: "drowsy"},
		"text": "啊，对了咲夜！我突然想起来，光吃焦糖布丁总觉得少了点红色点缀。",
	},
	{
		"speaker": Actor.REMILIA,
		"poses": {Actor.REMILIA: "strawberries"},
		"text": "你在半路上要是看到什么新鲜草莓的话，也顺便摘几颗回来吧！",
	},
	{
		"leave": Actor.REMILIA,
		"text": "通讯“啪”地一声切断了。",
	},
	{
		"poses": {Actor.SAKUYA: "deadpan"},
		"text": "竖井的冷风呼呼地往领口里灌，咲夜低头看了一眼脚下深不见底、随时能把人烤熟的灼热地狱入口，沉默了足足两秒钟。",
	},
	{
		"text": "正常来说，在这种常年不见阳光、连幽灵都嫌太热的地下竖井里，怎么可能会长着草莓？",
	},
	{
		"poses": {Actor.SAKUYA: "surprised"},
		"text": "更别提她在探头往下看时，还真隐约瞧见几颗长着白色小翅膀、正像麻雀一样在半空中扑棱的像素风红草莓。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "deadpan"},
		"text": "……八成又是八云紫昨天晚上在隙间里打瞌睡，把外界哪座雪山上的特产漏到地底来了。",
	},
	{
		"text": "咲夜叹了口气，非常自然地放弃了思考。毕竟在幻想乡，把一切不合常理的现象推给境界妖怪，能省下百分之九十的脑细胞。",
	},
	{
		"poses": {Actor.SAKUYA: "smirk"},
		"text": "她抬手按住胸前的银色怀表，嘴角勾起一抹既礼貌又隐约透着一丝“等回去一定要加倍往大小姐明天早茶里多放三块方糖”的危险微笑。",
	},
	{
		"speaker": Actor.SAKUYA,
		"text": "既然是大小姐的命令——那么，去地狱里摘草莓吧。",
	},
	{
		"leave": Actor.SAKUYA,
		"text": "话音未落，完美潇洒的女仆长双脚并拢，向着深渊笔直坠落。随着鞋底第一轮银刃朝下方黑暗齐射而出，清脆的破空声瞬间炸响了整座地底风穴。",
	},
]


const KISUME_DEFEAT: Array[Dictionary] = [
	{
		"poses": {Actor.SAKUYA: "deadpan", Actor.KISUME: "sulky"},
		"text": "木桶“啪”地裂成两半。琪斯美抱着脑袋蹲在碎木片里，委屈巴巴地嘀咕起来。",
	},
	{
		"speaker": Actor.KISUME,
		"poses": {Actor.KISUME: "tearful"},
		"text": "呜哇……只是想吓唬一下路过的人类而已，",
	},
	{
		"speaker": Actor.KISUME,
		"poses": {Actor.KISUME: "complaining"},
		"text": "哪有带着武器往人家桶盖上猛砸的女仆啊……",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "courteous", Actor.KISUME: "sulky"},
		"text": "抱歉，职业习惯。……把桶给我吧，我替你修好。",
	},
]
