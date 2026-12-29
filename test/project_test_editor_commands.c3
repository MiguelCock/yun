module yun::project @test;

import yun::card;
import yun::config;
import yun::editor_test_helpers;
import yun::keymap;
import yun::markdown;
import yun::settings;
import yun::test_support;

fn void test_editor_clipboard_commands_and_routing()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-clipboard");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "clip.c3", "alpha\nbeta\ngamma");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		card.selection_anchor = 0;
		card.cursor = 5;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+C", &changed);
		assert(!changed);
		assert(p.clipboard.compare_to("alpha") == 0);

		card.selection_anchor = 6;
		card.cursor = 10;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+X", &changed);
		assert(changed);
		assert(p.clipboard.compare_to("beta") == 0);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha\n\ngamma") == 0);
		assert(card.cursor == 6 && card.selection_anchor == 6);
		assert(card.dirty);

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+V", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha\nbeta\ngamma") == 0);
		assert(card.cursor == 10 && card.selection_anchor == 10);

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+A", &changed);
		assert(!changed);
		assert(card.selection_anchor == 0 && card.cursor == card.buffer.length());

		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+C", &changed);
		assert(p.clipboard.compare_to("alpha\n") == 0);

		card.selection_anchor = 7;
		card.cursor = 7;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+X", &changed);
		assert(changed);
		assert(p.clipboard.compare_to("beta\n") == 0);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha\ngamma") == 0);
		assert(card.cursor == 6 && card.selection_anchor == 6);

		p.set_clipboard("x\r\ny");
		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+V", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("x\nyalpha\ngamma") == 0);
		assert(card.cursor == 3);
	};
}

fn void test_editor_transaction_commit_marks_markdown_and_highlight()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-commit");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "note.md", "# Title\n");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		assert(card.view != null && card.highlight != null);
		markdown::view_ensure(card.view, card.buffer, 200.0f, 8.0f, 16.0f, 16.0f);
		card.highlight.ensure_parsed();
		card.dirty = false;
		card.highlight.dirty = false;
		card.view.dirty = false;
		card.cursor = card.buffer.length();
		card.selection_anchor = card.cursor;
		bool changed = false;
		editor_test_helpers::type_editor_text(&p, &km, "x", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("# Title\nx") == 0);
		assert(card.dirty);
		assert(card.highlight.dirty);
		assert(card.view.dirty);
		assert(card.cursor == card.buffer.length());

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Z", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("# Title\n") == 0);
		card.highlight.ensure_parsed();
		card.view.dirty = false;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Y", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("# Title\nx") == 0);
		assert(card.highlight.dirty);
		assert(card.view.dirty);
	};
}

fn void test_editor_keymap_rebind_and_typing_routes()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-keymap");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "keys.c3", "alpha beta");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		card.selection_anchor = 0;
		card.cursor = 5;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+C", &changed);
		assert(p.clipboard.compare_to("alpha") == 0);

		assert(cfg.apply_json("{\"keymap\":{\"copy\":\"Ctrl+Shift+C\"}}", "", settings::SettingLayer.GLOBAL));
		km.build(&cfg);
		p.set_clipboard("unchanged");
		card.selection_anchor = 0;
		card.cursor = 5;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+C", &changed);
		assert(p.clipboard.compare_to("unchanged") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Shift+C", &changed);
		assert(p.clipboard.compare_to("alpha") == 0);

		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::type_editor_text(&p, &km, "X", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xalpha beta") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Z", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha beta") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Y", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xalpha beta") == 0);

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+End", &changed);
		assert(card.cursor == card.buffer.length());
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Home", &changed);
		assert(card.cursor == 0);
	};
}

fn void test_editor_auto_pairs_and_line_ops_via_keyboard()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-pairs");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "pairs.c3", "");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		editor_test_helpers::type_editor_text(&p, &km, "(", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("()") == 0);
		assert(card.cursor == 1 && card.selection_anchor == 1);
		editor_test_helpers::press_editor_chord(&p, &km, "Backspace", &changed);
		assert(changed);
		assert(card.buffer.length() == 0 && card.cursor == 0);
		editor_test_helpers::type_editor_text(&p, &km, "(", &changed);
		editor_test_helpers::type_editor_text(&p, &km, "x", &changed);
		editor_test_helpers::type_editor_text(&p, &km, ")", &changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("(x)") == 0);
		assert(card.cursor == 3);
		editor_test_helpers::type_editor_text(&p, &km, " ", &changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("(x) ") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Backspace", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("(x)") == 0);
		assert(card.cursor == 3);
	};
}

fn void test_editor_line_ops_through_keymap()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-lines");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "lines.c3", "A\nB\n");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Alt+Down", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("B\nA\n") == 0);
		assert(card.cursor == 2);
		editor_test_helpers::press_editor_chord(&p, &km, "Shift+Alt+Down", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("B\nA\nA\n") == 0);
		assert(card.cursor == 4);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Shift+K", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("B\nA\n") == 0);
		card.selection_anchor = 2;
		card.cursor = 2;
		editor_test_helpers::press_editor_chord(&p, &km, "Alt+Up", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("A\nB\n") == 0);
	};
}