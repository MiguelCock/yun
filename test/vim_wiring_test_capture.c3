module yun @test;

import std::collections::list;
import std::io::path;
import raylib6::rl;
import yun::commands;
import yun::editor;
import yun::lsp;
import yun::project;
import yun::test_support;
import yun::vim;
import yun::vim_test_helpers;

fn void test_vim_insert_undo_redo_preserves_group_capture_and_repeat()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-insert-noop-undo");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "noop.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-insert-undo-repeat");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "repeat.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Yabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("YYabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-insert-redo-repeat");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "redo.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Y, true);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		String repeated = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(repeated.contains("YY") || repeated.compare_to("XYYabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-replace-noop-undo");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "replace-mode.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "R");
		assert(p.vim_state.mode == vim::Mode.REPLACE);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		assert(p.vim_state.mode == vim::Mode.REPLACE);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
	};
}

fn void test_vim_noop_external_edits_preserve_insert_group()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-noop-external");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "noop.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		assert(p.vim_state.group_open && p.vim_state.capture_active);

		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.MOVE_LINE_UP,
			editor::default_metrics()
		);
		assert(result.handled && !result.changed);
		result = p.apply_editor_command(commands::CommandId.OUTDENT, editor::default_metrics());
		assert(result.handled && !result.changed);
		result = p.apply_editor_command(commands::CommandId.JOIN_LINES, editor::default_metrics());
		assert(result.handled && !result.changed);
		List{lsp::FormattingEdit} empty_edits;
		empty_edits.init(tmem);
		defer empty_edits.free();
		assert(p.apply_formatting((String)file_path, &empty_edits, 0.0));
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);

		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYabc") == 0);
	};
}

fn void test_vim_external_undo_redo_resets_insert_replace_capture()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-undo-insert");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "undo-insert.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.UNDO,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(p.vim_state.insert_replay_events.len() == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Yabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("YYabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-undo-redo-insert");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "redo-insert.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.UNDO,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		result = p.apply_editor_command(commands::CommandId.REDO, editor::default_metrics());
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(p.vim_state.capture.len() == 1);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYYabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-undo-replace");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "undo-replace.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "R");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.UNDO,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		assert(p.vim_state.mode == vim::Mode.REPLACE);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(p.vim_state.replace_edits.len() == 0);
		result = p.apply_editor_command(commands::CommandId.REDO, editor::default_metrics());
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
		assert(p.vim_state.mode == vim::Mode.REPLACE);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.replace_edits.len() == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYc") == 0);
		assert(p.vim_state.replace_edits.len() == 1);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.H, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
	};
}