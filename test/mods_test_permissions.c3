module yun::mods_test @test;

import yun::mods;
import yun::mods_test_helpers;
import yun::notify;
import yun::project;
import yun::test_support;

fn void test_input_permission_and_mouse_gating()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-input-gating");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"input.lua",
			"local function check_input(expected)\n"
				"  assert(yun.has_capability('input') == expected)\n"
				"  assert(yun.capabilities().input == expected)\n"
				"  local mouse = yun.mouse()\n"
				"  if expected then\n"
				"    assert(type(mouse) == 'table')\n"
				"    assert(mouse.x == 0 and mouse.y == 0)\n"
				"    assert(mouse.left == false and mouse.right == false)\n"
				"    assert(mouse.left_pressed == false and mouse.right_pressed == false)\n"
				"    assert(yun.is_key_down('a') == false)\n"
				"    assert(yun.is_key_pressed('a') == false)\n"
				"  else\n"
				"    assert(mouse == nil)\n"
				"    assert(yun.is_key_down('a') == false)\n"
				"    assert(yun.is_key_pressed('a') == false)\n"
				"  end\n"
				"end\n"
				"yun.on_update(function() check_input(false) end)\n"
				"yun.on_input(function(input)\n"
				"  assert(input.mouse.x == 0 and input.mouse.y == 0)\n"
				"  assert(input.wheel == 0)\n"
				"  assert(input.left_down == false and input.right_down == false)\n"
				"  assert(input.left_pressed == false and input.right_pressed == false)\n"
				"  check_input(true)\n"
				"  yun.notify('input allowed')\n"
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
		assert(!mods_test_helpers::notifier_has(&notifier, "input allowed"));
		registry.frame(0.016f);
		assert(!mods_test_helpers::notifier_has(&notifier, "input allowed"));

		registry.apply_settings(true, false, true);
		assert(registry.allow_input);
		registry.dispatch_input();
		assert(mods_test_helpers::notifier_count_text(&notifier, "input allowed") == 1);
		assert(registry.mods[0].error_count == 0);

		notifier.update(1000.0f);
		registry.dispatch_input();
		assert(mods_test_helpers::notifier_count_text(&notifier, "input allowed") == 1);
		assert(registry.mods[0].error_count == 0);
	};
}

fn void test_render_gating_and_overlay_draw_path()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-render-gating");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"render.lua",
			"local function draw_blocked()\n"
				"  local ok = pcall(function() yun.draw.rect(1, 1, 2, 2, 0xFFFFFFFF) end)\n"
				"  assert(not ok)\n"
				"end\n"
				"yun.on_startup(function()\n"
				"  assert(yun.has_capability('render') == false)\n"
				"  assert(yun.capabilities().render == false)\n"
				"  assert(yun.overlay() == 'above')\n"
				"  assert(not pcall(function() yun.set_overlay('sideways') end))\n"
				"  yun.set_overlay('below')\n"
				"  assert(yun.overlay() == 'below')\n"
				"  draw_blocked()\n"
				"end)\n"
				"yun.on_update(function()\n"
				"  assert(yun.capabilities().render == yun.has_capability('render'))\n"
				"  draw_blocked()\n"
				"  yun.notify('update render gate')\n"
				"end)\n"
				"yun.on_draw(function()\n"
				"  assert(yun.has_capability('render') == true)\n"
				"  assert(yun.capabilities().render == true)\n"
				"  assert(yun.overlay() == 'below')\n"
				"  assert(yun.screen_size().width >= 0)\n"
				"  yun.notify('draw gate')\n"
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
		registry.dispatch_startup();
		assert(registry.mods[0].overlay == mods::ModOverlay.BELOW);
		assert(registry.mods[0].error_count == 0);

		registry.dispatch_update(0.016f);
		assert(mods_test_helpers::notifier_has(&notifier, "update render gate"));
		assert(!mods_test_helpers::notifier_has(&notifier, "draw gate"));
		registry.draw(mods::ModOverlay.ABOVE);
		assert(!mods_test_helpers::notifier_has(&notifier, "draw gate"));
		registry.draw(mods::ModOverlay.BELOW);
		assert(!mods_test_helpers::notifier_has(&notifier, "draw gate"));

		registry.apply_settings(true, true, false);
		registry.dispatch_update(0.016f);
		registry.draw(mods::ModOverlay.ABOVE);
		assert(!mods_test_helpers::notifier_has(&notifier, "draw gate"));
		registry.draw(mods::ModOverlay.BELOW);
		assert(mods_test_helpers::notifier_has(&notifier, "draw gate"));
		assert(registry.mods[0].error_count == 0);
		assert(!registry.mods[0].disabled);
	};
}

fn void test_frame_gates_input_update_and_draw_permissions()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-frame-gates");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"gates.lua",
			"yun.on_input(function() yun.notify('input ran') end)\n"
				"yun.on_update(function() yun.notify('update ran') end)\n"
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
		assert(registry.mods.len() == 1);

		registry.apply_settings(false, true, true);
		registry.frame(0.016f);
		registry.draw(mods::ModOverlay.ABOVE);
		assert(notifier.items.len() == 0);

		registry.apply_settings(true, false, false);
		registry.frame(0.016f);
		registry.draw(mods::ModOverlay.ABOVE);
		assert(notifier.items.len() == 0);

		registry.apply_settings(true, false, true);
		registry.frame(0.016f);
		assert(mods_test_helpers::notifier_count_text(&notifier, "input ran") == 1);
		assert(mods_test_helpers::notifier_count_text(&notifier, "update ran") == 1);
		assert(!mods_test_helpers::notifier_has(&notifier, "draw ran"));

		notifier.update(1000.0f);
		registry.apply_settings(true, true, false);
		registry.frame(0.016f);
		assert(!mods_test_helpers::notifier_has(&notifier, "input ran"));
		assert(mods_test_helpers::notifier_count_text(&notifier, "update ran") == 1);
		registry.draw(mods::ModOverlay.ABOVE);
		assert(mods_test_helpers::notifier_count_text(&notifier, "draw ran") == 1);
		assert(registry.mods[0].error_count == 0);
	};
}