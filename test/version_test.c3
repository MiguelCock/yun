module yun::version @test;

import std::collections::object;
import std::encoding::json;
import std::io::path;
import yun::test_support;

fn void test_app_version_matches_project_json()
{
	@pool()
	{
		char[] data     = test_support::read_file(tmem, (Path)"project.json");
		Object*? parsed = json::parse(tmem, (String)data);
		if (catch err = parsed)
		{
			test_support::fail("test setup: project.json is not valid JSON");
			return;
		}
		String? project_version = parsed.get_string("version");
		if (catch err = project_version)
		{
			test_support::fail("test setup: project.json is missing a string version");
			return;
		}
		assert(project_version.compare_to(APP_VERSION) == 0);
	};
}