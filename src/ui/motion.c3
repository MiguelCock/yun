module yun::ui;

import raylib6::rl;
import std::math;
import std::math::ease;

bool g_animations = true;

const float DURATION_FAST  = 0.10f;
const float DURATION_BASE  = 0.14f;
const float DURATION_SLOW  = 0.24f;
const float MOTION_SECONDS = DURATION_BASE;

fn void set_animations(bool enabled)
{
	g_animations = enabled;
}

fn bool animations()
{
	return g_animations;
}

fn bool reduced_motion()
{
	return !g_animations;
}

enum Easing : int
{
	LINEAR,
	OUT_CUBIC,
	SMOOTHSTEP,
}

fn float ease_out_cubic(float t)
{
	return ease::cubic_out(math::clamp(t, 0.0f, 1.0f));
}

fn float ease_smoothstep(float t)
{
	return ease::smoothstep(math::clamp(t, 0.0f, 1.0f));
}

fn float ease_apply(Easing easing, float t)
{
	switch (easing)
	{
		case Easing.LINEAR:
			return ease::linear(math::clamp(t, 0.0f, 1.0f));
		case Easing.OUT_CUBIC:
			return ease::cubic_out(math::clamp(t, 0.0f, 1.0f));
		case Easing.SMOOTHSTEP:
			return ease::smoothstep(math::clamp(t, 0.0f, 1.0f));
	}
}

struct Motion
{
	float value;
	float start;
	float target;
	float progress;
	float duration;
	Easing easing;
}

fn void Motion.configure(&self, float duration, Easing easing = Easing.LINEAR)
{
	self.duration = duration > 0.0f ? duration : DURATION_BASE;
	self.easing = easing;
}

fn void Motion.update_target(&self, float target, float dt = -1.0f)
{
	target = math::clamp(target, 0.0f, 1.0f);
	if (target != self.target)
	{
		self.start = self.value;
		self.target = target;
		self.progress = 0.0f;
	}
	if (!g_animations)
	{
		self.value = self.target;
		self.start = self.target;
		self.progress = 1.0f;
		return;
	}
	float delta = dt;
	if (delta < 0.0f) delta = rl::get_frame_time();
	if (delta < 0.0f) delta = 0.0f;
	float span     = math::abs(self.target - self.start);
	float duration = self.duration > 0.0f ? self.duration : DURATION_BASE;
	if (span > 0.0f) duration *= span;
	self.progress += delta / duration;
	if (self.progress > 1.0f) self.progress = 1.0f;
	float eased = ease_apply(self.easing, self.progress);
	self.value = self.start + (self.target - self.start) * eased;
}

fn void Motion.update(&self, bool visible, float dt = -1.0f)
{
	self.update_target(visible ? 1.0f : 0.0f, dt);
}

fn float Motion.alpha(&self, float scale = 1.0f)
{
	return math::clamp(self.value, 0.0f, 1.0f) * scale;
}

fn float Motion.offset(&self, float distance)
{
	return (1.0f - self.value) * distance;
}

fn bool caret_blink_visible(double elapsed, int blink_ms)
{
	if (blink_ms <= 0) return true;
	float period = (float)blink_ms / 1000.0f;
	if (period <= 0.0f) return true;
	float time  = (float)elapsed;
	float phase = time - math::floor(time / period) * period;
	return phase < period * 0.5f;
}

fn bool caret_visible(double elapsed, int blink_ms)
{
	if (reduced_motion()) return true;
	return caret_blink_visible(elapsed, blink_ms);
}

fn String loading_glyph_for(double now, bool reduced)
{
	if (reduced) return "...";
	int frame = (int)(now * 6.0);
	if (frame < 0) frame = 0;
	switch (frame % 4)
	{
		case 0:
			return "|";
		case 1:
			return "/";
		case 2:
			return "-";
		case 3:
			return "\\";
	}
	return "|";
}

fn String loading_glyph(double now)
{
	return loading_glyph_for(now, reduced_motion());
}