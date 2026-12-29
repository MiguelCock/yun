module yun::mods_test @test;

import std::io::path;
import yun::editor;
import yun::mods;
import yun::mods_test_helpers;
import yun::notify;
import yun::project;
import yun::test_support;

fn void test_loader_orders_and_skips_failures()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-loader");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(&dir, "b.lua", "return { version = \"2.0\" }");
		test_support::write_mod(&dir, "a.lua", "return { version = \"1.0\" }");
		test_support::write_mod(&dir, "bad.lua", "this is not valid lua");
		test_support::write_mod(&dir, "notes.txt", "ignored");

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
		assert(registry.mods.len() == 2);
		assert(registry.mods[0].name.compare_to("a") == 0);
		assert(registry.mods[1].name.compare_to("b") == 0);
		assert(registry.mods[1].version.compare_to("2.0") == 0);
		assert(registry.skipped.len() == 1);
		assert(registry.memory_used() > 0);

		registry.unload_all();
		assert(registry.memory_used() == 0);
	};
}

fn void test_metadata_metamethod_error_is_skipped()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-metadata-meta");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"good.lua",
			"MOD_NAME = 'global-good'\n" "MOD_VERSION = '0.1'\n" "return { name = 'table-good', version = '1.5' }\n"
		);
		test_support::write_mod(
			&dir,
			"hostile.lua",
			"local meta = {\n"
				"  __index = function(_, key) error('metadata trap: ' .. key) end,\n"
				"}\n"
				"return setmetatable({}, meta)\n"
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
		assert(registry.mods[0].name.compare_to("global-good") == 0);
		assert(registry.mods[0].version.compare_to("1.5") == 0);
		assert(registry.skipped.len() == 1);
		assert(registry.skipped[0].contains("metadata trap: version"));
		assert(mods_test_helpers::notifier_has(&notifier, "Mod skipped: hostile"));
	};
}

fn void test_metadata_global_metamethod_error_is_skipped()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-metadata-global");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"good.lua",
			"MOD_NAME = 'global-name'\n" "MOD_VERSION = '3.0'\n" "return { version = 'unknown' }\n"
		);
		test_support::write_mod(
			&dir,
			"hostile.lua",
			"setmetatable(_G, {\n"
				"  __index = function(_, key) error('global trap: ' .. key) end,\n"
				"})\n"
				"return {}\n"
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
		assert(registry.mods[0].name.compare_to("global-name") == 0);
		assert(registry.mods[0].version.compare_to("3.0") == 0);
		assert(registry.skipped.len() == 1);
		assert(registry.skipped[0].contains("global trap: MOD_VERSION"));
		assert(mods_test_helpers::notifier_has(&notifier, "Mod skipped: hostile"));
	};
}

fn void test_allocator_cap_disables_mod()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-allocator");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"bomb.lua",
			"local t = {}\n"
				"yun.on_startup(function()\n"
				"  while true do t[#t + 1] = string.rep('x', 4096) end\n"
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

		registry.memory_cap = 512 * 1024;
		registry.instruction_budget = 100000000;
		registry.load_project((String)project.root);
		assert(registry.mods.len() == 1);
		registry.dispatch_startup();
		assert(registry.mods[0].disabled);
		assert(registry.mods[0].runtime.alloc_failed);
		assert(registry.mods[0].error_count >= 1);
	};
}

fn void test_instruction_budget_stops_infinite_loop()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-budget");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(&dir, "spin.lua", "yun.on_startup(function() while true do end end)\n");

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

		registry.instruction_budget = 50000;
		registry.load_project((String)project.root);
		assert(registry.mods.len() == 1);
		registry.dispatch_startup();
		assert(registry.mods[0].disabled);
		assert(registry.mods[0].error_count >= 1);
	};
}

fn void test_error_isolation_and_repeat_disable()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-errors");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(&dir, "a_error.lua", "yun.on_startup(function() error('boom') end)\n");
		test_support::write_mod(&dir, "b_ok.lua", "yun.on_startup(function() yun.notify('b ran') end)\n");
		test_support::write_mod(&dir, "c_selection.lua", "yun.on_selection(function() error('bad selection') end)\n");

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
		assert(registry.mods.len() == 3);
		registry.dispatch_startup();
		assert(registry.mods[0].name.compare_to("a_error") == 0);
		assert(registry.mods[0].error_count == 1);
		assert(!registry.mods[0].disabled);
		assert(!registry.mods[1].disabled);
		assert(mods_test_helpers::notifier_has(&notifier, "b ran"));

		registry.dispatch_selection(0, 0, 0);
		registry.dispatch_selection(0, 0, 0);
		registry.dispatch_selection(0, 0, 0);
		assert(registry.mods[2].name.compare_to("c_selection") == 0);
		assert(registry.mods[2].disabled);
		assert(registry.mods[2].error_count >= 3);
	};
}

fn void test_api_version_read_only_and_unknown_members()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-api");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(
			&dir,
			"api.lua",
			"assert(yun.api_version == 1)\n"
				"assert(yun.host_version ~= nil)\n"
				"assert(yun.nope == nil)\n"
				"local ok = pcall(function() yun.nope() end)\n"
				"assert(not ok)\n"
				"local write_ok = pcall(function() yun.nope = 1 end)\n"
				"assert(not write_ok)\n"
				"assert(yun.has_capability('read'))\n"
				"assert(yun.has_capability('notify'))\n"
				"assert(type(yun.cards()) == 'table')\n"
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
		assert(registry.mods[0].error_count == 0);
	};
}

fn void test_event_marshalling_and_buffer_cap()
{
	test_support::reset_mods();
	defer test_support::reset_mods();
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "mods-events");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(&dir, "demo.c3", "hello world\n");
		test_support::write_mod(
			&dir,
			"marsh.lua",
			"yun.on_file_open(function(c)\n"
				"  assert(c.valid == true)\n"
				"  assert(c.id == 0)\n"
				"  assert(c.language == 'c3')\n"
				"  assert(c.line_count >= 1)\n"
				"  assert(yun.project().card_count == 1)\n"
				"  assert(yun.focused().id == 0)\n"
				"  local text, truncated = yun.buffer(0, 0, 12)\n"
				"  assert(text == 'hello world\\n')\n"
				"  assert(truncated == false)\n"
				"  local big, clipped = yun.buffer(0, 0, 10 * 1024 * 1024)\n"
				"  assert(clipped == true)\n"
				"  assert(#big == 12)\n"
				"  local selection = yun.selection()\n"
				"  assert(selection.card == 0)\n"
				"  assert(selection.start == 0)\n"
				"  assert(selection['end'] == 5)\n"
				"  assert(selection.text == 'hello')\n"
				"end)\n"
				"yun.on_file_save(function(c) yun.notify('save ' .. c.id) end)\n"
				"yun.on_file_close(function(c) yun.notify('close ' .. c.id) end)\n"
				"yun.on_command(function(c) yun.notify('command ' .. c.name) end)\n"
		);

		project::Project project;
		test_support::init_project(&project, mem, dir.path);
		defer project.destroy();

		@pool()
		{
			Path demo = dir.child(tmem, ".yun/mods/demo.c3");
			int index = project.append_card((String)demo, { 0.0f, 0.0f });
			assert(index == 0);
		};
		project.focused = 0;
		project.selected = 0;
		editor::ensure_buffer(&project.cards[0], project.allocator);
		assert(project.cards[0].buffer != null);
		project.cards[0].selection_anchor = 0;
		project.cards[0].cursor = 5;

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &project, &notifier, &project_open);
		defer registry.destroy();

		registry.load_project((String)project.root);
		assert(registry.mods.len() == 1);
		registry.dispatch_file_open(0);
		registry.dispatch_file_save(0);
		registry.dispatch_file_close(0);
		registry.dispatch_command(1, "save", "Save", 0);
		assert(mods_test_helpers::notifier_has(&notifier, "save 0"));
		assert(mods_test_helpers::notifier_has(&notifier, "close 0"));
		assert(mods_test_helpers::notifier_has(&notifier, "command save"));
		assert(registry.mods[0].error_count == 0);
		assert(!registry.mods[0].disabled);
	};
}