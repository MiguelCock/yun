module yun;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::input;
import yun::theme;
import yun::ui;

fn void ai_draw_button(RLFont font, Rect r, String label, bool enabled, bool selected = false, float text_size = 0.0f)
{
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	ui::ControlState state = ui::control_state_full(
		r,
		input::mouse_position(),
		input::mouse_button_down(rl::RLMouseButton.LEFT),
		enabled,
		false,
		selected,
		selected
	);
	ui::ButtonStyle style = ui::button_style();
	style.normal = ai_panel_alpha_color(style.normal);
	style.hover = ai_panel_alpha_color(style.hover);
	style.pressed = ai_panel_alpha_color(style.pressed);
	style.selected = ai_panel_alpha_color(style.selected);
	style.toggled = ai_panel_alpha_color(style.toggled);
	style.disabled = ai_panel_alpha_color(style.disabled);
	style.drag = ai_panel_alpha_color(style.drag);
	style.error = ai_panel_alpha_color(style.error);
	style.loading = ai_panel_alpha_color(style.loading);
	float size = text_size > 0.0f ? text_size : (float)ai_panel_tpx(ui::TYPE_SMALL);
	ui::button_draw(font, r, label, size, state, style);
	if (state != ui::ControlState.DISABLED && ui::pointer_in(r, input::mouse_position()))
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
}

fn void ai_draw_chip_button(RLFont font, Rect r, String label, bool active, bool enabled)
{
	ui::ChipStyle style = ui::chip_style();
	style.bg = ai_panel_alpha_color(style.bg);
	style.hover = ai_panel_alpha_color(style.hover);
	style.pressed = ai_panel_alpha_color(style.pressed);
	style.selected = ai_panel_alpha_color(style.selected);
	style.disabled = ai_panel_alpha_color(style.disabled);
	ui::ControlState state = ui::control_state_full(
		r,
		input::mouse_position(),
		input::mouse_button_down(rl::RLMouseButton.LEFT),
		enabled,
		false,
		active,
		active
	);
	ui::chip_draw(font, r, label, (float)ai_panel_tpx(ui::TYPE_CAPTION), state, style);
	if (enabled && ui::pointer_in(r, input::mouse_position()))
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
}

fn String ai_session_selector_a(ai::AiPanelSession* session)
{
	if (!session) return "-";
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		String name = session.agent_name.len > 0 ? session.agent_name : session.agent_id;
		if (name.len == 0) return "-";
		return ai_panel_sanitize_line(tmem, name);
	}
	String name = session.provider_name.len > 0 ? session.provider_name : session.provider_id;
	if (name.len == 0) return "-";
	return ai_panel_sanitize_line(tmem, name);
}

fn String ai_session_selector_b(ai::AiPanelSession* session)
{
	if (!session) return "-";
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		String value               = session.model_id;
		ai::AcpConfigOption* model = ai::acp_config_options_find_model(&session.config_options);
		if (model != null && model.current_value.len > 0)
		{
			value = model.current_value;
			for (sz i = 0; i < model.values.len(); i++)
			{
				ai::AcpConfigOptionValue item = model.values.get(i);
				if (item.value.compare_to(model.current_value) == 0 && item.name.len > 0)
				{
					value = item.name;
					break;
				}
			}
		}
		if (value.len == 0) return "-";
		return ai_panel_sanitize_line(tmem, value);
	}
	if (session.model_id.len == 0) return "-";
	return ai_panel_sanitize_line(tmem, session.model_id);
}

fn String ai_config_option_display_name(Allocator allocator, ai::AcpConfigOption* option, String fallback)
{
	if (option == null)
	{
		if (fallback.len == 0) return "-";
		return ai_panel_sanitize_line(allocator, fallback);
	}
	String value = option.current_value.len > 0 ? option.current_value : fallback;
	for (sz i = 0; i < option.values.len(); i++)
	{
		ai::AcpConfigOptionValue item = option.values.get(i);
		if (item.value.compare_to(option.current_value) == 0 && item.name.len > 0)
		{
			value = item.name;
			break;
		}
	}
	if (value.len == 0) return "-";
	return ai_panel_sanitize_line(allocator, value);
}

fn String ai_session_selector_c(ai::AiPanelSession* session)
{
	if (!session || session.mode != ai::AiPanelMode.AGENT) return "";
	ai::AcpConfigOption* mode = ai::acp_config_options_find_mode(&session.config_options);
	return ai_config_option_display_name(tmem, mode, "build");
}

fn String ai_session_selector_d(ai::AiPanelSession* session)
{
	if (!session || session.mode != ai::AiPanelMode.AGENT) return "";
	ai::AcpConfigOption* variant = ai::acp_config_options_find_variant(&session.config_options);
	return ai_config_option_display_name(tmem, variant, "-");
}

fn void ai_draw_selector_label(RLFont font, Rect r, String label, bool enabled)
{
	if (r.width <= 0.0f || r.height <= 0.0f || label.len == 0) return;
	Theme* t     = theme::current();
	bool hover   = enabled && ui::pointer_in(r, input::mouse_position());
	float size   = (float)ai_panel_tpx(ui::TYPE_MICRO);
	float pad    = ai_panel_pxf(2.0f);
	float max_w  = math::max(0.0f, r.width - pad * 2.0f);
	float dots_w = ui::measure_text(font, "...", size);
	if (dots_w > max_w && dots_w > 0.0f && max_w > 0.0f)
	{
		size = math::max(ai_panel_pxf(6.0f), size * max_w / dots_w);
	}
	String shown = ui::elide_text(font, label, size, max_w);
	if (shown.len == 0)
	{
		float ellipsis_w = ui::measure_text(font, "...", size);
		if (ellipsis_w > 0.0f && ellipsis_w <= max_w + 0.5f) shown = "...";
	}
	if (shown.len == 0) return;
	RLColor color = !enabled ? t.panel_disabled : (hover ? t.panel_text : t.panel_dim);
	float y       = r.y + (r.height - size) * 0.5f;
	float x       = r.x + pad;
	ui::text_draw(font, shown, x, y, size, color);
	if (hover)
	{
		float width = ui::measure_text(font, shown, size);
		rl::draw_rectangle_rec(
			{
				.x = x,
				.y = y + size + ai_panel_pxf(1.0f),
				.width = width,
				.height = ai_panel_pxf(1.0f),
			},
			t.panel_dim
		);
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
}

fn void ai_panel_draw_selectors(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session, bool enabled)
{
	if (!session || !enabled || !app.ai || !app.ai.enabled()) return;
	ai_draw_selector_label(font, layout.selector_a, ai_session_selector_a(session), true);
	ai_draw_selector_label(font, layout.selector_b, ai_session_selector_b(session), true);
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		if (layout.selector_c.width > 0.0f)
		{
			ai_draw_selector_label(font, layout.selector_c, ai_session_selector_c(session), true);
		}
		if (layout.selector_d.width > 0.0f)
		{
			ai_draw_selector_label(font, layout.selector_d, ai_session_selector_d(session), true);
		}
	}
}

fn void ai_panel_draw_header(App* app, AiPanelLayout* layout, RLFont font)
{
	Theme* t             = theme::current();
	ui::PanelStyle style = ai_panel_panel_style();
	ui::panel_header_surface(layout.header, style);
	rl::draw_rectangle_rec(
		{
			.x = layout.header.x,
			.y = layout.header.y + layout.header.height - 1.0f,
			.width = layout.header.width,
			.height = 1.0f,
		},
		style.separator
	);
	float title_size    = (float)ai_panel_tpx(ui::TYPE_BODY);
	float pad           = ai_panel_pxf(6.0f);
	float title_y       = layout.header.y + (layout.header.height - title_size) * 0.5f;
	RLColor title_color = theme::ensure_contrast(t.header_text, t.header_bg, 4.5f);
	float title_room    = math::max(0.0f, layout.diff_button.x - layout.header.x - pad - ai_panel_pxf(4.0f));
	ui::text_draw_elided(font, "AGENTS", layout.header.x + pad, title_y, title_size, title_room, title_color);
	ai_draw_button(font, layout.close_button, "x", true, false, (float)ai_panel_tpx(ui::TYPE_SMALL));
	bool has_proposals = app.ai_panel && app.ai_panel.proposals.len() > 0;
	String diff_label  = has_proposals
		? string::format(tmem, "Diff %d", (long)(app.ai_panel ? app.ai_panel.proposals.len() : 0))
		: "Diff";
	ai_draw_button(
		font,
		layout.diff_button,
		diff_label,
		has_proposals && app.ai && app.ai.enabled(),
		app.ai_panel && app.ai_panel.show_diff,
		(float)ai_panel_tpx(ui::TYPE_CAPTION)
	);
}

fn RLColor ai_panel_tab_underline_color(RLColor selected_fill, Theme* t)
{
	RLColor backdrop = theme::blend(selected_fill, t.panel_bg);
	return theme::ensure_contrast(t.focus_ring, backdrop, 3.0f);
}

fn void ai_panel_draw_tabs(App* app, AiPanelLayout* layout, RLFont font)
{
	ai::AiPanel* panel         = app.ai_panel;
	Theme* t                   = theme::current();
	int count                  = (int)panel.sessions.len();
	ui::ListRowStyle row_style = ui::list_row_style();
	ai_panel_tabs_update_scroll(panel, layout);
	int visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, count);
	for (int i = panel.tabs_scroll; i < count && i < panel.tabs_scroll + visible; i++)
	{
		Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, count, panel.tabs_scroll);
		if (tab.width <= 0.0f) break;
		ai::AiPanelSession* session = panel.session_at(i);
		bool selected               = i == panel.selected_session;
		ui::ControlState state = ui::control_state_full(
			tab,
			input::mouse_position(),
			input::mouse_button_down(rl::RLMouseButton.LEFT),
			true,
			false,
			selected,
			selected
		);
		RLColor fill = ai_panel_alpha_color(ui::list_row_fill(state, row_style));
		if (fill[3] != 0) ui::row(tab, fill);
		if (selected)
		{
			RLColor ring  = ai_panel_tab_underline_color(fill, t);
			float bar_pad = ai_panel_pxf(4.0f);
			rl::draw_rectangle_rec(
				{
					.x = tab.x + bar_pad,
					.y = tab.y + tab.height - ai_panel_pxf(2.0f),
					.width = math::max(0.0f, tab.width - bar_pad * 2.0f),
					.height = ai_panel_pxf(2.0f),
				},
				ring
			);
		}
		String raw_title = session ? session.title : "";
		if (panel.renaming && session != null && i == panel.rename_session_index)
		{
			ui::TextFieldStyle field_style = ui::text_field_style();
			field_style.bg = ai_panel_alpha_color(field_style.bg);
			field_style.padding_x = ai_panel_pxf(4.0f);
			field_style.padding_y = ai_panel_pxf(3.0f);
			ui::TextFieldView view = {
				.text = panel.rename_text,
				.caret = panel.rename_caret,
				.active = true,
			};
			ui::text_field_draw(
				font,
				{
					.x = tab.x + 1.0f,
					.y = tab.y + 1.0f,
					.width = math::max(0.0f, tab.width - 2.0f),
					.height = math::max(0.0f, tab.height - 2.0f),
				},
				view,
				(float)ai_panel_tpx(ui::TYPE_CAPTION),
				ui::ControlState.FOCUSED,
				field_style
			);
			continue;
		}
		String title  = ai_panel_sanitize_line(tmem, raw_title);
		RLColor color = ui::list_row_text_color(state, row_style);
		ui::text_draw_elided(
			font,
			title,
			tab.x + ai_panel_pxf(5.0f),
			tab.y + ai_panel_pxf(4.0f),
			(float)ai_panel_tpx(ui::TYPE_CAPTION),
			tab.width - ai_panel_pxf(10.0f),
			color
		);
	}
	ai_draw_button(font, layout.tab_new, "+", app.ai && app.ai.enabled(), false, (float)ai_panel_tpx(ui::TYPE_CAPTION));
}

fn void ai_panel_draw_chips(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session)
{
	Theme* t = theme::current();
	ui::rounded_rect(layout.chips, ui::row_radius(), ai_panel_alpha_color(t.panel_bg_alt));
	if (session != null)
	{
		ui::clip_draw_push(
			{
				.x = layout.chips.x,
				.y = layout.chips.y,
				.width = layout.chips.width,
				.height = ai_panel_pxf(19.0f),
			}
		);
		for (int i = 0; i < (int)session.chips.len(); i++)
		{
			Rect chip = ai_panel_chip_rect(layout.chips, font, session, i);
			if (chip.x >= layout.chips.x + layout.chips.width) break;
			ai_draw_chip_button(font, chip, session.chips.get((sz)i).label, false, true);
			ui::text_draw_elided(
				font,
				"x",
				chip.x + chip.width - ai_panel_pxf(12.0f),
				chip.y + ai_panel_pxf(4.0f),
				(float)ai_panel_tpx(ui::TYPE_CAPTION),
				ai_panel_pxf(10.0f),
				t.panel_dim
			);
		}
		ui::clip_draw_pop();
	}
	String[4] labels = { "+ File", "+ Selection", "+ Diagnostics", "+ Open" };
	for (int i = 0; i < 4; i++)
	{
		Rect r = ai_panel_chip_add_rect(layout.chips, i);
		ai_draw_chip_button(font, r, labels[i], false, session != null);
	}
}

fn void ai_panel_draw(App* app, RLFont font)
{
	if (!app || !app.ai_panel || !app.ai_panel.visible) return;
	ai::AiPanel* panel = app.ai_panel;
	ai_panel_style_apply(app);
	AiPanelLayout layout = ai_panel_layout(app);
	if (layout.panel.width <= 1.0f || layout.panel.height <= 1.0f) return;
	@pool()
	{
		Theme* t             = theme::current();
		ui::PanelStyle style = ai_panel_panel_style();
		style.shadow_enabled = true;
		ui::panel_draw(layout.panel, style);
		if (panel.focused)
		{
			ui::rounded_rect_lines(layout.panel, style.radius, ui::BORDER_HAIRLINE, t.focus_ring);
		}
		ai::AiPanelSession* session = panel.active_session();
		bool enabled                = app.ai != null && app.ai.enabled();
		ai_panel_draw_header(app, &layout, font);
		ai_panel_draw_tabs(app, &layout, font);
		ai_panel_draw_chips(app, &layout, font, session);
		ai_panel_draw_body_surface(layout.body);
		if (!enabled)
		{
			ai_panel_draw_disabled_hint(app, &layout, font);
		}
		else if (panel.show_diff && panel.active_proposal() != null)
		{
			ai_panel_draw_diff(app, &layout, font);
		}
		else
		{
			ai_panel_draw_transcript(app, &layout, font, session);
		}
		if (enabled) ai_panel_draw_permission(app, &layout, font);
		ai_panel_draw_footer(app, &layout, font, session, enabled);
		ai_panel_draw_popups(app, &layout, font, session, enabled);
	};
}

fn bool ai_panel_contains_screen(App* app, RLVector2 point)
{
	if (!app || !app.ai_panel || !app.ai_panel.visible) return false;
	AiPanelLayout layout = ai_panel_layout(app);
	return ui::pointer_in(layout.panel, point);
}