module yun;

import raylib6::rl;
import std::math::geometry;
import yun::card;
import yun::commands;
import yun::context;
import yun::editor;
import yun::input;
import yun::keymap;
import yun::lsp;
import yun::project;
import yun::topbar;
import yun::ui;

fn void close_overlays(App* app)
{
	ai_panel_hold_for_overlay(app);
	app.browser.close();
	app.palette.close();
	app.settings_panel.close();
	app.problems.close();
	app.name_prompt.close();
	app.vim_command.close();
	app.theme_menu.close();
	app.profile_menu.close();
	app.context_menu.close();
	app.close_menu.close();
	app.delete_menu.close();
	app.reload_menu.close();
	app.recovery_menu.close();
	app.definition_menu.close();
	app.search.close();
	app.symbols.close();
	app.find_bar.close();
}

fn bool poll_overlay_topbar(Shell* s)
{
	if (!s.app.bar) return false;
	RLVector2 mouse   =  ui::interaction_pointer();
	int active_before =  s.app.bar.active;
	bool zoom_hold    =  s.app.bar.zoom_repeat.direction != 0;
	bool engaging     =  zoom_hold || ((input::mouse_button_pressed(
		rl::RLMouseButton.LEFT
	) || input::mouse_button_released(
		rl::RLMouseButton.LEFT
	)) && (topbar::contains_screen(mouse) || active_before >= 0));
	bool focused      =  s.app.ui_mode != null && *s.app.ui_mode == UiMode.TOP_BAR;
	int cmd           = -1;
	@pool()
	{
		topbar::TopBarFrame frame = topbar_frame_for_shell(s);
		cmd = s.app.bar.update_frame_screen(frame, s.frame_now, focused, false);
	};
	if (cmd >= 0)
	{
		run_command((commands::CommandId)cmd, &s.app);
		return true;
	}
	return engaging;
}

fn void poll_global(keymap::Keymap* keymap, App* app)
{
	int cmd = keymap.poll(commands::CTX_GLOBAL);
	if (cmd >= 0) run_command((commands::CommandId)cmd, app);
}

fn bool poll_ai_panel_toggle(keymap::Keymap* keymap, App* app)
{
	if (!keymap) return false;
	if (!keymap.pressed((int)commands::CommandId.AI_TOGGLE_PANEL, commands::CTX_GLOBAL)) return false;
	run_command(commands::CommandId.AI_TOGGLE_PANEL, app);
	return true;
}

fn int keypad_zoom_command()
{
	if (input::key_pressed_repeat(rl::RLKeyboardKey.KP_ADD)) return (int)commands::CommandId.ZOOM_IN;
	if (input::key_pressed_repeat(rl::RLKeyboardKey.KP_SUBTRACT)) return (int)commands::CommandId.ZOOM_OUT;
	return -1;
}

fn void open_context_menu(App* app, context::ContextTarget target, int card, int folder, RLVector2 world, int offset)
{
	project::Project* project = app.project;
	bool card_preview         = card >= 0 && card < (int)project.cards.len() && project.cards[card].preview;
	app.context_card = card;
	app.context_parent = folder;
	app.context_target = target;
	app.context_world = world;
	app.context_offset = card_preview ? -1 : offset;

	bool card_open     = card >= 0 && project.cards[card].open;
	bool card_missing  = card >= 0 && project.cards[card].missing;
	bool editing       = card_open && card >= 0 && card == project.focused && (offset >= 0 || card_preview);
	bool has_selection = editing && project.has_selection();
	bool can_define    = !card_preview && offset >= 0 && card_open && card >= 0 && card == project.focused;
	app.context_item_count = context::build(
		target,
		card_open,
		card_missing,
		*app.project_open,
		can_define,
		editing,
		has_selection,
		project.focus_card >= 0,
		app.context_items[0:context::CONTEXT_MAX_ITEMS],
		card_preview
	);
	if (target == context::ContextTarget.CARD && card >= 0 && card < (int)project.cards.len())
	{
		int card_folder = project.cards[card].folder;
		if (card_folder != project::ROOT_FOLDER && card_folder >= 0 && card_folder < (int)project.folders.len()
			&& app.context_item_count < context::CONTEXT_MAX_ITEMS)
		{
			app.context_items[app.context_item_count] = {
				.label = "Move to Root",
				.action = context::ContextAction.MOVE_TO_ROOT,
				.enabled = !card_missing,
			};
			app.context_item_count++;
			int parent = project.folders[card_folder].parent;
			if (parent != project::ROOT_FOLDER && app.context_item_count < context::CONTEXT_MAX_ITEMS)
			{
				app.context_items[app.context_item_count] = {
					.label = "Move to Parent Folder",
					.action = context::ContextAction.MOVE_TO_PARENT_FOLDER,
					.enabled = !card_missing,
				};
				app.context_item_count++;
			}
		}
	}
	bool has_color = (target == context::ContextTarget.CARD && card >= 0 && card < (int)project.cards.len())
		|| (target == context::ContextTarget.CLUSTER && folder >= 0 && folder < (int)project.folders.len());
	if (has_color)
	{
		card::ColorTag current = target == context::ContextTarget.CARD
			? project.cards[card].color
			: project.folders[folder].color;
		app.context_color = (int)current;
	}
	if (app.mods && target == context::ContextTarget.CANVAS)
	{
		for (int i = 0; i < app.mods.menu_count() && app.context_item_count < context::CONTEXT_MAX_ITEMS; i++)
		{
			if (!app.mods.menu_available(i)) continue;
			app.context_items[app.context_item_count] = {
				.label = app.mods.menu_label(i),
				.action = context::ContextAction.MOD_ITEM,
				.enabled = true,
				.index = i,
			};
			app.context_item_count++;
		}
	}

	@pool()
	{
		String[context::CONTEXT_MAX_ITEMS] labels;
		bool[context::CONTEXT_MAX_ITEMS] enabled;
		for (usz i = 0; i < app.context_item_count; i++)
		{
			context::ContextItem item = app.context_items[i];
			int cmd                   = context::command_for(item.action);
			String hint               = cmd >= 0 ? app.keymap.shortcut((commands::CommandId)cmd) : "";
			labels[i] = hint.len > 0 ? string::format(tmem, "%s   %s", item.label, hint) : item.label;
			enabled[i] = item.enabled;
		}
		RLVector2 screen = rl::get_world_to_screen2d(world, app.canvas.camera);
		app.context_menu.open_with(screen, labels[0:app.context_item_count], enabled[0:app.context_item_count]);
		if (has_color) app.context_menu.set_color_row(app.context_color);
	};
}

fn void handle_right_click(App* app, project::Project* project, EditorMetrics metrics, RLVector2 world)
{
	int card   = project.hit_test(world);
	int folder = project.cluster_hit(world);

	context::ContextTarget target = context::ContextTarget.CANVAS;
	if (card >= 0)
	{
		target = context::ContextTarget.CARD;
	}
	else if (folder >= 0)
	{
		target = context::ContextTarget.CLUSTER;
	}

	bool preview_card =  card >= 0 && card < (int)project.cards.len() && project.cards[card].open
		&& project.cards[card].preview;
	int offset        = -1;
	if (!preview_card && card >= 0 && project.cards[card].open && project.cards[card].buffer)
	{
		FileCard* cc = &project.cards[card];
		editor::fold_sync_card(cc, project.allocator);
		float reserve = project.editor_bottom_reserve_for_target(card, metrics, true);
		Rect text     = editor::text_rect(cc.rect, metrics, cc.buffer.line_count(), reserve);
		if (world[0] >= text.x && world[0] <= text.x + text.width && world[1] >= text.y
			&& world[1] <= text.y + text.height)
		{
			offset = (int)editor::offset_for_point(
				cc.buffer,
				world[0] - text.x + metrics.padding_x,
				world[1] - text.y + metrics.padding_y,
				cc.scroll,
				cc.scroll_x,
				metrics,
				lsp::lsp_inlay_hints_for((String)cc.path),
				cc.folds
			);
		}
	}
	if (preview_card)
	{
		int index    = project.focus_preserve_source_selection(card);
		FileCard* cc = &project.cards[index];
		editor::ensure_buffer(cc, project.allocator);
		*app.ui_mode = UiMode.EDIT;
		*app.edit_grace_frames = 2;
	}
	else if (offset >= 0 && card >= 0)
	{
		int index    = project.focus(card);
		FileCard* cc = &project.cards[index];
		editor::ensure_buffer(cc, project.allocator);
		if (cc.buffer)
		{
			usz sel_start = 0;
			usz sel_end   = 0;
			editor::selection_range(cc.selection_anchor, cc.cursor, &sel_start, &sel_end);
			if (offset < (int)sel_start || offset > (int)sel_end)
			{
				cc.cursor = (usz)offset;
				cc.selection_anchor = cc.cursor;
			}
			usz line = cc.buffer.line_of(cc.cursor);
			cc.preferred_column = editor::column_for_offset(cc.buffer, line, cc.cursor);
			*app.ui_mode = UiMode.EDIT;
			*app.edit_grace_frames = 2;
		}
	}
	open_context_menu(app, target, card, folder, world, offset);
}