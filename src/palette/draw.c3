module yun::palette;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::keymap;
import yun::skin;
import yun::theme;
import yun::ui;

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
		ui::text_draw_ex(font, z, { x, y }, (float)ui::tpx(16), 0.0f, color);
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
	RLVector2 mouse = ui::interaction_pointer();
	if (ui::interaction_pointer_valid() && ui::interaction_pointer_over(field))
	{
		ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
	}

	float list_y           =  panel.y + (float)ui::px(PADDING + ROW_HEIGHT + 6);
	int hover_row          = -1;
	bool pointer_available =  ui::interaction_pointer_valid() && ui::interaction_pointer_over(panel);
	if (pointer_available)
	{
		ui::interaction_push_clip(self.list_bounds(panel));
		hover_row = self.row_at(panel, mouse);
		ui::interaction_pop_clip();
	}
	bool pressed = ui::interaction_pointer_valid() && ui::interaction_pointer_down(rl::RLMouseButton.LEFT);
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
		if (index == hover_row) (void)ui::interaction_hover(palette_row_widget(index), row_rect);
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
		if (index == hover_row && enabled)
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
				RLVector2 size = ui::measure_text_ex(font, z, (float)ui::tpx(14), 0.0f);
				ui::text_draw_ex(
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