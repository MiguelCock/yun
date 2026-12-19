module yun::topbar;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::input;
import yun::ui;

fn void TopBar.update_expansion(&self, RLVector2 mouse, bool focused)
{
	float step = expand_step(rl::get_frame_time(), ui::reduced_motion());
	usz count  = commands::bar_command_count();
	for (usz i = 0; i < count && i < MAX_BAR_SLOTS; i++)
	{
		Rect r = self.button_rect_for(g_position, i, (float)rl::get_screen_width(), (float)rl::get_screen_height());
		if (r.width <= 0.0f)
		{
			self.expand[i] = 0.0f;
			continue;
		}
		bool hovered  = horizontal_position(g_position) && ui::pointer_in(r, mouse);
		bool selected = focused && (int)i == self.selected;
		float target  = (hovered || selected) ? 1.0f : 0.0f;
		if (self.expand[i] < target)
		{
			self.expand[i] += step;
			if (self.expand[i] > target) self.expand[i] = target;
		}
		else if (self.expand[i] > target)
		{
			self.expand[i] -= step;
			if (self.expand[i] < target) self.expand[i] = target;
		}
	}
}

fn int TopBar.hit_button(&self, RLVector2 screen, bool has_project, bool has_buffer)
{
	for (usz i = 0; i < commands::bar_command_count(); i++)
	{
		CommandDef def = commands::bar_command(i);
		if (!commands::command_enabled(def.id, has_project, has_buffer)) continue;
		Rect r = self.button_rect_for(g_position, i, (float)rl::get_screen_width(), (float)rl::get_screen_height());
		if (r.width > 0.0f && screen[0] >= r.x && screen[0] <= r.x + r.width && screen[1] >= r.y
			&& screen[1] <= r.y + r.height) return (int)def.id;
	}
	return -1;
}

fn bool button_enabled(usz index, bool has_project, bool has_buffer)
{
	CommandDef def = commands::bar_command(index);
	return commands::command_enabled(def.id, has_project, has_buffer);
}

fn bool TopBar.button_visible_for(&self, TopBarPosition position, usz index, float screen_w, float screen_h)
{
	if (index >= commands::bar_command_count() || index >= MAX_BAR_SLOTS) return false;
	Rect rect = self.button_rect_for(position, index, screen_w, screen_h);
	return rect.width > 0.0f && rect.height > 0.0f;
}

fn bool TopBar.button_selectable_for(
	&self,
	TopBarPosition position,
	usz index,
	bool has_project,
	bool has_buffer,
	float screen_w,
	float screen_h
)
{
	return button_enabled(
		index,
		has_project,
		has_buffer
	) && self.button_visible_for(position, index, screen_w, screen_h);
}

fn void TopBar.clamp_selection_for(&self, bool has_project, bool has_buffer, float screen_w, float screen_h)
{
	usz count = commands::bar_command_count();
	if (count == 0)
	{
		self.selected = 0;
		return;
	}
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= (int)count) self.selected = (int)count - 1;
	if (self.button_selectable_for(g_position, (usz)self.selected, has_project, has_buffer, screen_w, screen_h))
	{
		return;
	}
	for (usz i = 0; i < count; i++)
	{
		if (self.button_selectable_for(g_position, i, has_project, has_buffer, screen_w, screen_h))
		{
			self.selected = (int)i;
			return;
		}
	}
}

fn void TopBar.clamp_selection(&self, bool has_project, bool has_buffer)
{
	self.clamp_selection_for(has_project, has_buffer, (float)rl::get_screen_width(), (float)rl::get_screen_height());
}

fn void TopBar.move_selection_for(&self, int delta, bool has_project, bool has_buffer, float screen_w, float screen_h)
{
	usz count = commands::bar_command_count();
	if (count == 0) return;
	int step      = delta > 0 ? 1 : -1;
	int remaining = delta > 0 ? delta : -delta;
	int current   = self.selected;
	for (int i = 0; i < remaining; i++)
	{
		int next   = current;
		bool found = false;
		for (usz j = 0; j < count; j++)
		{
			next += step;
			if (next < 0) next = (int)count - 1;
			if (next >= (int)count) next = 0;
			if (self.button_selectable_for(g_position, (usz)next, has_project, has_buffer, screen_w, screen_h))
			{
				found = true;
				break;
			}
		}
		if (!found) break;
		current = next;
	}
	self.selected = current;
}

fn void TopBar.move_selection(&self, int delta, bool has_project, bool has_buffer)
{
	self.move_selection_for(
		delta,
		has_project,
		has_buffer,
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height()
	);
}

fn int TopBar.activate_for(&self, bool has_project, bool has_buffer, float screen_w, float screen_h)
{
	usz count = commands::bar_command_count();
	if (count == 0) return -1;
	if (self.selected < 0 || self.selected >= (int)count) return -1;
	CommandDef def = commands::bar_command((usz)self.selected);
	if (!commands::command_enabled(def.id, has_project, has_buffer)) return -1;
	if (!self.button_visible_for(g_position, (usz)self.selected, screen_w, screen_h)) return -1;
	return (int)def.id;
}

fn int TopBar.activate(&self, bool has_project, bool has_buffer)
{
	return self.activate_for(has_project, has_buffer, (float)rl::get_screen_width(), (float)rl::get_screen_height());
}

fn int TopBar.zoom_command_at(&self, RLVector2 screen)
{
	if (self.zoom_out_hit.width > 0.0f && self.zoom_out_hit.height > 0.0f && ui::pointer_in(
		self.zoom_out_hit,
		screen
	)) return (int)commands::CommandId.ZOOM_OUT;
	if (self.zoom_in_hit.width > 0.0f && self.zoom_in_hit.height > 0.0f && ui::pointer_in(
		self.zoom_in_hit,
		screen
	)) return (int)commands::CommandId.ZOOM_IN;
	if (self.zoom_pct_hit.width > 0.0f && self.zoom_pct_hit.height > 0.0f && ui::pointer_in(
		self.zoom_pct_hit,
		screen
	)) return (int)commands::CommandId.ZOOM_RESET;
	return -1;
}

fn int TopBar.zoom_update(&self, RLVector2 screen, bool mouse_pressed, bool mouse_down, double now)
{
	if (mouse_pressed)
	{
		int zoom_cmd = self.zoom_command_at(screen);
		if (zoom_cmd >= 0)
		{
			self.zoom_repeat.stop();
			if (zoom_cmd == (int)commands::CommandId.ZOOM_IN)
			{
				self.zoom_repeat.start(1, now);
			}
			else if (zoom_cmd == (int)commands::CommandId.ZOOM_OUT)
			{
				self.zoom_repeat.start(-1, now);
			}
			return zoom_cmd;
		}
		self.zoom_repeat.stop();
		return -1;
	}
	if (self.zoom_repeat.direction == 0) return -1;
	int held = 0;
	if (mouse_down)
	{
		int hovered = self.zoom_command_at(screen);
		if (hovered == (int)commands::CommandId.ZOOM_IN && self.zoom_repeat.direction > 0)
		{
			held = 1;
		}
		else if (hovered == (int)commands::CommandId.ZOOM_OUT && self.zoom_repeat.direction < 0)
		{
			held = -1;
		}
	}
	int dir = self.zoom_repeat.tick(held, now);
	if (dir > 0) return (int)commands::CommandId.ZOOM_IN;
	if (dir < 0) return (int)commands::CommandId.ZOOM_OUT;
	return -1;
}

fn int TopBar.update(&self, RLVector2 screen, bool has_project, bool has_buffer, double now)
{
	if (!contains_screen(screen))
	{
		self.active = -1;
		self.zoom_repeat.stop();
		return -1;
	}

	bool mouse_pressed = input::mouse_button_pressed(rl::RLMouseButton.LEFT);
	bool mouse_down    = input::mouse_button_down(rl::RLMouseButton.LEFT);
	int zoom_cmd       = self.zoom_update(screen, mouse_pressed, mouse_down, now);
	if (zoom_cmd >= 0) return zoom_cmd;
	if (mouse_pressed && self.counter_hit.width > 0.0f && screen[0] >= self.counter_hit.x
		&& screen[0] <= self.counter_hit.x + self.counter_hit.width
		&& screen[1] >= self.counter_hit.y
		&& screen[1] <= self.counter_hit.y + self.counter_hit.height)
	{
		return (int)commands::CommandId.PROBLEMS;
	}

	if (mouse_pressed)
	{
		self.active = self.hit_button(screen, has_project, has_buffer);
	}
	if (input::mouse_button_released(rl::RLMouseButton.LEFT))
	{
		int index  = self.hit_button(screen, has_project, has_buffer);
		int active = self.active;
		self.active = -1;
		if (index >= 0 && index == active) return index;
	}
	return -1;
}