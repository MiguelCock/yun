module yun;

import raylib6::rl;
import std::io::path;
import std::math::geometry;
import yun::card;
import yun::commands;
import yun::editor;
import yun::find;
import yun::lsp;
import yun::project;
import yun::vim_command;

fn bool vim_save_current(App* app)
{
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len())
	{
		app.notifier.push("No file to save");
		return false;
	}
	FileCard* card = &app.project.cards[index];
	if (!card.buffer)
	{
		app.notifier.push("No file to save");
		return false;
	}
	if (!editor::save_buffer(card, app.project.allocator))
	{
		@pool()
		{
			String message = string::format(tmem, "Could not save %s", card.name);
			app.notifier.push(message);
		};
		return false;
	}
	if (app.git) app.git.mark_dirty(rl::get_time());
	return true;
}

fn bool vim_resolve_project_path(App* app, Allocator allocator, String path_arg, String* out_path)
{
	if (path_arg.len == 0) return false;
	if (path_arg[0] == '/' || path_arg[0] == '~' || (path_arg.len > 1 && path_arg[1] == ':'))
	{
		String? resolved_opt = project::resolve_path(allocator, path_arg);
		if (catch err = resolved_opt) return false;
		*out_path = resolved_opt;
		return true;
	}
	if (app.project.root.len > 0)
	{
		Path? joined = ((Path)app.project.root).append(allocator, path_arg);
		if (catch err = joined) return false;
		*out_path = (String)joined;
		return true;
	}
	String? resolved_opt = project::resolve_path(allocator, path_arg);
	if (catch err = resolved_opt) return false;
	*out_path = resolved_opt;
	return true;
}

fn bool vim_write_current(App* app, String path_arg)
{
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len())
	{
		app.notifier.push("No file to save");
		return false;
	}
	FileCard* card = &app.project.cards[index];
	if (!card.buffer)
	{
		app.notifier.push("No file to save");
		return false;
	}
	if (path_arg.len == 0) return vim_save_current(app);
	bool ok = false;
	@pool()
	{
		String target = "";
		bool resolved = vim_resolve_project_path(app, tmem, path_arg, &target);
		if (!resolved || target.len == 0)
		{
			app.notifier.push("Could not resolve path");
		}
		else if (target.compare_to((String)card.path) == 0)
		{
			ok = vim_save_current(app);
		}
		else if (card.buffer.save_to_file(target, app.project.allocator))
		{
			ok = true;
		}
		else
		{
			String message = string::format(tmem, "Could not write %s", path_arg);
			app.notifier.push(message);
		}
	};
	return ok;
}

fn void vim_close_current_force(App* app)
{
	project::Project* project = app.project;
	int index                 = project.focus_card >= 0 ? project.focus_card : target_card_index(project);
	if (project.focus_card >= 0)
	{
		project.end_focus(app.canvas);
		*app.ui_mode = *app.focus_saved_mode;
		project.editor_exit();
	}
	else if (*app.ui_mode == UiMode.EDIT || project.editing)
	{
		project.editor_exit();
		*app.ui_mode = UiMode.MOVE;
		if (app.edit_grace_frames) *app.edit_grace_frames = 0;
	}
	if (index < 0 || index >= (int)project.cards.len()) return;
	FileCard* card = &project.cards[index];
	if (card.ephemeral)
	{
		project.discard_ephemeral(-1);
		return;
	}
	if (card.buffer)
	{
		editor::discard_buffer(card, project.allocator);
		if (project.pending_close == index) project.pending_close = -1;
		if (app.mods) app.mods.dispatch_file_close(index);
	}
}

fn void vim_sync_search_state(App* app)
{
	String query = app.find_bar.query_view();
	if (query.len > 0)
	{
		app.project.vim_state.set_search_pattern(query, !app.find_bar.backward, false);
	}
	else
	{
		app.project.vim_state.clear_search_pattern();
	}
}

fn void run_vim_command(App* app, vim_command::CommandLine* line)
{
	String submitted = line.text_view();
	line.add_history(submitted);
	line.close();
	@pool()
	{
		vim_command::Command cmd = vim_command::parse_command(submitted, tmem);
		switch (cmd.kind)
		{
			case vim_command::Kind.NONE:
				return;
			case vim_command::Kind.WRITE:
				if (vim_write_current(app, cmd.arg))
				{
					line.set_message("written");
				}
				else
				{
					line.set_message("write failed", true);
				}
				return;
			case vim_command::Kind.QUIT:
				run_command(commands::CommandId.CLOSE_CARD, app);
				return;
			case vim_command::Kind.QUIT_FORCE:
				vim_close_current_force(app);
				return;
			case vim_command::Kind.WRITE_QUIT:
				if (vim_write_current(app, cmd.arg))
				{
					line.set_message("written");
					run_command(commands::CommandId.CLOSE_CARD, app);
				}
				else
				{
					line.set_message("write failed", true);
				}
				return;
			case vim_command::Kind.SUBSTITUTE:
				{
					int index = app.project.focused;
					if (index < 0 || index >= (int)app.project.cards.len() || !app.project.cards[index].buffer
						|| !app.project.cards[index].history)
					{
						line.set_message("No file to edit", true);
						app.notifier.push("No file to edit");
						return;
					}
					FileCard* card = &app.project.cards[index];
					int replaced = app.project.vim_state.apply_substitution(
						card.buffer,
						card.history,
						&card.cursor,
						&card.selection_anchor,
						cmd.range,
						cmd.pattern,
						cmd.replacement,
						cmd.global,
						rl::get_time(),
						tmem
					);
					if (replaced > 0)
					{
						app.project.finish_edit(app.metrics);
						if (app.git) app.git.mark_dirty(rl::get_time());
						String message = string::format(
							tmem,
							"Replaced %d occurrence%s",
							replaced,
							replaced == 1 ? "" : "s"
						);
						line.set_message(message);
						app.notifier.push(message);
					}
					else
					{
						line.set_message("Pattern not found", true);
						app.notifier.push("Pattern not found");
					}
					return;
				}
			case vim_command::Kind.EDIT:
				{
					if (cmd.arg.len == 0)
					{
						line.set_message("Missing path", true);
						app.notifier.push("Missing path");
						return;
					}
					String resolved = "";
					if (!vim_resolve_project_path(app, tmem, cmd.arg, &resolved))
					{
						line.set_message("Could not resolve path", true);
						app.notifier.push("Could not resolve path");
						return;
					}
					navigate_to_location(app.project, app.canvas, app.metrics, resolved, 0, 0);
					if (app.project.focused < 0)
					{
						line.set_message("Could not open file", true);
						app.notifier.push("Could not open file");
						return;
					}
					*app.ui_mode = UiMode.EDIT;
					return;
				}
			case vim_command::Kind.UNKNOWN:
				{
					String message = string::format(tmem, "Unknown command: %s", cmd.arg.len > 0 ? cmd.arg : submitted);
					line.set_message(message, true);
					app.notifier.push(message);
					return;
				}
		}
	};
}

fn void vim_open_search(App* app, bool backward)
{
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len() || !app.project.cards[index].buffer)
	{
		app.notifier.push("No file to search");
		return;
	}
	app.find_bar.open_for_direction(find::FindField.QUERY, backward);
	app.find_bar.origin = app.project.cards[index].cursor;
	while (rl::get_char_pressed() != 0)
	{
	}
}

fn void vim_repeat_search(App* app, bool opposite)
{
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len() || !app.project.cards[index].buffer)
	{
		return;
	}
	FileCard* card = &app.project.cards[index];
	vim_sync_search_state(app);
	usz start = 0;
	if (!app.find_bar.repeat(card.buffer, card.cursor, opposite, &start))
	{
		app.notifier.push("No previous search");
		return;
	}
	editor::fold_sync_card(card, app.project.allocator);
	card.cursor = start;
	card.selection_anchor = start;
	usz line = card.buffer.line_of(start);
	editor::fold_reveal_line(card, app.project.allocator, line);
	card.cursor = start;
	card.selection_anchor = start;
	card.preferred_column = editor::column_for_offset(card.buffer, line, start);
	float reserve = app.project.editor_bottom_reserve(index, app.metrics, app.project.editing);
	Rect text     = editor::text_rect(card.rect, app.metrics, card.buffer.line_count(), reserve);
	card.scroll = editor::scroll_to_reveal(card.buffer, app.metrics, text.height, start, card.scroll, card.folds);
	card.scroll_x = editor::scroll_x_to_reveal(
		card.buffer,
		app.metrics,
		text.width,
		start,
		card.scroll_x,
		lsp::lsp_inlay_hints_for((String)card.path)
	);
	focus_camera_on_line(app.project, app.canvas, app.metrics, card, line);
}