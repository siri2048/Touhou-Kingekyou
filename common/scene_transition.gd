class_name SceneTransition
extends RefCounted

# 一次切换共用这段时长。两侧都有动画时，淡出和淡入各占一半。
const DURATION := 0.5
const HALF_DURATION := DURATION * 0.5


static func fade(overlay: ColorRect, opacity: float, duration := DURATION) -> Tween:
	overlay.show()
	var tween := overlay.create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(overlay, ^"color:a", opacity, duration)
	return tween
