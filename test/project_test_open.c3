module yun::project @test;

import std::io::path;
import yun::editor;
import yun::language;
import yun::lsp;
import yun::test_support;

macro bool lsp_has_doc(lsp_state_value, path)
{
	for (sz i = 0; i < lsp_state_value.docs.len(); i++)
	{
		if (lsp_state_value.docs[i].path.compare_to(path) == 0) return true;
	}
	return false;
}

fn void test_rename_card_updates_lsp_highlight_and_markdown_state()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-rename-state");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir     = tmp.path;
		Path c3_file = tmp.write_text(tmem, "a.c3", "fn int main() { return 0; }\n");
		Path md_file = tmp.write_text(tmem, "notes.md", "# Title\n\nbody\n");

		test_support::reset_lsp();
		defer test_support::reset_lsp();
		lsp::Lsp lsp_state;
		lsp_state.init(tmem, null);
		defer lsp_state.destroy();
		lsp::lsp_set_active(&lsp_state);

		Project p;
		test_support::init_project(&p, tmem, dir);
		defer p.destroy();
		int c3_index = p.add_card((String)c3_file, { 0.0f, 0.0f });
		int md_index = p.add_card((String)md_file, { 100.0f, 0.0f });
		assert(c3_index >= 0 && md_index >= 0);
		editor::ensure_buffer(&p.cards[c3_index], p.allocator);
		editor::ensure_buffer(&p.cards[md_index], p.allocator);
		assert(p.cards[c3_index].buffer != null);
		assert(p.cards[c3_index].highlight != null);
		assert(p.cards[c3_index].highlight.language == language::Language.C3);
		assert(p.cards[c3_index].view == null);
		assert(p.cards[md_index].buffer != null);
		assert(p.cards[md_index].highlight != null);
		assert(p.cards[md_index].view != null);
		assert(lsp_has_doc(lsp_state, (String)c3_file));
		assert(lsp_has_doc(lsp_state, (String)md_file));

		Path old_c3 = p.cards[c3_index].path.copy(tmem);
		assert(p.rename_card(c3_index, "a.md"));
		Path new_c3 = tmp.child(tmem, "a.md");
		assert(((String)p.cards[c3_index].path).compare_to((String)new_c3) == 0);
		assert(p.cards[c3_index].name.compare_to("a.md") == 0);
		assert(!path::exists(old_c3));
		assert(path::exists(new_c3));
		assert(!lsp_has_doc(lsp_state, (String)old_c3));
		assert(lsp_has_doc(lsp_state, (String)new_c3));
		assert(p.cards[c3_index].highlight != null);
		assert(p.cards[c3_index].highlight.language == language::Language.MARKDOWN);
		assert(p.cards[c3_index].view != null);

		Path old_md = p.cards[md_index].path.copy(tmem);
		assert(p.rename_card(md_index, "notes.txt"));
		Path new_md = tmp.child(tmem, "notes.txt");
		assert(((String)p.cards[md_index].path).compare_to((String)new_md) == 0);
		assert(p.cards[md_index].name.compare_to("notes.txt") == 0);
		assert(!path::exists(old_md));
		assert(path::exists(new_md));
		assert(!lsp_has_doc(lsp_state, (String)old_md));
		assert(!lsp_has_doc(lsp_state, (String)new_md));
		assert(p.cards[md_index].highlight == null);
		assert(p.cards[md_index].view == null);
	};
}

fn void test_move_card_to_folder_updates_lsp_and_path_state()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-move-card-state");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir     = tmp.path;
		Path sub     = tmp.make_dir(tmem, "sub");
		Path c3_file = tmp.write_text(tmem, "a.c3", "fn int main() { return 0; }\n");
		Path md_file = tmp.write_text(tmem, "notes.md", "# Title\n\nbody\n");

		test_support::reset_lsp();
		defer test_support::reset_lsp();
		lsp::Lsp lsp_state;
		lsp_state.init(tmem, null);
		defer lsp_state.destroy();
		lsp::lsp_set_active(&lsp_state);

		Project p;
		test_support::init_project(&p, tmem, dir);
		defer p.destroy();
		int folder   = p.add_folder((String)sub, ROOT_FOLDER);
		int c3_index = p.add_card((String)c3_file, { 0.0f, 0.0f });
		int md_index = p.add_card((String)md_file, { 100.0f, 0.0f });
		assert(c3_index >= 0 && md_index >= 0);
		editor::ensure_buffer(&p.cards[c3_index], p.allocator);
		editor::ensure_buffer(&p.cards[md_index], p.allocator);
		assert(lsp_has_doc(lsp_state, (String)c3_file));
		assert(lsp_has_doc(lsp_state, (String)md_file));

		Path old_c3 = p.cards[c3_index].path.copy(tmem);
		assert(p.move_card_to_folder(c3_index, folder));
		Path new_c3 = tmp.child(tmem, "sub/a.c3");
		assert(((String)p.cards[c3_index].path).compare_to((String)new_c3) == 0);
		assert(p.cards[c3_index].name.compare_to("a.c3") == 0);
		assert(p.cards[c3_index].folder == folder);
		assert(!path::exists(old_c3));
		assert(path::exists(new_c3));
		assert(!lsp_has_doc(lsp_state, (String)old_c3));
		assert(lsp_has_doc(lsp_state, (String)new_c3));
		assert(p.cards[c3_index].highlight != null);
		assert(p.cards[c3_index].highlight.language == language::Language.C3);
		assert(p.folders[folder].card_count == 1);

		Path old_md = p.cards[md_index].path.copy(tmem);
		assert(p.cards[md_index].view != null);
		p.cards[md_index].view.dirty = false;
		assert(p.move_card_to_folder(md_index, folder));
		Path new_md = tmp.child(tmem, "sub/notes.md");
		assert(((String)p.cards[md_index].path).compare_to((String)new_md) == 0);
		assert(p.cards[md_index].name.compare_to("notes.md") == 0);
		assert(p.cards[md_index].folder == folder);
		assert(!path::exists(old_md));
		assert(path::exists(new_md));
		assert(!lsp_has_doc(lsp_state, (String)old_md));
		assert(lsp_has_doc(lsp_state, (String)new_md));
		assert(p.cards[md_index].view != null);
		assert(p.cards[md_index].view.dirty);
		assert(p.folders[folder].card_count == 2);
	};
}

fn void test_open_skips_quoted_and_normalized_submodules()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-submodules-normalized");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		(void)tmp.write_text(tmem, "real.c3", "x");
		(void)tmp.make_dir(tmem, "lib/lua54.c3l");
		(void)tmp.write_text(tmem, "lib/lua54.c3l/inner.c3", "x");
		(void)tmp.make_dir(tmem, "foo");
		(void)tmp.write_text(tmem, "foo/inner.c3", "x");
		(void)tmp.make_dir(tmem, "bar/baz");
		(void)tmp.write_text(tmem, "bar/baz/inner.c3", "x");

		String modules_text = "[submodule \"lua\"]\n\tpath = \"lib/lua54.c3l\"\n\turl = x\n"
			"[submodule \"foo\"]\n\tpath = ./foo/\n\turl = y\n"
			"[submodule \"bar\"]\n\tpath = \"./bar/baz/\"\n\turl = z\n";
		(void)tmp.write_text(tmem, ".gitmodules", modules_text);

		Project p;
		p.init(tmem);
		defer p.destroy();
		assert(p.open((String)dir));
		assert(p.cards.len() == 1);
		assert(((String)p.cards[0].path).compare_to((String)tmp.child(tmem, "real.c3")) == 0);
		assert(p.folder_by_path((String)tmp.child(tmem, "lib/lua54.c3l")) == ROOT_FOLDER);
		assert(p.folder_by_path((String)tmp.child(tmem, "foo")) == ROOT_FOLDER);
		assert(p.folder_by_path((String)tmp.child(tmem, "bar/baz")) == ROOT_FOLDER);

		Project all;
		all.init(tmem);
		defer all.destroy();
		all.skip_nested_repos = false;
		assert(all.open((String)dir));
		assert(all.cards.len() == 4);
	};
}

fn void test_open_scans_directory()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-open-scan");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir    = tmp.path;
		Path src    = tmp.make_dir(tmem, "src");
		Path subdir = tmp.make_dir(tmem, "src/sub");
		(void)tmp.write_text(tmem, "README.md", "x");
		(void)tmp.write_text(tmem, "src/a.c3", "x");
		(void)tmp.write_text(tmem, "src/sub/b.c3", "x");

		Project p;
		p.init(tmem);
		assert(p.open((String)dir));
		assert(p.cards.len() == 3);
		assert(p.folders.len() == 2);
		assert(p.folder_by_path((String)src) >= 0);
		assert(p.folder_by_path((String)subdir) >= 0);

		// opened with every folder collapsed, and cached membership matches folder_for
		for (sz i = 0; i < p.folders.len(); i++)
		{
			assert(p.folders[i].collapsed);
		}
		for (sz i = 0; i < p.cards.len(); i++)
		{
			assert(p.cards[i].folder == p.folder_for((String)p.cards[i].path));
		}
	};
}

fn void test_open_prunes_ignored_dirs()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-prune");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;

		String[] ignored_dirs = { "node_modules", "build", "out", ".git", "src" };
		foreach (String name : ignored_dirs)
		{
			String file = string::format(tmem, "%s/file.txt", name);
			(void)tmp.write_text(tmem, file, "x");
		}
		(void)tmp.write_text(tmem, "root.txt", "x");

		Project p;
		p.init(tmem);
		assert(p.open((String)dir));
		assert(p.cards.len() == 2);
		assert(p.folders.len() == 1);

		Path src = tmp.child(tmem, "src");
		assert(p.folder_by_path((String)src) >= 0);

		Path ignored = tmp.child(tmem, "node_modules");
		assert(p.folder_by_path((String)ignored) == ROOT_FOLDER);

		for (sz i = 0; i < p.cards.len(); i++)
		{
			String path = (String)p.cards[i].path;
			assert(!path.contains("node_modules"));
			assert(p.cards[i].folder == p.folder_for(path));
		}
	};
}

fn void test_open_skips_submodules()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-submodules");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		(void)tmp.write_text(tmem, "real.c3", "x");

		(void)tmp.make_dir(tmem, "nested");
		(void)tmp.write_text(tmem, "nested/.git", "x");
		(void)tmp.write_text(tmem, "nested/inner.c3", "x");

		(void)tmp.make_dir(tmem, "vendorsub");
		(void)tmp.write_text(tmem, "vendorsub/lib.c3", "x");

		String modules_text = "[submodule \"vendorsub\"]\n\tpath = vendorsub\n\turl = x\n";
		(void)tmp.write_text(tmem, ".gitmodules", modules_text);

		Project p;
		p.init(tmem);
		assert(p.open((String)dir));
		assert(p.cards.len() == 1);
		assert(p.folders.len() == 0);

		Project p2;
		p2.init(tmem);
		p2.skip_nested_repos = false;
		assert(p2.open((String)dir));
		assert(p2.cards.len() == 3);
	};
}