module yun::ai @test;

import std::io::file;
import std::io::path;
import std::os::env;
import yun::test_support;

fn void test_ai_session_catalog_roundtrip_prune_and_redaction()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-catalog");
		defer test_support::temp_dir_cleanup(&tmp);
		(void)env::clear_var("XDG_CONFIG_HOME");
		assert(env::set_var("XDG_CONFIG_HOME", (String)tmp.path));
		defer (void)env::clear_var("XDG_CONFIG_HOME");

		AiSessionCatalog catalog;
		ai_session_catalog_init(&catalog, tmem);
		defer catalog.destroy();
		catalog.ensure_loaded();
		assert(catalog.entries.len() == 0);

		catalog.upsert(
			"sess-secret sk-catalog-secret-123",
			"custom",
			"/workspace/project-a/",
			"Fix token=sk-catalog-title-secret-123",
			100
		);
		catalog.upsert("sess-old", "opencode", "/workspace/project-b", "Old thread", 10);
		for (int i = 0; i < 80; i++)
		{
			catalog.upsert(
				string::format(tmem, "sess-%d", (long)i),
				"custom",
				string::format(tmem, "/workspace/project-%d/", (long)i),
				string::format(tmem, "Thread %d", (long)i),
				(long)(200 + i)
			);
		}
		assert(catalog.entries.len() == AI_SESSION_CATALOG_MAX_ENTRIES);
		int newest = catalog.find_entry("sess-79", "/workspace/project-79", "custom");
		assert(newest >= 0);
		assert(catalog.entry_at(newest).project_root.compare_to("/workspace/project-79") == 0);
		assert(catalog.find_entry("sess-old", "/workspace/project-b", "opencode") < 0);
		assert(catalog.save());
		Path saved_path = tmp.child(tmem, "yun/ai-sessions-catalog.json");
		long? size      = path::file_size(saved_path);
		if (catch err = size)
		{
			assert(false);
		}
		else
		{
			assert((ulong)size <= (ulong)AI_SESSION_CATALOG_MAX_FILE_BYTES);
		}
		String saved = (String)test_support::read_file(tmem, saved_path);
		assert(saved.contains("sess-79"));
		assert(!saved.contains("sk-catalog-secret"));
		assert(!saved.contains("sk-catalog-title-secret"));

		AiSessionCatalog loaded;
		ai_session_catalog_init(&loaded, tmem);
		defer loaded.destroy();
		loaded.ensure_loaded();
		assert(loaded.entries.len() == AI_SESSION_CATALOG_MAX_ENTRIES);
		assert(loaded.entry_at(0).session_id.compare_to("sess-79") == 0);
		assert(loaded.find_entry("sess-79", "/workspace/project-79/", "custom") == 0);
		loaded.upsert("sess-79", "custom", "/workspace/project-79", "Renamed", 9999);
		assert(loaded.entries.len() == AI_SESSION_CATALOG_MAX_ENTRIES);
		assert(loaded.entry_at(0).title.compare_to("Renamed") == 0);
		loaded.remove("sess-79", "custom", "/workspace/project-79");
		assert(loaded.find_entry("sess-79", "/workspace/project-79", "custom") < 0);
		assert(loaded.save());

		AiSessionCatalog missing;
		ai_session_catalog_init(&missing, tmem);
		defer missing.destroy();
		(void)env::clear_var("XDG_CONFIG_HOME");
		assert(env::set_var("XDG_CONFIG_HOME", (String)tmp.child(tmem, "absent")));
		missing.ensure_loaded();
		assert(missing.entries.len() == 0);
	};
}