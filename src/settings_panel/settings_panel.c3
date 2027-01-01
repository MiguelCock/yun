module yun::settings_panel;

import yun::config;
import yun::keymap;
import yun::notify;
import yun::settings;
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
	ui::interaction_push_layer(self.widget, (int)ui::InteractionLayer.PANEL);
	defer ui::interaction_pop_layer();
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

	if (self.update_modal(keymap, config, project_open, project_root, notifier)) return;
	if (self.update_skin_drop(config, project_open, project_root, notifier)) return;
	bool keys_page = self.page == settings::SettingPage.KEYS;
	bool skin_page = self.page == settings::SettingPage.SKIN;
	if (self.consume_semantic_actions(
		keymap,
		config,
		project_open,
		project_root,
		notifier,
		keys_page,
		skin_page
	)) return;
	if (self.update_keyboard(keymap, config, project_open, project_root, notifier)) return;
	self.update_mouse(keymap, config, project_open, project_root, notifier, keys_page, skin_page);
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