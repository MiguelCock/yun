module yun::topbar;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::icons;
import yun::imports;
import yun::skin;
import yun::style;
import yun::theme;
import yun::ui;

fn icons::IconKind icon_for_command(commands::CommandId id)
{
	switch (id)
	{
		case commands::CommandId.NEW_FILE:
			return icons::IconKind.NEW_FILE;
		case commands::CommandId.OPEN:
			return icons::IconKind.OPEN;
		case commands::CommandId.SAVE:
			return icons::IconKind.SAVE;
		case commands::CommandId.TOGGLE_SETTINGS:
			return icons::IconKind.SETTINGS;
		case commands::CommandId.TOGGLE_SCM:
			return icons::IconKind.GIT;
		case commands::CommandId.TOGGLE_CONSOLE:
			return icons::IconKind.CONSOLE;
		case commands::CommandId.TOGGLE_CONNECTIONS:
			return icons::IconKind.CONNECTIONS;
		case commands::CommandId.TOGGLE_EXPLORER:
			return icons::IconKind.EXPLORER;
		case commands::CommandId.AI_TOGGLE_PANEL:
			return icons::IconKind.AI;
		case commands::CommandId.SEARCH_PROJECT:
		case commands::CommandId.SEARCH_REPLACE_PROJECT:
			return icons::IconKind.SEARCH;
		case commands::CommandId.TOGGLE_ARROWS_OVERLAY:
			return icons::IconKind.ARROWS;
		default:
			return icons::IconKind.SETTINGS;
	}
}

fn bool command_toggled(commands::CommandId id, bool ai_panel_visible, bool explorer_visible)
{
	return (id == commands::CommandId.AI_TOGGLE_PANEL && ai_panel_visible)
		|| (id == commands::CommandId.TOGGLE_EXPLORER && explorer_visible);
}

fn RLColor readable_text(
	RLColor foreground,
	RLColor background_a,
	RLColor background_b,
	RLColor background_c,
	float min_ratio
)
{
	return style::style_contrast3(foreground, background_a, background_b, background_c, min_ratio);
}

fn String topbar_button_label(commands::CommandDef def)
{
	return def.bar_label.len > 0 ? def.bar_label : def.label;
}

fn ui::ButtonStyle topbar_button_style()
{
	ui::ButtonStyle style = ui::button_style();
	Theme* t              = theme::current();
	RLColor clear         = theme::with_alpha(t.topbar_bg, 0);
	style.normal = clear;
	style.hover = t.topbar_hover;
	style.pressed = t.control_pressed;
	style.selected = t.control_selected;
	style.toggled = t.control_toggled;
	style.disabled = clear;
	style.text = readable_text(t.topbar_text, t.topbar_bg, style.hover, style.pressed, 4.5f);
	style.selected_text = readable_text(t.selection_text, style.selected, style.toggled, style.toggled, 4.5f);
	style.text_disabled = readable_text(t.topbar_disabled, t.topbar_bg, style.disabled, style.disabled, 3.0f);
	style.border = t.topbar_border;
	return style;
}

fn RLColor topbar_state_background(ui::ControlState state, ui::ButtonStyle style)
{
	ui::ControlState filled = state == ui::ControlState.FOCUSED ? ui::ControlState.HOVER : state;
	return ui::button_fill(filled, style);
}

fn RLColor topbar_contrast(RLColor fg, RLColor bg, float min_ratio)
{
	RLColor[1] backgrounds = { bg };
	return theme::ensure_contrast_many(fg, backgrounds[0:1], min_ratio);
}

fn RLColor topbar_icon_color(ui::ControlState state, ui::ButtonStyle style)
{
	RLColor base = ui::button_text_color(state, style);
	if (state == ui::ControlState.HOVER || state == ui::ControlState.FOCUSED)
	{
		return topbar_contrast(base, style.hover, 4.5f);
	}
	if (state == ui::ControlState.PRESSED)
	{
		return topbar_contrast(base, style.pressed, 4.5f);
	}
	if (state == ui::ControlState.DISABLED)
	{
		return topbar_contrast(base, theme::current().topbar_bg, 3.0f);
	}
	if (state == ui::ControlState.NORMAL)
	{
		return topbar_contrast(base, theme::current().topbar_bg, 4.5f);
	}
	return base;
}

fn void draw_topbar_action_chrome(
	Rect button,
	TopBarPosition position,
	ui::ControlState state,
	ui::ButtonStyle style,
	bool focused
)
{
	Rect backdrop = topbar_action_backdrop(button, position);
	if (backdrop.width <= 0.0f || backdrop.height <= 0.0f) return;
	bool circular = horizontal_position(position);
	float radius  = topbar_action_backdrop_radius(backdrop);
	ui::icon_button_surface(backdrop, radius, state, style, focused, circular);
}

fn void draw_topbar_zoom_chrome(Rect r, ui::ControlState state, ui::ButtonStyle style)
{
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	float radius = math::min(r.width, r.height) * 0.5f;
	ui::icon_button_surface(r, radius, state, style, false, false);
}

fn Rect zoom_pct_inner_rect(Rect pct)
{
	float padding = ui::pxf(ZOOM_PCT_PADDING);
	return {
		.x = pct.x + padding,
		.y = pct.y,
		.width = math::max(0.0f, pct.width - padding * 2.0f),
		.height = pct.height,
	};
}

fn RLVector2 centered_text_position(Rect r, RLVector2 measured)
{
	return {
		r.x + (r.width - measured[0]) * 0.5f,
		r.y + (r.height - measured[1]) * 0.5f,
	};
}

fn void draw_text_centered(RLFont font, String text, Rect r, float text_size, RLColor color)
{
	if (text.len == 0 || r.width <= 0.0f || r.height <= 0.0f) return;
	@pool()
	{
		String shown = ui::elide_text(font, text, text_size, r.width);
		if (shown.len == 0) return;
		RLVector2 measured = ui::measure_text_size(font, shown, text_size);
		RLVector2 position = centered_text_position(r, measured);
		ui::text_draw(font, shown, position[0], position[1], text_size, color);
	};
}

fn Rect topbar_icon_box(Rect button, TopBarPosition position)
{
	Rect box = icons::icon_box(button, 18);
	if (horizontal_position(position) && button.width > ui::pxf(ICON_BUTTON_WIDTH) + 0.001f)
	{
		float center_x = button.x + ui::pxf(ICON_BUTTON_WIDTH) * 0.5f;
		box.x = center_x - box.width * 0.5f;
	}
	else if (!horizontal_position(position) && button.height > 0.0f)
	{
		float max_size = math::max(1.0f, button.height - ui::pxf(2.0f));
		if (box.width > max_size)
		{
			box.width = max_size;
			box.height = max_size;
			box.x = button.x + (button.width - max_size) * 0.5f;
			box.y = button.y + (button.height - max_size) * 0.5f;
		}
	}
	return box;
}

fn void draw_zoom_controls(
	Rect out_rect,
	Rect pct_rect,
	Rect in_rect,
	String zoom_text,
	RLFont font,
	float text_size,
	ui::ControlState out_state,
	ui::ControlState pct_state,
	ui::ControlState in_state,
	ui::ButtonStyle style
)
{
	if (out_rect.width > 0.0f && out_rect.height > 0.0f)
	{
		draw_topbar_zoom_chrome(out_rect, out_state, style);
		draw_text_centered(font, "-", out_rect, text_size, topbar_icon_color(out_state, style));
	}
	if (pct_rect.width > 0.0f && pct_rect.height > 0.0f)
	{
		draw_topbar_zoom_chrome(pct_rect, pct_state, style);
		Rect inner = zoom_pct_inner_rect(pct_rect);
		draw_text_centered(font, zoom_text, inner, text_size, topbar_icon_color(pct_state, style));
	}
	if (in_rect.width > 0.0f && in_rect.height > 0.0f)
	{
		draw_topbar_zoom_chrome(in_rect, in_state, style);
		draw_text_centered(font, "+", in_rect, text_size, topbar_icon_color(in_state, style));
	}
}

fn void TopBar.draw(
	&self,
	bool has_project,
	bool has_buffer,
	String project_name,
	String mode,
	String folder,
	String selection,
	float zoom,
	String lsp_status,
	int errors,
	int warnings,
	RLFont font,
	bool focused,
	bool ai_panel_visible,
	bool explorer_visible
)
{
	Rect bar              = bar_rect();
	float screen_w        = (float)rl::get_screen_width();
	float screen_h        = (float)rl::get_screen_height();
	bool horizontal       = horizontal_position(g_position);
	RLColor topbar_fill   = theme::current().topbar_bg;
	RLColor topbar_border = theme::current().topbar_border;
	ui::surface_draw(bar, topbar_fill, 0.0f, skin::SurfaceId.TOPBAR);
	if (g_position == TopBarPosition.TOP)
	{
		rl::draw_line(0, (int)(bar.y + bar.height), (int)screen_w, (int)(bar.y + bar.height), topbar_border);
	}
	else if (g_position == TopBarPosition.BOTTOM)
	{
		rl::draw_line(0, (int)bar.y, (int)screen_w, (int)bar.y, topbar_border);
	}
	else if (g_position == TopBarPosition.LEFT)
	{
		rl::draw_line((int)(bar.x + bar.width), 0, (int)(bar.x + bar.width), (int)screen_h, topbar_border);
	}
	else
	{
		rl::draw_line((int)bar.x, 0, (int)bar.x, (int)screen_h, topbar_border);
	}

	@pool()
	{
		float zoom_size = status_text_size(g_position);
		self.zoom_label_width = ui::measure_text(font, string::format(tmem, "%d%%", (int)(zoom * 100.0f)), zoom_size);
	};
	ui::ButtonStyle style = topbar_button_style();
	usz total             = commands::bar_command_count();
	if (total > MAX_BAR_SLOTS) total = MAX_BAR_SLOTS;
	for (usz i = 0; i < total; i++)
	{
		CommandDef def = commands::bar_command(i);
		bool enabled   = commands::command_enabled(def.id, has_project, has_buffer);
		Rect r         = self.button_rect_for(g_position, i, screen_w, screen_h);
		if (r.width <= 0.0f) continue;
		bool arrow_button             = def.id == commands::CommandId.TOGGLE_ARROWS_OVERLAY;
		imports::ArrowMode arrow_mode = arrow_button ? imports::mode() : imports::ArrowMode.OFF;
		bool toggled                  = (arrow_button && arrow_mode != imports::ArrowMode.OFF) || command_toggled(
			def.id,
			ai_panel_visible,
			explorer_visible
		);
		bool action_focused           = focused && (int)i == self.selected && enabled;
		ui::ControlState state = ui::control_state_from(
			{
				.hovered = self.action_hovered[i],
				.pressed = self.action_pressed[i],
				.focused = action_focused,
				.toggled = toggled,
				.disabled = !enabled,
			}
		);
		draw_topbar_action_chrome(r, g_position, state, style, action_focused);
		RLColor color = topbar_icon_color(state, style);
		if (arrow_button && arrow_mode == imports::ArrowMode.OFF)
		{
			color = topbar_contrast(style.text_disabled, topbar_state_background(state, style), 3.0f);
		}
		String label  = topbar_button_label(def);
		float expand  = math::clamp(self.expand[i], 0.0f, 1.0f);
		Rect icon_box = topbar_icon_box(r, g_position);
		icons::draw(icon_for_command(def.id), icon_box, color);
		if (!def.icon_only && horizontal_position(g_position) && expand > 0.02f)
		{
			float button_text_size = (float)ui::tpx(15);
			float gap              = (float)ui::px(6);
			float label_x          = icon_box.x + icon_box.width + gap;
			float max_w            = r.x + r.width - (float)ui::px(8) - label_x;
			if (max_w > 0.0f)
			{
				String shown  = ui::elide_text(font, label, button_text_size, max_w);
				RLColor faded = color;
				faded.a = (char)((float)((int)color.a & 0xFF) * expand);
				RLVector2 size = ui::measure_text_size(font, label, button_text_size);
				ui::text_draw(font, shown, label_x, r.y + (r.height - size[1]) * 0.5f, button_text_size, faded);
			}
		}
		if (toggled && enabled)
		{
			float cell_w = math::min(r.width, ui::pxf(ICON_BUTTON_WIDTH));
			int dot_x    = (int)(r.x + cell_w - (float)ui::px(6));
			int dot_y    = (int)(r.y + (float)ui::px(6));
			RLColor dot  = theme::current().card_focus;
			if (arrow_button && (arrow_mode == imports::ArrowMode.ALL || arrow_mode == imports::ArrowMode.ALL_ON_TOP))
			{
				dot = theme::current().topbar_warning;
			}
			RLColor fill = topbar_state_background(state, style);
			dot = topbar_contrast(dot, fill, 3.0f);
			rl::draw_circle(dot_x, dot_y, (float)ui::px(2), dot);
		}
	}

	if (horizontal)
	{
		self.draw_horizontal_status(
			has_project,
			project_name,
			mode,
			folder,
			selection,
			zoom,
			lsp_status,
			errors,
			warnings,
			font,
			bar
		);
	}
	else if (bar.width >= ui::pxf(120.0f))
	{
		self.draw_vertical_status(
			has_project,
			project_name,
			mode,
			folder,
			selection,
			zoom,
			lsp_status,
			errors,
			warnings,
			font,
			bar
		);
	}
	else
	{
		self.counter_hit = { };
		self.zoom_out_hit = { };
		self.zoom_pct_hit = { };
		self.zoom_in_hit = { };
	}
}