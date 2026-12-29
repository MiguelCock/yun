module yun::mods_test @test;

import yun::commands;
import yun::config;
import yun::mods;
import yun::mods_test_helpers;
import yun::notify;
import yun::palette;
import yun::project;
import yun::settings;
import yun::test_support;

fn void test_capability_gating()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-capabilities");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"gated.lua",
			"yun.on_update(function(dt)\n"
				"  assert(yun.has_capability('render') == false)\n"
				"  local ok = pcall(function() yun.draw.rect(0, 0, 10, 10, 0xFFFFFFFF) end)\n"
				"  assert(not ok)\n"
				"  assert(yun.is_key_down('a') == false)\n"
				"  assert(yun.mouse() == nil)\n"
				"  yun.notify('update ran')\n"
				"end)\n"
		);

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();

		registry.load_project((String)project.root);
		assert(registry.mods.len() == 1);
		registry.dispatch_update(0.016f);
		assert(registry.mods[0].error_count == 0);
		assert(mods_test_helpers::notifier_has(&notifier, "update ran"));
	};
}

fn void test_command_and_menu_registration()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-commands");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"ui.lua",
			"yun.register_command('demo.hello', 'Hello from mod', function() yun.notify('command ran') end)\n"
				"yun.add_menu_item('Mod menu item', function() yun.notify('menu ran') end)\n"
		);

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();

		registry.load_project((String)project.root);
		assert(registry.mods.len() == 1);
		assert(registry.palette_count() == 1);
		assert(registry.palette_label(0).compare_to("Hello from mod") == 0);
		assert(registry.menu_count() == 1);
		assert(registry.menu_label(0).compare_to("Mod menu item") == 0);
		assert(registry.run_palette(mods::palette_encoded(0)));
		assert(mods_test_helpers::notifier_has(&notifier, "command ran"));
		assert(registry.run_menu_item(0));
		assert(mods_test_helpers::notifier_has(&notifier, "menu ran"));
	};
}

fn void test_frame_hooks_and_overlay_dispatch()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-frame");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"frame.lua",
			"yun.set_overlay('below')\n"
				"yun.on_startup(function() yun.notify('startup ran') end)\n"
				"yun.on_update(function(dt) yun.notify('update ran') end)\n"
				"yun.on_draw(function() yun.notify('draw ran') end)\n"
		);

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();
		registry.load_project((String)project.root);
		registry.dispatch_startup();
		assert(mods_test_helpers::notifier_has(&notifier, "startup ran"));
		assert(registry.mods[0].overlay == mods::ModOverlay.BELOW);

		registry.allow_input = true;
		registry.allow_render = false;
		registry.frame(0.016f);
		registry.frame(0.016f);
		assert(mods_test_helpers::notifier_count_text(&notifier, "update ran") == 2);
		registry.draw(mods::ModOverlay.ABOVE);
		assert(!mods_test_helpers::notifier_has(&notifier, "draw ran"));

		registry.allow_render = true;
		registry.draw(mods::ModOverlay.ABOVE);
		assert(!mods_test_helpers::notifier_has(&notifier, "draw ran"));
		registry.draw(mods::ModOverlay.BELOW);
		assert(mods_test_helpers::notifier_has(&notifier, "draw ran"));
		assert(registry.mods[0].error_count == 0);
	};
}
fn void test_mod_settings_defaults()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		cfg.reset();
		assert(cfg.settings.get_bool(settings::SettingId.MODS_ENABLED));
		assert(!cfg.settings.get_bool(settings::SettingId.MODS_ALLOW_RENDER));
		assert(!cfg.settings.get_bool(settings::SettingId.MODS_ALLOW_INPUT));
		cfg.destroy();
	};
}
fn void test_handler_added_during_dispatch_is_not_reentered()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-reentry");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"grow.lua",
			"yun.on_startup(function()\n"
				"  yun.on_startup(function() error('late handler must not run') end)\n"
				"  yun.notify('first handler')\n"
				"end)\n"
		);

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();
		registry.load_project((String)project.root);
		assert(registry.mods[0].handlers.len() == 1);
		registry.dispatch_startup();
		assert(registry.mods[0].handlers.len() == 2);
		assert(registry.mods[0].error_count == 0);
		assert(!registry.mods[0].disabled);
		assert(mods_test_helpers::notifier_has(&notifier, "first handler"));
	};
}
fn void test_project_without_mods_folder_is_stable()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-empty");
		defer test_support::temp_dir_cleanup(&dir);

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();

		registry.ensure_loaded(&project, true);
		assert(registry.loaded_project);
		assert(registry.project_root.compare_to((String)dir.path) == 0);
		registry.ensure_loaded(&project, true);
		assert(registry.loaded_project);
		assert(registry.mods.len() == 0);
	};
}
fn void test_palette_exposes_mod_commands()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-palette");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"palette.lua",
			"yun.register_command('demo.palette', 'Palette demo command', function() end)\n"
		);

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();
		registry.load_project((String)project.root);

		palette::Palette panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.mods = &registry;
		panel.show();
		panel.filter();
		int encoded = mods::palette_encoded(0);
		assert(panel.results.len() == (sz)commands::command_count() + 1);
		assert((int)panel.results[panel.results.len() - 1] == encoded);
		assert(panel.label_of(encoded).compare_to("Palette demo command") == 0);
		assert(panel.enabled_of(encoded, true, true));
	};
}