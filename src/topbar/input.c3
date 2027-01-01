module yun::topbar;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::imports;
import yun::ui;

fn void TopBar.clear_action_states(&self)
{
	for (usz i = 0; i < MAX_BAR_SLOTS; i++)
	{
		self.action_hovered[i] = false;
		self.action_pressed[i] = false;
	}
	self.zoom_out_state = ui::ControlState.NORMAL;
	self.zoom_pct_state = ui::ControlState.NORMAL;
	self.zoom_in_state = ui::ControlState.NORMAL;
}

fn ui::ControlState topbar_zoom_state(bool hovered, bool pointer_down)
{
	if (!hovered) return ui::ControlState.NORMAL;
	return ui::control_state_from({ .hovered = true, .pressed = hovered && pointer_down });
}

fn void TopBar.update_zoom_targets(&self, bool pointer_down)
{
	if (self.zoom_out_hit.width > 0.0f && self.zoom_out_hit.height > 0.0f)
	{
		ui::WidgetId id = topbar_zoom_out_widget();
		ui::interaction_register_target(id, "topbar.zoom.out", self.zoom_out_hit);
		bool hovered = ui::interaction_hover(id, self.zoom_out_hit);
		self.zoom_out_state = topbar_zoom_state(hovered, pointer_down);
		if (hovered)
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			commands::CommandDef def = commands::command_def(commands::CommandId.ZOOM_OUT);
			ui::tooltip_shortcut(def.label, def.shortcut);
		}
	}
	if (self.zoom_pct_hit.width > 0.0f && self.zoom_pct_hit.height > 0.0f)
	{
		ui::WidgetId id = topbar_zoom_pct_widget();
		ui::interaction_register_target(id, "topbar.zoom.pct", self.zoom_pct_hit);
		bool hovered = ui::interaction_hover(id, self.zoom_pct_hit);
		self.zoom_pct_state = topbar_zoom_state(hovered, pointer_down);
		if (hovered)
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			commands::CommandDef def = commands::command_def(commands::CommandId.ZOOM_RESET);
			ui::tooltip_shortcut(def.label, def.shortcut);
		}
	}
	if (self.zoom_in_hit.width > 0.0f && self.zoom_in_hit.height > 0.0f)
	{
		ui::WidgetId id = topbar_zoom_in_widget();
		ui::interaction_register_target(id, "topbar.zoom.in", self.zoom_in_hit);
		bool hovered = ui::interaction_hover(id, self.zoom_in_hit);
		self.zoom_in_state = topbar_zoom_state(hovered, pointer_down);
		if (hovered)
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			commands::CommandDef def = commands::command_def(commands::CommandId.ZOOM_IN);
			ui::tooltip_shortcut(def.label, def.shortcut);
		}
	}
}

fn void TopBar.sync_interaction_focus(
	&self,
	bool has_project,
	bool has_buffer,
	float screen_w,
	float screen_h,
	usz total
)
{
	ui::WidgetId focused_id = ui::interaction_focused();
	if (topbar_owns_focus_widget(focused_id) && ui::interaction_take_semantic_focus())
	{
		uint local = ui::interaction_widget_local(focused_id);
		int index  = (int)(local - TOPBAR_ACTION_WIDGET_BASE);
		if (index >= 0 && index < (int)total && self.button_selectable_for(
			g_position,
			(usz)index,
			has_project,
			has_buffer,
			screen_w,
			screen_h
		))
		{
			self.selected = index;
			return;
		}
	}
	bool valid = self.selected >= 0 && self.selected < (int)total && self.button_selectable_for(
		g_position,
		(usz)self.selected,
		has_project,
		has_buffer,
		screen_w,
		screen_h
	);
	if (valid)
	{
		ui::interaction_focus_set(topbar_action_widget((usz)self.selected));
	}
	else if (topbar_owns_focus_widget(focused_id))
	{
		ui::interaction_focus_clear();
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

fn int TopBar.update_frame(
	&self,
	float screen_w,
	float screen_h,
	TopBarFrame frame,
	double now,
	bool focused,
	bool allow_keyboard = true
)
{
	self.update_status_layout(frame, screen_w, screen_h);
	int result = self.update_interaction(
		screen_w,
		screen_h,
		frame.has_project,
		frame.has_buffer,
		now,
		focused,
		allow_keyboard
	);
	self.updated_this_frame = true;
	return result;
}

fn int TopBar.update_frame_screen(&self, TopBarFrame frame, double now, bool focused, bool allow_keyboard = true)
{
	return self.update_frame(
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height(),
		frame,
		now,
		focused,
		allow_keyboard
	);
}

fn int TopBar.update_for(
	&self,
	float screen_w,
	float screen_h,
	bool has_project,
	bool has_buffer,
	double now,
	bool focused,
	bool allow_keyboard = true
)
{
	TopBarFrame frame = {
		.has_project = has_project,
		.has_buffer = has_buffer,
		.zoom = 1.0f,
	};
	return self.update_frame(screen_w, screen_h, frame, now, focused, allow_keyboard);
}

fn int TopBar.update(&self, bool has_project, bool has_buffer, double now, bool focused)
{
	return self.update_for(
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height(),
		has_project,
		has_buffer,
		now,
		focused
	);
}

fn int TopBar.update_interaction(
	&self,
	float screen_w,
	float screen_h,
	bool has_project,
	bool has_buffer,
	double now,
	bool focused,
	bool allow_keyboard
)
{
	ui::WidgetId panel_id = topbar_panel_widget();
	ui::interaction_push_layer(panel_id, (int)ui::InteractionLayer.PANEL);
	defer ui::interaction_pop_layer();
	self.clear_action_states();
	bool keyboard_active = focused && allow_keyboard;
	if (keyboard_active && self.focus_scope == 0)
	{
		self.focus_scope = ui::interaction_focus_capture_overlay();
	}
	if (!focused && self.focus_scope != 0) self.release_focus_scope();
	bool own_scope = keyboard_active && self.owns_focus_scope();
	Rect bar       = bar_rect_for(g_position, screen_w, screen_h);
	usz total      = commands::bar_command_count();
	if (total > MAX_BAR_SLOTS) total = MAX_BAR_SLOTS;
	ui::interaction_unregister_target_prefix("topbar");
	ui::interaction_register_target(panel_id, "topbar", bar);
	for (usz i = 0; i < total; i++)
	{
		Rect r = self.button_rect_for(g_position, i, screen_w, screen_h);
		if (r.width <= 0.0f) continue;
		ui::interaction_register_target_indexed(topbar_action_widget(i), "topbar.action.", (int)i, r);
	}
	if (own_scope) self.sync_interaction_focus(has_project, has_buffer, screen_w, screen_h, total);
	if (self.counter_hit.width > 0.0f && self.counter_hit.height > 0.0f)
	{
		ui::interaction_register_target(topbar_count_widget(), "topbar.problems", self.counter_hit);
	}
	bool pointer_valid    = ui::interaction_pointer_valid();
	bool pointer_down     = ui::interaction_pointer_down(rl::RLMouseButton.LEFT);
	bool pointer_pressed  = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	bool pointer_released = ui::interaction_pointer_released(rl::RLMouseButton.LEFT);
	RLVector2 pointer     = ui::interaction_pointer();
	self.update_zoom_targets(pointer_down);
	int semantic_command = self.take_semantic_action();
	if (semantic_command >= 0) return semantic_command;
	bool bar_active = pointer_valid && ui::interaction_pointer_over(bar);
	if (!bar_active)
	{
		self.active = -1;
		self.zoom_repeat.stop();
	}
	else
	{
		int zoom_cmd = self.zoom_update(pointer, pointer_pressed, pointer_down, now);
		if (zoom_cmd >= 0)
		{
			ui::interaction_consume_pointer();
			self.active = -1;
			return zoom_cmd;
		}
		if (pointer_pressed && self.counter_hit.width > 0.0f && self.counter_hit.height > 0.0f
			&& ui::interaction_pointer_in(
			self.counter_hit
		))
		{
			ui::interaction_consume_pointer();
			self.active = -1;
			return (int)commands::CommandId.PROBLEMS;
		}
		if (pointer_pressed) self.active = -1;
	}
	int activated = -1;
	for (usz i = 0; i < total; i++)
	{
		CommandDef def = commands::bar_command(i);
		Rect r         = self.button_rect_for(g_position, i, screen_w, screen_h);
		if (r.width <= 0.0f) continue;
		bool enabled                 = commands::command_enabled(def.id, has_project, has_buffer);
		bool arrow_button            = def.id == commands::CommandId.TOGGLE_ARROWS_OVERLAY;
		ui::ComponentOptions options = ui::component_options();
		options.disabled = !enabled;
		options.focusable = own_scope;
		options.focus_order = (int)i;
		options.tooltip = enabled ? def.label : "";
		options.tooltip_shortcut = def.shortcut;
		options.label = def.label;
		options.value = def.shortcut;
		options.hint = def.description;
		options.semantic_parent = topbar_panel_widget();
		options.semantic_order = 100 + (int)i;
		ui::WidgetId widget       = topbar_action_widget(i);
		ui::ComponentState result = ui::component_update_for(ui::ComponentKind.BUTTON, widget, r, options);
		self.action_hovered[i] = result.hovered;
		self.action_pressed[i] = result.pressed;
		if (result.pointer_pressed) self.active = (int)def.id;
		if (result.hovered)
		{
			if (!enabled)
			{
				ui::tooltip_shortcut(def.label, def.shortcut);
			}
			else if (arrow_button)
			{
				ui::tooltip_shortcut(string::format(tmem, "Connections: %s", imports::mode_name()), def.shortcut);
			}
		}
		if (enabled && result.activated)
		{
			bool keyboard_activation = own_scope && ui::interaction_focus_activation() == widget;
			bool pointer_activation  = bar_active && self.active == (int)def.id;
			if (keyboard_activation || pointer_activation || result.semantic_activated) activated = (int)def.id;
		}
	}
	if (bar_active && pointer_pressed && ui::interaction_pointer_over(bar)) ui::interaction_consume_pointer();
	if (!bar_active || !pointer_down || pointer_released) self.active = -1;
	return activated;
}