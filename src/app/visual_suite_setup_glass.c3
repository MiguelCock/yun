module yun;

import std::math::geometry;
import yun::settings;
import yun::skin;
import yun::ui;

fn void visual_suite_glass_enable(App* app, String mode, ui::GlassMode resolved)
{
	app.config.settings.set_string(settings::SettingId.APP_GLASS, mode, settings::SettingLayer.GLOBAL);
	ui::set_glass_mode(resolved);
}

fn void visual_suite_glass_settings(App* app)
{
	app.settings_panel.show_page(settings::SettingPage.APPEARANCE);
	String query = "glass materials";
	for (usz i = 0; i < query.len; i++)
	{
		(void)app.settings_panel.append_query((int)query[i]);
	}
	app.settings_panel.rebuild();
}

fn bool visual_suite_setup_glass(App* app, project::Project* project, int state)
{
	if (state < 86 || state > 91) return true;
	String[] menu_items = { "Open File", "Rename", "Delete", "Copy Path" };
	bool[] menu_enabled = { true, true, true, false };
	switch (state)
	{
		case 86:
			visual_suite_glass_enable(app, "frosted", ui::GlassMode.FROSTED);
			visual_suite_glass_settings(app);
		case 87:
			visual_suite_glass_enable(app, "frosted", ui::GlassMode.FROSTED);
			app.palette.show();
			app.context_menu.open_with({ 900.0f, 480.0f }, menu_items, menu_enabled);
		case 88:
			visual_suite_set_theme(app, "yun_light");
			visual_suite_glass_enable(app, "frosted", ui::GlassMode.FROSTED);
			visual_suite_glass_settings(app);
			app.context_menu.open_with({ 900.0f, 480.0f }, menu_items, menu_enabled);
		case 89:
			visual_suite_glass_enable(app, "liquid", ui::GlassMode.LIQUID);
			visual_suite_glass_settings(app);
		case 90:
			visual_suite_glass_enable(app, "liquid", ui::GlassMode.LIQUID);
			app.config.settings.set_bool(settings::SettingId.APP_ANIMATIONS, true, settings::SettingLayer.GLOBAL);
			ui::set_animations(true);
			visual_suite_glass_settings(app);
		case 91:
			@pool()
			{
				String image_path = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.PANEL, image_path, settings::SettingLayer.PROJECT);
			};
			visual_suite_apply_ui_scale(app, 1.25f);
			visual_suite_glass_enable(app, "frosted", ui::GlassMode.FROSTED);
			visual_suite_glass_settings(app);
	}
	return true;
}