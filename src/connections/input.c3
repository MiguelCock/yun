module yun::connections;

import std::math::geometry;
import raylib6::rl;
import yun::imports;
import yun::input;
import yun::project;
import yun::symbols;
import yun::ui;

fn ConnectionTarget Connections.handle_keys(
	&self,
	project::Project* project,
	imports::ImportIndex* index,
	symbols::Symbols* symbols
)
{
	ConnectionTarget target = { .valid = false };
	if (!self.open || !self.focused) return target;
	self.refresh(project, index, symbols);
	self.ensure_details(project, symbols);
	if (self.focus_level == ConnectionFocusLevel.DETAIL)
	{
		if (input::key_pressed(rl::RLKeyboardKey.ESCAPE) || input::key_pressed(rl::RLKeyboardKey.LEFT))
		{
			self.focus_level = ConnectionFocusLevel.MODULES;
			self.detail_hover = -1;
			return target;
		}
		if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
		{
			self.move_detail_selection(-1);
		}
		else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
		{
			self.move_detail_selection(1);
		}
		else if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
		{
			self.move_detail_selection(-self.detail_visible_rows());
		}
		else if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
		{
			self.move_detail_selection(self.detail_visible_rows());
		}
		else if (input::key_pressed(rl::RLKeyboardKey.HOME))
		{
			self.move_detail_selection(-(int)self.detail_rows.len());
		}
		else if (input::key_pressed(rl::RLKeyboardKey.END))
		{
			self.move_detail_selection((int)self.detail_rows.len());
		}
		else if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
		{
			ConnectionTarget result = self.detail_target_for_row(self.detail_selected);
			if (result.valid)
			{
				self.focused = false;
				self.detail_hover = -1;
			}
			return result;
		}
		return target;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.close();
		return target;
	}
	if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		self.move_selection(-1, project, symbols);
	}
	else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		self.move_selection(1, project, symbols);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		self.move_selection(-self.visible_rows(), project, symbols);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		self.move_selection(self.visible_rows(), project, symbols);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.move_selection(-(int)self.rows.len(), project, symbols);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		self.move_selection((int)self.rows.len(), project, symbols);
	}
	else if (input::key_pressed(
		rl::RLKeyboardKey.RIGHT
	) || input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		return self.enter_detail_list(project, symbols);
	}
	return target;
}

fn ConnectionTarget Connections.update_input(
	&self,
	project::Project* project,
	imports::ImportIndex* index,
	symbols::Symbols* symbols
)
{
	ConnectionTarget target = { .valid = false };
	if (!self.open) return target;

	self.refresh(project, index, symbols);
	self.ensure_details(project, symbols);
	ui::interaction_push_layer(connections_panel_widget(), (int)ui::InteractionLayer.DOCK);
	defer ui::interaction_pop_layer();
	Rect panel = self.content_panel_rect();
	self.clamp_scroll();
	self.clamp_detail_scroll();
	self.rebuild_hits(panel);
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	RLVector2 mouse        = ui::interaction_pointer();
	bool left_pressed      = pointer_available && ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	bool inside            = pointer_available && ui::interaction_pointer_over(panel);
	bool scrolled          = false;
	bool handled           = false;
	if (pointer_available)
	{
		if (!inside)
		{
			self.hover = -1;
			self.detail_hover = -1;
			if (left_pressed) self.focused = false;
		}
		else
		{
			float list_w = LIST_WIDTH * ui::scale();
			if (left_pressed)
			{
				self.focused = true;
				if (mouse[0] > panel.x + list_w)
				{
					self.focus_level = ConnectionFocusLevel.DETAIL;
					if (self.detail_selected < 0 && self.detail_rows.len() > 0) self.detail_selected = 0;
				}
				else
				{
					self.focus_level = ConnectionFocusLevel.MODULES;
				}
			}
			float wheel = ui::interaction_wheel_move();
			if (wheel != 0.0f)
			{
				int notches = (int)wheel;
				if (notches != 0)
				{
					if (mouse[0] > panel.x + list_w)
					{
						Rect detail_clip = self.detail_clip_rect(panel);
						ui::interaction_push_clip(detail_clip);
						if (ui::interaction_pointer_over(detail_clip))
						{
							self.detail_scroll -= (float)notches * 3.0f;
							self.clamp_detail_scroll();
							self.rebuild_hits(panel);
							scrolled = true;
						}
						ui::interaction_pop_clip();
					}
					else
					{
						Rect list_clip = self.list_clip_rect(panel);
						ui::interaction_push_clip(list_clip);
						if (ui::interaction_pointer_over(list_clip))
						{
							ui::ScrollList list = self.list_scroll();
							list.scroll_by(-notches * 3);
							self.scroll = list.scroll;
							scrolled = true;
						}
						ui::interaction_pop_clip();
					}
				}
			}
			int hovered_detail = -1;
			bool over_hit      =  false;
			Rect detail_clip   =  self.detail_clip_rect(panel);
			ui::interaction_push_clip(detail_clip);
			for (sz i = 0; i < self.hits.len(); i++)
			{
				ConnectionHit hit = self.hits.get(i);
				if (!ui::interaction_pointer_over(hit.rect)) continue;
				over_hit = true;
				hovered_detail = hit.detail_row;
				(void)ui::interaction_hover_cursor(hit.widget, hit.rect, rl::RLMouseCursor.POINTING_HAND, 5);
				if (left_pressed && !ui::interaction_pointer_consumed())
				{
					if (ui::interaction_press(hit.widget, hit.rect))
					{
						if (hit.detail_row >= 0)
						{
							self.detail_selected = hit.detail_row;
							self.focus_level = ConnectionFocusLevel.DETAIL;
						}
						if (hit.path.len > 0)
						{
							target.valid = true;
							target.path = hit.path;
							target.line = hit.line;
							target.column = hit.column;
							self.focused = false;
							self.detail_hover = -1;
							ui::interaction_consume_pointer();
							ui::interaction_pop_clip();
							self.register_targets(panel);
							return target;
						}
						ui::interaction_focus_set(hit.widget);
						handled = true;
					}
				}
				break;
			}
			ui::interaction_pop_clip();
			self.detail_hover = over_hit ? hovered_detail : -1;
			Rect list_clip = self.list_clip_rect(panel);
			ui::interaction_push_clip(list_clip);
			int row = self.row_at(mouse);
			if (row >= 0 && self.rows.get((sz)row).kind != ConnectionRowKind.MODULE) row = -1;
			self.hover = row;
			if (row >= 0)
			{
				ui::ScrollList list = self.list_scroll();
				(void)ui::interaction_hover_cursor(
					connections_row_widget(row),
					list.row_rect(row),
					rl::RLMouseCursor.POINTING_HAND,
					5
				);
				if (left_pressed && !ui::interaction_pointer_consumed() && ui::interaction_press(
					connections_row_widget(row),
					list.row_rect(row)
				))
				{
					self.select_row(row, false, project, symbols);
					self.focus_level = ConnectionFocusLevel.MODULES;
					handled = true;
				}
			}
			ui::interaction_pop_clip();
			if (left_pressed && inside && !ui::interaction_pointer_consumed()) handled = true;
		}
		if ((scrolled || handled) && !ui::interaction_pointer_consumed()) ui::interaction_consume_pointer();
	}
	self.clamp_scroll();
	self.clamp_detail_scroll();
	self.rebuild_hits(panel);
	self.register_targets(panel);
	return target;
}