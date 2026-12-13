extends RefCounted
## Walk-only helpers. Call merged_copy once per character resource, never per tick.
const WALK = preload("res://NoviceWalkV14/walk_v14.tres")
const DIRS = ["N","NE","E","SE","S","SW","W","NW"]
const PIVOT = Vector2(192, 472)
const CENTERED_OFFSET = Vector2(0, -216)
const CYCLE_SECONDS = 1.12

static func facing(motion: Vector2, last: String = "S", dead_zone: float = 0.001) -> String:
    if motion.length_squared() <= dead_zone * dead_zone:
        return last
    var index := roundi(atan2(motion.x, -motion.y) / (PI / 4.0))
    return DIRS[posmod(index, 8)]

static func merged_copy(original: SpriteFrames) -> SpriteFrames:
    var result := SpriteFrames.new()
    result.remove_animation(&"default")
    for source in [original, WALK]:
        if source == null:
            continue
        for clip in source.get_animation_names():
            if result.has_animation(clip):
                result.remove_animation(clip)
            result.add_animation(clip)
            result.set_animation_speed(clip, source.get_animation_speed(clip))
            result.set_animation_loop(clip, source.get_animation_loop(clip))
            if source.has_method("get_animation_loop_mode") and result.has_method("set_animation_loop_mode"):
                result.call("set_animation_loop_mode", clip, source.call("get_animation_loop_mode", clip))
            for i in range(source.get_frame_count(clip)):
                result.add_frame(clip, source.get_frame_texture(clip,i), source.get_frame_duration(clip,i))
    return result

## Use only when the existing state machine selects Walk.
## Do not modify the actor's velocity, collision, scale or other states here.
static func play_walk(sprite: AnimatedSprite2D, direction: String) -> void:
    var target := StringName("walk_" + direction)
    if not WALK.has_animation(target) or not sprite.sprite_frames.has_animation(target):
        push_error("Missing walk direction: " + direction)
        return
    if sprite.animation == target:
        if not sprite.is_playing():
            sprite.play()
        return
    var continuing := WALK.has_animation(sprite.animation)
    var index := sprite.frame
    var fraction := sprite.frame_progress
    sprite.play(target)
    if continuing:
        sprite.set_frame_and_progress(index % 28, fraction)
