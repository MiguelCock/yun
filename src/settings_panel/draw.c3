module yun::settings_panel;

import raylib6::rl;
import std::math;
import yun::config;
import yun::keymap;
import yun::settings;
import yun::icons;
import yun::theme;
import yun::ui;

fn void Panel.draw(&self, RLFont font, bool project_open, keymap::Keymap* keymap, config::Config* config)
{
	if (!self.open) return;

	Rect outer                 = self.outer_rect();
	Rect panel                 = self.panel_rect();
	Rect sidebar               = self.sidebar_rect();
	Theme* t                   = theme::current();
	bool mouse_down            = ui::interaction_pointer_down(rl::RLMouseButton.LEFT);
	ui::PanelStyle modal_style = ui::modal_style();
	ui::panel_draw_with_sidebar(outer, sidebar, modal_style);
	float border_inset = ui::panel_border_inset();
	ui::separator_v(
		{
			.x = sidebar.x + sidebar.width,
			.y = sidebar.y + border_inset,
			.width = 1.0f,
			.height = math::max(0.0f, sidebar.height - border_inset * 2.0f),
		}
	);

	float title_size = ui::type_heading();
	ui::HeaderIconLayout title_layout = ui::header_icon_layout(
		sidebar,
		(float)ui::px(PADDING),
		(float)ui::px(12),
		icons::icon_size(ui::ICON_ACTION),
		(float)ui::px(ui::SPACE_8)
	);
	icons::draw(icons::IconKind.SETTINGS, title_layout.icon, t.header_text);
	ui::text_draw(
		font,
		"Settings",
		title_layout.title.x,
		ui::text_center_y(title_layout.icon, title_size),
		title_size,
		t.header_text
	);

	for (int i = 0; i < (int)settings::SettingPage.COUNT; i++)
	{
		Rect pr                = self.page_rect(i);
		bool active            = i == (int)self.page;
		ui::ControlState state = panel_button_state(self.page_widget(i), true, active);
		ui::ButtonStyle button = nav_button_style(active);
		RLColor text_color     = ui::button_text_color(state, button);
		ui::button_surface(pr, state, button);
		float icon_size  = icons::icon_size(ui::ICON_BODY);
		float label_size = ui::type_body();
		float icon_x     = pr.x + (float)ui::px(ui::SPACE_8);
		icons::draw(
			page_icon((settings::SettingPage)i),
			{
				.x = icon_x,
				.y = pr.y + (pr.height - icon_size) * 0.5f,
				.width = icon_size,
				.height = icon_size,
			},
			text_color
		);
		ui::text_draw(
			font,
			settings::page_label((settings::SettingPage)i),
			icon_x + icon_size + (float)ui::px(ui::SPACE_8),
			ui::text_center_y(pr, label_size),
			label_size,
			text_color
		);
	}

	Rect global_scope              = self.scope_rect(false);
	Rect project_scope             = self.scope_rect(true);
	bool project_enabled           = project_open;
	bool global_active             = self.scope == settings::SettingLayer.GLOBAL;
	bool project_active            = self.scope == settings::SettingLayer.PROJECT;
	ui::ButtonStyle scope_style    = ui::button_style();
	ui::ControlState global_state  = panel_button_state(self.scope_widget(false), true, global_active);
	ui::ControlState project_state = panel_button_state(self.scope_widget(true), project_enabled, project_active);
	ui::button_surface(global_scope, global_state, scope_style);
	ui::button_surface(project_scope, project_state, scope_style);
	float scope_size = ui::type_body();
	ui::text_draw(
		font,
		"Global",
		global_scope.x + (float)ui::px(ui::SPACE_12),
		ui::text_center_y(global_scope, scope_size),
		scope_size,
		ui::button_text_color(global_state, scope_style)
	);
	ui::text_draw(
		font,
		"Project",
		project_scope.x + (float)ui::px(ui::SPACE_12),
		ui::text_center_y(project_scope, scope_size),
		scope_size,
		ui::button_text_color(project_state, scope_style)
	);

	Rect field               = self.field_rect();
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = (float)ui::px(ui::SPACE_10);
	style.padding_y = (float)ui::px(ui::SPACE_10);
	ui::TextFieldView view = {
		.text = self.query_view(),
		.placeholder = "Search settings and commands",
		.caret = (usz)self.query_len,
		.scroll = 0.0f,
		.active = true,
	};
	ui::text_field_draw(font, field, view, ui::type_label(), ui::ControlState.FOCUSED, style);

	if (self.page == settings::SettingPage.KEYS)
	{
		self.draw_key_filters(font);
		self.draw_key_grid(font, keymap, config);
	}
	else if (self.page == settings::SettingPage.SKIN)
	{
		self.draw_skin_page(font, config);
	}
	else
	{
		Rect clip    = self.list_bounds();
		float top    = clip.y;
		float limit  = top + clip.height;
		bool clipped = clip.height > 0.0f;
		if (clipped) ui::clip_draw_push(clip);
		for (int index = 0; index < (int)self.rows.len(); index++)
		{
			Row row          = self.rows[index];
			float row_height = row_view_height(row.kind);
			float y          = top + row.grid_y - self.scroll_px;
			if (y + row_height >= top && y <= limit)
			{
				if (row.kind == RowKind.HEADER)
				{
					Rect header = { .x = panel.x, .y = y, .width = panel.width, .height = row_height };
					draw_section_header(font, header, row.section, page_icon(row.page), true);
				}
				else
				{
					bool selected = index == self.selected;
					bool hovered  = ui::interaction_is_hovered(self.row_widget(index));
					Rect row_rect = {
						.x = panel.x + 2.0f,
						.y = y,
						.width = panel.width - 4.0f,
						.height = row_height,
					};
					ui::ControlState row_state = row_control_state(selected, hovered, mouse_down);
					draw_row_fill(row_rect, row_state);
					if (row.kind == RowKind.SETTING)
					{
						self.draw_setting_row(font, panel, row, selected, row_state, y, config);
					}
					else if (row.kind == RowKind.COMMAND)
					{
						self.draw_command_row(font, panel, row, selected, row_state, y, keymap, config);
					}
					else if (row.kind == RowKind.ACTION)
					{
						RLColor action_color = settings_row_color(
							row_state,
							selected ? t.selection_text : t.control_text,
							4.5f
						);
						ui::text_draw(
							font,
							"Reset all keybindings (scope)",
							panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
							ui::text_center_y({ .y = y, .height = row_height }, ui::type_body()),
							ui::type_body(),
							action_color
						);
					}
					else
					{
						@pool()
						{
							String label = string::format(tmem, "Reset %s to defaults", row.section);
							RLColor action_color = settings_row_color(
								row_state,
								selected ? t.selection_text : t.control_text,
								4.5f
							);
							ui::text_draw(
								font,
								label,
								panel.x + (float)ui::px(PADDING) + (float)ui::px(4),
								ui::text_center_y({ .y = y, .height = row_height }, ui::type_body()),
								ui::type_body(),
								action_color
							);
						};
					}
				}
			}
			if (row.section_end)
			{
				float line_y = top + row.divider_y - self.scroll_px;
				if (line_y >= top && line_y <= limit) draw_section_divider(panel, line_y);
			}
		}
		if (clipped) ui::clip_draw_pop();
	}
	self.draw_list_scrollbar(panel);

	Rect footer = ui::footer_rect(panel, (float)ui::px(FOOTER_HEIGHT));
	ui::separator_h(
		{
			.x = footer.x,
			.y = footer.y,
			.width = footer.width,
			.height = 1.0f,
		}
	);
	int index = self.selected_row();
	if (index >= 0)
	{
		Row row = self.rows[index];
		if (row.kind == RowKind.SETTING)
		{
			ui::text_draw(
				font,
				"Enter: edit/toggle   Del: reset   Tab: scope",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(ui::SPACE_10),
				ui::type_small(),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.COMMAND)
		{
			ui::text_draw(
				font,
				"Arrows: navigate   Enter: capture   Del: unbind   Backspace: reset",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(ui::SPACE_10),
				ui::type_small(),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.ACTION)
		{
			ui::text_draw(
				font,
				"Enter: reset all keybindings in this scope",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(ui::SPACE_10),
				ui::type_small(),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.SKIN)
		{
			ui::text_draw(
				font,
				"Enter: edit/cycle   Del: clear   Tab: scope   Arrows: navigate",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(ui::SPACE_10),
				ui::type_small(),
				t.panel_dim
			);
		}
		else
		{
			ui::text_draw(
				font,
				"Enter: reset this page to defaults",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(ui::SPACE_10),
				ui::type_small(),
				t.panel_dim
			);
		}
	}
	ui::text_draw(
		font,
		self.capturing ? "Press a chord   Esc: cancel" : "Enter: activate   Tab: scope   Esc: close",
		panel.x + (float)ui::px(PADDING),
		footer.y + (float)ui::px(34),
		ui::type_caption(),
		t.panel_dim
	);
	self.image_picker.draw();
	self.draw_dropdown(font, config);
}


fn void Panel.draw_dropdown(&self, RLFont font, config::Config* config)
{
	if (!self.dropdown_open) return;
	String[] options = settings::setting_options(self.dropdown_id);
	int count        = (int)options.len;
	if (count == 0) return;
	self.dropdown_clamp(count);
	Rect popup           = self.dropdown_popup_rect(count);
	ui::OverlayList list = self.dropdown_overlay_list(popup, count);
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(popup, style);
	float pad                  = (float)ui::px(DROPDOWN_PADDING);
	float row_h                = self.dropdown_row_height();
	int visible                = list.visible_count();
	ui::ListRowStyle row_style = ui::list_row_style();
	ui::clip_draw_push(list.viewport);
	for (int slot = 0; slot < visible; slot++)
	{
		int index = self.dropdown_scroll + slot;
		if (index < 0 || index >= count) break;
		Rect row               = list.row_rect(slot, 3.0f);
		bool selected          = index == self.dropdown_selected;
		bool hovered           = ui::interaction_is_hovered(self.dropdown_row_widget(index)) && !selected;
		ui::ControlState state = ui::control_state_from({ .hovered = hovered, .pressed = false, .selected = selected });
		RLColor fill           = ui::list_row_fill(state, row_style);
		if (fill[3] != 0) ui::row(row, fill);
		RLColor text_color = theme::ensure_contrast(
			selected ? t.selection_text : t.list_text,
			selected ? t.panel_selected : t.panel_bg_alt,
			4.5f
		);
		float x         = row.x + (float)ui::px(ui::SPACE_10);
		float text_size = ui::type_body();
		if (self.dropdown_id == settings::SettingId.APP_THEME)
		{
			int ti = theme::index_of(options[(sz)index]);
			if (ti >= 0)
			{
				float sw  = (float)ui::px(9);
				float gap = (float)ui::px(3);
				float sy  = row.y + (row_h - sw) * 0.5f;
				ui::rounded_rect(
					{ .x = x, .y = sy, .width = sw, .height = sw },
					(float)ui::px(2),
					theme::preview_bg(ti)
				);
				ui::rounded_rect(
					{ .x = x + sw + gap, .y = sy, .width = sw, .height = sw },
					(float)ui::px(2),
					theme::preview_surface(ti)
				);
				ui::rounded_rect(
					{ .x = x + (sw + gap) * 2.0f, .y = sy, .width = sw, .height = sw },
					(float)ui::px(2),
					theme::preview_accent(ti)
				);
				x += sw * 3.0f + gap * 2.0f + (float)ui::px(10);
			}
		}
		String label = dropdown_option_label(self.dropdown_id, options[(sz)index]);
		ui::text_draw_elided(
			font,
			label,
			x,
			row.y + (row_h - text_size) * 0.5f,
			text_size,
			row.x + row.width - x - (float)ui::px(ui::SPACE_10),
			text_color
		);
	}
	ui::clip_draw_pop();
	if (count > visible)
	{
		Rect track = {
			.x = popup.x + popup.width - (float)ui::px(5),
			.y = popup.y + pad,
			.width = (float)ui::px(3),
			.height = (float)visible * row_h,
		};
		list.draw_scrollbar(track, t.editor_scrollbar, t.panel_dim, t.panel_text);
	}
}