module yun;

import std::math::geometry;
import yun::card;
import yun::editor;
import yun::imports;
import yun::lsp;
import yun::search;
import yun::symbols;

macro void @overlay_dispatch_search(s)
{
	{
		if (!poll_overlay_topbar(&s.app, s.project_open, has_focused_buffer(&s.project), s.frame_now))
		{
			double search_now           = s.frame_now;
			search::SearchTarget target = s.search.update(&s.keymap, &s.project, search_now);
			if (target.valid)
			{
				s.search.close();
				navigate_to_location(
					&s.project,
					&s.canvas,
					s.metrics,
					target.path,
					(uint)target.line,
					(uint)target.column
				);
			}
			if (s.search.pending_replace || s.search.pending_replace_all)
			{
				bool replace_all = s.search.pending_replace_all;
				s.search.pending_replace = false;
				s.search.pending_replace_all = false;
				String error = "";
				int replaced = 0;
				if (replace_all)
				{
					int files = 0;
					replaced = s.search.replace_all_matches(&s.project, search_now, &error, &files);
					if (replaced > 0)
					{
						@pool()
						{
							String message = string::format(
								tmem,
								"Replaced %d occurrence%s in %d file%s",
								(long)replaced,
								replaced == 1 ? "" : "s",
								(long)files,
								files == 1 ? "" : "s"
							);
							s.notifier.push(message);
						};
					}
					else if (error.len == 0)
					{
						s.notifier.push("No matches replaced");
					}
				}
				else
				{
					if (s.search.replace_current(&s.project, search_now, &error))
					{
						s.notifier.push("Replaced match");
						replaced = 1;
					}
					else if (error.len == 0)
					{
						s.notifier.push("No match replaced");
					}
				}
				if (error.len > 0) s.notifier.push(error);
				if (replaced > 0)
				{
					s.import_index.start_scan(&s.project);
					s.symbols.start_scan(&s.project);
				}
			}
			if (!s.search.consumed) poll_global(&s.keymap, &s.app);
		}
	}
}

macro void @overlay_dispatch_symbols(s)
{
	{
		symbols::SymbolTarget target = s.symbols.update(&s.keymap, &s.project, s.frame_now);
		if (target.valid)
		{
			s.symbols.close();
			navigate_to_location(&s.project, &s.canvas, s.metrics, target.path, (uint)target.line, (uint)target.column);
		}
		if (!s.symbols.consumed) poll_global(&s.keymap, &s.app);
	}
}

macro void @overlay_dispatch_find_bar(s)
{
	{
		int focus = s.project.focused;
		if (focus < 0 || focus >= (int)s.project.cards.len() || !s.project.cards[focus].buffer)
		{
			s.find_bar.close();
		}
		else
		{
			FileCard* card        = &s.project.cards[focus];
			bool external_changed = s.content_changed;
			s.content_changed = false;
			usz reveal    = 0;
			bool replaced = false;
			bool jumped   = false;
			int result = s.find_bar.update(
				&s.keymap,
				card.buffer,
				card.history,
				external_changed,
				&reveal,
				&replaced,
				&jumped,
				&card.cursor,
				&card.selection_anchor,
				&s.project.vim_state,
				!card.preview,
				s.canvas.camera,
				card.rect,
				s.metrics
			);
			if (replaced)
			{
				if (card.cursor > card.buffer.length()) card.cursor = card.buffer.length();
				if (card.selection_anchor > card.buffer.length())
				{
					card.selection_anchor = card.buffer.length();
				}
				usz line = card.buffer.line_of(card.cursor);
				card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
				s.project.finish_edit(s.metrics);
			}
			if (replaced || external_changed)
			{
				String changed_path = (String)card.path;
				s.import_index.note_edit(changed_path, s.frame_now);
				s.symbols.note_edit(changed_path, s.frame_now);
			}
			if (result >= 0)
			{
				if (s.find_bar.vim_search) vim_sync_search_state(&s.app);
				editor::fold_sync_card(card, s.project.allocator);
				usz reveal_line = card.buffer.line_of(reveal);
				editor::fold_reveal_line(card, s.project.allocator, reveal_line);
				Rect text = editor::text_rect(
					card.rect,
					s.metrics,
					card.buffer.line_count(),
					s.project.editor_bottom_reserve(focus, s.metrics, s.project.editing)
				);
				if (result > 0)
				{
					card.scroll = editor::scroll_to_reveal(
						card.buffer,
						s.metrics,
						text.height,
						reveal,
						card.scroll,
						card.folds
					);
					card.scroll_x = editor::scroll_x_to_reveal(
						card.buffer,
						s.metrics,
						text.width,
						reveal,
						card.scroll_x,
						lsp::lsp_inlay_hints_for((String)card.path)
					);
				}
				if (jumped)
				{
					usz line = card.buffer.line_of(reveal);
					if (s.find_bar.vim_search)
					{
						card.cursor = reveal;
						card.selection_anchor = reveal;
						card.preferred_column = editor::column_for_offset(card.buffer, line, reveal);
					}
					focus_camera_on_line(&s.project, &s.canvas, s.metrics, card, line);
				}
			}
			s.import_index.flush_edits(&s.project, s.frame_now);
			s.import_index.sync(&s.project);
			s.import_index.refresh_card_paths(&s.project);
			imports::ImportIndex.pump(&s.import_index, &s.project);
			if (s.deterministic_mode)
			{
				s.import_index.cache_dirty = false;
				s.symbols.cache_dirty = false;
			}
		}
		if (!s.find_bar.consumed) poll_global(&s.keymap, &s.app);
	}
}