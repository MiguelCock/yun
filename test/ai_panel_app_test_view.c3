module yun @test;

import raylib6::rl;
import std::collections::list;
import std::math::geometry;
import yun::input;
import yun::keymap;
import yun::ai;
import yun::canvas;
import yun::commands;
import yun::config;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_app_tabs_scroll_visibility()
{
	@pool()
	{
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		for (int i = 0; i < 16; i++)
		{
			assert(panel.new_session(null, AiPanelMode.AGENT, "") == i);
		}
		AiPanelLayout layout = { };
		layout.tabs = { .x = 0.0f, .y = 0.0f, .width = 360.0f, .height = 28.0f };
		layout.tab_new = { .x = 334.0f, .y = 0.0f, .width = 26.0f, .height = 28.0f };
		int visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, 16);
		assert(visible >= 1 && visible < 16);
		int mask = 0;
		for (int i = 0; i < 16; i++)
		{
			panel.select_session(i);
			ai_panel_tabs_update_scroll(&panel, &layout);
			Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, 16, panel.tabs_scroll);
			assert(tab.width > 0.0f);
			assert(tab.x >= layout.tabs.x);
			assert(tab.x + tab.width <= layout.tab_new.x + 0.5f);
			mask |= 1 << i;
		}
		assert(mask == 0xFFFF);
		panel.select_session(0);
		for (int i = 0; i < 16; i++)
		{
			panel.cycle_session(1);
			assert(panel.selected_session == (i + 1) % 16);
		}
		panel.cycle_session(-1);
		assert(panel.selected_session == 15);
	};
}

fn void test_ai_panel_app_rich_transcript_layout()
{
	@pool()
	{
		defer test_support::reset_ui();
		Theme* t = theme::current();
		AiRichBuilder b;
		ai_rich_init(&b, tmem, t, 220.0f, 13.0f, 8.0f);
		String sample = ai::ai_sanitize_rich_display(
			tmem,
			"# Heading\n\n"
				"Paragraph with **bold**, *italic*, `code`, and [site](https://example.test).\n"
				"Bad [x](javascript:alert(1))\n"
				"- item one\n"
				"1. first ordered\n"
				"> quoted text\n"
				"---\n"
				"```c3\nfn int main() { return 42; }\n```\n"
				"```diff\n@@ -1 +1 @@\n-old\n+new\n```\n"
				"\x1b[1;31mANSI bold red\x1b[0m \x1b[48;2;10;20;30mbg\x1b[0m\n"
				"```\nunclosed streaming fence\n"
		);
		ai_rich_build_text(&b, sample, t.panel_text, 13.0f);
		assert(b.lines.len() > 10);
		AiRichStyle body_style  = ai_rich_make_style(t, t.panel_text, 13.0f, false, false, null, false, t.panel_bg_alt);
		RLColor italic_expected = theme::ensure_contrast(t.syn_attribute, t.panel_bg_alt, 4.5f);
		bool saw_heading        = false;
		bool saw_bold           = false;
		bool saw_italic         = false;
		bool saw_inline_code    = false;
		bool saw_link           = false;
		bool saw_blocked        = false;
		bool saw_bullet         = false;
		bool saw_ordered        = false;
		bool saw_quote          = false;
		bool saw_rule           = false;
		bool saw_code_highlight = false;
		bool saw_diff_bg        = false;
		bool saw_ansi_red       = false;
		bool saw_ansi_bg        = false;
		bool saw_unclosed       = false;
		for (sz li = 0; li < b.lines.len(); li++)
		{
			AiRichLine line = b.lines.get(li);
			if (line.rule) saw_rule = true;
			if (line.quote_bar) saw_quote = true;
			usz first            = line.first_span;
			int code_colors      = 0;
			RLColor last_code_fg = { };
			for (usz si = 0; si < line.span_count; si++)
			{
				usz index = first + si;
				if (index >= (usz)b.spans.len()) break;
				AiRichSpan sp = b.spans.get((sz)index);
				String text   = sp.text;
				if (text.contains("Heading") && sp.bold && sp.size > b.base_size) saw_heading = true;
				if (text.contains("bold") && sp.bold && sp.size <= b.base_size) saw_bold = true;
				if (text.contains(
					"italic"
				) && sp.fg[0]
					== italic_expected[0] && sp.fg[1]
						== italic_expected[1] && sp.fg[2] == italic_expected[2]) saw_italic = true;
				if (text.contains("code") && sp.has_bg) saw_inline_code = true;
				if (text.contains("site") && sp.underline) saw_link = true;
				if (text.contains("blocked")) saw_blocked = true;
				if (line.bullet) saw_bullet = true;
				if (sp.text.compare_to("1.") == 0 || sp.text.compare_to("1. ") == 0) saw_ordered = true;
				if (text.contains("quoted")) saw_quote = true;
				if (text.contains("unclosed")) saw_unclosed = true;
				if (text.contains("fn") || text.contains("return") || text.contains("42"))
				{
					if (last_code_fg[0] != 0
						&& (sp.fg[0] != last_code_fg[0] || sp.fg[1] != last_code_fg[1]
							|| sp.fg[2] != last_code_fg[2])) code_colors++;
					last_code_fg = sp.fg;
				}
				if (sp.has_bg && (text.contains(
					"old"
				) || text.contains(
					"new"
				) || text.contains(
					"@@"
				)) && (sp.bg[0] != t.panel_bg[0] || sp.bg[1] != t.panel_bg[1] || sp.bg[2] != t.panel_bg[2]))
				{
					saw_diff_bg = true;
				}
				if (text.contains(
					"ANSI"
				) && sp.bold && (sp.fg[0] != body_style.fg[0] || sp.fg[1] != body_style.fg[1]
					|| sp.fg[2] != body_style.fg[2])) saw_ansi_red = true;
				if (text.contains("bg") && sp.has_bg) saw_ansi_bg = true;
			}
			if (code_colors > 0) saw_code_highlight = true;
		}
		assert(saw_heading && saw_bold && saw_italic && saw_inline_code);
		assert(saw_link && saw_blocked && saw_bullet && saw_ordered);
		assert(saw_quote && saw_rule && saw_code_highlight && saw_diff_bg);
		assert(saw_ansi_red && saw_ansi_bg && saw_unclosed);
		ai_rich_free(&b);

		AiRichBuilder raw;
		ai_rich_init(&raw, tmem, t, 400.0f, 13.0f, 8.0f);
		ai_rich_build_text(&raw, "Streaming [unsafe](javascript:alert(1)) link", t.panel_text, 13.0f);
		bool raw_blocked = false;
		bool raw_unsafe  = false;
		for (sz li = 0; li < raw.lines.len(); li++)
		{
			AiRichLine line = raw.lines.get(li);
			for (usz si = 0; si < line.span_count; si++)
			{
				AiRichSpan sp = raw.spans.get((sz)(line.first_span + si));
				if (sp.text.contains("blocked")) raw_blocked = true;
				if (sp.text.contains("javascript:")) raw_unsafe = true;
			}
		}
		assert(raw_blocked && !raw_unsafe);
		ai_rich_free(&raw);

		AiRichBuilder wrap;
		ai_rich_init(&wrap, tmem, t, 80.0f, 13.0f, 8.0f);
		ai_rich_build_text(&wrap, "**abcdefghijklmnopqrstuvwxyz** trailing words that wrap", t.panel_text, 13.0f);
		assert(wrap.lines.len() >= 3);
		bool saw_styled_wrap = false;
		for (sz li = 0; li < wrap.lines.len(); li++)
		{
			AiRichLine line = wrap.lines.get(li);
			usz cols        = 0;
			for (usz si = 0; si < line.span_count; si++)
			{
				AiRichSpan sp = wrap.spans.get((sz)(line.first_span + si));
				cols += ai_rich_columns(sp.text);
				if (sp.text.contains("abc") && sp.bold) saw_styled_wrap = true;
			}
			assert(cols <= 11);
		}
		assert(saw_styled_wrap);
		ai_rich_free(&wrap);
	};
}

fn void test_ai_panel_app_display_lines_allocator_cleanup()
{
	@pool()
	{
		List{AiDisplayLine} lines;
		lines.init(mem);
		RLColor color = { 255, 255, 255, 255 };
		ai_panel_append_wrapped(mem, &lines, "one two three four\nsecond line", color, 13.0f, 4);
		assert(lines.len() >= 3);
		for (sz i = 0; i < lines.len(); i++)
		{
			assert(lines.get(i).text.len > 0);
		}
		ai_panel_display_lines_free(&lines, mem);
		assert(lines.len() == 0);
	};
}

fn void test_ai_panel_app_hover_does_not_consume_global_input()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		defer test_support::reset_topbar();
		config::Config config;
		config.init(mem);
		defer config.destroy();
		config.reset();
		keymap::Keymap keys;
		keys.init(mem);
		defer keys.destroy();
		keys.build(&config);
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, "/workspace");
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat") == 0);
		panel.prompt_set("draft");
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = {
			.config = &config,
			.notifier = &notifier,
			.ai = &service,
			.ai_panel = &panel,
		};
		AiPanelLayout layout = ai_panel_layout(&app);
		float x              = layout.panel.x + layout.panel.width * 0.5f;
		float y              = layout.panel.y + layout.panel.height * 0.5f;
		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		assert(current.move_mouse(x, y));
		InputSnapshot hover = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(hover);
		ai_panel_update_focused(&app, 1.0);
		assert(panel.focused && !panel.consumed);
		assert(panel.prompt.compare_to("draft") == 0);

		previous.reset();
		current.reset();
		assert(current.move_mouse(x, y));
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(current.set_key(rl::RLKeyboardKey.P, true));
		InputSnapshot shortcut = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(shortcut);
		ai_panel_update_focused(&app, 1.1);
		assert(panel.focused && !panel.consumed);
		assert(panel.prompt.compare_to("draft") == 0);
		assert(keys.poll(commands::CTX_GLOBAL) == (int)commands::CommandId.SHOW_PALETTE);

		previous.reset();
		current.reset();
		assert(current.move_mouse(x, y));
		assert(current.add_wheel(0.0f, -1.0f));
		InputSnapshot wheel = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(wheel);
		ai_panel_update_focused(&app, 1.2);
		assert(panel.focused && panel.consumed);
		assert(panel.transcript_scroll > 0.0f);
	};
}

fn void test_ai_panel_app_focus_resize_and_restore()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_topbar();
		defer test_support::reset_topbar();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-focus-resize");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		project.init(tmem);
		defer project.destroy();
		String file = (String)tmp.write_text(tmem, "demo.c3", "fn int answer() { return 42; }\n");
		int index   = project.append_card(file, { 10.0f, 20.0f });
		assert(index == 0);
		canvas::Canvas canvas;
		canvas.init();
		canvas.target.target = { 100.0f, 200.0f };
		canvas.target.zoom = 2.0f;
		canvas.camera = canvas.target;
		assert(project.begin_focus(0, &canvas));
		defer project.end_focus(&canvas);
		Rect saved_rect               = project.focus_saved_rect;
		RLVector2 saved_camera_target = project.focus_saved_camera.target;
		RLVector2 saved_target        = project.focus_saved_target.target;
		RLVector2 normal_size         = project::focus_card_size_for(canvas.focus_base_rect(0));
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.visible = true;
		App app = {
			.project = &project,
			.canvas = &canvas,
			.ai_panel = &panel,
		};
		focus_layout_sync(&app);
		Rect panel_rect = ai_panel_panel_rect(&app);
		assert(project.focus_right_obstacle == panel_rect.x);
		assert(project.focus_saved_rect.x == saved_rect.x && project.focus_saved_rect.width == saved_rect.width);
		assert(project.focus_saved_camera.target[0] == saved_camera_target[0]
			&& project.focus_saved_camera.target[1] == saved_camera_target[1]);
		assert(project.focus_saved_target.target[0] == saved_target[0]
			&& project.focus_saved_target.target[1] == saved_target[1]);
		Rect usable          = { .x = 0.0f, .y = 34.0f, .width = 1280.0f, .height = 686.0f };
		Rect workspace_panel = { .x = 884.0f, .y = 38.0f, .width = 392.0f, .height = 678.0f };
		float margin         = project::focus_margin_for(usable);
		RLVector2 natural    = project::focus_card_size_for_reserved(usable, 0.0f);
		Rect fitted          = project::focus_layout_rect(usable, natural[0], natural[1], 0.0f, workspace_panel.x);
		assert(fitted.width < natural[0]);
		assert(fitted.x >= margin - 0.001f);
		assert(fitted.x + fitted.width <= workspace_panel.x - margin + 0.001f);
		assert(fitted.height == natural[1]);
		Rect with_minimap = project::focus_layout_rect(usable, natural[0], natural[1], 0.0f, workspace_panel.x);
		assert(with_minimap.width <= fitted.width);
		panel.visible = false;
		focus_layout_sync(&app);
		assert(project.focus_right_obstacle == 0.0f);
		project.end_focus(&canvas);
		assert(project.cards[0].rect.x == saved_rect.x && project.cards[0].rect.width == saved_rect.width);
		assert(canvas.camera.target[0] == saved_camera_target[0] && canvas.camera.target[1] == saved_camera_target[1]);
		assert(canvas.target.target[0] == saved_target[0] && canvas.target.target[1] == saved_target[1]);
	};
}