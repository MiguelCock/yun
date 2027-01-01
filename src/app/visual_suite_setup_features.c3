module yun;

import raylib6::rl;
import std::math::geometry;
import std::math::vector;
import std::os::env;
import yun::card;
import yun::console;
import yun::editor;
import yun::find;
import yun::imports;
import yun::project;
import yun::settings;
import yun::ui;
import yun::update;

fn bool visual_suite_setup_interaction(App* app, project::Project* project, int state)
{
	if (state < 48 || state > 52) return true;
	switch (state)
	{
		case 48:
			app.canvas.camera_manual = false;
			app.canvas.free_camera();
			if (project.cards.len() > 0)
			{
				int index = project.focused >= 0 && project.focused < (int)project.cards.len() ? project.focused : 0;
				project.selected = index;
				project.selected_cluster = -1;
				editor::ensure_buffer(&project.cards[index], project.allocator);
				Rect card = project.cards[index].effective_rect();
				app.canvas.camera.target = { card.x + card.width * 0.5f, card.y + card.height * 0.5f };
				app.canvas.target.target = app.canvas.camera.target;
				app.canvas.camera.zoom = 0.55f;
				app.canvas.target.zoom = 0.55f;
			}
		case 49:
			if (project.cards.len() >= 3)
			{
				int primary = 0;
				for (sz i = 0; i < project.cards.len(); i++)
				{
					if (project.cards[i].name.compare_to("demo.c3") == 0)
					{
						primary = (int)i;
						break;
					}
				}
				project.focused = -1;
				project.select_card(primary);
				if (primary + 1 < (int)project.cards.len()) project.selection_add(primary + 1);
				if (primary + 2 < (int)project.cards.len()) project.selection_add(primary + 2);
				float min_x = project.cards[primary].rect.x;
				float min_y = project.cards[primary].rect.y;
				float max_x = min_x + project.cards[primary].rect.width;
				float max_y = min_y + project.cards[primary].rect.height;
				for (int k = 1; k <= 2; k++)
				{
					int index = primary + k;
					if (index >= (int)project.cards.len()) continue;
					Rect r = project.cards[index].rect;
					min_x = math::min(min_x, r.x);
					min_y = math::min(min_y, r.y);
					max_x = math::max(max_x, r.x + r.width);
					max_y = math::max(max_y, r.y + r.height);
				}
				RLVector2 start = { min_x - 20.0f, min_y - 20.0f };
				RLVector2 end   = { max_x + 20.0f, max_y + 20.0f };
				project.begin_marquee(start, app.canvas.camera.zoom);
				project.update_marquee(end);
				project.marquee_holding = false;
				Rect focus_rect = {
					.x = start[0] - 40.0f,
					.y = start[1] - 40.0f,
					.width = end[0] - start[0] + 80.0f,
					.height = end[1] - start[1] + 80.0f,
				};
				app.canvas.camera.target = {
					focus_rect.x + focus_rect.width * 0.5f,
					focus_rect.y + focus_rect.height * 0.5f,
				};
				app.canvas.target.target = app.canvas.camera.target;
				Rect usable = app.canvas.usable_rect();
				float zoom  = math::min(usable.width / focus_rect.width, usable.height / focus_rect.height);
				if (zoom > 0.9f) zoom = 0.9f;
				if (zoom < 0.1f) zoom = 0.1f;
				app.canvas.camera.zoom = zoom;
				app.canvas.target.zoom = zoom;
			}
		case 50:
			{
				int card_index = visual_find_card(project, "demo.c3");
				if (card_index >= 0)
				{
					int index = project.focus(card_index);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					*app.ui_mode = UiMode.EDIT;
					visual_findbar_clear(app.find_bar);
					visual_findbar_type(app.find_bar, find::FindField.QUERY, "hello");
					visual_findbar_type(app.find_bar, find::FindField.REPLACE, "replacement_value_that_scrolls");
					app.find_bar.research(project.cards[index].buffer);
					visual_pan_card(app, project, index, 0.9f, 120.0f, 30.0f);
				}
			}
		case 51:
			{
				int card_index = visual_find_card(project, "demo.c3");
				if (card_index >= 0)
				{
					int index = project.focus(card_index);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					*app.ui_mode = UiMode.EDIT;
					visual_findbar_clear(app.find_bar);
					visual_findbar_type(app.find_bar, find::FindField.QUERY, "hello");
					visual_findbar_type(app.find_bar, find::FindField.REPLACE, "hi");
					app.find_bar.research(project.cards[index].buffer);
					if (app.find_bar.replace_current(
						project.cards[index].buffer,
						project.cards[index].history,
						0.0,
						&project.cards[index].cursor,
						&project.cards[index].selection_anchor,
						&project.vim_state
					))
					{
						project.finish_edit(app.metrics);
						app.find_bar.research(project.cards[index].buffer);
					}
					app.find_bar.close();
					visual_pan_card(app, project, index, 0.95f, 90.0f, 25.0f);
				}
			}
		case 52:
			{
				app.config.settings.set_bool(settings::SettingId.CONSOLE_PTY, true, settings::SettingLayer.GLOBAL);
				$if !env::WIN32:
					app.config.settings.set_string(
						settings::SettingId.CONSOLE_SHELL,
						"/bin/sh",
						settings::SettingLayer.GLOBAL
					);
				$endif
				set_console_settings(app.config);
				app.console_manager.apply_settings(console::settings());
				app.console_manager.open();
				focus_console(app);
				g_visual.terminal_sent = false;
				if (app.console_manager.active_console())
				{
					Console* terminal_console = app.console_manager.active_console();
					@pool()
					{
						terminal_console.restore_cwd(string::format(tmem, "%s/src", (String)project.root));
					};
					if (!terminal_console.start_terminal(80, 24)) return false;
				}
				else
				{
					return false;
				}
			}
	}
	return true;
}

fn bool visual_suite_setup_harness(App* app, project::Project* project, int state)
{
	if (state < 72) return true;
	switch (state)
	{
		case 72:
			{
				String[] items = { "Open File", "Unavailable action", "Rename", "Delete" };
				bool[] enabled = { true, false, true, true };
				app.context_menu.open_with({ 360.0f, 220.0f }, items, enabled);
				if (!app.context_menu.open) return false;
			}
		case 73:
			{
				visual_suite_set_theme(app, "yun_light");
				String[] items = { "Open File", "Unavailable action", "Rename", "Delete" };
				bool[] enabled = { true, false, true, true };
				app.context_menu.open_with({ 360.0f, 220.0f }, items, enabled);
				app.context_menu.selected = 2;
				if (!app.context_menu.open) return false;
			}
		case 74:
			{
				project.clear_selection_explicit();
				app.palette.show();
				app.palette.filter();
				if (!app.palette.open) return false;
			}
		case 75:
			{
				visual_suite_set_theme(app, "yun_light");
				app.palette.show();
				(void)app.palette.paste_text("zzzz");
				app.palette.filter();
				if (!app.palette.open || app.palette.results.len() != 0) return false;
			}
		case 76:
			{
				visual_suite_apply_ui_scale(app, 1.25f);
				app.palette.show();
				(void)app.palette.paste_text("open");
				app.palette.filter();
				if (!app.palette.open) return false;
				Rect panel = app.palette.panel_rect();
				Rect list  = app.palette.list_bounds(panel);
				visual_suite_set_pointer({ list.x + 12.0f, list.y + (float)ui::px(13) });
			}
		case 77:
			{
				ai_panel_visual_setup(app, 0);
				if (!app.ai_panel || !app.ai_panel.visible) return false;
				AiPanelLayout layout = ai_panel_layout(app);
				Rect hover_rect      = layout.close_button;
				visual_suite_set_pointer(
					{ hover_rect.x + hover_rect.width * 0.5f, hover_rect.y + hover_rect.height * 0.5f }
				);
			}
		case 78:
			{
				app.config.settings.set_string(
					settings::SettingId.CANVAS_CARD_LAYOUT,
					"grid",
					settings::SettingLayer.GLOBAL
				);
				project.set_card_layout(project::CardLayout.GRID);
				project.layout();
				int index = visual_find_card(project, "README.md");
				if (index < 0) index = visual_find_card(project, "demo.c3");
				if (index < 0 && project.cards.len() > 0) index = 0;
				if (index < 0) return false;
				project.selected = index;
				project.focused = -1;
				editor::ensure_buffer(&project.cards[index], project.allocator);
				Rect card = project.cards[index].effective_rect();
				app.canvas.camera_manual = true;
				app.canvas.free_camera();
				app.canvas.camera.target = {
					card.x + card.width * 0.5f,
					card.y + card.height * 0.5f,
				};
				app.canvas.target.target = app.canvas.camera.target;
				app.canvas.camera.zoom = 0.75f;
				app.canvas.target.zoom = 0.75f;
				app.canvas.camera.offset = {
					app.canvas.usable_offset_x(),
					app.canvas.usable_offset_y(),
				};
				app.canvas.target.offset = app.canvas.camera.offset;
				Vec2 title_world = { card.x + card.width * 0.5f, card.y + 17.0f };
				visual_suite_set_pointer(ui::interaction_world_to_screen(title_world, app.canvas.camera));
				visual_suite_set_pointer_button(true, true);
			}
		case 80:
			{
				ui::interaction_register_target(
					ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 8800),
					"component.showcase",
					visual_suite_component_panel_rect()
				);
			}
	}
	return true;
}

fn bool visual_suite_setup_showcase(App* app, project::Project* project, int state)
{
	if (state < 62 || state > 69) return true;
	switch (state)
	{
		case 62:
			{
				card::ColorTag[] palette = {
					card::ColorTag.RED,
					card::ColorTag.ORANGE,
					card::ColorTag.YELLOW,
					card::ColorTag.GREEN,
					card::ColorTag.TEAL,
					card::ColorTag.BLUE,
					card::ColorTag.PURPLE,
					card::ColorTag.PINK,
				};
				for (sz i = 0; i < project.cards.len(); i++)
				{
					project.cards[i].color = palette[(usz)(i % (sz)palette.len)];
					editor::ensure_buffer(&project.cards[i], project.allocator);
				}
				if (project.folders.len() > 0) project.folders[0].color = card::ColorTag.TEAL;
				int demo = visual_find_card(project, "demo.c3");
				if (demo >= 0)
				{
					int index = project.focus(demo);
					project.selected = index;
				}
				project.set_card_layout(project::CardLayout.GRID);
				project.layout();
				visual_suite_fit_effective_cards(app, project, 56.0f);
			}
		case 63:
			{
				int demo = visual_find_card(project, "demo.c3");
				if (demo >= 0)
				{
					int index = project.focus(demo);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					project.cards[index].color = card::ColorTag.BLUE;
				}
				int util = visual_find_card(project, "util.c3");
				if (util >= 0) project.cards[util].color = card::ColorTag.GREEN;
				int web = visual_find_card(project, "web.ts");
				if (web >= 0) project.cards[web].color = card::ColorTag.PURPLE;
				int readme = visual_find_card(project, "README.md");
				if (readme >= 0) project.cards[readme].color = card::ColorTag.PINK;
				if (project.folders.len() > 0) project.folders[0].color = card::ColorTag.TEAL;
				if (app.explorer) app.explorer.set_open(app, true);
				if (demo >= 0) visual_pan_card(app, project, demo, 0.82f, 80.0f, 20.0f);
			}
		case 64:
			{
				int demo = visual_find_card(project, "demo.c3");
				if (demo < 0) return false;
				int index = project.focus(demo);
				project.selected = index;
				FileCard* card = &project.cards[index];
				editor::ensure_buffer(card, project.allocator);
				if (!card.buffer) return false;
				editor::fold_sync_card(card, project.allocator);
				usz fold_line = 6;
				if (fold_line < card.buffer.line_count())
				{
					FoldRange range;
					if (!card.folds || !card.folds.candidate_for_line(fold_line, &range))
					{
						for (usz line = 0; line < card.buffer.line_count(); line++)
						{
							if (card.folds && card.folds.candidate_for_line(line, &range))
							{
								fold_line = line;
								break;
							}
						}
					}
					card.cursor = card.buffer.line_start(fold_line);
					card.selection_anchor = card.cursor;
					(void)editor::fold_toggle_at_cursor(card, project.allocator, null);
				}
				*app.ui_mode = UiMode.EDIT;
				*app.edit_grace_frames = 0;
				project.editing = true;
				visual_pan_card(app, project, index, 0.92f, 0.0f, 0.0f);
			}
		case 65:
			{
				int main_index = visual_find_card(project, "arrow_main.c3");
				int util_index = visual_find_card(project, "arrow_util.c3");
				int readme     = visual_find_card(project, "README.md");
				if (main_index < 0 || util_index < 0) return false;
				project.cards[main_index].rect = {
					.x = 90.0f,
					.y = 200.0f,
					.width = 320.0f,
					.height = 250.0f,
				};
				project.cards[util_index].rect = {
					.x = 720.0f,
					.y = 200.0f,
					.width = 320.0f,
					.height = 250.0f,
				};
				for (sz i = 0; i < project.cards.len(); i++)
				{
					if ((int)i == main_index || (int)i == util_index || (int)i == readme) continue;
					project.cards[i].rect = {
						.x = -6000.0f - (float)i * 400.0f,
						.y = -3000.0f,
						.width = 240.0f,
						.height = 160.0f,
					};
				}
				if (readme >= 0)
				{
					project.cards[readme].rect = {
						.x = 380.0f,
						.y = 230.0f,
						.width = 360.0f,
						.height = 190.0f,
					};
					editor::ensure_buffer(&project.cards[readme], project.allocator);
				}
				project.invalidate_bounds();
				int index = project.focus(main_index);
				project.select_card(index);
				project.focused = -1;
				editor::ensure_buffer(&project.cards[index], project.allocator);
				editor::ensure_buffer(&project.cards[util_index], project.allocator);
				ImportSettings is = imports::settings();
				is.enabled = true;
				is.related_only = true;
				is.draw_on_top = false;
				imports::set_settings(is);
				app.canvas.camera.target = { 565.0f, 325.0f };
				app.canvas.target.target = app.canvas.camera.target;
				app.canvas.camera.zoom = 1.1f;
				app.canvas.target.zoom = 1.1f;
			}
		case 66:
			{
				visual_suite_set_theme(app, "tokyo_night");
				app.settings_panel.show_page(settings::SettingPage.APPEARANCE);
				app.settings_panel.open_theme_dropdown(app.config);
				if (!app.settings_panel.dropdown_open) return false;
			}
		case 67:
			{
				project.set_card_layout(project::CardLayout.GRID);
				project.layout();
				visual_suite_fit_effective_cards(app, project, 24.0f);
				app.canvas.camera.zoom *= 0.65f;
				app.canvas.target.zoom = app.canvas.camera.zoom;
			}
		case 68:
			{
				int main_index = visual_find_card(project, "arrow_main.c3");
				int util_index = visual_find_card(project, "arrow_util.c3");
				if (main_index < 0 || util_index < 0) return false;
				project.cards[main_index].rect = {
					.x = 280.0f,
					.y = 150.0f,
					.width = 360.0f,
					.height = 280.0f,
				};
				project.cards[util_index].rect = {
					.x = 140.0f,
					.y = 270.0f,
					.width = 360.0f,
					.height = 240.0f,
				};
				for (sz i = 0; i < project.cards.len(); i++)
				{
					if ((int)i == main_index || (int)i == util_index) continue;
					project.cards[i].rect = {
						.x = -6000.0f - (float)i * 400.0f,
						.y = -3000.0f,
						.width = 240.0f,
						.height = 160.0f,
					};
				}
				project.invalidate_bounds();
				int index = project.focus(main_index);
				project.selected = index;
				editor::ensure_buffer(&project.cards[main_index], project.allocator);
				editor::ensure_buffer(&project.cards[util_index], project.allocator);
				ImportSettings is = imports::settings();
				is.enabled = true;
				is.related_only = true;
				is.draw_on_top = false;
				imports::set_settings(is);
				*app.ui_mode = UiMode.EDIT;
				*app.edit_grace_frames = 0;
				project.editing = true;
				app.canvas.camera.target = { 390.0f, 290.0f };
				app.canvas.target.target = app.canvas.camera.target;
				app.canvas.camera.zoom = 1.15f;
				app.canvas.target.zoom = 1.15f;
			}
		case 69:
			{
				app.config.settings.set_bool(
					settings::SettingId.APP_UPDATES_ENABLED,
					true,
					settings::SettingLayer.GLOBAL
				);
				app.config.update_last_check = 1735689600;
				app.config.update_failures = 0;
				app.config.set_update_available("v0.8.0", "https://github.com/MiguelCock/yun/releases/tag/v0.8.0");
				app.config.set_update_dismissed("");
				if (!update::notice_visible(app.config)) return false;
			}
	}
	return true;
}