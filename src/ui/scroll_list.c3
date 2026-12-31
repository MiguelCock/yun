module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::theme;

fn Rect rect_inset(Rect r, float horizontal, float vertical)
{
	float width  = r.width - horizontal * 2.0f;
	float height = r.height - vertical * 2.0f;
	return {
		.x = r.x + horizontal,
		.y = r.y + vertical,
		.width = width > 0.0f ? width : 0.0f,
		.height = height > 0.0f ? height : 0.0f,
	};
}

fn Rect rect_centered_in(Rect outer, float width, float height)
{
	RLVector2 center = outer.center();
	return {
		.x = center[0] - width * 0.5f,
		.y = center[1] - height * 0.5f,
		.width = width,
		.height = height,
	};
}

struct ScrollList
{
	Rect bounds;
	float row_height;
	int row_count;
	int scroll;
}

fn int ScrollList.visible_rows(&self)
{
	if (self.row_height <= 0.0f || self.bounds.height <= 0.0f) return 0;
	int rows = (int)(self.bounds.height / self.row_height);
	return rows > 0 ? rows : 0;
}

fn int ScrollList.max_scroll(&self)
{
	int visible = self.visible_rows();
	if (visible <= 0) return 0;
	int extra = self.row_count - visible;
	return extra > 0 ? extra : 0;
}

fn void ScrollList.clamp(&self)
{
	int max = self.max_scroll();
	if (self.scroll < 0) self.scroll = 0;
	if (self.scroll > max) self.scroll = max;
}

fn void ScrollList.scroll_by(&self, int delta)
{
	self.scroll += delta;
	self.clamp();
}

fn void ScrollList.ensure_visible(&self, int row)
{
	if (self.visible_rows() <= 0 || row < 0 || row >= self.row_count)
	{
		self.clamp();
		return;
	}
	if (row < self.scroll) self.scroll = row;
	if (row >= self.scroll + self.visible_rows()) self.scroll = row - self.visible_rows() + 1;
	self.clamp();
}

fn bool ScrollList.row_visible(&self, int row)
{
	if (row < 0 || row >= self.row_count) return false;
	if (row < self.scroll) return false;
	return row < self.scroll + self.visible_rows();
}

fn Rect ScrollList.row_rect(&self, int row)
{
	return {
		.x = self.bounds.x,
		.y = self.bounds.y + (float)(row - self.scroll) * self.row_height,
		.width = self.bounds.width,
		.height = self.row_height,
	};
}

fn int ScrollList.row_at(&self, RLVector2 point)
{
	if (!pointer_in(self.bounds, point) || self.row_height <= 0.0f) return -1;
	float offset = point[1] - self.bounds.y;
	if (offset < 0.0f) return -1;
	int slot = (int)(offset / self.row_height);
	if (slot < 0 || slot >= self.visible_rows()) return -1;
	int row = self.scroll + slot;
	if (row < 0 || row >= self.row_count) return -1;
	return row;
}

fn bool ScrollList.handle_wheel(&self, RLVector2 point, float wheel, int lines_per_notch = 3)
{
	if (!pointer_in(self.bounds, point) || wheel == 0.0f) return false;
	int notches = (int)wheel;
	if (notches != 0) self.scroll_by(-notches * lines_per_notch);
	return true;
}

fn void ScrollList.draw_scrollbar(&self, Rect track)
{
	draw_scrollbar(
		track,
		(float)self.row_count * self.row_height,
		self.bounds.height,
		(float)self.scroll * self.row_height,
		false,
		theme::current().editor_scrollbar,
		theme::current().panel_dim,
		theme::current().panel_text
	);
}

const double HOLD_REPEAT_DELAY    = 0.30;
const double HOLD_REPEAT_INTERVAL = 0.04;

struct HoldRepeat
{
	int direction;
	double delay;
	double interval;
	double next;
}

fn HoldRepeat hold_repeat(double delay = HOLD_REPEAT_DELAY, double interval = HOLD_REPEAT_INTERVAL)
{
	return {
		.delay = delay >= 0.0 ? delay : HOLD_REPEAT_DELAY,
		.interval = interval > 0.0 ? interval : HOLD_REPEAT_INTERVAL,
	};
}

fn void HoldRepeat.start(&self, int direction, double now)
{
	self.direction = direction;
	self.next = now + self.delay;
}

fn void HoldRepeat.stop(&self)
{
	self.direction = 0;
	self.next = 0.0;
}

fn int HoldRepeat.tick(&self, int held, double now)
{
	if (self.direction == 0) return 0;
	if (held != self.direction)
	{
		self.stop();
		return 0;
	}
	if (now < self.next) return 0;
	self.next = now + self.interval;
	return self.direction;
}