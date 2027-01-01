module yun;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;
import yun::ui;

fn Rect visual_suite_component_panel_rect()
{
	return { .x = 140.0f, .y = 50.0f, .width = 1000.0f, .height = 620.0f };
}

fn void component_showcase_label(RLFont font, float x, float y, String label)
{
	ui::text_draw(font, label, x, y, (float)ui::tpx(12), theme::current().panel_header);
}

fn void component_showcase_button_grid(RLFont font, float x, float y, float total_width)
{
	ui::ButtonStyle style = ui::button_style();
	String[12] labels = {
		"Rest",
		"Hover",
		"Pressed",
		"Focused",
		"Selected",
		"Toggled",
		"Disabled",
		"Drag",
		"Error",
		"Loading",
		"Hover+F",
		"Selected+F",
	};
	ui::ControlState[12] states = {
		ui::ControlState.NORMAL,
		ui::ControlState.HOVER,
		ui::ControlState.PRESSED,
		ui::ControlState.FOCUSED,
		ui::ControlState.SELECTED,
		ui::ControlState.TOGGLED,
		ui::ControlState.DISABLED,
		ui::ControlState.DRAG,
		ui::ControlState.ERROR,
		ui::ControlState.LOADING,
		ui::ControlState.HOVER,
		ui::ControlState.SELECTED,
	};
	bool[12] focused = { false, false, false, false, false, false, false, false, false, false, true, true };
	float gap        = (float)ui::px(6);
	float width      = (total_width - gap * 3.0f) / 4.0f;
	for (int i = 0; i < 12; i++)
	{
		Rect r = {
			.x = x + (float)(i % 4) * (width + gap),
			.y = y + (float)(i / 4) * ((float)ui::px(24) + gap),
			.width = width,
			.height = (float)ui::px(24),
		};
		ui::button_draw(font, r, labels[i], (float)ui::tpx(10), states[i], style, focused[i]);
	}
}

fn void component_showcase_chip_grid(RLFont font, float x, float y, float total_width)
{
	ui::ChipStyle style = ui::chip_style();
	String[12] labels = {
		"Rest",
		"Hover",
		"Pressed",
		"Focused",
		"Selected",
		"Toggled",
		"Disabled",
		"Drag",
		"Error",
		"Loading",
		"Hover+F",
		"Selected+F",
	};
	ui::ControlState[12] states = {
		ui::ControlState.NORMAL,
		ui::ControlState.HOVER,
		ui::ControlState.PRESSED,
		ui::ControlState.FOCUSED,
		ui::ControlState.SELECTED,
		ui::ControlState.TOGGLED,
		ui::ControlState.DISABLED,
		ui::ControlState.DRAG,
		ui::ControlState.ERROR,
		ui::ControlState.LOADING,
		ui::ControlState.HOVER,
		ui::ControlState.SELECTED,
	};
	bool[12] focused = { false, false, false, false, false, false, false, false, false, false, true, true };
	float gap        = (float)ui::px(6);
	float width      = (total_width - gap * 3.0f) / 4.0f;
	for (int i = 0; i < 12; i++)
	{
		Rect r = {
			.x = x + (float)(i % 4) * (width + gap),
			.y = y + (float)(i / 4) * ((float)ui::px(22) + gap),
			.width = width,
			.height = (float)ui::px(22),
		};
		ui::chip_draw(font, r, labels[i], (float)ui::tpx(10), states[i], style, focused[i]);
	}
}

fn void component_showcase_list_rows(RLFont font, float x, float y, float total_width)
{
	ui::ListRowStyle style = ui::list_row_style();
	String[10] labels = {
		"Rest row",
		"Hover row",
		"Pressed row",
		"Focused row",
		"Selected row",
		"Disabled row",
		"Drag row",
		"Error row",
		"Loading row",
		"Selected+F",
	};
	String[10] meta = { "rest", "hover", "press", "focus", "sel", "off", "drag", "error", "load", "sel+f" };
	ui::ControlState[10] states = {
		ui::ControlState.NORMAL,
		ui::ControlState.HOVER,
		ui::ControlState.PRESSED,
		ui::ControlState.FOCUSED,
		ui::ControlState.SELECTED,
		ui::ControlState.DISABLED,
		ui::ControlState.DRAG,
		ui::ControlState.ERROR,
		ui::ControlState.LOADING,
		ui::ControlState.SELECTED,
	};
	bool[10] focused = { false, false, false, false, false, false, false, false, false, true };
	float gap        = (float)ui::px(6);
	float width      = (total_width - gap) * 0.5f;
	float height     = (float)ui::px(22);
	for (int i = 0; i < 10; i++)
	{
		Rect r = {
			.x = x + (float)(i % 2) * (width + gap),
			.y = y + (float)(i / 2) * (height + gap),
			.width = width,
			.height = height,
		};
		ui::list_row_draw(font, r, labels[i], meta[i], (float)ui::tpx(10), states[i], style, focused[i]);
	}
}

fn void component_showcase_text_fields(RLFont font, float x, float y, float total_width)
{
	ui::TextFieldStyle style = ui::text_field_style();
	float gap                = (float)ui::px(6);
	float width              = (total_width - gap) * 0.5f;
	float height             = (float)ui::px(28);
	ui::TextFieldView active = {
		.text = "Shared text field",
		.placeholder = "Placeholder",
		.caret = 17,
		.scroll = 0.0f,
		.active = true,
	};
	ui::text_field_draw(
		font,
		{ .x = x, .y = y, .width = width, .height = height },
		active,
		(float)ui::tpx(11),
		ui::ControlState.FOCUSED,
		style
	);
	ui::TextFieldView disabled = {
		.placeholder = "Disabled field",
		.active = false,
	};
	ui::text_field_draw(
		font,
		{ .x = x + width + gap, .y = y, .width = width, .height = height },
		disabled,
		(float)ui::tpx(11),
		ui::ControlState.DISABLED,
		style
	);
}

fn void component_showcase_menu(RLFont font, Rect panel)
{
	Theme* t              = theme::current();
	ui::PanelStyle pstyle = ui::panel_style_for(skin::SurfaceId.MENU);
	pstyle.shadow_enabled = false;
	ui::PanelStyle modal = ui::panel_style_for(skin::SurfaceId.PANEL);
	modal.shadow_enabled = false;
	rl::draw_rectangle_rec(panel, modal.fill);
	ui::panel_draw(panel, pstyle);
	ui::MenuItemStyle style = ui::menu_item_style();
	style.selected_fill = ui::surface_overlay_fill(t.panel_selected, ui::SURFACE_SELECTED_ALPHA, skin::SurfaceId.MENU);
	style.selected_text = theme::ensure_contrast(t.selection_text, t.panel_selected, 4.5f);
	String[7] labels = {
		"Rest item",
		"Hover item",
		"Pressed item",
		"Focused item",
		"Selected item",
		"Selected+F",
		"Disabled item",
	};
	ui::ControlState[7] states = {
		ui::ControlState.NORMAL,
		ui::ControlState.HOVER,
		ui::ControlState.PRESSED,
		ui::ControlState.FOCUSED,
		ui::ControlState.SELECTED,
		ui::ControlState.SELECTED,
		ui::ControlState.DISABLED,
	};
	bool[7] focused = { false, false, false, false, false, true, false };
	for (int i = 0; i < 7; i++)
	{
		Rect row       = ui::menu_list_row_rect(panel, i, (float)ui::px(4), (float)ui::px(23), 2.0f);
		Vec2 label_pos = { row.x + (float)ui::px(10), row.y + (float)ui::px(5) };
		ui::menu_item_draw(
			font,
			row,
			label_pos,
			row.width - (float)ui::px(20),
			labels[i],
			(float)ui::tpx(10),
			states[i],
			style,
			focused[i]
		);
	}
}

fn void component_showcase_chooser(RLFont font, Rect panel)
{
	Theme* t              = theme::current();
	ui::PanelStyle pstyle = ui::panel_style_for(skin::SurfaceId.PANEL);
	pstyle.shadow_enabled = false;
	ui::panel_draw(panel, pstyle);
	float pad = (float)ui::px(4);
	Rect viewport = {
		.x = panel.x + pad,
		.y = panel.y + pad,
		.width = panel.width - pad * 2.0f,
		.height = (float)ui::px(22) * 3.0f,
	};
	ui::OverlayList list = ui::overlay_list(viewport, (float)ui::px(22), 5, 3);
	list.selected = 1;
	list.scroll = 1;
	ui::ListRowStyle style = ui::list_row_style();
	for (int slot = 0; slot < list.visible_count(); slot++)
	{
		int index              = list.scroll + slot;
		Rect row               = list.row_rect(slot, 2.0f);
		ui::ControlState state = ui::list_row_state(index == list.selected, false, false, true);
		@pool()
		{
			String label = string::format(tmem, "Chooser item %d", (long)index);
			ui::list_row_draw(font, row, label, "", (float)ui::tpx(10), state, style);
		};
	}
	Rect track = {
		.x = panel.x + panel.width - (float)ui::px(5),
		.y = viewport.y,
		.width = (float)ui::px(3),
		.height = viewport.height,
	};
	list.draw_scrollbar(track, t.editor_scrollbar, t.panel_dim, t.panel_text);
}

fn void component_showcase_state_box(RLFont font, Rect box, int kind, String title, String hint)
{
	Theme* t = theme::current();
	ui::rounded_rect(box, ui::row_radius(), t.panel_bg_alt);
	ui::rounded_rect_lines(box, ui::row_radius(), 1.0f, t.separator);
	if (kind == 0)
	{
		ui::empty_state(font, box, title, hint);
	}
	else if (kind == 1)
	{
		ui::loading_state(font, box, title);
	}
	else
	{
		RLColor error = theme::ensure_contrast(t.diag_error, t.panel_bg_alt, 4.5f);
		ui::empty_state_styled(font, box, title, hint, error, t.panel_disabled);
	}
}

fn void component_showcase_scroll_clip(RLFont font, Rect area)
{
	Theme* t = theme::current();
	ui::rounded_rect(area, ui::row_radius(), t.panel_bg_alt);
	ui::rounded_rect_lines(area, ui::row_radius(), 1.0f, t.separator);
	float pad = (float)ui::px(4);
	Rect viewport = {
		.x = area.x + pad,
		.y = area.y + pad,
		.width = area.width - pad * 2.0f,
		.height = area.height - pad * 2.0f,
	};
	float row_h     = (float)ui::px(22);
	float content_h = row_h * 5.0f;
	float scroll    = ui::scroll_clamp(row_h, content_h, viewport.height);
	ui::clip_draw_push(viewport);
	ui::clip_draw_push(
		{ .x = viewport.x + 4.0f, .y = viewport.y, .width = viewport.width - 8.0f, .height = viewport.height }
	);
	ui::ListRowStyle style = ui::list_row_style();
	for (int i = 0; i < 5; i++)
	{
		Rect row = {
			.x = viewport.x + 6.0f,
			.y = viewport.y + (float)i * row_h - scroll,
			.width = viewport.width - 16.0f,
			.height = row_h,
		};
		if (row.y + row.height <= viewport.y || row.y >= viewport.y + viewport.height) continue;
		ui::ControlState state = i == 1 ? ui::ControlState.SELECTED : ui::ControlState.NORMAL;
		@pool()
		{
			String label = string::format(tmem, "Scrolled row %d", (long)i);
			ui::list_row_draw(font, row, label, "", (float)ui::tpx(10), state, style);
		};
	}
	ui::clip_draw_pop();
	ui::clip_draw_pop();
	Rect track = {
		.x = viewport.x + viewport.width - 4.0f,
		.y = viewport.y,
		.width = (float)ui::px(3),
		.height = viewport.height,
	};
	ui::draw_scrollbar(track, content_h, viewport.height, scroll, false, t.editor_scrollbar, t.panel_dim, t.panel_text);
}

fn void visual_suite_component_states_draw(RLFont font)
{
	Rect panel = visual_suite_component_panel_rect();
	Theme* t   = theme::current();
	ui::modal_scrim(ui::screen_rect());
	ui::panel_draw(panel, ui::modal_style());
	Rect header = ui::panel_header_rect(panel, 34.0f);
	ui::panel_header_surface(header, ui::modal_style());
	ui::separator_h({ .x = header.x, .y = header.y + header.height - 1.0f, .width = header.width, .height = 1.0f });
	ui::text_draw(
		font,
		"Shared components (#677)",
		header.x + 12.0f,
		header.y + 9.0f,
		(float)ui::tpx(13),
		t.header_text
	);

	float left_x  = panel.x + 20.0f;
	float left_w  = 470.0f;
	float right_x = panel.x + 510.0f;
	float right_w = 470.0f;
	float y       = panel.y + 48.0f;

	component_showcase_label(font, left_x, y, "Buttons: states + focus");
	y += 18.0f;
	component_showcase_button_grid(font, left_x, y, left_w);
	y += (float)ui::px(24) * 3.0f + 20.0f;

	component_showcase_label(font, left_x, y, "Chips: states + focus");
	y += 18.0f;
	component_showcase_chip_grid(font, left_x, y, left_w);
	y += (float)ui::px(22) * 3.0f + 20.0f;

	component_showcase_label(font, left_x, y, "List rows");
	y += 18.0f;
	component_showcase_list_rows(font, left_x, y, left_w);
	y += ((float)ui::px(22) + 6.0f) * 5.0f + 12.0f;

	component_showcase_label(font, left_x, y, "Text field");
	y += 18.0f;
	component_showcase_text_fields(font, left_x, y, left_w);

	float right_y = panel.y + 48.0f;
	component_showcase_label(font, right_x, right_y, "Menu items");
	right_y += 18.0f;
	Rect menu_panel = {
		.x = right_x,
		.y = right_y,
		.width = 220.0f,
		.height = (float)ui::px(4) * 2.0f + (float)ui::px(23) * 7.0f,
	};
	component_showcase_menu(font, menu_panel);

	component_showcase_label(font, right_x + 240.0f, right_y - 18.0f, "Chooser / overlay list");
	Rect chooser_panel = {
		.x = right_x + 240.0f,
		.y = right_y,
		.width = 230.0f,
		.height = (float)ui::px(4) * 2.0f + (float)ui::px(22) * 3.0f,
	};
	component_showcase_chooser(font, chooser_panel);
	float tooltip_y = right_y + chooser_panel.height + 12.0f;
	component_showcase_label(font, right_x + 240.0f, tooltip_y, "Tooltip placement");
	tooltip_y += 18.0f;
	Rect anchor = {
		.x = right_x + 240.0f,
		.y = tooltip_y,
		.width = 80.0f,
		.height = 22.0f,
	};
	ui::button_draw(font, anchor, "Hover me", (float)ui::tpx(10), ui::ControlState.HOVER, ui::button_style());
	RLVector2 tip_anchor = { anchor.x + 20.0f, anchor.y + 18.0f };
	Rect tip = ui::tooltip_rect_for_anchor(
		tip_anchor,
		150.0f,
		28.0f,
		panel.x + panel.width - 8.0f,
		panel.y + panel.height - 8.0f
	);
	ui::panel_draw(tip, ui::tooltip_style());
	ui::text_draw(font, "Tooltip", tip.x + 7.0f, tip.y + 7.0f, (float)ui::tpx(10), t.tooltip_text);
	Rect tip_chip = {
		.x = tip.x + tip.width - 54.0f,
		.y = tip.y + 5.0f,
		.width = 48.0f,
		.height = tip.height - 10.0f,
	};
	ui::rounded_rect(
		tip_chip,
		ui::row_radius(),
		ui::surface_overlay_fill(t.tooltip_shortcut_bg, ui::SURFACE_TOOLTIP_CHIP_ALPHA, skin::SurfaceId.PANEL)
	);
	ui::text_draw(font, "Ctrl+K", tip_chip.x + 5.0f, tip_chip.y + 4.0f, (float)ui::tpx(9), t.tooltip_shortcut_text);

	right_y = menu_panel.y + menu_panel.height + 16.0f;
	component_showcase_label(font, right_x, right_y, "Empty, loading, error views");
	right_y += 18.0f;
	float box_gap   = 10.0f;
	float box_width = (right_w - box_gap * 2.0f) / 3.0f;
	float box_h     = 82.0f;
	component_showcase_state_box(
		font,
		{ .x = right_x, .y = right_y, .width = box_width, .height = box_h },
		0,
		"No results",
		"Try another search"
	);
	component_showcase_state_box(
		font,
		{ .x = right_x + box_width + box_gap, .y = right_y, .width = box_width, .height = box_h },
		1,
		"Loading items",
		""
	);
	component_showcase_state_box(
		font,
		{ .x = right_x + (box_width + box_gap) * 2.0f, .y = right_y, .width = box_width, .height = box_h },
		2,
		"Load failed",
		"Check the source"
	);
	right_y += box_h + 18.0f;
	component_showcase_label(font, right_x, right_y, "Nested draw clip + scroll area");
	right_y += 18.0f;
	Rect scroll_area = {
		.x = right_x,
		.y = right_y,
		.width = right_w,
		.height = math::min(98.0f, panel.y + panel.height - 12.0f - right_y),
	};
	component_showcase_scroll_clip(font, scroll_area);

	float type_y = panel.y + panel.height - 92.0f;
	component_showcase_label(font, left_x, type_y, "Typography scale: micro 10 to heading 18");
	type_y += 24.0f;
	String[7] samples = { "Micro", "Caption", "Small", "Body", "Label", "Title", "Heading" };
	float[7] sizes = {
		ui::type_micro(),
		ui::type_caption(),
		ui::type_small(),
		ui::type_body(),
		ui::type_label(),
		ui::type_title(),
		ui::type_heading(),
	};
	float sample_x = left_x;
	for (int i = 0; i < 7; i++)
	{
		float sample_y = ui::text_center_y({ .y = type_y, .height = ui::type_heading() }, sizes[i]);
		ui::text_draw(font, samples[i], sample_x, sample_y, sizes[i], t.panel_text);
		sample_x += ui::measure_text(font, samples[i], sizes[i]) + ui::pxf((float)ui::SPACE_8);
	}
}