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
	Rect panel        = self.panel_rect();
	float list_w      = LIST_WIDTH * ui::scale();
	RLVector2 mouse   = input::mouse_position();
	bool inside       = ui::pointer_in(panel, mouse);
	bool left_pressed = input::mouse_button_pressed(rl::RLMouseButton.LEFT);
	if (!inside)
	{
		self.hover = -1;
		self.detail_hover = -1;
		if (left_pressed) self.focused = false;
		return target;
	}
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

	float wheel = input::mouse_wheel_move();
	if (wheel != 0.0f)
	{
		int notches = (int)wheel;
		if (notches != 0)
		{
			if (mouse[0] > panel.x + list_w)
			{
				self.detail_scroll -= (float)notches * 3.0f;
				self.clamp_detail_scroll();
			}
			else
			{
				ui::ScrollList list = self.list_scroll();
				list.scroll_by(-notches * 3);
				self.scroll = list.scroll;
			}
		}
	}
	int hovered_detail = -1;
	bool over_hit      =  false;
	for (sz i = 0; i < self.hits.len(); i++)
	{
		ConnectionHit hit = self.hits.get(i);
		if (!ui::pointer_in(hit.rect, mouse)) continue;
		over_hit = true;
		hovered_detail = hit.detail_row;
		if (left_pressed)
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
				return target;
			}
		}
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		break;
	}
	self.detail_hover = over_hit ? hovered_detail : -1;

	int row = self.row_at(mouse);
	if (row >= 0 && self.rows.get((sz)row).kind != ConnectionRowKind.MODULE) row = -1;
	self.hover = row;
	if (row >= 0) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	if (left_pressed && row >= 0)
	{
		self.select_row(row, false, project, symbols);
		self.focus_level = ConnectionFocusLevel.MODULES;
	}
	self.clamp_scroll();
	self.clamp_detail_scroll();
	return target;
}