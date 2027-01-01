module yun;

import raylib6::rl;
import yun::card;
import yun::commands;
import yun::completion;
import yun::find;
import yun::imports;
import yun::lsp;
import yun::project;
import yun::settings;

fn bool workspace_command_blocked_in_preview(commands::CommandId id)
{
	switch (id)
	{
		case commands::CommandId.FORMAT_DOCUMENT:
		case commands::CommandId.RENAME_SYMBOL:
		case commands::CommandId.CODE_ACTIONS:
			return true;
		default:
			return false;
	}
}

fn void run_command_workspace(commands::CommandId id, App* app, project::Project* project)
{
	if (project && project.focused_preview_active() && workspace_command_blocked_in_preview(id)) return;
	switch (id)
	{
		case commands::CommandId.SHOW_PALETTE:
			{
				close_overlays(app);
				app.palette.show();
				while (rl::get_char_pressed() != 0)
				{
				}
				return;
			}
		case commands::CommandId.FIND:
		case commands::CommandId.REPLACE:
			{
				int index = project.focused;
				if (!*app.project_open || index < 0 || index >= (int)project.cards.len()
					|| !project.cards[index].buffer)
				{
					app.notifier.push("No file to search");
					return;
				}
				find::FindField field = id == commands::CommandId.REPLACE
					? find::FindField.REPLACE
					: find::FindField.QUERY;
				close_overlays(app);
				app.find_bar.open_for(field);
				while (rl::get_char_pressed() != 0)
				{
				}
				return;
			}
		case commands::CommandId.PROBLEMS:
			{
				close_overlays(app);
				app.problems.show();
				return;
			}
		case commands::CommandId.GO_TO_DEFINITION:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file to navigate");
					return;
				}
				if (!lsp::lsp_request_definition((String)card.path, card.buffer, card.cursor))
				{
					app.notifier.push("No definition provider");
				}
				return;
			}
		case commands::CommandId.COMPLETE:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer) return;
				completion::completion_request((String)card.path, card.buffer, card.cursor, 1, "");
				return;
			}
		case commands::CommandId.FORMAT_DOCUMENT:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file to format");
					return;
				}
				if (!lsp::lsp_request_formatting((String)card.path))
				{
					app.notifier.push("No formatter");
				}
				return;
			}
		case commands::CommandId.REFERENCES:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file to search");
					return;
				}
				if (!lsp::lsp_request_references((String)card.path, card.buffer, card.cursor))
				{
					app.notifier.push("No references provider");
				}
				return;
			}
		case commands::CommandId.RENAME_SYMBOL:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file to rename");
					return;
				}
				*app.pending_rename_offset = card.cursor;
				if (!lsp::lsp_request_prepare_rename((String)card.path, card.buffer, card.cursor))
				{
					app.notifier.push("No rename provider");
				}
				return;
			}
		case commands::CommandId.CODE_ACTIONS:
			{
				FileCard* card = project.focused_card();
				if (!card || !card.buffer)
				{
					app.notifier.push("No file for code actions");
					return;
				}
				if (!lsp::lsp_request_code_actions((String)card.path, card.buffer, card.cursor))
				{
					app.notifier.push("No code action provider");
				}
				return;
			}
		case commands::CommandId.SEARCH_PROJECT:
		case commands::CommandId.SEARCH_REPLACE_PROJECT:
			{
				if (app.search.open)
				{
					app.search.close();
					return;
				}
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				close_overlays(app);
				if (id == commands::CommandId.SEARCH_REPLACE_PROJECT)
				{
					app.search.show_replace();
				}
				else
				{
					app.search.show();
				}
				while (rl::get_char_pressed() != 0)
				{
				}
				return;
			}
		case commands::CommandId.SYMBOLS_PROJECT:
			{
				if (!*app.project_open)
				{
					app.notifier.push("No project open");
					return;
				}
				close_overlays(app);
				(void)lsp::lsp_request_workspace_symbols("");
				app.symbols.show(project);
				while (rl::get_char_pressed() != 0)
				{
				}
				return;
			}
		case commands::CommandId.TOGGLE_ARROWS_OVERLAY:
			{
				imports::cycle_mode();
				imports::ImportSettings is = imports::settings();
				bool wrote_global          = false;
				bool wrote_project         = false;
				settings::SettingId[3] ids = {
					settings::SettingId.ARROWS_ENABLED,
					settings::SettingId.ARROWS_RELATED_ONLY,
					settings::SettingId.ARROWS_DRAW_ON_TOP,
				};
				bool[3] values = { is.enabled, is.related_only, is.draw_on_top };
				for (usz i = 0; i < ids.len; i++)
				{
					settings::SettingLayer layer = app.config.settings.source(ids[i]) == settings::SettingLayer.PROJECT
						? settings::SettingLayer.PROJECT
						: settings::SettingLayer.GLOBAL;
					app.config.settings.set_bool(ids[i], values[i], layer);
					if (layer == settings::SettingLayer.PROJECT)
					{
						wrote_project = true;
					}
					else
					{
						wrote_global = true;
					}
				}
				if (wrote_global) (void)app.config.save_global();
				if (wrote_project && *app.project_open)
				{
					(void)app.config.save_project((String)app.project.root);
				}
				return;
			}
		default:
			return;
	}
}