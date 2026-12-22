module yun::project;

import std::io::path;
import yun::card;
import yun::commands;
import yun::editor;
import yun::test_support;
import yun::vim;

fn void test_project_fold_commands_and_vim_keys() @test
{
	@pool()
	{
		test_support::reset_editor();
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-fold");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(
			tmem,
			"main.c3",
			"module demo;\n\nfn void f()\n{\n\tif (x)\n\t{\n\t\treturn;\n\t}\n}\n"
		);
		Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int idx        = p.append_card((String)file, { 0.0f, 0.0f });
		FileCard* card = &p.cards[idx];
		p.focus(idx);
		p.select_card(idx);
		p.editing = true;
		editor::ensure_buffer(card, p.allocator);
		editor::fold_sync_card(card, p.allocator);
		EditorMetrics metrics = editor::default_metrics();
		card.cursor = card.buffer.line_start(3);
		card.selection_anchor = card.cursor;
		EditorCommandResult result = p.apply_editor_command(commands::CommandId.TOGGLE_FOLD, metrics);
		assert(result.handled);
		assert(card.folds.is_folded_range(3, 8));
		result = p.apply_editor_command(commands::CommandId.UNFOLD_ALL, metrics);
		assert(result.handled);
		assert(card.folds.folded.len() == 0);
		result = p.apply_editor_command(commands::CommandId.FOLD_ALL, metrics);
		assert(result.handled);
		assert(card.folds.is_folded_range(3, 8));
		assert(card.folds.is_folded_range(5, 7));
		(void)p.apply_editor_command(commands::CommandId.UNFOLD_ALL, metrics);
		assert(card.folds.folded.len() == 0);

		card.cursor = card.buffer.line_start(3);
		card.selection_anchor = card.cursor;
		vim::KeyEvent z = { .kind = vim::KeyKind.CHAR, .codepoint = 'z' };
		vim::KeyEvent a = { .kind = vim::KeyKind.CHAR, .codepoint = 'a' };
		(void)p.vim_send_key(card, z, 0.0);
		assert(p.vim_fold_pending);
		(void)p.vim_send_key(card, a, 0.0);
		assert(!p.vim_fold_pending);
		assert(card.folds.is_folded_range(3, 8));
		(void)p.vim_send_key(card, z, 0.0);
		(void)p.vim_send_key(card, a, 0.0);
		assert(!card.folds.is_folded_range(3, 8));
		vim::KeyEvent ev_m = { .kind = vim::KeyKind.CHAR, .codepoint = 'M' };
		vim::KeyEvent ev_r = { .kind = vim::KeyKind.CHAR, .codepoint = 'R' };
		(void)p.vim_send_key(card, z, 0.0);
		(void)p.vim_send_key(card, ev_m, 0.0);
		assert(card.folds.is_folded_range(3, 8));
		(void)p.vim_send_key(card, z, 0.0);
		(void)p.vim_send_key(card, ev_r, 0.0);
		assert(card.folds.folded.len() == 0);
	};
}