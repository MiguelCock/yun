module yun::settings_panel;

import yun::commands;
import yun::config;
import yun::keymap;
import yun::notify;
import yun::settings;
import yun::skin;
import yun::ui;

fn settings::SettingLayer Panel.setting_layer(&self, settings::SettingId id)
{
	if (settings::setting_is_global_only(id)) return settings::SettingLayer.GLOBAL;
	return self.scope;
}

fn void Panel.persist_layer(
	&self,
	config::Config* config,
	settings::SettingLayer layer,
	bool project_open,
	String project_root
)
{
	if (layer == settings::SettingLayer.PROJECT && project_open)
	{
		config.save_project(project_root);
	}
	else
	{
		config.save_global();
	}
}

fn void Panel.persist(&self, config::Config* config, bool project_open, String project_root)
{
	self.persist_layer(config, self.scope, project_open, project_root);
}

fn void Panel.change_selected(&self, config::Config* config, int dir, bool project_open, String project_root)
{
	int index = self.selected_setting();
	if (index < 0) return;
	settings::SettingId id       = (settings::SettingId)index;
	settings::SettingSpec spec   = settings::spec(id);
	settings::SettingLayer layer = self.setting_layer(id);
	switch (spec.kind)
	{
		case settings::SettingKind.INT:
			config.settings.set_int(id, step_int(spec, config.settings.get_int(id), dir), layer);
			self.persist_layer(config, layer, project_open, project_root);
		case settings::SettingKind.FLOAT:
			config.settings.set_float(id, step_float(spec, config.settings.get_float(id), dir), layer);
			self.persist_layer(config, layer, project_open, project_root);
		case settings::SettingKind.BOOL:
			config.settings.set_bool(id, !config.settings.get_bool(id), layer);
			self.persist_layer(config, layer, project_open, project_root);
		case settings::SettingKind.ENUM:
			config.settings.set_string(
				id,
				enum_next(settings::setting_options(id), config.settings.get_string(id), dir),
				layer
			);
			self.persist_layer(config, layer, project_open, project_root);
		case settings::SettingKind.STRING:
			break;
	}
}

fn void Panel.start_edit(&self, config::Config* config)
{
	int index = self.selected_setting();
	if (index < 0) return;
	settings::SettingId id = (settings::SettingId)index;
	if (settings::spec(id).kind != settings::SettingKind.STRING) return;
	String current = config.settings.get_string(id);
	usz n          = ui::utf8_prefix_len(current, EDIT_MAX);
	for (usz i = 0; i < n; i++) self.edit_buf[i] = current[i];
	self.edit_len = (int)n;
	self.edit_buf[self.edit_len] = 0;
	self.edit_id = id;
	self.editing = true;
}

fn void Panel.activate_setting(&self, config::Config* config, bool project_open, String project_root)
{
	int index = self.selected_setting();
	if (index < 0) return;
	settings::SettingId id = (settings::SettingId)index;
	switch (settings::spec(id).kind)
	{
		case settings::SettingKind.STRING:
			self.start_edit(config);
		case settings::SettingKind.BOOL:
			self.change_selected(config, 1, project_open, project_root);
		case settings::SettingKind.ENUM:
			self.open_dropdown(config, index);
		default:
			break;
	}
}

fn void Panel.toggle_scope(&self, bool project_open)
{
	if (!project_open) return;
	self.scope = self.scope == settings::SettingLayer.PROJECT
		? settings::SettingLayer.GLOBAL
		: settings::SettingLayer.PROJECT;
}

fn void Panel.reset_setting(
	&self,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	int index = self.selected_setting();
	if (index < 0) return;
	settings::SettingId id       = (settings::SettingId)index;
	settings::SettingLayer layer = self.setting_layer(id);
	config.settings.clear(id, layer);
	self.persist_layer(config, layer, project_open, project_root);
	if (notifier != null) notifier.push("Reset to default");
}

fn void Panel.start_capture(&self, commands::CommandId id)
{
	self.capturing = true;
	self.capture_id = id;
}

fn void Panel.apply_capture(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	keymap::Chord chord,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	String name = commands::command_name(self.capture_id);
	@pool()
	{
		String text = keymap::format_chord(tmem, chord, keymap::is_macos());
		config.set_key_binding(name, text, self.scope);
	};
	keymap.build(config);
	self.persist(config, project_open, project_root);
	self.rebuild();
	if (keymap.conflicts((int)self.capture_id))
	{
		notifier.push("Shortcut conflict");
	}
	else
	{
		notifier.push("Shortcut updated");
	}
}

fn void Panel.command_unbind(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	int index = self.selected_command();
	if (index < 0) return;
	config.set_key_binding(commands::command_name((commands::CommandId)index), "", self.scope);
	keymap.build(config);
	self.persist(config, project_open, project_root);
	self.rebuild();
	notifier.push("Shortcut cleared");
}

fn void Panel.command_reset(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	int index = self.selected_command();
	if (index < 0) return;
	config.remove_key_binding(commands::command_name((commands::CommandId)index), self.scope);
	keymap.build(config);
	self.persist(config, project_open, project_root);
	self.rebuild();
	notifier.push("Reset to default");
}

fn void Panel.reset_all(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	config.clear_keymap(self.scope);
	keymap.build(config);
	self.persist(config, project_open, project_root);
	self.rebuild();
	notifier.push("Keybindings reset");
}

fn void Panel.clear_query(&self)
{
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll_px = 0.0f;
	self.rebuild();
}

fn void Panel.reset_page(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	if (self.page == settings::SettingPage.KEYS)
	{
		config.clear_keymap(self.scope);
		keymap.build(config);
	}
	else if (self.page == settings::SettingPage.SKIN)
	{
		skin::clear_layer(self.scope);
	}
	else
	{
		bool save_global  = false;
		bool save_project = false;
		for (usz i = 0; i < settings::SETTINGS.len; i++)
		{
			settings::SettingId id = (settings::SettingId)i;
			if (settings::page_for(id) != self.page) continue;
			settings::SettingLayer layer = self.setting_layer(id);
			config.settings.clear(id, layer);
			if (layer == settings::SettingLayer.PROJECT && project_open)
			{
				save_project = true;
			}
			else
			{
				save_global = true;
			}
		}
		if (save_project) config.save_project(project_root);
		if (save_global) config.save_global();
		self.rebuild();
		notifier.push("Page reset to defaults");
		return;
	}
	self.persist(config, project_open, project_root);
	self.rebuild();
	notifier.push("Page reset to defaults");
}