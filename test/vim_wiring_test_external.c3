module yun @test;

import std::collections::list;
import std::io::path;
import raylib6::rl;
import yun::commands;
import yun::editor;
import yun::find;
import yun::findbar;
import yun::lsp;
import yun::project;
import yun::test_support;
import yun::vim_test_helpers;

fn void test_vim_external_mutations_sync_undo_groups()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-cut");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "cut.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		String joined = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(joined.compare_to("a b c\nd") == 0);
		assert(p.vim_state.undo_groups.len() == 1 && p.vim_state.undo_groups[0] == 2);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.X, true);
		String cut = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(cut.compare_to("d") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		String undone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(undone.compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		String redone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(redone.compare_to("d") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-findbar-replace-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "replace.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);

		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for(find::FindField.QUERY);
		(void)bar.append_codepoint('a');
		(void)bar.append_codepoint(' ');
		(void)bar.append_codepoint('b');
		(void)bar.append_codepoint(' ');
		(void)bar.append_codepoint('c');
		bar.research(card.buffer);
		assert(bar.total == 1);
		bar.cycle_field();
		assert(bar.append_codepoint('Z'));
		assert(bar.replace_current(card.buffer, card.history, 0.0, &card.cursor, &card.selection_anchor, &p.vim_state));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Z\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Z\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-findbar-replace-unwrapped");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "replace-direct.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");

		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for(find::FindField.QUERY);
		(void)bar.append_codepoint('a');
		(void)bar.append_codepoint(' ');
		(void)bar.append_codepoint('b');
		(void)bar.append_codepoint(' ');
		(void)bar.append_codepoint('c');
		bar.research(card.buffer);
		bar.cycle_field();
		(void)bar.append_codepoint('Z');
		assert(bar.replace_current(card.buffer, card.history, 0.0, &card.cursor, &card.selection_anchor));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Z\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Z\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-findbar-replace-all-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "replace-all.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");

		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for(find::FindField.QUERY);
		(void)bar.append_codepoint(' ');
		bar.research(card.buffer);
		assert(bar.total == 2);
		bar.cycle_field();
		(void)bar.append_codepoint('_');
		assert(bar.replace_all(
			card.buffer,
			card.history,
			0.0,
			&card.cursor,
			&card.selection_anchor,
			&p.vim_state
		) == 2);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a_b_c\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a_b_c\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-command-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "command.txt", "one\ntwo\nthree");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("one two three") == 0);
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.DUPLICATE_LINE,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		String duplicated = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(duplicated.compare_to("one two three") != 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("one two three") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(duplicated) == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-undo-redo-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "undo.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.UNDO,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b\nc\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b\nc\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		result = p.apply_editor_command(commands::CommandId.UNDO, editor::default_metrics());
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b\nc\nd") == 0);
		result = p.apply_editor_command(commands::CommandId.REDO, editor::default_metrics());
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-paste-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "paste.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		p.set_clipboard("XYZ");
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.PASTE,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		String pasted = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(pasted.compare_to("a b c\nd") != 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(pasted) == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-lsp-format-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "format.txt", "a\nb\nc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c") == 0);
		List{lsp::FormattingEdit} edits;
		edits.init(tmem);
		defer edits.free();
		edits.push(
			{
				.new_text = "Q",
				.start_line = 0,
				.start_character = 4,
				.end_line = 0,
				.end_character = 5,
			}
		);
		assert(p.apply_formatting((String)file_path, &edits, 0.0));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b Q") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b Q") == 0);
	};
}