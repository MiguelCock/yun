module yun::palette;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::commands;
import yun::keymap;
import yun::mods;
import yun::skin;
import yun::theme;
import yun::topbar;
import yun::ui;

const int QUERY_MAX        = 64;
const int ROW_HEIGHT       = 26;
const int PADDING          = 10;
const int PANEL_WIDTH      = 560;
const int MAX_VISIBLE_ROWS = 10;
const int TOP_MARGIN       = 24;

struct Palette
{
	bool open;
	char[QUERY_MAX + 1] query;
	int query_len;
	List{int} results;
	List{commands::CommandId} recent;
	Allocator allocator;
	int selected;
	int scroll;
	bool consumed;
	ui::Motion motion;
	mods::Mods* mods;
}

fn void Palette.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.results.init(allocator);
	self.recent.init(allocator);
	self.open = false;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll = 0;
	self.consumed = false;
	self.mods = null;
}

fn void Palette.destroy(&self)
{
	self.results.free();
	self.recent.free();
}

fn void Palette.show(&self)
{
	self.open = true;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll = 0;
}

fn void Palette.close(&self)
{
	self.open = false;
}

fn String Palette.query_view(&self)
{
	return (String)self.query[0:self.query_len];
}

fn bool Palette.append_codepoint(&self, int codepoint)
{
	if (codepoint < 32 || codepoint > 126) return false;
	if (self.query_len >= QUERY_MAX) return false;
	self.query[self.query_len] = (char)codepoint;
	self.query_len++;
	self.query[self.query_len] = 0;
	return true;
}

fn void Palette.backspace(&self)
{
	if (self.query_len == 0) return;
	self.query_len--;
	self.query[self.query_len] = 0;
}

fn bool Palette.contains_result(&self, int id)
{
	for (sz i = 0; i < self.results.len(); i++)
	{
		if (self.results[i] == id) return true;
	}
	return false;
}

fn String Palette.label_of(&self, int id)
{
	if (id < 0)
	{
		int index = mods::palette_index(id);
		return self.mods != null ? self.mods.palette_label(index) : "";
	}
	return commands::command_def((commands::CommandId)id).label;
}

fn bool Palette.enabled_of(&self, int id, bool has_project, bool has_buffer)
{
	if (id < 0) return self.mods != null && self.mods.palette_available(mods::palette_index(id));
	return commands::command_enabled((commands::CommandId)id, has_project, has_buffer);
}

fn int Palette.score_of(&self, int id, String query)
{
	usz[QUERY_MAX] positions;
	return commands::fuzzy_match(self.label_of(id), query, positions[0:QUERY_MAX]);
}

fn void Palette.clamp_scroll(&self)
{
	ui::ScrollList list = {
		.bounds = { .height = (float)MAX_VISIBLE_ROWS },
		.row_height = 1.0f,
		.row_count = (int)self.results.len(),
		.scroll = self.scroll,
	};
	list.ensure_visible(self.selected);
	self.scroll = list.scroll;
}

fn void Palette.filter(&self)
{
	self.results.clear();
	String query = self.query_view();

	if (query.len == 0)
	{
		for (sz i = 0; i < self.recent.len(); i++)
		{
			self.results.push((int)self.recent[i]);
		}
		for (usz i = 0; i < commands::command_count(); i++)
		{
			int id = (int)i;
			if (!self.contains_result(id)) self.results.push(id);
		}
		if (self.mods != null)
		{
			for (int i = 0; i < self.mods.palette_count(); i++)
			{
				if (!self.mods.palette_available(i)) continue;
				self.results.push(mods::palette_encoded(i));
			}
		}
	}
	else
	{
		for (usz i = 0; i < commands::command_count(); i++)
		{
			int id    = (int)i;
			int score = self.score_of(id, query);
			if (score < 0) continue;
			sz insert = (sz)self.results.len();
			for (sz j = 0; j < self.results.len(); j++)
			{
				if (score > self.score_of(self.results[j], query))
				{
					insert = j;
					break;
				}
			}
			self.results.insert_at(insert, id);
		}
		if (self.mods != null)
		{
			for (int i = 0; i < self.mods.palette_count(); i++)
			{
				if (!self.mods.palette_available(i)) continue;
				int id    = mods::palette_encoded(i);
				int score = self.score_of(id, query);
				if (score < 0) continue;
				sz insert = (sz)self.results.len();
				for (sz j = 0; j < self.results.len(); j++)
				{
					if (score > self.score_of(self.results[j], query))
					{
						insert = j;
						break;
					}
				}
				self.results.insert_at(insert, id);
			}
		}
	}

	if (self.selected >= (int)self.results.len()) self.selected = (int)self.results.len() - 1;
	if (self.selected < 0) self.selected = 0;
	self.clamp_scroll();
}

fn void Palette.move_selection(&self, int delta)
{
	int rows = (int)self.results.len();
	if (rows == 0) return;
	self.selected += delta;
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= rows) self.selected = rows - 1;
	self.clamp_scroll();
}

fn int Palette.selected_command(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.results.len()) return -1;
	return (int)self.results[self.selected];
}

fn void Palette.record(&self, commands::CommandId id)
{
	for (sz i = 0; i < self.recent.len(); i++)
	{
		if (self.recent[i] == id)
		{
			self.recent.remove_at(i);
			break;
		}
	}
	self.recent.insert_at(0, id);
	while (self.recent.len() > (sz)commands::command_count())
	{
		self.recent.remove_at(self.recent.len() - 1);
	}
}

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

fn Rect Palette.field_rect(&self)
{
	Rect panel = self.panel_rect();
	return {
		.x = panel.x + (float)ui::px(PADDING),
		.y = panel.y + (float)ui::px(PADDING),
		.width = panel.width - (float)(ui::px(PADDING) * 2),
		.height = (float)ui::px(ROW_HEIGHT),
	};
}

fn float Palette.list_y(&self)
{
	return self.panel_rect().y + (float)ui::px(PADDING + ROW_HEIGHT + 6);
}

fn int Palette.row_at(&self, RLVector2 mouse)
{
	float list_y = self.list_y();
	if (mouse[1] < list_y) return -1;
	int row = (int)((mouse[1] - list_y) / (float)ui::px(ROW_HEIGHT)) + self.scroll;
	if (row < 0 || row >= (int)self.results.len()) return -1;
	return row;
}

fn int Palette.update(&self, keymap::Keymap* keymap, bool has_project, bool has_buffer)
{
	if (!self.open) return -1;

	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.open = false;
		return -1;
	}

	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
	}
	int codepoint = rl::get_char_pressed();
	while (codepoint != 0)
	{
		self.append_codepoint(codepoint);
		codepoint = rl::get_char_pressed();
	}
	self.filter();

	if (keymap.pressed_repeat((int)commands::CommandId.LIST_DOWN, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.move_selection(1);
	}
	if (keymap.pressed_repeat((int)commands::CommandId.LIST_UP, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.move_selection(-1);
	}

	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_PALETTE))
	{
		self.consumed = true;
		int id = self.selected_command();
		if (id >= 0 && self.enabled_of(id, has_project, has_buffer))
		{
			self.open = false;
			return id;
		}
		if (id < 0 && self.enabled_of(id, has_project, has_buffer))
		{
			self.open = false;
			return id;
		}
	}

	Rect panel      = self.panel_rect();
	RLVector2 mouse = rl::get_mouse_position();
	bool inside     = mouse[0] >= panel.x && mouse[0] <= panel.x + panel.width && mouse[1] >= panel.y
		&& mouse[1] <= panel.y + panel.height;
	if (!inside)
	{
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT)) self.open = false;
		return -1;
	}

	int row = self.row_at(mouse);
	if (row >= 0)
	{
		self.selected = row;
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			int id = self.selected_command();
			if (self.enabled_of(id, has_project, has_buffer))
			{
				self.open = false;
				return id;
			}
		}
	}
	return -1;
}

fn bool position_matched(usz[] positions, usz count, usz index)
{
	for (usz i = 0; i < count; i++)
	{
		if (positions[i] == index) return true;
	}
	return false;
}

fn void draw_run(RLFont font, String text, float x, float y, RLColor color)
{
	if (text.len == 0) return;
	@pool()
	{
		ZString z = text.zstr_tcopy();
		rl::draw_text_ex(font, z, { x, y }, (float)ui::tpx(16), 0.0f, color);
	};
}

fn float measure_width(RLFont font, String text)
{
	return ui::measure_text(font, text, (float)ui::tpx(16));
}

fn float draw_label(RLFont font, String label, String query, float x, float y, RLColor color)
{
	if (query.len == 0)
	{
		draw_run(font, label, x, y, color);
		return measure_width(font, label);
	}

	usz[QUERY_MAX] positions;
	if (commands::fuzzy_match(label, query, positions[0:QUERY_MAX]) < 0)
	{
		draw_run(font, label, x, y, color);
		return measure_width(font, label);
	}

	float cursor = x;
	usz i        = 0;
	while (i < label.len)
	{
		bool matched = position_matched(positions[0:QUERY_MAX], query.len, i);
		usz start    = i;
		while (i < label.len && position_matched(positions[0:QUERY_MAX], query.len, i) == matched) i++;
		String run = label[start:i - start];
		draw_run(font, run, cursor, y, matched ? theme::current().panel_match : color);
		cursor += measure_width(font, run);
	}
	return cursor - x;
}

fn bool palette_has_backdrop_image()
{
	return skin::surface_ready(skin::SurfaceId.APP) || skin::surface_ready(skin::SurfaceId.PANEL);
}

fn ui::PanelStyle palette_panel_style()
{
	ui::PanelStyle style = ui::modal_style();
	style.surface = skin::SurfaceId.PANEL;
	if (palette_has_backdrop_image())
	{
		style.fill = ui::surface_with_alpha(style.fill, ui::SURFACE_PANEL_ALPHA);
	}
	return style;
}

fn ui::TextFieldStyle palette_field_style()
{
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = (float)ui::px(8);
	style.padding_y = (float)ui::px(5);
	if (!palette_has_backdrop_image()) return style;
	Theme* t = theme::current();
	style.bg = ui::surface_with_alpha(style.bg, ui::SURFACE_CONTROL_ALPHA);
	RLColor preview = theme::blend(style.bg, t.panel_bg);
	style.text = theme::ensure_contrast(style.text, preview, 4.5f);
	style.placeholder = theme::ensure_contrast(style.placeholder, preview, 3.2f);
	style.caret = theme::ensure_contrast(style.caret, preview, 4.5f);
	return style;
}

fn ui::ListRowStyle palette_row_style()
{
	ui::ListRowStyle style = ui::list_row_style();
	if (!palette_has_backdrop_image()) return style;
	Theme* t = theme::current();
	style.hover = ui::surface_with_alpha(style.hover, ui::SURFACE_ROW_ALPHA);
	style.pressed = ui::surface_with_alpha(style.pressed, ui::SURFACE_ROW_ALPHA);
	style.selected = ui::surface_with_alpha(style.selected, ui::SURFACE_SELECTED_ALPHA);
	style.disabled = ui::surface_with_alpha(style.disabled, ui::SURFACE_ROW_ALPHA);
	RLColor hover_preview    = theme::blend(style.hover, t.panel_bg);
	RLColor pressed_preview  = theme::blend(style.pressed, t.panel_bg);
	RLColor selected_preview = theme::blend(style.selected, t.panel_bg);
	style.text = theme::ensure_contrast(style.text, hover_preview, 4.5f);
	style.text = theme::ensure_contrast(style.text, pressed_preview, 4.5f);
	style.text = theme::ensure_contrast(style.text, t.panel_bg, 4.5f);
	style.text_selected = theme::ensure_contrast(style.text_selected, selected_preview, 4.5f);
	style.meta = theme::ensure_contrast(style.meta, t.panel_bg, 3.2f);
	return style;
}

fn void Palette.draw(&self, bool has_project, bool has_buffer, keymap::Keymap* keymap, RLFont font)
{
	if (!self.open)
	{
		self.motion.update(false);
		return;
	}
	self.motion.update(true);

	Rect panel = self.panel_rect();
	panel.y -= self.motion.offset(ui::pxf(6.0f));
	ui::panel_draw(panel, palette_panel_style());

	Rect field = self.field_rect();
	field.y -= self.motion.offset(ui::pxf(6.0f));
	ui::TextFieldStyle field_style = palette_field_style();
	ui::text_field_draw(
		font,
		field,
		{
			.text = self.query_view(),
			.placeholder = "",
			.caret = (usz)self.query_len,
			.scroll = 0.0f,
			.active = true,
		},
		(float)ui::tpx(16),
		ui::control_state_from({ .focused = true }),
		field_style
	);
	RLVector2 mouse = rl::get_mouse_position();
	if (ui::pointer_in(field, mouse)) ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);

	float list_y  = panel.y + (float)ui::px(PADDING + ROW_HEIGHT + 6);
	int hover_row = self.row_at(mouse);
	bool pressed  = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	if (self.results.len() == 0)
	{
		ui::empty_state(
			font,
			{
				.x = panel.x + 2.0f,
				.y = list_y,
				.width = panel.width - 4.0f,
				.height = panel.height - (list_y - panel.y)
			},
			"No matching commands",
			"Try a different search"
		);
		return;
	}

	String query               = self.query_view();
	ui::ListRowStyle row_style = palette_row_style();
	float row_h                = (float)ui::px(ROW_HEIGHT);
	ui::ScrollList list = {
		.bounds = {
			.x = panel.x + 2.0f,
			.y = list_y,
			.width = panel.width - 4.0f,
			.height = (float)MAX_VISIBLE_ROWS * row_h,
		},
		.row_height = row_h,
		.row_count = (int)self.results.len(),
		.scroll = self.scroll,
	};
	for (int slot = 0; slot < MAX_VISIBLE_ROWS; slot++)
	{
		int index = self.scroll + slot;
		if (index >= (int)self.results.len()) break;
		int id        = self.results[index];
		String label  = self.label_of(id);
		bool enabled  = self.enabled_of(id, has_project, has_buffer);
		Rect row_rect = list.row_rect(index);
		ui::ControlState state;
		if (index == self.selected)
		{
			state = ui::ControlState.SELECTED;
		}
		else
		{
			state = ui::control_state_from(
				{
					.hovered = index == hover_row,
					.pressed = index == hover_row && pressed,
					.disabled = !enabled,
				}
			);
		}
		if (index == hover_row && enabled && ui::pointer_in(panel, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		}
		ui::list_row_draw(font, row_rect, "", "", (float)ui::tpx(16), state, row_style);
		RLColor label_color = !enabled ? row_style.text_disabled : ui::list_row_text_color(state, row_style);
		draw_label(
			font,
			label,
			query,
			panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
			row_rect.y + (float)ui::px(5),
			label_color
		);
		String shortcut = id >= 0 ? keymap.shortcut((commands::CommandId)id) : "";
		if (shortcut.len > 0)
		{
			RLColor shortcut_color = row_style.meta;
			if (palette_has_backdrop_image())
			{
				if (state == ui::ControlState.SELECTED || state == ui::ControlState.TOGGLED)
				{
					shortcut_color = row_style.text_selected;
				}
				else if (!enabled)
				{
					shortcut_color = row_style.text_disabled;
				}
				else if (state == ui::ControlState.HOVER || state == ui::ControlState.PRESSED)
				{
					RLColor fill    = ui::list_row_fill(state, row_style);
					RLColor preview = theme::blend(fill, theme::current().panel_bg);
					shortcut_color = theme::ensure_contrast(row_style.meta, preview, 3.2f);
				}
				else
				{
					shortcut_color = theme::ensure_contrast(row_style.meta, theme::current().panel_bg, 3.2f);
				}
			}
			@pool()
			{
				ZString z      = shortcut.zstr_tcopy();
				RLVector2 size = rl::measure_text_ex(font, z, (float)ui::tpx(14), 0.0f);
				rl::draw_text_ex(
					font,
					z,
					{ panel.x + panel.width - (float)ui::px(PADDING) - size[0], row_rect.y + (float)ui::px(6) },
					(float)ui::tpx(14),
					0.0f,
					shortcut_color
				);
			};
		}
	}
}