module yun::settings_panel;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::config;
import yun::image_picker;
import yun::input;
import yun::keymap;
import yun::notify;
import yun::settings;
import yun::skin;
import yun::ui;

fn void Panel.update(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	if (!self.open) return;
	self.consumed = false;
	self.set_sources(keymap, config);
	if (self.page == settings::SettingPage.KEYS)
	{
		int columns = self.grid_columns();
		if (columns != self.key_columns)
		{
			self.layout_keys(columns);
			self.clamp_scroll();
		}
	}
	else
	{
		self.clamp_scroll_bounds();
	}

	if (!project_open && self.scope == settings::SettingLayer.PROJECT) self.scope = settings::SettingLayer.GLOBAL;

	if (self.dropdown_open)
	{
		self.consumed = true;
		self.update_dropdown(keymap, config, project_open, project_root);
		return;
	}

	if (self.image_picker.open)
	{
		image_picker::PickerAction action = self.image_picker.update();
		self.consumed = true;
		if (action == image_picker::PickerAction.SELECTED)
		{
			self.accept_image_picker(config, project_open, project_root, notifier);
		}
		return;
	}

	if (self.capturing)
	{
		self.consumed = true;
		keymap::Chord chord;
		int captured = keymap::capture_chord(&chord);
		while (rl::get_char_pressed() != 0)
		{
		}
		if (captured < 0)
		{
			self.capturing = false;
		}
		else if (captured > 0)
		{
			self.capturing = false;
			self.apply_capture(keymap, config, chord, project_open, project_root, notifier);
		}
		return;
	}

	if (self.skin_editing)
	{
		self.consumed = true;
		if (rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
		{
			self.skin_editing = false;
			return;
		}
		bool ctrl  = ctrl_down();
		bool paste = (ctrl && rl::is_key_pressed(
			rl::RLKeyboardKey.V
		)) || (shift_down() && rl::is_key_pressed(rl::RLKeyboardKey.INSERT));
		if (paste)
		{
			String clip = rl::get_clipboard_text().str_view().trim();
			if (clip.len > 0)
			{
				self.skin_edit_len = 0;
				self.skin_edit_buf[0] = 0;
				(void)ui::field_text_paste(&self.skin_edit_buf[0], &self.skin_edit_len, SKIN_EDIT_MAX, clip);
			}
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.ENTER))
		{
			(void)self.commit_skin_edit(config, project_open, project_root, notifier);
			return;
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
		{
			ui::field_text_backspace(&self.skin_edit_buf[0], &self.skin_edit_len);
		}
		if (!ctrl)
		{
			int skin_codepoint = rl::get_char_pressed();
			while (skin_codepoint != 0)
			{
				(void)ui::field_text_append(&self.skin_edit_buf[0], &self.skin_edit_len, SKIN_EDIT_MAX, skin_codepoint);
				skin_codepoint = rl::get_char_pressed();
			}
		}
		else
		{
			while (rl::get_char_pressed() != 0)
			{
			}
		}
		return;
	}

	if (self.editing)
	{
		bool ctrl = ctrl_down();
		if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
		{
			self.editing = false;
			return;
		}
		if (input::key_pressed(rl::RLKeyboardKey.ENTER))
		{
			String value = self.edit_view();
			if (self.edit_id == settings::SettingId.AI_SECRET_ENV && value.len > 0 && !settings::env_var_name_valid(
				value
			))
			{
				if (notifier != null) notifier.push("Use an environment variable name, not a secret value");
				return;
			}
			settings::SettingLayer layer = self.setting_layer(self.edit_id);
			config.settings.set_string(self.edit_id, value, layer);
			self.persist_layer(config, layer, project_open, project_root);
			self.editing = false;
			return;
		}
		if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
		{
			ui::field_text_backspace(&self.edit_buf[0], &self.edit_len);
		}
		if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
		{
			ZString clip = rl::get_clipboard_text();
			if (clip) (void)ui::field_text_paste(&self.edit_buf[0], &self.edit_len, EDIT_MAX, clip.str_view());
			while (input::char_pressed() != 0)
			{
			}
		}
		if (!ctrl)
		{
			int codepoint = input::char_pressed();
			while (codepoint != 0)
			{
				(void)ui::field_text_append(&self.edit_buf[0], &self.edit_len, EDIT_MAX, codepoint);
				codepoint = input::char_pressed();
			}
		}
		return;
	}

	if (self.page == settings::SettingPage.SKIN && rl::is_file_dropped())
	{
		self.consumed = true;
		RLFilePathList files = rl::load_dropped_files();
		bool applied         = false;
		for (uint i = 0; i < files.count; i++)
		{
			if (!rl::is_path_file(files.paths[i])) continue;
			String path = files.paths[i].str_view();
			if (!image_path_supported(path)) continue;
			settings::SettingLayer layer = self.scope;
			if (!project_open) layer = settings::SettingLayer.GLOBAL;
			skin::set_surface_image(self.skin_surface, path, layer);
			applied = true;
			break;
		}
		rl::unload_dropped_files(files);
		if (applied)
		{
			self.persist(config, project_open, project_root);
			if (notifier != null) notifier.push("Skin image updated");
		}
		return;
	}

	if (rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.consumed = true;
		if (self.query_len > 0)
		{
			self.clear_query();
		}
		else
		{
			self.open = false;
		}
		return;
	}

	if (rl::is_key_down(rl::RLKeyboardKey.LEFT_CONTROL) || rl::is_key_down(rl::RLKeyboardKey.RIGHT_CONTROL))
	{
		for (int i = 0; i < (int)settings::SettingPage.COUNT; i++)
		{
			if (rl::is_key_pressed((rl::RLKeyboardKey)((int)rl::RLKeyboardKey.ONE + i)))
			{
				self.consumed = true;
				self.clear_query();
				self.set_page((settings::SettingPage)i);
				return;
			}
		}
	}

	bool typed = false;
	if (rl::is_key_pressed(rl::RLKeyboardKey.BACKSPACE) || rl::is_key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		if (self.query_len > 0)
		{
			self.backspace_query();
			typed = true;
		}
		else
		{
			self.consumed = true;
			self.command_reset(keymap, config, project_open, project_root, notifier);
		}
	}
	bool ctrl = ctrl_down();
	if (ctrl && rl::is_key_pressed(rl::RLKeyboardKey.V))
	{
		ZString clip = rl::get_clipboard_text();
		if (clip)
		{
			if (ui::field_text_paste(&self.query[0], &self.query_len, QUERY_MAX, clip.str_view()) > 0) typed = true;
		}
		while (rl::get_char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = rl::get_char_pressed();
		while (codepoint != 0)
		{
			if (self.append_query(codepoint)) typed = true;
			codepoint = rl::get_char_pressed();
		}
	}
	if (typed) self.rebuild();

	bool keys_page = self.page == settings::SettingPage.KEYS;
	bool skin_page = self.page == settings::SettingPage.SKIN;
	if (keys_page)
	{
		if (keymap.pressed_repeat((int)commands::CommandId.LIST_DOWN, commands::CTX_SETTINGS))
		{
			self.consumed = true;
			self.move_keys_vertical(1);
		}
		if (keymap.pressed_repeat((int)commands::CommandId.LIST_UP, commands::CTX_SETTINGS))
		{
			self.consumed = true;
			self.move_keys_vertical(-1);
		}
		if (keymap.pressed_repeat((int)commands::CommandId.SETTINGS_VALUE_DEC, commands::CTX_SETTINGS))
		{
			self.consumed = true;
			self.move_keys_horizontal(-1);
		}
		if (keymap.pressed_repeat((int)commands::CommandId.SETTINGS_VALUE_INC, commands::CTX_SETTINGS))
		{
			self.consumed = true;
			self.move_keys_horizontal(1);
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.PAGE_UP))
		{
			self.consumed = true;
			self.move_keys_page(-1);
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
		{
			self.consumed = true;
			self.move_keys_page(1);
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.HOME))
		{
			self.consumed = true;
			self.move_keys_edge(false);
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.END))
		{
			self.consumed = true;
			self.move_keys_edge(true);
		}
	}
	else
	{
		if (keymap.pressed_repeat((int)commands::CommandId.LIST_DOWN, commands::CTX_SETTINGS))
		{
			self.consumed = true;
			self.move_selection(1);
		}
		if (keymap.pressed_repeat((int)commands::CommandId.LIST_UP, commands::CTX_SETTINGS))
		{
			self.consumed = true;
			self.move_selection(-1);
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.PAGE_UP))
		{
			self.consumed = true;
			self.move_selection_page(-1);
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
		{
			self.consumed = true;
			self.move_selection_page(1);
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.HOME))
		{
			self.consumed = true;
			self.move_selection_edge(false);
		}
		if (rl::is_key_pressed(rl::RLKeyboardKey.END))
		{
			self.consumed = true;
			self.move_selection_edge(true);
		}
	}

	if (keymap.pressed((int)commands::CommandId.SETTINGS_SCOPE_TOGGLE, commands::CTX_SETTINGS))
	{
		self.consumed = true;
		self.toggle_scope(project_open);
	}
	if (keymap.pressed((int)commands::CommandId.SETTINGS_RESET, commands::CTX_SETTINGS))
	{
		self.consumed = true;
		int row = self.selected_row();
		if (row >= 0)
		{
			switch (self.rows[row].kind)
			{
				case RowKind.SETTING:
					self.reset_setting(config, project_open, project_root, notifier);
				case RowKind.COMMAND:
					self.command_unbind(keymap, config, project_open, project_root, notifier);
				case RowKind.ACTION:
					self.reset_all(keymap, config, project_open, project_root, notifier);
				case RowKind.PAGE_RESET:
					self.reset_page(keymap, config, project_open, project_root, notifier);
				case RowKind.SKIN:
					self.reset_skin_selected(config, project_open, project_root, notifier);
				default:
					break;
			}
		}
	}
	if (keymap.pressed((int)commands::CommandId.LIST_ACCEPT, commands::CTX_SETTINGS))
	{
		self.consumed = true;
		int row = self.selected_row();
		if (row >= 0)
		{
			switch (self.rows[row].kind)
			{
				case RowKind.SETTING:
					self.activate_setting(config, project_open, project_root);
				case RowKind.COMMAND:
					self.start_capture(self.rows[row].command);
				case RowKind.ACTION:
					self.reset_all(keymap, config, project_open, project_root, notifier);
				case RowKind.PAGE_RESET:
					self.reset_page(keymap, config, project_open, project_root, notifier);
				case RowKind.SKIN:
					self.activate_skin(config, project_open, project_root, notifier);
				default:
					break;
			}
		}
	}

	if (!keys_page)
	{
		int dir = 0;
		if (keymap.pressed_repeat((int)commands::CommandId.SETTINGS_VALUE_DEC, commands::CTX_SETTINGS)) dir = -1;
		if (keymap.pressed_repeat((int)commands::CommandId.SETTINGS_VALUE_INC, commands::CTX_SETTINGS)) dir = 1;
		if (dir != 0)
		{
			self.consumed = true;
			if (skin_page)
			{
				self.change_skin(config, dir, project_open, project_root, notifier);
			}
			else
			{
				self.change_selected(config, dir, project_open, project_root);
			}
		}
	}

	Rect panel      = self.panel_rect();
	Rect outer      = self.outer_rect();
	RLVector2 mouse = rl::get_mouse_position();
	if (!ui::pointer_in(outer, mouse))
	{
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT)) self.open = false;
		return;
	}

	Rect global_scope  = self.scope_rect(false);
	Rect project_scope = self.scope_rect(true);
	int hover_page     = self.page_at(mouse);
	if (hover_page >= 0) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	if (ui::pointer_in(global_scope, mouse)) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	if (project_open && ui::pointer_in(project_scope, mouse))
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
	if (keys_page && self.filter_at(mouse) >= 0) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	if (ui::pointer_in(self.field_rect(), mouse)) ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);

	if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		if (hover_page >= 0)
		{
			self.consumed = true;
			self.set_page((settings::SettingPage)hover_page);
			return;
		}
		if (ui::pointer_in(global_scope, mouse))
		{
			self.scope = settings::SettingLayer.GLOBAL;
			return;
		}
		if (project_open && ui::pointer_in(project_scope, mouse))
		{
			self.scope = settings::SettingLayer.PROJECT;
			return;
		}
		if (keys_page)
		{
			int filter = self.filter_at(mouse);
			if (filter >= 0)
			{
				self.consumed = true;
				self.set_key_filter((KeyFilter)filter);
				return;
			}
		}
	}

	if (mouse[0] < panel.x)
	{
		return;
	}

	float wheel = rl::get_mouse_wheel_move();
	if (wheel > 0.0f || wheel < 0.0f)
	{
		self.scroll_px = scroll_list_by(
			self.scroll_px,
			wheel,
			(float)ui::px(ROW_HEIGHT * SCROLL_WHEEL_ROWS),
			self.content_height,
			self.view_height()
		);
		self.consumed = true;
	}

	int row = self.row_at(mouse);
	if (row >= 0 && self.rows[row].kind != RowKind.HEADER)
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		if (row != self.selected)
		{
			self.selected = row;
			self.clamp_scroll();
		}
		if (rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			if (keys_page)
			{
				switch (self.rows[row].kind)
				{
					case RowKind.COMMAND:
						if (ui::pointer_in(self.key_chip_rect(row, keymap), mouse))
						{
							self.start_capture(self.rows[row].command);
						}
					case RowKind.ACTION:
						self.reset_all(keymap, config, project_open, project_root, notifier);
					default:
						break;
				}
			}
			else if (skin_page)
			{
				float value_x = self.value_x(panel);
				if (mouse[0] >= value_x && self.rows[row].kind == RowKind.SKIN)
				{
					self.activate_skin(config, project_open, project_root, notifier);
				}
				else
				{
					self.selected = row;
				}
			}
			else
			{
				float value_x = self.value_x(panel);
				if (mouse[0] >= value_x)
				{
					switch (self.rows[row].kind)
					{
						case RowKind.SETTING:
							if (settings::spec(self.rows[row].setting).kind == settings::SettingKind.ENUM)
							{
								self.open_dropdown(config, row);
							}
							else
							{
								self.change_selected(config, 1, project_open, project_root);
							}
						case RowKind.COMMAND:
							self.start_capture(self.rows[row].command);
						case RowKind.ACTION:
							self.reset_all(keymap, config, project_open, project_root, notifier);
						case RowKind.PAGE_RESET:
							self.reset_page(keymap, config, project_open, project_root, notifier);
						default:
							break;
					}
				}
				else
				{
					self.selected = row;
				}
			}
		}
	}
}

fn String Panel.scope_label(&self)
{
	switch (self.scope)
	{
		case settings::SettingLayer.GLOBAL:
			return "Global";
		case settings::SettingLayer.PROJECT:
			return "Project";
		case settings::SettingLayer.DEFAULT:
			return "Default";
	}
}