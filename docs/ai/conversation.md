# 实现普攻连段与敌人假人

> 项目具体内容详见 docs/ 下的文档\
> 现在，人物只有移动动作，没有攻击动作，我需要你完善两段普攻，普攻特效刀光序列帧贴图在C:\Users\21145\Desktop\GAMJAM\assets\vfx下，两张图的帧数都是一行五列，出于对游戏快节奏的要求，需要引入预输入机制，在两段普攻的第二帧结束后，预输入攻击指令，会在刀光动画的最后一帧进行下一次普攻，即刀光动画的最后一帧开始播放时，下一段普攻的第一帧开始播放。在一段普攻结束后的指定时间内输入攻击指令，也可以接上下一段普攻，此处“指定时间”先设为0.1s，并采用export来外显在Godot GUI，以允许方便地调节攻击手感。普攻两段结束后可以立刻重新衔接第一段普攻，也就是说，不存在“连段结束冷却时间”之类的机制，玩家可以一直在一段和二段普攻之间循环。普攻序列帧的播放采用AnimationPlayer+Sprite2D。普攻需要完善Hitbox和Hurtbox，根据项目中文档的要求，实现一个敌人基类，并添加一个“DummyEnemy”敌人，这个敌人不会移动，设置为出现在main.tscn中地面上方的左侧，敌人有受击反馈，击中敌人会使其播放受击动画，然后恢复常态状态（保持第一帧），击中时生成一些红色GPU粒子飞溅，模拟血液飞溅的效果，击中这个敌人没有击退，也就是说他不会以任何方式获得速度，仅作为测试用假人。假人使用贴图"C:\Users\21145\Desktop\GAMJAM\assets\characters\dummy-enemy.png"，这个贴图帧数为一行11列，当玩家从假人正面击打假人时，播放第6至11帧的动画，从反面击打时播放第1至5帧的动画，如果在动画播放期间再次击打假人，假人会从对应的起始帧重新开始。攻击动作的按键名称为“attack”，你可以参考godot项目文件来检查。godot可执行文件位于"D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

<details><summary>14 previous messages</summary>

> 我会先阅读 `docs/` 和现有人物、场景代码，确认项目约定，再实现两段普攻、预输入衔接，以及可反复受击的测试假人。
>
> <details><summary>Ran 5 commands</summary>
>
> - Ran `Get-Location; rg --files -g AGENTS.md -g '*.gd' -g '*.tscn' -g project.godot -g 'docs/**' -g 'assets/vfx/**' -g 'assets/characters/**'`
> - Ran `Get-ChildItem -Force -Name; Get-ChildItem .. -Filter AGENTS.md; Get-ChildItem C:\Users\21145\Desktop -Filter AGENTS.md; Get-ChildItem C:\Users\21145 -Filter AGENTS.md`
> - Ran `Get-Content docs\doc.md,docs\const.md,docs\size-rule.md,docs\player-action.md`
> - Ran `Get-Content project.godot,player\player.gd,player\player.tscn,ui\main.tscn; rg --files -g '!assets/**' -g '!.godot/**'; git status --short`
> - Ran `Get-Content docs\const.md,docs\size-rule.md,docs\player-action.md,project.godot; Get-Content .gitignore; Get-ChildItem 'D:\SteamLibrary\steamapps\common\Godot Engine' -Name`
>
> </details>
>
> Viewed 4 images
>
> <details><summary>Ran a command, searched the web</summary>
>
> - Ran `python -c "from PIL import Image; from pathlib import Path; [print(str(p), Image.open(p).size) for p in Path('assets').rglob('*.png')]"; & 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --version`
>
> Searched the web for `site.docs.godotengine.org AnimationMixer callback_mode_process physics AnimationPlayer method call deferred immediate ...`
>
> </details>
>
> 项目当前的角色贴图是静态占位图，刀光和假人素材可以直接使用。我会让两段刀光各自播放，保留上一段的最后一帧与下一段第一帧同时出现的效果；预输入从第三帧开始接受，攻击结束后的续段窗口默认设为 `0.1s`，并暴露到 Inspector。
>
> 通用战斗组件会按文档的物理层和接口实现。假人会固定在左侧地面上，支持正反面受击动画、连续命中重播和红色 GPU 粒子。
>
> <details><summary>Ran 6 commands</summary>
>
> - Ran `python -c "import struct; from pathlib import Path; [print(str(p), struct.unpack('>II', p.read_bytes()[16:24])) for p in Path('assets').rglob('*.png')]"; Get-Content assets\characters\dummy-enemy.png.import,assets\vfx\player-melee-a.png.import`
> - Ran `@'
> from pathlib import Path
>
> files = {}
> files['common/attack_data.gd'] = '''class_name AttackData
> extends Resource
>
> @export var damage: int = 10
> @export var knockback: Vector2 = Vector2(180.0, -120.0)
> @export var hitstop_duration: float = 0.04
> @export var shake_intensity: float = 4.0
> @export var rage_gain: float = 12.0
> @export var is_parryable: bool = true
> @export var is_clashable: bool = true
> @export var resets_air_action: bool = true
> '''
> files['common/hurtbox.gd'] = '''class_name Hurtbox
> extends Area2D
>
> signal damaged(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)
> signal parried(attack_data: AttackData, attacker: Node2D, hit_pos: Vector2)
>
> var owner_actor: Node2D
> var is_parrying: bool = false
> var is_invincible: bool = false
>
>
> func receive_hit(data: AttackData, attacker: Node2D, hit_pos: Vector2) -> bool:
> 	if is_invincible or data == null or attacker == owner_actor:
> 		return false
> 	if is_parrying and data.is_parryable:
> 		parried.emit(data, attacker, hit_pos)
> 		return false
> 	damaged.emit(data, attacker, hit_pos)
> 	return true
> '''
> files['common/hitbox.gd'] = '''class_name Hitbox
> extends Area2D
>
> signal hit_confirmed(attack_data: AttackData, target: Node2D, hit_pos: Vector2)
> signal clashed(other: Hitbox, hit_pos: Vector2)
> signal attack_parried(parrier: Node2D, hit_pos: Vector2)
>
> @export var attack_data: AttackData
> var owner_actor: Node2D
> var active: bool = false
> var _hit_targets: Array[Node] = []
>
>
> func _ready() -> void:
> 	# Keep overlap information warm even between attacks. The logical flag gates
> 	# damage, avoiding deferred shape/monitoring changes inside physics queries.
> 	process_physics_priority = 10
>
>
> func activate(new_data: AttackData = null) -> void:
> 	if new_data != null:
> 		attack_data = new_data
> 	_hit_targets.clear()
> 	active = true
>
>
> func deactivate() -> void:
> 	active = false
>
>
> func _physics_process(_delta: float) -> void:
> 	if not active or attack_data == null:
> 		return
> 	var areas := get_overlapping_areas()
> 	# Parry wins over a simultaneous weapon clash.
> 	if _try_parry(areas):
> 		return
> 	for area in areas:
> 		if area is Hitbox and area.active and area.owner_actor != owner_actor:
> 			if area._try_parry(area.get_overlapping_areas()):
> 				continue
> 			if attack_data.is_clashable and area.attack_data != null \
> 					and area.attack_data.is_clashable:
> 				var hit_pos := (global_position + area.global_position) * 0.5
> 				deactivate()
> 				area.deactivate()
> 				clashed.emit(area, hit_pos)
> 				area.clashed.emit(self, hit_pos)
> 				var events := get_node_or_null("/root/Events")
> 				if events != null and events.has_signal("blade_clashed"):
> 					events.emit_signal("blade_clashed", hit_pos)
> 				return
> 	for area in areas:
> 		if not active:
> 			break
> 		if area is Hurtbox and area.owner_actor != owner_actor:
> 			var target: Node2D = area.owner_actor if area.owner_actor != null else area
> 			if target in _hit_targets or area.is_invincible:
> 				continue
> 			_hit_targets.append(target)
> 			var hit_pos: Vector2 = area.global_position
> 			if area.receive_hit(attack_data, owner_actor, hit_pos):
> 				hit_confirmed.emit(attack_data, target, hit_pos)
>
>
> func _try_parry(areas: Array[Area2D]) -> bool:
> 	if not active or attack_data == null or not attack_data.is_parryable:
> 		return false
> 	for area in areas:
> 		if area is Hurtbox and area.owner_actor != owner_actor \
> 				and area.is_parrying and not area.is_invincible:
> 			deactivate()
> 			area.receive_hit(attack_data, owner_actor, area.global_position)
> 			attack_parried.emit(area.owner_actor, area.global_position)
> 			if owner_actor != null and owner_actor.has_method("on_parried"):
> 				owner_actor.call("on_parried", area.owner_actor)
> 			var events := get_node_or_null("/root/Events")
> 			if events != null and events.has_signal("parry_succeeded"):
> 				events.emit_signal("parry_succeeded", owner_actor, area.global_position)
> 			return true
> 	return false
> '''
> files['player/basic_attack.gd'] = '''class_name BasicAttack
> extends Node2D
>
> signal attack_started(step: int)
> signal attack_finished(step: int)
>
> @export_group("Basic Attack")
> ## Duration of each of the five slash frames, in seconds.
> @export_range(0.02, 0.15, 0.005) var frame_duration: float = 0.05
> ## After all five frames finish, a fresh press within this window continues 1 <-> 2.
> @export_range(0.0, 0.5, 0.005) var combo_followup_window: float = 0.1
> @export var attack_data: AttackData
>
> var current_step: int = 0
> var is_attacking: bool = false
> var _elapsed: float = 0.0
> var _followup_left: float = 0.0
> var _queued: bool = false
> var _last_frame_reached: bool = false
> var _visual_time_left: Array[float] = [0.0, 0.0]
>
> @onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
> @onready var body_sprite: Sprite2D = actor.get_node("Sprite")
> @onready var slashes: Array[Node2D] = [$SlashA, $SlashB]
> @onready var sprites: Array[Sprite2D] = [$SlashA/Sprite2D, $SlashB/Sprite2D]
> @onready var animations: Array[AnimationPlayer] = [$SlashA/AnimationPlayer, $SlashB/AnimationPlayer]
> @onready var hitboxes: Array[Hitbox] = [$SlashA/Hitbox, $SlashB/Hitbox]
>
>
> func _ready() -> void:
> 	for i in range(2):
> 		hitboxes[i].owner_actor = actor
> 		hitboxes[i].hit_confirmed.connect(_on_hit_confirmed)
>
>
> func _physics_process(delta: float) -> void:
> 	# Player movement runs first; attacks keep that strike's facing throughout.
> 	if Input.is_action_just_pressed("attack"):
> 		request_attack()
> 	advance_combat(delta)
>
>
> func request_attack() -> void:
> 	if not is_attacking:
> 		_start_attack(3 - current_step if _followup_left > 0.0 else 1)
> 	elif _elapsed + 0.000001 >= frame_duration * 2.0:
> 		# Inputs during frames 1-2 are deliberately ignored. Store one press only.
> 		if _last_frame_reached:
> 			_start_attack(3 - current_step)
> 		else:
> 			_queued = true
>
>
> func advance_combat(delta: float) -> void:
> 	# Split a physics tick at the exact frame-5 boundary, including at low FPS.
> 	# This preserves the outgoing last frame while the next first frame starts.
> 	var remaining := delta
> 	while remaining > 0.000001:
> 		if not is_attacking:
> 			_advance_visuals(remaining)
> 			_followup_left = maxf(0.0, _followup_left - remaining)
> 			return
> 		var boundary := frame_duration * (5.0 if _last_frame_reached else 4.0)
> 		var step_delta := minf(remaining, maxf(0.0, boundary - _elapsed))
> 		_advance_visuals(step_delta)
> 		_elapsed += step_delta
> 		remaining -= step_delta
> 		if _elapsed + 0.000001 < boundary:
> 			return
> 		if not _last_frame_reached:
> 			_last_frame_reached = true
> 			if _queued:
> 				_start_attack(3 - current_step)
> 		else:
> 			is_attacking = false
> 			_followup_left = combo_followup_window
> 			attack_finished.emit(current_step)
>
>
> func _start_attack(step: int) -> void:
> 	# No finisher cooldown: either step always leads into the other.
> 	for hitbox in hitboxes:
> 		hitbox.deactivate()
> 	current_step = step
> 	is_attacking = true
> 	_elapsed = 0.0
> 	_followup_left = 0.0
> 	_queued = false
> 	_last_frame_reached = false
> 	var i := step - 1
> 	# Existing player art faces left by default (flip_h means right).
> 	slashes[i].scale.x = 1.0 if body_sprite.flip_h else -1.0
> 	sprites[i].show()
> 	animations[i].stop()
> 	animations[i].speed_scale = 0.05 / frame_duration
> 	animations[i].play("slash")
> 	animations[i].advance(0.0)
> 	_visual_time_left[i] = frame_duration * 5.0
> 	hitboxes[i].activate(attack_data)
> 	attack_started.emit(step)
>
>
> func _advance_visuals(delta: float) -> void:
> 	for i in range(2):
> 		if _visual_time_left[i] <= 0.0:
> 			continue
> 		animations[i].advance(minf(delta, _visual_time_left[i]))
> 		_visual_time_left[i] = maxf(0.0, _visual_time_left[i] - delta)
> 		if _visual_time_left[i] <= 0.000001:
> 			_visual_time_left[i] = 0.0
> 			sprites[i].hide()
> 			hitboxes[i].deactivate()
>
>
> func _on_hit_confirmed(data: AttackData, _target: Node2D, _hit_pos: Vector2) -> void:
> 	if data.resets_air_action and not actor.is_on_floor():
> 		actor.apply_bounce(Vector2(actor.velocity.x, -220.0), true)
> '''
>
> # Shared five-frame animation; both players are manual so the overlap boundary
> # and hitbox lifecycle use the same physics clock.
> files['player/basic_attack.tscn'] = '''[gd_scene load_steps=8 format=3]
>
> [ext_resource type="Script" path="res://player/basic_attack.gd" id="1"]
> [ext_resource type="Script" path="res://common/hitbox.gd" id="2"]
> [ext_resource type="Script" path="res://common/attack_data.gd" id="3"]
> [ext_resource type="Texture2D" path="res://assets/vfx/player-melee-a.png" id="4"]
> [ext_resource type="Texture2D" path="res://assets/vfx/player-melee-b.png" id="5"]
>
> [sub_resource type="Resource" id="AttackData_basic"]
> script = ExtResource("3")
>
> [sub_resource type="RectangleShape2D" id="Shape_slash"]
> size = Vector2(72, 52)
>
> [sub_resource type="Animation" id="Animation_slash"]
> resource_name = "slash"
> length = 0.25
> step = 0.05
> tracks/0/type = "value"
> tracks/0/path = NodePath("Sprite2D:frame")
> tracks/0/interp = 0
> tracks/0/update = 1
> tracks/0/keys = {"times": PackedFloat32Array(0, 0.05, 0.1, 0.15, 0.2), "transitions": PackedFloat32Array(1, 1, 1, 1, 1), "update": 1, "values": [0, 1, 2, 3, 4]}
>
> [sub_resource type="AnimationLibrary" id="Library_slash"]
> _data = {&"slash": SubResource("Animation_slash")}
>
> [node name="BasicAttack" type="Node2D"]
> script = ExtResource("1")
> attack_data = SubResource("AttackData_basic")
>
> [node name="SlashA" type="Node2D" parent="."]
>
> [node name="Sprite2D" type="Sprite2D" parent="SlashA"]
> visible = false
> texture_filter = 1
> position = Vector2(32, -32)
> texture = ExtResource("4")
> hframes = 5
>
> [node name="AnimationPlayer" type="AnimationPlayer" parent="SlashA"]
> callback_mode_process = 2
> libraries = {&"": SubResource("Library_slash")}
>
> [node name="Hitbox" type="Area2D" parent="SlashA"]
> position = Vector2(38, -30)
> collision_layer = 8
> collision_mask = 80
> script = ExtResource("2")
>
> [node name="CollisionShape2D" type="CollisionShape2D" parent="SlashA/Hitbox"]
> shape = SubResource("Shape_slash")
>
> [node name="SlashB" type="Node2D" parent="."]
>
> [node name="Sprite2D" type="Sprite2D" parent="SlashB"]
> visible = false
> texture_filter = 1
> position = Vector2(32, -32)
> texture = ExtResource("5")
> hframes = 5
>
> [node name="AnimationPlayer" type="AnimationPlayer" parent="SlashB"]
> callback_mode_process = 2
> libraries = {&"": SubResource("Library_slash")}
>
> [node name="Hitbox" type="Area2D" parent="SlashB"]
> position = Vector2(38, -30)
> collision_layer = 8
> collision_mask = 80
> script = ExtResource("2")
>
> [node name="CollisionShape2D" type="CollisionShape2D" parent="SlashB/Hitbox"]
> shape = SubResource("Shape_slash")
> '''.replace('load_steps=8', 'load_steps=10')
> files['enemies/enemy_base.gd'] = '''class_name EnemyBase
> extends CharacterBody2D
>
> signal hit_received(attack_data: AttackData, attacker: Node2D)
> signal died
>
> enum State { IDLE, STAGGERED, DEAD }
>
> @export var max_hp: int = 30
> @export var rage_reward: float = 15.0
> @export_range(0.0, 1.0) var knockback_resistance: float = 1.0
> @export var hurtbox: Hurtbox
>
> var current_hp: int
> var target_player: Node2D
> var state: State = State.IDLE
> var stagger_time_left: float = 0.0
>
>
> func _ready() -> void:
> 	add_to_group("enemies")
> 	current_hp = max_hp
> 	target_player = get_tree().get_first_node_in_group("player") as Node2D
> 	if hurtbox != null:
> 		hurtbox.owner_actor = self
> 		hurtbox.damaged.connect(_on_hurtbox_damaged)
>
>
> func _physics_process(delta: float) -> void:
> 	if state == State.DEAD:
> 		return
> 	stagger_time_left = maxf(0.0, stagger_time_left - delta)
> 	if state == State.STAGGERED and stagger_time_left <= 0.0:
> 		state = State.IDLE
> 	if not is_on_floor():
> 		velocity += get_gravity() * delta
> 	velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
> 	move_and_slide()
>
>
> func take_damage(attack_data: AttackData, attacker: Node2D) -> void:
> 	if state == State.DEAD:
> 		return
> 	var damage := attack_data.damage
> 	if state == State.STAGGERED:
> 		damage = roundi(damage * 1.5)
> 	current_hp = maxi(0, current_hp - damage)
> 	if knockback_resistance > 0.0:
> 		var direction := 1.0
> 		if attacker != null and attacker.global_position.x > global_position.x:
> 			direction = -1.0
> 		velocity = Vector2(absf(attack_data.knockback.x) * direction,
> 			attack_data.knockback.y) * knockback_resistance
> 	hit_received.emit(attack_data, attacker)
> 	if current_hp <= 0:
> 		die()
>
>
> func on_parried(_parrier: Node2D) -> void:
> 	if state != State.DEAD:
> 		state = State.STAGGERED
> 		stagger_time_left = 1.2
>
>
> func die() -> void:
> 	if state == State.DEAD:
> 		return
> 	state = State.DEAD
> 	if hurtbox != null:
> 		hurtbox.is_invincible = true
> 	var events := get_node_or_null("/root/Events")
> 	if events != null and events.has_signal("enemy_killed"):
> 		events.emit_signal("enemy_killed", self, rage_reward)
> 	died.emit()
> 	queue_free()
>
>
> func _on_hurtbox_damaged(data: AttackData, attacker: Node2D, _hit_pos: Vector2) -> void:
> 	take_damage(data, attacker)
> '''
> files['enemies/dummy_enemy.gd'] = '''class_name DummyEnemy
> extends EnemyBase
>
> const BLOOD_SCENE := preload("res://common/blood_splatter.tscn")
>
> ## The front of this stationary dummy faces right unless flipped here.
> @export var facing_right: bool = true
> @export_range(1.0, 40.0, 0.5) var hit_animation_fps: float = 18.0
>
> @onready var sprite: Sprite2D = $Sprite2D
> @onready var animation_player: AnimationPlayer = $AnimationPlayer
>
>
> func _ready() -> void:
> 	super._ready()
> 	knockback_resistance = 0.0
> 	sprite.flip_h = not facing_right
> 	sprite.frame = 0
> 	animation_player.animation_finished.connect(_on_animation_finished)
>
>
> func _physics_process(_delta: float) -> void:
> 	# A training target is anchored: no gravity, sliding, impulses or knockback.
> 	velocity = Vector2.ZERO
>
>
> func take_damage(attack_data: AttackData, attacker: Node2D) -> void:
> 	velocity = Vector2.ZERO
> 	current_hp = max_hp
> 	var side := 1.0 if facing_right else -1.0
> 	if attacker != null:
> 		side = signf(attacker.global_position.x - global_position.x)
> 	var from_front := side == 0.0 or (side > 0.0) == facing_right
> 	animation_player.stop()
> 	animation_player.speed_scale = hit_animation_fps / 18.0
> 	animation_player.play("hit_front" if from_front else "hit_back")
> 	animation_player.advance(0.0)
> 	_spawn_blood(side)
> 	hit_received.emit(attack_data, attacker)
>
>
> func on_parried(_parrier: Node2D) -> void:
> 	velocity = Vector2.ZERO
>
>
> func die() -> void:
> 	current_hp = max_hp
> 	velocity = Vector2.ZERO
>
>
> func _on_animation_finished(_animation: StringName) -> void:
> 	sprite.frame = 0
>
>
> func _spawn_blood(attacker_side: float) -> void:
> 	var blood := BLOOD_SCENE.instantiate() as GPUParticles2D
> 	get_tree().current_scene.add_child(blood)
> 	blood.global_position = global_position + Vector2(attacker_side * 7.0, -35.0)
> 	var material := blood.process_material.duplicate() as ParticleProcessMaterial
> 	material.direction = Vector3(-attacker_side, -0.45, 0.0)
> 	blood.process_material = material
> 	blood.restart()
> '''
> files['common/blood_splatter.gd'] = '''extends GPUParticles2D
>
>
> func _ready() -> void:
> 	# Also clean up on headless renderers, where GPU finished may never fire.
> 	get_tree().create_timer(lifetime + 0.2).timeout.connect(queue_free)
> '''
> files['common/blood_splatter.tscn'] = '''[gd_scene load_steps=5 format=3]
>
> [ext_resource type="Script" path="res://common/blood_splatter.gd" id="1"]
>
> [sub_resource type="Gradient" id="Gradient_blood"]
> colors = PackedColorArray(0.9, 0.015, 0.025, 1, 0.45, 0, 0.01, 0)
>
> [sub_resource type="GradientTexture1D" id="GradientTexture_blood"]
> gradient = SubResource("Gradient_blood")
>
> [sub_resource type="ParticleProcessMaterial" id="Material_blood"]
> particle_flag_disable_z = true
> emission_shape = 1
> emission_sphere_radius = 3.0
> direction = Vector3(1, -0.45, 0)
> spread = 40.0
> gravity = Vector3(0, 420, 0)
> initial_velocity_min = 80.0
> initial_velocity_max = 160.0
> scale_min = 1.3
> scale_max = 2.8
> color_ramp = SubResource("GradientTexture_blood")
>
> [node name="BloodSplatter" type="GPUParticles2D"]
> z_index = 2
> emitting = false
> amount = 18
> process_material = SubResource("Material_blood")
> lifetime = 0.35
> one_shot = true
> explosiveness = 1.0
> randomness = 0.35
> local_coords = false
> visibility_rect = Rect2(-120, -120, 240, 240)
> script = ExtResource("1")
> '''
>
> def animation(name, frames):
>     times = ', '.join(str(round(i / 18.0, 7)) for i in range(len(frames)))
>     transitions = ', '.join('1' for _ in frames)
>     return f'''[sub_resource type="Animation" id="Animation_{name}"]
> resource_name = "{name}"
> length = {len(frames) / 18.0:.7f}
> tracks/0/type = "value"
> tracks/0/path = NodePath("Sprite2D:frame")
> tracks/0/interp = 0
> tracks/0/update = 1
> tracks/0/keys = {{"times": PackedFloat32Array({times}), "transitions": PackedFloat32Array({transitions}), "update": 1, "values": {frames}}}
>
> '''
> files['enemies/dummy_enemy.tscn'] = '''[gd_scene load_steps=10 format=3]
>
> [ext_resource type="Script" path="res://enemies/dummy_enemy.gd" id="1"]
> [ext_resource type="Texture2D" path="res://assets/characters/dummy-enemy.png" id="2"]
> [ext_resource type="Script" path="res://common/hurtbox.gd" id="3"]
>
> [sub_resource type="RectangleShape2D" id="Shape_body"]
> size = Vector2(20, 42)
>
> [sub_resource type="RectangleShape2D" id="Shape_hurt"]
> size = Vector2(24, 62)
>
> ''' + animation('hit_front', list(range(5, 11))) + animation('hit_back', list(range(5))) + '''[sub_resource type="AnimationLibrary" id="Library_hit"]
> _data = {&"hit_front": SubResource("Animation_hit_front"), &"hit_back": SubResource("Animation_hit_back")}
>
> [node name="DummyEnemy" type="CharacterBody2D" node_paths=PackedStringArray("hurtbox") groups=["enemies"]]
> collision_layer = 4
> collision_mask = 1
> script = ExtResource("1")
> knockback_resistance = 0.0
> rage_reward = 0.0
> hurtbox = NodePath("Hurtbox")
>
> [node name="CollisionShape2D" type="CollisionShape2D" parent="."]
> position = Vector2(0, -21)
> shape = SubResource("Shape_body")
>
> [node name="Sprite2D" type="Sprite2D" parent="."]
> texture_filter = 1
> position = Vector2(0, -32.5)
> scale = Vector2(1.3, 1.3)
> texture = ExtResource("2")
> hframes = 11
>
> [node name="AnimationPlayer" type="AnimationPlayer" parent="."]
> callback_mode_process = 0
> libraries = {&"": SubResource("Library_hit")}
>
> [node name="Hurtbox" type="Area2D" parent="."]
> position = Vector2(0, -31)
> collision_layer = 64
> collision_mask = 8
> monitoring = false
> script = ExtResource("3")
>
> [node name="CollisionShape2D" type="CollisionShape2D" parent="Hurtbox"]
> shape = SubResource("Shape_hurt")
> '''.replace('load_steps=10', 'load_steps=9')
>
> for name, content in files.items():
>     path = Path(name)
>     path.parent.mkdir(parents=True, exist_ok=True)
>     path.write_text(content, encoding='utf-8', newline='\n')
>
> path = Path('player/player.tscn')
> s = path.read_text(encoding='utf-8')
> s = s.replace('[sub_resource type="RectangleShape2D"', '[ext_resource type="PackedScene" path="res://player/basic_attack.tscn" id="3_attack"]\n[ext_resource type="Script" path="res://common/hurtbox.gd" id="4_hurtbox"]\n\n[sub_resource type="RectangleShape2D"', 1)
> s = s.replace('unique_id=32043150]', 'unique_id=32043150 groups=["player"]]\ncollision_layer = 2\ncollision_mask = 1', 1)
> s += '''
> [node name="BasicAttack" parent="." instance=ExtResource("3_attack")]
>
> [node name="Hurtbox" type="Area2D" parent="."]
> position = Vector2(0, -28)
> collision_layer = 32
> collision_mask = 144
> monitoring = false
> script = ExtResource("4_hurtbox")
>
> [node name="CollisionShape2D" type="CollisionShape2D" parent="Hurtbox"]
> shape = SubResource("RectangleShape2D_g4v7s")
> '''
> path.write_text(s, encoding='utf-8', newline='\n')
>
> path = Path('player/player.gd')
> s = path.read_text(encoding='utf-8')
> s = s.replace('func _ready():\n', 'func _ready():\n\t$Hurtbox.owner_actor = self\n', 1)
> s += '''
>
> # Shared combat/level interface: an airborne hit refreshes movement resources.
> func apply_bounce(bounce_velocity: Vector2, reset_air_actions: bool = true) -> void:
> 	if is_dashing:
> 		is_dashing = false
> 	velocity = bounce_velocity
> 	can_cut_jump = false
> 	if reset_air_actions:
> 		air_jumps_left = max_air_jumps
> 		can_dash = true
> 		dash_cooldown_timer = 0.0
> '''
> path.write_text(s, encoding='utf-8', newline='\n')
>
> path = Path('ui/main.tscn')
> s = path.read_text(encoding='utf-8')
> s = s.replace('[sub_resource type="WorldBoundaryShape2D"', '[ext_resource type="PackedScene" path="res://enemies/dummy_enemy.tscn" id="3_dummy"]\n\n[sub_resource type="WorldBoundaryShape2D"', 1)
> s += '''
> [node name="DummyEnemy" parent="." instance=ExtResource("3_dummy")]
> position = Vector2(-150, 0)
> '''
> path.write_text(s, encoding='utf-8', newline='\n')
>
> path = Path('project.godot')
> s = path.read_text(encoding='utf-8')
> s += '''
> [layer_names]
>
> 2d_physics/layer_1="World"
> 2d_physics/layer_2="PlayerBody"
> 2d_physics/layer_3="EnemyBody"
> 2d_physics/layer_4="PlayerAttack"
> 2d_physics/layer_5="EnemyAttack"
> 2d_physics/layer_6="PlayerHurtbox"
> 2d_physics/layer_7="EnemyHurtbox"
> 2d_physics/layer_8="Traps"
> '''
> path.write_text(s, encoding='utf-8', newline='\n')
> print('Implemented combat components, two-step attacks and dummy enemy scenes.')
> '@ | python -`
> - Ran `& 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --headless --path 'C:\Users\21145\Desktop\GAMJAM' --editor --import --quit`
> - Ran `git diff --stat; git diff --check; Get-Content player\basic_attack.gd,common\hitbox.gd`
> - Ran `$godotCheck = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--editor','--import','--quit','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_import.log' -WindowStyle Hidden -PassThru -Wait; Get-Content .godot\combat_import.log; Write-Output "Godot exit code: $($godotCheck.ExitCode)"`
> - Ran ````@'
> from pathlib import Path
> p = Path('common/hitbox.gd')
> s = p.read_text(encoding='utf-8')
> s = s.replace('var areas := get_overlapping_areas()', 'var areas := _combat_overlaps()').replace('area._try_parry(area.get_overlapping_areas())', 'area._try_parry(area._combat_overlaps())')
> s = s.replace('if attack_data.is_clashable and area.attack_data != null \t\t\t\t\tand area.attack_data.is_clashable:', 'if (attack_data.is_clashable and area.attack_data != null\n\t\t\t\t\tand area.attack_data.is_clashable):')
> s = s.replace('if area is Hurtbox and area.owner_actor != owner_actor \t\t\t\tand area.is_parrying and not area.is_invincible:', 'if (area is Hurtbox and area.owner_actor != owner_actor\n\t\t\t\tand area.is_parrying and not area.is_invincible):')
> s = s.replace('# Keep overlap information warm even between attacks. The logical flag gates\n\t# damage, avoiding deferred shape/monitoring changes inside physics queries.', '# Resolve after movement and attack input. The logical flag gates damage\n\t# without mutating collision shapes during physics queries.')
> s += '''
>
> func _combat_overlaps() -> Array[Area2D]:
> 	# Query the current transform: Area2D's cached overlaps can still describe
> 	# the previous facing on the tick a fast combo turns around.
> 	var shape_node := get_node("CollisionShape2D") as CollisionShape2D
> 	var query := PhysicsShapeQueryParameters2D.new()
> 	query.shape = shape_node.shape
> 	query.transform = shape_node.global_transform
> 	query.collision_mask = collision_mask
> 	query.collide_with_areas = true
> 	query.collide_with_bodies = false
> 	query.exclude = [get_rid()]
> 	var areas: Array[Area2D] = []
> 	for result in get_world_2d().direct_space_state.intersect_shape(query, 64):
> 		if result.collider is Area2D:
> 			areas.append(result.collider as Area2D)
> 	return areas
> '''
> p.write_text(s, encoding='utf-8', newline='\n')
> p = Path('player/basic_attack.tscn')
> s = p.read_text(encoding='utf-8').replace('collision_mask = 80\n', 'collision_mask = 80\nmonitoring = false\n')
> p.write_text(s, encoding='utf-8', newline='\n')
>
> p = Path('tests/combat_test.gd')
> p.parent.mkdir(exist_ok=True)
> p.write_text('''extends SceneTree
>
> var failures: int = 0
> var checks: int = 0
> var world: Node2D
> var player: CharacterBody2D
> var combat: BasicAttack
> var dummy: DummyEnemy
> var hits: int = 0
>
>
> func _initialize() -> void:
> 	call_deferred("_run")
>
>
> func check(condition: bool, label: String) -> void:
> 	checks += 1
> 	if not condition:
> 		failures += 1
> 		push_error("FAIL: " + label)
>
>
> func fresh_combat() -> BasicAttack:
> 	var actor := preload("res://player/player.tscn").instantiate() as CharacterBody2D
> 	world.add_child(actor)
> 	actor.position = Vector2(800, -100)
> 	actor.set_physics_process(false)
> 	var attack := actor.get_node("BasicAttack") as BasicAttack
> 	attack.set_physics_process(false)
> 	for hitbox in attack.hitboxes:
> 		hitbox.set_physics_process(false)
> 	return attack
>
>
> func _run() -> void:
> 	world = preload("res://ui/main.tscn").instantiate() as Node2D
> 	root.add_child(world)
> 	current_scene = world
> 	player = world.get_node("Player") as CharacterBody2D
> 	combat = player.get_node("BasicAttack") as BasicAttack
> 	dummy = world.get_node("DummyEnemy") as DummyEnemy
> 	player.set_physics_process(false)
> 	combat.set_physics_process(false)
> 	for hitbox in combat.hitboxes:
> 		hitbox.set_physics_process(false)
> 	dummy.hit_received.connect(func(_data: AttackData, _attacker: Node2D): hits += 1)
> 	await physics_frame
> 	await physics_frame
>
> 	_test_combo()
> 	await _test_hits()
> 	await _test_arbitration()
> 	_test_enemy_base()
> 	# Let every independent particle burst free itself, including headless runs.
> 	await create_timer(0.65).timeout
> 	check(_blood_count() == 0, "particle bursts clean up")
> 	print("COMBAT TESTS: %d checks, %d failures" % [checks, failures])
> 	world.queue_free()
> 	await process_frame
> 	quit(0 if failures == 0 else 1)
>
>
> func _test_combo() -> void:
> 	var attack := fresh_combat()
> 	attack.request_attack()
> 	check(attack.current_step == 1 and attack.sprites[0].frame == 0, "first press starts step 1 frame 1")
> 	attack.advance_combat(0.099)
> 	attack.request_attack()
> 	attack.advance_combat(0.101)
> 	check(attack.current_step == 1, "press before frame 2 ends is ignored")
> 	attack.advance_combat(0.05)
> 	check(not attack.is_attacking and not attack.sprites[0].visible, "unbuffered attack plays all five frames")
> 	attack.advance_combat(0.099)
> 	attack.request_attack()
> 	check(attack.current_step == 2, "post-animation press inside 0.1 seconds continues step 2")
> 	attack.advance_combat(0.25)
> 	attack.advance_combat(0.101)
> 	attack.request_attack()
> 	check(attack.current_step == 1, "expired continuation window resets to step 1")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.request_attack()
> 	attack.advance_combat(0.1)
> 	attack.request_attack()
> 	attack.request_attack()
> 	attack.advance_combat(0.1)
> 	check(attack.current_step == 2, "buffer accepted exactly after frame 2")
> 	check(attack.sprites[0].visible and attack.sprites[0].frame == 4, "outgoing frame 5 remains visible")
> 	check(attack.sprites[1].visible and attack.sprites[1].frame == 0, "incoming frame 1 overlaps outgoing frame 5")
> 	check(not attack.hitboxes[0].active and attack.hitboxes[1].active, "new strike owns damage during overlap")
> 	for i in range(12):
> 		var previous := attack.current_step
> 		attack.advance_combat(0.1)
> 		attack.request_attack()
> 		attack.advance_combat(0.1)
> 		check(attack.current_step == 3 - previous, "continuous alternating combo %d" % i)
> 	attack.advance_combat(0.1)
> 	check(not attack.sprites[1 - (attack.current_step - 1)].visible, "outgoing effect disappears after its final frame")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.frame_duration = 0.075
> 	attack.combo_followup_window = 0.18
> 	attack.request_attack()
> 	attack.advance_combat(0.15)
> 	attack.request_attack()
> 	attack.advance_combat(0.15)
> 	check(attack.current_step == 2 and attack.sprites[0].frame == 4 and attack.sprites[1].frame == 0,
> 		"exported frame duration keeps timing and animation synchronized")
> 	attack.advance_combat(0.375)
> 	attack.advance_combat(0.17)
> 	attack.request_attack()
> 	check(attack.current_step == 1, "exported continuation window used")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.request_attack()
> 	attack.advance_combat(0.1)
> 	attack.request_attack()
> 	attack.advance_combat(0.14)
> 	check(attack.current_step == 2 and attack.sprites[1].frame == 0,
> 		"large tick carries residual time into the next swing")
> 	attack.get_parent().queue_free()
>
>
> func _test_hits() -> void:
> 	var data := AttackData.new()
> 	player.position = Vector2(-100, 0)
> 	player.get_node("Sprite").flip_h = false
> 	await physics_frame
> 	await physics_frame
> 	combat.request_attack()
> 	combat.hitboxes[0]._physics_process(0.0)
> 	check(hits == 1, "left-facing player hits dummy through actual physics query")
> 	check(dummy.animation_player.current_animation == "hit_front" and dummy.sprite.frame == 5,
> 		"front hit starts at frame 6")
> 	combat.hitboxes[0]._physics_process(0.0)
> 	check(hits == 1, "one strike hits target only once")
> 	check(_blood_count() == 1, "hit spawns GPU blood burst")
> 	combat.advance_combat(0.1)
> 	combat.request_attack()
> 	combat.advance_combat(0.1)
> 	combat.hitboxes[1]._physics_process(0.0)
> 	check(hits == 2, "combo step 2 may hit same target again")
> 	check(dummy.sprite.frame == 5, "repeated front hit restarts frame 6")
> 	check(_blood_count() == 2, "consecutive hits preserve separate particle bursts")
>
> 	dummy.animation_player.advance(0.12)
> 	check(dummy.sprite.frame > 5, "front animation advances through frames 6-11")
> 	dummy.take_damage(data, player)
> 	check(dummy.sprite.frame == 5, "front hit interrupts animation at its start")
> 	player.position.x = -200
> 	dummy.take_damage(data, player)
> 	check(dummy.animation_player.current_animation == "hit_back" and dummy.sprite.frame == 0,
> 		"back hit switches immediately to frame 1")
> 	dummy.animation_player.advance(0.1)
> 	dummy.take_damage(data, player)
> 	check(dummy.sprite.frame == 0, "back hit restarts frame 1")
> 	dummy.animation_player.advance(1.0)
> 	check(dummy.sprite.frame == 0, "completed hit animation returns to idle frame 1")
> 	var anchored_position := dummy.position
> 	for i in range(50):
> 		dummy.take_damage(data, player)
> 		dummy._physics_process(0.016)
> 	check(dummy.position == anchored_position and dummy.velocity == Vector2.ZERO,
> 		"dummy never moves or receives velocity across repeated hits")
> 	check(dummy.current_hp == dummy.max_hp and not dummy.is_queued_for_deletion(), "training dummy survives indefinitely")
> 	check(dummy.collision_layer == 4 and player.collision_layer == 2 and player.collision_mask == 1,
> 		"body layers follow project contract and cannot push each other")
>
> 	for box in combat.hitboxes:
> 		box.deactivate()
> 	player.position = Vector2(-100, 0)
> 	await physics_frame
> 	await physics_frame
> 	combat._start_attack(1)
> 	var before := hits
> 	combat.hitboxes[0]._physics_process(0.0)
> 	check(hits == before + 1, "close-range attack connects")
> 	# Flip without waiting a physics frame: previous-facing cached areas must not hit.
> 	player.get_node("Sprite").flip_h = true
> 	combat._start_attack(2)
> 	combat.hitboxes[1]._physics_process(0.0)
> 	check(hits == before + 1, "turning away does not hit behind using stale overlaps")
> 	player.position = Vector2(-200, 0)
> 	await physics_frame
> 	await physics_frame
> 	combat._start_attack(1)
> 	combat.hitboxes[0]._physics_process(0.0)
> 	check(hits == before + 2, "right-facing attack connects from dummy's back")
> 	check(dummy.animation_player.current_animation == "hit_back", "backside attack routes correct animation")
> 	player.position = Vector2(100, -150)
> 	await physics_frame
> 	await physics_frame
> 	combat._start_attack(2)
> 	combat.hitboxes[1]._physics_process(0.0)
> 	check(hits == before + 2, "out-of-range attacks cause no damage")
> 	player.velocity = Vector2(10, 100)
> 	player.can_dash = false
> 	player.dash_cooldown_timer = 0.3
> 	combat._on_hit_confirmed(data, dummy, dummy.global_position)
> 	check(player.velocity.y == -220 and player.can_dash and player.dash_cooldown_timer == 0,
> 		"airborne confirmed hit bounces and refreshes dash")
> 	for box in combat.hitboxes:
> 		box.deactivate()
>
>
> func _test_arbitration() -> void:
> 	player.position = Vector2(-100, 0)
> 	player.get_node("Sprite").flip_h = false
> 	var enemy_box := Hitbox.new()
> 	var shape_node := CollisionShape2D.new()
> 	shape_node.name = "CollisionShape2D"
> 	var shape := RectangleShape2D.new()
> 	shape.size = Vector2(72, 52)
> 	shape_node.shape = shape
> 	enemy_box.add_child(shape_node)
> 	enemy_box.collision_layer = 16
> 	enemy_box.collision_mask = 40
> 	enemy_box.owner_actor = dummy
> 	enemy_box.attack_data = AttackData.new()
> 	world.add_child(enemy_box)
> 	enemy_box.position = Vector2(-118, -30)
> 	enemy_box.set_physics_process(false)
> 	await physics_frame
> 	await physics_frame
> 	combat._start_attack(1)
> 	enemy_box.activate()
> 	var before := hits
> 	combat.hitboxes[0]._physics_process(0.0)
> 	check(not combat.hitboxes[0].active and not enemy_box.active, "weapon clash deactivates both hitboxes")
> 	check(hits == before, "clash prevents body damage in same tick")
>
> 	var parry_count := [0]
> 	var player_hurt := player.get_node("Hurtbox") as Hurtbox
> 	player_hurt.parried.connect(func(_d: AttackData, _a: Node2D, _p: Vector2): parry_count[0] += 1)
> 	player_hurt.is_parrying = true
> 	combat._start_attack(1)
> 	enemy_box.activate()
> 	combat.hitboxes[0]._physics_process(0.0)
> 	check(parry_count[0] == 1 and not enemy_box.active and combat.hitboxes[0].active,
> 		"parry precedes simultaneous weapon clash")
> 	player_hurt.is_parrying = false
> 	player_hurt.is_invincible = true
> 	check(not player_hurt.receive_hit(AttackData.new(), dummy, player.position), "invincibility rejects damage")
> 	player_hurt.is_invincible = false
> 	enemy_box.queue_free()
> 	for box in combat.hitboxes:
> 		box.deactivate()
>
>
> func _test_enemy_base() -> void:
> 	var enemy := EnemyBase.new()
> 	world.add_child(enemy)
> 	enemy.set_physics_process(false)
> 	var data := AttackData.new()
> 	enemy.on_parried(player)
> 	enemy.take_damage(data, player)
> 	check(enemy.state == EnemyBase.State.STAGGERED and enemy.current_hp == 15,
> 		"enemy base parry staggers and amplifies incoming damage by 50 percent")
> 	enemy.take_damage(data, player)
> 	check(enemy.state == EnemyBase.State.DEAD and enemy.is_queued_for_deletion(), "enemy base dies at zero HP")
>
>
> func _blood_count() -> int:
> 	var count := 0
> 	for node in world.get_children():
> 		if node is GPUParticles2D:
> 			count += 1
> 	return count
> ''', encoding='utf-8', newline='\n')
> Path('docs/combat.md').write_text('''# 两段普攻与测试假人
>
> - 现有 `attack` 输入为 J。每次按下触发一条指令，按住不会自动连击。
> - 使用 `Sprite2D` + `AnimationPlayer` 播放两套 1×5 刀光；默认每帧 0.05 秒。
> - 第一、二帧期间再次按下会被忽略；第二帧结束后可以缓存一条攻击指令。
> - 有预输入时，在第五帧开始的同一时刻启动下一段第一帧；上一段第五帧仍会显示完整一帧。没有预输入时，第五帧期间新按下攻击可立即接下一段。
> - 完整五帧播放结束后，默认还有 0.1 秒可按键续接。超时后从第一段重新开始。两段始终按 1→2→1 循环，无收尾冷却。
> - 在 `player.tscn` 的 `BasicAttack` 节点 Inspector 中调整 `Frame Duration`、`Combo Followup Window` 和 `Attack Data`。这些参数不覆盖在 main 场景的玩家实例上。
> - Hitbox 为文档规定的 72×52，每次挥刀对同一角色只命中一次。下一段开始时旧 Hitbox 停用，只保留旧刀光的最后一帧。空中命中刷新跳跃/冲刺资源并给予 -220 的竖直速度。
> - `common/` 实现 AttackData、Hitbox、Hurtbox；Hitbox 仲裁优先级为弹反、拼刀、受伤。现有项目没有 Events 单例，组件会在将来接入该单例时自动发出文档规定的事件。
> - `EnemyBase` 提供血量、击退、死亡、弹反后 1.2 秒硬直和硬直期间 1.5 倍承伤接口。`DummyEnemy` 继承该基类，固定在 main 左侧地面 (-150, 0)，永不死亡、不执行重力或移动、不会受到击退。
> - 假人默认正面朝右，可在 Inspector 调整 `Facing Right`。正面受击播放贴图第 6–11 帧，背面播放第 1–5 帧；每次受击均从相应起始帧重播，结束保持第 1 帧。`Hit Animation Fps` 可调整反馈速度。
> - 每次命中生成独立红色 `GPUParticles2D` 喷溅，连续命中不会清掉上一次尚未消失的粒子；粒子自动回收。
>
> ## 回归验证
>
> 使用 Godot 4.7.2：
>
> ```powershell
> & 'D:\\SteamLibrary\\steamapps\\common\\Godot Engine\\godot.windows.opt.tools.64.exe' --headless --path . --script res://tests/combat_test.gd
> ```
>
> 验证预输入边界、第五帧重叠、无限循环、续段窗口、可调帧时长、单刀去重、左右判定、假人受击动画重播与静止、粒子回收，以及通用拼刀/弹反仲裁。
> ''', encoding='utf-8', newline='\n')
> print('Added current-transform collision queries, regression checks and tuning documentation.')
> '@ | python -````
>
> </details>
>
> 普攻、判定组件和假人已接入场景，Godot 导入检查通过。接下来会验证第二帧结束时的预输入边界、第五帧重叠，以及连续挥刀对假人的实际命中，确保一刀只命中一次、下一刀又能立即触发反馈。
>
> <details><summary>Ran 2 commands</summary>
>
> - Ran `$combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"`
> - Ran `git status --short; git diff -- player/player.gd player/player.tscn project.godot ui/main.tscn; Get-Content common\hitbox.gd`
>
> </details>
>
> 53 项回归检查已通过，包括连段时序、单刀命中去重、转向后的判定，以及假人的受击重播和静止状态。我会再用实际图形渲染检查刀光重叠与红色 GPU 粒子的显示效果。
>
> <details><summary>Ran a command</summary>
>
> - Ran `@'
> from pathlib import Path
> p = Path('tests/combat_test.gd')
> s = p.read_text(encoding='utf-8')
> s = s.replace('check(attack.current_step == 1, "exported continuation window used")', '''check(attack.current_step == 1, "exported continuation window used")
> 	attack.advance_combat(0.375)
> 	attack.advance_combat(0.17)
> 	attack.request_attack()
> 	check(attack.current_step == 2, "extended window continues step 1 after more than default 0.1 seconds")''')
> needle = '\n\nfunc _test_hits() -> void:'
> s = s.replace(needle, '''
> 	attack = fresh_combat()
> 	attack.request_attack()
> 	attack.advance_combat(0.21)
> 	attack.request_attack()
> 	check(attack.current_step == 2 and attack.sprites[1].frame == 0,
> 		"fresh press during final frame immediately starts next attack")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.combo_followup_window = 0.0
> 	attack.request_attack()
> 	attack.advance_combat(0.25)
> 	attack.request_attack()
> 	check(attack.current_step == 1, "zero continuation window resets combo after animation")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	Input.action_press("attack")
> 	attack._physics_process(0.0)
> 	Input.action_release("attack")
> 	check(attack.current_step == 1 and attack.is_attacking, "configured attack action reaches combat controller")
> 	attack.get_parent().queue_free()
> ''' + needle)
> p.write_text(s, encoding='utf-8', newline='\n')
> Path('.godot/combat_preview.gd').write_text('''extends SceneTree
>
> func _initialize() -> void:
> 	call_deferred("run")
>
> func run() -> void:
> 	var world := load("res://ui/main.tscn").instantiate() as Node2D
> 	root.add_child(world)
> 	current_scene = world
> 	var player := world.get_node("Player") as CharacterBody2D
> 	var combat := player.get_node("BasicAttack") as BasicAttack
> 	var dummy := world.get_node("DummyEnemy") as DummyEnemy
> 	player.set_physics_process(false)
> 	combat.set_physics_process(false)
> 	for hitbox in combat.hitboxes:
> 		hitbox.set_physics_process(false)
> 	player.position = Vector2(-100, 0)
> 	player.get_node("Sprite").flip_h = false
> 	await physics_frame
> 	await physics_frame
> 	combat.request_attack()
> 	combat.advance_combat(0.1)
> 	combat.request_attack()
> 	combat.advance_combat(0.1)
> 	combat.hitboxes[1]._physics_process(0.0)
> 	dummy.animation_player.set_process_internal(false)
> 	dummy.animation_player.set_physics_process_internal(false)
> 	await RenderingServer.frame_post_draw
> 	root.get_texture().get_image().save_png("res://.godot/combat_overlap.png")
> 	combat.advance_combat(0.1)
> 	combat.hitboxes[1]._physics_process(0.0)
> 	dummy.take_damage(AttackData.new(), player)
> 	await create_timer(0.04).timeout
> 	await RenderingServer.frame_post_draw
> 	root.get_texture().get_image().save_png("res://.godot/combat_blood.png")
> 	print("COMBAT PREVIEW: rendered overlapping slash frames and GPU blood")
> 	world.queue_free()
> 	await process_frame
> 	quit()
> ''', encoding='utf-8', newline='\n')
> print('Prepared graphical preview and four additional timing/input edge checks.')
> '@ | python -
> $combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://.godot/combat_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'Preview exceeded 45 seconds' }; Get-Content .godot\combat_preview.log; Write-Output "Godot exit code: $($combatPreview.ExitCode)"`
>
> </details>
>
> Viewed 2 images
>
> <details><summary>Ran 2 commands</summary>
>
> - Ran `$combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"`
> - Ran `@'
> from pathlib import Path
> p=Path('tests/combat_test.gd')
> s=p.read_text(encoding='utf-8')
> s=s.replace('\t_test_combo()\n', '\t_test_combo()\n\tawait _test_input_action()\n', 1)
> s=s.replace('''
> 	attack = fresh_combat()
> 	Input.action_press("attack")
> 	attack._physics_process(0.0)
> 	Input.action_release("attack")
> 	check(attack.current_step == 1 and attack.is_attacking, "configured attack action reaches combat controller")
> 	attack.get_parent().queue_free()
> ''', '''
>
> func _test_input_action() -> void:
> 	var attack := fresh_combat()
> 	attack.set_physics_process(true)
> 	Input.action_press("attack")
> 	# Input action injection must pass through a real engine physics tick, since
> 	# Godot stamps just_pressed for the next physics frame outside node updates.
> 	await physics_frame
> 	await physics_frame
> 	await process_frame
> 	Input.action_release("attack")
> 	check(attack.current_step == 1 and attack.is_attacking, "configured attack action reaches combat controller")
> 	attack.get_parent().queue_free()
> ''')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('.godot/combat_preview.gd')
> s=p.read_text(encoding='utf-8').replace('\tawait create_timer(0.04).timeout', '\tcombat.advance_combat(0.2)\n\tawait create_timer(0.1).timeout')
> p.write_text(s,encoding='utf-8',newline='\n')
> '@ | python -
> $combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"
> $combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://.godot/combat_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'Preview exceeded 45 seconds' }; Get-Content .godot\combat_preview.log; Write-Output "Preview exit code: $($combatPreview.ExitCode)"`
>
> </details>
>
> Viewed an image
>
> <details><summary>Ran a command</summary>
>
> - Ran `git diff --check; rg --files common enemies tests; Get-Content .godot\combat_test.log; git status --short`
>
> </details>
</details>

已完成并接入 `main.tscn`：

- 两段普攻使用 `AnimationPlayer + Sprite2D`，支持第二帧结束后的预输入，在第五帧开始时衔接下一段，可无限循环。
- 完成通用 `AttackData`、`Hitbox`、`Hurtbox` 和敌人基类。
- 左侧地面添加假人，支持正反面受击动画、连续命中重播、红色 GPU 粒子；不会移动、击退或死亡。

在 `player.tscn → BasicAttack` 的 Inspector 中可调整 `Combo Followup Window`（默认 **0.1 秒**）和 `Frame Duration`。

Godot 4.7.2 下 **57 项检查全部通过**，并验证了实际刀光与粒子渲染。详细说明见 [combat.md](./docs/combat.md)。

> 像素刀光的表现力并不如我所料的完美，而且目前的刀光相较于人的比例较小，因此我希望修改刀光的表现形式。目前仍然仅需要实现两段普攻，主要修改刀光特效，采用顶点着色器+特效/噪声图的形式绘制刀光，加入泛光（Bloom）与命中时的闪光反馈，命中时除了地方的血液特效，也加上刀光本身命中时迸发的粒子，粒子可以尽量加多点，同样具有泛光特效

<details><summary>8 previous messages</summary>

> 我会先检查现有刀光和渲染设置，再改成更大的弧形刀光，用顶点着色器和噪声纹理控制形变与消散，并加入泛光、命中闪光和更密集的发光粒子。
>
> <details><summary>Ran 3 commands, searched the web</summary>
>
> - Ran `rg --files -g AGENTS.md -g 'docs/**' -g 'assets/**' -g '*shader*' -g 'tests/**'; git status --short; Get-Content docs\combat.md`
>
> - Ran `Get-Content player\basic_attack.gd,player\basic_attack.tscn,common\hitbox.gd,common\blood_splatter.tscn,enemies\dummy_enemy.gd,ui\main.tscn,project.godot`
>
> Searched the web for `site.docs.godotengine.org stable 2D glow HDR 2D WorldEnvironment glow_enabled Forward+ ...`
>
> - Ran `Get-Content tests\combat_test.gd; Get-Content player\player.tscn; Get-Content common\blood_splatter.gd`
>
> </details>
>
> 现有项目使用 Forward+，可以用 HDR 2D 和环境 Glow 实现泛光。我会把刀光做成约两倍角色高度的弧形光带，两段分别向上、向下挥出，加入白色刀锋、蓝青色拖尾和噪声消散。
>
> 命中时会短暂提亮刀光、闪白目标，并从命中点爆出约 192 个发光火花与光屑；原来的红色血液粒子继续保留。两段普攻的输入与衔接时序保持现有规则。
>
> <details><summary>Ran 5 commands</summary>
>
> - Ran `Get-Content enemies\enemy_base.gd,enemies\dummy_enemy.tscn; Get-Content .godot\combat_preview.gd -ErrorAction SilentlyContinue`
> - Ran `@'
> from pathlib import Path
> files = {}
> files['assets/shaders/slash.gdshader'] = '''shader_type canvas_item;
> render_mode unshaded, blend_add;
>
> uniform sampler2D noise_texture : repeat_enable, filter_linear;
> uniform sampler2D blade_mask : filter_linear;
> uniform float phase : hint_range(0.0, 1.0) = 0.0;
> uniform float radius = 92.0;
> uniform float thickness = 26.0;
> uniform float arc_angle = 2.7;
> uniform float swing_direction = 1.0;
> uniform vec4 edge_color : source_color = vec4(0.1, 0.65, 1.0, 1.0);
> uniform float energy = 3.2;
> uniform float hit_flash = 0.0;
>
> void vertex() {
> 	// Deform a subdivided UV strip into a tapered, sweeping crescent on the GPU.
> 	float taper = pow(max(sin(UV.x * 3.14159265), 0.0), 0.6);
> 	float angle = ((UV.x - 0.5) * arc_angle + (phase - 0.5) * 1.1) * swing_direction;
> 	float distortion = texture(noise_texture, vec2(UV.x * 1.5 - phase * 0.3, UV.y * 0.2)).r;
> 	float width = thickness * taper * (0.75 + 0.25 * sin(phase * 3.14159265));
> 	float r = radius * (0.88 + 0.12 * sin(phase * 3.14159265));
> 	r += (UV.y - 0.5) * width + (distortion - 0.5) * 3.5 * taper;
> 	VERTEX = vec2(cos(angle) * r, sin(angle) * r * 0.76);
> }
>
> void fragment() {
> 	float noise = texture(noise_texture, vec2(UV.x * 3.2 - phase * 1.8, UV.y * 0.6)).r;
> 	float detail = texture(noise_texture, vec2(UV.x * 7.0 + phase, UV.y * 2.0)).r;
> 	float mask = texture(blade_mask, vec2(UV.x, UV.y)).r;
> 	float tips = smoothstep(0.0, 0.08, UV.x) * (1.0 - smoothstep(0.9, 1.0, UV.x));
> 	float dissolve = smoothstep(0.45, 1.0, phase);
> 	float erosion = smoothstep(dissolve * 0.78 - 0.12, dissolve * 0.78 + 0.14, noise);
> 	float life = smoothstep(0.0, 0.055, phase) * (1.0 - smoothstep(0.62, 1.0, phase));
> 	float core = exp(-pow((UV.y - 0.74) * 17.0, 2.0));
> 	float fibers = 0.65 + 0.35 * detail;
> 	float alpha = tips * life * erosion * max(mask * fibers, core);
> 	vec3 color = mix(edge_color.rgb, vec3(0.82, 0.96, 1.0), core);
> 	color = mix(color, vec3(1.0), hit_flash * 0.8);
> 	COLOR = vec4(color * energy * (1.0 + hit_flash * 1.7), alpha * edge_color.a);
> }
> '''
> files['assets/vfx/slash_noise.tres'] = '''[gd_resource type="NoiseTexture2D" load_steps=2 format=3]
>
> [sub_resource type="FastNoiseLite" id="Noise"]
> seed = 317
> noise_type = 3
> frequency = 0.045
> fractal_octaves = 3
>
> [resource]
> width = 256
> height = 128
> seamless = true
> normalize = true
> noise = SubResource("Noise")
> '''
> files['assets/vfx/slash_mask.tres'] = '''[gd_resource type="GradientTexture2D" load_steps=2 format=3]
>
> [sub_resource type="Gradient" id="Gradient"]
> offsets = PackedFloat32Array(0, 0.18, 0.48, 0.72, 0.86, 1)
> colors = PackedColorArray(0, 0, 0, 1, 0.08, 0.08, 0.08, 1, 0.5, 0.5, 0.5, 1, 1, 1, 1, 1, 0.6, 0.6, 0.6, 1, 0, 0, 0, 1)
>
> [resource]
> gradient = SubResource("Gradient")
> width = 256
> height = 64
> fill_from = Vector2(0, 0)
> fill_to = Vector2(0, 1)
> '''
> files['player/slash_visual.gd'] = '''class_name SlashVisual
> extends MeshInstance2D
>
> const SLASH_SHADER := preload("res://assets/shaders/slash.gdshader")
> const NOISE := preload("res://assets/vfx/slash_noise.tres")
> const MASK := preload("res://assets/vfx/slash_mask.tres")
>
> ## AnimationPlayer drives normalized time; combat still uses five timing beats.
> @export_range(0.0, 1.0) var phase: float = 0.0:
> 	set(value):
> 		phase = value
> 		if material != null:
> 			(material as ShaderMaterial).set_shader_parameter("phase", phase)
> var hit_flash: float = 0.0
>
>
> func _ready() -> void:
> 	material = ShaderMaterial.new()
> 	(material as ShaderMaterial).shader = SLASH_SHADER
> 	(material as ShaderMaterial).set_shader_parameter("noise_texture", NOISE)
> 	(material as ShaderMaterial).set_shader_parameter("blade_mask", MASK)
> 	_build_mesh()
>
>
> func configure(radius: float, width: float, arc_degrees: float, direction: float,
> 		tint: Color, glow_energy: float) -> void:
> 	var shader_material := material as ShaderMaterial
> 	shader_material.set_shader_parameter("radius", radius)
> 	shader_material.set_shader_parameter("thickness", width)
> 	shader_material.set_shader_parameter("arc_angle", deg_to_rad(arc_degrees))
> 	shader_material.set_shader_parameter("swing_direction", direction)
> 	shader_material.set_shader_parameter("edge_color", tint)
> 	shader_material.set_shader_parameter("energy", glow_energy)
> 	# Shader-deformed vertices must stay inside the CPU mesh bounds for culling.
> 	scale = Vector2.ONE * radius / 92.0
> 	shader_material.set_shader_parameter("radius", 92.0)
> 	shader_material.set_shader_parameter("thickness", width * 92.0 / radius)
> 	hit_flash = 0.0
> 	shader_material.set_shader_parameter("hit_flash", 0.0)
>
>
> func flash_hit() -> void:
> 	hit_flash = 1.0
> 	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)
>
>
> func advance_feedback(delta: float) -> void:
> 	hit_flash = maxf(0.0, hit_flash - delta / 0.085)
> 	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)
>
>
> func _build_mesh() -> void:
> 	const SEGMENTS := 80
> 	const ROWS := 4
> 	var vertices := PackedVector2Array()
> 	var uvs := PackedVector2Array()
> 	var indices := PackedInt32Array()
> 	for x in range(SEGMENTS + 1):
> 		for y in range(ROWS + 1):
> 			var uv := Vector2(float(x) / SEGMENTS, float(y) / ROWS)
> 			uvs.append(uv)
> 			vertices.append((uv * 2.0 - Vector2.ONE) * 145.0)
> 	for x in range(SEGMENTS):
> 		for y in range(ROWS):
> 			var a := x * (ROWS + 1) + y
> 			var b := a + ROWS + 1
> 			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
> 	var arrays := []
> 	arrays.resize(Mesh.ARRAY_MAX)
> 	arrays[Mesh.ARRAY_VERTEX] = vertices
> 	arrays[Mesh.ARRAY_TEX_UV] = uvs
> 	arrays[Mesh.ARRAY_INDEX] = indices
> 	var ribbon := ArrayMesh.new()
> 	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
> 	mesh = ribbon
> '''
> files['assets/shaders/impact_spark.gdshader'] = '''shader_type canvas_item;
> render_mode unshaded, blend_add;
> uniform float energy = 5.0;
> void fragment() {
> 	vec2 q = UV * 2.0 - 1.0;
> 	float shape = pow(max(0.0, 1.0 - dot(q, q)), 1.4);
> 	COLOR = vec4(COLOR.rgb * energy, COLOR.a * shape);
> }
> '''
> files['assets/shaders/impact_flash.gdshader'] = '''shader_type canvas_item;
> render_mode unshaded, blend_add;
> uniform float phase : hint_range(0.0, 1.0) = 0.0;
> uniform float energy = 6.0;
> void vertex() {
> 	VERTEX *= 0.7 + phase * 0.6;
> }
> void fragment() {
> 	vec2 p = (UV * 2.0 - 1.0);
> 	float disk = exp(-dot(p, p) * 65.0);
> 	float cross = exp(-abs(p.x) * 95.0) * (1.0 - smoothstep(0.05, 0.95, abs(p.y)));
> 	cross += exp(-abs(p.y) * 95.0) * (1.0 - smoothstep(0.05, 0.95, abs(p.x)));
> 	float halo = exp(-dot(p, p) * 10.0) * 0.16;
> 	float fade = pow(1.0 - phase, 2.0);
> 	COLOR = vec4(vec3(0.7, 0.9, 1.0) * energy, clamp(disk + cross + halo, 0.0, 1.0) * fade);
> }
> '''
> files['assets/shaders/hit_flash.gdshader'] = '''shader_type canvas_item;
> render_mode unshaded;
> uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
> void fragment() {
> 	vec4 texel = texture(TEXTURE, UV);
> 	COLOR = vec4(mix(texel.rgb * COLOR.rgb, vec3(2.3), flash_amount), texel.a * COLOR.a);
> }
> '''
> files['common/attack_impact.gd'] = '''class_name AttackImpact
> extends Node2D
>
> @export_range(32, 512, 16) var particle_count: int = 192
> @export_range(1.0, 10.0, 0.1) var glow_energy: float = 5.0
> var direction := Vector2.RIGHT
> var _elapsed: float = 0.0
>
> @onready var sparks: GPUParticles2D = $Sparks
> @onready var motes: GPUParticles2D = $Motes
> @onready var flash: Sprite2D = $Flash
>
>
> func _ready() -> void:
> 	sparks.amount = maxi(1, roundi(particle_count * 0.7))
> 	motes.amount = maxi(1, particle_count - sparks.amount)
> 	for emitter in [sparks, motes]:
> 		var particles := emitter as GPUParticles2D
> 		var process_material := particles.process_material.duplicate() as ParticleProcessMaterial
> 		process_material.direction = Vector3(direction.x, direction.y, 0.0)
> 		particles.process_material = process_material
> 		particles.material = particles.material.duplicate()
> 		(particles.material as ShaderMaterial).set_shader_parameter("energy", glow_energy)
> 		particles.restart()
> 	flash.material = flash.material.duplicate()
> 	(flash.material as ShaderMaterial).set_shader_parameter("energy", glow_energy + 1.0)
> 	flash.rotation = direction.angle() + 0.3
> 	# Explicit lifetime also releases GPU effects on the headless renderer.
> 	get_tree().create_timer(0.75).timeout.connect(queue_free)
>
>
> func _process(delta: float) -> void:
> 	_elapsed += delta
> 	flash.visible = _elapsed < 0.11
> 	(flash.material as ShaderMaterial).set_shader_parameter("phase", minf(1.0, _elapsed / 0.11))
> '''
> files['common/attack_impact.tscn'] = '''[gd_scene format=3]
>
> [ext_resource type="Script" path="res://common/attack_impact.gd" id="1"]
> [ext_resource type="Shader" path="res://assets/shaders/impact_spark.gdshader" id="2"]
> [ext_resource type="Shader" path="res://assets/shaders/impact_flash.gdshader" id="3"]
>
> [sub_resource type="ShaderMaterial" id="SparkShader"]
> shader = ExtResource("2")
>
> [sub_resource type="ShaderMaterial" id="FlashShader"]
> shader = ExtResource("3")
>
> [sub_resource type="Gradient" id="White"]
> colors = PackedColorArray(1, 1, 1, 1, 1, 1, 1, 1)
>
> [sub_resource type="GradientTexture2D" id="SparkTexture"]
> gradient = SubResource("White")
> width = 4
> height = 24
>
> [sub_resource type="GradientTexture2D" id="MoteTexture"]
> gradient = SubResource("White")
> width = 10
> height = 10
>
> [sub_resource type="GradientTexture2D" id="FlashTexture"]
> gradient = SubResource("White")
> width = 104
> height = 104
>
> [sub_resource type="Gradient" id="SparkColor"]
> offsets = PackedFloat32Array(0, 0.2, 0.7, 1)
> colors = PackedColorArray(0.85, 0.97, 1, 1, 0.2, 0.75, 1, 1, 0.05, 0.28, 0.95, 0.7, 0.02, 0.12, 0.7, 0)
>
> [sub_resource type="GradientTexture1D" id="SparkRamp"]
> gradient = SubResource("SparkColor")
>
> [sub_resource type="Curve" id="Shrink"]
> _data = [Vector2(0, 1), 0.0, 0.0, 0, 0, Vector2(1, 0), 0.0, 0.0, 0, 0]
>
> [sub_resource type="CurveTexture" id="ShrinkTexture"]
> curve = SubResource("Shrink")
>
> [sub_resource type="ParticleProcessMaterial" id="SparkProcess"]
> particle_flag_disable_z = true
> particle_flag_align_y = true
> emission_shape = 1
> emission_sphere_radius = 4.0
> direction = Vector3(1, -0.2, 0)
> spread = 105.0
> gravity = Vector3(0, 200, 0)
> initial_velocity_min = 150.0
> initial_velocity_max = 410.0
> damping_min = 130.0
> damping_max = 220.0
> scale_min = 0.35
> scale_max = 0.95
> scale_curve = SubResource("ShrinkTexture")
> color_ramp = SubResource("SparkRamp")
>
> [sub_resource type="ParticleProcessMaterial" id="MoteProcess"]
> particle_flag_disable_z = true
> emission_shape = 1
> emission_sphere_radius = 6.0
> direction = Vector3(1, -0.2, 0)
> spread = 180.0
> gravity = Vector3(0, -25, 0)
> initial_velocity_min = 35.0
> initial_velocity_max = 160.0
> damping_min = 60.0
> damping_max = 110.0
> scale_min = 0.2
> scale_max = 0.7
> scale_curve = SubResource("ShrinkTexture")
> color_ramp = SubResource("SparkRamp")
>
> [node name="AttackImpact" type="Node2D" groups=["attack_impacts"]]
> z_index = 8
> script = ExtResource("1")
>
> [node name="Sparks" type="GPUParticles2D" parent="."]
> material = SubResource("SparkShader")
> texture_filter = 2
> emitting = false
> amount = 134
> process_material = SubResource("SparkProcess")
> texture = SubResource("SparkTexture")
> lifetime = 0.36
> one_shot = true
> explosiveness = 1.0
> randomness = 0.5
> local_coords = false
> visibility_rect = Rect2(-240, -240, 480, 480)
>
> [node name="Motes" type="GPUParticles2D" parent="."]
> material = SubResource("SparkShader")
> texture_filter = 2
> emitting = false
> amount = 58
> process_material = SubResource("MoteProcess")
> texture = SubResource("MoteTexture")
> lifetime = 0.55
> one_shot = true
> explosiveness = 1.0
> randomness = 0.5
> local_coords = false
> visibility_rect = Rect2(-240, -240, 480, 480)
>
> [node name="Flash" type="Sprite2D" parent="."]
> material = SubResource("FlashShader")
> texture_filter = 2
> texture = SubResource("FlashTexture")
> '''
> # The five original timing beats now drive a continuous vertex animation.
> files['player/basic_attack.tscn'] = '''[gd_scene format=3]
>
> [ext_resource type="Script" path="res://player/basic_attack.gd" id="1"]
> [ext_resource type="Script" path="res://common/hitbox.gd" id="2"]
> [ext_resource type="Script" path="res://common/attack_data.gd" id="3"]
> [ext_resource type="Script" path="res://player/slash_visual.gd" id="4"]
>
> [sub_resource type="Resource" id="AttackData_basic"]
> script = ExtResource("3")
>
> [sub_resource type="RectangleShape2D" id="Shape_slash"]
> size = Vector2(72, 52)
>
> [sub_resource type="Animation" id="Animation_slash"]
> resource_name = "slash"
> length = 0.25
> step = 0.05
> tracks/0/type = "value"
> tracks/0/path = NodePath("Visual:phase")
> tracks/0/interp = 1
> tracks/0/update = 0
> tracks/0/keys = {"times": PackedFloat32Array(0, 0.25), "transitions": PackedFloat32Array(1, 1), "update": 0, "values": [0.0, 1.0]}
>
> [sub_resource type="AnimationLibrary" id="Library_slash"]
> _data = {&"slash": SubResource("Animation_slash")}
>
> [node name="BasicAttack" type="Node2D"]
> script = ExtResource("1")
> attack_data = SubResource("AttackData_basic")
>
> [node name="SlashA" type="Node2D" parent="."]
>
> [node name="Visual" type="MeshInstance2D" parent="SlashA"]
> visible = false
> z_index = 3
> position = Vector2(-8, -34)
> script = ExtResource("4")
>
> [node name="AnimationPlayer" type="AnimationPlayer" parent="SlashA"]
> callback_mode_process = 2
> libraries = {&"": SubResource("Library_slash")}
>
> [node name="Hitbox" type="Area2D" parent="SlashA"]
> position = Vector2(38, -30)
> collision_layer = 8
> collision_mask = 80
> monitoring = false
> script = ExtResource("2")
>
> [node name="CollisionShape2D" type="CollisionShape2D" parent="SlashA/Hitbox"]
> shape = SubResource("Shape_slash")
>
> [node name="SlashB" type="Node2D" parent="."]
>
> [node name="Visual" type="MeshInstance2D" parent="SlashB"]
> visible = false
> z_index = 3
> position = Vector2(-8, -34)
> script = ExtResource("4")
>
> [node name="AnimationPlayer" type="AnimationPlayer" parent="SlashB"]
> callback_mode_process = 2
> libraries = {&"": SubResource("Library_slash")}
>
> [node name="Hitbox" type="Area2D" parent="SlashB"]
> position = Vector2(38, -30)
> collision_layer = 8
> collision_mask = 80
> monitoring = false
> script = ExtResource("2")
>
> [node name="CollisionShape2D" type="CollisionShape2D" parent="SlashB/Hitbox"]
> shape = SubResource("Shape_slash")
> '''
> for name, content in files.items():
>     p = Path(name)
>     p.parent.mkdir(parents=True, exist_ok=True)
>     p.write_text(content, encoding='utf-8', newline='\n')
>
> p = Path('player/basic_attack.gd')
> s = p.read_text(encoding='utf-8')
> s = s.replace('signal attack_started', 'const IMPACT_SCENE := preload("res://common/attack_impact.tscn")\n\nsignal attack_started', 1)
> s = s.replace('var current_step: int = 0', '''@export_group("Slash Appearance")
> ## Blade radius in world pixels; the visible arc is about twice the actor height.
> @export_range(48.0, 160.0, 1.0) var slash_radius: float = 92.0
> @export_range(8.0, 48.0, 1.0) var slash_thickness: float = 26.0
> @export_range(90.0, 190.0, 1.0) var slash_arc_degrees: float = 155.0
> @export_color_no_alpha var slash_color: Color = Color(0.1, 0.65, 1.0)
> @export_range(1.0, 8.0, 0.1) var slash_glow_energy: float = 3.2
> @export_group("Hit Feedback")
> @export_range(32, 512, 16) var impact_particle_count: int = 192
> @export_range(1.0, 10.0, 0.1) var impact_glow_energy: float = 5.0
>
> var current_step: int = 0''')
> s = s.replace('@onready var sprites: Array[Sprite2D] = [$SlashA/Sprite2D, $SlashB/Sprite2D]', '@onready var visuals: Array[SlashVisual] = [$SlashA/Visual, $SlashB/Visual]')
> s = s.replace('\tsprites[i].show()', '''	visuals[i].configure(slash_radius, slash_thickness, slash_arc_degrees,
> 		-1.0 if step == 1 else 1.0, slash_color, slash_glow_energy)
> 	visuals[i].show()''')
> s = s.replace('\t\tanimations[i].advance(minf(delta, _visual_time_left[i]))', '\t\tvisuals[i].advance_feedback(delta)\n\t\tanimations[i].advance(minf(delta, _visual_time_left[i]))')
> s = s.replace('sprites[i].hide()', 'visuals[i].hide()')
> s = s.replace('func _on_hit_confirmed(data: AttackData, _target: Node2D, _hit_pos: Vector2) -> void:\n', '''func _on_hit_confirmed(data: AttackData, _target: Node2D, hit_pos: Vector2) -> void:
> 	visuals[current_step - 1].flash_hit()
> 	var impact := IMPACT_SCENE.instantiate() as AttackImpact
> 	impact.particle_count = impact_particle_count
> 	impact.glow_energy = impact_glow_energy
> 	var forward := 1.0 if slashes[current_step - 1].scale.x > 0.0 else -1.0
> 	impact.direction = Vector2(forward, -0.2).normalized()
> 	# Add to the world, so sparks don't follow the player during a dash.
> 	get_tree().current_scene.add_child(impact)
> 	impact.global_position = hit_pos
> ''')
> p.write_text(s, encoding='utf-8', newline='\n')
>
> p = Path('enemies/enemy_base.gd')
> s = p.read_text(encoding='utf-8')
> s = s.replace('signal hit_received', 'const HIT_FLASH_SHADER := preload("res://assets/shaders/hit_flash.gdshader")\n\nsignal hit_received', 1)
> s = s.replace('@export var hurtbox: Hurtbox', '@export var hurtbox: Hurtbox\n@export var hit_flash_sprite: Sprite2D\n\nvar _flash_tween: Tween')
> s = s.replace('\tcurrent_hp = max_hp', '''	if hit_flash_sprite != null:
> 		var flash_material := ShaderMaterial.new()
> 		flash_material.shader = HIT_FLASH_SHADER
> 		hit_flash_sprite.material = flash_material
> 	current_hp = max_hp''', 1)
> s = s.replace('\thit_received.emit(attack_data, attacker)', '\tflash_hit()\n\thit_received.emit(attack_data, attacker)', 1)
> s += '''
>
> func flash_hit() -> void:
> 	if hit_flash_sprite == null:
> 		return
> 	if _flash_tween != null and _flash_tween.is_valid():
> 		_flash_tween.kill()
> 	var flash_material := hit_flash_sprite.material as ShaderMaterial
> 	flash_material.set_shader_parameter("flash_amount", 1.0)
> 	_flash_tween = create_tween()
> 	_flash_tween.tween_property(flash_material, "shader_parameter/flash_amount", 0.0, 0.085)
> '''
> p.write_text(s, encoding='utf-8', newline='\n')
> p = Path('enemies/dummy_enemy.gd')
> s = p.read_text(encoding='utf-8').replace('\t_spawn_blood(side)', '\tflash_hit()\n\t_spawn_blood(side)')
> p.write_text(s, encoding='utf-8', newline='\n')
> p = Path('enemies/dummy_enemy.tscn')
> s = p.read_text(encoding='utf-8').replace('node_paths=PackedStringArray("hurtbox")', 'node_paths=PackedStringArray("hurtbox", "hit_flash_sprite")')
> s = s.replace('hurtbox = NodePath("Hurtbox")', 'hurtbox = NodePath("Hurtbox")\nhit_flash_sprite = NodePath("Sprite2D")')
> p.write_text(s, encoding='utf-8', newline='\n')
>
> p = Path('project.godot')
> s = p.read_text(encoding='utf-8').replace('[rendering]\n', '[rendering]\n\nviewport/hdr_2d=true\n')
> p.write_text(s, encoding='utf-8', newline='\n')
> p = Path('ui/main.tscn')
> s = p.read_text(encoding='utf-8')
> s = s.replace('[sub_resource type="WorldBoundaryShape2D"', '''[sub_resource type="Environment" id="Environment_combat"]
> background_mode = 3
> glow_enabled = true
> glow_normalized = true
> glow_intensity = 0.9
> glow_strength = 1.15
> glow_bloom = 0.08
> glow_blend_mode = 0
> glow_hdr_threshold = 1.2
> glow_hdr_scale = 2.0
>
> [sub_resource type="WorldBoundaryShape2D"''', 1)
> s += '''
> [node name="WorldEnvironment" type="WorldEnvironment" parent="."]
> environment = SubResource("Environment_combat")
> '''
> p.write_text(s, encoding='utf-8', newline='\n')
> print('Added vertex-deformed noise slash, HDR bloom, hit flash and 192-particle impact bursts.')
> '@ | python -`
> - Ran `$godotCheck = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--editor','--import','--quit','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_import.log' -WindowStyle Hidden -PassThru -Wait; Get-Content .godot\combat_import.log; Write-Output "Godot exit code: $($godotCheck.ExitCode)"`
> - Ran `Get-Content player\basic_attack.gd; git diff --check`
> - Ran `@'
> from pathlib import Path
> p = Path('tests/combat_test.gd')
> s = p.read_text(encoding='utf-8').replace('attack.sprites', 'attack.visuals')
> for i in [0, 1]:
>     s = s.replace(f'attack.visuals[{i}].frame == 0', f'is_zero_approx(attack.visuals[{i}].phase)')
>     s = s.replace(f'attack.visuals[{i}].frame == 4', f'is_equal_approx(attack.visuals[{i}].phase, 0.8)')
> s = s.replace('await create_timer(0.65).timeout', 'await create_timer(0.85).timeout')
> s = s.replace('check(_blood_count() == 0, "particle bursts clean up")', 'check(_blood_count() == 0, "blood bursts clean up")\n\tcheck(get_nodes_in_group("attack_impacts").is_empty(), "all independent impact bursts clean up")')
> s = s.replace('\t_test_combo()\n', '''	check(root.use_hdr_2d, "HDR 2D rendering enabled")
> 	var environment := world.get_node("WorldEnvironment").environment as Environment
> 	check(environment.glow_enabled and environment.glow_hdr_threshold > 1.0,
> 		"bloom enabled for HDR effects")
> 	check(combat.visuals[0].material != combat.visuals[1].material, "combo slashes have independent shader state")
> 	_test_combo()
> ''')
> s = s.replace('\tcheck(_blood_count() == 1, "hit spawns GPU blood burst")', '''	check(_blood_count() == 1, "hit spawns GPU blood burst")
> 	var impacts := get_nodes_in_group("attack_impacts")
> 	check(impacts.size() == 1, "confirmed hit spawns one independent luminous impact")
> 	var impact := impacts[0] as AttackImpact
> 	check(impact.sparks.amount + impact.motes.amount == combat.impact_particle_count,
> 		"impact uses configured dense GPU particle count")
> 	check(impact.sparks.emitting and impact.motes.emitting, "both GPU emitters start on hit")
> 	check(combat.visuals[0].hit_flash == 1.0, "slash flashes on confirmed hit")
> 	check((dummy.sprite.material as ShaderMaterial).get_shader_parameter("flash_amount") == 1.0,
> 		"enemy flashes white on hit")
> 	check(impact.get_parent() == world and impact.global_position == dummy.hurtbox.global_position,
> 		"impact stays in world space at actual contact")
> 	check((impact.sparks.material as ShaderMaterial).get_shader_parameter("energy") > 1.0,
> 		"particle material emits HDR energy for bloom")''')
> s = s.replace('\tcheck(_blood_count() == 2, "consecutive hits preserve separate particle bursts")', '''	check(_blood_count() == 2, "consecutive hits preserve separate particle bursts")
> 	check(get_nodes_in_group("attack_impacts").size() == 2, "combo impacts overlap without clearing old sparks")
> 	check(combat.visuals[0].hit_flash == 0.0 and combat.visuals[1].hit_flash == 1.0,
> 		"hit flash state stays independent across combo steps")''')
> p.write_text(s, encoding='utf-8', newline='\n')
>
> Path('tests/combat_vfx_preview.gd').write_text('''extends SceneTree
>
> # Run with the project renderer, without --headless. PNGs go into .godot/vfx_previews.
> var world: Node2D
> var player: CharacterBody2D
> var combat: BasicAttack
> var dummy: DummyEnemy
> var output_dir := "res://.godot/vfx_previews"
>
> func _initialize() -> void:
> 	call_deferred("_run")
>
> func _run() -> void:
> 	DirAccess.make_dir_recursive_absolute(output_dir)
> 	world = load("res://ui/main.tscn").instantiate() as Node2D
> 	root.add_child(world)
> 	current_scene = world
> 	player = world.get_node("Player") as CharacterBody2D
> 	combat = player.get_node("BasicAttack") as BasicAttack
> 	dummy = world.get_node("DummyEnemy") as DummyEnemy
> 	player.set_physics_process(false)
> 	combat.set_physics_process(false)
> 	for hitbox in combat.hitboxes:
> 		hitbox.set_physics_process(false)
> 	player.position = Vector2(-100, 0)
> 	player.get_node("Sprite").flip_h = false
> 	# Give asynchronous NoiseTexture2D generation and shaders time to initialize.
> 	await create_timer(0.5).timeout
> 	for step in [1, 2]:
> 		combat._start_attack(step)
> 		combat.advance_combat(0.105)
> 		await _capture("slash_%d" % step)
> 		combat.advance_combat(0.15)
> 	# Actual hit triggers blood, target flash, slash flash, star and both emitters.
> 	combat._start_attack(1)
> 	combat.advance_combat(0.08)
> 	combat.hitboxes[0]._physics_process(0.0)
> 	await _capture("impact_start")
> 	await create_timer(0.065).timeout
> 	combat.advance_combat(0.065)
> 	await _capture("impact_particles")
> 	var environment := world.get_node("WorldEnvironment").environment as Environment
> 	environment.glow_enabled = false
> 	await _capture("impact_without_bloom")
> 	environment.glow_enabled = true
> 	combat.advance_combat(0.2)
> 	await create_timer(0.8).timeout
> 	player.position = Vector2(-200, 0)
> 	player.get_node("Sprite").flip_h = true
> 	await physics_frame
> 	await physics_frame
> 	combat._start_attack(2)
> 	combat.advance_combat(0.11)
> 	combat.hitboxes[1]._physics_process(0.0)
> 	await create_timer(0.04).timeout
> 	await _capture("impact_mirrored")
> 	combat.advance_combat(0.3)
> 	await create_timer(0.85).timeout
> 	await _capture("effects_cleaned_up")
> 	print("VFX PREVIEW: rendered both swings, HDR bloom, hit flash, particles and mirrored hit")
> 	world.queue_free()
> 	await process_frame
> 	quit()
>
> func _capture(label: String) -> void:
> 	await RenderingServer.frame_post_draw
> 	var image := root.get_texture().get_image()
> 	image.save_png(output_dir.path_join(label + ".png"))
> ''', encoding='utf-8', newline='\n')
> print('Updated combo regression checks for continuous shader animation and impact feedback.')
> '@ | python -
> $combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"
> $combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_vfx_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\vfx_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'VFX preview exceeded 45 seconds' }; Get-Content .godot\vfx_preview.log; Write-Output "Preview exit code: $($combatPreview.ExitCode)"`
>
> </details>
>
> Viewed 6 images
>
> 新刀光已经完成实机渲染，尺寸明显增大，白色刀锋和蓝青色光晕也已显示；命中时能看到密集火花、光屑和目标闪白。
>
> 我正在做最后的回归检查。旧测试中有一项仍按离散贴图帧判断剩余时间，需要改为检查连续着色器动画的进度；目前检查的连段切换边界仍符合原来的时序。
>
> <details><summary>Ran 2 commands</summary>
>
> - Ran ````@'
> from pathlib import Path
> p=Path('tests/combat_test.gd')
> s=p.read_text(encoding='utf-8').replace('''check(attack.current_step == 2 and is_zero_approx(attack.visuals[1].phase),
> 		"large tick carries residual time into the next swing")''', '''check(attack.current_step == 2 and is_equal_approx(attack.visuals[1].phase, 0.16),
> 		"large tick carries residual time into the continuous shader animation")''')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('player/slash_visual.gd')
> s=p.read_text(encoding='utf-8').replace('\tshader_material.set_shader_parameter("radius", radius)\n', '')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('player/basic_attack.gd')
> s=p.read_text(encoding='utf-8').replace('## Duration of each of the five slash frames, in seconds.', '## Duration of each timing beat. Five beats drive one continuous shader slash.')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('tests/combat_vfx_preview.gd')
> s=p.read_text(encoding='utf-8').replace('\tawait create_timer(0.04).timeout\n\tawait _capture("impact_mirrored")', '\tawait create_timer(0.04).timeout\n\tcombat.advance_combat(0.04)\n\tawait _capture("impact_mirrored")')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('docs/combat.md')
> s=p.read_text(encoding='utf-8').replace('- 使用 `Sprite2D` + `AnimationPlayer` 播放两套 1×5 刀光；默认每帧 0.05 秒。', '- 两段刀光使用细分网格 `MeshInstance2D` + 顶点着色器，并用 `AnimationPlayer` 连续推进扫掠进度。保留五个攻击时序节拍，默认每拍 0.05 秒。原像素序列帧素材保留在 assets 中，但不再参与普攻渲染。')
> s=s.replace('- 每次命中生成独立红色 `GPUParticles2D` 喷溅，连续命中不会清掉上一次尚未消失的粒子；粒子自动回收。', '''- 每次命中生成独立红色 `GPUParticles2D` 血液喷溅，并叠加蓝青色发光火花、光屑与十字闪光。连续命中不会清掉上一次尚未消失的粒子；粒子自动回收。
>
> ## 新刀光与泛光调节
>
> - `assets/shaders/slash.gdshader` 的 `vertex()` 把细分网格弯成渐细弧形，并随攻击进度扫掠；两段的方向相反。`fragment()` 采样 `assets/vfx/slash_mask.tres` 和 `slash_noise.tres`，绘制白色锋线、蓝青色拖尾、流动纹理和噪声消散。纹理由 Godot GradientTexture2D / NoiseTexture2D 资源生成，无外部贴图依赖。
> - `player.tscn → BasicAttack → Slash Appearance`：`Slash Radius` 默认 92 世界像素，弧形高度约为角色的两倍；`Slash Thickness` 控制宽度，`Slash Arc Degrees` 控制弧长，`Slash Color` 和 `Slash Glow Energy` 控制颜色与发光强度。外观参数独立于现有 72×52 攻击判定框。
> - `Hit Feedback` 下的 `Impact Particle Count` 默认 192，范围 32–512；约七成为高速细长火花，其余为较慢光屑。`Impact Glow Energy` 默认 5.0。每次真实命中生成独立的世界空间特效，持续约半秒，不跟随角色位移，不会因下一段攻击开始而消失；未命中或同一刀重复检测不会生成特效。
> - 命中后刀光自身会短暂提亮、目标短暂闪白，同时命中位置产生十字闪光；连续命中会重启目标闪白计时，不影响受击序列帧的正反面切换和重播。
> - 项目开启 `Rendering → Viewport → HDR 2D`；`main.tscn → WorldEnvironment → Environment → Glow` 控制后处理泛光。刀光、闪光和粒子着色器输出大于 1 的 HDR 亮度，从而触发真正的 Bloom。当前使用项目已有的 Forward+ 渲染器。
> - 两段普攻依旧在第 2 拍结束后接受预输入，第 5 拍开始接下一段，上一段保留最后一拍的消散；完整动作结束后的续段窗口仍默认 0.1 秒。''')
> s += '''
>
> 图形检查（不要加 `--headless`，使用项目的 Forward+ / D3D12 渲染器）：
>
> ```powershell
> & 'D:\\SteamLibrary\\steamapps\\common\\Godot Engine\\godot.windows.opt.tools.64.exe' --path . --script res://tests/combat_vfx_preview.gd
> ```
>
> 截图保存到 `.godot/vfx_previews/`，包含两段刀光、命中闪光、粒子、关闭 Bloom 的对照、反向攻击和清理后的画面。
> '''
> p.write_text(s,encoding='utf-8',newline='\n')
> print('Finished continuous-animation assertions and documented VFX controls.')
> '@ | python -
> $combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"
> $combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_vfx_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\vfx_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'VFX preview exceeded 45 seconds' }; Get-Content .godot\vfx_preview.log; Write-Output "Preview exit code: $($combatPreview.ExitCode)"````
> - Ran `git diff --check; git status --short; rg -n 'slash_radius|impact_particle_count|hit_flash_sprite|hdr_2d|Environment_combat' player\basic_attack.gd enemies\enemy_base.gd project.godot ui\main.tscn; Get-Content .godot\vfx_preview.log; Get-Content .godot\combat_test.log`
>
> </details>
>
> Viewed an image
</details>

已完成刀光改造：

- 顶点着色器＋噪声纹理绘制更大的弧形刀光，两段反向挥斩，带流动与消散。
- 加入 HDR Bloom、刀光命中提亮、目标闪白和命中点闪光。
- 每次命中默认爆发 **192 个发光粒子**，保留红色血液特效。
- 保留原有预输入和无限连段规则。

尺寸、颜色、发光强度和粒子数量均可在 `BasicAttack` 的 Inspector 调整，详见 [调参说明](./docs/combat.md)。

**70 项检查全部通过**，已用 Forward+／D3D12 验证实际渲染。

![实机命中特效](./.godot/vfx_previews/impact_particles.png)

> 目前的击中和Bloom效果很好，但刀光不是我想要的效果。目前的刀光看上去像是一个圆弧在动，并不像玩家挥剑拉出的刀光，我希望的刀光类似于先前的像素风格序列帧图，即从下往上或从上往下拉出一条大型宽圆弧，然后拉出的圆弧从起点到终点以非线性速度消散

<details><summary>9 previous messages</summary>

> 我会把刀光改成随剑锋从下往上、或从上往下逐步拉出的宽弧形拖尾，再让消散从挥刀起点向终点推进，并调整为非线性速度。现有命中反馈和 Bloom 会保留。
>
> <details><summary>Ran 2 commands</summary>
>
> - Ran `rg --files -g AGENTS.md -g '*test*' -g 'docs/**'; git status --short; Get-Content tests\combat_test.gd`
> - Ran `Get-Content assets\shaders\slash.gdshader,player\slash_visual.gd,player\basic_attack.gd,player\basic_attack.tscn,tests\combat_vfx_preview.gd; Get-Content assets\vfx\slash_mask.tres,assets\vfx\slash_noise.tres`
>
> </details>
>
> Viewed 2 images
>
> <details><summary>Edited 3 files, ran a command</summary>
>
> - Ran `Get-Content docs\combat.md; Get-Command ffmpeg -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source`
> - Wrote `./assets/shaders/slash.gdshader` (+34 -17)
> - Wrote `./player/basic_attack.gd` (+9 -2)
> - Wrote `./player/slash_visual.gd` (+6 -2)
>
> </details>
>
> 已经把刀光外沿固定在挥剑路径上：剑锋先从起点扫向终点，逐步留下更宽的光带；随后消散边界沿同一路径推进，默认先慢后快。
>
> 我也增加了 Inspector 参数，可以调节拉出刀光的时长、开始消散的时机和消散加速程度。接下来会逐帧检查上下两段的表现。
>
> <details><summary>Edited a file, ran 2 commands</summary>
>
> - Wrote `./tests/combat_vfx_preview.gd` (+21 -4)
> - Ran `$combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_vfx_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\vfx_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'VFX preview exceeded 45 seconds' }; Get-Content .godot\vfx_preview.log; Write-Output "Preview exit code: $($combatPreview.ExitCode)"`
> - Wrote `./tests/combat_vfx_preview.gd` (+1 -0)
> - Ran `$combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_vfx_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\vfx_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'VFX preview exceeded 45 seconds' }; Get-Content .godot\vfx_preview.log; Write-Output "Preview exit code: $($combatPreview.ExitCode)"`
>
> </details>
>
> Viewed 2 images
>
> 逐帧预览已经确认：第一段从下往上拉出宽刀光，再从下端开始消散；第二段的方向相反。两段的消散边界都会逐渐加速，弧形外沿保持在挥剑路径上。
>
> 命中闪光、粒子和 Bloom 仍正常。现在更新调参说明，并检查原有连段逻辑。
>
> <details><summary>Edited a file, ran 2 commands</summary>
>
> - Wrote `./docs/combat.md` (+4 -3)
> - Ran `$combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"`
> - Ran `git diff --check; rg -n 'slash_thickness|slash_draw_portion|slash_dissolve|float sword_head|float tail' player\basic_attack.gd assets\shaders\slash.gdshader; git status --short`
>
> </details>
</details>

已改为沿挥剑轨迹**逐步拉出的宽弧刀光**：第一段从下往上，第二段从上往下；拉满后，从起点向终点**先慢后快地消散**。

`BasicAttack` 的 Inspector 可调整光带宽度、拉出时长、消散起始时间和加速程度。原有命中反馈、Bloom 和连段机制保留，**70 项检查全部通过**。

逐帧实机预览：上排上挑，下排下劈，时间从左到右。

![刀光展开与消散](./.godot/vfx_previews/slash_progression.png)

> 目前的刀光依旧没有力量感，现在，我希望你不要闭门造车，我在路径“C:\Users\21145\Desktop\GameJamRefResources\MEAC”下导入了一个泰拉瑞亚模组“MEAC”的资源文件和源代码，请你参考此模组中“泰拉之刃”（TerraBlade）的第一段挥剑的源码，实现类似的挥刀效果，一段从上往下，二段从下往上。注意，泰拉瑞亚模组加载器tModLoader采用的是FNA引擎，因此模组也是在C#和FNA框架下写的，泰拉瑞亚以一秒60帧为固定帧步长运行，切换到Godot中需要引入delta，除此之外的一些其他地方也可能有所不同，你需要注意这些不同点。如果有需要用到的特效类资源文件（例如噪声图），你可以直接从MEAC中复制到本Godot项目。请你尽量完全复刻MEAC中的一段挥刀手感，不要作特殊处理

<details><summary>12 previous messages</summary>

> 我会先查找 MEAC 中 TerraBlade 第一段挥剑的代码、绘制逻辑和相关贴图，按源码还原运动轨迹、速度变化与拖尾，并将固定 60 帧的计时换算为 Godot 的 `delta`。两段方向按你这次的要求，设为先上往下、再下往上。
>
> <details><summary>Explored a file, ran 9 commands</summary>
>
> - Ran `Get-ChildItem 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -Force -Name; rg --files 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -g AGENTS.md -g '*Terra*' -g '*.fx' -g '*Noise*' -g '*Trail*'; rg -n 'class.*TerraBlade|TerraBlade|泰拉之刃' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -g '*.cs'`
>
> - Ran `rg --files -g AGENTS.md; Get-Content player\basic_attack.gd,player\slash_visual.gd,assets\shaders\slash.gdshader; git status --short`
>
> <details><summary>Explored a file</summary>
>
> - Read `~/Desktop/GameJamRefResources/MEAC/MEAC.Projectiles.MeleeProj.Vanilla.HardMode/TerraBlade.cs`
>
> </details>
>
> - Ran `rg --files 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Graphics'; Get-Content 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Effects\KnifeLight.fx','C:\Users\21145\Desktop\GameJamRefResources\MEAC\Effects\Trail.fx'`
>
> - Ran `python -c "from pathlib import Path; p=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj.Vanilla.HardMode\TerraBlade.cs'); print('\n'.join(f'{i}: {l}' for i,l in enumerate(p.read_text(encoding='utf-8-sig').splitlines(),1) if not l.strip().startswith('//IL_') and i<800))"; rg -n 'Timer|extraUpdates|oldVec|oldPos|Trail|Draw|Vector2Elipse|Lerp|SetDef|scale|timer' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj\MeleeProj.cs'`
>
> - Ran `python -c "from pathlib import Path; p=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj\MeleeProj.cs'); print('\n'.join(f'{i}: {l}' for i,l in enumerate(p.read_text(encoding='utf-8-sig').splitlines(),1) if not l.strip().startswith('//IL_') and i<565))"; rg -n 'Vector2Elipse2|GetMeleeSpeed|TrailEffect|startAlpha|startPos' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC' -g '*.cs'; Get-Content 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj.Vanilla.HardMode\TerraBladeItem.cs'; rg --files 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -g '*Tera*' -g '*757*' -g '*Trail0*' -g '*Trail_209*' -g '*Trail.png' -g '*MeleeWave_Small*'`
>
> - Ran `rg -n 'uImage2|KnifeLight|Images/Trail|GetMeleeSpeed|UseMeleeSpeedUpdates' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC\MEAC.cs' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj\MeleeProj.cs'; Get-ChildItem 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC' -Name; rg --files 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -g '*License*' -g '*README*'`
>
> - Ran `python -c "from pathlib import Path; p=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC\Helper.cs'); a=p.read_text(encoding='utf-8-sig').splitlines(); print('\n'.join(f'{i}: {l}' for i,l in enumerate(a,1) if (730<=i<=805 or 280<=i<=430) and not l.strip().startswith('//IL_')))"; rg -n 'TryNewMeleeProj|spriteDirection|mainVec =' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC\Helper.cs' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj\MeleeProj.cs'; Get-ChildItem 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Images\KnifeLight\MeleeProj' -Name; Get-Content 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC\MEACModProjectile.cs'`
>
> - Ran `rg -n 'TryNewMeleeProj|Vec3RotBy|\.mainVec\s*=' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -g '*.cs' | Select-Object -First 75; python -c "from pathlib import Path; p=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC\Helper.cs'); a=p.read_text(encoding='utf-8-sig').splitlines(); s=next(i for i,l in enumerate(a) if 'public static Vector3 Vec3RotBy' in l); print('\n'.join(f'{i+1}: {a[i]}' for i in range(s,min(s+100,len(a))) if not a[i].strip().startswith('//IL_')))"; rg -n 'TryNewMeleeProj' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -g '*.cs' | Select-Object -Last 15`
>
> - Ran `Get-Content 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Network\NetUtils.cs' | Select-Object -First 95; rg -n 'normalScaleMultiple|InitMelee|newMelee|mainVec|spriteDirection' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Items.Vanilla\HardMode.cs' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Network\NetUtils.cs'; rg -n 'MainVec|mainVec|TryNewMeleeProj' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Network.PacketHandle' -g '*.cs'; Get-Content 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.csproj' | Select-Object -First 60`
>
> </details>
>
> 已找到关键实现：MEAC 的刀光由最近 30 次剑身方向记录生成，内外两排顶点组成拖尾，再通过 `Knife1` 形状图和 `Color_Tera` 色阶图着色，并不是预先画好的圆弧。
>
> 还有一个重要的计时细节：虽然 Terraria 是每秒 60 帧，这个近战基类设置了 `extraUpdates = 1`，基础 AI 实际每秒更新 120 次。我会按这个频率还原第一段的准备、挥出和收势，避免移植后慢一倍。
>
> Viewed 3 images
>
> <details><summary>Ran 4 commands</summary>
>
> - Ran `python -c "from pathlib import Path; p=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Items.Vanilla\HardMode.cs'); a=p.read_text(encoding='utf-8-sig').splitlines(); print('\n'.join(f'{i}: {l}' for i,l in enumerate(a,1) if 125<=i<=195 and not l.strip().startswith('//IL_')))"; rg -n 'Stuck\(' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -g '*.cs' | Select-Object -First 35; Get-Content player\player.gd | Select-Object -First 170`
> - Ran `rg -n 'Normalize2\(' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC\Helper.cs' | Select-Object -Last 10; python -c "from pathlib import Path; p=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC\Helper.cs'); a=p.read_text(encoding='utf-8-sig').splitlines(); s=next(i for i,l in enumerate(a) if 'public static Vector2 Normalize2' in l); print('\n'.join(f'{i+1}: {a[i]}' for i in range(s,s+24) if not a[i].strip().startswith('//IL_')))"; python -c "import struct; from pathlib import Path; root=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC'); [print(p, struct.unpack('>II',p.read_bytes()[16:24])) for p in [root/'Images/KnifeLight/MeleeProj/Knife1.png',root/'Projectiles/MeleeProj/Images/Color_Tera.png',root/'Projectiles/MeleeProj/Vanilla/ItemTex/I_757.png']]"`
> - Ran `Add-Type -AssemblyName System.Drawing; $refPalette = [System.Drawing.Bitmap]::new('C:\Users\21145\Desktop\GameJamRefResources\MEAC\Projectiles\MeleeProj\Images\Color_Tera.png'); foreach ($sampleX in @(0,16,64,100,127)) { Write-Output "$sampleX $($refPalette.GetPixel($sampleX,1))" }; $refPalette.Dispose(); $refShape = [System.Drawing.Bitmap]::new('C:\Users\21145\Desktop\GameJamRefResources\MEAC\Images\KnifeLight\MeleeProj\Knife1.png'); foreach ($sampleX in @(0,128,255)) { Write-Output "$sampleX $($refShape.GetPixel($sampleX,128))" }; $refShape.Dispose()`
> - Ran `Get-Command dotnet,csc -ErrorAction SilentlyContinue | Select-Object Name,Source; Get-ChildItem 'C:\Program Files\dotnet\sdk' -Name -ErrorAction SilentlyContinue; Get-Content common\hitbox.gd; Get-Content tests\combat_test.gd | Select-Object -Last 80`
>
> </details>
>
> 普通模式第一段的参数已核对：前 20 次 AI 更新准备姿势，第 21–34 次每次旋转 `0.35` 弧度，剑长参数为 `120`，并经过倾角 `-0.8` 的三维透视投影。拖尾的自然变化来自历史记录更新和顶点权重，不是额外添加的消散曲线。
>
> 我会直接移植这条轨迹、30 次历史采样和原着色公式，复制原模组使用的形状图、色阶图及剑身贴图；两段共用第一段的实现，第二段反向挥出。
>
> <details><summary>Created 3 files, edited 2 files, ran 6 commands</summary>
>
> - Ran `New-Item -ItemType Directory -Path assets\vfx\meac -Force | Out-Null
> Copy-Item -LiteralPath 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Images\KnifeLight\MeleeProj\Knife1.png' -Destination assets\vfx\meac\knife1.png
> Copy-Item -LiteralPath 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Projectiles\MeleeProj\Images\Color_Tera.png' -Destination assets\vfx\meac\color_tera.png
> Copy-Item -LiteralPath 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Projectiles\MeleeProj\Vanilla\ItemTex\I_757.png' -Destination assets\vfx\meac\terra_blade.png`
> - Wrote `./player/terra_blade_swing.gd` (+54 -0)
> - Ran `@'
> from pathlib import Path
> Path('player/slash_visual.gd').write_text('''class_name SlashVisual
> extends MeshInstance2D
>
> const SLASH_SHADER := preload("res://assets/shaders/slash.gdshader")
> const SHAPE := preload("res://assets/vfx/meac/knife1.png")
> const PALETTE := preload("res://assets/vfx/meac/color_tera.png")
> const SWORD := preload("res://assets/vfx/meac/terra_blade.png")
>
> ## AnimationPlayer supplies delta-based elapsed time; sample the source at 120 Hz.
> @export_range(0.0, 1.0) var phase: float = 0.0:
> 	set(value):
> 		phase = value
> 		if is_node_ready():
> 			_apply_pose()
>
> var hit_flash: float = 0.0
> var swing: TerraBladeSwing
> var direction: float = 1.0
> var weapon_scale: float = 1.2
> var source_tick: int = 0
> var main_vector := Vector2.ZERO
> var center_offset := Vector2.ZERO
> var sword: Sprite2D
>
>
> func _ready() -> void:
> 	material = ShaderMaterial.new()
> 	(material as ShaderMaterial).shader = SLASH_SHADER
> 	(material as ShaderMaterial).set_shader_parameter("blade_shape", SHAPE)
> 	(material as ShaderMaterial).set_shader_parameter("color_palette", PALETTE)
> 	sword = Sprite2D.new()
> 	sword.name = "Sword"
> 	sword.texture = SWORD
> 	sword.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
> 	sword.centered = false
> 	sword.offset = Vector2(-5.0, -SWORD.get_height() / 2.0)
> 	sword.z_index = 1
> 	add_child(sword)
> 	swing = TerraBladeSwing.new()
> 	_apply_pose()
>
>
> func configure(scale_factor: float, stroke_direction: float, glow_energy: float,
> 		initial_vector: Vector2 = Vector2.ZERO) -> void:
> 	weapon_scale = scale_factor
> 	direction = stroke_direction
> 	swing = TerraBladeSwing.new(Vector2(initial_vector.x, initial_vector.y * direction))
> 	var shader_material := material as ShaderMaterial
> 	shader_material.set_shader_parameter("projectile_scale", weapon_scale)
> 	shader_material.set_shader_parameter("energy", glow_energy)
> 	hit_flash = 0.0
> 	shader_material.set_shader_parameter("hit_flash", 0.0)
> 	_apply_pose()
>
>
> func flash_hit() -> void:
> 	hit_flash = 1.0
> 	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)
>
>
> func advance_feedback(delta: float) -> void:
> 	hit_flash = maxf(0.0, hit_flash - delta / 0.085)
> 	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)
>
>
> func is_active_pose() -> bool:
> 	return source_tick >= TerraBladeSwing.FIRST_ACTIVE_TICK and source_tick <= TerraBladeSwing.LAST_ACTIVE_TICK
>
>
> func _apply_pose() -> void:
> 	source_tick = mini(TerraBladeSwing.TICK_COUNT - 1,
> 		floori(phase * TerraBladeSwing.TICK_COUNT + 0.00001))
> 	main_vector = swing.vectors[source_tick] * Vector2(1.0, direction)
> 	center_offset = swing.centers[source_tick] * Vector2(1.0, direction)
> 	(material as ShaderMaterial).set_shader_parameter("center_offset", center_offset)
> 	# MeleeProj.DrawSelf: origin (5, h/2), length/texture width on X,
> 	# 1.2 on Y, both multiplied by projectile.scale (TerraBlade defaults to 1.2).
> 	sword.position = center_offset
> 	sword.rotation = main_vector.angle()
> 	sword.scale = Vector2(main_vector.length() / SWORD.get_width(), 1.2) * weapon_scale
> 	sword.flip_v = direction < 0.0
> 	_build_history_mesh(swing.histories[source_tick])
>
>
> func _build_history_mesh(history: PackedVector2Array) -> void:
> 	if history.size() < 2:
> 		mesh = null
> 		return
> 	var vertices := PackedVector2Array()
> 	var uvs := PackedVector2Array()
> 	var indices := PackedInt32Array()
> 	for j in range(history.size()):
> 		var vector := history[j] * Vector2(1.0, direction)
> 		var factor := 1.0 - float(j) / history.size()
> 		# MeleeProj.DrawTrail, longHandle == false, trailType == 0.
> 		vertices.append(vector * 0.15)
> 		vertices.append(vector)
> 		uvs.append(Vector2(factor, 1.0))
> 		uvs.append(Vector2(factor, 0.0))
> 		if j > 0:
> 			var a := (j - 1) * 2
> 			# The same two triangles as FNA's inner/outer TriangleStrip.
> 			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
> 	var arrays := []
> 	arrays.resize(Mesh.ARRAY_MAX)
> 	arrays[Mesh.ARRAY_VERTEX] = vertices
> 	arrays[Mesh.ARRAY_TEX_UV] = uvs
> 	arrays[Mesh.ARRAY_INDEX] = indices
> 	var ribbon := ArrayMesh.new()
> 	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
> 	mesh = ribbon
> ''', encoding='utf-8', newline='\n')
> Path('assets/shaders/slash.gdshader').write_text('''shader_type canvas_item;
> // MEAC TerraBlade.TrailBlendState uses NonPremultiplied, not additive blending.
> render_mode unshaded, blend_mix;
>
> uniform sampler2D blade_shape : repeat_enable, filter_linear;
> uniform sampler2D color_palette : repeat_disable, filter_linear;
> uniform float projectile_scale = 1.2;
> uniform vec2 center_offset = vec2(0.0);
> uniform float energy = 3.2;
> uniform float hit_flash = 0.0;
> varying float trail_weight;
>
> void vertex() {
> 	VERTEX = center_offset + VERTEX * projectile_scale;
> 	// TerraBlade.TrailAlpha(factor) = 1.1*factor; DrawTrail multiplies by 1.1.
> 	// Compute per VERTEX so interpolation matches Texcoord.z in VertexInfo2.
> 	trail_weight = UV.x * (1.0 - UV.y) * 1.21;
> }
>
> vec3 srgb_to_linear(vec3 color) {
> 	return mix(color / 12.92, pow((color + vec3(0.055)) / 1.055, vec3(2.4)),
> 		step(vec3(0.04045), color));
> }
>
> void fragment() {
> 	// Effects/KnifeLight.fx, pass Trail, including its alpha (no added erosion).
> 	vec4 shape = texture(blade_shape, UV);
> 	vec4 trail = shape * texture(color_palette, vec2(shape.r * trail_weight, 0.5)) * trail_weight;
> 	// FNA's original color arithmetic is in the texture's gamma space. Convert
> 	// AFTER the formula when outputting into Godot's linear HDR 2D viewport.
> 	vec3 rgb = srgb_to_linear(trail.rgb);
> 	rgb = mix(rgb, vec3(1.0), hit_flash * 0.8);
> 	COLOR = vec4(rgb * energy * (1.0 + hit_flash * 1.7), trail.a);
> }
> ''', encoding='utf-8', newline='\n')
> print('Ported source swing model, history geometry and KnifeLight Trail pass.')
> '@ | python -`
> - Ran `@'
> from pathlib import Path
> p=Path('player/basic_attack.gd')
> s=p.read_text(encoding='utf-8')
> s=s.replace('## Duration of each timing beat. Five beats drive one continuous shader slash.\n@export_range(0.02, 0.15, 0.005) var frame_duration: float = 0.05', '## Five beats span 42 MEAC AI updates. 0.07 reproduces its unbuffed 120 Hz timing.\n@export_range(0.02, 0.15, 0.005) var frame_duration: float = 0.07')
> a=s.index('@export_group("Slash Appearance")')
> b=s.index('@export_group("Hit Feedback")',a)
> s=s[:a]+'''@export_group("TerraBlade (MEAC)")
> ## TerraBlade.SetDef multiplies projectile.scale by 1.2; item.scale defaults to 1.
> @export_range(0.25, 3.0, 0.05) var weapon_scale: float = 1.2
> @export_range(1.0, 8.0, 0.1) var slash_glow_energy: float = 3.2
> '''+s[b:]
> s=s.replace('_last_frame_reached', '_chain_boundary_reached')
> s=s.replace('var _visual_time_left: Array[float] = [0.0, 0.0]', 'var _visual_time_left: Array[float] = [0.0, 0.0]\nvar _strike_cancelled: Array[bool] = [false, false]')
> s=s.replace('\t\thitboxes[i].hit_confirmed.connect(_on_hit_confirmed)', '''		hitboxes[i].hit_confirmed.connect(_on_hit_confirmed)
> 		hitboxes[i].clashed.connect(func(_other: Hitbox, _pos: Vector2): _strike_cancelled[i] = true)
> 		hitboxes[i].attack_parried.connect(func(_other: Node2D, _pos: Vector2): _strike_cancelled[i] = true)
> 		# The controller resolves all source substeps, including on a slow physics tick.
> 		hitboxes[i].set_physics_process(false)''')
> a=s.index('func advance_combat(')
> b=s.index('\n\nfunc _start_attack',a)
> s=s[:a]+'''func attack_duration() -> float:
> 	return frame_duration * 5.0
>
>
> func chain_time() -> float:
> 	return attack_duration() * TerraBladeSwing.CHAIN_TICK / TerraBladeSwing.TICK_COUNT
>
>
> func advance_combat(delta: float) -> void:
> 	# Retain the original 120 Hz history/collision sampling with a delta-based
> 	# clock. A 30 Hz physics tick must not skip four source poses and their hits.
> 	var remaining := delta
> 	while remaining > 0.000001:
> 		if not is_attacking:
> 			_advance_visuals(remaining)
> 			_followup_left = maxf(0.0, _followup_left - remaining)
> 			return
> 		var event_time := attack_duration() if _chain_boundary_reached else chain_time()
> 		var source_step := attack_duration() / TerraBladeSwing.TICK_COUNT
> 		var next_source_tick := (floori(_elapsed / source_step + 0.00001) + 1) * source_step
> 		var step_delta := minf(remaining, minf(event_time, next_source_tick) - _elapsed)
> 		_advance_visuals(maxf(0.0, step_delta))
> 		_elapsed += step_delta
> 		remaining -= step_delta
> 		if _elapsed + 0.000001 < event_time:
> 			continue
> 		if not _chain_boundary_reached:
> 			_chain_boundary_reached = true
> 			if _queued:
> 				_start_attack(3 - current_step)
> 		else:
> 			is_attacking = false
> 			_followup_left = combo_followup_window
> 			attack_finished.emit(current_step)
> '''+s[b:]
> a=s.index('\t# No finisher cooldown:',s.index('func _start_attack'))
> b=s.index('\n\nfunc _advance_visuals',a)
> s=s[:a]+'''	var initial_vector := Vector2.ZERO
> 	if current_step != 0:
> 		var previous := current_step - 1
> 		initial_vector = visuals[previous].main_vector * Vector2(slashes[previous].scale.x, 1.0)
> 	for hitbox in hitboxes:
> 		hitbox.deactivate()
> 	current_step = step
> 	is_attacking = true
> 	_elapsed = 0.0
> 	_followup_left = 0.0
> 	_queued = false
> 	_chain_boundary_reached = false
> 	var i := step - 1
> 	slashes[i].scale.x = 1.0 if body_sprite.flip_h else -1.0
> 	initial_vector.x *= slashes[i].scale.x
> 	visuals[i].configure(weapon_scale, 1.0 if step == 1 else -1.0,
> 		slash_glow_energy, initial_vector)
> 	visuals[i].show()
> 	animations[i].stop()
> 	animations[i].speed_scale = 0.05 / frame_duration
> 	animations[i].play("slash")
> 	animations[i].advance(0.0)
> 	_visual_time_left[i] = attack_duration()
> 	_strike_cancelled[i] = false
> 	hitboxes[i].activate(attack_data)
> 	hitboxes[i].deactivate() # The sword deals no damage during source windup.
> 	attack_started.emit(step)
> '''+s[b:]
> s=s.replace('\t\t_visual_time_left[i] = maxf', '\t\t_update_sword_hitbox(i)\n\t\t_visual_time_left[i] = maxf',1)
> s=s.replace('\n\nfunc _on_hit_confirmed', '''
>
> func _update_sword_hitbox(i: int) -> void:
> 	var visual := visuals[i]
> 	var vector := visual.main_vector * weapon_scale
> 	# MeleeProj.Colliding tests the actual sword segment from 10% to 100%.
> 	hitboxes[i].position = visual.position + visual.center_offset + vector * 0.55
> 	hitboxes[i].rotation = vector.angle() - PI / 2.0
> 	var capsule := hitboxes[i].get_node("CollisionShape2D").shape as CapsuleShape2D
> 	capsule.height = maxf(22.5, vector.length() * 0.9 + 22.5)
> 	hitboxes[i].active = (i == current_step - 1 and is_attacking
> 		and visual.is_active_pose() and not _strike_cancelled[i])
> 	if hitboxes[i].active:
> 		hitboxes[i]._physics_process(0.0)
>
>
> func _on_hit_confirmed''',1)
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('player/basic_attack.tscn')
> s=p.read_text(encoding='utf-8')
> s=s.replace('[sub_resource type="RectangleShape2D" id="Shape_slash"]\nsize = Vector2(72, 52)', '[sub_resource type="CapsuleShape2D" id="Shape_slash_a"]\nradius = 11.25\nheight = 22.5\n\n[sub_resource type="CapsuleShape2D" id="Shape_slash_b"]\nradius = 11.25\nheight = 22.5')
> s=s.replace('position = Vector2(-8, -34)', 'position = Vector2(0, -28)')
> s=s.replace('SubResource("Shape_slash")','SubResource("Shape_slash_a")',1).replace('SubResource("Shape_slash")','SubResource("Shape_slash_b")',1)
> p.write_text(s,encoding='utf-8',newline='\n')
> # Source emits world-positioned vertices; keep CPU bounds consistent with the
> # actual drawn mesh instead of displacing it outside the bounds in the shader.
> p=Path('player/slash_visual.gd')
> s=p.read_text(encoding='utf-8').replace('\tshader_material.set_shader_parameter("projectile_scale", weapon_scale)\n','').replace('\t(material as ShaderMaterial).set_shader_parameter("center_offset", center_offset)\n','')
> s=s.replace('vertices.append(vector * 0.15)', 'vertices.append(center_offset + vector * 0.15 * weapon_scale)').replace('vertices.append(vector)', 'vertices.append(center_offset + vector * weapon_scale)')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('assets/shaders/slash.gdshader')
> s=p.read_text(encoding='utf-8').replace('uniform float projectile_scale = 1.2;\nuniform vec2 center_offset = vec2(0.0);\n','').replace('\tVERTEX = center_offset + VERTEX * projectile_scale;\n','')
> p.write_text(s,encoding='utf-8',newline='\n')
> print('Integrated source timing, reversed second swing, weapon poses and substep sword collision.')
> '@ | python -`
> - Ran `$godotCheck = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--editor','--import','--quit','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_import.log' -WindowStyle Hidden -PassThru -Wait; Get-Content .godot\combat_import.log; Write-Output "Godot exit code: $($godotCheck.ExitCode)"`
> - Wrote `./player/basic_attack.tscn` (+2 -0)
> - Wrote `./tests/combat_vfx_preview.gd` (+11 -8)
> - Wrote `./tests/generate_meac_reference.ps1` (+5 -0)
> - Wrote `./tests/meac_terra_blade_reference.cs` (+47 -0)
> - Ran `& .\tests\generate_meac_reference.ps1; Get-Content tests\meac_terra_blade_reference.json | Select-Object -First 12; Get-Content player\basic_attack.gd`
> - Ran `$combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_vfx_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\vfx_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'VFX preview exceeded 45 seconds' }; Get-Content .godot\vfx_preview.log; Write-Output "Preview exit code: $($combatPreview.ExitCode)"`
>
> </details>
>
> Viewed 2 images
>
> 源码移植已经在 Godot 中渲染出来：现在能看到准备姿势、剑身快速扫过透视轨迹，以及跟随剑身历史形成的绿色宽拖尾，使用的是 MEAC 原贴图。
>
> 正在做两类校验：用独立 C# 数值记录逐点对照轨迹，并检查不同 `delta` 下是否保持相同节奏、会不会漏掉快速挥剑的命中。两段普攻、预输入和假人反馈也会一起复测。
>
> <details><summary>Edited a file, ran 4 commands</summary>
>
> - Ran `@'
> from pathlib import Path
> Path('tests/combat_test.gd').write_text('''extends SceneTree
>
> var failures: int = 0
> var checks: int = 0
> var world: Node2D
> var player: CharacterBody2D
> var combat: BasicAttack
> var dummy: DummyEnemy
> var hits: int = 0
>
>
> func _initialize() -> void:
> 	call_deferred("_run")
>
>
> func check(condition: bool, label: String) -> void:
> 	checks += 1
> 	if not condition:
> 		failures += 1
> 		push_error("FAIL: " + label)
>
>
> func fresh_combat() -> BasicAttack:
> 	var actor := preload("res://player/player.tscn").instantiate() as CharacterBody2D
> 	world.add_child(actor)
> 	actor.position = Vector2(800, -100)
> 	actor.set_physics_process(false)
> 	var attack := actor.get_node("BasicAttack") as BasicAttack
> 	attack.set_physics_process(false)
> 	return attack
>
>
> func _run() -> void:
> 	world = preload("res://ui/main.tscn").instantiate() as Node2D
> 	root.add_child(world)
> 	current_scene = world
> 	player = world.get_node("Player") as CharacterBody2D
> 	combat = player.get_node("BasicAttack") as BasicAttack
> 	dummy = world.get_node("DummyEnemy") as DummyEnemy
> 	player.set_physics_process(false)
> 	combat.set_physics_process(false)
> 	dummy.hit_received.connect(func(_data: AttackData, _attacker: Node2D): hits += 1)
> 	await physics_frame
> 	await physics_frame
> 	check(root.use_hdr_2d, "HDR 2D rendering enabled")
> 	check(world.get_node("WorldEnvironment").environment.glow_enabled, "bloom enabled")
> 	check(combat.visuals[0].material != combat.visuals[1].material, "independent slash materials")
> 	_test_source_trace()
> 	_test_combo()
> 	await _test_input_action()
> 	await _test_hits()
> 	_test_delta_sampling()
> 	await _test_arbitration()
> 	_test_enemy_base()
> 	await create_timer(0.85).timeout
> 	check(_blood_count() == 0, "blood bursts clean up")
> 	check(get_nodes_in_group("attack_impacts").is_empty(), "impact bursts clean up")
> 	print("COMBAT TESTS: %d checks, %d failures" % [checks, failures])
> 	world.queue_free()
> 	await process_frame
> 	quit(0 if failures == 0 else 1)
>
>
> func _test_source_trace() -> void:
> 	var reference: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/meac_terra_blade_reference.json"))
> 	var model := TerraBladeSwing.new()
> 	check(reference.size() == 42, "independent C# trace contains full source attack")
> 	for tick in range(reference.size()):
> 		var row: Array = reference[tick]
> 		check(model.vectors[tick].distance_to(Vector2(row[1], row[2])) < 0.002,
> 			"source sword vector matches C# float32 matrices at tick %d" % tick)
> 		check(model.centers[tick].distance_to(Vector2(row[3], row[4])) < 0.0002,
> 			"projectile center matches source evaluation order at tick %d" % tick)
> 		check(model.histories[tick].size() == int(row[6]), "source trail count at tick %d" % tick)
> 	var attack := fresh_combat()
> 	check(is_equal_approx(attack.attack_duration(), 42.0 / 120.0), "default source duration includes extraUpdates")
> 	check(is_equal_approx(attack.chain_time(), 41.0 / 120.0), "source Timer > 40 continuation point")
> 	attack.request_attack()
> 	check(attack.visuals[0].direction == 1.0, "step 1 uses source downward swing")
> 	attack.advance_combat(28.0 / 120.0)
> 	var visual := attack.visuals[0]
> 	var arrays := visual.mesh.surface_get_arrays(0)
> 	var vertices: PackedVector2Array = arrays[Mesh.ARRAY_VERTEX]
> 	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
> 	check(vertices.size() == 18, "nine source trail records form inner/outer vertex strip")
> 	for j in range(9):
> 		var row: Array = reference[28 - j]
> 		var vector := Vector2(row[1], row[2])
> 		var center_row: Array = reference[28]
> 		var center := Vector2(center_row[3], center_row[4])
> 		check(vertices[j * 2].distance_to(center + vector * 0.15 * 1.2) < 0.002,
> 			"source 15 percent inner trail vertex %d" % j)
> 		check(vertices[j * 2 + 1].distance_to(center + vector * 1.2) < 0.002,
> 			"source outer trail vertex %d" % j)
> 		check(uvs[j * 2].is_equal_approx(Vector2(1.0 - float(j) / 9.0, 1.0)),
> 			"source trail UV and age weight %d" % j)
> 	attack.current_step = 0
> 	attack._start_attack(2)
> 	attack.advance_combat(28.0 / 120.0)
> 	var row: Array = reference[28]
> 	check(attack.visuals[1].main_vector.distance_to(Vector2(row[1], -row[2])) < 0.002,
> 		"step 2 reverses the same source cut vertically")
> 	attack.get_parent().queue_free()
>
>
> func _test_combo() -> void:
> 	var attack := fresh_combat()
> 	var duration := attack.attack_duration()
> 	var chain := attack.chain_time()
> 	var buffer_start := attack.frame_duration * 2.0
> 	attack.request_attack()
> 	check(attack.current_step == 1 and is_zero_approx(attack.visuals[0].phase), "first press begins source preparation")
> 	attack.advance_combat(buffer_start - 0.001)
> 	attack.request_attack()
> 	attack.advance_combat(chain - buffer_start + 0.001)
> 	check(attack.current_step == 1, "early press is ignored")
> 	attack.advance_combat(duration - chain)
> 	check(not attack.is_attacking and not attack.visuals[0].visible, "unbuffered swing finishes source recovery")
> 	attack.advance_combat(0.099)
> 	attack.request_attack()
> 	check(attack.current_step == 2, "0.1 second continuation window preserved")
> 	attack.advance_combat(duration + 0.101)
> 	attack.request_attack()
> 	check(attack.current_step == 1, "expired window restarts step 1")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.request_attack()
> 	attack.advance_combat(buffer_start)
> 	attack.request_attack()
> 	attack.request_attack()
> 	attack.advance_combat(chain - buffer_start)
> 	check(attack.current_step == 2, "buffered input continues at source Timer 41")
> 	check(attack.visuals[0].visible and is_equal_approx(attack.visuals[0].phase, 41.0 / 42.0), "outgoing source recovery retained")
> 	check(attack.visuals[1].visible and is_zero_approx(attack.visuals[1].phase), "incoming source preparation starts immediately")
> 	check(not attack.hitboxes[0].active and not attack.hitboxes[1].active, "no damage during recovery or preparation")
> 	for i in range(12):
> 		var previous := attack.current_step
> 		attack.advance_combat(buffer_start)
> 		attack.request_attack()
> 		attack.advance_combat(chain - buffer_start)
> 		check(attack.current_step == 3 - previous, "unlimited alternating combo %d" % i)
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.frame_duration = 0.075
> 	attack.combo_followup_window = 0.18
> 	attack.request_attack()
> 	attack.advance_combat(attack.attack_duration())
> 	attack.advance_combat(0.17)
> 	attack.request_attack()
> 	check(attack.current_step == 2, "custom followup window used")
> 	attack.advance_combat(0.1875)
> 	check(attack.visuals[1].source_tick == 21, "timing adjustment keeps source active frames aligned")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.request_attack()
> 	attack.advance_combat(buffer_start)
> 	attack.request_attack()
> 	attack.advance_combat(chain - buffer_start + 0.013)
> 	check(attack.current_step == 2 and is_equal_approx(attack.visuals[1].phase, 0.013 / duration), "large delta carries residual time into next preparation")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.request_attack()
> 	attack.advance_combat(chain + 0.001)
> 	attack.request_attack()
> 	check(attack.current_step == 2, "fresh press in final source tick chains immediately")
> 	attack.get_parent().queue_free()
>
> 	attack = fresh_combat()
> 	attack.combo_followup_window = 0.0
> 	attack.request_attack()
> 	attack.advance_combat(duration)
> 	attack.request_attack()
> 	check(attack.current_step == 1, "zero followup window resets after attack")
> 	attack.get_parent().queue_free()
>
>
> func _test_input_action() -> void:
> 	var attack := fresh_combat()
> 	attack.set_physics_process(true)
> 	Input.action_press("attack")
> 	await physics_frame
> 	await physics_frame
> 	await process_frame
> 	Input.action_release("attack")
> 	check(attack.current_step == 1 and attack.is_attacking, "configured attack input reaches controller")
> 	attack.get_parent().queue_free()
>
>
> func _test_hits() -> void:
> 	var data := AttackData.new()
> 	player.position = Vector2(-100, 0)
> 	player.get_node("Sprite").flip_h = false
> 	await physics_frame
> 	await physics_frame
> 	combat.request_attack()
> 	combat.advance_combat(0.16)
> 	check(hits == 0 and not combat.hitboxes[0].active, "source windup cannot damage dummy")
> 	check(combat.visuals[0].mesh == null and combat.visuals[0].sword.visible, "preparation shows sword without trail")
> 	combat.advance_combat(0.07)
> 	check(hits == 1, "actual downward sword sweep hits dummy")
> 	check(dummy.animation_player.current_animation == "hit_front" and dummy.sprite.frame == 5, "front hit restarts frame 6")
> 	check(_blood_count() == 1, "source hit retains blood")
> 	var impacts := get_nodes_in_group("attack_impacts")
> 	check(impacts.size() == 1, "one hit spawns one luminous impact")
> 	var impact := impacts[0] as AttackImpact
> 	check(impact.sparks.amount + impact.motes.amount == combat.impact_particle_count, "dense impact particle count preserved")
> 	check(impact.sparks.emitting and impact.motes.emitting, "both GPU emitters active")
> 	check(combat.visuals[0].hit_flash > 0.0, "source trail retains hit flash")
> 	check((dummy.sprite.material as ShaderMaterial).get_shader_parameter("flash_amount") == 1.0, "target flashes white")
> 	check(impact.get_parent() == world and impact.global_position == dummy.hurtbox.global_position, "impact stays at world contact")
> 	check((impact.sparks.material as ShaderMaterial).get_shader_parameter("energy") > 1.0, "particles retain HDR bloom")
> 	combat.advance_combat(0.05)
> 	check(hits == 1, "multiple sword substeps do not duplicate damage")
> 	combat.request_attack()
> 	combat.advance_combat(combat.chain_time() - 0.28)
> 	combat.advance_combat(0.24)
> 	check(hits == 2, "reversed second sweep hits same target again")
> 	check(get_nodes_in_group("attack_impacts").size() == 2, "consecutive hits preserve independent bursts")
> 	combat.advance_combat(combat.attack_duration())
>
> 	dummy.animation_player.advance(0.12)
> 	dummy.take_damage(data, player)
> 	check(dummy.sprite.frame == 5, "repeated front hit resets frame 6")
> 	player.position.x = -200
> 	dummy.take_damage(data, player)
> 	check(dummy.animation_player.current_animation == "hit_back" and dummy.sprite.frame == 0, "back hit switches immediately to frame 1")
> 	dummy.animation_player.advance(0.1)
> 	dummy.take_damage(data, player)
> 	check(dummy.sprite.frame == 0, "repeated back hit resets frame 1")
> 	dummy.animation_player.advance(1.0)
> 	check(dummy.sprite.frame == 0, "dummy returns to first frame")
> 	var anchored_position := dummy.position
> 	for i in range(50):
> 		dummy.take_damage(data, player)
> 		dummy._physics_process(0.016)
> 	check(dummy.position == anchored_position and dummy.velocity == Vector2.ZERO, "dummy remains anchored without velocity")
> 	check(dummy.current_hp == dummy.max_hp and not dummy.is_queued_for_deletion(), "dummy survives indefinitely")
> 	check(dummy.collision_layer == 4 and player.collision_layer == 2 and player.collision_mask == 1, "body collision layers preserved")
>
> 	player.position = Vector2(-200, 0)
> 	player.get_node("Sprite").flip_h = true
> 	await physics_frame
> 	await physics_frame
> 	var before := hits
> 	combat.current_step = 0
> 	combat._start_attack(1)
> 	combat.advance_combat(0.23)
> 	check(hits == before + 1 and dummy.animation_player.current_animation == "hit_back", "mirrored sword sweep connects from dummy back")
> 	combat.advance_combat(combat.attack_duration())
> 	player.position = Vector2(100, -180)
> 	await physics_frame
> 	await physics_frame
> 	before = hits
> 	combat._start_attack(2)
> 	combat.advance_combat(combat.attack_duration())
> 	check(hits == before, "out of range sweep does not hit")
> 	player.velocity = Vector2(10, 100)
> 	player.can_dash = false
> 	player.dash_cooldown_timer = 0.3
> 	combat._on_hit_confirmed(data, dummy, dummy.global_position)
> 	check(player.velocity.y == -220 and player.can_dash and player.dash_cooldown_timer == 0, "air hit retains bounce and dash refresh")
>
>
> func _test_delta_sampling() -> void:
> 	for fps in [30, 60, 144]:
> 		var attack := fresh_combat()
> 		attack.get_parent().position = Vector2(-100, 0)
> 		attack.body_sprite.flip_h = false
> 		var before := hits
> 		attack.request_attack()
> 		var elapsed := 0.0
> 		while elapsed < attack.attack_duration() - 0.000001:
> 			var delta := minf(1.0 / fps, attack.attack_duration() - elapsed)
> 			attack.advance_combat(delta)
> 			elapsed += delta
> 		check(hits == before + 1, "sword hits once at %d Hz without skipping active substeps" % fps)
> 		check(not attack.is_attacking, "source duration remains stable at %d Hz" % fps)
> 		check(attack.visuals[0].source_tick == 41, "same final source pose at %d Hz" % fps)
> 		attack.get_parent().queue_free()
>
>
> func _test_arbitration() -> void:
> 	var a := Node2D.new()
> 	var b := Node2D.new()
> 	a.position = Vector2(900, -200)
> 	b.position = a.position
> 	world.add_child(a)
> 	world.add_child(b)
> 	var player_box := _box(a, 8, 80)
> 	var enemy_box := _box(b, 16, 40)
> 	var player_hurt := Hurtbox.new()
> 	player_hurt.owner_actor = a
> 	player_hurt.collision_layer = 32
> 	player_hurt.monitoring = false
> 	a.add_child(player_hurt)
> 	var collision := CollisionShape2D.new()
> 	collision.shape = RectangleShape2D.new()
> 	collision.shape.size = Vector2(30, 30)
> 	player_hurt.add_child(collision)
> 	await physics_frame
> 	await physics_frame
> 	player_box.activate()
> 	enemy_box.activate()
> 	player_box._physics_process(0.0)
> 	check(not player_box.active and not enemy_box.active, "clash cancels both weapons")
> 	var parries := [0]
> 	player_hurt.parried.connect(func(_d: AttackData, _a: Node2D, _p: Vector2): parries[0] += 1)
> 	player_hurt.is_parrying = true
> 	player_box.activate()
> 	enemy_box.activate()
> 	player_box._physics_process(0.0)
> 	check(parries[0] == 1 and not enemy_box.active and player_box.active, "parry takes precedence over clash")
> 	player_hurt.is_parrying = false
> 	player_hurt.is_invincible = true
> 	check(not player_hurt.receive_hit(AttackData.new(), b, b.position), "invincibility rejects damage")
> 	a.queue_free()
> 	b.queue_free()
>
>
> func _box(actor: Node2D, layer: int, mask: int) -> Hitbox:
> 	var box := Hitbox.new()
> 	box.owner_actor = actor
> 	box.attack_data = AttackData.new()
> 	box.collision_layer = layer
> 	box.collision_mask = mask
> 	var collision := CollisionShape2D.new()
> 	collision.name = "CollisionShape2D"
> 	collision.shape = RectangleShape2D.new()
> 	collision.shape.size = Vector2(30, 30)
> 	box.add_child(collision)
> 	actor.add_child(box)
> 	box.set_physics_process(false)
> 	return box
>
>
> func _test_enemy_base() -> void:
> 	var enemy := EnemyBase.new()
> 	world.add_child(enemy)
> 	enemy.set_physics_process(false)
> 	enemy.on_parried(player)
> 	enemy.take_damage(AttackData.new(), player)
> 	check(enemy.state == EnemyBase.State.STAGGERED and enemy.current_hp == 15, "enemy parry stagger and 1.5 multiplier preserved")
> 	enemy.take_damage(AttackData.new(), player)
> 	check(enemy.state == EnemyBase.State.DEAD and enemy.is_queued_for_deletion(), "enemy base dies at zero HP")
>
>
> func _blood_count() -> int:
> 	var count := 0
> 	for node in world.get_children():
> 		if node is GPUParticles2D:
> 			count += 1
> 	return count
> ''', encoding='utf-8', newline='\n')
> print('Updated regression checks with independent C# source traces and delta-rate collision checks.')
> '@ | python -
> $combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"`
> - Ran `Get-Content docs\combat.md; Get-ChildItem assets\vfx\meac -Name; git diff --check; Get-Content tests\combat_test.gd | Select-Object -First 80`
> - Wrote `./tests/combat_test.gd` (+18 -0)
> - Ran `$referenceAssets = @(@{Source='C:\Users\21145\Desktop\GameJamRefResources\MEAC\Images\KnifeLight\MeleeProj\Knife1.png';Target='assets\vfx\meac\knife1.png'},@{Source='C:\Users\21145\Desktop\GameJamRefResources\MEAC\Projectiles\MeleeProj\Images\Color_Tera.png';Target='assets\vfx\meac\color_tera.png'},@{Source='C:\Users\21145\Desktop\GameJamRefResources\MEAC\Projectiles\MeleeProj\Vanilla\ItemTex\I_757.png';Target='assets\vfx\meac\terra_blade.png'}); foreach ($assetPair in $referenceAssets) { $sourceHash = (Get-FileHash -LiteralPath $assetPair.Source -Algorithm SHA256).Hash; $targetHash = (Get-FileHash -LiteralPath $assetPair.Target -Algorithm SHA256).Hash; if ($sourceHash -ne $targetHash) { throw "Asset mismatch: $($assetPair.Target)" }; Write-Output "$($assetPair.Target) SHA256=$targetHash (identical)" }`
> - Ran ````@'
> from pathlib import Path
> Path('docs/combat.md').write_text('''# 两段普攻与测试假人
>
> ## MEAC TerraBlade 第一段挥刀移植
>
> 参考用户提供的 `C:/Users/21145/Desktop/GameJamRefResources/MEAC`，移植普通模式 `mode == 0, attackType == 0` 的挥刀运动、剑身绘制、拖尾与近战判定。第一段自上而下，第二段对同一实现作竖直镜像，自下而上；两段之间保留剑身当前位置供下一次准备动作使用。现有命中闪光、血液、192 粒子反馈与 HDR Bloom 保留。
>
> 源码对照：
>
> | 来源 | 对应实现 |
> | --- | --- |
> | `MEAC.Projectiles.MeleeProj.Vanilla.HardMode/TerraBlade.cs:21–43` | scale=1.2、Trail 着色 pass、1.1×factor 透明度、NonPremultiplied 混合、Color_Tera 色阶 |
> | `TerraBlade.cs:479–512` | 普通模式第一段准备、挥出、收势与下一段时机 |
> | `MEAC.Projectiles.MeleeProj/MeleeProj.cs:89–107,183–298` | extraUpdates=1、AI 更新顺序、30 条剑身历史 |
> | `MeleeProj.cs:392–419,429–558` | 剑身 10%–100% 线段近战判定、剑身贴图锚点及缩放、历史内外顶点条带 |
> | `MEAC/Helper.cs:565–577,742–765` | FNA 行向量矩阵旋转、500 单位视距三维透视投影 |
> | `Effects/KnifeLight.fx` 的 `Trail` pass | 形状图 × 色阶图(shape.r×weight) × weight，包含原 alpha |
>
> 移植代码在 `player/terra_blade_swing.gd`、`player/slash_visual.gd` 与 `assets/shaders/slash.gdshader`。刀光使用真实剑身方向的历史记录，不再使用旧的固定圆弧、手调缓动、径向厚度或人为消散曲线。每条记录的内顶点位于剑长的 15%，外顶点位于剑尖；新记录推入时旧记录后移，顶点的年龄与径向权重决定拖尾亮度。单次动作最多保留 30 条记录。
>
> ### 时间换算与 Godot 适配
>
> Terraria 游戏更新为 60 Hz，但该近战弹幕设置 `extraUpdates = 1`，因此无额外攻速增益时实际为 **120 次 AI 更新/秒**。不能把源码的 Timer 直接按 60 Hz 换算。
>
> - Timer 0–19：准备。对目标向量执行源码的 0.08 插值并沿原方向增加 3 单位；此时显示剑身，不生成拖尾，也不造成伤害。
> - Timer 20：沿用准备姿势，开始记录拖尾。
> - Timer 21–34：每次更新旋转 0.35 弧度，使用半径 120、倾角 -0.8、视距 500 的三维透视投影计算剑身方向。共 14 次更新，约 0.1167 秒。
> - Timer 35–40：保持最后剑身位置，继续更新历史记录，形成源码自身的拖尾衰减。
> - Timer 41（源码 Timer > 40）：允许预输入的下一段开始。
> - 默认完整动作时间为 42/120 = **0.35 秒**；下一段衔接点为 41/120 ≈ **0.3417 秒**。为还原源码，不再沿用旧 0.25 秒刀光的第 5 帧起点。
>
> `AnimationPlayer` 根据传入的 delta 连续推进时间；渲染按其时间采样原始 120 Hz 轨迹。控制器也逐个处理被跨过的原始采样点，因此 30、60、144 Hz 的调用都能保留快速挥剑的判定，不会只检测低帧率下最后一个剑身姿势。攻击判定改为随剑身转动的粗线段（Godot 用宽 22.5 的胶囊形模拟），准备和收势期间关闭，每刀对同一角色只结算一次。
>
> FNA 的三角条带拆成 Godot 的等价索引三角形；源码第三个纹理坐标的权重改由顶点 varying 传入片元着色器，仍先在顶点计算再插值。原式完成颜色运算后转为 Godot HDR 2D 的线性颜色；`Slash Glow Energy` 负责现有 Bloom 的 HDR 亮度倍率，设为 1 可查看不额外放大发光的基础颜色。两者采用原来的非预乘 alpha 混合。
>
> ### 素材
>
> 以下贴图直接复制到 `assets/vfx/meac/`，SHA-256 已核对与用户提供的文件一致：
>
> - `knife1.png` ← `Images/KnifeLight/MeleeProj/Knife1.png`
> - `color_tera.png` ← `Projectiles/MeleeProj/Images/Color_Tera.png`
> - `terra_blade.png` ← `Projectiles/MeleeProj/Vanilla/ItemTex/I_757.png`
>
> 此处移植对象为普通第一挥的近战表现。模组的蓄力、剑气弹幕、TerraSeed 和后续特殊招式不属于当前两段普攻实现。
>
> ## 输入、调参与命中反馈
>
> - `attack` 现有映射为 J。每次按下触发一条指令；按住不自动连击。
> - 保留预输入：前两个时序节拍内的第二次按下忽略，之后可缓存一条攻击指令；在源码的衔接时机进入另一段。两段始终 1→2→1 循环，没有独立的收尾冷却。
> - 完整动作结束后默认仍有 0.1 秒续段窗口；超时从第一段开始。
> - `player.tscn → BasicAttack → Basic Attack`：`Frame Duration` 默认 0.07，五个节拍合计 0.35 秒，对应原版无额外攻速的第一挥；修改该值会等比缩放完整动作的时间。`Combo Followup Window` 默认 0.1；`Attack Data` 调整伤害。
> - `TerraBlade (MEAC)`：`Weapon Scale` 默认 1.2，等于源码 TerraBlade 在 item.scale=1 时的基础缩放；`Slash Glow Energy` 默认 3.2，与现有 Bloom 配合。旧的弧度、厚度、消散指数调节项已移除，避免再改变源码的拖尾形状。
> - `Hit Feedback`：`Impact Particle Count` 默认 192（32–512），约七成为高速火花，剩余为较慢光屑；`Impact Glow Energy` 默认 5。每次真实命中生成独立世界空间特效，自动回收，连续挥刀不会清掉已有粒子。
> - 命中时刀光短暂提亮、目标闪白、命中点出现十字闪光和蓝青色发光粒子，同时保留红色血液喷溅。
> - 项目开启 HDR 2D，`main.tscn → WorldEnvironment → Environment → Glow` 调整后处理泛光。
> - 空中命中仍给予 -220 竖直速度并刷新空中跳跃与冲刺资源。
>
> ## 通用战斗组件与假人
>
> `common/` 提供 AttackData、Hitbox、Hurtbox；仲裁顺序为弹反、拼刀、伤害。被拼刀抵消或被弹反的挥刀，在剩余采样中保持取消。后续加入 Events 单例后会自动发出文档约定的事件。
>
> `EnemyBase` 提供血量、击退、死亡、弹反后 1.2 秒硬直及硬直期间 1.5 倍承伤。`DummyEnemy` 在 main 左侧地面 (-150, 0)，无限存活，无重力、移动或击退。默认正面朝右；正面受击播放第 6–11 帧，背面播放第 1–5 帧；再命中会从相应起始帧重播，结束保持第 1 帧。
>
> ## 回归验证
>
> Godot 4.7.2 无界面检查：
>
> ```powershell
> & 'D:\\SteamLibrary\\steamapps\\common\\Godot Engine\\godot.windows.opt.tools.64.exe' --headless --path . --script res://tests/combat_test.gd
> ```
>
> 独立的 C# float32 参考记录来自 `tests/meac_terra_blade_reference.cs`，直接按 FNA 行向量矩阵与源参数计算 42 次更新，不加载或执行模组 DLL。GDScript 的剑身向量、弹幕中心、历史记录和网格顶点逐点与该记录比较。检查还覆盖输入、连段、30/60/144 Hz 命中一致性、碰撞取消、假人反馈和粒子回收。重新生成记录：
>
> ```powershell
> .\\tests\\generate_meac_reference.ps1
> ```
>
> 实机图形检查使用项目 Forward+ / D3D12 渲染器：
>
> ```powershell
> & 'D:\\SteamLibrary\\steamapps\\common\\Godot Engine\\godot.windows.opt.tools.64.exe' --path . --script res://tests/combat_vfx_preview.gd
> ```
>
> 截图保存到 `.godot/vfx_previews/`。`slash_progression.png` 从左到右依时间排列，上排下劈、下排上挑；另包含命中、Bloom 对照和清理后的画面。
> ''',encoding='utf-8',newline='\n')
> Path('assets/vfx/meac/README.md').write_text('''# MEAC reference assets
>
> Copied without pixel modification from the user-supplied MEAC extraction at
> `C:/Users/21145/Desktop/GameJamRefResources/MEAC` for the TerraBlade swing port.
>
> | Local file | Original resource |
> | --- | --- |
> | `knife1.png` | `Images/KnifeLight/MeleeProj/Knife1.png` |
> | `color_tera.png` | `Projectiles/MeleeProj/Images/Color_Tera.png` |
> | `terra_blade.png` | `Projectiles/MeleeProj/Vanilla/ItemTex/I_757.png` |
>
> The source swing is normal-mode `TerraBlade.Attack`, attackType 0. Its trail
> uses `Effects/KnifeLight.fx`, pass `Trail`, and the inner/outer history strip
> from `MeleeProj.DrawTrail`. See `docs/combat.md` for the source mapping and
> FNA-to-Godot timing, matrix, color and topology adaptations.
> ''',encoding='utf-8',newline='\n')
> print('Documented exact source parameters, asset provenance and engine adaptations.')
> '@ | python -
> $combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"````
>
> </details>
>
> 校验已通过：42 个原始 AI 采样点及拖尾网格与独立 C# 记录一致，30、60、144 Hz 的调用均能正确命中，连段、碰撞取消和假人反馈共 234 项检查全部通过。
>
> 默认一刀现在约为源码对应的 `0.35s`，包含原本的准备与收势；原有 `0.1s` 续段窗口仍保留。实机图也已确认第一段下斩、第二段上挑，以及原模组贴图生成的拖尾。
>
> <details><summary>Ran a command</summary>
>
> - Ran `git diff --check; Get-Content .godot\combat_test.log,.godot\vfx_preview.log; rg --files player tests assets\vfx\meac; git diff --stat`
>
> </details>
</details>

已按 MEAC **普通模式 TerraBlade 第一挥**移植准备动作、透视轨迹、30 次历史拖尾和原着色公式，并复制使用原模组贴图。

- 第一段上往下，第二段下往上。
- 按 `extraUpdates = 1` 的 **120 次 AI/秒**换算 `delta`，默认每刀约 **0.35 秒**。
- 保留命中反馈、Bloom、预输入和 `0.1s` 续段窗口。

**234 项检查通过**，包含独立 C# 轨迹对照及不同帧率下的命中验证。源码对应关系见 [combat.md](./docs/combat.md)。

实机时序：上排下斩，下排上挑。

![MEAC 挥刀移植预览](./.godot/vfx_previews/slash_progression.png)

> 泰拉之刃仅仅是用来参考的，你不需要直接把整个泰拉之刃搬进来。现在，进行一些修改：
>
> - 取消攻击前摇
> - 攻击时不显示泰拉之刃剑身，只显示刀光
> - 攻击扫过的区域添加粒子效果
> - 攻击命中时加入顿帧反馈和细微的震屏反馈
>
> 另外，目前的特效有一些问题，请你修改：
>
> - 向右攻击时拖尾正常显示绿色，但向左攻击时拖尾有一大块是白色（如图所示）
> - 刀光在停止攻击的那一刻立刻消失了，即如果某段攻击后不接下一段攻击，那么该段攻击结束后原本还有一大段的刀光拖尾会立刻消失，没有预想中的淡出效果。你可以尝试将刀光与角色解耦，每次挥刀都是实例化一个新的刀光对象。当然如果你有更好的方案也可以不按照我的方案执行。
>
> User context
>
> Images:
> - `~/AppData/Local/Temp/codex-clipboard-8f65b07a-1717-4a9f-9c0f-d7365f38f014.png`

<details><summary>11 previous messages</summary>

> 我会去掉前摇和剑身，让刀光在攻击结束后独立淡出，并加入挥砍路径粒子、命中顿帧和轻微震屏。也会检查左向攻击出现大片白色的原因。
>
> Viewed an image
>
> <details><summary>Ran 2 commands</summary>
>
> - Ran `Get-Content tests\combat_test.gd,tests\combat_vfx_preview.gd`
> - Ran `Get-Content player\basic_attack.gd,player\slash_visual.gd,player\terra_blade_swing.gd,assets\shaders\slash.gdshader,player\basic_attack.tscn,ui\main.tscn,common\attack_impact.gd,common\attack_data.gd; rg --files -g AGENTS.md -g '*juice*' -g '*camera*'; git status --short`
>
> </details>
>
> 代码里有两个直接相关的问题：命中时会把整片刀光混成白色，左侧假人恰好更容易触发这个效果；攻击结束时又会直接隐藏刀光节点。
>
> 我会让命中提亮保留绿色，把白色闪光限制在命中点；同时改为每刀创建独立对象，挥砍结束后留在原地，逐步衰减并回收拖尾。
>
> <details><summary>Ran 3 commands</summary>
>
> - Ran `@'
> from pathlib import Path
> Path('player/slash_visual.gd').write_text('''class_name SlashVisual
> extends MeshInstance2D
>
> const SLASH_SHADER := preload("res://assets/shaders/slash.gdshader")
> const SHAPE := preload("res://assets/vfx/meac/knife1.png")
> const PALETTE := preload("res://assets/vfx/meac/color_tera.png")
> const SWEEP_PARTICLES := preload("res://common/sweep_particles.tscn")
> const PLAYBACK_TICKS := TerraBladeSwing.TICK_COUNT - TerraBladeSwing.FIRST_ACTIVE_TICK
>
> @export_range(0.0, 1.0) var phase: float = 0.0:
> 	set(value):
> 		phase = value
> 		if is_node_ready() and not released:
> 			_apply_pose()
>
> var hit_flash: float = 0.0
> var swing: TerraBladeSwing
> var direction: float = 1.0
> var slash_scale: float = 1.2
> var source_tick: int = TerraBladeSwing.FIRST_ACTIVE_TICK
> var main_vector := Vector2.ZERO
> var center_offset := Vector2.ZERO
> var follow_actor: Node2D
> var fade_duration: float = 0.2
> var sweep_particle_count: int = 112
> var released: bool = false
> var trail_opacity: float = 1.0
> var emitted_particle_count: int = 0
> var _fade_elapsed: float = 0.0
> var _history_elapsed: float = 0.0
> var _last_emitted_tick: int = TerraBladeSwing.FIRST_ACTIVE_TICK - 1
> var _tail_history := PackedVector2Array()
> var _particles: GPUParticles2D
>
> @onready var animation_player: AnimationPlayer = $AnimationPlayer
>
>
> func _ready() -> void:
> 	add_to_group("slash_effects")
> 	material = ShaderMaterial.new()
> 	(material as ShaderMaterial).shader = SLASH_SHADER
> 	(material as ShaderMaterial).set_shader_parameter("blade_shape", SHAPE)
> 	(material as ShaderMaterial).set_shader_parameter("color_palette", PALETTE)
> 	_particles = SWEEP_PARTICLES.instantiate() as GPUParticles2D
> 	_particles.amount = maxi(1, sweep_particle_count)
> 	add_child(_particles)
> 	swing = TerraBladeSwing.new()
> 	_follow_owner()
> 	_apply_pose()
>
>
> func start(duration: float, glow_energy: float) -> void:
> 	(material as ShaderMaterial).set_shader_parameter("energy", glow_energy)
> 	animation_player.speed_scale = 0.25 / duration
> 	animation_player.play("slash")
> 	animation_player.advance(0.0)
>
>
> func _physics_process(delta: float) -> void:
> 	if not released:
> 		if not is_instance_valid(follow_actor):
> 			release()
> 		else:
> 			_follow_owner()
> 	if released:
> 		advance_tail(delta)
>
>
> func _follow_owner() -> void:
> 	if is_instance_valid(follow_actor):
> 		global_position = follow_actor.global_position + Vector2(0.0, -28.0)
>
>
> func advance_active(delta: float) -> void:
> 	if released:
> 		return
> 	_follow_owner()
> 	advance_feedback(delta)
> 	animation_player.advance(delta)
>
>
> func release() -> void:
> 	if released:
> 		return
> 	_follow_owner()
> 	released = true
> 	follow_actor = null
> 	animation_player.pause()
> 	_tail_history = swing.histories[source_tick].duplicate()
>
>
> func advance_tail(delta: float) -> void:
> 	_fade_elapsed += delta
> 	advance_feedback(delta)
> 	_history_elapsed += delta
> 	while _history_elapsed >= 1.0 / TerraBladeSwing.AI_RATE:
> 		_history_elapsed -= 1.0 / TerraBladeSwing.AI_RATE
> 		# Retire the oldest moving samples; this also shortens the tail naturally.
> 		if not _tail_history.is_empty():
> 			_tail_history.insert(0, swing.vectors[source_tick])
> 			_tail_history.resize(swing.histories[source_tick].size())
> 	trail_opacity = pow(1.0 - clampf(_fade_elapsed / fade_duration, 0.0, 1.0), 1.6)
> 	(material as ShaderMaterial).set_shader_parameter("trail_opacity", trail_opacity)
> 	_build_history_mesh(_tail_history)
> 	# Leave the node alive long enough for its world-space sweep particles.
> 	if _fade_elapsed >= maxf(fade_duration, 0.45):
> 		queue_free()
>
>
> func flash_hit() -> void:
> 	hit_flash = 1.0
> 	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)
>
>
> func advance_feedback(delta: float) -> void:
> 	hit_flash = maxf(0.0, hit_flash - delta / 0.085)
> 	(material as ShaderMaterial).set_shader_parameter("hit_flash", hit_flash)
>
>
> func is_active_pose() -> bool:
> 	return not released and source_tick <= TerraBladeSwing.LAST_ACTIVE_TICK
>
>
> func _apply_pose() -> void:
> 	# Skip preparation: the first rendered pose is the first active source cut.
> 	source_tick = mini(TerraBladeSwing.TICK_COUNT - 1, TerraBladeSwing.FIRST_ACTIVE_TICK
> 		+ floori(phase * PLAYBACK_TICKS + 0.00001))
> 	main_vector = swing.vectors[source_tick] * Vector2(1.0, direction)
> 	center_offset = swing.centers[source_tick] * Vector2(1.0, direction)
> 	_build_history_mesh(swing.histories[source_tick])
> 	_emit_sweep_particles()
>
>
> func _emit_sweep_particles() -> void:
> 	var last_active := mini(source_tick, TerraBladeSwing.LAST_ACTIVE_TICK)
> 	var active_ticks := TerraBladeSwing.LAST_ACTIVE_TICK - TerraBladeSwing.FIRST_ACTIVE_TICK + 1
> 	for tick in range(_last_emitted_tick + 1, last_active + 1):
> 		var budget := roundi(float(tick - TerraBladeSwing.FIRST_ACTIVE_TICK + 1)
> 			/ active_ticks * sweep_particle_count)
> 		var current := swing.vectors[tick] * Vector2(1.0, direction)
> 		var previous := swing.vectors[tick - 1] * Vector2(1.0, direction)
> 		var center := swing.centers[tick] * Vector2(1.0, direction)
> 		while emitted_particle_count < budget:
> 			var path := previous.lerp(current, randf()) * randf_range(0.25, 0.98) * slash_scale
> 			var world_point := to_global(center + path)
> 			var tangent := global_transform.basis_xform((current - previous).normalized())
> 			var velocity := tangent * randf_range(20.0, 65.0) + Vector2(randf_range(-8.0, 8.0), -8.0)
> 			var color := Color(0.18, 0.85, 0.05, 1.0).lerp(Color(0.8, 1.0, 0.1, 1.0), randf())
> 			_particles.emit_particle(Transform2D(0.0, world_point), velocity, color, Color(),
> 				GPUParticles2D.EMIT_FLAG_POSITION | GPUParticles2D.EMIT_FLAG_VELOCITY | GPUParticles2D.EMIT_FLAG_COLOR)
> 			emitted_particle_count += 1
> 	_last_emitted_tick = last_active
>
>
> func _build_history_mesh(history: PackedVector2Array) -> void:
> 	if history.size() < 2:
> 		mesh = null
> 		return
> 	var vertices := PackedVector2Array()
> 	var uvs := PackedVector2Array()
> 	var indices := PackedInt32Array()
> 	for j in range(history.size()):
> 		var vector := history[j] * Vector2(1.0, direction)
> 		var factor := 1.0 - float(j) / history.size()
> 		vertices.append(center_offset + vector * 0.15 * slash_scale)
> 		vertices.append(center_offset + vector * slash_scale)
> 		uvs.append(Vector2(factor, 1.0))
> 		uvs.append(Vector2(factor, 0.0))
> 		if j > 0:
> 			var a := (j - 1) * 2
> 			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
> 	var arrays := []
> 	arrays.resize(Mesh.ARRAY_MAX)
> 	arrays[Mesh.ARRAY_VERTEX] = vertices
> 	arrays[Mesh.ARRAY_TEX_UV] = uvs
> 	arrays[Mesh.ARRAY_INDEX] = indices
> 	var ribbon := ArrayMesh.new()
> 	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
> 	mesh = ribbon
> ''',encoding='utf-8',newline='\n')
> Path('player/slash_effect.tscn').write_text('''[gd_scene format=3]
>
> [ext_resource type="Script" path="res://player/slash_visual.gd" id="1"]
>
> [sub_resource type="Animation" id="Animation_slash"]
> resource_name = "slash"
> length = 0.25
> tracks/0/type = "value"
> tracks/0/path = NodePath(".:phase")
> tracks/0/interp = 1
> tracks/0/update = 0
> tracks/0/keys = {"times": PackedFloat32Array(0, 0.25), "transitions": PackedFloat32Array(1, 1), "update": 0, "values": [0.0, 1.0]}
>
> [sub_resource type="AnimationLibrary" id="Library_slash"]
> _data = {&"slash": SubResource("Animation_slash")}
>
> [node name="SlashEffect" type="MeshInstance2D" groups=["slash_effects"]]
> z_index = 3
> script = ExtResource("1")
>
> [node name="AnimationPlayer" type="AnimationPlayer" parent="."]
> callback_mode_process = 2
> libraries = {&"": SubResource("Library_slash")}
> ''',encoding='utf-8',newline='\n')
> Path('common/sweep_particles.tscn').write_text('''[gd_scene format=3]
>
> [ext_resource type="Shader" path="res://assets/shaders/impact_spark.gdshader" id="1"]
>
> [sub_resource type="ShaderMaterial" id="Glow"]
> shader = ExtResource("1")
> shader_parameter/energy = 2.8
>
> [sub_resource type="Gradient" id="White"]
> colors = PackedColorArray(1, 1, 1, 1, 1, 1, 1, 1)
>
> [sub_resource type="GradientTexture2D" id="ParticleTexture"]
> gradient = SubResource("White")
> width = 5
> height = 11
>
> [sub_resource type="Curve" id="Shrink"]
> _data = [Vector2(0, 1), 0.0, 0.0, 0, 0, Vector2(1, 0), 0.0, 0.0, 0, 0]
>
> [sub_resource type="CurveTexture" id="ShrinkTexture"]
> curve = SubResource("Shrink")
>
> [sub_resource type="ParticleProcessMaterial" id="ParticleProcess"]
> particle_flag_disable_z = true
> particle_flag_align_y = true
> gravity = Vector3(0, 18, 0)
> damping_min = 25.0
> damping_max = 45.0
> scale_min = 0.25
> scale_max = 0.65
> scale_curve = SubResource("ShrinkTexture")
>
> [node name="SweepParticles" type="GPUParticles2D"]
> material = SubResource("Glow")
> texture_filter = 2
> emitting = false
> amount = 112
> process_material = SubResource("ParticleProcess")
> texture = SubResource("ParticleTexture")
> lifetime = 0.32
> local_coords = false
> visibility_rect = Rect2(-240, -240, 480, 480)
> ''',encoding='utf-8',newline='\n')
> p=Path('assets/shaders/slash.gdshader')
> s=p.read_text(encoding='utf-8').replace('uniform float hit_flash = 0.0;', 'uniform float hit_flash = 0.0;\nuniform float trail_opacity = 1.0;')
> s=s.replace('\trgb = mix(rgb, vec3(1.0), hit_flash * 0.8);\n\tCOLOR = vec4(rgb * energy * (1.0 + hit_flash * 1.7), trail.a);', '\t// Preserve the palette on hit. White contact flashes belong to AttackImpact;\n\t// whitening the whole strip made left-side dummy hits look like a mirror bug.\n\tCOLOR = vec4(rgb * energy * (1.0 + hit_flash * 0.25), trail.a * trail_opacity);')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('player/basic_attack.tscn')
> s=p.read_text(encoding='utf-8')
> s=s.replace('[ext_resource type="Script" path="res://player/slash_visual.gd" id="4"]\n','')
> a=s.index('[sub_resource type="Animation"')
> b=s.index('[node name="BasicAttack"',a)
> s=s[:a]+s[b:]
> for slot in ['SlashA','SlashB']:
>     a=s.index('[node name="Visual" type="MeshInstance2D" parent="'+slot+'"]')
>     b=s.index('[node name="Hitbox"',a)
>     s=s[:a]+s[b:]
> p.write_text(s,encoding='utf-8',newline='\n')
> print('Created independent slash instances, clipped out preparation, removed weapon rendering and added sweep particles.')
> '@ | python -`
> - Ran `@'
> from pathlib import Path
> Path('autoload').mkdir(exist_ok=True)
> Path('autoload/juice.gd').write_text('''extends Node
>
> signal attack_pressed_during_hitstop
>
> @export var hitstop_enabled: bool = true
> @export var screen_shake_enabled: bool = true
>
> var hitstop_remaining: float = 0.0
> var shake_remaining: float = 0.0
> var _owns_pause: bool = false
> var _camera: Camera2D
> var _camera_base_offset := Vector2.ZERO
> var _shake_duration: float = 0.0
> var _shake_strength: float = 0.0
> var _shake_clock: float = 0.0
>
>
> func _ready() -> void:
> 	process_mode = Node.PROCESS_MODE_ALWAYS
>
>
> func hitstop(duration: float = 0.035) -> void:
> 	if not hitstop_enabled or duration <= 0.0:
> 		return
> 	# Do not take ownership of a pause initiated by a menu or another system.
> 	if get_tree().paused and not _owns_pause:
> 		return
> 	hitstop_remaining = maxf(hitstop_remaining, duration)
> 	_owns_pause = true
> 	get_tree().paused = true
>
>
> func shake(intensity: float = 1.2, duration: float = 0.1) -> void:
> 	if not screen_shake_enabled or intensity <= 0.0 or duration <= 0.0:
> 		return
> 	var camera := get_viewport().get_camera_2d()
> 	if camera == null:
> 		return
> 	if camera != _camera or shake_remaining <= 0.0:
> 		_restore_camera()
> 		_camera = camera
> 		_camera_base_offset = camera.offset
> 		_shake_clock = 0.0
> 	_shake_strength = maxf(_shake_strength, intensity)
> 	_shake_duration = maxf(shake_remaining, duration)
> 	shake_remaining = _shake_duration
>
>
> func _input(event: InputEvent) -> void:
> 	# SceneTree pause freezes actors, animations and GPU particles, but a brief
> 	# hitstop must not swallow attack presses that fall inside the buffer window.
> 	if _owns_pause and event.is_action_pressed("attack") and not event.is_echo():
> 		attack_pressed_during_hitstop.emit()
>
>
> func _process(delta: float) -> void:
> 	if _owns_pause:
> 		hitstop_remaining = maxf(0.0, hitstop_remaining - delta)
> 		if hitstop_remaining <= 0.0:
> 			_owns_pause = false
> 			get_tree().paused = false
> 	if shake_remaining > 0.0:
> 		shake_remaining = maxf(0.0, shake_remaining - delta)
> 		_shake_clock += delta
> 		if is_instance_valid(_camera):
> 			var envelope := pow(shake_remaining / _shake_duration, 2.0)
> 			_camera.offset = _camera_base_offset + Vector2(sin(_shake_clock * 140.0),
> 				cos(_shake_clock * 173.0)) * _shake_strength * envelope
> 			_camera.force_update_scroll()
> 		if shake_remaining <= 0.0:
> 			_restore_camera()
>
>
> func _restore_camera() -> void:
> 	if is_instance_valid(_camera):
> 		_camera.offset = _camera_base_offset
> 		_camera.force_update_scroll()
> 	_camera = null
> 	_shake_strength = 0.0
>
>
> func _exit_tree() -> void:
> 	_restore_camera()
> 	if _owns_pause:
> 		get_tree().paused = false
> ''',encoding='utf-8',newline='\n')
> p=Path('project.godot')
> s=p.read_text(encoding='utf-8')
> if '[autoload]' not in s:
>     s=s.replace('[display]', '[autoload]\n\nJuice="*res://autoload/juice.gd"\n\n[display]',1)
> p.write_text(s,encoding='utf-8',newline='\n')
> Path('player/basic_attack.gd').write_text('''class_name BasicAttack
> extends Node2D
>
> const IMPACT_SCENE := preload("res://common/attack_impact.tscn")
> const SLASH_SCENE := preload("res://player/slash_effect.tscn")
>
> signal attack_started(step: int)
> signal attack_finished(step: int)
>
> @export_group("Basic Attack")
> ## Five timing beats, starting at the first active source pose (no preparation).
> @export_range(0.02, 0.15, 0.005) var frame_duration: float = 0.035
> @export_range(0.0, 0.5, 0.005) var combo_followup_window: float = 0.1
> @export var attack_data: AttackData
>
> @export_group("Slash")
> @export_range(0.25, 3.0, 0.05) var slash_scale: float = 1.2
> @export_range(1.0, 8.0, 0.1) var slash_glow_energy: float = 3.2
> @export_range(0.05, 0.6, 0.01) var trail_fade_duration: float = 0.2
> @export_range(0, 256, 16) var sweep_particle_count: int = 112
> @export_group("Hit Feedback")
> @export_range(32, 512, 16) var impact_particle_count: int = 192
> @export_range(1.0, 10.0, 0.1) var impact_glow_energy: float = 5.0
> @export_range(0.0, 0.1, 0.005) var hitstop_duration: float = 0.035
> @export_range(0.0, 4.0, 0.1) var hit_shake_intensity: float = 1.2
> @export_range(0.0, 0.3, 0.01) var hit_shake_duration: float = 0.1
>
> var current_step: int = 0
> var is_attacking: bool = false
> var _elapsed: float = 0.0
> var _followup_left: float = 0.0
> var _queued: bool = false
> var _chain_boundary_reached: bool = false
> var _strike_cancelled: Array[bool] = [false, false]
>
> @onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
> @onready var body_sprite: Sprite2D = actor.get_node("Sprite")
> @onready var slashes: Array[Node2D] = [$SlashA, $SlashB]
> var visuals: Array[SlashVisual] = [null, null]
> @onready var hitboxes: Array[Hitbox] = [$SlashA/Hitbox, $SlashB/Hitbox]
>
>
> func _ready() -> void:
> 	for i in range(2):
> 		hitboxes[i].owner_actor = actor
> 		hitboxes[i].hit_confirmed.connect(_on_hit_confirmed)
> 		hitboxes[i].clashed.connect(func(_other: Hitbox, _pos: Vector2): _strike_cancelled[i] = true)
> 		hitboxes[i].attack_parried.connect(func(_other: Node2D, _pos: Vector2): _strike_cancelled[i] = true)
> 		hitboxes[i].set_physics_process(false)
> 	Juice.attack_pressed_during_hitstop.connect(request_attack)
>
>
> func _physics_process(delta: float) -> void:
> 	if Input.is_action_just_pressed("attack"):
> 		request_attack()
> 	advance_combat(delta)
>
>
> func request_attack() -> void:
> 	if not is_attacking:
> 		_start_attack(3 - current_step if _followup_left > 0.0 else 1)
> 	elif _elapsed + 0.000001 >= frame_duration * 2.0:
> 		if _chain_boundary_reached:
> 			_start_attack(3 - current_step)
> 		else:
> 			_queued = true
>
>
> func attack_duration() -> float:
> 	return frame_duration * 5.0
>
>
> func chain_time() -> float:
> 	return frame_duration * 4.0
>
>
> func advance_combat(delta: float) -> void:
> 	var remaining := delta
> 	while remaining > 0.000001:
> 		if not is_attacking:
> 			_followup_left = maxf(0.0, _followup_left - remaining)
> 			return
> 		var event_time := attack_duration() if _chain_boundary_reached else chain_time()
> 		var source_step := attack_duration() / SlashVisual.PLAYBACK_TICKS
> 		var next_source_tick := (floori(_elapsed / source_step + 0.00001) + 1) * source_step
> 		var step_delta := minf(remaining, minf(event_time, next_source_tick) - _elapsed)
> 		var i := current_step - 1
> 		visuals[i].advance_active(maxf(0.0, step_delta))
> 		_update_sword_hitbox(i)
> 		_elapsed += step_delta
> 		remaining -= step_delta
> 		if _elapsed + 0.000001 >= event_time:
> 			if not _chain_boundary_reached:
> 				_chain_boundary_reached = true
> 				if _queued:
> 					_start_attack(3 - current_step)
> 			else:
> 				is_attacking = false
> 				hitboxes[i].deactivate()
> 				visuals[i].release()
> 				_followup_left = combo_followup_window
> 				attack_finished.emit(current_step)
> 		# Stop at the contact pose. Do not spend the rest of this tick's delta
> 		# after pausing the scene, or fast substeps would run through the hitstop.
> 		if get_tree().paused:
> 			return
>
>
> func _start_attack(step: int) -> void:
> 	if current_step != 0 and is_instance_valid(visuals[current_step - 1]):
> 		visuals[current_step - 1].release()
> 	for hitbox in hitboxes:
> 		hitbox.deactivate()
> 	current_step = step
> 	is_attacking = true
> 	_elapsed = 0.0
> 	_followup_left = 0.0
> 	_queued = false
> 	_chain_boundary_reached = false
> 	var i := step - 1
> 	var facing := 1.0 if body_sprite.flip_h else -1.0
> 	slashes[i].scale.x = facing
> 	var effect := SLASH_SCENE.instantiate() as SlashVisual
> 	effect.follow_actor = actor
> 	effect.direction = 1.0 if step == 1 else -1.0
> 	effect.slash_scale = slash_scale
> 	effect.fade_duration = trail_fade_duration
> 	effect.sweep_particle_count = sweep_particle_count
> 	effect.scale = Vector2(facing, 1.0)
> 	get_tree().current_scene.add_child(effect)
> 	visuals[i] = effect
> 	effect.start(attack_duration(), slash_glow_energy)
> 	_strike_cancelled[i] = false
> 	hitboxes[i].activate(attack_data)
> 	_update_sword_hitbox(i)
> 	attack_started.emit(step)
>
>
> func _update_sword_hitbox(i: int) -> void:
> 	var visual := visuals[i]
> 	var vector := visual.main_vector * slash_scale
> 	hitboxes[i].position = Vector2(0.0, -28.0) + visual.center_offset + vector * 0.55
> 	hitboxes[i].rotation = vector.angle() - PI / 2.0
> 	var capsule := hitboxes[i].get_node("CollisionShape2D").shape as CapsuleShape2D
> 	capsule.height = maxf(22.5, vector.length() * 0.9 + 22.5)
> 	hitboxes[i].active = (i == current_step - 1 and is_attacking
> 		and visual.is_active_pose() and not _strike_cancelled[i])
> 	if hitboxes[i].active:
> 		hitboxes[i]._physics_process(0.0)
>
>
> func _on_hit_confirmed(data: AttackData, _target: Node2D, hit_pos: Vector2) -> void:
> 	visuals[current_step - 1].flash_hit()
> 	var impact := IMPACT_SCENE.instantiate() as AttackImpact
> 	impact.particle_count = impact_particle_count
> 	impact.glow_energy = impact_glow_energy
> 	var forward := 1.0 if slashes[current_step - 1].scale.x > 0.0 else -1.0
> 	impact.direction = Vector2(forward, -0.2).normalized()
> 	get_tree().current_scene.add_child(impact)
> 	impact.global_position = hit_pos
> 	if data.resets_air_action and not actor.is_on_floor():
> 		actor.apply_bounce(Vector2(actor.velocity.x, -220.0), true)
> 	Juice.hitstop(hitstop_duration)
> 	Juice.shake(hit_shake_intensity, hit_shake_duration)
> ''',encoding='utf-8',newline='\n')
> print('Integrated immediate attacks, detached fade lifecycle, hitstop and subtle camera shake.')
> '@ | python -`
> - Ran `$godotCheck = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--editor','--import','--quit','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_import.log' -WindowStyle Hidden -PassThru -Wait; Get-Content .godot\combat_import.log; Write-Output "Godot exit code: $($godotCheck.ExitCode)"`
>
> </details>
>
> 主要改动已接上：攻击直接从有效挥砍开始，不再显示剑身；每刀都有独立拖尾和路径粒子，结束后固定在世界中淡出。命中顿帧默认 `35ms`，震屏默认约 `1.2` 像素，都可在 Inspector 调节。
>
> 接下来会专门验证左右刀光的颜色、停手与连续连段时的淡出，以及顿帧期间的攻击预输入。
>
> <details><summary>Ran 4 commands</summary>
>
> - Ran `@'
> from pathlib import Path
> p=Path('tests/combat_test.gd')
> s=p.read_text(encoding='utf-8')
> s=s.replace('\tcheck(combat.visuals[0].material != combat.visuals[1].material, "independent slash materials")\n','')
> s=s.replace('\tcheck(root.use_hdr_2d', '\tJuice.hitstop_enabled = false\n\tJuice.screen_shake_enabled = false\n\tcheck(root.use_hdr_2d',1)
> s=s.replace('\t_test_sword_cancellation()\n', '\t_test_sword_cancellation()\n\tawait _test_detached_tails()\n',1)
> s=s.replace('\t_test_enemy_base()\n', '\t_test_enemy_base()\n\tawait _test_hitstop_and_shake()\n',1)
> s=s.replace('\tcheck(get_nodes_in_group("attack_impacts").is_empty(), "impact bursts clean up")', '\tcheck(get_nodes_in_group("attack_impacts").is_empty(), "impact bursts clean up")\n\tcheck(get_nodes_in_group("slash_effects").is_empty(), "all independent slash instances clean up")')
> s=s.replace('42.0 / 120.0), "default source duration includes extraUpdates"', '21.0 / 120.0), "default duration excludes source windup"')
> s=s.replace('41.0 / 120.0), "source Timer > 40 continuation point"', 'attack.attack_duration() * 0.8), "next attack begins on fifth timing beat"')
> s=s.replace('attack.advance_combat(28.0 / 120.0)', 'attack.advance_combat(7.0 / 120.0)')
> s=s.replace('"first press begins source preparation"', '"first press starts active slash immediately"')
> s=s.replace('not attack.is_attacking and not attack.visuals[0].visible, "unbuffered swing finishes source recovery"', 'not attack.is_attacking and attack.visuals[0].released and attack.visuals[0].visible, "unbuffered swing releases a visible fading tail"')
> s=s.replace('"buffered input continues at source Timer 41"', '"buffered input continues at fifth timing beat"')
> s=s.replace('attack.visuals[0].visible and is_equal_approx(attack.visuals[0].phase, 41.0 / 42.0), "outgoing source recovery retained"', 'attack.visuals[0].visible and attack.visuals[0].released, "outgoing tail independently fades"')
> s=s.replace('"incoming source preparation starts immediately"', '"incoming active slash starts immediately"')
> s=s.replace('not attack.hitboxes[0].active and not attack.hitboxes[1].active, "no damage during recovery or preparation"', 'not attack.hitboxes[0].active and attack.hitboxes[1].active, "next slash owns immediate damage while old tail is cosmetic"')
> s=s.replace('attack.frame_duration = 0.075', 'attack.frame_duration = 0.05')
> s=s.replace('attack.advance_combat(0.1875)\n\tcheck(attack.visuals[1].source_tick == 21, "timing adjustment keeps source active frames aligned")', 'attack.advance_combat(0.25 * 7.0 / 21.0)\n\tcheck(attack.visuals[1].source_tick == 28, "timing adjustment keeps clipped source trajectory aligned")')
> s=s.replace('"large delta carries residual time into next preparation"', '"large delta carries residual time into next slash"')
> a=s.index('\tcombat.request_attack()\n',s.index('func _test_hits()'))
> b=s.index('\tcheck(hits == 1, "actual downward',a)
> s=s[:a]+'''	combat.request_attack()
> 	check(combat.hitboxes[0].active and combat.visuals[0].source_tick == 21, "no preparation before damage is enabled")
> 	check(combat.visuals[0].mesh != null and combat.visuals[0].get_node_or_null("Sword") == null,
> 		"first active frame renders only a slash, without a sword")
> 	combat.advance_combat(0.06)
> '''+s[b:]
> s=s.replace('combat.advance_combat(0.05)\n\tcheck(hits == 1', 'combat.advance_combat(0.04)\n\tcheck(hits == 1',1)
> s=s.replace('combat.chain_time() - 0.28', 'combat.chain_time() - 0.10')
> s=s.replace('combat.advance_combat(0.24)', 'combat.advance_combat(0.07)',1)
> s=s.replace('combat.advance_combat(0.23)', 'combat.advance_combat(0.06)')
> s=s.replace('attack.advance_combat(0.18)', 'attack.advance_combat(0.01)')
> a=s.index('\n\nfunc _test_arbitration()')
> s=s[:a]+'''
>
> func _test_detached_tails() -> void:
> 	var attack := fresh_combat()
> 	attack.request_attack()
> 	var old := attack.visuals[0]
> 	old.set_physics_process(false)
> 	check(old.get_parent() == world, "slash is instantiated in world instead of under player")
> 	attack.advance_combat(attack.attack_duration())
> 	check(old.released and old.trail_opacity == 1.0 and old.mesh != null,
> 		"stopping attack retains its full outgoing tail")
> 	var frozen_position := old.global_position
> 	attack.get_parent().position += Vector2(90, -20)
> 	old.advance_tail(0.035)
> 	check(old.global_position == frozen_position, "released tail does not follow actor motion")
> 	check(old.trail_opacity > 0.0 and old.trail_opacity < 1.0, "tail fades gradually after attack ends")
> 	check(old.emitted_particle_count == attack.sweep_particle_count, "sweep distributes the complete particle budget over active path")
> 	attack.request_attack()
> 	check(attack.visuals[1] != old and attack.visuals[1].material != old.material,
> 		"next attack has its own mesh and shader state")
> 	attack.advance_combat(attack.chain_time())
> 	attack._start_attack(1)
> 	check(attack.visuals[0] != old and is_instance_valid(old), "reusing combo step does not erase its old instance")
> 	old.advance_tail(0.5)
> 	attack.get_parent().queue_free()
> 	await physics_frame
> 	await physics_frame
> 	await create_timer(0.5).timeout
> 	check(not is_instance_valid(old), "detached tail frees itself after fading")
>
>
> func _test_hitstop_and_shake() -> void:
> 	Juice.hitstop_enabled = true
> 	Juice.screen_shake_enabled = true
> 	player.position = Vector2(800, -100)
> 	combat._start_attack(1)
> 	combat.advance_combat(0.09)
> 	combat.set_physics_process(true)
> 	var phase_before := combat.visuals[0].phase
> 	Juice.hitstop(0.035)
> 	check(paused and Juice.hitstop_remaining > 0.0, "hitstop pauses scene immediately")
> 	await create_timer(0.012, true, false, true).timeout
> 	check(paused and is_equal_approx(combat.visuals[0].phase, phase_before), "slash stays frozen during hitstop")
> 	var event := InputEventAction.new()
> 	event.action = "attack"
> 	event.pressed = true
> 	Input.parse_input_event(event)
> 	await process_frame
> 	check(combat._queued, "attack input is preserved while scene is hitstopped")
> 	event = InputEventAction.new()
> 	event.action = "attack"
> 	event.pressed = false
> 	Input.parse_input_event(event)
> 	await create_timer(0.06, true, false, true).timeout
> 	check(not paused and Juice.hitstop_remaining == 0.0, "hitstop resumes scene automatically")
> 	combat.set_physics_process(false)
> 	combat.advance_combat(combat.attack_duration() * 2.0)
> 	var camera := world.get_node("Camera2D") as Camera2D
> 	camera.offset = Vector2(3, -2)
> 	Juice.shake(1.2, 0.1)
> 	await create_timer(0.025, true, false, true).timeout
> 	var displacement := camera.offset - Vector2(3, -2)
> 	check(displacement.length() > 0.0 and displacement.length() <= 1.7, "camera shake is subtle and bounded")
> 	await create_timer(0.12, true, false, true).timeout
> 	check(camera.offset == Vector2(3, -2), "camera shake restores exact original offset")
> 	camera.offset = Vector2.ZERO
> 	paused = true
> 	Juice.hitstop(0.01)
> 	await create_timer(0.02, true, false, true).timeout
> 	check(paused, "hitstop cannot release an externally owned pause")
> 	paused = false
> 	Juice.hitstop_enabled = false
> 	Juice.screen_shake_enabled = false
> '''+s[a:]
> p.write_text(s,encoding='utf-8',newline='\n')
> print('Updated regression checks for zero windup, independent tails, path particles and real pause/shake.')
> '@ | python -
> $combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"`
> - Ran `Get-Content project.godot | Select-Object -First 45; Get-Content autoload\juice.gd | Select-Object -First 35; Get-Content .godot\global_script_class_cache.cfg | Select-Object -First 50`
> - Ran `@'
> from pathlib import Path
> p=Path('player/basic_attack.gd')
> s=p.read_text(encoding='utf-8').replace('@onready var actor:', '@onready var juice: Node = get_node("/root/Juice")\n@onready var actor:',1).replace('Juice.', 'juice.')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('tests/combat_test.gd')
> s=p.read_text(encoding='utf-8').replace('var hits: int = 0', 'var hits: int = 0\nvar juice: Node').replace('func _run() -> void:\n', 'func _run() -> void:\n\tjuice = root.get_node("Juice")\n',1).replace('Juice.', 'juice.')
> p.write_text(s,encoding='utf-8',newline='\n')
> '@ | python -
> $combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"`
> - Ran `@'
> from pathlib import Path
> Path('tests/combat_vfx_preview.gd').write_text('''extends SceneTree
>
> # Actual Forward+/D3D12 render checks and a contact sheet of slash lifetime.
> var world: Node2D
> var player: CharacterBody2D
> var combat: BasicAttack
> var dummy: DummyEnemy
> var output_dir := "res://.godot/vfx_previews"
> var failures: int = 0
> var checks: int = 0
>
>
> func _initialize() -> void:
> 	call_deferred("_run")
>
>
> func check(condition: bool, label: String) -> void:
> 	checks += 1
> 	if not condition:
> 		failures += 1
> 		push_error("VFX FAIL: " + label)
>
>
> func _run() -> void:
> 	DirAccess.make_dir_recursive_absolute(output_dir)
> 	world = load("res://ui/main.tscn").instantiate() as Node2D
> 	root.add_child(world)
> 	current_scene = world
> 	var juice := root.get_node("Juice")
> 	juice.hitstop_enabled = false
> 	juice.screen_shake_enabled = false
> 	player = world.get_node("Player") as CharacterBody2D
> 	combat = player.get_node("BasicAttack") as BasicAttack
> 	dummy = world.get_node("DummyEnemy") as DummyEnemy
> 	player.set_physics_process(false)
> 	combat.set_physics_process(false)
> 	dummy.hurtbox.is_invincible = true
> 	await create_timer(0.25).timeout
> 	await _test_mirrored_color()
> 	player.position = Vector2(-100, 0)
> 	player.get_node("Sprite").flip_h = false
> 	var captions := CanvasLayer.new()
> 	world.add_child(captions)
> 	var caption := Label.new()
> 	caption.position = Vector2(40, 145)
> 	caption.add_theme_font_size_override("font_size", 13)
> 	captions.add_child(caption)
> 	var timeline := PackedFloat32Array([0.008, 0.04, 0.09, 0.175, 0.21, 0.27])
> 	var sheet := Image.create(1800, 580, false, Image.FORMAT_RGBA8)
> 	for step in [1, 2]:
> 		combat._start_attack(step)
> 		var effect := combat.visuals[step - 1]
> 		effect.set_physics_process(false)
> 		var elapsed := 0.0
> 		for i in range(timeline.size()):
> 			var target := timeline[i]
> 			if elapsed < combat.attack_duration():
> 				combat.advance_combat(minf(target, combat.attack_duration()) - elapsed)
> 			if target > combat.attack_duration():
> 				effect.advance_tail(target - maxf(elapsed, combat.attack_duration()))
> 			elapsed = target
> 			caption.text = "%s | %.3f s%s" % ["DOWN" if step == 1 else "UP", elapsed,
> 				" FADE" if effect.released else ""]
> 			var frame := await _capture("slash_%d_stage_%d" % [step, i])
> 			frame.convert(Image.FORMAT_RGBA8)
> 			sheet.blit_rect(frame, Rect2i(32, 140, 300, 290), Vector2i(i * 300, (step - 1) * 290))
> 		check(effect.released and effect.trail_opacity > 0.0 and effect.trail_opacity < 1.0,
> 			"unbuffered slash has a real post-attack fade")
> 		effect.advance_tail(0.5)
> 	caption.hide()
> 	sheet.save_png(output_dir.path_join("slash_progression.png"))
> 	dummy.hurtbox.is_invincible = false
> 	combat._start_attack(1)
> 	combat.advance_combat(0.06)
> 	await _capture("impact_start")
> 	await create_timer(0.065).timeout
> 	combat.advance_combat(0.065)
> 	await _capture("impact_particles")
> 	combat.advance_combat(0.2)
> 	var tail := combat.visuals[0]
> 	var frozen := tail.global_position
> 	player.position.x += 80.0
> 	await create_timer(0.035).timeout
> 	check(tail.global_position == frozen, "released tail stays anchored after player moves")
> 	await _capture("detached_tail")
> 	await create_timer(0.6).timeout
> 	player.position = Vector2(-200, 0)
> 	player.get_node("Sprite").flip_h = true
> 	await physics_frame
> 	await physics_frame
> 	combat._start_attack(2)
> 	combat.advance_combat(0.06)
> 	await create_timer(0.04).timeout
> 	combat.advance_combat(0.04)
> 	await _capture("impact_mirrored")
> 	combat.advance_combat(0.3)
> 	await create_timer(0.85).timeout
> 	check(get_nodes_in_group("slash_effects").is_empty(), "all slash instances and sweep emitters clean up")
> 	await _capture("effects_cleaned_up")
> 	print("VFX PREVIEW: %d render checks, %d failures; mirrored colors, sweep particles and independent fades rendered" % [checks, failures])
> 	world.queue_free()
> 	await process_frame
> 	quit(0 if failures == 0 else 1)
>
>
> func _test_mirrored_color() -> void:
> 	var camera := world.get_node("Camera2D") as Camera2D
> 	var hidden_nodes: Array[CanvasItem] = [player.get_node("Sprite"), dummy.sprite,
> 		world.get_node("Ground/Sprite2D"), world.get_node("Wall/Sprite2D")]
> 	for node in hidden_nodes:
> 		node.hide()
> 	player.position = Vector2.ZERO
> 	camera.position = Vector2(0, -28)
> 	camera.force_update_scroll()
> 	combat.sweep_particle_count = 0
> 	var counts: Array[int] = []
> 	for facing in [1.0, -1.0]:
> 		player.get_node("Sprite").flip_h = facing > 0.0
> 		combat._start_attack(1)
> 		var effect := combat.visuals[0]
> 		effect.set_physics_process(false)
> 		combat.advance_combat(0.06)
> 		# Test the reported failure directly: max hit flash, with no contact-star
> 		# sprite to obscure whether the strip itself has been whitened.
> 		effect.flash_hit()
> 		var frame := await _capture("color_right" if facing > 0.0 else "color_left")
> 		var green := 0
> 		var white := 0
> 		for y in range(frame.get_height()):
> 			for x in range(frame.get_width()):
> 				var pixel := frame.get_pixel(x, y)
> 				if pixel.g > 0.2 and pixel.g > pixel.r * 1.2 and pixel.g > pixel.b * 1.3:
> 					green += 1
> 				if pixel.r > 0.8 and pixel.g > 0.8 and pixel.b > 0.8:
> 					white += 1
> 		counts.append(green)
> 		check(green > 250, "both facing directions retain green trail on hit")
> 		check(white < 32, "max hit flash does not whiten entire trail")
> 		effect.queue_free()
> 	check(abs(counts[0] - counts[1]) < maxi(20, roundi(maxi(counts[0], counts[1]) * 0.03)),
> 		"mirrored trails have matching green coverage")
> 	combat.sweep_particle_count = 112
> 	camera.position = Vector2.ZERO
> 	camera.force_update_scroll()
> 	for node in hidden_nodes:
> 		node.show()
>
>
> func _capture(label: String) -> Image:
> 	await RenderingServer.frame_post_draw
> 	var frame := root.get_texture().get_image()
> 	frame.save_png(output_dir.path_join(label + ".png"))
> 	return frame
> ''',encoding='utf-8',newline='\n')
> print('Prepared mirrored-color render assertions and post-attack fade preview.')
> '@ | python -
> $combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_vfx_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\vfx_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'VFX preview exceeded 45 seconds' }; Get-Content .godot\vfx_preview.log; Write-Output "Preview exit code: $($combatPreview.ExitCode)"`
>
> </details>
>
> Viewed 5 images
>
> 左右颜色的实机检查通过了：最大命中提亮下，两边拖尾都保持绿／黄色，没有再整片变白。停手后的拖尾也能继续缩短、变淡，玩家移动或下一刀开始都不会清掉它。
>
> 顿帧测试确认了场景会自动恢复，期间的攻击预输入仍能记录；震屏结束后相机偏移也会恢复。现在补充调参说明，并完成最后一次命中联动检查。
>
> <details><summary>Created a file, edited 2 files, ran 3 commands</summary>
>
> - Wrote `./assets/shaders/sweep_particle.gdshader` (+11 -0)
> - Wrote `./common/sweep_particles.tscn` (+1 -1)
> - Wrote `./tests/combat_test.gd` (+11 -0)
> - Ran ````@'
> from pathlib import Path
> Path('docs/combat.md').write_text('''# 两段普攻与战斗反馈
>
> ## 当前表现与输入
>
> - J 对应 `attack`；每次按下触发一条攻击指令。两段按 1→2→1 循环，第一段从上往下，第二段从下往上。
> - 无攻击前摇，不渲染泰拉之刃剑身；直接从参考轨迹的第一个有效挥砍姿势开始，只显示刀光和粒子。
> - 保留五个时序节拍：前两拍内重复按键忽略，第二拍结束后可缓存一次攻击，第五拍开始接下一段。完整一刀默认 0.175 秒（每拍 0.035 秒）。
> - 完整动作结束后，默认仍有 0.1 秒续段窗口。超时从第一段重新开始；没有独立的收尾冷却。
> - 每次挥砍都是新建的世界节点 `player/slash_effect.tscn`。挥砍时跟随玩家，进入下一段或结束攻击时解除跟随，留在释放位置继续淡出。它不依赖角色或下一刀的存活。
> - 淡出同时降低透明度，并继续用静止剑尖替换最旧历史记录，使拖尾沿路径自然缩短。默认淡出参数为 0.2 秒；节点最多再存活 0.45 秒，让扫掠粒子显示完后自动回收。
> - 每刀默认沿实际扫过的区域分布 112 个绿色发光 GPU 粒子，既覆盖角度变化，也覆盖刀光内外之间的区域。粒子使用世界坐标，不随玩家移动。
>
> ## 命中反馈与白色拖尾修复
>
> 命中时保留红色血液喷溅、默认 192 个蓝青色发光火花／光屑和命中点十字闪光，同时加入 **0.035 秒顿帧**与 **1.2 像素、0.1 秒震屏**。
>
> 先前“左向攻击拖尾大片变白”的原因是命中时把整片刀光颜色混成白色；假人位于左侧，向左命中时尤其明显。现在刀光命中仅小幅提高原色亮度，仍保持绿／黄色阶；白色闪光限制在独立的命中点效果内，不再把整条拖尾染白。图形回归直接在左右镜像、最大命中提亮下比较绿色覆盖，并检查白色像素数量。
>
> `autoload/juice.gd` 以 `Juice` 注册为全局节点：
>
> - `hitstop(duration)` 暂停场景树，使角色、攻击、动画和粒子一同冻结；Juice 本身使用 ALWAYS 模式按真实帧时间恢复。它不修改 Engine.time_scale，也不会解除菜单等外部系统发起的暂停。
> - 暂停期间继续接收攻击事件，并转发给普攻预输入规则，防止顿帧吞掉允许窗口内的按键。
> - 控制器在实际接触处停止消耗当前帧剩余的 delta，避免子步继续跑过顿帧。
> - `shake(intensity, duration)` 只短暂偏移当前 Camera2D，幅度衰减，结束后精确恢复原 offset；连续命中不会无限叠加幅度。
>
> ## Inspector 调参
>
> 在 `player.tscn → BasicAttack` 调整，不在 main 的玩家实例上覆盖：
>
> | 分组／参数 | 默认值 | 用途 |
> | --- | --- | --- |
> | Basic Attack / Frame Duration | 0.035 | 五个时序节拍之一；完整攻击是它的 5 倍 |
> | Combo Followup Window | 0.1 | 动作结束后的续段窗口 |
> | Attack Data | 资源 | 伤害、空中刷新等通用战斗参数 |
> | Slash / Slash Scale | 1.2 | 刀光整体尺寸 |
> | Slash Glow Energy | 3.2 | 刀光 HDR 发光强度 |
> | Trail Fade Duration | 0.2 | 释放后的透明度淡出时间 |
> | Sweep Particle Count | 112 | 每刀扫掠区域的粒子总量，可设为 0 |
> | Hit Feedback / Impact Particle Count | 192 | 命中爆发粒子数量 |
> | Impact Glow Energy | 5 | 命中粒子亮度 |
> | Hitstop Duration | 0.035 | 命中顿帧时长，设为 0 可关闭 |
> | Hit Shake Intensity | 1.2 | 细微震屏的像素幅度，设为 0 可关闭 |
> | Hit Shake Duration | 0.1 | 震屏持续时间 |
>
> 项目已开启 HDR 2D，`main.tscn → WorldEnvironment → Environment → Glow` 控制 Bloom 后处理。命中点白光和刀光使用各自的材质，调整其中一个不影响另一个的色彩。
>
> ## 参考轨迹与 Godot 适配
>
> 运动和拖尾参考用户提供的 `C:/Users/21145/Desktop/GameJamRefResources/MEAC` 中普通模式 TerraBlade 第一挥：
>
> | 参考源码 | 保留内容 |
> | --- | --- |
> | `MEAC.Projectiles.MeleeProj.Vanilla.HardMode/TerraBlade.cs:479–512` | 有效挥砍部分：每次 AI 更新旋转 0.35 弧度，半径参数 120、倾角 -0.8 |
> | `MEAC/Helper.cs:565–577,742–765` | FNA 行向量旋转、500 单位视距的三维透视投影 |
> | `MEAC.Projectiles.MeleeProj/MeleeProj.cs:183–298,492–558` | 30 条历史的内外顶点条带，内顶点为剑长 15%，外顶点为剑尖 |
> | `Effects/KnifeLight.fx` 的 Trail pass | 形状图 × 色阶图(shape.r×weight) × weight，非预乘 alpha |
>
> Terraria 为 60 Hz，但近战弹幕 `extraUpdates=1`，基础 AI 为 120 Hz。`TerraBladeSwing` 保留完整原始轨迹用于数值对照；实际刀光跳过准备，仅播放原第 21–41 次更新，共 21 个采样，默认 21/120 = 0.175 秒。`AnimationPlayer` 接收 delta，控制器处理被跨过的每个采样点，30／60／144 Hz 下的快速挥砍也不会遗漏中间命中。
>
> Godot 用等价索引三角形绘制 FNA TriangleStrip；年龄和径向权重先在顶点计算，再作为 varying 插值。参考着色公式完成运算后转为 HDR 2D 线性颜色，发光强度为独立倍率。每刀新建独立 ShaderMaterial，下一刀不会覆盖旧拖尾的材质或淡出状态。
>
> 贴图位于 `assets/vfx/meac/`：`knife1.png`、`color_tera.png` 为实际使用的形状图和色阶图，已与用户提供的文件核对 SHA-256。此前复制的 `terra_blade.png` 保留作参考，运行时不再加载或显示。旧的固定圆弧、噪声消散和剑身渲染均不参与当前效果。
>
> ## 通用判定与测试假人
>
> Hitbox 沿挥砍线段的 10%–100% 移动，Godot 用宽 22.5 的胶囊形模拟粗线段。只在有效挥砍期间启用，每刀对同一目标只结算一次。拖尾进入淡出后完全没有伤害；被拼刀或弹反取消的攻击在后续采样中仍保持取消。空中命中仍给予 -220 竖直速度并刷新空中跳跃／冲刺资源。
>
> `common/` 提供 AttackData、Hitbox、Hurtbox，仲裁顺序为弹反、拼刀、伤害。`EnemyBase` 提供血量、击退、死亡、弹反后 1.2 秒硬直及硬直期间 1.5 倍承伤。左侧地面的 `DummyEnemy` 无限存活、没有移动或击退；正面受击播放第 6–11 帧，背面播放第 1–5 帧，再次命中重播相应起始帧，结束保持第 1 帧。
>
> ## 验证
>
> Godot 4.7.2 回归检查：
>
> ```powershell
> & 'D:\\SteamLibrary\\steamapps\\common\\Godot Engine\\godot.windows.opt.tools.64.exe' --headless --path . --script res://tests/combat_test.gd
> ```
>
> 覆盖独立 C# float32 轨迹对照、立即攻击、无剑身、输入、连段、不同 delta 下的命中、独立拖尾与回收、路径粒子预算、真实命中顿帧、暂停期间的预输入和相机恢复。参考记录可用 `.\\tests\\generate_meac_reference.ps1` 重新生成，不加载模组 DLL。
>
> 真实图形检查：
>
> ```powershell
> & 'D:\\SteamLibrary\\steamapps\\common\\Godot Engine\\godot.windows.opt.tools.64.exe' --path . --script res://tests/combat_vfx_preview.gd
> ```
>
> `.godot/vfx_previews/slash_progression.png` 展示从挥出到停手淡出的过程；`color_left.png`、`color_right.png` 是最大命中提亮的左右镜像对照；其余截图展示实际命中、路径粒子、角色移动后留在原地的拖尾和最终回收。
> ''',encoding='utf-8',newline='\n')
> p=Path('assets/vfx/meac/README.md')
> s=p.read_text(encoding='utf-8')
> s += '\nThe current game uses only the trail shape and palette. `terra_blade.png` is\nretained as a reference asset and is no longer loaded or rendered at runtime.\nThe active swing skips source preparation and releases an independent fading\ntrail after the attack; see docs/combat.md for current behavior.\n'
> p.write_text(s,encoding='utf-8',newline='\n')
> '@ | python -
> $combatRun = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--headless','--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_test.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\combat_test.log' -WindowStyle Hidden -PassThru; if (-not $combatRun.WaitForExit(45000)) { Stop-Process -Id $combatRun.Id; Write-Output 'Combat test exceeded 45 seconds' }; Get-Content .godot\combat_test.log; Write-Output "Godot exit code: $($combatRun.ExitCode)"````
> - Ran `$combatPreview = Start-Process -FilePath 'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' -ArgumentList '--path','C:\Users\21145\Desktop\GAMJAM','--script','res://tests/combat_vfx_preview.gd','--log-file','C:\Users\21145\Desktop\GAMJAM\.godot\vfx_preview.log' -WindowStyle Hidden -PassThru; if (-not $combatPreview.WaitForExit(45000)) { Stop-Process -Id $combatPreview.Id; Write-Output 'VFX preview exceeded 45 seconds' }; Get-Content .godot\vfx_preview.log; Write-Output "Preview exit code: $($combatPreview.ExitCode)"`
> - Ran `git diff --check; rg -n 'TerraBlade|Sword|weapon_scale|sword.visible|SWORD' player\basic_attack.gd player\slash_visual.gd player\slash_effect.tscn; git status --short; Get-Content .godot\combat_test.log`
>
> </details>
>
> Viewed an image
</details>

已完成：

- 取消攻击前摇和剑身显示，直接挥出刀光。
- 扫掠区域加入默认 **112 个绿色发光粒子**。
- 命中加入 **35ms 顿帧**和约 **1.2 像素轻微震屏**。
- 修复整片拖尾变白：命中提亮保留原色，白光仅出现在命中点。
- 每刀独立实例化，攻击结束后留在原地逐渐缩短、淡出，再自动回收。

参数均可在 `BasicAttack` Inspector 调整。**251 项逻辑检查、9 项实机渲染检查全部通过**，说明见 [combat.md](./docs/combat.md)。

![挥砍与停手后的淡出过程](./.godot/vfx_previews/slash_progression.png)

> 现在为冲刺时的攻击输入添加特殊攻击模组，为了风格上一致，仍然建议参考MEAC中某些武器的突刺攻击来设计攻击模组，突刺攻击不会延长突刺距离，通过在冲刺期间输入攻击指令来释放。若突刺命中沿途的敌人，会触发类似于普攻的受击反馈与顿帧，突刺命中的顿帧略长于普攻，二者的持续时间可以独立调节。将刀光统一为蓝白色刀光，你可能需要据此修改调色盘贴图。为了风格上一致，普攻和突刺都使用同一个调色盘贴图。然后，为二者的刀光挥砍经过的区域都添加扰动特效，由于当前的纯色背景看不出扰动特效，你需要添加一个黑暗风格的简洁占位符背景，来体现扰动特效。扰动特效在MEAC亦有实现，你可以参考它的实现，也可以自行实现更优的效果

<details><summary>7 previous messages</summary>

> 我会先检查冲刺与攻击的现有流程，再参考 MEAC 的突刺和扰动实现，加入冲刺期间可触发的突刺。普攻与突刺会共用蓝白色调色盘，命中顿帧分别可调；同时添加简洁的暗色背景，用来验证刀光经过时的扰动效果。
>
> <details><summary>Ran 5 commands, searched the web</summary>
>
> - Ran `rg -n 'CreateSpearEffect|DashAttack|Dashing|SpearEffect|DrawWarp|Dash' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj\DashMeleeProj.cs' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj.Vanilla.HardMode\TerraBlade.cs' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj.Vanilla.PreHardMode\Katana.cs'; Get-Content 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC.Projectiles.MeleeProj\SpearEffect.cs'; Get-Content tests\combat_test.gd | Select-Object -First 100; Get-Content common\sweep_particles.tscn,assets\shaders\sweep_particle.gdshader`
>
> - Ran `Get-Content player\basic_attack.gd,player\slash_visual.gd,player\player.gd,autoload\juice.gd,common\hitbox.gd,assets\shaders\slash.gdshader,ui\main.tscn; rg --files -g AGENTS.md -g '*palette*' -g '*warp*' -g '*distort*'; git status --short`
>
> Searched the web for `site.docs.godotengine.org stable screen reading shaders 2d BackBufferCopy multiple nodes hint_screen_texture`
>
> - Ran `rg -n 'Warp|uTransform|uImage|float4 Pixel|uv|Screen' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Effects\Screen\Screen2.fx' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Effects\Screen\EoLWarp.fx'; rg -n 'DrawWarp|WarpTarget|warpTarget|IWarp' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC' -g '*.cs' | Select-Object -First 45; rg --files 'C:\Users\21145\Desktop\GameJamRefResources\MEAC' -g '*Warp*' -g '*Spear*' -g '*DashingLight*'; Get-Content tests\combat_vfx_preview.gd | Select-Object -First 85`
>
> - Ran `Get-Content player\player.gd | Select-Object -Skip 235 -First 175; Get-Content player\player.tscn,common\attack_impact.gd,autoload\juice.gd; python -c "from pathlib import Path; root=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC'); files=[(root/'MEAC.Projectiles.MeleeProj/DashMeleeProj.cs',0,180),(root/'MEAC.Projectiles.MeleeProj/MeleeProj.cs',560,585),(root/'MEAC.Projectiles.MeleeProj/MeleeProj.cs',728,811)]; [print('\n'+str(p)+'\n'+'\n'.join(f'{i}: {l}' for i,l in enumerate(p.read_text(encoding='utf-8-sig').splitlines(),1) if lo<=i<=hi and not l.strip().startswith('//IL_'))) for p,lo,hi in files]"`
>
> - Ran `python -c "from pathlib import Path; root=Path(r'C:\Users\21145\Desktop\GameJamRefResources\MEAC'); paths=list(root.rglob('DashingLightEff.cs')); [print(str(p)+'\n'+'\n'.join(f'{i}: {l}' for i,l in enumerate(p.read_text(encoding='utf-8-sig').splitlines(),1) if not l.strip().startswith('//IL_'))) for p in paths]"; Get-Content 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Effects\Screen\EoLWarp.fx','C:\Users\21145\Desktop\GameJamRefResources\MEAC\Effects\KEx.fx'; Get-Content player\basic_attack.tscn; Get-Content assets\vfx\meac\color_tera.png.import | Select-Object -First 25`
>
> </details>
>
> Viewed 2 images
>
> <details><summary>Ran a command</summary>
>
> - Ran `Get-Content 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Effects\Screen\Screen2.fx'; rg -n 'DrawWarp|KScreen|Screen2|warp' 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\MEAC\MEACSystem.cs' | Select-Object -First 45; Get-Content tests\combat_test.gd | Select-Object -Skip 260 -First 175`
>
> </details>
>
> MEAC 的突刺主要用纵向收尖的光带和沿轴线散出的粒子，扰动则按攻击覆盖区域偏移背景采样。我会参考这套结构设计突刺表现。
>
> 触发规则定为每次冲刺最多释放一次，方向跟随当前冲刺方向；攻击不会重置冲刺计时、增加速度，也不会用普攻的向上弹跳中断冲刺。普攻保留你现有的 `40ms` 顿帧设置，突刺默认设为 `65ms`，两者独立调节。
>
> <details><summary>Denied a request, ran 3 commands</summary>
>
> - Ran `Copy-Item -LiteralPath 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Images\Trail.png' -Destination assets\vfx\meac\thrust_shape.png
> Copy-Item -LiteralPath 'C:\Users\21145\Desktop\GameJamRefResources\MEAC\Images\KnifeLight\MeleeProj\Extra1.png' -Destination assets\vfx\meac\warp_shape.png
> @'
> from pathlib import Path
> files={}
> files['assets/vfx/combat_palette.tres']='''[gd_resource type="GradientTexture2D" load_steps=2 format=3]
>
> [sub_resource type="Gradient" id="Palette"]
> offsets = PackedFloat32Array(0, 0.13, 0.35, 0.65, 0.88, 1)
> colors = PackedColorArray(0.005, 0.035, 0.12, 0, 0.015, 0.14, 0.5, 0.13, 0.03, 0.4, 0.95, 0.35, 0.16, 0.7, 1, 0.65, 0.62, 0.91, 1, 0.9, 0.98, 0.995, 1, 1)
>
> [resource]
> gradient = SubResource("Palette")
> width = 128
> height = 3
> '''
> files['assets/shaders/attack_distortion.gdshader']='''shader_type canvas_item;
> render_mode unshaded, blend_mix;
>
> uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
> uniform sampler2D warp_shape : repeat_enable, filter_linear;
> uniform vec2 effect_center = vec2(0.0);
> uniform float strength_px = 7.0;
> uniform float trail_opacity = 1.0;
> uniform float effect_time = 0.0;
> uniform bool thrust_mode = false;
> varying vec2 screen_flow;
>
> void vertex() {
> 	vec2 local_flow = thrust_mode ? vec2(0.0, 1.0) : normalize(VERTEX - effect_center + vec2(0.001));
> 	screen_flow = normalize((CANVAS_MATRIX * MODEL_MATRIX * vec4(local_flow, 0.0, 0.0)).xy);
> }
>
> void fragment() {
> 	float pattern = texture(warp_shape, UV + vec2(effect_time * 0.28, 0.0)).r;
> 	float across = pow(max(sin(UV.y * 3.14159265), 0.0), 0.8);
> 	float age = thrust_mode ? sin(UV.x * 3.14159265) : (0.25 + 0.75 * UV.x);
> 	float mask = across * age * (0.35 + 0.65 * pattern) * trail_opacity;
> 	vec2 tangent = vec2(-screen_flow.y, screen_flow.x);
> 	vec2 offset = (screen_flow * (0.45 + pattern) + tangent * (pattern - 0.5) * 0.65);
> 	offset *= SCREEN_PIXEL_SIZE * strength_px * mask;
> 	vec3 refracted = texture(screen_texture, clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999))).rgb;
> 	COLOR = vec4(refracted, mask * 0.85 * step(0.001, strength_px));
> }
> '''
> files['common/attack_distortion.gd']='''class_name AttackDistortion
> extends MeshInstance2D
>
> const DISTORT_SHADER := preload("res://assets/shaders/attack_distortion.gdshader")
> const SHAPE := preload("res://assets/vfx/meac/warp_shape.png")
>
>
> func _ready() -> void:
> 	add_to_group("attack_distortions")
> 	material = ShaderMaterial.new()
> 	(material as ShaderMaterial).shader = DISTORT_SHADER
> 	(material as ShaderMaterial).set_shader_parameter("warp_shape", SHAPE)
>
>
> func configure(strength: float, center: Vector2, opacity: float, time: float, thrust: bool = false) -> void:
> 	var shader_material := material as ShaderMaterial
> 	shader_material.set_shader_parameter("strength_px", strength)
> 	shader_material.set_shader_parameter("effect_center", center)
> 	shader_material.set_shader_parameter("trail_opacity", opacity)
> 	shader_material.set_shader_parameter("effect_time", time)
> 	shader_material.set_shader_parameter("thrust_mode", thrust)
> '''
> files['assets/shaders/thrust.gdshader']='''shader_type canvas_item;
> render_mode unshaded, blend_mix;
>
> uniform sampler2D thrust_shape : repeat_enable, filter_linear;
> uniform sampler2D color_palette : repeat_disable, filter_linear;
> uniform float energy = 3.2;
> uniform float trail_opacity = 1.0;
> uniform float effect_time = 0.0;
> uniform float hit_flash = 0.0;
>
> vec3 srgb_to_linear(vec3 color) {
> 	return mix(color / 12.92, pow((color + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), color));
> }
>
> void fragment() {
> 	float fibers = texture(thrust_shape, vec2(UV.x * 1.8 - effect_time * 1.8, UV.y)).r;
> 	float radial = pow(max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0)), 1.15);
> 	float tip = smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.9, 1.0, UV.x));
> 	float intensity = clamp(radial * tip * (0.82 + fibers * 0.4), 0.0, 1.21);
> 	vec4 palette = texture(color_palette, vec2(intensity, 0.5));
> 	COLOR = vec4(srgb_to_linear(palette.rgb * intensity) * energy * (1.0 + hit_flash * 0.25),
> 		palette.a * radial * tip * trail_opacity);
> }
> '''
> files['assets/shaders/sweep_particle.gdshader']='''shader_type canvas_item;
> render_mode unshaded, blend_add;
>
> uniform sampler2D color_palette : source_color, repeat_disable, filter_linear;
> uniform float energy = 2.8;
>
> void fragment() {
> 	vec2 point = UV * 2.0 - 1.0;
> 	float shape = pow(max(0.0, 1.0 - dot(point, point)), 1.4);
> 	vec4 palette = texture(color_palette, vec2(0.45 + shape * 0.5, 0.5));
> 	COLOR = vec4(COLOR.rgb * palette.rgb * energy, COLOR.a * palette.a * shape);
> }
> '''
> files['player/thrust_visual.gd']='''class_name ThrustVisual
> extends MeshInstance2D
>
> const THRUST_SHADER := preload("res://assets/shaders/thrust.gdshader")
> const SHAPE := preload("res://assets/vfx/meac/thrust_shape.png")
> const PALETTE := preload("res://assets/vfx/combat_palette.tres")
> const PARTICLES := preload("res://common/sweep_particles.tscn")
>
> var follow_actor: Node2D
> var travel_direction := Vector2.RIGHT
> var reach: float = 84.0
> var width: float = 22.0
> var glow_energy: float = 3.2
> var distortion_strength: float = 7.0
> var fade_duration: float = 0.18
> var released: bool = false
> var trail_opacity: float = 1.0
> var _time: float = 0.0
> var _fade_time: float = 0.0
> var _opening: float = 0.35
> var _hit_flash: float = 0.0
> var _emission_budget: float = 0.0
> var _previous_center := Vector2.ZERO
> var _particles: GPUParticles2D
> var distortion: AttackDistortion
>
>
> func _ready() -> void:
> 	add_to_group("thrust_effects")
> 	z_index = 3
> 	material = ShaderMaterial.new()
> 	(material as ShaderMaterial).shader = THRUST_SHADER
> 	(material as ShaderMaterial).set_shader_parameter("thrust_shape", SHAPE)
> 	(material as ShaderMaterial).set_shader_parameter("color_palette", PALETTE)
> 	(material as ShaderMaterial).set_shader_parameter("energy", glow_energy)
> 	distortion = AttackDistortion.new()
> 	distortion.z_index = -1
> 	add_child(distortion)
> 	_particles = PARTICLES.instantiate() as GPUParticles2D
> 	_particles.amount = 128
> 	add_child(_particles)
> 	_follow()
> 	_previous_center = global_position
> 	_build_mesh()
>
>
> func _physics_process(delta: float) -> void:
> 	if not released and not is_instance_valid(follow_actor):
> 		release()
> 	if released:
> 		advance_fade(delta)
>
>
> func advance_active(delta: float) -> void:
> 	if released:
> 		return
> 	_time += delta
> 	_opening = lerpf(_opening, 1.0, 1.0 - pow(0.5, delta * 60.0))
> 	_hit_flash = maxf(0.0, _hit_flash - delta / 0.085)
> 	_follow()
> 	_emission_budget += delta * 650.0
> 	while _emission_budget >= 1.0:
> 		_emission_budget -= 1.0
> 		var center := _previous_center.lerp(global_position, randf())
> 		var side := travel_direction.orthogonal()
> 		var point := center + travel_direction * randf_range(-24.0, reach) + side * randf_range(-width, width) * 0.4
> 		var velocity := -travel_direction * randf_range(25.0, 70.0) + side * randf_range(-20.0, 20.0)
> 		_particles.emit_particle(Transform2D(0.0, point), velocity, Color.WHITE, Color(),
> 			GPUParticles2D.EMIT_FLAG_POSITION | GPUParticles2D.EMIT_FLAG_VELOCITY | GPUParticles2D.EMIT_FLAG_COLOR)
> 	_previous_center = global_position
> 	_build_mesh()
>
>
> func _follow() -> void:
> 	if is_instance_valid(follow_actor):
> 		global_position = follow_actor.global_position + Vector2(0, -28)
> 	rotation = travel_direction.angle()
>
>
> func flash_hit() -> void:
> 	_hit_flash = 1.0
> 	(material as ShaderMaterial).set_shader_parameter("hit_flash", _hit_flash)
>
>
> func release() -> void:
> 	if released:
> 		return
> 	_follow()
> 	follow_actor = null
> 	released = true
>
>
> func advance_fade(delta: float) -> void:
> 	_time += delta
> 	_fade_time += delta
> 	trail_opacity = pow(1.0 - clampf(_fade_time / fade_duration, 0, 1), 1.6)
> 	_opening *= pow(0.4, delta * 60.0)
> 	_build_mesh()
> 	if _fade_time >= maxf(fade_duration, 0.45):
> 		queue_free()
>
>
> func _build_mesh() -> void:
> 	var vertices := PackedVector2Array()
> 	var uvs := PackedVector2Array()
> 	var indices := PackedInt32Array()
> 	const SEGMENTS := 30
> 	const ROWS := 8
> 	for x in range(SEGMENTS + 1):
> 		var u := float(x) / SEGMENTS
> 		# Inspired by MEAC DashingLightEff's axial strip, fast width opening and
> 		# sharp leading point. It follows the existing dash; no movement is added.
> 		var half_width := width * pow(maxf(0.0, sin(PI * u)), 0.75) * (1.0 - u * 0.65) * _opening
> 		for y in range(ROWS + 1):
> 			var v := float(y) / ROWS
> 			vertices.append(Vector2(lerpf(-32.0, reach, u), (v * 2.0 - 1.0) * half_width))
> 			uvs.append(Vector2(u, v))
> 	for x in range(SEGMENTS):
> 		for y in range(ROWS):
> 			var a := x * (ROWS + 1) + y
> 			var b := a + ROWS + 1
> 			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
> 	var arrays := []
> 	arrays.resize(Mesh.ARRAY_MAX)
> 	arrays[Mesh.ARRAY_VERTEX] = vertices
> 	arrays[Mesh.ARRAY_TEX_UV] = uvs
> 	arrays[Mesh.ARRAY_INDEX] = indices
> 	var ribbon := ArrayMesh.new()
> 	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
> 	mesh = ribbon
> 	distortion.mesh = ribbon
> 	distortion.scale = Vector2(1.08, 1.8)
> 	distortion.configure(distortion_strength, Vector2.ZERO, trail_opacity, _time, true)
> 	var shader_material := material as ShaderMaterial
> 	shader_material.set_shader_parameter("trail_opacity", trail_opacity)
> 	shader_material.set_shader_parameter("effect_time", _time)
> 	shader_material.set_shader_parameter("hit_flash", _hit_flash)
> '''
> for name,content in files.items():
>     p=Path(name);p.parent.mkdir(parents=True,exist_ok=True);p.write_text(content,encoding='utf-8',newline='\n')
> p=Path('common/sweep_particles.tscn')
> s=p.read_text(encoding='utf-8').replace('[sub_resource type="ShaderMaterial"', '[ext_resource type="Texture2D" path="res://assets/vfx/combat_palette.tres" id="2"]\n\n[sub_resource type="ShaderMaterial"',1).replace('shader_parameter/energy = 2.8', 'shader_parameter/energy = 2.8\nshader_parameter/color_palette = ExtResource("2")')
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('player/slash_visual.gd')
> s=p.read_text(encoding='utf-8').replace('res://assets/vfx/meac/color_tera.png','res://assets/vfx/combat_palette.tres')
> s=s.replace('var hit_flash: float = 0.0', 'var distortion_strength: float = 7.0\nvar distortion: AttackDistortion\nvar _effect_time: float = 0.0\nvar hit_flash: float = 0.0')
> s=s.replace('\t_particles = SWEEP_PARTICLES.instantiate()', '\tdistortion = AttackDistortion.new()\n\tdistortion.z_index = -1\n\tadd_child(distortion)\n\t_particles = SWEEP_PARTICLES.instantiate()',1)
> s=s.replace('\t_follow_owner()\n\tadvance_feedback(delta)', '\t_follow_owner()\n\t_effect_time += delta\n\tadvance_feedback(delta)',1)
> s=s.replace('\t_fade_elapsed += delta', '\t_effect_time += delta\n\t_fade_elapsed += delta',1)
> s=s.replace('var color := Color(0.18, 0.85, 0.05, 1.0).lerp(Color(0.8, 1.0, 0.1, 1.0), randf())','var color := Color.WHITE')
> s=s.replace('\t\tmesh = null\n\t\treturn','\t\tmesh = null\n\t\tdistortion.mesh = null\n\t\treturn',1)
> s=s.replace('\tvar uvs := PackedVector2Array()', '\tvar warp_vertices := PackedVector2Array()\n\tvar uvs := PackedVector2Array()',1)
> s=s.replace('\t\tvertices.append(center_offset + vector * slash_scale)', '\t\tvertices.append(center_offset + vector * slash_scale)\n\t\twarp_vertices.append(center_offset)\n\t\twarp_vertices.append(center_offset + vector * slash_scale * 1.12)',1)
> s += '''
> '''
> s=s.replace('\tmesh = ribbon\n','''	mesh = ribbon
> 	arrays[Mesh.ARRAY_VERTEX] = warp_vertices
> 	var warp_ribbon := ArrayMesh.new()
> 	warp_ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
> 	distortion.mesh = warp_ribbon
> 	distortion.configure(distortion_strength, center_offset, trail_opacity, _effect_time)
> ''',1)
> p.write_text(s,encoding='utf-8',newline='\n')
> print('Added shared blue-white palette, axial thrust visual and geometry-masked refraction.')
> '@ | python -`
>
> - Ran `@'
> from pathlib import Path
> files={}
> files['player/dash_thrust.gd']='''class_name DashThrust
> extends Node2D
>
> signal thrust_started(direction: Vector2)
> signal thrust_finished
>
> @export var attack_data: AttackData
> @export_range(24.0, 140.0, 1.0) var thrust_reach: float = 84.0
> @export_range(8.0, 40.0, 1.0) var thrust_width: float = 22.0
> @export_range(0.0, 0.15, 0.005) var hitstop_duration: float = 0.065
> @export_range(1.0, 8.0, 0.1) var glow_energy: float = 3.2
> @export_range(0.0, 16.0, 0.5) var distortion_strength: float = 7.0
>
> var active: bool = false
> var last_dash_sequence: int = -1
> var direction := Vector2.RIGHT
> var visual: ThrustVisual
> var _previous_center := Vector2.ZERO
>
> @onready var actor: CharacterBody2D = get_parent() as CharacterBody2D
> @onready var basic: BasicAttack = actor.get_node("BasicAttack") as BasicAttack
> @onready var hitbox: Hitbox = $Hitbox
>
>
> func _ready() -> void:
> 	process_physics_priority = 1
> 	hitbox.owner_actor = actor
> 	hitbox.set_physics_process(false)
> 	hitbox.hit_confirmed.connect(_on_hit_confirmed)
> 	hitbox.clashed.connect(func(_other: Hitbox, _pos: Vector2): finish())
> 	hitbox.attack_parried.connect(func(_other: Node2D, _pos: Vector2): finish())
>
>
> func request_attack() -> bool:
> 	if not actor.is_dashing or actor.dash_sequence == last_dash_sequence:
> 		return false
> 	last_dash_sequence = actor.dash_sequence
> 	direction = actor.dash_dir.normalized()
> 	active = true
> 	_previous_center = actor.global_position + Vector2(0, -28)
> 	visual = ThrustVisual.new()
> 	visual.follow_actor = actor
> 	visual.travel_direction = direction
> 	visual.reach = thrust_reach
> 	visual.width = thrust_width
> 	visual.glow_energy = glow_energy
> 	visual.distortion_strength = distortion_strength
> 	get_tree().current_scene.add_child(visual)
> 	hitbox.activate(attack_data)
> 	_sweep()
> 	thrust_started.emit(direction)
> 	return true
>
>
> func _physics_process(delta: float) -> void:
> 	if not active:
> 		return
> 	# If the parent just ended its dash, include its final movement segment.
> 	_sweep()
> 	if not active:
> 		return
> 	visual.advance_active(delta)
> 	if not actor.is_dashing or actor.dash_sequence != last_dash_sequence:
> 		finish()
>
>
> func _sweep() -> void:
> 	var center := actor.global_position + Vector2(0, -28)
> 	var start := _previous_center + direction * 8.0
> 	var end := center + direction * thrust_reach
> 	hitbox.global_position = (start + end) * 0.5
> 	hitbox.global_rotation = (end - start).angle() - PI / 2.0
> 	var capsule := hitbox.get_node("CollisionShape2D").shape as CapsuleShape2D
> 	capsule.radius = thrust_width * 0.5
> 	capsule.height = maxf(thrust_width, start.distance_to(end) + thrust_width)
> 	hitbox.active = active
> 	hitbox._physics_process(0.0)
> 	_previous_center = center
>
>
> func finish() -> void:
> 	if not active:
> 		return
> 	active = false
> 	hitbox.deactivate()
> 	if is_instance_valid(visual):
> 		visual.release()
> 	thrust_finished.emit()
>
>
> func _on_hit_confirmed(data: AttackData, target: Node2D, hit_pos: Vector2) -> void:
> 	if is_instance_valid(visual):
> 		visual.flash_hit()
> 	# No bounce/air-action mutation here: a thrust must not end, restart or
> 	# prolong the movement dash. Its remaining timer and velocity stay intact.
> 	basic.play_hit_feedback(data, target, hit_pos, direction, hitstop_duration, false)
> '''
> files['player/dash_thrust.tscn']='''[gd_scene format=3]
>
> [ext_resource type="Script" path="res://player/dash_thrust.gd" id="1"]
> [ext_resource type="Script" path="res://common/hitbox.gd" id="2"]
> [ext_resource type="Script" path="res://common/attack_data.gd" id="3"]
>
> [sub_resource type="Resource" id="Data"]
> script = ExtResource("3")
> resets_air_action = false
>
> [sub_resource type="CapsuleShape2D" id="Shape"]
> resource_local_to_scene = true
> radius = 11.0
> height = 106.0
>
> [node name="DashThrust" type="Node2D"]
> script = ExtResource("1")
> attack_data = SubResource("Data")
>
> [node name="Hitbox" type="Area2D" parent="."]
> collision_layer = 8
> collision_mask = 80
> monitoring = false
> script = ExtResource("2")
>
> [node name="CollisionShape2D" type="CollisionShape2D" parent="Hitbox"]
> shape = SubResource("Shape")
> '''
> files['ui/placeholder_background.gd']='''extends Node2D
>
>
> func _ready() -> void:
> 	z_index = -100
>
>
> func _draw() -> void:
> 	# A quiet ruined shaft: repeated masonry, inset columns and dim narrow seams
> 	# provide spatial detail that makes the local refraction easy to see.
> 	draw_rect(Rect2(-4096, -4096, 8192, 8192), Color(0.045, 0.055, 0.085))
> 	for row in range(-128, 129):
> 		var y := row * 24.0
> 		draw_line(Vector2(-4096, y), Vector2(4096, y), Color(0.105, 0.13, 0.18), 1.0)
> 		for column in range(-65, 66):
> 			var x := column * 64.0 + (32.0 if row % 2 == 0 else 0.0)
> 			draw_line(Vector2(x, y), Vector2(x, y + 24), Color(0.09, 0.115, 0.16), 1.0)
> 	for column in range(-24, 25):
> 		var x := column * 160.0
> 		draw_rect(Rect2(x - 13, -4096, 26, 8192), Color(0.065, 0.085, 0.125))
> 		draw_line(Vector2(x - 13, -4096), Vector2(x - 13, 4096), Color(0.16, 0.19, 0.25), 2.0)
> 		draw_line(Vector2(x + 13, -4096), Vector2(x + 13, 4096), Color(0.10, 0.14, 0.21), 1.0)
> 		for row in range(-20, 21):
> 			var y := row * 192.0 - 110.0
> 			draw_arc(Vector2(x + 80, y), 64, PI, TAU, 24, Color(0.15, 0.18, 0.24), 2.0)
> 			draw_line(Vector2(x + 16, y), Vector2(x + 16, y + 78), Color(0.1, 0.14, 0.2), 1.0)
> 			draw_line(Vector2(x + 144, y), Vector2(x + 144, y + 78), Color(0.1, 0.14, 0.2), 1.0)
> '''
> files['assets/shaders/dark_stone.gdshader']='''shader_type canvas_item;
> render_mode unshaded;
>
> uniform vec4 stone_color : source_color = vec4(0.11, 0.145, 0.20, 1.0);
> varying vec2 world_pixel;
>
> void vertex() {
> 	world_pixel = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
> }
>
> void fragment() {
> 	vec2 tile = world_pixel / vec2(32.0, 16.0);
> 	tile.x += mod(floor(tile.y), 2.0) * 0.5;
> 	vec2 grid = fract(tile);
> 	float seam = 1.0 - step(0.05, grid.x) * step(0.08, grid.y);
> 	float grain = fract(sin(dot(floor(world_pixel / 4.0), vec2(12.9898, 78.233))) * 43758.5453);
> 	float edge = 1.0 - smoothstep(0.0, 0.035, UV.y);
> 	COLOR = vec4(stone_color.rgb * (0.8 + grain * 0.3) * (1.0 - seam * 0.5) + edge * vec3(0.06, 0.08, 0.12), 1.0);
> }
> '''
> for name,content in files.items():
>     Path(name).write_text(content,encoding='utf-8',newline='\n')
> p=Path('player/player.gd')
> s=p.read_text(encoding='utf-8').replace('var is_dashing = false', 'var dash_sequence: int = 0\nvar is_dashing = false',1)
> s=s.replace('\tis_dashing = true\n', '\tdash_sequence += 1\n\tis_dashing = true\n',1)
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('player/player.tscn')
> s=p.read_text(encoding='utf-8').replace('[sub_resource type="RectangleShape2D"', '[ext_resource type="PackedScene" path="res://player/dash_thrust.tscn" id="5_thrust"]\n\n[sub_resource type="RectangleShape2D"',1)
> s += '\n[node name="DashThrust" parent="." instance=ExtResource("5_thrust")]\n'
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('player/basic_attack.gd')
> s=p.read_text(encoding='utf-8').replace('@export_group("Hit Feedback")', '@export_range(0.0, 16.0, 0.5) var distortion_strength: float = 7.0\n@export_group("Hit Feedback")',1)
> s=s.replace('func request_attack() -> void:\n', '''func request_attack() -> void:
> 	if actor.is_dashing:
> 		var thrust := actor.get_node("DashThrust") as DashThrust
> 		if thrust.request_attack():
> 			cancel_attack()
> 		return
> ''',1)
> s=s.replace('func attack_duration() -> float:', '''func cancel_attack() -> void:
> 	if current_step != 0 and is_instance_valid(visuals[current_step - 1]):
> 		visuals[current_step - 1].release()
> 	for hitbox in hitboxes:
> 		hitbox.deactivate()
> 	is_attacking = false
> 	_queued = false
> 	_followup_left = 0.0
> 	current_step = 0
>
>
> func attack_duration() -> float:''',1)
> s=s.replace('\teffect.fade_duration = trail_fade_duration', '\teffect.fade_duration = trail_fade_duration\n\teffect.distortion_strength = distortion_strength',1)
> a=s.index('func _on_hit_confirmed(')
> s=s[:a]+'''func _on_hit_confirmed(data: AttackData, target: Node2D, hit_pos: Vector2) -> void:
> 	visuals[current_step - 1].flash_hit()
> 	var forward := 1.0 if slashes[current_step - 1].scale.x > 0.0 else -1.0
> 	play_hit_feedback(data, target, hit_pos, Vector2(forward, -0.2).normalized())
>
>
> func play_hit_feedback(data: AttackData, _target: Node2D, hit_pos: Vector2,
> 		direction: Vector2, stop_duration: float = -1.0, allow_bounce: bool = true) -> void:
> 	var impact := IMPACT_SCENE.instantiate() as AttackImpact
> 	impact.particle_count = impact_particle_count
> 	impact.glow_energy = impact_glow_energy
> 	impact.direction = direction
> 	get_tree().current_scene.add_child(impact)
> 	impact.global_position = hit_pos
> 	if allow_bounce and data.resets_air_action and not actor.is_on_floor():
> 		actor.apply_bounce(Vector2(actor.velocity.x, -220.0), true)
> 	juice.hitstop(hitstop_duration if stop_duration < 0.0 else stop_duration)
> 	juice.shake(hit_shake_intensity, hit_shake_duration)
> '''
> p.write_text(s,encoding='utf-8',newline='\n')
> p=Path('ui/main.tscn')
> s=p.read_text(encoding='utf-8')
> s=s.replace('[ext_resource type="Texture2D" uid="uid://ipmqj1pjrr8x" path="res://icon.svg" id="2_vcrq8"]', '[ext_resource type="Script" path="res://ui/placeholder_background.gd" id="2_background"]\n[ext_resource type="Shader" path="res://assets/shaders/dark_stone.gdshader" id="4_stone"]')
> a=s.index('[sub_resource type="Environment"')
> s=s[:a]+'''[sub_resource type="Gradient" id="White"]
> colors = PackedColorArray(1, 1, 1, 1, 1, 1, 1, 1)
>
> [sub_resource type="GradientTexture2D" id="GroundTexture"]
> gradient = SubResource("White")
> width = 1024
> height = 128
>
> [sub_resource type="GradientTexture2D" id="WallTexture"]
> gradient = SubResource("White")
> width = 86
> height = 86
>
> [sub_resource type="ShaderMaterial" id="StoneMaterial"]
> shader = ExtResource("4_stone")
>
> '''+s[a:]
> s=s.replace('position = Vector2(-3.0000153, 64)\nscale = Vector2(5.65625, 1)\ntexture = ExtResource("2_vcrq8")', 'material = SubResource("StoneMaterial")\nposition = Vector2(0, 64)\ntexture = SubResource("GroundTexture")')
> s=s.replace('position = Vector2(121, -43)\nscale = Vector2(0.6718748, 0.671875)\ntexture = ExtResource("2_vcrq8")', 'material = SubResource("StoneMaterial")\nposition = Vector2(121, -43)\ntexture = SubResource("WallTexture")')
> s += '''
> [node name="Background" type="Node2D" parent="."]
> z_index = -100
> script = ExtResource("2_background")
>
> [node name="AttackBackBuffer" type="BackBufferCopy" parent="."]
> z_index = 1
> copy_mode = 2
> '''
> p.write_text(s,encoding='utf-8',newline='\n')
> print('Integrated dash-only thrust input, swept collision, independent hitstop and dark ruined-shaft placeholder scene.')
> '@ | python -`
>
> <details><summary>Ran <code>'&quot;C:\\Program Files\\WindowsApps\\OpenAI.CodexPrimaryRuntime.v26-1207-868-0_26.1207.868.0_x64__3k8sg7r9htsxt\\dependencies\\native\\powershell\\pwsh.exe&quot; -Command '&quot;'&quot;'$godotCheck = Start-Process -FilePath '&quot;'&quot;'&quot;'&quot;'&quot;'D:\\SteamLibrary\\steamapps\\common\\Godot Engine\\godot.windows.opt.tools.64.exe'&quot;'&quot;' -ArgumentList '&quot;'&quot;'--headless'&quot;'&quot;','&quot;'&quot;'--path'&quot;'&quot;','&quot;'&quot;'C:\\Users\\21145\\Desktop\\GAMJAM'&quot;'&quot;','&quot;'&quot;'--editor'&quot;'&quot;','&quot;'&quot;'--import'&quot;'&quot;','&quot;'&quot;'--quit'&quot;'&quot;','&quot;'&quot;'--log-file'&quot;'&quot;','&quot;'&quot;'C:\\Users\\21145\\Desktop\\GAMJAM\\.godot\\combat_import.log'&quot;'&quot;' -WindowStyle Hidden -PassThru -Wait; Get-Content .godot\\combat_import.log; Write-Output \&quot;Godot exit code: &quot;'&quot;'&quot;'$($godotCheck.ExitCode)&quot;'&quot;'&quot;</code></summary>
>
> ```bash
> $ '"C:\\Program Files\\WindowsApps\\OpenAI.CodexPrimaryRuntime.v26-1207-868-0_26.1207.868.0_x64__3k8sg7r9htsxt\\dependencies\\native\\powershell\\pwsh.exe" -Command '"'"'$godotCheck = Start-Process -FilePath '"'"'"'"'"'D:\\SteamLibrary\\steamapps\\common\\Godot Engine\\godot.windows.opt.tools.64.exe'"'"' -ArgumentList '"'"'--headless'"'"','"'"'--path'"'"','"'"'C:\\Users\\21145\\Desktop\\GAMJAM'"'"','"'"'--editor'"'"','"'"'--import'"'"','"'"'--quit'"'"','"'"'--log-file'"'"','"'"'C:\\Users\\21145\\Desktop\\GAMJAM\\.godot\\combat_import.log'"'"' -WindowStyle Hidden -PassThru -Wait; Get-Content .godot\\combat_import.log; Write-Output \"Godot exit code: "'"'"'$($godotCheck.ExitCode)"'"'"
> ```
>
> Running
>
> Auto-review
>
> Status: denied
> Rationale: Automatic approval review failed: You’ve hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/settings/usage to purchase more credits or try again at 5:58 PM.
>
> </details>
>
> </details>
>
> System error
>
> You’ve hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/settings/usage to purchase more credits or try again at 5:58 PM.
</details>
