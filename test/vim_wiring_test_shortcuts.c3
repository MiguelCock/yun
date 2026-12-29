module yun @test;

import std::io::path;
import raylib6::rl;
import yun::editor;
import yun::project;
import yun::test_support;
import yun::vim;
import yun::vim_test_helpers;

fn void test_vim_insert_keeps_vim_semantics_and_editor_shortcuts()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-insert-shortcuts");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "shortcuts.c3", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		p.vim_state.table_identity = card.buffer.identity;

		assert(editor::settings().auto_closing_pairs);
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		assert(p.vim_state.mode == vim::Mode.INSERT);
		vim_test_helpers::vim_wiring_send_text(&p, card, "(");
		String typed = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(typed.compare_to("(abc") == 0);
		assert(card.cursor == 1);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.cursor == 0);

		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(card.selection_anchor == 0 && card.cursor == 4);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Z");
		String replaced = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(replaced.compare_to("Z") == 0);
		assert(card.cursor == 1 && card.selection_anchor == 1);
		assert(p.vim_state.mode == vim::Mode.INSERT);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		String undone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(undone.compare_to("(abc") == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Y, true);
		String redone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(redone.compare_to("Z") == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.C, true);
		String copied = p.read_clipboard(tmem);
		assert(copied.compare_to("Z") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.X, true);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.V, true);
		String pasted = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(pasted.compare_to("Z") == 0);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
	};
}

fn void test_vim_normal_shortcuts_and_visual_clipboard()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-normal-shortcuts");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "shortcuts.txt", "one\ntwo");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		p.vim_state.table_identity = card.buffer.identity;

		vim_test_helpers::vim_wiring_send_text(&p, card, "x");
		String changed = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(changed.compare_to("ne\ntwo") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		String undone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(undone.compare_to("one\ntwo") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Y, true);
		String redone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(redone.compare_to("ne\ntwo") == 0);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.C, true);
		String copied = p.read_clipboard(tmem);
		assert(copied.compare_to("ne\ntwo") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.X, true);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.V, true);
		String pasted = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(pasted.compare_to("ne\ntwo") == 0);
	};
}

fn void test_vim_ctrl_a_cancels_pending_into_visual()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-pending-d");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "select-d.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(p.vim_state.pending == vim::Pending.DELETE);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.selection_anchor == 0 && card.cursor == 2);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-pending-g");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "select-g.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "g");
		assert(p.vim_state.pending_g);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(!p.vim_state.pending_g);
		assert(card.selection_anchor == 0 && card.cursor == 2);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-awaiting");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "select-await.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "r");
		assert(p.vim_state.awaiting == vim::AwaitKind.REPLACE_CHAR);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(p.vim_state.awaiting == vim::AwaitKind.NONE);
		assert(card.selection_anchor == 0 && card.cursor == 2);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-visual-expand");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "select-visual.txt", "abcd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "v");
		vim_test_helpers::vim_wiring_send_text(&p, card, "l");
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 1);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 3);
	};
}

fn void test_vim_ctrl_a_repeatable_visual_and_capture_reset()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-repeat-normal");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "repeat-normal.txt", "abcd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 3);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.repeat_valid);
		assert(p.vim_state.repeat_events.len() == 2);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		assert(p.vim_state.repeat_events[1].codepoint == 'd');
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.register_valid && !p.vim_state.register_linewise);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abcd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.register_valid && !p.vim_state.register_linewise);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-repeat-visual");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "repeat-visual.txt", "abcd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "v");
		vim_test_helpers::vim_wiring_send_text(&p, card, "l");
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 1);
		assert(p.vim_state.capture.len() == 2);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 3);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(p.vim_state.repeat_events.len() == 2);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abcd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.buffer.length() == 0);
	};
}

fn void test_vim_ctrl_a_visual_line_repeat_preserves_linewise()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-vline-indent");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "indent.txt", "a\nb\nc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "V");
		assert(p.vim_state.mode == vim::Mode.VISUAL_LINE);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL_LINE);
		assert(card.selection_anchor == 0 && card.cursor == 4);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		vim_test_helpers::vim_wiring_send_text(&p, card, ">");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("\ta\n\tb\n\tc") == 0);
		assert(p.vim_state.repeat_valid);
		assert(p.vim_state.repeat_events.len() == 2);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		assert(p.vim_state.repeat_events[1].codepoint == '>');
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("\t\ta\n\t\tb\n\t\tc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-vline-outdent");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "outdent.txt", "\t\ta\n\t\tb\n\t\tc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "V");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL_LINE);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		vim_test_helpers::vim_wiring_send_text(&p, card, "<");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("\ta\n\tb\n\tc") == 0);
		assert(p.vim_state.repeat_valid);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		assert(p.vim_state.repeat_events[1].codepoint == '<');
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-vline-delete");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "delete.txt", "a\nb\nc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "V");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL_LINE);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.register_valid && p.vim_state.register_linewise);
		assert(p.vim_state.register_text.compare_to("a\nb\nc") == 0);
		assert(p.vim_state.repeat_events.len() == 2);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		assert(p.vim_state.repeat_events[1].codepoint == 'd');
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(p.vim_state.register_valid && p.vim_state.register_linewise);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-char-delete");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "delete-char.txt", "a\nb\nc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.register_valid && !p.vim_state.register_linewise);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.register_valid && !p.vim_state.register_linewise);
	};
}