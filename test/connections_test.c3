module yun::connections @test;

import std::collections::list;
import std::io::path;
import raylib6::rl;
import yun::card;
import yun::connection_details;
import yun::editor;
import yun::imports;
import yun::input;
import yun::project;
import yun::symbols;
import yun::test_support;

fn void test_file_name_view()
{
	assert(file_name_view("/home/me/project/src/main.c3").compare_to("main.c3") == 0);
	assert(file_name_view("C:\\project\\src\\main.c3").compare_to("main.c3") == 0);
	assert(file_name_view("main.c3").compare_to("main.c3") == 0);
}

fn void test_refresh_outgoing_and_incoming_groups()
{
	@pool()
	{
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connections-groups");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a_path = tmp.write_text(tmem, "a.c3", "module a;\nimport b;\nfn f() { b::thing(); }\n");
		Path b_path = tmp.write_text(tmem, "b.c3", "module b;\nimport a;\nfn g() { a::other(); }\n");
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		int a_card = project.append_card((String)a_path, { 0.0f, 0.0f });
		int b_card = project.append_card((String)b_path, { 0.0f, 0.0f });
		assert(a_card >= 0 && b_card >= 0);
		project.focused = a_card;

		imports::ImportIndex index;
		index.init(tmem);
		defer index.destroy();
		List{imports::ImportRef} a_refs;
		a_refs.init(tmem);
		a_refs.push(
			{
				.specifier = "b".copy(tmem),
				.target_path = ((String)b_path).copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 1,
				.column = 0,
			}
		);
		index.store((String)a_path, &a_refs, "a".copy(tmem), false);
		List{imports::ImportRef} b_refs;
		b_refs.init(tmem);
		b_refs.push(
			{
				.specifier = "a".copy(tmem),
				.target_path = ((String)a_path).copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 1,
				.column = 0,
			}
		);
		index.store((String)b_path, &b_refs, "b".copy(tmem), false);

		symbols::Symbols syms;
		syms.init(tmem);
		defer syms.destroy();
		syms.auto_scan = true;
		syms.known_cards = (usz)project.cards.len();
		List{symbols::Symbol} b_syms;
		b_syms.init(tmem);
		b_syms.push({ .name = "thing".copy(tmem), .kind = symbols::SymbolKind.FUNCTION, .line = 2, .column = 5 });
		syms.store((String)b_path, &b_syms);
		List{symbols::Symbol} a_syms;
		a_syms.init(tmem);
		a_syms.push({ .name = "other".copy(tmem), .kind = symbols::SymbolKind.FUNCTION, .line = 2, .column = 5 });
		syms.store((String)a_path, &a_syms);

		Connections conns;
		conns.init(tmem);
		defer conns.destroy();
		conns.show();
		conns.refresh(&project, &index, &syms);
		assert(conns.rows.len() == 4);
		assert(conns.rows.get(0).kind == ConnectionRowKind.SECTION && !conns.rows.get(0).incoming);
		assert(conns.rows.get(1).kind == ConnectionRowKind.MODULE && !conns.rows.get(1).incoming);
		assert(conns.rows.get(1).title.compare_to("b") == 0);
		assert(conns.rows.get(1).members.len() == 1);
		assert(conns.rows.get(1).members.get(0).path.compare_to((String)a_path) == 0);
		assert(conns.rows.get(1).members.get(0).other.compare_to((String)b_path) == 0);
		assert(conns.rows.get(2).kind == ConnectionRowKind.SECTION && conns.rows.get(2).incoming);
		assert(conns.rows.get(3).kind == ConnectionRowKind.MODULE && conns.rows.get(3).incoming);
		assert(conns.rows.get(3).title.compare_to("b") == 0);
		assert(conns.rows.get(3).members.get(0).path.compare_to((String)b_path) == 0);
		assert(conns.rows.get(3).members.get(0).other.compare_to((String)a_path) == 0);
		conns.ensure_details(&project, &syms);
		assert(conns.details.symbols.len() == 1);
		assert(conns.details.symbols.get(0).name.compare_to("thing") == 0);
		assert(conns.details.symbols.get(0).usages.len() == 1);

		defer input::virtual_activate(false);
		input::InputState previous;
		input::InputState current;
		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.DOWN, true);
		input::InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		ConnectionTarget moved = conns.handle_keys(&project, &index, &syms);
		assert(!moved.valid);
		assert(conns.selected == 3);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ENTER, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		ConnectionTarget entered = conns.handle_keys(&project, &index, &syms);
		assert(!entered.valid);
		assert(conns.focus_level == ConnectionFocusLevel.DETAIL);
		assert(conns.detail_selected == 0);
		assert(conns.detail_rows.len() == 1);
		assert(conns.focused);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ESCAPE, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		(void)conns.handle_keys(&project, &index, &syms);
		assert(conns.open);
		assert(conns.focused);
		assert(conns.focus_level == ConnectionFocusLevel.MODULES);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ENTER, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		(void)conns.handle_keys(&project, &index, &syms);
		assert(conns.focus_level == ConnectionFocusLevel.DETAIL);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ENTER, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		ConnectionTarget activated = conns.handle_keys(&project, &index, &syms);
		assert(activated.valid);
		assert(activated.path.compare_to((String)b_path) == 0);
		assert(activated.line == 2);
		assert(!conns.focused);
		conns.focused = true;
		conns.focus_level = ConnectionFocusLevel.MODULES;

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ESCAPE, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		(void)conns.handle_keys(&project, &index, &syms);
		assert(!conns.open);
		assert(!conns.focused);
		assert(conns.selected == 3);
	};
}
fn void test_language_module_identity()
{
	@pool()
	{
		project::Project project;
		project.init(tmem);
		project.root = (Path)"/root".copy(tmem);
		imports::ImportIndex index;
		index.files.init(tmem);
		index.file_index.init(tmem);
		assert(module_identity_for_path(tmem, &project, &index, "/root/src/app.py").compare_to("src.app") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/pkg.v1/util.py").compare_to("pkg.v1.util") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/app.v1/main.ts").compare_to("app.v1/main") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/pkg/__init__.py").compare_to("pkg") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/src/lib.rs").compare_to("crate") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/src/foo/mod.rs").compare_to("foo") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/src/foo/bar.rs").compare_to("foo::bar") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/pkg/foo/a.go").compare_to("pkg/foo") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/main.go").compare_to("main") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/src/main/java/com/example/Card.java")
			.compare_to("com.example") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/pkg/App.cs").compare_to("pkg") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/src/utils.ts").compare_to("src/utils") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/styles/theme.css")
			.compare_to("styles/theme.css") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/lib/foo.ex").compare_to("foo") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/app/models/card.php")
			.compare_to("app\\models\\card") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/src/App.vue").compare_to("src/App.vue") == 0);
		assert(module_identity_for_path(tmem, &project, &index, "/root/src/main/static/app.dart")
			.compare_to("src/main/static/app") == 0);
		assert(module_title_for(tmem, &project, &index, "/root/src/main.ts", "", "react", false)
			.compare_to("react") == 0);
		assert(module_title_for(tmem, &project, &index, "/root/src/main.ts", "", "./utils", false)
			.compare_to("utils") == 0);
		assert(module_title_for(tmem, &project, &index, "/root/src/app.py", "/root/pkg/util.py", "pkg.util", false)
			.compare_to("pkg.util") == 0);
		assert(module_title_for(tmem, &project, &index, "/root/src/app.py", "/root/pkg/util.py", "pkg.util", true)
			.compare_to("src.app") == 0);
		index.file_index.free();
		index.files.free();
		project.destroy();
	};
}
fn void test_used_filtering_and_module_grouping()
{
	@pool()
	{
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connections-used-filter");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a_path  = tmp.write_text(tmem, "a.c3", "module a;\nimport b;\nimport c;\nfn f() { b::used(); }\n");
		Path b1_path = tmp.write_text(tmem, "b1.c3", "module b;\nfn used() {}\nfn unused() {}\n");
		Path b2_path = tmp.write_text(tmem, "b2.c3", "module b;\nfn helper() {}\n");
		Path c_path  = tmp.write_text(tmem, "c.c3", "module c;\nfn other() {}\n");
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		int a_card = project.append_card((String)a_path, { 0.0f, 0.0f });
		assert(a_card >= 0 && project.append_card((String)b1_path, { 0.0f, 0.0f }) >= 0);
		assert(project.append_card((String)b2_path, { 0.0f, 0.0f }) >= 0);
		assert(project.append_card((String)c_path, { 0.0f, 0.0f }) >= 0);
		project.focused = a_card;

		imports::ImportIndex index;
		index.init(tmem);
		defer index.destroy();
		List{imports::ImportRef} a_refs;
		a_refs.init(tmem);
		a_refs.push(
			{
				.specifier = "b".copy(tmem),
				.target_path = ((String)b1_path).copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 1,
			}
		);
		a_refs.push(
			{
				.specifier = "b".copy(tmem),
				.target_path = ((String)b2_path).copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 1,
			}
		);
		a_refs.push(
			{
				.specifier = "c".copy(tmem),
				.target_path = ((String)c_path).copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 2,
			}
		);
		index.store((String)a_path, &a_refs, "a".copy(tmem), false);
		List{imports::ImportRef} empty_refs;
		empty_refs.init(tmem);
		index.store((String)b1_path, &empty_refs, "b".copy(tmem), false);
		index.store((String)b2_path, &empty_refs, "b".copy(tmem), false);
		index.store((String)c_path, &empty_refs, "c".copy(tmem), false);
		empty_refs.free();

		symbols::Symbols syms;
		syms.init(tmem);
		defer syms.destroy();
		syms.auto_scan = true;
		syms.known_cards = (usz)project.cards.len();
		List{symbols::Symbol} b1_syms;
		b1_syms.init(tmem);
		b1_syms.push({ .name = "used".copy(tmem), .kind = symbols::SymbolKind.FUNCTION, .line = 1, .column = 3 });
		b1_syms.push({ .name = "unused".copy(tmem), .kind = symbols::SymbolKind.FUNCTION, .line = 2, .column = 3 });
		syms.store((String)b1_path, &b1_syms);
		List{symbols::Symbol} b2_syms;
		b2_syms.init(tmem);
		b2_syms.push({ .name = "helper".copy(tmem), .kind = symbols::SymbolKind.FUNCTION, .line = 1, .column = 3 });
		syms.store((String)b2_path, &b2_syms);
		List{symbols::Symbol} c_syms;
		c_syms.init(tmem);
		c_syms.push({ .name = "other".copy(tmem), .kind = symbols::SymbolKind.FUNCTION, .line = 1, .column = 3 });
		syms.store((String)c_path, &c_syms);

		Connections conns;
		conns.init(tmem);
		defer conns.destroy();
		conns.show();
		conns.refresh(&project, &index, &syms);
		assert(conns.rows.len() == 2);
		assert(conns.rows.get(0).kind == ConnectionRowKind.SECTION);
		assert(conns.rows.get(1).kind == ConnectionRowKind.MODULE);
		assert(conns.rows.get(1).title.compare_to("b") == 0);
		assert(conns.rows.get(1).members.len() == 2);
		assert(conns.selected == 1);
		conns.ensure_details(&project, &syms);
		assert(conns.details.symbols.len() == 1);
		assert(conns.details.symbols.get(0).name.compare_to("used") == 0);
		assert(conns.details.total_usages == 1);
	};
}

fn void test_asset_dependency_kept_without_symbols()
{
	@pool()
	{
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connections-asset");
		defer test_support::temp_dir_cleanup(&tmp);
		Path page_path  = tmp.write_text(tmem, "index.html", "<link rel=\"stylesheet\" href=\"styles.css\">\n");
		Path style_path = tmp.write_text(tmem, "styles.css", "body { color: red; }\n");
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		int page_card = project.append_card((String)page_path, { 0.0f, 0.0f });
		assert(page_card >= 0 && project.append_card((String)style_path, { 100.0f, 0.0f }) >= 0);
		project.focused = page_card;

		imports::ImportIndex index;
		index.init(tmem);
		defer index.destroy();
		List{imports::ImportRef} refs;
		refs.init(tmem);
		refs.push(
			{
				.specifier = "styles.css".copy(tmem),
				.target_path = ((String)style_path).copy(tmem),
				.kind = "href".copy(tmem),
				.resolved = true,
				.line = 0,
			}
		);
		index.store((String)page_path, &refs, "".copy(tmem), false);

		symbols::Symbols syms;
		syms.init(tmem);
		defer syms.destroy();
		syms.auto_scan = true;
		syms.known_cards = (usz)project.cards.len();
		Connections conns;
		conns.init(tmem);
		defer conns.destroy();
		conns.show();
		conns.refresh(&project, &index, &syms);
		assert(conns.rows.len() == 2);
		assert(conns.rows.get(1).kind == ConnectionRowKind.MODULE);
		assert(conns.rows.get(1).title.compare_to("styles.css") == 0);
		conns.ensure_details(&project, &syms);
		assert(conns.details.is_file_dependency());
		assert(conns.details.symbols.len() == 0);
	};
}
fn void test_external_module_fallback_rows_and_local_variable_filtering()
{
	@pool()
	{
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connections-module-fallback");
		defer test_support::temp_dir_cleanup(&tmp);
		Path path_file = tmp.write_text(
			tmem,
			"main.c3",
			"module app;\nimport std::io::path;\nfn void f()\n{\n\tString path = \"x\";\n\tpath = path + \"y\";\n\tpath::Path p = path::temp_directory();\n}\n"
		);
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		int card = project.append_card((String)path_file, { 0.0f, 0.0f });
		assert(card >= 0);
		project.focused = card;
		imports::ImportIndex index;
		index.init(tmem);
		defer index.destroy();
		List{imports::ImportRef} refs;
		refs.init(tmem);
		refs.push(
			{
				.specifier = "std::io::path".copy(tmem),
				.target_path = "",
				.kind = "import".copy(tmem),
				.resolved = false,
				.line = 1,
			}
		);
		index.store((String)path_file, &refs, "app".copy(tmem), false);
		symbols::Symbols syms;
		syms.init(tmem);
		defer syms.destroy();
		syms.auto_scan = true;
		syms.known_cards = (usz)project.cards.len();

		Connections conns;
		conns.init(tmem);
		defer conns.destroy();
		conns.show();
		conns.refresh(&project, &index, &syms);
		assert(conns.rows.len() == 2);
		assert(conns.rows.get(1).title.compare_to("std::io::path") == 0);
		conns.ensure_details(&project, &syms);
		assert(conns.details.symbols.len() == 1);
		assert(conns.details.symbols.get(0).module_fallback);
		assert(conns.detail_rows.len() == 2);
		assert(conns.details.total_usages == 2);
		assert(conns.details.symbols.get(0).usages.get(0).line == 6);

		ConnectionTarget entered = conns.enter_detail_list(&project, &syms);
		assert(!entered.valid);
		assert(conns.focus_level == ConnectionFocusLevel.DETAIL);
		assert(conns.detail_selected == 0);
		ConnectionTarget target = conns.detail_target_for_row(conns.detail_selected);
		assert(target.valid);
		assert(target.path.compare_to((String)path_file) == 0);
		assert(target.line == 6);
	};
}

fn void test_edit_and_import_rescan_refresh_open_panel()
{
	@pool()
	{
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connections-edit-refresh");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(
			tmem,
			"source.c3",
			"module app;\nimport util;\nfn void f()\n{\n\tutil::used();\n}\n"
		);
		Path target_path = tmp.write_text(tmem, "util.c3", "module util;\nfn void used() {}\n");
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		int source_card = project.append_card((String)source_path, { 0.0f, 0.0f });
		assert(source_card >= 0 && project.append_card((String)target_path, { 0.0f, 0.0f }) >= 0);
		project.focused = source_card;
		editor::ensure_buffer(&project.cards[source_card], project.allocator);
		assert(project.cards[source_card].buffer != null && project.cards[source_card].history != null);

		imports::ImportIndex index;
		index.init(tmem);
		defer index.destroy();
		List{imports::ImportRef} refs;
		refs.init(tmem);
		refs.push(
			{
				.specifier = "util".copy(tmem),
				.target_path = ((String)target_path).copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 1,
			}
		);
		index.store((String)source_path, &refs, "app".copy(tmem), false);
		List{imports::ImportRef} empty_refs;
		empty_refs.init(tmem);
		index.store((String)target_path, &empty_refs, "util".copy(tmem), false);
		empty_refs.free();
		symbols::Symbols syms;
		syms.init(tmem);
		defer syms.destroy();
		syms.auto_scan = true;
		syms.known_cards = (usz)project.cards.len();
		List{symbols::Symbol} util_syms;
		util_syms.init(tmem);
		util_syms.push({ .name = "used".copy(tmem), .kind = symbols::SymbolKind.FUNCTION, .line = 1, .column = 3 });
		syms.store((String)target_path, &util_syms);

		Connections conns;
		conns.init(tmem);
		defer conns.destroy();
		conns.show();
		conns.refresh(&project, &index, &syms);
		conns.ensure_details(&project, &syms);
		assert(conns.rows.len() == 2);
		assert(conns.detail_rows.len() == 1);
		assert(conns.member_cache.len() == 1);
		ConnectionRow first_row             = conns.rows.get(1);
		ConnectionMember first_member       = first_row.members.get(0);
		connection_details::Details* cached = conns.cached_member_details(&project, &syms, first_member);
		assert(cached != null && conns.member_cache.len() == 1);
		List{imports::ImporterRef}* importers = conns.importers_for(&index, (String)target_path);
		assert(importers != null && importers.len() == 1);
		assert(importers.get(0).file == 0);
		sz buckets = conns.importer_buckets.len();
		assert(buckets >= 1);
		importers = conns.importers_for(&index, (String)target_path);
		assert(importers != null && conns.importer_buckets.len() == buckets);
		conns.focus_level = ConnectionFocusLevel.DETAIL;
		conns.detail_selected = 0;

		FileCard* card = &project.cards[source_card];
		usz same_len   = card.buffer.length();
		(void)card.history.replace(card.buffer, 0, 6, "modulx", 0.0);
		assert(card.buffer.length() == same_len);
		cached = conns.cached_member_details(&project, &syms, first_member);
		assert(cached != null && conns.member_cache.len() == 2);
		usz len = card.buffer.length();
		(void)card.history.replace(card.buffer, len, 0, "\nfn void g()\n{\n\tutil::used();\n}\n", 0.0);
		index.rescan(&project, source_card);
		conns.refresh(&project, &index, &syms);
		assert(conns.member_cache.len() == 1);
		conns.ensure_details(&project, &syms);
		assert(conns.member_cache.len() == 1);
		assert(conns.rows.len() == 2);
		assert(conns.detail_rows.len() == 2);
		assert(conns.details.total_usages == 2);
		assert(conns.focus_level == ConnectionFocusLevel.DETAIL);
		assert(conns.detail_selected == 0);

		List{imports::ImportRef} no_refs;
		no_refs.init(tmem);
		index.store((String)source_path, &no_refs, "app".copy(tmem), false);
		conns.refresh(&project, &index, &syms);
		assert(conns.rows.len() == 0);
	};
}