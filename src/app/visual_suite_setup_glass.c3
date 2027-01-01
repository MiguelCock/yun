module yun;

import yun::settings;
import yun::ui;

fn void visual_suite_glass_enable(App* app, String mode, ui::GlassMode resolved)
{
	app.config.settings.set_string(settings::SettingId.APP_GLASS, mode, settings::SettingLayer.GLOBAL);
	ui::set_glass_mode(resolved);
}

fn bool visual_suite_setup_glass(App* app, project::Project* project, int state)
{
	if (state < 86 || state > 89) return true;
	(void)project;
	String[] menu_items = { "Open File", "Rename", "Delete", "Copy Path" };
	bool[] menu_enabled = { true, true, true, false };
	switch (state)
	{
		case 86:
			visual_suite_glass_enable(app, "frosted", ui::GlassMode.FROSTED);
			app.settings_panel.show();
		case 87:
			visual_suite_glass_enable(app, "frosted", ui::GlassMode.FROSTED);
			app.palette.show();
			app.context_menu.open_with({ 900.0f, 480.0f }, menu_items, menu_enabled);
		case 88:
			visual_suite_set_theme(app, "yun_light");
			visual_suite_glass_enable(app, "frosted", ui::GlassMode.FROSTED);
			app.settings_panel.show();
			app.context_menu.open_with({ 900.0f, 480.0f }, menu_items, menu_enabled);
		case 89:
			visual_suite_glass_enable(app, "liquid", ui::GlassMode.LIQUID);
			app.settings_panel.show();
	}
	return true;
}