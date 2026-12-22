module yun;

import raylib6::rl;
import yun::card;
import yun::canvas;
import yun::commands;
import yun::context;
import yun::editor;
import yun::lsp;
import yun::menu;
import yun::notify;
import yun::project;
import yun::prompt;

fn void move_context_cards_to(App* app, int target_folder)
{
	project::Project* project = app.project;
	if (app.context_card < 0 || app.context_card >= (int)project.cards.len()) return;
	bool ok = false;
	if (project.is_card_selected(app.context_card))
	{
		ok = project.move_selection_to_folder(target_folder);
	}
	else
	{
		ok = project.move_card_to_folder(app.context_card, target_folder);
	}
	if (!ok)
	{
		app.notifier.push("Could not move to folder");
		return;
	}
	if (target_folder >= 0 && target_folder < (int)project.folders.len())
	{
		if (project.folders[target_folder].collapsed) project.toggle_collapse(target_folder);
		String path = (String)project.folders[target_folder].path;
		String name = rl::get_file_name((ZString)path.ptr).str_view();
		if (name.len > 0) app.notifier.push(string::format(tmem, "Moved to %s", name));
	}
	else
	{
		app.notifier.push("Moved to project root");
	}
}

<* Executes a selected context-menu action against the App state. *>
fn void run_context_action(App* app, context::ContextAction action, int chosen)
{
	project::Project* project   = app.project;
	canvas::Canvas* canvas      = app.canvas;
	notify::Notifier* notifier  = app.notifier;
	prompt::Prompt* name_prompt = app.name_prompt;
	menu::Menu* delete_menu     = app.delete_menu;
	int* pending_kind           = app.pending_kind;
	int* pending_parent         = app.pending_parent;
	RLVector2* pending_world    = app.pending_world;
	switch (action)
	{
		case context::ContextAction.NEW_FILE:
		case context::ContextAction.NEW_FOLDER:
			{
				*pending_kind = action == context::ContextAction.NEW_FILE ? 0 : 1;
				*pending_parent = app.context_parent;
				*pending_world = app.context_world;
				name_prompt.open_with(*pending_kind == 0 ? "New file" : "New folder", "");
				break;
			}
		case context::ContextAction.OPEN_PROJECT:
			run_command(commands::CommandId.OPEN, app);
			break;
		case context::ContextAction.TOGGLE_CARD:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len())
				{
					project.set_card_open(app.context_card, !project.cards[app.context_card].open);
					if (project.cards[app.context_card].open)
					{
						app.mods.dispatch_file_open(app.context_card);
					}
					else
					{
						app.mods.dispatch_file_close(app.context_card);
					}
				}
				break;
			}
		case context::ContextAction.RENAME_CARD:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len())
				{
					app.pending_rename_card = app.context_card;
					*pending_kind = 2;
					name_prompt.open_with("Rename", project.cards[app.context_card].name);
				}
				break;
			}
		case context::ContextAction.DUPLICATE_CARD:
			{
				int duplicate = project.duplicate_card(app.context_card, app.context_world);
				if (duplicate < 0)
				{
					notifier.push("Could not duplicate");
				}
				else
				{
					project.snap_card_to_grid(duplicate, canvas.camera.zoom);
					notifier.push("Duplicated");
				}
				break;
			}
		case context::ContextAction.COPY_PATH:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len())
				{
					@pool()
					{
						rl::set_clipboard_text(((String)project.cards[app.context_card].path).zstr_tcopy());
					};
					notifier.push("Path copied");
				}
				break;
			}
		case context::ContextAction.DELETE_CARD:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len())
				{
					app.pending_delete_card = app.context_card;
					RLVector2 center = {
						(float)rl::get_screen_width() / 2.0f,
						(float)rl::get_screen_height() / 2.0f,
					};
					delete_menu.open_at(center, { "Delete", "Cancel" });
				}
				break;
			}
		case context::ContextAction.MINIMIZE_CARD:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len())
				{
					FileCard* mc = &project.cards[app.context_card];
					mc.rect.width = editor::min_card_width(app.metrics);
					mc.rect.height = editor::min_card_height(app.metrics);
					project.invalidate_bounds();
				}
				break;
			}
		case context::ContextAction.GO_TO_DEFINITION:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len() && app.context_offset >= 0)
				{
					int index    = project.focus(app.context_card);
					FileCard* cc = &project.cards[index];
					editor::ensure_buffer(cc, project.allocator);
					if (cc.buffer)
					{
						cc.cursor = (usz)app.context_offset;
						cc.selection_anchor = cc.cursor;
						if (!lsp::lsp_request_definition(
							(String)cc.path,
							cc.buffer,
							cc.cursor
						)) notifier.push("No definition provider");
					}
				}
				break;
			}
		case context::ContextAction.REFERENCES:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len() && app.context_offset >= 0)
				{
					int index    = project.focus(app.context_card);
					FileCard* cc = &project.cards[index];
					editor::ensure_buffer(cc, project.allocator);
					if (cc.buffer)
					{
						cc.cursor = (usz)app.context_offset;
						cc.selection_anchor = cc.cursor;
						if (!lsp::lsp_request_references(
							(String)cc.path,
							cc.buffer,
							cc.cursor
						)) notifier.push("No references provider");
					}
				}
				break;
			}
		case context::ContextAction.CODE_ACTIONS:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len() && app.context_offset >= 0)
				{
					int index    = project.focus(app.context_card);
					FileCard* cc = &project.cards[index];
					editor::ensure_buffer(cc, project.allocator);
					if (cc.buffer)
					{
						cc.cursor = (usz)app.context_offset;
						cc.selection_anchor = cc.cursor;
						if (!lsp::lsp_request_code_actions(
							(String)cc.path,
							cc.buffer,
							cc.cursor
						)) notifier.push("No code action provider");
					}
				}
				break;
			}
		case context::ContextAction.UNDO:
			run_command(commands::CommandId.UNDO, app);
			break;
		case context::ContextAction.REDO:
			run_command(commands::CommandId.REDO, app);
			break;
		case context::ContextAction.CUT:
			run_command(commands::CommandId.CUT, app);
			break;
		case context::ContextAction.COPY:
			run_command(commands::CommandId.COPY, app);
			break;
		case context::ContextAction.PASTE:
			run_command(commands::CommandId.PASTE, app);
			break;
		case context::ContextAction.SELECT_ALL:
			run_command(commands::CommandId.SELECT_ALL, app);
			break;
		case context::ContextAction.FIND:
			run_command(commands::CommandId.FIND, app);
			break;
		case context::ContextAction.REPLACE:
			run_command(commands::CommandId.REPLACE, app);
			break;
		case context::ContextAction.SAVE:
			run_command(commands::CommandId.SAVE, app);
			break;
		case context::ContextAction.EXIT_FOCUS:
			run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
			break;
		case context::ContextAction.MOVE_TO_ROOT:
			move_context_cards_to(app, project::ROOT_FOLDER);
			break;
		case context::ContextAction.MOVE_TO_PARENT_FOLDER:
			{
				if (app.context_card >= 0 && app.context_card < (int)project.cards.len())
				{
					int folder = project.cards[app.context_card].folder;
					if (folder >= 0 && folder < (int)project.folders.len())
					{
						move_context_cards_to(app, project.folders[folder].parent);
					}
				}
				break;
			}
		case context::ContextAction.SET_COLOR:
			{
				int tag = chosen >= 0 && chosen < (int)app.context_item_count ? app.context_items[chosen].index : 0;
				if (tag < 0 || tag >= (int)card::ColorTag.COUNT) tag = 0;
				if (app.context_target == context::ContextTarget.CARD && app.context_card >= 0
					&& app.context_card < (int)project.cards.len())
				{
					project.cards[app.context_card].color = (card::ColorTag)tag;
				}
				else if (app.context_target == context::ContextTarget.CLUSTER && app.context_parent >= 0
					&& app.context_parent < (int)project.folders.len())
				{
					project.folders[app.context_parent].color = (card::ColorTag)tag;
				}
				break;
			}
		case context::ContextAction.MOD_ITEM:
			{
				(void)app.mods.run_menu_item(app.context_items[chosen].index);
				break;
			}
	}
}