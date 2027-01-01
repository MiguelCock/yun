module yun::image_picker;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::image;
import yun::input;
import yun::ui;

fn Rect ImagePicker.panel_rect(&self)
{
	int width  = math::min(ui::px(PICKER_WIDTH), rl::get_screen_width() - ui::px(40));
	int height = math::min(ui::px(PICKER_HEIGHT), rl::get_screen_height() - ui::px(40));
	return {
		.x = (float)((rl::get_screen_width() - width) / 2),
		.y = (float)((rl::get_screen_height() - height) / 2),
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
	while (rl::get_char_pressed() != 0)
	{
	}
	double now      = rl::get_time();
	Rect panel      = self.panel_rect();
	RLVector2 mouse = input::mouse_position();
	int top         = (int)panel.y + ui::px(HEADER_HEIGHT) + ui::px(8);
	int bottom      = (int)(panel.y + panel.height) - ui::px(FOOTER_HEIGHT);
	int row_h       = ui::px(ROW_HEIGHT);
	float rows_w    = list_width(panel);
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		self.consumed = true;
		if (mouse[0] < panel.x || mouse[0] >= panel.x + panel.width || mouse[1] < panel.y
			|| mouse[1] >= panel.y + panel.height)
		{
			self.cancel();
			return PickerAction.CANCELLED;
		}
		if (mouse[0] < panel.x + rows_w + (float)ui::px(10) && mouse[1] >= (float)top && mouse[1] < (float)bottom)
		{
			int row = self.scroll + (int)((mouse[1] - (float)top) / (float)row_h);
			if (row >= 0 && row < (int)self.entries.len())
			{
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
	float wheel = input::mouse_wheel_move();
	if (wheel > 0.0f)
	{
		self.consumed = true;
		self.move_selection(-1);
	}
	if (wheel < 0.0f)
	{
		self.consumed = true;
		self.move_selection(1);
	}
	self.sync_preview(now);
	self.update_preview(now);
	return PickerAction.NONE;
}