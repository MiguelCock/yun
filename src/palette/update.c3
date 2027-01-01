module yun::palette;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::input;
import yun::keymap;
import yun::topbar;
import yun::ui;

fn Rect Palette.panel_rect(&self)
{
	int rh   = ui::px(ROW_HEIGHT);
	int pad  = ui::px(PADDING);
	int rows = (int)self.results.len();
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	if (rows == 0) rows = 1;
	int height   = pad * 2 + rh + ui::px(6) + rows * rh;
	Rect content = topbar::content_rect();
	int x        = (int)(content.x + (content.width - (float)ui::px(PANEL_WIDTH)) / 2.0f);
	int y        = (int)content.y + ui::px(TOP_MARGIN);
	return { .x = (float)x, .y = (float)y, .width = (float)ui::px(PANEL_WIDTH), .height = (float)height };
}

fn float Palette.motion_offset(&self)
{
	return self.motion.offset(ui::pxf(6.0f));
}

fn Rect Palette.field_rect(&self)
{
	Rect panel = self.panel_rect();
	return {
		.x = panel.x + (float)ui::px(PADDING),
		.y = panel.y + (float)ui::px(PADDING) - self.motion_offset(),
		.width = panel.width - (float)(ui::px(PADDING) * 2),
		.height = (float)ui::px(ROW_HEIGHT),
	};
}

fn float Palette.list_y(&self)
{
	return self.panel_rect().y + (float)ui::px(PADDING + ROW_HEIGHT + 6);
}

fn Rect Palette.list_bounds(&self, Rect panel)
{
	float row_h = (float)ui::px(ROW_HEIGHT);
	int rows    = ui::overlay_visible_rows((int)self.results.len(), MAX_VISIBLE_ROWS);
	return {
		.x = panel.x + 2.0f,
		.y = panel.y + (float)ui::px(PADDING + ROW_HEIGHT + 6),
		.width = panel.width - 4.0f,
		.height = (float)rows * row_h,
	};
}

fn ui::OverlayList Palette.overlay_list(&self, Rect panel)
{
	float row_h          = (float)ui::px(ROW_HEIGHT);
	ui::OverlayList list = ui::overlay_list(self.list_bounds(panel), row_h, (int)self.results.len(), MAX_VISIBLE_ROWS);
	list.selected = self.selected;
	list.scroll = self.scroll;
	return list;
}

fn int Palette.row_at(&self, Rect panel, RLVector2 mouse)
{
	ui::OverlayList list = self.overlay_list(panel);
	return list.row_at(mouse, 0.0f);
}

fn Rect Palette.row_bounds(&self, Rect panel, int row)
{
	ui::OverlayList list = self.overlay_list(panel);
	return list.row_rect(row - self.scroll, 0.0f);
}

fn void Palette.register_targets(&self)
{
	Rect panel = self.panel_rect();
	panel.y -= self.motion_offset();
	ui::interaction_unregister_target_prefix("palette.row.");
	ui::interaction_register_target(self.widget, "palette", panel);
	ui::interaction_register_target(palette_field_widget(), "palette.field", self.field_rect());
	ui::OverlayList list = self.overlay_list(panel);
	ui::interaction_register_target(self.widget, "palette.list", list.viewport);
	list.register_targets((uint)ui::InteractionLayer.OVERLAY, 2000, "palette.row.", 0.0f);
}

fn int Palette.update(&self, keymap::Keymap* keymap, bool has_project, bool has_buffer, double now)
{
	self.motion.update(self.open);
	if (!self.open) return -1;
	self.consumed = false;
	ui::interaction_push_layer(self.widget, (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	ui::interaction_focus_set(palette_field_widget());

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.close();
		return -1;
	}

	if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
	}
	bool ctrl = input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
	{
		self.consumed = true;
		String clip = input::clipboard_view();
		if (clip.len > 0) (void)self.paste_text(clip);
		while (input::char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			self.append_codepoint(codepoint);
			codepoint = input::char_pressed();
		}
	}
	self.filter();

	bool down_held = keymap.held((int)commands::CommandId.LIST_DOWN, commands::CTX_PALETTE);
	bool up_held   = keymap.held((int)commands::CommandId.LIST_UP, commands::CTX_PALETTE);
	if (keymap.pressed((int)commands::CommandId.LIST_DOWN, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else if (keymap.pressed((int)commands::CommandId.LIST_UP, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.move_selection(-1);
		self.hold.start(-1, now);
	}
	else
	{
		int held = 0;
		if (self.hold.direction > 0 && down_held)
		{
			held = 1;
		}
		else if (self.hold.direction < 0 && up_held)
		{
			held = -1;
		}
		int dir = self.hold.tick(held, now);
		if (dir != 0)
		{
			self.move_selection(dir);
			self.consumed = true;
		}
		if (self.hold.direction != 0) self.consumed = true;
	}

	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.hold.stop();
		int id = self.selected_command();
		if (id >= 0 && self.enabled_of(id, has_project, has_buffer))
		{
			self.close();
			return id;
		}
		if (id < 0 && self.enabled_of(id, has_project, has_buffer))
		{
			self.close();
			return id;
		}
	}

	self.register_targets();
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	Rect pointer_panel     = self.panel_rect();
	pointer_panel.y -= self.motion_offset();
	RLVector2 pointer =  ui::interaction_pointer();
	int hover_row     = -1;
	if (ui::semantic_pending_action_count() > 0)
	{
		if (pointer_available && ui::interaction_pointer_over(pointer_panel))
		{
			ui::OverlayList hover_list = self.overlay_list(pointer_panel);
			hover_row = hover_list.row_at(pointer, 0.0f);
		}
		ui::OverlayList semantic_list = self.overlay_list(pointer_panel);
		int semantic_visible          = semantic_list.visible_count();
		for (int slot = 0; slot < semantic_visible; slot++)
		{
			int index = self.scroll + slot;
			if (index < 0 || index >= (int)self.results.len()) break;
			int id       = self.results[(sz)index];
			String label = self.label_of(id);
			String value = "";
			String hint  = "";
			if (id >= 0)
			{
				commands::CommandDef def = commands::command_def((commands::CommandId)id);
				hint = def.description;
				value = def.shortcut;
			}
			char[64] key_buf = { };
			String key       = ui::semantic_format_index_key("palette.row.", index, &key_buf[0], 64);
			uint action;
			if (index == hover_row)
			{
				if (ui::semantic_take_action_identity(
					palette_row_widget(index),
					ui::SEMANTIC_ACTION_SELECT,
					ui::SemanticRole.LIST_ITEM,
					key,
					label,
					value,
					hint,
					&action
				))
				{
					self.selected = index;
					self.consumed = true;
				}
				continue;
			}
			if (!ui::semantic_take_action_identity(
				palette_row_widget(index),
				ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT,
				ui::SemanticRole.LIST_ITEM,
				key,
				label,
				value,
				hint,
				&action
			)) continue;
			self.selected = index;
			self.consumed = true;
			if (action == ui::SEMANTIC_ACTION_SELECT) continue;
			if (self.enabled_of(id, has_project, has_buffer))
			{
				self.hold.stop();
				self.close();
				return id;
			}
		}
	}
	if (!ui::interaction_pointer_valid()) return -1;
	if (ui::interaction_pointer_consumed()) return -1;
	Rect panel      = pointer_panel;
	RLVector2 mouse = pointer;
	bool pressed    = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	if (!ui::interaction_pointer_over(panel))
	{
		if (pressed)
		{
			ui::interaction_consume_pointer();
			self.close();
		}
		return -1;
	}
	Rect field = self.field_rect();
	if (pressed && ui::interaction_pointer_over(field))
	{
		(void)ui::interaction_press(palette_field_widget(), field);
	}
	ui::OverlayList list = self.overlay_list(panel);
	list.push_clip();
	int row            =  list.row_at(mouse, 0.0f);
	bool row_pressed   =  false;
	bool row_activated =  false;
	int row_id         = -1;
	if (row >= 0)
	{
		int id = (int)self.results[row];
		row_id = id;
		bool enabled                 = self.enabled_of(id, has_project, has_buffer);
		Rect row_bounds              = list.row_rect(row - self.scroll, 0.0f);
		ui::ComponentOptions options = ui::component_options();
		options.focusable = false;
		options.consume_pointer = false;
		options.cursor = rl::RLMouseCursor.DEFAULT;
		options.selected = row == self.selected;
		options.disabled = !enabled;
		options.label = self.label_of(id);
		char[64] row_key_buf = { };
		options.semantic_key = ui::semantic_format_index_key("palette.row.", row, &row_key_buf[0], 64);
		if (id >= 0)
		{
			commands::CommandDef def = commands::command_def((commands::CommandId)id);
			options.hint = def.description;
			options.value = def.shortcut;
		}
		ui::ComponentState row_state = ui::component_update_for(
			ui::ComponentKind.LIST_ROW,
			palette_row_widget(row),
			row_bounds,
			options
		);
		if (pressed) row_pressed = row_state.pointer_pressed;
		row_activated = row_state.activated;
	}
	list.pop_clip();
	if (pressed) ui::interaction_consume_pointer();
	if (row >= 0)
	{
		self.selected = row;
		if (row_activated && !pressed && self.enabled_of(row_id, has_project, has_buffer))
		{
			self.hold.stop();
			self.close();
			return row_id;
		}
		if (pressed)
		{
			self.hold.stop();
			int id = self.selected_command();
			if (self.enabled_of(id, has_project, has_buffer) && row_pressed)
			{
				self.close();
				return id;
			}
		}
	}
	return -1;
}