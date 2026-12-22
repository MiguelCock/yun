module yun;

import std::io::path;
import yun::card;
import yun::context;
import yun::editor;
import yun::imports;
import yun::lsp;
import yun::project;
import yun::search;
import yun::settings;
import yun::symbols;
import yun::theme;
import std::math::geometry;
import yun::commands;
import yun::recovery;

<* Dispatches the exclusive overlay branch chain and workspace input/update inline. *>
macro void @overlay_dispatch(s)
{
	ai_panel_pump_events(&s.app, s.frame_now);
	if (s.browser.open)
	{
		if (!poll_overlay_topbar(&s.app, s.project_open, has_focused_buffer(&s.project), s.frame_now))
		{
			if (s.browser.update(&s.keymap, s.frame_now))
			{
				if (s.project_open)
				{
					(void)recovery::checkpoint(
						&s.project,
						&s.canvas,
						&s.console_manager,
						!s.app.suppress_workspace_save
					);
				}
				s.search.close();
				s.symbols.close();
				s.ui_mode = UiMode.MOVE;
				s.project.clear_selection();
				s.open_job = project::open_job_create(s.project.allocator, &s.project, (String)s.browser.dir);
				s.opening = true;
			}
			if (!s.browser.consumed) poll_global(&s.keymap, &s.app);
		}
	}
	else if (s.palette.open)
	{
		int chosen = s.palette.update(&s.keymap, s.project_open, has_focused_buffer(&s.project), s.frame_now);
		if (chosen >= 0)
		{
			s.palette.record((commands::CommandId)chosen);
			run_command((commands::CommandId)chosen, &s.app);
		}
		else if (chosen < 0)
		{
			(void)s.mods.run_palette(chosen);
		}
		if (!s.palette.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.settings_panel.open)
	{
		s.settings_panel.update(&s.keymap, &s.config, s.project_open, (String)s.project.root, &s.notifier);
		if (!s.settings_panel.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.problems.open)
	{
		int chosen = s.problems.update(&s.keymap, s.frame_now);
		if (chosen >= 0)
		{
			problems::ProblemEntry* entry = s.problems.entry_at(chosen);
			if (entry)
			{
				navigate_to_location(&s.project, &s.canvas, s.metrics, entry.path, entry.line, entry.character);
			}
		}
		if (!s.problems.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.definition_menu.open)
	{
		int chosen = s.definition_menu.update(&s.keymap);
		if (chosen >= 0)
		{
			if (s.definition_menu_kind == 1)
			{
				if (chosen < (int)s.pending_actions.len())
				{
					lsp::CodeActionItem* action = &s.pending_actions[(sz)chosen];
					if (s.project.apply_workspace_edit(&action.edit, s.frame_now))
					{
						s.notifier.push("Applied code action");
					}
					else
					{
						s.notifier.push("Code action needs all affected files open");
					}
				}
			}
			else if (chosen < (int)s.pending_definitions.len())
			{
				lsp::DefinitionTarget target = s.pending_definitions[(sz)chosen];
				navigate_to_location(&s.project, &s.canvas, s.metrics, target.path, target.line, target.character);
			}
		}
		if (!s.definition_menu.open)
		{
			clear_definitions(&s.pending_definitions);
			clear_actions(&s.pending_actions);
			s.definition_menu_kind = 0;
		}
		if (!s.definition_menu.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.vim_cmd.open)
	{
		bool submitted = false;
		(void)s.vim_cmd.update(&submitted);
		if (submitted)
		{
			run_vim_command(&s.app, &s.vim_cmd);
		}
	}
	else if (s.name_prompt.open)
	{
		if (!poll_overlay_topbar(&s.app, s.project_open, has_focused_buffer(&s.project), s.frame_now))
		{
			if (s.name_prompt.update(&s.keymap))
			{
				String name = s.name_prompt.text_view();
				if (!project::is_valid_name(name))
				{
					s.notifier.push("Invalid name");
				}
				else if (s.pending_kind == 3)
				{
					if (s.app.pending_rename_card < 0 || s.app.pending_rename_card >= (int)s.project.cards.len())
					{
						s.notifier.push("No file to rename");
					}
					else
					{
						FileCard* rename_card = &s.project.cards[s.app.pending_rename_card];
						if (!rename_card.buffer)
						{
							s.notifier.push("No file to rename");
						}
						else if (!lsp::lsp_request_rename(
							(String)rename_card.path,
							rename_card.buffer,
							*s.app.pending_rename_offset,
							name
						))
						{
							s.notifier.push("No rename provider");
						}
						else
						{
							s.name_prompt.close();
						}
					}
				}
				else if (s.pending_kind == 2)
				{
					if (s.project.rename_card(s.app.pending_rename_card, name))
					{
						s.name_prompt.close();
					}
					else
					{
						s.notifier.push("Could not rename");
					}
				}
				else
				{
					int result = s.pending_kind == 0
						? s.project.create_file(s.pending_parent, name, s.pending_world)
						: s.project.create_folder_on_disk(s.pending_parent, name, s.pending_world);
					if (result < 0)
					{
						s.notifier.push("Could not create");
					}
					else
					{
						if (s.pending_kind == 0)
						{
							s.project.snap_card_to_grid(result, s.canvas.camera.zoom);
						}
						else
						{
							s.project.snap_cluster_to_grid(result, s.canvas.camera.zoom);
						}
						s.name_prompt.close();
					}
				}
			}
			if (!s.name_prompt.consumed) poll_global(&s.keymap, &s.app);
		}
	}
	else if (s.close_menu.open)
	{
		int chosen = s.close_menu.update(&s.keymap);
		if (chosen >= 0)
		{
			int index = s.project.pending_close;
			if (chosen == 0 && index >= 0 && index < (int)s.project.cards.len())
			{
				if (s.project.cards[index].buffer != null)
				{
					editor::discard_buffer(&s.project.cards[index], s.project.allocator);
					s.mods.dispatch_file_close(index);
				}
				if (s.project.focus_card < 0 && (s.ui_mode == UiMode.EDIT || s.project.editing))
				{
					s.project.editor_exit();
					s.ui_mode = UiMode.MOVE;
					s.edit_grace_frames = 0;
				}
			}
			s.project.pending_close = -1;
		}
		if (!s.close_menu.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.recovery_menu.open)
	{
		int chosen = s.recovery_menu.update(&s.keymap);
		if (chosen == 0)
		{
			recovery::RecoveryResult result;
			if (recovery::restore(&s.project, &s.canvas, &s.console_manager, &result))
			{
				if (result.restored > 0)
				{
					@pool()
					{
						String message = string::format(
							tmem,
							"Recovered %d buffer%s%s",
							(long)result.restored,
							result.restored == 1 ? "" : "s",
							result.conflicts > 0 ? " (some files changed on disk)" : ""
						);
						s.notifier.push(message);
					};
				}
			}
			else
			{
				s.notifier.push("Could not read recovery journal");
			}
			s.recovery_menu.close();
		}
		else if (chosen == 1)
		{
			recovery::clear(&s.project);
			s.recovery_menu.close();
		}
		if (!s.recovery_menu.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.delete_menu.open)
	{
		int chosen = s.delete_menu.update(&s.keymap);
		if (chosen >= 0)
		{
			if (s.app.pending_delete_card == -2)
			{
				if (chosen == 0)
				{
					@pool()
					{
						Path? dir = ((Path)s.project.root).append(tmem, ".yun");
						if (catch err = dir)
						{
							s.notifier.push("Could not resolve project data");
						}
						else
						{
							s.app.browser.open_at((String)dir);
						}
					};
				}
				else if (chosen == 1)
				{
					reset_project_data(&s.app);
				}
			}
			else if (chosen == 0 && s.app.pending_delete_card >= 0
				&& s.app.pending_delete_card < (int)s.project.cards.len())
			{
				if (s.project.focus_card == s.app.pending_delete_card)
				{
					s.project.end_focus(&s.canvas);
					s.ui_mode = s.focus_saved_mode;
					s.project.editor_exit();
				}
				s.mods.dispatch_file_close(s.app.pending_delete_card);
				if (s.project.delete_card_file(s.app.pending_delete_card))
				{
					s.notifier.push("Deleted");
				}
				else
				{
					s.notifier.push("Could not delete");
				}
			}
			s.app.pending_delete_card = -1;
		}
		if (!s.delete_menu.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.reload_menu.open)
	{
		int chosen = s.reload_menu.update(&s.keymap);
		if (chosen >= 0)
		{
			int index = s.project.pending_reload;
			if (index >= 0 && index < (int)s.project.cards.len())
			{
				if (chosen == 0)
				{
					if (editor::reload_buffer(&s.project.cards[index], s.project.allocator))
					{
						s.import_index.rescan(&s.project, index);
					}
					else
					{
						s.notifier.push("Could not reload file");
					}
				}
				else
				{
					editor::stamp_file(&s.project.cards[index]);
				}
			}
			s.project.pending_reload = -1;
		}
		if (!s.reload_menu.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.theme_menu.open)
	{
		int chosen = s.theme_menu.update(&s.keymap);
		if (chosen >= 0)
		{
			s.config.settings.set_string(
				settings::SettingId.APP_THEME,
				theme::name(chosen),
				settings::SettingLayer.GLOBAL
			);
			s.config.save_global();
			@pool()
			{
				s.notifier.push(string::format(tmem, "Theme: %s", theme::label(chosen)));
			};
		}
		if (!s.theme_menu.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.profile_menu.open)
	{
		int chosen = s.profile_menu.update(&s.keymap);
		if (chosen >= 0 && chosen < (int)s.config.run_profiles.len())
		{
			run_profile(&s.app, &s.config.run_profiles[chosen]);
		}
		if (!s.profile_menu.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.context_menu.open)
	{
		int chosen = s.context_menu.update(&s.keymap);
		if (chosen >= menu::MENU_COLOR_CHOICE)
		{
			s.app.context_color = chosen - menu::MENU_COLOR_CHOICE;
			run_context_action(&s.app, context::ContextAction.SET_COLOR, -1);
		}
		else if (chosen >= 0 && chosen < (int)s.app.context_item_count)
		{
			context::ContextAction action = s.app.context_items[chosen].action;
			run_context_action(&s.app, action, chosen);
		}
		if (!s.context_menu.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.search.open)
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
	else if (s.symbols.open)
	{
		symbols::SymbolTarget target = s.symbols.update(&s.keymap, &s.project, s.frame_now);
		if (target.valid)
		{
			s.symbols.close();
			navigate_to_location(&s.project, &s.canvas, s.metrics, target.path, (uint)target.line, (uint)target.column);
		}
		if (!s.symbols.consumed) poll_global(&s.keymap, &s.app);
	}
	else if (s.find_bar.open)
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
				&s.project.vim_state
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
	else if (s.ai_panel.focused)
	{
		ai_panel_update_focused(&s.app, s.frame_now);
		focus_layout_sync(&s.app);
		if (!s.ai_panel.focused && !s.ai_panel.consumed)
		{
			@workspace_input(s);
			@workspace_update(s);
		}
		else if (!s.ai_panel.consumed)
		{
			poll_global(&s.keymap, &s.app);
		}
	}
	else
	{
		ai_panel_update_dock(&s.app, s.frame_now);
		if (s.ai_panel.focused)
		{
			ai_panel_update_focused_keyboard(&s.app, s.frame_now);
			if (!s.ai_panel.consumed) poll_global(&s.keymap, &s.app);
		}
		else if (!s.ai_panel.consumed)
		{
			@workspace_input(s);
			@workspace_update(s);
		}
	}
}