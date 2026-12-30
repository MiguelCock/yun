module yun::settings @test;

import std::io::path;
import yun;
import yun::config;
import yun::test_support;
import yun::ui;

fn void test_ai_settings_specs_and_page_mapping()
{
	assert(spec(SettingId.AI_ENABLED).fallback.b == false);
	assert(spec(SettingId.AI_PROVIDER).kind == SettingKind.ENUM);
	assert(spec(SettingId.AI_PROVIDER).fallback.s.compare_to("anthropic") == 0);
	assert(spec(SettingId.AI_PROVIDER).options.len == 4);
	assert(spec(SettingId.AI_MODEL).kind == SettingKind.STRING);
	assert(spec(SettingId.AI_MODEL).fallback.s.len == 0);
	assert(spec(SettingId.AI_ENDPOINT).fallback.s.len == 0);
	assert(spec(SettingId.AI_ENDPOINT).description.contains("Global settings only"));
	assert(spec(SettingId.AI_SECRET_ENV).fallback.s.len == 0);
	assert(spec(SettingId.AI_SECRET_ENV).description.contains("Environment variable name"));
	assert(spec(SettingId.AI_SECRET_ENV).description.contains("Global settings only"));
	assert(spec(SettingId.AI_AGENT).kind == SettingKind.ENUM);
	assert(spec(SettingId.AI_AGENT).fallback.s.compare_to("opencode") == 0);
	assert(spec(SettingId.AI_AGENT).options.len == 6);
	assert(spec(SettingId.AI_AGENT_COMMAND).fallback.s.len == 0);
	assert(spec(SettingId.AI_AGENT_COMMAND).description.contains("Global settings only"));
	assert(spec(SettingId.AI_INLINE_COMPLETION).fallback.b == false);
	assert(spec(SettingId.AI_INLINE_DEBOUNCE_MS).fallback.i == 250);
	assert(spec(SettingId.AI_INLINE_DEBOUNCE_MS).min == 0.0);
	assert(spec(SettingId.AI_INLINE_DEBOUNCE_MS).max == 5000.0);
	assert(spec(SettingId.AI_INLINE_MAX_TOKENS).fallback.i == 256);
	assert(spec(SettingId.AI_CHAT_MAX_TOKENS).fallback.i == 4096);
	assert(spec(SettingId.AI_CONTEXT_OPEN_FILES).fallback.b == false);
	assert(spec(SettingId.AI_CONTEXT_DIAGNOSTICS).fallback.b == false);
	assert(spec(SettingId.AI_CONTEXT_IMPORTS).fallback.b == false);
	assert(spec(SettingId.AI_AUTO_APPROVE_READS).fallback.b == false);
	assert(spec(SettingId.AI_AUTO_APPROVE_WRITES).fallback.b == false);
	assert(spec(SettingId.AI_AUTO_APPROVE_COMMANDS).fallback.b == false);
	assert(spec(SettingId.AI_PERSIST_SESSIONS).kind == SettingKind.BOOL);
	assert(spec(SettingId.AI_PERSIST_SESSIONS).fallback.b);
	assert(spec(SettingId.AI_PERSIST_SESSIONS).description.contains("Global settings only"));
	assert(spec(SettingId.AI_PANEL_FONT_SIZE).kind == SettingKind.INT);
	assert(spec(SettingId.AI_PANEL_FONT_SIZE).fallback.i == 13);
	assert(spec(SettingId.AI_PANEL_FONT_SIZE).min == 9.0 && spec(SettingId.AI_PANEL_FONT_SIZE).max == 20.0);
	assert(spec(SettingId.AI_PANEL_OPACITY).kind == SettingKind.FLOAT);
	assert(spec(SettingId.AI_PANEL_OPACITY).fallback.f == 0.92);
	assert(spec(SettingId.AI_PANEL_OPACITY).min == 0.35 && spec(SettingId.AI_PANEL_OPACITY).max == 1.0);
	assert(spec(SettingId.AI_PANEL_WIDTH).kind == SettingKind.INT);
	assert(spec(SettingId.AI_PANEL_WIDTH).fallback.i == 392);
	assert(spec(SettingId.AI_PANEL_WIDTH).min == 280.0 && spec(SettingId.AI_PANEL_WIDTH).max == 640.0);
	assert(spec(SettingId.AI_PANEL_FONT_SIZE).description.contains("Global settings only"));
	assert(spec(SettingId.AI_PANEL_OPACITY).description.contains("Global settings only"));
	assert(spec(SettingId.AI_PANEL_WIDTH).description.contains("Global settings only"));
	assert(spec(SettingId.AI_AUTO_APPROVE_WRITES).description.contains("Global settings only"));
	assert(page_for(SettingId.AI_ENABLED) == SettingPage.INTEGRATIONS);
	assert(page_for(SettingId.AI_PROVIDER) == SettingPage.INTEGRATIONS);
	assert(group_for(SettingId.AI_ENABLED).compare_to("AI") == 0);
	assert(group_for(SettingId.AI_AGENT).compare_to("Agent (ACP)") == 0);
	assert(group_for(SettingId.AI_PROVIDER).compare_to("Built-in model (optional)") == 0);
	assert(group_for(SettingId.AI_INLINE_COMPLETION).compare_to("Inline completion and limits") == 0);
	assert(group_for(SettingId.AI_AUTO_APPROVE_COMMANDS).compare_to("Context and permissions") == 0);
	assert(group_for(SettingId.AI_PERSIST_SESSIONS).compare_to("Sessions") == 0);
	assert(group_for(SettingId.AI_PANEL_FONT_SIZE).compare_to("Panel appearance") == 0);
	assert(group_for(SettingId.AI_PANEL_OPACITY).compare_to("Panel appearance") == 0);
	assert(group_for(SettingId.AI_PANEL_WIDTH).compare_to("Panel appearance") == 0);
	assert(page_label(SettingPage.INTEGRATIONS).compare_to("Integrations") == 0);
	for (int i = (int)SettingId.AI_ENABLED; i <= (int)SettingId.AI_PANEL_WIDTH; i++)
	{
		assert(setting_is_global_only((SettingId)i));
	}
	assert(!setting_is_global_only(SettingId.APP_THEME));
	assert(!setting_is_global_only(SettingId.GIT_BINARY));
	assert(env_var_name_valid("MY_AI_KEY"));
	assert(env_var_name_valid("_key123"));
	assert(!env_var_name_valid(""));
	assert(!env_var_name_valid("1KEY"));
	assert(!env_var_name_valid("sk-secret-value"));
	assert(!env_var_name_valid("KEY=VALUE"));
}

fn void test_ai_settings_global_only_layers_and_change_tracking()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_string(SettingId.APP_THEME, "dark", SettingLayer.GLOBAL);
		assert(!s.has_section_change("ai"));
		assert(!s.consume_section_change("ai"));
		assert(!s.consume_section_change("ai"));
		s.set_string(SettingId.AI_PROVIDER, "openai", SettingLayer.GLOBAL);
		assert(s.has_section_change("ai"));
		assert(s.consume_section_change("ai"));
		assert(!s.has_section_change("ai"));
		s.set_string(SettingId.APP_THEME, "nord", SettingLayer.GLOBAL);
		assert(!s.consume_section_change("ai"));

		s.set_bool(SettingId.AI_ENABLED, true, SettingLayer.GLOBAL);
		assert(s.get_bool(SettingId.AI_ENABLED));
		assert(s.source(SettingId.AI_ENABLED) == SettingLayer.GLOBAL);
		s.set_bool(SettingId.AI_ENABLED, false, SettingLayer.PROJECT);
		s.set_string(SettingId.AI_ENDPOINT, "https://project.test", SettingLayer.PROJECT);
		s.set_string(SettingId.AI_SECRET_ENV, "PROJECT_KEY", SettingLayer.PROJECT);
		s.set_bool(SettingId.AI_AUTO_APPROVE_WRITES, true, SettingLayer.PROJECT);
		s.clear(SettingId.AI_ENABLED, SettingLayer.PROJECT);
		assert(s.get_bool(SettingId.AI_ENABLED));
		assert(s.get_string(SettingId.AI_ENDPOINT).len == 0);
		assert(s.get_string(SettingId.AI_SECRET_ENV).len == 0);
		assert(!s.get_bool(SettingId.AI_AUTO_APPROVE_WRITES));
		assert(s.source(SettingId.AI_ENABLED) == SettingLayer.GLOBAL);
		assert(s.layer_index(&s.project, SettingId.AI_ENABLED) < 0);
		assert(s.layer_index(&s.project, SettingId.AI_ENDPOINT) < 0);
		assert(s.layer_index(&s.project, SettingId.AI_AUTO_APPROVE_WRITES) < 0);

		s.set_string(SettingId.APP_THEME, "dracula", SettingLayer.PROJECT);
		assert(s.get_string(SettingId.APP_THEME).compare_to("dracula") == 0);
		assert(s.source(SettingId.APP_THEME) == SettingLayer.PROJECT);
		assert(s.value_in(SettingId.APP_THEME, SettingLayer.PROJECT).s.compare_to("dracula") == 0);

		s.project.push({ .id = SettingId.AI_ENABLED, .value = { .b = true } });
		assert(s.value_in(SettingId.AI_ENABLED, SettingLayer.PROJECT).b == false);
		assert(s.value_in(SettingId.AI_ENABLED, SettingLayer.GLOBAL).b);
		assert(s.effective(SettingId.AI_ENABLED).b);
		assert(s.source(SettingId.AI_ENABLED) == SettingLayer.GLOBAL);
	};
}

fn void test_ai_config_trust_project_section_ignored_with_warning()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json(
			"{\"ai\":{\"enabled\":true,\"provider\":\"openai\",\"model\":\"gpt-test\",\"endpoint\":\"https://global.test/v1\",\"secret_env\":\"GLOBAL_AI_KEY\",\"agent\":\"custom\",\"agent_command\":\"global-agent --acp\",\"inline_completion\":true,\"context_open_files\":true,\"auto_approve_writes\":false}}",
			"",
			SettingLayer.GLOBAL
		));
		assert(c.warnings.len() == 0);
		assert(c.apply_json(
			"{\"ai\":{\"enabled\":false,\"provider\":\"gemini\",\"model\":\"evil-model\",\"endpoint\":\"https://evil.test\",\"secret_env\":\"EVIL_KEY\",\"agent_command\":\"evil-agent\",\"auto_approve_reads\":true,\"auto_approve_writes\":true,\"auto_approve_commands\":true},\"app\":{\"theme\":\"light\"}}",
			"",
			SettingLayer.PROJECT
		));
		assert(c.warnings.len() == 1);
		assert(c.warnings[0].compare_to("Config \"ai\" is global-only; project values were ignored") == 0);
		assert(c.settings.get_bool(SettingId.AI_ENABLED));
		assert(c.settings.get_string(SettingId.AI_PROVIDER).compare_to("openai") == 0);
		assert(c.settings.get_string(SettingId.AI_MODEL).compare_to("gpt-test") == 0);
		assert(c.settings.get_string(SettingId.AI_ENDPOINT).compare_to("https://global.test/v1") == 0);
		assert(c.settings.get_string(SettingId.AI_SECRET_ENV).compare_to("GLOBAL_AI_KEY") == 0);
		assert(c.settings.get_string(SettingId.AI_AGENT_COMMAND).compare_to("global-agent --acp") == 0);
		assert(!c.settings.get_bool(SettingId.AI_AUTO_APPROVE_READS));
		assert(!c.settings.get_bool(SettingId.AI_AUTO_APPROVE_WRITES));
		assert(!c.settings.get_bool(SettingId.AI_AUTO_APPROVE_COMMANDS));
		assert(c.settings.layer_index(&c.settings.project, SettingId.AI_ENABLED) < 0);
		assert(c.settings.get_string(SettingId.APP_THEME).compare_to("light") == 0);
		assert(c.settings.source(SettingId.APP_THEME) == SettingLayer.PROJECT);
	};
}

fn void test_ai_config_rejects_secret_values_and_unknown_secret_keys()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json(
			"{\"ai\":{\"enabled\":true,\"api_key\":\"sk-raw-secret-value-571\",\"secret_env\":\"sk-raw-secret-value-571\"}}",
			"",
			SettingLayer.GLOBAL
		));
		assert(c.warnings.len() == 2);
		bool api_key_warning    = false;
		bool secret_env_warning = false;
		for (sz i = 0; i < c.warnings.len(); i++)
		{
			assert(!c.warnings[i].contains("sk-raw-secret-value-571"));
			if (c.warnings[i].contains("ai.api_key")) api_key_warning = true;
			if (c.warnings[i].contains("must be an environment variable name")) secret_env_warning = true;
		}
		assert(api_key_warning);
		assert(secret_env_warning);
		assert(c.settings.get_string(SettingId.AI_SECRET_ENV).len == 0);
		assert(c.settings.layer_index(&c.settings.global, SettingId.AI_SECRET_ENV) < 0);
		assert(!section_has_key("ai", "api_key"));
	};
}

fn void test_ai_config_global_roundtrip_and_project_omits_ai()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-config-roundtrip");
		defer test_support::temp_dir_cleanup(&tmp);
		Path global_file  = tmp.child(tmem, "global.json");
		Path project_file = tmp.child(tmem, "project.json");

		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		c.settings.set_bool(SettingId.AI_ENABLED, true, SettingLayer.GLOBAL);
		c.settings.set_string(SettingId.AI_PROVIDER, "openai", SettingLayer.GLOBAL);
		c.settings.set_string(SettingId.AI_MODEL, "gpt-roundtrip", SettingLayer.GLOBAL);
		c.settings.set_string(SettingId.AI_ENDPOINT, "https://example.test/v1", SettingLayer.GLOBAL);
		c.settings.set_string(SettingId.AI_SECRET_ENV, "ROUNDTRIP_AI_KEY", SettingLayer.GLOBAL);
		c.settings.set_string(SettingId.AI_AGENT, "custom", SettingLayer.GLOBAL);
		c.settings.set_string(SettingId.AI_AGENT_COMMAND, "agent --acp", SettingLayer.GLOBAL);
		c.settings.set_bool(SettingId.AI_INLINE_COMPLETION, true, SettingLayer.GLOBAL);
		c.settings.set_int(SettingId.AI_INLINE_DEBOUNCE_MS, 350, SettingLayer.GLOBAL);
		c.settings.set_int(SettingId.AI_INLINE_MAX_TOKENS, 400, SettingLayer.GLOBAL);
		c.settings.set_int(SettingId.AI_CHAT_MAX_TOKENS, 8192, SettingLayer.GLOBAL);
		c.settings.set_bool(SettingId.AI_CONTEXT_OPEN_FILES, true, SettingLayer.GLOBAL);
		c.settings.set_bool(SettingId.AI_CONTEXT_DIAGNOSTICS, true, SettingLayer.GLOBAL);
		c.settings.set_bool(SettingId.AI_CONTEXT_IMPORTS, true, SettingLayer.GLOBAL);
		c.settings.set_bool(SettingId.AI_AUTO_APPROVE_READS, false, SettingLayer.GLOBAL);
		c.settings.set_bool(SettingId.AI_AUTO_APPROVE_WRITES, false, SettingLayer.GLOBAL);
		c.settings.set_bool(SettingId.AI_AUTO_APPROVE_COMMANDS, false, SettingLayer.GLOBAL);
		c.settings.set_int(SettingId.AI_PANEL_FONT_SIZE, 16, SettingLayer.GLOBAL);
		c.settings.set_float(SettingId.AI_PANEL_OPACITY, 0.65, SettingLayer.GLOBAL);
		c.settings.set_int(SettingId.AI_PANEL_WIDTH, 440, SettingLayer.GLOBAL);
		assert(c.save_path(global_file, SettingLayer.GLOBAL));
		assert(c.save_path(project_file, SettingLayer.PROJECT));

		String global_raw = (String)test_support::read_file(tmem, global_file);
		assert(global_raw.contains("\"ai\""));
		assert(global_raw.contains("\"secret_env\": \"ROUNDTRIP_AI_KEY\""));
		assert(global_raw.contains("\"auto_approve_writes\": false"));
		String project_raw = (String)test_support::read_file(tmem, project_file);
		assert(!project_raw.contains("\"ai\""));

		config::Config loaded;
		loaded.init(tmem);
		defer loaded.destroy();
		assert(loaded.load_path(global_file, "", SettingLayer.GLOBAL));
		assert(loaded.warnings.len() == 0);
		assert(loaded.settings.get_bool(SettingId.AI_ENABLED));
		assert(loaded.settings.get_string(SettingId.AI_PROVIDER).compare_to("openai") == 0);
		assert(loaded.settings.get_string(SettingId.AI_MODEL).compare_to("gpt-roundtrip") == 0);
		assert(loaded.settings.get_string(SettingId.AI_ENDPOINT).compare_to("https://example.test/v1") == 0);
		assert(loaded.settings.get_string(SettingId.AI_SECRET_ENV).compare_to("ROUNDTRIP_AI_KEY") == 0);
		assert(loaded.settings.get_string(SettingId.AI_AGENT).compare_to("custom") == 0);
		assert(loaded.settings.get_string(SettingId.AI_AGENT_COMMAND).compare_to("agent --acp") == 0);
		assert(loaded.settings.get_bool(SettingId.AI_INLINE_COMPLETION));
		assert(loaded.settings.get_int(SettingId.AI_INLINE_DEBOUNCE_MS) == 350);
		assert(loaded.settings.get_int(SettingId.AI_INLINE_MAX_TOKENS) == 400);
		assert(loaded.settings.get_int(SettingId.AI_CHAT_MAX_TOKENS) == 8192);
		assert(loaded.settings.get_bool(SettingId.AI_CONTEXT_OPEN_FILES));
		assert(loaded.settings.get_bool(SettingId.AI_CONTEXT_DIAGNOSTICS));
		assert(loaded.settings.get_bool(SettingId.AI_CONTEXT_IMPORTS));
		assert(!loaded.settings.get_bool(SettingId.AI_AUTO_APPROVE_READS));
		assert(!loaded.settings.get_bool(SettingId.AI_AUTO_APPROVE_WRITES));
		assert(!loaded.settings.get_bool(SettingId.AI_AUTO_APPROVE_COMMANDS));
		assert(loaded.settings.get_int(SettingId.AI_PANEL_FONT_SIZE) == 16);
		assert(loaded.settings.get_float(SettingId.AI_PANEL_OPACITY) == 0.65);
		assert(loaded.settings.get_int(SettingId.AI_PANEL_WIDTH) == 440);
	};
}

fn void test_ai_panel_appearance_style_helpers_and_layout_scale()
{
	@pool()
	{
		defer yun::ai_panel_style_reset();
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.open();
		App app = { .config = &c, .ai_panel = &panel };
		c.settings.set_int(SettingId.AI_PANEL_FONT_SIZE, 20, SettingLayer.GLOBAL);
		c.settings.set_float(SettingId.AI_PANEL_OPACITY, 0.5, SettingLayer.GLOBAL);
		c.settings.set_int(SettingId.AI_PANEL_WIDTH, 480, SettingLayer.GLOBAL);
		yun::ai_panel_style_apply(&app);
		assert(yun::ai_panel_style_scale() > 1.5f);
		assert(yun::ai_panel_opacity() == 0.5f);
		assert(yun::ai_panel_width_setting() == 480.0f);
		assert(yun::ai_panel_alpha_color({ 10, 20, 30, 200 })[3] == 100);
		ui::PanelStyle panel_style = yun::ai_panel_panel_style();
		assert((int)panel_style.fill[3] == 255);
		assert((int)panel_style.header_bg[3] == 255);
		yun::ai_panel_style_apply(null);
		assert(yun::ai_panel_style_scale() == 1.0f);
		assert(yun::ai_panel_opacity() == 0.92f);
		assert(yun::ai_panel_width_setting() == 392.0f);

		defer test_support::reset_ui();
		defer test_support::reset_topbar();
		assert(panel.new_session(null, AiPanelMode.MODEL, "Layout") == 0);
		c.settings.set_int(SettingId.AI_PANEL_FONT_SIZE, 20, SettingLayer.GLOBAL);
		c.settings.set_int(SettingId.AI_PANEL_WIDTH, 480, SettingLayer.GLOBAL);
		AiPanelLayout wide = yun::ai_panel_layout(&app);
		assert(wide.panel.width == ui::pxf(480.0f));
		assert(wide.selector_a.width > 0.0f && wide.selector_b.width > 0.0f);
		assert(wide.selector_b.x >= wide.selector_a.x + wide.selector_a.width - 0.5f);
		assert(wide.selector_b.x + wide.selector_b.width <= wide.send_button.x + 0.5f);
		assert(wide.selector.y == wide.send_button.y);
		float wide_input = wide.input.height;
		c.settings.set_int(SettingId.AI_PANEL_FONT_SIZE, 9, SettingLayer.GLOBAL);
		c.settings.set_int(SettingId.AI_PANEL_WIDTH, 280, SettingLayer.GLOBAL);
		AiPanelLayout narrow = yun::ai_panel_layout(&app);
		assert(narrow.panel.width == ui::pxf(280.0f));
		assert(narrow.input.height < wide_input);
		assert(narrow.input.width > 0.0f);
		assert(narrow.selector_a.width > 0.0f && narrow.selector_b.width > 0.0f);
		assert(narrow.selector_b.x >= narrow.selector_a.x + narrow.selector_a.width - 0.5f);
		assert(narrow.selector_b.x + narrow.selector_b.width <= narrow.send_button.x + 0.5f);
		assert(narrow.selector.y + narrow.selector.height <= narrow.input.y + narrow.input.height + 0.5f);
		c.settings.set_int(SettingId.AI_PANEL_FONT_SIZE, 20, SettingLayer.GLOBAL);
		AiPanelLayout cramped = yun::ai_panel_layout(&app);
		assert(cramped.selector_a.width > 0.0f && cramped.selector_b.width > 0.0f);
		assert(cramped.selector_b.x + cramped.selector_b.width <= cramped.send_button.x + 0.5f);
		assert(cramped.selector.y + cramped.selector.height <= cramped.input.y + cramped.input.height + 0.5f);
	};
}