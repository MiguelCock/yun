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
	ui::HoldRepeat hold;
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
	self.hold = ui::hold_repeat();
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
	self.hold.stop();
}

fn void Palette.close(&self)
{
	self.open = false;
	self.hold.stop();
}

fn String Palette.query_view(&self)
{
	return (String)self.query[0:self.query_len];
}

fn bool Palette.append_codepoint(&self, int codepoint)
{
	return ui::field_text_append(&self.query[0], &self.query_len, QUERY_MAX, codepoint);
}

fn void Palette.backspace(&self)
{
	ui::field_text_backspace(&self.query[0], &self.query_len);
}

fn bool Palette.paste_text(&self, String text)
{
	return ui::field_text_paste(&self.query[0], &self.query_len, QUERY_MAX, text) > 0;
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

fn int Palette.row_at(&self, RLVector2 mouse)
{
	float list_y = self.list_y() - self.motion_offset();
	if (mouse[1] < list_y) return -1;
	int row = (int)((mouse[1] - list_y) / (float)ui::px(ROW_HEIGHT)) + self.scroll;
	if (row < 0 || row >= (int)self.results.len()) return -1;
	return row;
}

fn int Palette.update(&self, keymap::Keymap* keymap, bool has_project, bool has_buffer, double now)
{
	self.motion.update(self.open);
	if (!self.open) return -1;

	self.consumed = false;

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_PALETTE))
	{
		self.consumed = true;
		self.open = false;
		self.hold.stop();
		return -1;
	}

	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
	}
	bool ctrl = rl::is_key_down(rl::RLKeyboardKey.LEFT_CONTROL) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.V))
	{
		self.consumed = true;
		ZString clip = rl::get_clipboard_text();
		if (clip) (void)self.paste_text(clip.str_view());
		while (rl::get_char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			self.append_codepoint(codepoint);
			codepoint = rl::get_char_pressed();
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
			self.open = false;
			return id;
		}
		if (id < 0 && self.enabled_of(id, has_project, has_buffer))
		{
			self.open = false;
			return id;
		}
	}

	Rect panel = self.panel_rect();
	panel.y -= self.motion_offset();
	RLVector2 mouse = rl::get_mouse_position();
	bool inside     = mouse[0] >= panel.x && mouse[0] <= panel.x + panel.width && mouse[1] >= panel.y
		&& mouse[1] <= panel.y + panel.height;
	if (!inside)
	{
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			self.open = false;
			self.hold.stop();
		}
		return -1;
	}

	int row = self.row_at(mouse);
	if (row >= 0)
	{
		self.selected = row;
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			self.hold.stop();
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

fn float draw_label(RLFont font, String label, String query, float x, float y, RLColor color, RLColor match_color)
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
		draw_run(font, run, cursor, y, matched ? match_color : color);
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

fn skin::SurfaceBackdrop palette_panel_backdrop()
{
	ui::PanelStyle style = palette_panel_style();
	return skin::surface_backdrop_apply(ui::surface_app_backdrop(), style.fill, style.surface);
}

fn skin::SurfaceBackdrop palette_row_backdrop(ui::ControlState state, ui::ListRowStyle style)
{
	skin::SurfaceBackdrop panel = palette_panel_backdrop();
	return skin::surface_backdrop_fill(panel, ui::list_row_fill(state, style));
}

fn RLColor palette_match_color(skin::SurfaceBackdrop backdrop)
{
	return ui::surface_readable_color(theme::current().panel_match, backdrop, 4.5f);
}

struct PaletteEmptyColors
{
	RLColor title;
	RLColor hint;
}

fn PaletteEmptyColors palette_empty_state_colors()
{
	Theme* t = theme::current();
	if (!palette_has_backdrop_image())
	{
		return {
			.title = t.panel_dim,
			.hint = t.panel_disabled,
		};
	}
	skin::SurfaceBackdrop panel = palette_panel_backdrop();
	return {
		.title = ui::surface_readable_color(t.panel_dim, panel, 3.2f),
		.hint = ui::surface_readable_color(t.panel_disabled, panel, 2.2f),
	};
}

fn ui::TextFieldStyle palette_field_style()
{
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = (float)ui::px(8);
	style.padding_y = (float)ui::px(5);
	if (!palette_has_backdrop_image()) return style;
	style.bg = ui::surface_with_alpha(style.bg, ui::SURFACE_CONTROL_ALPHA);
	skin::SurfaceBackdrop field = skin::surface_backdrop_fill(palette_panel_backdrop(), style.bg);
	style.text = ui::surface_readable_color(style.text, field, 4.5f);
	style.placeholder = ui::surface_readable_color(style.placeholder, field, 3.2f);
	style.caret = ui::surface_readable_color(style.caret, field, 4.5f);
	return style;
}

fn ui::ListRowStyle palette_row_style()
{
	ui::ListRowStyle style = ui::list_row_style();
	if (!palette_has_backdrop_image()) return style;
	style.hover = ui::surface_with_alpha(style.hover, ui::SURFACE_ROW_ALPHA);
	style.pressed = ui::surface_with_alpha(style.pressed, ui::SURFACE_ROW_ALPHA);
	style.selected = ui::surface_with_alpha(style.selected, ui::SURFACE_SELECTED_ALPHA);
	style.disabled = ui::surface_with_alpha(style.disabled, ui::SURFACE_ROW_ALPHA);
	skin::SurfaceBackdrop panel    = palette_panel_backdrop();
	skin::SurfaceBackdrop hover    = skin::surface_backdrop_fill(panel, style.hover);
	skin::SurfaceBackdrop selected = skin::surface_backdrop_fill(panel, style.selected);
	skin::SurfaceBackdrop disabled = skin::surface_backdrop_fill(panel, style.disabled);
	RLColor[2] text_bgs            = { hover.dark, hover.bright };
	style.text = theme::ensure_contrast_many(style.text, text_bgs[..], 4.5f);
	RLColor[2] selected_bgs = { selected.dark, selected.bright };
	style.text_selected = theme::ensure_contrast_many(style.text_selected, selected_bgs[..], 4.5f);
	RLColor[2] meta_bgs = { panel.dark, panel.bright };
	style.meta = theme::ensure_contrast_many(style.meta, meta_bgs[..], 3.2f);
	RLColor[2] disabled_bgs = { disabled.dark, disabled.bright };
	style.text_disabled = theme::ensure_contrast_many(style.text_disabled, disabled_bgs[..], 2.2f);
	return style;
}

fn RLColor palette_shortcut_color(
	ui::ControlState state,
	bool enabled,
	ui::ListRowStyle style,
	skin::SurfaceBackdrop backdrop
)
{
	if (!enabled) return ui::surface_readable_color(style.text_disabled, backdrop, 2.2f);
	if (state == ui::ControlState.SELECTED || state == ui::ControlState.TOGGLED)
	{
		return ui::surface_readable_color(style.text_selected, backdrop, 4.5f);
	}
	return ui::surface_readable_color(style.meta, backdrop, 3.2f);
}

fn RLColor palette_label_color(
	bool enabled,
	ui::ControlState state,
	ui::ListRowStyle style,
	skin::SurfaceBackdrop backdrop
)
{
	if (!enabled) return ui::surface_readable_color(style.text_disabled, backdrop, 2.2f);
	if (state == ui::ControlState.SELECTED || state == ui::ControlState.TOGGLED)
	{
		return ui::surface_readable_color(style.text_selected, backdrop, 4.5f);
	}
	return ui::surface_readable_color(style.text, backdrop, 4.5f);
}

fn void Palette.draw(&self, bool has_project, bool has_buffer, keymap::Keymap* keymap, RLFont font)
{
	if (!self.open)
	{
		self.motion.update(false);
		return;
	}

	Rect panel = self.panel_rect();
	panel.y -= self.motion_offset();
	ui::panel_draw(panel, palette_panel_style());

	Rect field                     = self.field_rect();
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
		PaletteEmptyColors empty = palette_empty_state_colors();
		ui::empty_state_styled(
			font,
			{
				.x = panel.x + 2.0f,
				.y = list_y,
				.width = panel.width - 4.0f,
				.height = panel.height - (list_y - panel.y)
			},
			"No matching commands",
			"Try a different search",
			empty.title,
			empty.hint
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
		skin::SurfaceBackdrop row_backdrop = palette_row_backdrop(state, row_style);
		ui::list_row_draw(font, row_rect, "", "", (float)ui::tpx(16), state, row_style);
		RLColor label_color = palette_label_color(enabled, state, row_style, row_backdrop);
		RLColor match_color = palette_match_color(row_backdrop);
		draw_label(
			font,
			label,
			query,
			panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
			row_rect.y + (float)ui::px(5),
			label_color,
			match_color
		);
		String shortcut = id >= 0 ? keymap.shortcut((commands::CommandId)id) : "";
		if (shortcut.len > 0)
		{
			RLColor shortcut_color = palette_shortcut_color(state, enabled, row_style, row_backdrop);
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