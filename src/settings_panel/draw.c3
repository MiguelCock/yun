module yun::settings_panel;

import raylib6::rl;
import std::math;
import yun::config;
import yun::input;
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
	RLVector2 mouse            = input::mouse_position();
	bool mouse_down            = input::mouse_button_down(rl::RLMouseButton.LEFT);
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

	ui::HeaderIconLayout title_layout = ui::header_icon_layout(
		sidebar,
		(float)ui::px(PADDING),
		(float)ui::px(12),
		icons::icon_size(20),
		(float)ui::px(8)
	);
	icons::draw(icons::IconKind.SETTINGS, title_layout.icon, t.header_text);
	ui::text_draw(font, "Settings", title_layout.title.x, title_layout.title.y, (float)ui::tpx(22), t.header_text);

	for (int i = 0; i < (int)settings::SettingPage.COUNT; i++)
	{
		Rect pr                = self.page_rect(i);
		bool active            = i == (int)self.page;
		ui::ControlState state = ui::control_state_full(pr, mouse, mouse_down, true, false, active, false);
		ui::ButtonStyle button = nav_button_style(active);
		RLColor text_color     = ui::button_text_color(state, button);
		ui::button_surface(pr, state, button);
		float icon_size = icons::icon_size(18);
		icons::draw(
			page_icon((settings::SettingPage)i),
			{
				.x = pr.x + (float)ui::px(6),
				.y = pr.y + (pr.height - icon_size) * 0.5f,
				.width = icon_size,
				.height = icon_size,
			},
			text_color
		);
		ui::text_draw(
			font,
			settings::page_label((settings::SettingPage)i),
			pr.x + (float)ui::px(6) + icon_size + (float)ui::px(6),
			pr.y + (float)ui::px(5),
			(float)ui::tpx(18),
			text_color
		);
	}

	Rect global_scope           = self.scope_rect(false);
	Rect project_scope          = self.scope_rect(true);
	bool project_enabled        = project_open;
	bool global_active          = self.scope == settings::SettingLayer.GLOBAL;
	bool project_active         = self.scope == settings::SettingLayer.PROJECT;
	ui::ButtonStyle scope_style = ui::button_style();
	ui::ControlState global_state = ui::control_state_full(
		global_scope,
		mouse,
		mouse_down,
		true,
		false,
		global_active,
		false
	);
	ui::ControlState project_state = ui::control_state_full(
		project_scope,
		mouse,
		mouse_down,
		project_enabled,
		false,
		project_active,
		false
	);
	ui::button_surface(global_scope, global_state, scope_style);
	ui::button_surface(project_scope, project_state, scope_style);
	ui::text_draw(
		font,
		"Global",
		global_scope.x + (float)ui::px(12),
		global_scope.y + (float)ui::px(6),
		(float)ui::tpx(16),
		ui::button_text_color(global_state, scope_style)
	);
	ui::text_draw(
		font,
		"Project",
		project_scope.x + (float)ui::px(12),
		project_scope.y + (float)ui::px(6),
		(float)ui::tpx(16),
		ui::button_text_color(project_state, scope_style)
	);

	Rect field               = self.field_rect();
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = (float)ui::px(8);
	style.padding_y = (float)ui::px(8);
	ui::TextFieldView view = {
		.text = self.query_view(),
		.placeholder = "Search settings and commands",
		.caret = (usz)self.query_len,
		.scroll = 0.0f,
		.active = true,
	};
	ui::text_field_draw(font, field, view, (float)ui::tpx(20), ui::ControlState.FOCUSED, style);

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
		float top     = self.list_top();
		float limit   = self.list_limit();
		int hover_row = self.row_at(mouse);
		bool clipped  = limit > top;
		if (clipped) rl::begin_scissor_mode((int)panel.x, (int)top, (int)panel.width, (int)(limit - top));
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
					Rect row_rect = {
						.x = panel.x + 2.0f,
						.y = y,
						.width = panel.width - 4.0f,
						.height = row_height,
					};
					ui::ControlState row_state = row_control_state(selected, index == hover_row, mouse_down);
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
							y + (float)ui::px(9),
							(float)ui::tpx(20),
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
								y + (float)ui::px(9),
								(float)ui::tpx(20),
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
		if (clipped) rl::end_scissor_mode();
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
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.COMMAND)
		{
			ui::text_draw(
				font,
				"Arrows: navigate   Enter: capture   Del: unbind   Backspace: reset",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.ACTION)
		{
			ui::text_draw(
				font,
				"Enter: reset all keybindings in this scope",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
		else if (row.kind == RowKind.SKIN)
		{
			ui::text_draw(
				font,
				"Enter: edit/cycle   Del: clear   Tab: scope   Arrows: navigate",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
		else
		{
			ui::text_draw(
				font,
				"Enter: reset this page to defaults",
				panel.x + (float)ui::px(PADDING),
				footer.y + (float)ui::px(10),
				(float)ui::tpx(18),
				t.panel_dim
			);
		}
	}
	ui::text_draw(
		font,
		self.capturing ? "Press a chord   Esc: cancel" : "Enter: activate   Tab: scope   Esc: close",
		panel.x + (float)ui::px(PADDING),
		footer.y + (float)ui::px(34),
		(float)ui::tpx(15),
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
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(popup, style);
	float pad                  = (float)ui::px(DROPDOWN_PADDING);
	float row_h                = self.dropdown_row_height();
	int visible                = self.dropdown_visible(count);
	RLVector2 mouse            = input::mouse_position();
	int hover                  = self.dropdown_row_at(mouse, popup, count);
	ui::ListRowStyle row_style = ui::list_row_style();
	rl::begin_scissor_mode(
		(int)(popup.x + 2.0f),
		(int)(popup.y + pad),
		(int)(popup.width - 4.0f),
		(int)((float)visible * row_h)
	);
	for (int slot = 0; slot < visible; slot++)
	{
		int index = self.dropdown_scroll + slot;
		if (index < 0 || index >= count) break;
		Rect row = {
			.x = popup.x + 3.0f,
			.y = popup.y + pad + (float)slot * row_h,
			.width = popup.width - 6.0f,
			.height = row_h,
		};
		bool selected          = index == self.dropdown_selected;
		bool hovered           = index == hover && !selected;
		ui::ControlState state = ui::control_state_from({ .hovered = hovered, .pressed = false, .selected = selected });
		RLColor fill           = ui::list_row_fill(state, row_style);
		if (fill[3] != 0) ui::row(row, fill);
		RLColor text_color = theme::ensure_contrast(
			selected ? t.selection_text : t.list_text,
			selected ? t.panel_selected : t.panel_bg_alt,
			4.5f
		);
		float x         = row.x + (float)ui::px(10);
		float text_size = (float)ui::tpx(17);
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
			row.x + row.width - x - (float)ui::px(10),
			text_color
		);
	}
	rl::end_scissor_mode();
	if (count > visible)
	{
		Rect track = {
			.x = popup.x + popup.width - (float)ui::px(5),
			.y = popup.y + pad,
			.width = (float)ui::px(3),
			.height = (float)visible * row_h,
		};
		ui::draw_scrollbar(
			track,
			(float)count * row_h,
			(float)visible * row_h,
			(float)self.dropdown_scroll * row_h,
			false,
			t.editor_scrollbar,
			t.panel_dim,
			t.panel_text
		);
	}
}