module yun::image_picker;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::image;
import yun::ui;

fn Rect ImagePicker.panel_rect(&self)
{
	int screen_w = rl::get_screen_width();
	int screen_h = rl::get_screen_height();
	if (screen_w <= 0) screen_w = ui::px(PICKER_WIDTH + 40);
	if (screen_h <= 0) screen_h = ui::px(PICKER_HEIGHT + 40);
	int width  = math::min(ui::px(PICKER_WIDTH), screen_w - ui::px(40));
	int height = math::min(ui::px(PICKER_HEIGHT), screen_h - ui::px(40));
	return {
		.x = (float)((screen_w - width) / 2),
		.y = (float)((screen_h - height) / 2),
		.width = (float)width,
		.height = (float)height,
	};
}

fn bool preview_visible(Rect panel)
{
	return panel.width >= (float)ui::px(760);
}

fn float list_width(Rect panel)
{
	float width = panel.width - (float)ui::px(20);
	if (preview_visible(panel)) width -= (float)ui::px(PREVIEW_WIDTH) + (float)ui::px(PREVIEW_GAP);
	return width;
}

fn Rect ImagePicker.list_bounds(&self, Rect panel)
{
	int top      = (int)panel.y + ui::px(HEADER_HEIGHT) + ui::px(8);
	int bottom   = (int)(panel.y + panel.height) - ui::px(FOOTER_HEIGHT);
	float rows_w = list_width(panel);
	float height = bottom > top ? (float)(bottom - top) : 0.0f;
	return {
		.x = panel.x,
		.y = (float)top,
		.width = rows_w + (float)ui::px(10),
		.height = height,
	};
}

fn Rect ImagePicker.row_hit_rect(&self, Rect panel, int row)
{
	Rect bounds = self.list_bounds(panel);
	float row_h = (float)ui::px(ROW_HEIGHT);
	return {
		.x = bounds.x,
		.y = bounds.y + (float)(row - self.scroll) * row_h,
		.width = bounds.width,
		.height = row_h,
	};
}

fn int ImagePicker.row_at(&self, Rect panel, RLVector2 mouse)
{
	if (!ui::interaction_point_in_clip(mouse)) return -1;
	Rect bounds = self.list_bounds(panel);
	if (!ui::interaction_point_in_rect(bounds, mouse)) return -1;
	int row = self.scroll + (int)((mouse[1] - bounds.y) / (float)ui::px(ROW_HEIGHT));
	if (row < 0 || row >= (int)self.entries.len()) return -1;
	return row;
}

fn Rect preview_area(Rect panel)
{
	return {
		.x = panel.x + panel.width - (float)ui::px(PREVIEW_WIDTH) - (float)ui::px(12),
		.y = panel.y + (float)ui::px(HEADER_HEIGHT) + (float)ui::px(8),
		.width = (float)ui::px(PREVIEW_WIDTH),
		.height = panel.height - (float)ui::px(HEADER_HEIGHT) - (float)ui::px(FOOTER_HEIGHT) - (float)ui::px(16),
	};
}

fn Rect contain_rect(int width, int height, Rect area)
{
	if (width <= 0 || height <= 0 || area.width <= 0.0f || area.height <= 0.0f) return area;
	float scale = math::min(area.width / (float)width, area.height / (float)height);
	float w     = (float)width * scale;
	float h     = (float)height * scale;
	return {
		.x = area.x + (area.width - w) * 0.5f,
		.y = area.y + (area.height - h) * 0.5f,
		.width = w,
		.height = h,
	};
}

fn void ImagePicker.sync_preview(&self, double now)
{
	if (self.selected < 0 || self.selected >= (int)self.entries.len())
	{
		if (self.preview.kind != PreviewKind.EMPTY) self.preview_clear();
		return;
	}
	Entry entry = self.entries[self.selected];
	if (self.preview.path.compare_to(entry.path) == 0) return;
	self.preview_clear();
	self.preview.path = entry.path.copy(self.allocator);
	if (entry.parent)
	{
		self.preview.kind = PreviewKind.PARENT;
	}
	else if (entry.dir)
	{
		self.preview.kind = PreviewKind.FOLDER;
	}
	else
	{
		self.preview.kind = PreviewKind.LOADING;
		self.preview.due = now + PREVIEW_DELAY;
	}
}

fn void ImagePicker.update_preview(&self, double now)
{
	if (self.preview.kind != PreviewKind.LOADING || now < self.preview.due) return;
	Thumbnail? loaded = image::load_thumbnail(self.preview.path, ui::px(PREVIEW_MAX));
	if (catch err = loaded)
	{
		self.preview.kind = PreviewKind.FAILED;
		return;
	}
	self.preview.texture = loaded.texture;
	self.preview.width = loaded.width;
	self.preview.height = loaded.height;
	self.preview.kind = PreviewKind.IMAGE;
}

fn PickerAction ImagePicker.update(&self)
{
	if (!self.open) return PickerAction.NONE;
	self.consumed = false;
	ui::interaction_push_layer(self.widget, (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	while (rl::get_char_pressed() != 0)
	{
	}
	double now = rl::get_time();
	Rect panel = self.panel_rect();
	if (ui::semantic_pending_action_count() > 0)
	{
		int semantic_count = (int)self.entries.len();
		int semantic_last  = self.scroll + VISIBLE_ROWS;
		if (semantic_last > semantic_count) semantic_last = semantic_count;
		for (int index = self.scroll; index < semantic_last; index++)
		{
			Entry entry      = self.entries[(sz)index];
			String label     = entry.parent ? ".." : file_name(entry.path);
			String hint      = entry.parent ? "Parent folder" : (entry.dir ? "Folder" : "Image file");
			char[64] key_buf = { };
			String key       = ui::semantic_format_index_key("settings.image_picker.row.", index, &key_buf[0], 64);
			uint action;
			if (!ui::semantic_take_action_identity(
				self.row_widget(index),
				ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT,
				ui::SemanticRole.LIST_ITEM,
				key,
				label,
				entry.path,
				hint,
				&action
			)) continue;
			self.consumed = true;
			self.selected = index;
			if (action == ui::SEMANTIC_ACTION_SELECT)
			{
				self.hold.stop();
				self.sync_preview(now);
				self.update_preview(now);
				return PickerAction.NONE;
			}
			return self.activate_selected();
		}
	}
	bool pointer_available =  ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	RLVector2 mouse        =  ui::interaction_pointer();
	int hover_row          = -1;
	if (pointer_available)
	{
		ui::interaction_push_clip(self.list_bounds(panel));
		hover_row = self.row_at(panel, mouse);
		if (hover_row >= 0) (void)ui::interaction_hover_cursor(
			self.row_widget(hover_row),
			self.row_hit_rect(panel, hover_row),
			rl::RLMouseCursor.POINTING_HAND,
			5
		);
		ui::interaction_pop_clip();
	}
	if (pointer_available && ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT))
	{
		self.consumed = true;
		if (!ui::interaction_point_in_rect(panel, mouse))
		{
			ui::interaction_consume_pointer();
			self.cancel();
			return PickerAction.CANCELLED;
		}
		bool pressed_row = false;
		if (hover_row >= 0)
		{
			ui::interaction_push_clip(self.list_bounds(panel));
			pressed_row = ui::interaction_press(self.row_widget(hover_row), self.row_hit_rect(panel, hover_row));
			ui::interaction_pop_clip();
		}
		ui::interaction_consume_pointer();
		if (pressed_row)
		{
			int row       = hover_row;
			bool repeated = row == self.last_click_row && now - self.last_click_at < DOUBLE_CLICK;
			self.selected = row;
			self.last_click_row = row;
			self.last_click_at = now;
			Entry entry = self.entries[row];
			if (entry.dir)
			{
				(void)self.activate_selected();
			}
			else if (repeated)
			{
				return self.activate_selected();
			}
		}
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.consumed = true;
		self.cancel();
		return PickerAction.CANCELLED;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.ENTER))
	{
		self.consumed = true;
		return self.activate_selected();
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE))
	{
		self.consumed = true;
		(void)self.navigate_parent();
		return PickerAction.NONE;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.UP))
	{
		self.consumed = true;
		self.move_selection(-1);
		self.hold.start(-1, now);
	}
	else if (rl::is_key_pressed(rl::RLKeyboardKey.DOWN))
	{
		self.consumed = true;
		self.move_selection(1);
		self.hold.start(1, now);
	}
	else
	{
		int held = 0;
		if (self.hold.direction < 0 && rl::is_key_down(rl::RLKeyboardKey.UP))
		{
			held = -1;
		}
		else if (self.hold.direction > 0 && rl::is_key_down(rl::RLKeyboardKey.DOWN))
		{
			held = 1;
		}
		int dir = self.hold.tick(held, now);
		if (dir != 0)
		{
			self.move_selection(dir);
			self.consumed = true;
		}
		if (self.hold.direction != 0) self.consumed = true;
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		self.consumed = true;
		self.move_selection(-VISIBLE_ROWS);
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		self.consumed = true;
		self.move_selection(VISIBLE_ROWS);
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.consumed = true;
		self.move_selection(-(int)self.entries.len());
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.END))
	{
		self.consumed = true;
		self.move_selection((int)self.entries.len());
	}
	float wheel = pointer_available ? ui::interaction_wheel_move() : 0.0f;
	if (wheel != 0.0f)
	{
		self.consumed = true;
		if (wheel > 0.0f) self.move_selection(-1);
		if (wheel < 0.0f) self.move_selection(1);
		ui::interaction_consume_pointer();
	}
	self.sync_preview(now);
	self.update_preview(now);
	return PickerAction.NONE;
}