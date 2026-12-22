module yun::topbar;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::icons;
import yun::imports;
import yun::skin;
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
	Theme* t          = theme::current();
	RLColor theme_ink = theme::best_ink(t.window_bg);
	bool ink_is_light = theme::luminance(theme_ink) > 0.45f;
	RLColor light     = ink_is_light ? theme_ink : theme::best_ink(theme_ink);
	RLColor dark      = ink_is_light ? theme::best_ink(theme_ink) : theme_ink;
	float dark_min = math::min(
		theme::contrast(dark, background_a),
		math::min(theme::contrast(dark, background_b), theme::contrast(dark, background_c))
	);
	float light_min = math::min(
		theme::contrast(light, background_a),
		math::min(theme::contrast(light, background_b), theme::contrast(light, background_c))
	);
	RLColor target = dark_min >= light_min ? dark : light;
	for (int i = 0; i <= 32; i++)
	{
		RLColor candidate = i == 0 ? foreground : theme::mix(foreground, target, (float)i / 32.0f);
		candidate[3] = 255;
		if (theme::contrast(
			candidate,
			background_a
		) >= min_ratio && theme::contrast(
			candidate,
			background_b
		) >= min_ratio && theme::contrast(candidate, background_c) >= min_ratio) return candidate;
	}
	return target;
}

fn ui::ButtonStyle topbar_button_style()
{
	ui::ButtonStyle style = ui::button_style();
	Theme* t              = theme::current();
	style.normal = t.topbar_button;
	style.hover = t.topbar_hover;
	style.pressed = t.control_pressed;
	style.selected = t.panel_selected;
	style.toggled = t.control_toggled;
	style.disabled = t.control_disabled;
	style.text = readable_text(t.topbar_text, style.normal, style.hover, style.pressed, 4.5f);
	style.selected_text = readable_text(t.selection_text, style.selected, style.toggled, style.toggled, 4.5f);
	style.text_disabled = readable_text(t.topbar_disabled, style.disabled, style.normal, style.normal, 3.0f);
	style.border = t.topbar_border;
	return style;
}

fn void draw_topbar_button_chrome(Rect r, ui::ControlState state, ui::ButtonStyle style)
{
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	RLColor fill = ui::button_fill(state, style);
	if (fill[3] != 0) ui::rounded_rect(r, style.radius, fill);
	if (style.border_enabled) ui::rounded_rect_lines(r, style.radius, 1.0f, style.border);
	if (state == ui::ControlState.FOCUSED) ui::focus_ring(r);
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

fn void topbar_zoom_tooltip(Rect r, RLVector2 mouse, commands::CommandId id)
{
	if (r.width <= 0.0f || r.height <= 0.0f || !ui::pointer_in(r, mouse)) return;
	CommandDef def = commands::command_def(id);
	ui::tooltip_shortcut(def.label, def.shortcut);
}

fn Rect topbar_icon_box(Rect button, TopBarPosition position)
{
	Rect box = icons::icon_box(button, 18);
	if (!horizontal_position(position) && button.height > 0.0f)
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
	RLVector2 mouse,
	bool mouse_down,
	ui::ButtonStyle style
)
{
	ui::ControlState out_state = out_rect.width > 0.0f && out_rect.height > 0.0f
		? ui::control_state_full(out_rect, mouse, mouse_down, true, false, false, false)
		: ui::ControlState.NORMAL;
	ui::ControlState pct_state = pct_rect.width > 0.0f && pct_rect.height > 0.0f
		? ui::control_state_full(pct_rect, mouse, mouse_down, true, false, false, false)
		: ui::ControlState.NORMAL;
	ui::ControlState in_state  = in_rect.width > 0.0f && in_rect.height > 0.0f
		? ui::control_state_full(in_rect, mouse, mouse_down, true, false, false, false)
		: ui::ControlState.NORMAL;
	if (out_rect.width > 0.0f && out_rect.height > 0.0f)
	{
		draw_topbar_button_chrome(out_rect, out_state, style);
		draw_text_centered(font, "-", out_rect, text_size, ui::button_text_color(out_state, style));
		if (ui::pointer_in(out_rect, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			topbar_zoom_tooltip(out_rect, mouse, commands::CommandId.ZOOM_OUT);
		}
	}
	if (pct_rect.width > 0.0f && pct_rect.height > 0.0f)
	{
		draw_topbar_button_chrome(pct_rect, pct_state, style);
		Rect inner = zoom_pct_inner_rect(pct_rect);
		draw_text_centered(font, zoom_text, inner, text_size, ui::button_text_color(pct_state, style));
		if (ui::pointer_in(pct_rect, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			topbar_zoom_tooltip(pct_rect, mouse, commands::CommandId.ZOOM_RESET);
		}
	}
	if (in_rect.width > 0.0f && in_rect.height > 0.0f)
	{
		draw_topbar_button_chrome(in_rect, in_state, style);
		draw_text_centered(font, "+", in_rect, text_size, ui::button_text_color(in_state, style));
		if (ui::pointer_in(in_rect, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			topbar_zoom_tooltip(in_rect, mouse, commands::CommandId.ZOOM_IN);
		}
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
	RLVector2 mouse       = rl::get_mouse_position();
	bool mouse_down       = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	ui::ButtonStyle style = topbar_button_style();
	self.update_expansion(mouse, focused);
	for (usz i = 0; i < commands::bar_command_count(); i++)
	{
		CommandDef def = commands::bar_command(i);
		bool enabled   = commands::command_enabled(def.id, has_project, has_buffer);
		Rect r         = self.button_rect_for(g_position, i, screen_w, screen_h);
		if (r.width <= 0.0f) continue;
		bool hovered                  = ui::pointer_in(r, mouse);
		bool arrow_button             = def.id == commands::CommandId.TOGGLE_ARROWS_OVERLAY;
		bool ai_button                = def.id == commands::CommandId.AI_TOGGLE_PANEL;
		imports::ArrowMode arrow_mode = arrow_button ? imports::mode() : imports::ArrowMode.OFF;
		bool toggled                  = (arrow_button && arrow_mode != imports::ArrowMode.OFF) || command_toggled(
			def.id,
			ai_panel_visible,
			explorer_visible
		);
		ui::ControlState state        = ui::control_state_full(r, mouse, mouse_down, enabled, false, false, toggled);
		RLColor fill                  = ui::button_fill(state, style);
		draw_topbar_button_chrome(r, state, style);
		if (hovered && enabled) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);

		RLColor arrow_color = arrow_mode == imports::ArrowMode.ALL || arrow_mode == imports::ArrowMode.ALL_ON_TOP
			? theme::current().topbar_warning
			: theme::current().card_focus;
		if (arrow_mode != imports::ArrowMode.OFF)
		{
			arrow_color = theme::ensure_contrast(arrow_color, fill, 3.0f);
		}
		String label           = def.bar_label.len > 0 ? def.bar_label : def.label;
		float button_text_size = (float)ui::tpx(15);
		float icon_size        = icons::icon_size(18);
		float gap              = (float)ui::px(6);
		RLColor color          = ui::button_text_color(state, style);
		if (arrow_button && arrow_mode == imports::ArrowMode.OFF)
		{
			color = style.text_disabled;
		}
		if (arrow_button && arrow_mode != imports::ArrowMode.OFF)
		{
			rl::draw_circle(
				(int)(r.x + r.width - (float)ui::px(6)),
				(int)(r.y + (float)ui::px(6)),
				(float)ui::px(2),
				arrow_color
			);
		}
		else if (ai_button && ai_panel_visible)
		{
			RLColor active_color = theme::ensure_contrast(theme::current().card_focus, fill, 3.0f);
			rl::draw_circle(
				(int)(r.x + r.width - (float)ui::px(6)),
				(int)(r.y + (float)ui::px(6)),
				(float)ui::px(2),
				active_color
			);
		}
		float expand = i < MAX_BAR_SLOTS ? ease_expand(self.expand[i]) : 0.0f;
		if (def.icon_only || !horizontal_position(g_position))
		{
			icons::draw(icon_for_command(def.id), topbar_icon_box(r, g_position), color);
			if (hovered) ui::tooltip_shortcut(
				arrow_button ? string::format(tmem, "Connections: %s", imports::mode_name()) : def.label,
				def.shortcut
			);
		}
		else
		{
			RLVector2 size = ui::measure_text_size(font, label, button_text_size);
			float start    = r.x + (r.width - icon_size) * 0.5f;
			if (expand > 0.0f)
			{
				float expanded_start = r.x + (float)ui::px(8);
				start = start + (expanded_start - start) * expand;
			}
			icons::draw(
				icon_for_command(def.id),
				{ .x = start, .y = r.y + (r.height - icon_size) * 0.5f, .width = icon_size, .height = icon_size },
				color
			);
			if (expand > 0.02f)
			{
				float label_x = start + icon_size + gap;
				float max_w   = r.x + r.width - (float)ui::px(8) - label_x;
				if (max_w > 0.0f)
				{
					String shown  = ui::elide_text(font, label, button_text_size, max_w);
					RLColor faded = color;
					faded.a = (char)((float)((int)color.a & 0xFF) * expand);
					ui::text_draw(font, shown, label_x, r.y + (r.height - size[1]) * 0.5f, button_text_size, faded);
				}
			}
			if (hovered) ui::tooltip_shortcut(label, def.shortcut);
		}
	}

	if (focused && self.selected >= 0 && self.selected < (int)commands::bar_command_count() && button_enabled(
		(usz)self.selected,
		has_project,
		has_buffer
	))
	{
		Rect selected_rect = self.button_rect_for(g_position, (usz)self.selected, screen_w, screen_h);
		if (selected_rect.width > 0.0f) ui::focus_ring(selected_rect);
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