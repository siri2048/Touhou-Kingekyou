extends RefCounted

const Actor := preload("res://begin story/scene_text.gd").Actor
const PATCHOULI := Actor.KISUME + 1

const GATE := preload("res://end_story/backgrounds/scarlet_mansion_gate_dawn.png")
const BEDROOM := preload("res://end_story/backgrounds/remilia_bedroom.png")
const HALLWAY := preload("res://end_story/backgrounds/scarlet_mansion_top_floor_hallway.png")

enum Flash { SUN, TIME_STOP }

const BEATS: Array[Dictionary] = [
	{
		"background": GATE,
		"poses": {Actor.SAKUYA: "courteous"},
		"text": "当咲夜从竖井里跃出、踩着晨露回到红魔馆大门前时，天边已经泛起了微光。",
	},
	{
		"text": "哪怕刚刚在深井里杀了个来回，她身上却连半点灰都没沾上。白围裙依旧平整，银发束得整整齐齐，鞋尖也照样锃亮。",
	},
	{
		"text": "唯一能看出她刚出过远门的，只有手里那块烫得发红的银怀表，还有另一只手拎着的小篮子，里面装着几颗长翅膀的草莓。",
	},
	{
		"poses": {Actor.MEILING: "sleepy"},
		"text": "大门口，红美铃正打着哈欠做早操，迷迷糊糊地朝她挥手。",
	},
	{
		"speaker": Actor.MEILING,
		"text": "早啊咲夜，你一早就出去采买啦？",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "smirk"},
		"text": "嗯，稍微去远了点的地方散了步。",
	},
	{
		"scene_cut": true,
		"background": BEDROOM,
		"text": "咲夜点点头，穿过门厅，径直往顶楼的蕾米莉亚寝室走去。推开木门时，屋里的遮光窗帘已经拉得严严实实。",
	},
	{
		"poses": {Actor.REMILIA: "drowsy"},
		"text": "天快亮了，到了吸血鬼睡觉的时候。蕾米莉亚穿着睡衣靠在床头翻画册，手边放着妖精女仆刚沏好的普通红茶。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "courteous"},
		"text": "大小姐，让您久等了。",
	},
	{
		"text": "咲夜走到床前欠了欠身，按开了手里的银怀表。",
	},
	{
		"speaker": Actor.SAKUYA,
		"text": "您昨晚点名要的‘地底太阳真火’已经取回来了，现在就可以给您烤焦糖布丁……",
	},
	{
		"flash": Flash.SUN,
		"text": "表盖弹开的瞬间，一团刺眼的白光猛地炸开，把昏暗的卧室照得跟大白天一样。",
	},
	{
		"speaker": Actor.REMILIA,
		"poses": {Actor.REMILIA: "protest"},
		"text": "哇啊——！！",
	},
	{
		"text": "蕾米莉亚连滚带爬地缩进被窝，拉起披风死死蒙住眼睛。",
	},
	{
		"speaker": Actor.REMILIA,
		"text": "好刺眼！咲夜你干什么！快把那个跟太阳一样亮的东西关掉，你是想把本小姐晒化吗？！",
	},
	{
		"poses": {Actor.SAKUYA: "surprised"},
		"text": "咲夜愣了一下，赶紧“啪”地合上怀表，屋里重新暗了下来。",
	},
	{
		"text": "蕾米莉亚小心翼翼地从被窝里探出半个脑袋，拍着胸口喘气。",
	},
	{
		"speaker": Actor.REMILIA,
		"text": "真是的……大清早的拿这种东西进我房间，太失礼了吧。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "courteous"},
		"text": "抱歉，大小姐。不过昨晚两点半的时候，您说普通木炭烤的布丁没灵魂，点名非要这个不可。",
	},
	{
		"speaker": Actor.REMILIA,
		"text": "……啊？",
	},
	{
		"text": "蕾米莉亚眨了眨眼，显然已经把四个小时前发过的脾气忘了个干净。但她很快轻咳一声，重新端起茶杯，摆出一副高深莫测的样子。",
	},
	{
		"speaker": Actor.REMILIA,
		"poses": {Actor.REMILIA: "excited"},
		"text": "咳，本小姐只是突然想通了！天都亮了还吃什么炙烤甜点，太俗气了。",
	},
	{
		"speaker": Actor.REMILIA,
		"text": "你看这杯普通红茶，配上一块昨晚剩下的冷司康，这种清淡质朴的滋味才最讲究嘛。",
	},
	{
		"text": "咲夜看了一眼怀表，又把另一只手里的篮子往前提了提。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "deadpan"},
		"text": "那这些您顺口提到的草莓……",
	},
	{
		"speaker": Actor.REMILIA,
		"poses": {Actor.REMILIA: "drowsy"},
		"text": "哦，那些长翅膀的怪东西啊。在屋里扑棱着怪吵的，影响我睡觉。",
	},
	{
		"speaker": Actor.REMILIA,
		"text": "拿去给帕秋莉当魔药材料，或者分给门口的美铃加餐吧。好啦，我要睡了，晚安咲夜。",
	},
	{
		"leave": Actor.REMILIA,
		"text": "说完，她“噗通”倒回枕头上，扯过被子蒙住脑袋，没几秒就传来了均匀的呼吸声。",
	},
	{
		"text": "咲夜站在床边看了一会儿，帮她把滑落的一角被子掖好。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "courteous"},
		"text": "确实是我考虑不周，竟然把阳光一样刺眼的东西带到吸血鬼面前。请您好好休息吧，大小姐。",
	},
	{
		"scene_cut": true,
		"background": HALLWAY,
		"poses": {Actor.SAKUYA: "courteous"},
		"text": "她轻手轻脚退出房间，顺手带上了门。",
	},
	{
		"poses": {PATCHOULI: "sleepy"},
		"text": "走廊尽头，抱着几本厚书准备回地下图书馆补觉的帕秋莉正好路过。",
	},
	{
		"text": "她看了一眼衣冠整洁、连头发丝都没乱一根的咲夜，停下脚步。",
	},
	{
		"speaker": PATCHOULI,
		"poses": {PATCHOULI: "curious"},
		"text": "……所以你昨晚，到底去地灵殿干什么了？",
	},
	{
		"text": "咲夜低头想了想，好像自己也有点记不清最初那个非去不可的理由了，干脆老实回答。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "deadpan"},
		"text": "大概是去散了个步，顺便帮大小姐摘了点水果吧。",
	},
	{
		"poses": {PATCHOULI: "silent"},
		"text": "帕秋莉沉默了两秒，点点头。",
	},
	{
		"speaker": PATCHOULI,
		"poses": {PATCHOULI: "suggesting"},
		"text": "行吧。那你顺手把怀表里那个烫死人的玩意儿拿去地下室塞进锅炉里，最近洗澡水有点凉。",
	},
	{
		"speaker": Actor.SAKUYA,
		"poses": {Actor.SAKUYA: "courteous"},
		"text": "好的，帕秋莉大人。",
	},
	{
		"leave": PATCHOULI,
		"text": "等帕秋莉的背影拐进楼梯间，咲夜停下脚步，低头看了一眼篮子里还在乱撞的草莓。",
	},
	{
		"poses": {Actor.SAKUYA: "smirk"},
		"text": "她挑出里面个头最大、翅膀扇得最响的一颗，轻轻按下了怀表侧面的按钮。",
	},
	{
		"flash": Flash.TIME_STOP,
		"text": "走廊里的空气微微顿了一下，随即恢复如常。",
	},
	{
		"leave": Actor.SAKUYA,
		"text": "咲夜手里少了一颗草莓，面色如常地拎着篮子往地下室走去。",
	},
	{
		"text": "几秒钟后，顶楼紧闭的房门里隐约传出一阵急促的“扑棱扑棱”声，紧接着是蕾米莉亚迷迷糊糊带着起床气的抱怨。",
	},
	{
		"speaker": Actor.REMILIA,
		"text": "唔……哪来的傻蝙蝠，别往本小姐鼻子上撞啊……",
	},
	{
		"text": "大小姐今天也一如既往地充满威严呢。",
	},
	{
		"scene_cut": true,
		"ending": true,
		"text": "THE END",
	},
]
