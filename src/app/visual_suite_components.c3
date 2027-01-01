module yun;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;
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

fn void component_showcase_button_row(
	RLFont font,
	float x,
	float y,
	float total_width,
	String[4] labels,
	ui::ControlState[4] states
)
{
	float gap             = (float)ui::px(6);
	float width           = (total_width - gap * 3.0f) / 4.0f;
	ui::ButtonStyle style = ui::button_style();
	for (int i = 0; i < 4; i++)
	{
		Rect r = { .x = x + (float)i * (width + gap), .y = y, .width = width, .height = (float)ui::px(26) };
		ui::button_draw(font, r, labels[i], (float)ui::tpx(11), states[i], style);
	}
}

fn void component_showcase_menu(RLFont font, Rect panel)
{
	Theme* t              = theme::current();
	ui::PanelStyle pstyle = ui::panel_style_for(skin::SurfaceId.MENU);
	pstyle.shadow_enabled = false;
	ui::panel_draw(panel, pstyle);
	ui::MenuItemStyle style = ui::menu_item_style();
	style.selected_fill = ui::surface_overlay_fill(t.panel_selected, ui::SURFACE_SELECTED_ALPHA, skin::SurfaceId.MENU);
	style.selected_text = theme::ensure_contrast(t.selection_text, t.panel_selected, 4.5f);
	String[4] labels = { "Rest item", "Hover item", "Selected item", "Disabled item" };
	ui::ControlState[4] states = {
		ui::ControlState.NORMAL,
		ui::ControlState.HOVER,
		ui::ControlState.SELECTED,
		ui::ControlState.DISABLED,
	};
	for (int i = 0; i < 4; i++)
	{
		Rect row       = ui::menu_list_row_rect(panel, i, (float)ui::px(4), (float)ui::px(24), 2.0f);
		Vec2 label_pos = { row.x + (float)ui::px(10), row.y + (float)ui::px(5) };
		ui::menu_item_draw(
			font,
			row,
			label_pos,
			row.width - (float)ui::px(20),
			labels[i],
			(float)ui::tpx(11),
			states[i],
			style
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
		.height = (float)ui::px(24) * 3.0f,
	};
	ui::OverlayList list = ui::overlay_list(viewport, (float)ui::px(24), 5, 3);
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
			ui::list_row_draw(font, row, label, "", (float)ui::tpx(11), state, style);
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

fn void component_showcase_state_box(RLFont font, Rect box, ui::StateViewKind kind, String title, String hint)
{
	ui::rounded_rect(box, ui::row_radius(), theme::current().panel_bg_alt);
	ui::rounded_rect_lines(box, ui::row_radius(), 1.0f, theme::current().separator);
	ui::state_view_draw(font, box, kind, title, hint, 0.0);
}

fn void component_showcase_dialog(RLFont font, Rect area)
{
	Theme* t                = theme::current();
	ui::DialogLayout dialog = ui::dialog_layout(area, 300.0f, 78.0f, 4.0f, 24.0f, 22.0f);
	ui::PanelStyle style    = ui::modal_style();
	style.shadow_enabled = false;
	ui::panel_draw(dialog.panel, style);
	ui::separator_h(
		{
			.x = dialog.header.x + 1.0f,
			.y = dialog.header.y + dialog.header.height - 1.0f,
			.width = math::max(0.0f, dialog.header.width - 2.0f),
			.height = 1.0f,
		}
	);
	ui::separator_h(
		{
			.x = dialog.footer.x + 1.0f,
			.y = dialog.footer.y,
			.width = math::max(0.0f, dialog.footer.width - 2.0f),
			.height = 1.0f,
		}
	);
	ui::text_draw(
		font,
		"Dialog title",
		dialog.header.x + 8.0f,
		dialog.header.y + 5.0f,
		(float)ui::tpx(11),
		t.header_text
	);
	ui::text_draw(
		font,
		"Dialog body content",
		dialog.body.x + 8.0f,
		dialog.body.y + 5.0f,
		(float)ui::tpx(11),
		t.panel_text
	);
	Rect cancel = {
		.x = dialog.footer.x + dialog.footer.width - 132.0f,
		.y = dialog.footer.y + 2.0f,
		.width = 58.0f,
		.height = 18.0f
	};
	Rect confirm           = { .x = cancel.x + 64.0f, .y = cancel.y, .width = 60.0f, .height = 18.0f };
	ui::ButtonStyle button = ui::button_style();
	ui::button_draw(font, cancel, "Cancel", (float)ui::tpx(10), ui::ControlState.NORMAL, button);
	ui::button_draw(font, confirm, "Confirm", (float)ui::tpx(10), ui::ControlState.SELECTED, button);
}

fn void component_showcase_scroll_area(RLFont font, Rect area)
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
	float row_h           = (float)ui::px(22);
	ui::ScrollArea scroll = ui::scroll_area(viewport, row_h * 5.0f, row_h, row_h);
	scroll.clamp();
	ui::clip_draw_push(viewport);
	ui::ListRowStyle style = ui::list_row_style();
	for (int i = 0; i < 5; i++)
	{
		Rect row = {
			.x = viewport.x + 2.0f,
			.y = viewport.y + (float)i * row_h - scroll.scroll,
			.width = viewport.width - 12.0f,
			.height = row_h,
		};
		if (row.y + row.height <= viewport.y || row.y >= viewport.y + viewport.height) continue;
		ui::ControlState state = i == 2 ? ui::ControlState.SELECTED : ui::ControlState.NORMAL;
		@pool()
		{
			String label = string::format(tmem, "Scrolled row %d", (long)i);
			ui::list_row_draw(font, row, label, "", (float)ui::tpx(11), state, style);
		};
	}
	ui::clip_draw_pop();
	Rect track = {
		.x = viewport.x + viewport.width - 4.0f,
		.y = viewport.y,
		.width = (float)ui::px(3),
		.height = viewport.height,
	};
	ui::draw_scrollbar(
		track,
		scroll.content,
		viewport.height,
		scroll.scroll,
		false,
		t.editor_scrollbar,
		t.panel_dim,
		t.panel_text
	);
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

	component_showcase_label(font, left_x, y, "Buttons");
	y += 18.0f;
	component_showcase_button_row(
		font,
		left_x,
		y,
		left_w,
		{ "Rest", "Hover", "Pressed", "Focused" },
		{
			ui::ControlState.NORMAL,
			ui::ControlState.HOVER,
			ui::ControlState.PRESSED,
			ui::ControlState.FOCUSED,
		}
	);
	y += 32.0f;
	component_showcase_button_row(
		font,
		left_x,
		y,
		left_w,
		{ "Selected", "Disabled", "Error", "Loading" },
		{
			ui::ControlState.SELECTED,
			ui::ControlState.DISABLED,
			ui::ControlState.ERROR,
			ui::ControlState.LOADING,
		}
	);
	y += 42.0f;

	component_showcase_label(font, left_x, y, "Icon buttons, chips, toggles");
	y += 18.0f;
	ui::ButtonStyle button = ui::button_style();
	ui::ControlState[4] icon_states = {
		ui::ControlState.NORMAL,
		ui::ControlState.HOVER,
		ui::ControlState.FOCUSED,
		ui::ControlState.DISABLED,
	};
	String[4] glyphs = { "+", "x", "?", "!" };
	for (int i = 0; i < 4; i++)
	{
		Rect icon = {
			.x = left_x + (float)i * 38.0f,
			.y = y,
			.width = (float)ui::px(28),
			.height = (float)ui::px(24),
		};
		ui::icon_button_draw_glyph(
			font,
			icon,
			glyphs[i],
			(float)ui::tpx(12),
			ui::component_static_state(icon_states[i]),
			button
		);
	}
	ui::ChipStyle chip = ui::chip_style();
	ui::ControlState[3] chip_states = {
		ui::ControlState.NORMAL,
		ui::ControlState.TOGGLED,
		ui::ControlState.DISABLED,
	};
	String[3] chip_labels = { "Rest", "Toggled", "Disabled" };
	for (int i = 0; i < 3; i++)
	{
		Rect c = {
			.x = left_x + 180.0f + (float)i * 98.0f,
			.y = y,
			.width = 90.0f,
			.height = (float)ui::px(24),
		};
		ui::chip_draw(font, c, chip_labels[i], (float)ui::tpx(11), chip_states[i], chip);
	}
	y += 34.0f;
	ui::ToggleStyle toggle = ui::toggle_style();
	bool[4] toggle_on      = { false, true, true, true };
	ui::ControlState[4] toggle_states = {
		ui::ControlState.NORMAL,
		ui::ControlState.NORMAL,
		ui::ControlState.FOCUSED,
		ui::ControlState.DISABLED,
	};
	String[4] toggle_labels = { "Off", "On", "Focus", "Disabled" };
	for (int i = 0; i < 4; i++)
	{
		Rect toggle_bounds = {
			.x = left_x + (float)i * 110.0f,
			.y = y,
			.width = (float)ui::px(34),
			.height = (float)ui::px(22),
		};
		ui::toggle_draw(toggle_bounds, toggle_on[i], ui::component_static_state(toggle_states[i]), toggle);
		ui::text_draw(
			font,
			toggle_labels[i],
			toggle_bounds.x + (float)ui::px(38),
			y + 3.0f,
			(float)ui::tpx(11),
			t.panel_dim
		);
	}
	y += 34.0f;

	component_showcase_label(font, left_x, y, "Tabs");
	y += 18.0f;
	Rect tab_bounds               = { .x = left_x, .y = y, .width = left_w, .height = (float)ui::px(26) };
	ui::ComponentStyle tabs_style = ui::tab_style();
	String[3] tab_labels          = { "Selected", "Rest", "Disabled" };
	ui::ControlState[3] tab_states = {
		ui::ControlState.SELECTED,
		ui::ControlState.NORMAL,
		ui::ControlState.DISABLED,
	};
	for (int i = 0; i < 3; i++)
	{
		Rect tab                 = ui::tab_rect(tab_bounds, i, 3, (float)ui::px(6));
		ui::ComponentState state = ui::component_static_state(tab_states[i]);
		if (i == 0) state.focused = true;
		ui::tab_draw(font, tab, tab_labels[i], (float)ui::tpx(11), state, tabs_style);
	}
	y += 38.0f;

	component_showcase_label(font, left_x, y, "List rows");
	y += 18.0f;
	ui::ListRowStyle row_style = ui::list_row_style();
	String[4] row_labels       = { "Rest row", "Hover row", "Selected row", "Disabled row" };
	String[4] row_meta         = { "0", "1", "2", "3" };
	ui::ControlState[4] row_states = {
		ui::ControlState.NORMAL,
		ui::ControlState.HOVER,
		ui::ControlState.FOCUSED,
		ui::ControlState.DISABLED,
	};
	for (int i = 0; i < 4; i++)
	{
		Rect row = {
			.x = left_x + (float)(i % 2) * 239.0f,
			.y = y + (float)(i / 2) * 28.0f,
			.width = 231.0f,
			.height = (float)ui::px(24),
		};
		ui::list_row_draw(font, row, row_labels[i], row_meta[i], (float)ui::tpx(11), row_states[i], row_style);
	}
	y += 62.0f;

	component_showcase_label(font, left_x, y, "Text field selection");
	y += 18.0f;
	Rect field                     = { .x = left_x, .y = y, .width = left_w, .height = (float)ui::px(32) };
	ui::TextFieldStyle field_style = ui::text_field_style();
	ui::TextFieldView view = {
		.text = "selectable field text",
		.placeholder = "Placeholder",
		.caret = 10,
		.scroll = 0.0f,
		.active = true,
		.sel_anchor = 0,
		.sel_cursor = 10,
	};
	ui::text_field_draw(font, field, view, (float)ui::tpx(13), ui::ControlState.FOCUSED, field_style);

	float right_y = panel.y + 48.0f;
	component_showcase_label(font, right_x, right_y, "Menu items");
	right_y += 18.0f;
	Rect menu_panel = {
		.x = right_x,
		.y = right_y,
		.width = 220.0f,
		.height = (float)ui::px(4) * 2.0f + (float)ui::px(24) * 4.0f
	};
	component_showcase_menu(font, menu_panel);
	component_showcase_label(font, right_x + 240.0f, right_y - 18.0f, "Chooser / overlay list");
	Rect chooser_panel = {
		.x = right_x + 240.0f,
		.y = right_y,
		.width = 230.0f,
		.height = (float)ui::px(4) * 2.0f + (float)ui::px(24) * 3.0f,
	};
	component_showcase_chooser(font, chooser_panel);
	right_y += 116.0f;

	component_showcase_label(font, right_x, right_y, "Empty, loading, error views");
	right_y += 18.0f;
	float box_gap   = 10.0f;
	float box_width = (right_w - box_gap * 2.0f) / 3.0f;
	Rect empty_box  = { .x = right_x, .y = right_y, .width = box_width, .height = 98.0f };
	Rect load_box = {
		.x = right_x + box_width + box_gap,
		.y = right_y,
		.width = box_width,
		.height = 98.0f,
	};
	Rect error_box = {
		.x = right_x + (box_width + box_gap) * 2.0f,
		.y = right_y,
		.width = box_width,
		.height = 98.0f,
	};
	component_showcase_state_box(font, empty_box, ui::StateViewKind.EMPTY, "No results", "Try another search");
	component_showcase_state_box(font, load_box, ui::StateViewKind.LOADING, "Loading items", "Please wait");
	component_showcase_state_box(font, error_box, ui::StateViewKind.ERROR, "Load failed", "Check the source");
	right_y += 126.0f;

	component_showcase_label(font, right_x, right_y, "Tooltip placement");
	right_y += 20.0f;
	Rect anchor = { .x = right_x + 160.0f, .y = right_y, .width = 80.0f, .height = 22.0f };
	ui::button_draw(font, anchor, "Hover me", (float)ui::tpx(11), ui::ControlState.HOVER, button);
	RLVector2 tip_anchor = { anchor.x + 20.0f, anchor.y + 18.0f };
	Rect tip = ui::tooltip_rect_for_anchor(
		tip_anchor,
		250.0f,
		30.0f,
		panel.x + panel.width - 8.0f,
		panel.y + panel.height - 8.0f
	);
	ui::panel_draw(tip, ui::tooltip_style());
	ui::text_draw(font, "Tooltip style and placement", tip.x + 8.0f, tip.y + 8.0f, (float)ui::tpx(11), t.tooltip_text);
	Rect tip_chip = {
		.x = tip.x + tip.width - 62.0f,
		.y = tip.y + 5.0f,
		.width = 54.0f,
		.height = tip.height - 10.0f,
	};
	ui::rounded_rect(
		tip_chip,
		ui::row_radius(),
		ui::surface_overlay_fill(t.tooltip_shortcut_bg, ui::SURFACE_TOOLTIP_CHIP_ALPHA, skin::SurfaceId.PANEL)
	);
	ui::text_draw(font, "Ctrl+K", tip_chip.x + 7.0f, tip_chip.y + 4.0f, (float)ui::tpx(10), t.tooltip_shortcut_text);

	float bottom_y = panel.y + 488.0f;
	component_showcase_label(font, left_x, bottom_y, "Dialog primitive");
	component_showcase_label(font, right_x, bottom_y, "Scroll area clipping");
	Rect dialog_area = { .x = left_x, .y = bottom_y + 18.0f, .width = left_w, .height = 86.0f };
	component_showcase_dialog(font, dialog_area);
	Rect scroll_area = { .x = right_x, .y = bottom_y + 18.0f, .width = right_w, .height = 86.0f };
	component_showcase_scroll_area(font, scroll_area);
}