# Touhou Kingekyou · 背景音乐

曲目按游戏流程排列。点击曲名可以打开游戏中使用的立体声 OGG，点击分轨文件可以编辑编曲。

| 场景 | 曲名 | 时长 | 分轨 |
| --- | --- | ---: | --- |
| 标题、设置、读档 | [怀表上的月食](../../assets/bgm/title.ogg) | 1:05 | [title.mid](title.mid) |
| 红魔馆开场剧情 | [凌晨两点的焦糖茶会](../../assets/bgm/story.ogg) | 0:58 | [story.mid](story.mid) |
| 选关地图 | [旧地狱的星图](../../assets/bgm/map.ogg) | 0:30 | [map.mid](map.mid) |
| 间歇泉竖井 | [逆流而上的银秒针](../../assets/bgm/shaft.ogg) | 1:34 | [shaft.mid](shaft.mid) |
| 地底风穴 | [风穴里的回声](../../assets/bgm/wind.ogg) | 1:31 | [wind.mid](wind.mid) |
| 灼热地狱 | [地底太阳的发条](../../assets/bgm/hell.ogg) | 1:26 | [hell.mid](hell.mid) |
| 琪斯美登场 | [桶底的倒悬月](../../assets/bgm/kisume.ogg) | 1:23 | [kisume.mid](kisume.mid) |
| 角色倒下 | [停摆的银针](../../assets/bgm/fall.ogg) | 0:11 | [fall.mid](fall.mid) |
| 通关 | [星屑方糖](../../assets/bgm/clear.ogg) | 0:08 | [clear.mid](clear.mid) |

前七首整曲循环。第一关出门时，通关短曲播完接选关曲。提前选好下一关会直接切换到该关的音乐。其余关卡的通关画面和死亡画面只播一次短曲。战斗调试场景与练习房沿用第一关音乐，F3 召出琪斯美或进入 Boss 测试房会播放琪斯美主题。

## 编辑与导出

分轨 MIDI 保留了速度、拍号、段落标记、音符、力度、声像、弯音与颤音。原版使用 FluidSynth 和 S. Christian Collins 的 [GeneralUser GS](https://github.com/mrbumpy409/GeneralUser-GS) 音色库分轨渲染，再加入延迟、均衡与动态处理。直接播放 MIDI 时，音色和混音会随播放器变化。游戏运行只需要 OGG 和对应的 Godot 导入配置。

修改循环曲时可在工程开头预先播放结尾几小节，让混响尾音延续到第一拍，再从第一拍到末小节结束处导出 44.1 kHz 双声道 Ogg Vorbis。保留对应的 `.ogg.import` 文件。结算曲则保留自然衰减的尾音，关闭循环。
