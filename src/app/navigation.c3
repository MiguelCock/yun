module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::canvas;
import yun::card;
import yun::commands;
import yun::editor;
import yun::findbar;
import yun::hover;
import yun::input;
import yun::keymap;
import yun::lsp;
import yun::project;

fn bool has_focused_buffer(project::Project* project)
{
	if (project.has_explicit_empty_selection()) return false;
	int index = project.focused;
	return index >= 0 && index < (int)project.cards.len() && project.cards[index].buffer != null;
}

fn void enter_edit_mode(
	project::Project* project,
	canvas::Canvas* canvas,
	editor::EditorMetrics metrics,
	UiMode* ui_mode,
	int* edit_grace_frames
)
{
	if (project.has_explicit_empty_selection()) return;
	if (project.selected_cluster >= 0)
	{
		int folder = project.selected_cluster;
		project.enter_folder(folder);
		Rect r = project.cluster_visual_bounds(folder);
		if (r.width > 0.0f) canvas.target.target = { r.x + r.width / 2.0f, r.y + r.height / 2.0f };
		return;
	}

	bool enter = false;
	if (project.selected >= 0)
	{
		int idx = project.focus(project.selected);
		if (idx >= 0 && idx < (int)project.cards.len())
		{
			project.select_card(idx);
			editor::ensure_buffer(&project.cards[idx], project.allocator);
			project.reveal_focused(metrics);
			enter = true;
		}
	}
	else if (project.focused >= 0)
	{
		project.select_card(project.focused);
		enter = true;
	}
	if (enter && project.focused >= 0)
	{
		project.vim_state.reset();
		*ui_mode = UiMode.EDIT;
		*edit_grace_frames = 2;
		FileCard* card = project.focused_card();
		if (card) canvas.target.target = card.center();
	}
}

fn bool is_select_command(int cmd)
{
	return cmd == (int)commands::CommandId.SELECT_LEFT || cmd == (int)commands::CommandId.SELECT_RIGHT
		|| cmd == (int)commands::CommandId.SELECT_UP
		|| cmd == (int)commands::CommandId.SELECT_DOWN;
}

fn int held_move_dir(keymap::Keymap* keymap)
{
	if (keymap.held(
		(int)commands::CommandId.SELECT_LEFT,
		commands::CTX_MOVE
	) || rl::is_key_down(rl::RLKeyboardKey.LEFT)) return (int)commands::CommandId.SELECT_LEFT;
	if (keymap.held(
		(int)commands::CommandId.SELECT_RIGHT,
		commands::CTX_MOVE
	) || rl::is_key_down(rl::RLKeyboardKey.RIGHT)) return (int)commands::CommandId.SELECT_RIGHT;
	if (keymap.held(
		(int)commands::CommandId.SELECT_UP,
		commands::CTX_MOVE
	) || rl::is_key_down(rl::RLKeyboardKey.UP)) return (int)commands::CommandId.SELECT_UP;
	if (keymap.held(
		(int)commands::CommandId.SELECT_DOWN,
		commands::CTX_MOVE
	) || rl::is_key_down(rl::RLKeyboardKey.DOWN)) return (int)commands::CommandId.SELECT_DOWN;
	return 0;
}

fn int target_card_index(project::Project* project)
{
	if (project.has_explicit_empty_selection()) return -1;
	if (project.selected >= 0 && project.selected < (int)project.cards.len()) return project.selected;
	if (project.focused >= 0 && project.focused < (int)project.cards.len()) return project.focused;
	return -1;
}

fn int focus_mode_target(project::Project* project, UiMode mode)
{
	if (project.has_explicit_empty_selection()) return -1;
	int index = mode == UiMode.EDIT ? project.focused : project.selected;
	if (index < 0 || index >= (int)project.cards.len())
	{
		index = mode == UiMode.EDIT ? project.selected : project.focused;
	}
	if (index < 0 || index >= (int)project.cards.len()) return -1;
	return index;
}

fn void fit_selected_for_grab(project::Project* project, canvas::Canvas* canvas)
{
	Rect item = project.selection_bounds();
	if (item.width <= 0.0f || item.height <= 0.0f) return;
	float fit = canvas.target_fit_zoom(item, canvas::FIT_MARGIN);
	if (fit < canvas.target.zoom) canvas.target.zoom = fit;
	if (canvas.camera_locked())
	{
		canvas.track_target_rect(item);
		if (canvas.target.target[0] != item.x + item.width * 0.5f
			|| canvas.target.target[1] != item.y + item.height * 0.5f)
		{
			canvas.target.target = { item.x + item.width * 0.5f, item.y + item.height * 0.5f };
		}
	}
	else
	{
		canvas.ensure_item_visible(item, 0.08f);
	}
}

fn void focus_camera_on_line(
	project::Project* project,
	canvas::Canvas* canvas,
	editor::EditorMetrics metrics,
	FileCard* card,
	usz line
)
{
	if (project.focus_card >= 0)
	{
		if (project.focused != project.focus_card) (void)project.refocus(project.focused, canvas);
		project.mark_jump((String)card.path, line, rl::get_time());
		return;
	}
	Rect text = editor::text_rect(
		card.rect,
		metrics,
		card.buffer.line_count(),
		project.editor_bottom_reserve(project.focused, metrics, project.editing)
	);
	usz visible_row  = card.folds ? card.folds.visible_line_for(card.buffer.line_count(), line) : line;
	float world_y    = text.y + editor::line_top_y(visible_row, card.scroll, metrics) + metrics.line_height * 0.5f;
	RLVector2 center = card.center();
	canvas.target.target = { center[0], world_y };
	if (canvas.target.zoom < canvas::settings().jump_zoom_min) canvas.target.zoom = canvas::settings().jump_zoom_target;
	project.mark_jump((String)card.path, line, rl::get_time());
}

fn void navigate_to_location(
	project::Project* project,
	canvas::Canvas* canvas,
	editor::EditorMetrics metrics,
	String path,
	uint line,
	uint character
)
{
	int index = project.find_card(path);
	if (index < 0)
	{
		bool ephemeral = false;
		String target  = path;
		if (!project::path_is_inside((String)project.root, path))
		{
			String? copied = project.external_copy(path);
			if (catch err = copied)
			{
				return;
			}
			target = copied;
			ephemeral = true;
		}
		RLVector2 center = {
			(float)rl::get_screen_width() / 2.0f,
			(float)rl::get_screen_height() / 2.0f,
		};
		RLVector2 world = canvas.screen_to_world(center);
		index = project.add_card(target, world);
		if (ephemeral && target.len) target.free(project.allocator);
		if (index >= 0 && ephemeral && project.focused >= 0)
		{
			project.cards[project.focused].ephemeral = true;
		}
	}
	if (index < 0) return;

	project.reveal_card(index);
	project.focus(index);
	FileCard* card = project.focused_card();
	if (!card) return;
	editor::ensure_buffer(card, project.allocator);
	if (!card.buffer) return;
	if (project.focus_card >= 0 && project.focus_card != index)
	{
		if (!project.refocus(index, canvas)) return;
		card = &project.cards[index];
	}

	editor::fold_sync_card(card, project.allocator);
	card.cursor = lsp::offset_from_position(card.buffer, line, character);
	card.selection_anchor = card.cursor;
	usz card_line = card.buffer.line_of(card.cursor);
	editor::fold_reveal_line(card, project.allocator, card_line);
	card.cursor = lsp::offset_from_position(card.buffer, line, character);
	card.selection_anchor = card.cursor;
	card.preferred_column = editor::column_for_offset(card.buffer, card_line, card.cursor);
	Rect text = editor::text_rect(
		card.rect,
		metrics,
		card.buffer.line_count(),
		project.editor_bottom_reserve(index, metrics, project.editing)
	);
	card.scroll = editor::scroll_to_reveal(card.buffer, metrics, text.height, card.cursor, card.scroll, card.folds);
	card.scroll_x = editor::scroll_x_to_reveal(
		card.buffer,
		metrics,
		text.width,
		card.cursor,
		card.scroll_x,
		lsp::lsp_inlay_hints_for((String)card.path)
	);
	focus_camera_on_line(project, canvas, metrics, card, card_line);
}

fn void clear_definitions(List{lsp::DefinitionTarget}* list)
{
	for (sz i = 0; i < list.len(); i++)
	{
		if ((*list)[i].path.len) (*list)[i].path.free(list.allocator);
	}
	list.clear();
}

fn void clear_pending_definitions(List{lsp::DefinitionTarget}* list)
{
	clear_definitions(list);
	list.free();
}

fn void clear_actions(List{lsp::CodeActionItem}* list)
{
	for (sz i = 0; i < list.len(); i++)
	{
		lsp::lsp_code_action_free(&(*list)[i], mem);
	}
	list.clear();
}

fn void clear_pending_actions(List{lsp::CodeActionItem}* list)
{
	clear_actions(list);
	list.free();
}

fn bool draw_signature_help(
	project::Project* project,
	canvas::Canvas* canvas,
	editor::EditorMetrics metrics,
	RLFont font
)
{
	FileCard* card = project.focused_card();
	if (!card || !card.buffer) return false;
	if (!lsp::lsp_signature_valid((String)card.path, card.cursor)) return false;
	Rect text = editor::text_rect(
		card.rect,
		metrics,
		card.buffer.line_count(),
		project.editor_bottom_reserve(project.focused, metrics, project.editing)
	);
	Rect caret = editor::caret_rect(
		card.buffer,
		text,
		card.scroll,
		card.scroll_x,
		metrics,
		card.cursor,
		lsp::lsp_inlay_hints_for((String)card.path),
		card.folds
	);
	Rect screen      = editor::world_rect_to_screen(caret, canvas.camera);
	RLVector2 anchor = { screen.x, screen.y + screen.height + 4.0f };
	hover::draw_hover(lsp::lsp_signature_message(), anchor, font);
	return true;
}

struct HoverInfo
{
	bool over;
	String path;
	PieceTable* table;
	usz offset;
	RLVector2 anchor;
	String diagnostic;
}

fn HoverInfo compute_hover(project::Project* project, canvas::Canvas* canvas, editor::EditorMetrics metrics)
{
	HoverInfo info = {
		.over = false,
		.path = "",
		.table = null,
		.offset = 0,
		.anchor = { 0.0f, 0.0f },
		.diagnostic = ""
	};
	if (project.drag_card || project.selecting || project.resizing) return info;

	FileCard* card = project.focused_card();
	if (!card || !card.buffer) return info;

	Rect text = editor::text_rect(
		card.rect,
		metrics,
		card.buffer.line_count(),
		project.editor_bottom_reserve(project.focused, metrics, project.editing)
	);
	RLVector2 mouse = input::mouse_position();
	RLVector2 world = canvas.screen_to_world(mouse);
	bool over_text  = world[0] >= text.x && world[0] <= text.x + text.width && world[1] >= text.y
		&& world[1] <= text.y + text.height;

	if (over_text)
	{
		usz offset = editor::offset_for_point(
			card.buffer,
			world[0] - text.x + metrics.padding_x,
			world[1] - text.y + metrics.padding_y,
			card.scroll,
			card.scroll_x,
			metrics,
			lsp::lsp_inlay_hints_for((String)card.path),
			card.folds
		);
		lsp::LspDiagnostic[] diags = lsp::lsp_diagnostics_for((String)card.path);
		for (usz i = 0; i < diags.len; i++)
		{
			if (editor::diagnostic_contains(card.buffer, diags[i], offset))
			{
				info.diagnostic = diags[i].message;
				info.anchor = mouse;
				return info;
			}
		}
		info.over = true;
		info.path = (String)card.path;
		info.table = card.buffer;
		info.offset = offset;
		info.anchor = mouse;
		return info;
	}

	info.over = true;
	info.path = (String)card.path;
	info.table = card.buffer;
	info.offset = card.cursor;
	Rect caret = editor::caret_rect(
		card.buffer,
		text,
		card.scroll,
		card.scroll_x,
		metrics,
		card.cursor,
		lsp::lsp_inlay_hints_for((String)card.path),
		card.folds
	);
	Rect screen = editor::world_rect_to_screen(caret, canvas.camera);
	info.anchor = { screen.x, screen.y + screen.height };
	return info;
}

fn void mark_buffer_changed(project::Project* project, findbar::FindBar* find_bar, editor::EditorMetrics metrics)
{
	project.finish_edit(metrics);
	if (find_bar) find_bar.mark_dirty();
}