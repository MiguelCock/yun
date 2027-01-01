module yun;

import std::core::mem;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::ai;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::find;
import yun::imports;
import yun::input;
import yun::menu;
import yun::minimap;
import yun::project;
import yun::skin;
import yun::text;
import yun::theme;
import yun::topbar;
import yun::ui;
import yun::update;
import yun::vim;

fn String visual_ui_mode_name(UiMode mode)
{
	switch (mode)
	{
		case MOVE:
			return "move";
		case EDIT:
			return "edit";
		case TOP_BAR:
			return "topbar";
		case CONSOLE:
			return "console";
		case SCM:
			return "source-control";
		case DIFF:
			return "diff";
		case CONFLICT:
			return "conflict";
		case HISTORY:
			return "history";
	}
}

fn String visual_camera_mode_name(canvas::CameraMode mode)
{
	switch (mode)
	{
		case canvas::CameraMode.LOCKED:
			return "locked";
		case canvas::CameraMode.FREE:
			return "free";
	}
}

fn String visual_topbar_position_name(topbar::TopBarPosition position)
{
	switch (position)
	{
		case TOP:
			return "top";
		case BOTTOM:
			return "bottom";
		case LEFT:
			return "left";
		case RIGHT:
			return "right";
	}
}

fn String visual_card_layout_name(project::CardLayout layout)
{
	switch (layout)
	{
		case project::CardLayout.GRID:
			return "grid";
		case project::CardLayout.FAN:
			return "fan";
		case project::CardLayout.DECK:
			return "deck";
	}
}

fn String visual_grid_style_name(canvas::GridStyle style)
{
	switch (style)
	{
		case canvas::GridStyle.LINES:
			return "lines";
		case canvas::GridStyle.DOTS:
			return "dots";
		case canvas::GridStyle.CROSSES:
			return "crosses";
		case canvas::GridStyle.DIAMONDS:
			return "diamonds";
	}
}

fn void visual_snapshot_copy_text(String text, char* buffer, int* out_len, int capacity)
{
	int count = (int)text.len;
	if (count > capacity) count = capacity;
	if (count > 0) mem::copy(buffer, text.ptr, (sz)count);
	*out_len = count;
}

fn String visual_widget_name(WidgetId id)
{
	if (id == 0) return "none";
	String name = ui::interaction_widget_name(id);
	return name.len > 0 ? name : "unnamed";
}

fn menu::Menu* visual_active_menu(App* app)
{
	if (app.context_menu && app.context_menu.open) return app.context_menu;
	if (app.close_menu && app.close_menu.open) return app.close_menu;
	if (app.recovery_menu && app.recovery_menu.open) return app.recovery_menu;
	if (app.delete_menu && app.delete_menu.open) return app.delete_menu;
	if (app.reload_menu && app.reload_menu.open) return app.reload_menu;
	if (app.theme_menu && app.theme_menu.open) return app.theme_menu;
	if (app.profile_menu && app.profile_menu.open) return app.profile_menu;
	if (app.definition_menu && app.definition_menu.open) return app.definition_menu;
	return null;
}

fn void visual_snapshot_copy_selection(PieceTable* table, usz anchor, usz cursor, VisualSnapshot* snap)
{
	usz len = table.length();
	if (anchor > len) anchor = len;
	if (cursor > len) cursor = len;
	usz start = anchor <= cursor ? anchor : cursor;
	usz end   = anchor <= cursor ? cursor : anchor;
	snap.selection_anchor = (int)anchor;
	snap.selection_cursor = (int)cursor;
	snap.selection_start = (int)start;
	snap.selection_end = (int)end;
	snap.selection_text_len = 0;
	if (end <= start) return;
	usz copy_len = end - start;
	if (copy_len > 255) copy_len = 255;
	if (copy_len == 0) return;
	table.copy_into(start, copy_len, &snap.selection_text[0]);
	usz skip = 0;
	while (skip < copy_len && (((int)snap.selection_text[skip] & 0xC0) == 0x80)) skip++;
	if (skip > 0)
	{
		for (usz i = skip; i < copy_len; i++) snap.selection_text[i - skip] = snap.selection_text[i];
		copy_len -= skip;
	}
	while (copy_len > 0)
	{
		int last = (int)snap.selection_text[copy_len - 1] & 0xFF;
		if ((last & 0x80) == 0) break;
		usz seq_start = copy_len - 1;
		while (seq_start > 0 && (((int)snap.selection_text[seq_start] & 0xC0) == 0x80)) seq_start--;
		int lead = (int)snap.selection_text[seq_start] & 0xFF;
		usz need = 1;
		if ((lead & 0xE0) == 0xC0)
		{
			need = 2;
		}
		else if ((lead & 0xF0) == 0xE0)
		{
			need = 3;
		}
		else if ((lead & 0xF8) == 0xF0)
		{
			need = 4;
		}
		if (seq_start + need <= copy_len) break;
		copy_len = seq_start;
	}
	snap.selection_text_len = (int)copy_len;
}

fn VisualSnapshot visual_capture_snapshot(App* app, project::Project* project, String name, int index)
{
	VisualSnapshot snap = { };
	snap.name = name;
	snap.index = index;
	snap.ui_mode = visual_ui_mode_name(*app.ui_mode);
	snap.camera_mode = visual_camera_mode_name(app.canvas.camera_mode);
	snap.topbar_position = visual_topbar_position_name(topbar::position());
	snap.theme = theme::current_name();
	snap.cards = (int)project.cards.len();
	snap.folders = (int)project.folders.len();
	snap.selected = project.selected;
	snap.selected_count = project.selection_count();
	snap.focused = project.focused;
	snap.selected_name = "";
	if (project.selected >= 0 && project.selected < (int)project.cards.len())
	{
		snap.selected_name = project.cards[(sz)project.selected].name;
	}
	snap.focused_name = "";
	if (project.focused >= 0 && project.focused < (int)project.cards.len())
	{
		snap.focused_name = project.cards[(sz)project.focused].name;
	}
	snap.zoom = app.canvas.camera.zoom;
	snap.ui_scale = ui::ui_scale();
	snap.reduced_motion = ui::reduced_motion();
	snap.card_layout = visual_card_layout_name(project.card_layout);
	int cards_open = 0;
	for (sz i = 0; i < project.cards.len(); i++)
	{
		if (project.cards[i].open) cards_open++;
	}
	snap.cards_open = cards_open;
	snap.cards_closed = (int)project.cards.len() - cards_open;
	snap.card_style = skin::card_style_name(skin::card_style());
	snap.closed_height = skin::closed_height();
	snap.arrows_mode = imports::mode_name();
	canvas::CanvasSettings cs = canvas::settings();
	snap.grid_style = visual_grid_style_name(cs.grid_style);
	snap.grid_line_width = cs.grid_line_width;
	snap.grid_dot_radius = cs.grid_dot_radius;
	snap.grid_cross_size = cs.grid_cross_size;
	snap.minimap_zoom_threshold = minimap::settings().zoom_threshold;
	snap.minimap_visible = minimap::visible(project, app.canvas);
	snap.focus_active = project.focus_card >= 0;
	snap.focus_card = project.focus_card;
	snap.focus_card_name = "";
	if (project.focus_card >= 0 && project.focus_card < (int)project.cards.len())
	{
		snap.focus_card_name = project.cards[(sz)project.focus_card].name;
	}
	WidgetId press_origin = ui::interaction_press_origin();
	snap.focused_widget = visual_widget_name(ui::interaction_focused());
	snap.hovered_widget = visual_widget_name(ui::interaction_hovered());
	snap.pressed_widget = ui::interaction_is_pressed(press_origin) ? visual_widget_name(press_origin) : "none";
	snap.captured_widget = visual_widget_name(ui::interaction_pointer_capture());
	snap.press_origin_widget = visual_widget_name(press_origin);
	snap.pointer_valid = ui::interaction_pointer_valid();
	Vec2 pointer = ui::interaction_pointer();
	snap.pointer_x = pointer[0];
	snap.pointer_y = pointer[1];
	snap.pointer_consumed = ui::interaction_frame_pointer_consumed();
	snap.focus_scope_active = ui::interaction_focus_scope() != 0;
	snap.clip_active = ui::interaction_frame_clip_depth() > 0;
	if (snap.clip_active)
	{
		Rect clip = ui::interaction_frame_clip();
		snap.clip_x = clip.x;
		snap.clip_y = clip.y;
		snap.clip_width = clip.width;
		snap.clip_height = clip.height;
	}
	snap.layer_depth = ui::interaction_frame_layer_depth();
	snap.target_count = ui::interaction_target_count();
	snap.palette_scroll = app.palette.scroll;
	snap.palette_selected = app.palette.selected;
	menu::Menu* active_menu = visual_active_menu(app);
	snap.menu_selected = active_menu != null ? active_menu.selected : -1;
	snap.menu_selected_enabled = active_menu != null && active_menu.is_enabled(active_menu.selected);
	snap.settings_scroll = (int)math::round(app.settings_panel.scroll_px);
	snap.settings_selected = app.settings_panel.selected;
	snap.clipboard = input::clipboard_view();
	snap.last_notification = "";
	if (app.notifier.items.len() > 0)
	{
		snap.last_notification = app.notifier.items[app.notifier.items.len() - 1].text;
	}
	snap.settings_open = app.settings_panel.open;
	snap.connections_open = app.connections.open;
	snap.source_control_open = app.git_panel.visible;
	snap.console_open = app.console_manager.visible;
	snap.problems_open = app.problems.open;
	snap.search_open = app.search.open;
	snap.symbols_open = app.symbols.open;
	snap.palette_open = app.palette.open;
	snap.browser_open = app.browser.open;
	snap.image_picker_open = app.settings_panel.image_picker.open;
	snap.vim_command_open = app.vim_command.open;
	snap.context_menu_open = app.context_menu.open;
	snap.ai_panel_open = app.ai_panel != null && app.ai_panel.visible;
	snap.ai_panel_focused = app.ai_panel != null && app.ai_panel.focused;
	snap.ai_sessions = app.ai_panel != null ? (int)app.ai_panel.sessions.len() : 0;
	snap.ai_active_session = app.ai_panel != null ? app.ai_panel.selected_session : -1;
	AiPanelSession* ai_session = app.ai_panel != null ? app.ai_panel.active_session() : null;
	snap.ai_entries = ai_session != null ? (int)ai_session.entries.len() : 0;
	snap.ai_streaming = ai_session != null
		&& (ai_session.streaming || ai_session.awaiting_session || ai_session.awaiting_acp_init
			|| ai_session.has_pending_prompt);
	snap.ai_permissions = app.ai_panel != null ? (int)app.ai_panel.permissions.len() : 0;
	snap.ai_proposals = app.ai_panel != null ? (int)app.ai_panel.proposals.len() : 0;
	snap.ai_diff_open = app.ai_panel != null && app.ai_panel.show_diff && app.ai_panel.active_proposal() != null;
	snap.ai_slash_open = false;
	snap.ai_chooser_open = app.ai_panel != null && app.ai_panel.chooser_open;
	snap.ai_context_menu_open = app.ai_panel != null && app.ai_panel.context_menu_open;
	snap.ai_renaming = app.ai_panel != null && app.ai_panel.renaming;
	snap.ai_model = "";
	snap.ai_variant = "";
	snap.ai_mode = "";
	if (app.ai_panel != null)
	{
		snap.ai_slash_open = ai_panel_slash_visible(
			app,
			app.ai_panel,
			ai_session,
			app.ai_panel.prompt,
			app.ai_panel.caret,
			null,
			null,
			null
		);
		if (ai_session != null)
		{
			ai::AcpConfigOption* model = ai::acp_config_options_find_model(&ai_session.config_options);
			if (model != null) snap.ai_model = model.current_value;
			ai::AcpConfigOption* variant = ai::acp_config_options_find_variant(&ai_session.config_options);
			if (variant != null) snap.ai_variant = variant.current_value;
			ai::AcpConfigOption* mode = ai::acp_config_options_find_mode(&ai_session.config_options);
			if (mode != null) snap.ai_mode = mode.current_value;
		}
	}
	snap.notifications = (int)app.notifier.items.len();
	snap.update_notice_visible = update::notice_visible(app.config);
	snap.update_notice_version = app.config.update_available_version;
	snap.vim_mode = vim::mode_name(project.vim_state.mode);
	snap.vim_cursor = 0;
	snap.vim_text_len = 0;
	snap.vim_bar_visible = project.vim_bar_visible();
	visual_snapshot_copy_text(
		vim::mode_badge(project.vim_state.mode),
		&snap.vim_bar_mode[0],
		&snap.vim_bar_mode_len,
		31
	);
	@pool()
	{
		String pending = project.vim_state.pending_text(tmem);
		visual_snapshot_copy_text(pending, &snap.vim_bar_pending[0], &snap.vim_bar_pending_len, 255);
		String prompt = "";
		if (app.vim_command != null && app.vim_command.open)
		{
			prompt = string::format(tmem, ":%s", app.vim_command.text_view());
		}
		else if (app.find_bar != null && app.find_bar.open && app.find_bar.vim_search)
		{
			prompt = string::format(tmem, "%s%s", app.find_bar.backward ? "?" : "/", app.find_bar.query_view());
		}
		visual_snapshot_copy_text(prompt, &snap.vim_bar_prompt[0], &snap.vim_bar_prompt_len, 255);
		String message = app.vim_command != null ? app.vim_command.message_view() : "";
		visual_snapshot_copy_text(message, &snap.vim_bar_message[0], &snap.vim_bar_message_len, 255);
	};
	snap.focused_dirty = false;
	snap.has_focused_buffer = false;
	snap.focused_buffer = null;
	if (project.focused >= 0 && project.focused < (int)project.cards.len())
	{
		FileCard* focused_card = &project.cards[(sz)project.focused];
		snap.focused_dirty = focused_card.dirty;
		snap.vim_cursor = (int)focused_card.cursor;
		if (focused_card.buffer)
		{
			snap.focused_buffer = focused_card.buffer;
			snap.has_focused_buffer = true;
			PieceTable* table = focused_card.buffer;
			usz copy_len      = table.length() > 255 ? 255 : table.length();
			table.copy_into(0, copy_len, &snap.vim_text[0]);
			snap.vim_text_len = (int)copy_len;
			visual_snapshot_copy_selection(table, focused_card.selection_anchor, focused_card.cursor, &snap);
		}
	}
	snap.findbar_open = app.find_bar != null && app.find_bar.open;
	snap.find_query = app.find_bar != null ? app.find_bar.query_view() : "";
	snap.find_replace = app.find_bar != null ? app.find_bar.replace_view() : "";
	snap.find_replace_field = app.find_bar != null && app.find_bar.field == find::FindField.REPLACE;
	snap.find_current = app.find_bar != null ? app.find_bar.current : 0;
	snap.find_total = app.find_bar != null ? app.find_bar.total : 0;
	snap.find_capped = app.find_bar != null && app.find_bar.capped;
	snap.skin_image_scope = skin::image_scope_name(skin::image_scope());
	snap.skin_app_image = skin::surface_ready(skin::SurfaceId.APP);
	snap.skin_card_image = skin::surface_ready(skin::SurfaceId.CARD);
	snap.skin_card_opacity = skin::surface(skin::SurfaceId.CARD).opacity;
	snap.skin_card_fps = skin::surface(skin::SurfaceId.CARD).fps;
	snap.skin_app_opacity = skin::surface(skin::SurfaceId.APP).opacity;
	snap.skin_app_fps = skin::surface(skin::SurfaceId.APP).fps;
	for (int i = 0; i < (int)skin::SurfaceId.COUNT; i++)
	{
		snap.surface_images[i] = skin::surface_ready((skin::SurfaceId)i);
	}
	snap.explorer_open = app.explorer != null && app.explorer.open;
	ui::GlassStatus glass = ui::glass_status();
	snap.glass_configured_nonoff = glass.configured != ui::GlassMode.OFF;
	snap.glass_configured = glass.configured_name;
	snap.glass_effective = glass.effective_name;
	snap.glass_reason = glass.reason;
	snap.glass_supported = glass.supported;
	snap.glass_captured = glass.captured;
	snap.glass_frame_surfaces = glass.frame_surfaces;
	snap.glass_max_surfaces = glass.max_surfaces;
	snap.glass_backdrop_width = glass.backdrop_width;
	snap.glass_backdrop_height = glass.backdrop_height;
	snap.glass_surface_texture_size = glass.surface_texture_size;
	snap.glass_frame_captures = (int)glass.frame_captures;
	snap.glass_frames_with_glass = (int)glass.frames_with_glass;
	snap.glass_surfaces_drawn = (int)glass.surfaces_drawn;
	snap.glass_fallbacks = (int)glass.fallbacks;
	snap.glass_budget_rejections = (int)glass.budget_rejections;
	snap.glass_backdrop_uploads = (int)glass.backdrop_uploads;
	snap.glass_backdrop_bytes = (int)glass.backdrop_bytes_uploaded;
	snap.glass_shader_loads = (int)glass.shader_loads;
	snap.glass_shader_failures = (int)glass.shader_failures;
	for (sz i = 0; i < project.cards.len(); i++)
	{
		if (project.cards[i].color != card::ColorTag.NONE) snap.colored_cards++;
		if (project.cards[i].folds != null) snap.folded_ranges += (int)project.cards[i].folds.folded.len();
	}
	for (sz i = 0; i < project.folders.len(); i++)
	{
		if (project.folders[i].color != card::ColorTag.NONE) snap.colored_folders++;
	}
	ai_inline_fill_snapshot(app, project, &snap);
	return snap;
}