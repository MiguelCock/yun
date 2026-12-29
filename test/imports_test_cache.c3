module yun::imports @test;

import std::collections::list;
import std::core::dstring;
import std::io::path;
import tree_sitter;
import yun::index_cache;
import yun::language;
import yun::project;
import yun::test_support;

fn void test_import_cache_roundtrip()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-cache");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a = tmp.write_text(tmem, "a.c3", "module a;\nimport b;\n");
		Path b = tmp.write_text(tmem, "b.c3", "module b;\n");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)a, { 0.0f, 0.0f });
		(void)p.append_card((String)b, { 0.0f, 0.0f });

		ImportIndex first;
		first.init(mem);
		first.refresh_card_paths(&p);
		List{ImportRef} refs;
		refs.init(mem);
		refs.push(
			{
				.specifier = "b".copy(mem),
				.target_path = ((String)b).copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.angled = false,
				.line = 1,
				.column = 0,
			}
		);
		first.store((String)a, &refs, "a".copy(mem), false);
		first.save_cache(&p);
		first.destroy();

		ImportIndex second;
		second.init(mem);
		second.refresh_card_paths(&p);
		assert(second.load_cache(&p));
		assert(second.files.len() == 1);
		assert(second.files[0].module_name.compare_to("a") == 0);
		assert(second.files[0].imports.len() == 1);
		assert(second.files[0].imports[0].specifier.compare_to("b") == 0);
		second.destroy();
	};
}

fn void test_import_cache_resolution_is_idempotent()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-cache-idempotent");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a = tmp.write_text(tmem, "a.c3", "module app::app;\nimport app::util;\n");
		Path b = tmp.write_text(tmem, "b.c3", "module app::util;\n");
		Path c = tmp.write_text(tmem, "c.c3", "module app::util;\n");
		Path d = tmp.write_text(tmem, "d.c3", "module app::util;\n");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)a, { 0.0f, 0.0f });
		(void)p.append_card((String)b, { 0.0f, 0.0f });
		(void)p.append_card((String)c, { 0.0f, 0.0f });
		(void)p.append_card((String)d, { 0.0f, 0.0f });

		ImportIndex first;
		first.init(mem);
		first.refresh_card_paths(&p);
		List{ImportRef} refs_a;
		refs_a.init(mem);
		refs_a.push(
			{
				.specifier = "app::util".copy(mem),
				.kind = "import".copy(mem),
				.line = 1,
				.column = 0,
			}
		);
		first.store((String)a, &refs_a, "app::app".copy(mem), false);
		List{ImportRef} refs_b;
		refs_b.init(mem);
		first.store((String)b, &refs_b, "app::util".copy(mem), false);
		List{ImportRef} refs_c;
		refs_c.init(mem);
		first.store((String)c, &refs_c, "app::util".copy(mem), false);
		List{ImportRef} refs_d;
		refs_d.init(mem);
		first.store((String)d, &refs_d, "app::util".copy(mem), false);

		CardImports[] all_files = first.files.entries[0:first.files.len()];
		first.resolve_file(&p, all_files, &first.files[0]);
		assert(first.files[0].imports.len() == 3);
		first.save_cache(&p);
		first.destroy();

		ImportIndex second;
		second.init(mem);
		defer second.destroy();
		second.refresh_card_paths(&p);
		assert(second.load_cache(&p));
		int source_index = -1;
		for (sz i = 0; i < second.files.len(); i++)
		{
			if (second.files[i].path.compare_to((String)a) == 0) source_index = (int)i;
		}
		assert(source_index >= 0);
		CardImports[] loaded_files = second.files.entries[0:second.files.len()];
		for (int pass = 0; pass < 3; pass++)
		{
			second.resolve_file(&p, loaded_files, &second.files[source_index]);
			assert(second.files[source_index].imports.len() == 3);
		}
	};
}


fn void test_import_cache_rejects_inflated_record()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-cache-inflated");
		defer test_support::temp_dir_cleanup(&tmp);

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();

		DString body;
		body.init(mem, 64);
		index_cache::write_string(&body, "a.c3");
		index_cache::write_u64(&body, 0);
		index_cache::write_u64(&body, 0);
		index_cache::write_u8(&body, (char)language::Language.C3);
		index_cache::write_u8(&body, 0);
		index_cache::write_string(&body, "app::app");
		index_cache::write_varint(&body, MAX_CACHED_REFS_PER_FILE + 1);
		String view = body.str_view();
		(void)tmp.make_dir(tmem, ".yun/cache");
		Path cache_path = tmp.child(tmem, ".yun/cache/imports.bin");
		assert(index_cache::save_file(
			mem,
			(String)cache_path,
			IMPORT_CACHE_MAGIC,
			index_cache::query_stamp(),
			1,
			view.ptr[0:view.len]
		));
		body.free();

		ImportIndex index;
		index.init(mem);
		defer index.destroy();
		index.refresh_card_paths(&p);
		assert(!index.load_cache(&p));
	};
}

fn void test_import_worker_extract_cache_reuses_parser_and_queries()
{
	defer shutdown_queries();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-worker-cache");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(tmem, "sample.c3", "module sample::demo;\nimport sample::other;\n");

		List{ImportRef} first;
		first.init(mem);
		String module_name = "";
		bool is_test       = false;
		import_extract_file(mem, (String)source_path, language::Language.C3, &first, &module_name, &is_test);
		assert(first.len() == 1);
		assert(first[0].specifier.compare_to("sample::other") == 0);
		assert(module_name.compare_to("sample::demo") == 0);
		assert(!is_test);
		ImportExtractCache* cache = t_import_extract_cache;
		assert(cache != null);
		TSParser* parser = cache.parsers[(int)language::Language.C3];
		TSQuery* query   = cache.import_queries[(int)language::Language.C3];
		assert(parser != null);
		assert(query != null);
		free_refs(mem, &first);
		first.free();
		if (module_name.len) module_name.free(mem);

		List{ImportRef} second;
		second.init(mem);
		String module_second = "";
		bool is_test_second  = false;
		import_extract_file(mem, (String)source_path, language::Language.C3, &second, &module_second, &is_test_second);
		assert(second.len() == 1);
		assert(module_second.compare_to("sample::demo") == 0);
		assert(t_import_extract_cache == cache);
		assert(cache.parsers[(int)language::Language.C3] == parser);
		assert(cache.import_queries[(int)language::Language.C3] == query);
		free_refs(mem, &second);
		second.free();
		if (module_second.len) module_second.free(mem);
	};
}