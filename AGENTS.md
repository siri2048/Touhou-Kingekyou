# Touhou-Kingekyou 协作说明

- 开始修改前，先阅读 [工程总览](docs/doc.md)，确认任务涉及的正式关卡、共享模块或测试场景。调整工程设置、输入或碰撞时，查阅 [工程配置](docs/const.md)。
- 用当前的 `project.godot`、场景资源和 GDScript 核对实际行为。`docs/archive/` 和 `docs/ai/` 内的草案与会话供回顾。
- 在 `level/main.tscn` 的 `Level1`、`Level2`、`Level3` 节点下调整地图、摆怪和关卡数值。三个关卡共用 `ui/world.gd` 处理刷怪、结果和调试逻辑。
- 多人并行修改时，先检查工作区和相关场景差异。保持 `.tscn`、`.tres` 的改动集中在相关节点或资源，保留其他成员的修改。
- 移动 Godot 资源时，保留已有的 `.uid` 和 `.import` 文件，并更新引用。现有路径大小写按仓库保留，例如 `level/` 和 `begin story/`。
- 改动运行资源后，按 [验证说明](docs/doc.md#验证) 加载受影响的场景并运行相关测试。若改到界面或光照，再在图形模式检查表现。
