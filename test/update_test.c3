module yun::update @test;

import std::io::path;
import std::thread;
import yun::config;
import yun::settings;
import yun::test_support;

fn void test_semver_parse()
{
	SemVersion v;
	assert(semver_parse("0.7.2", &v));
	assert(v.major == 0 && v.minor == 7 && v.patch == 2);
	assert(!v.has_prerelease);
	assert(semver_parse("v1.2.3", &v));
	assert(v.major == 1 && v.minor == 2 && v.patch == 3);
	assert(!v.has_prerelease);
	assert(semver_parse("2.0.0-alpha.1+build.5", &v));
	assert(v.major == 2 && v.minor == 0 && v.patch == 0);
	assert(v.has_prerelease);
	assert(v.prerelease.compare_to("alpha.1") == 0);
	assert(semver_parse("1.0.0+build.meta", &v));
	assert(!v.has_prerelease);
	assert(!semver_parse("", &v));
	assert(!semver_parse("1", &v));
	assert(!semver_parse("1.2", &v));
	assert(!semver_parse("1.2.3.4", &v));
	assert(!semver_parse("01.2.3", &v));
	assert(!semver_parse("1.02.3", &v));
	assert(!semver_parse("1.2.03", &v));
	assert(!semver_parse("1.2.x", &v));
	assert(!semver_parse("1.2.3-", &v));
	assert(!semver_parse("1.2.3-alpha..1", &v));
	assert(!semver_parse("1.2.3-alpha.01", &v));
	assert(!semver_parse("1.2.3+", &v));
	assert(!semver_parse("v", &v));
}

fn void test_semver_compare()
{
	int cmp = 0;
	assert(version_compare("0.7.2", "v0.7.2", &cmp) && cmp == 0);
	assert(version_compare("0.8.0", "0.7.2", &cmp) && cmp == 1);
	assert(version_compare("0.7.2", "0.8.0", &cmp) && cmp == -1);
	assert(version_compare("1.0.0", "0.99.99", &cmp) && cmp == 1);
	assert(version_compare("1.0.0-alpha", "1.0.0", &cmp) && cmp == -1);
	assert(version_compare("1.0.0", "1.0.0-rc.1", &cmp) && cmp == 1);
	assert(version_compare("1.0.0-alpha", "1.0.0-alpha.1", &cmp) && cmp == -1);
	assert(version_compare("1.0.0-alpha.1", "1.0.0-alpha.beta", &cmp) && cmp == -1);
	assert(version_compare("1.0.0-alpha.beta", "1.0.0-beta", &cmp) && cmp == -1);
	assert(version_compare("1.0.0-beta.2", "1.0.0-beta.11", &cmp) && cmp == -1);
	assert(version_compare("1.0.0-beta.11", "1.0.0-rc.1", &cmp) && cmp == -1);
	assert(version_compare("1.0.0+build.1", "1.0.0+build.2", &cmp) && cmp == 0);
	assert(version_compare("1.0.0-2", "1.0.0-10", &cmp) && cmp == -1);
	assert(version_compare("1.0.0-1", "1.0.0-alpha", &cmp) && cmp == -1);
	assert(!version_compare("bad", "1.0.0", &cmp));
	assert(!version_compare("1.0.0", "bad", &cmp));
}

fn void test_release_json_parse()
{
	String json = "{\"tag_name\":\"v0.8.0\",\"html_url\":\"https://github.com/MiguelCock/yun/releases/tag/v0.8.0\",\"body\":\"notes\"}";
	String tag  = "";
	String url  = "";
	assert(release_json_parse(mem, json, &tag, &url));
	assert(tag.compare_to("v0.8.0") == 0);
	assert(url.compare_to("https://github.com/MiguelCock/yun/releases/tag/v0.8.0") == 0);
	tag.free(mem);
	url.free(mem);

	assert(!release_json_parse(mem, "{\"tag_name\":\"v0.8.0\"}", &tag, &url));
	assert(!release_json_parse(
		mem,
		"{\"html_url\":\"https://github.com/MiguelCock/yun/releases/tag/v0.8.0\"}",
		&tag,
		&url
	));
	assert(!release_json_parse(
		mem,
		"{\"tag_name\":\"bad\",\"html_url\":\"https://github.com/MiguelCock/yun/releases/tag/bad\"}",
		&tag,
		&url
	));
	assert(!release_json_parse(
		mem,
		"{\"tag_name\":\"v0.8.0\",\"html_url\":\"http://github.com/MiguelCock/yun/releases/tag/v0.8.0\"}",
		&tag,
		&url
	));
	assert(!release_json_parse(
		mem,
		"{\"tag_name\":\"v0.8.0\",\"html_url\":\"https://example.com/releases/tag/v0.8.0\"}",
		&tag,
		&url
	));
	assert(!release_json_parse(mem, "not json", &tag, &url));
	assert(!release_json_parse(mem, "[]", &tag, &url));
	assert(tag.len == 0 && url.len == 0);
}

fn void test_update_policy()
{
	assert(update_backoff_seconds(0) == CHECK_INTERVAL_SECONDS);
	assert(update_backoff_seconds(1) == BACKOFF_FIRST_SECONDS);
	assert(update_backoff_seconds(2) == BACKOFF_SECOND_SECONDS);
	assert(update_backoff_seconds(3) == BACKOFF_MAX_SECONDS);
	assert(update_backoff_seconds(9) == BACKOFF_MAX_SECONDS);
	assert(update_next_failures(-1) == 1);
	assert(update_next_failures(0) == 1);
	assert(update_next_failures(2) == 3);
	assert(update_next_failures(3) == 3);

	assert(update_due(1000, 0, 0));
	assert(update_due(1000, 5000, 0));
	long base = 1000000000;
	assert(!update_due(base + CHECK_INTERVAL_SECONDS - 1, base, 0));
	assert(update_due(base + CHECK_INTERVAL_SECONDS, base, 0));
	assert(!update_due(base + BACKOFF_FIRST_SECONDS - 1, base, 1));
	assert(update_due(base + BACKOFF_FIRST_SECONDS, base, 1));
	assert(!update_due(base + BACKOFF_SECOND_SECONDS - 1, base, 2));
	assert(update_due(base + BACKOFF_SECOND_SECONDS, base, 2));
	assert(!update_due(base + BACKOFF_MAX_SECONDS - 1, base, 3));
	assert(update_due(base + BACKOFF_MAX_SECONDS, base, 3));
}

fn void test_update_current_and_dismissed()
{
	assert(update_newer_than_current("v0.8.0"));
	assert(update_newer_than_current("1.0.0"));
	assert(!update_newer_than_current("v0.7.2"));
	assert(!update_newer_than_current("v0.7.1"));
	assert(!update_newer_than_current("bad"));
	assert(update_dismissed_covers("v0.8.0", "0.8.0"));
	assert(update_dismissed_covers("0.8.1", "v0.8.0"));
	assert(!update_dismissed_covers("v0.8.0", "v0.8.1"));
	assert(!update_dismissed_covers("", "v0.8.0"));
	assert(!update_dismissed_covers("bad", "v0.8.0"));
}

fn void test_config_update_state_layering()
{
	Config c;
	c.init(mem);
	c.reset();
	defer c.destroy();
	assert(c.apply_json(
		"{\"updates\":{\"last_update_check\":123,\"failures\":2,\"available_version\":\"v0.8.0\",\"release_url\":\"https://github.com/MiguelCock/yun/releases/tag/v0.8.0\",\"dismissed_version\":\"v0.7.0\"}}",
		"",
		settings::SettingLayer.GLOBAL
	));
	assert(c.update_last_check == 123);
	assert(c.update_failures == 2);
	assert(c.update_available_version.compare_to("v0.8.0") == 0);
	assert(c.update_release_url.compare_to("https://github.com/MiguelCock/yun/releases/tag/v0.8.0") == 0);
	assert(c.update_dismissed_version.compare_to("v0.7.0") == 0);
	assert(c.warnings.len() == 0);

	assert(c.apply_json("{\"updates\":{\"last_update_check\":5}}", "", settings::SettingLayer.PROJECT));
	assert(c.update_last_check == 123);
	assert(c.warnings.len() == 1);

	assert(c.apply_json("{\"app\":{\"updates_enabled\":true}}", "", settings::SettingLayer.GLOBAL));
	assert(c.settings.get_bool(settings::SettingId.APP_UPDATES_ENABLED));
	assert(c.apply_json("{\"app\":{\"updates_enabled\":false}}", "", settings::SettingLayer.PROJECT));
	assert(c.settings.get_bool(settings::SettingId.APP_UPDATES_ENABLED));
	assert(c.warnings.len() == 2);

	assert(c.apply_json(
		"{\"updates\":{\"last_update_check\":\"bad\",\"failures\":-4,\"dismissed_version\":5,\"unknown\":1}}",
		"",
		settings::SettingLayer.GLOBAL
	));
	assert(c.update_last_check == 123);
	assert(c.update_failures == 0);
	assert(c.update_dismissed_version.compare_to("v0.7.0") == 0);
	assert(c.warnings.len() == 5);
}

fn void test_notice_visibility()
{
	Config c;
	c.init(mem);
	c.reset();
	defer c.destroy();
	String url = "https://github.com/MiguelCock/yun/releases/tag/v0.8.0";
	c.set_update_available("v0.8.0", url);
	assert(!notice_visible(&c));
	c.settings.set_bool(settings::SettingId.APP_UPDATES_ENABLED, true, settings::SettingLayer.GLOBAL);
	assert(notice_visible(&c));
	c.set_update_dismissed("v0.8.0");
	assert(!notice_visible(&c));
	c.set_update_dismissed("v0.7.0");
	assert(notice_visible(&c));
	c.set_update_available("v0.8.1", "https://example.com/bad");
	assert(!notice_visible(&c));
	c.set_update_available("v0.7.2", url);
	assert(!notice_visible(&c));
	c.set_update_available("v0.8.0", url);
	assert(notice_visible(&c));
}

fn void test_update_check_worker_success_and_failure()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "update-worker");
		defer test_support::temp_dir_cleanup(&tmp);
		String ok_script = "#!/bin/sh\nprintf '{\"tag_name\":\"v0.8.0\",\"html_url\":\"https://github.com/MiguelCock/yun/releases/tag/v0.8.0\"}'\n";
		Path ok_path     = tmp.write_text(tmem, "ok.sh", ok_script);
		assert(test_support::chmod_path((String)ok_path, 0o755) == 0);
		Path fail_path = tmp.write_text(tmem, "fail.sh", "#!/bin/sh\nexit 22\n");
		assert(test_support::chmod_path((String)fail_path, 0o755) == 0);

		Config c;
		c.init(mem);
		c.reset();
		defer c.destroy();
		c.settings.set_bool(settings::SettingId.APP_UPDATES_ENABLED, true, settings::SettingLayer.GLOBAL);

		UpdateCheck check;
		check.init(mem);
		defer check.destroy();
		check.set_curl_path((String)ok_path);
		assert(check.request_manual(&c, 1000) == UpdateManualResult.STARTED);
		UpdateEvent event = UpdateEvent.NONE;
		for (int attempt = 0; attempt < 1000 && event == UpdateEvent.NONE; attempt++)
		{
			event = check.tick(&c, 1001, true);
			if (event == UpdateEvent.NONE) thread::sleep_ms(2);
		}
		assert(event == UpdateEvent.MANUAL_AVAILABLE);
		assert(!check.worker_running);
		assert(c.update_last_check == 1001);
		assert(c.update_failures == 0);
		assert(c.update_available_version.compare_to("v0.8.0") == 0);
		assert(notice_visible(&c));

		check.set_curl_path((String)fail_path);
		assert(check.request_manual(&c, 2000) == UpdateManualResult.STARTED);
		event = UpdateEvent.NONE;
		for (int attempt = 0; attempt < 1000 && event == UpdateEvent.NONE; attempt++)
		{
			event = check.tick(&c, 2001, true);
			if (event == UpdateEvent.NONE) thread::sleep_ms(2);
		}
		assert(event == UpdateEvent.MANUAL_FAILED);
		assert(!check.worker_running);
		assert(c.update_last_check == 2001);
		assert(c.update_failures == 1);
		assert(c.update_available_version.compare_to("v0.8.0") == 0);
		assert(check.error().compare_to("Update check failed") == 0);

		c.update_failures = 0;
		c.update_last_check = 0;
		check.set_curl_path((String)ok_path);
		assert(check.tick(&c, 3000, true) == UpdateEvent.NONE);
		for (int attempt = 0; attempt < 1000 && c.update_last_check != 3001; attempt++)
		{
			assert(check.tick(&c, 3001, true) == UpdateEvent.NONE);
			if (c.update_last_check != 3001) thread::sleep_ms(2);
		}
		assert(c.update_last_check == 3001);
		assert(c.update_failures == 0);
		assert(!check.worker_running);
		assert(check.tick(&c, 3002, true) == UpdateEvent.NONE);
		assert(!check.worker_running);
	};
}

fn void test_update_check_disabled_and_no_network()
{
	UpdateCheck check;
	check.init(mem);
	defer check.destroy();
	Config c;
	c.init(mem);
	c.reset();
	defer c.destroy();
	assert(check.request_manual(&c, 100) == UpdateManualResult.DISABLED);
	assert(check.tick(&c, 100, true) == UpdateEvent.NONE);
	assert(!check.worker_running);
	c.settings.set_bool(settings::SettingId.APP_UPDATES_ENABLED, true, settings::SettingLayer.GLOBAL);
	assert(!check.open_url(""));
	assert(!check.open_url("https://example.com/releases/tag/v1.0.0"));
	assert(check.tick(&c, 100, false) == UpdateEvent.NONE);
	assert(!check.worker_running);
}