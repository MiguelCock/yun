module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::io;
import std::io::file;
import std::io::path;
import std::math::geometry;
import std::os::env;
import yun::ai;
import yun::canvas;
import yun::card;
import yun::commands;
import yun::connections;
import yun::console;
import yun::find;
import yun::findbar;
import yun::imports;
import yun::minimap;
import yun::editor;
import yun::project;
import yun::settings;
import yun::skin;
import yun::symbols;
import yun::text;
import yun::theme;
import yun::topbar;
import yun::update;
import yun::vim;

const String[] VISUAL_STATE_NAMES = {
	"canvas",
	"settings",
	"connections",
	"source-control",
	"console",
	"problems",
	"search",
	"symbols",
	"connections-details",
	"palette",
	"browser",
	"topbar-bottom",
	"topbar-left",
	"topbar-right",
	"topbar-labels",
	"terminal",
	"vim",
	"notifications",
	"imports",
	"imports-far",
	"skin",
	"image-picker",
	"wallpaper",
	"grid-dots",
	"grid-crosses",
	"grid-diamonds",
	"style-paper",
	"style-blueprint",
	"panel-paper",
	"panel-blueprint",
	"style-terminal",
	"panel-terminal",
	"style-paper-light",
	"style-blueprint-light",
	"style-terminal-light",
	"panel-paper-light",
	"folder-far",
	"focus-backdrop",
	"menu-image",
	"palette-image",
	"card-surfaces",
	"minimap-zoom",
	"arrows-closed",
	"closed-cards",
	"grid-custom",
	"grid-custom-dots",
	"focus-git-panel",
	"focus-connections",
	"camera-free",
	"multi-select",
	"findbar-panned",
	"findbar-replaced",
	"console-shell",
	"ai-ghost",
	"ai-chat-streaming",
	"ai-permission",
	"ai-diff-preview",
	"ai-slash-menu",
	"ai-context-menu",
	"ai-focus-resize",
	"ai-model-picker",
	"ai-rich-transcript",
	"color-tags",
	"explorer",
	"folded-code",
	"arrows-overlay",
	"theme-dropdown",
	"far-zoom-icons",
	"editing-ring-clip",
	"update-notice",
};

const int VISUAL_STATE_COUNT      = (int)VISUAL_STATE_NAMES.len;
const int VISUAL_WINDOW_WIDTH     = 1280;
const int VISUAL_WINDOW_HEIGHT    = 720;
const float VISUAL_FRAME_DT       = 1.0f / 60.0f;
const int VISUAL_SETTLE_FRAMES    = 30;
const int VISUAL_MAX_FRAMES       = 600;
const String VISUAL_DISPLAY_ROOT  = "/yun/visual-fixture";
const String VISUAL_MANIFEST_FILE = "manifest.json";

extern fn void* visual_glfw_window() @cname("glfwGetCurrentContext");
extern fn void visual_glfw_cursor(void* window, double x, double y) @cname("_glfwInputCursorPos");
const String VISUAL_SNAPSHOT_DIR = "snapshots";

struct VisualSnapshot
{
	String name;
	int index;
	String ui_mode;
	String camera_mode;
	String topbar_position;
	String theme;
	int cards;
	int folders;
	int selected;
	int selected_count;
	int focused;
	String selected_name;
	String focused_name;
	float zoom;
	String card_layout;
	int cards_open;
	int cards_closed;
	String card_style;
	float closed_height;
	String arrows_mode;
	String grid_style;
	float grid_line_width;
	float grid_dot_radius;
	float grid_cross_size;
	float minimap_zoom_threshold;
	bool minimap_visible;
	bool focus_active;
	int focus_card;
	String focus_card_name;
	bool settings_open;
	bool connections_open;
	bool source_control_open;
	bool console_open;
	bool problems_open;
	bool search_open;
	bool symbols_open;
	bool palette_open;
	bool browser_open;
	bool image_picker_open;
	bool vim_command_open;
	bool context_menu_open;
	bool ai_panel_open;
	bool ai_panel_focused;
	int ai_sessions;
	int ai_active_session;
	int ai_entries;
	bool ai_streaming;
	int ai_permissions;
	int ai_proposals;
	bool ai_diff_open;
	bool ai_slash_open;
	bool ai_chooser_open;
	bool ai_context_menu_open;
	bool ai_renaming;
	String ai_model;
	String ai_variant;
	int notifications;
	bool focused_dirty;
	bool findbar_open;
	String find_query;
	String find_replace;
	bool find_replace_field;
	int find_current;
	int find_total;
	bool find_capped;
	bool has_focused_buffer;
	PieceTable* focused_buffer;
	String skin_image_scope;
	bool skin_app_image;
	bool skin_card_image;
	float skin_card_opacity;
	float skin_card_fps;
	float skin_app_opacity;
	float skin_app_fps;
	bool[skin::SurfaceId.COUNT] surface_images;
	String vim_mode;
	int vim_cursor;
	char[256] vim_text;
	int vim_text_len;
	bool vim_bar_visible;
	char[32] vim_bar_mode;
	int vim_bar_mode_len;
	char[256] vim_bar_pending;
	int vim_bar_pending_len;
	char[256] vim_bar_prompt;
	int vim_bar_prompt_len;
	char[256] vim_bar_message;
	int vim_bar_message_len;
	bool ai_ghost_visible;
	char[256] ai_ghost_text;
	int ai_ghost_text_len;
	int ai_ghost_cursor;
	bool explorer_open;
	int colored_cards;
	int colored_folders;
	int folded_ranges;
	bool update_notice_visible;
	String update_notice_version;
}

struct VisualSuite
{
	bool active;
	String dir;
	int state;
	int frame;
	int settle;
	bool terminal_sent;
}

VisualSuite g_visual;
bool g_visual_failed;
double g_visual_clock;

const String VISUAL_AI_HTTP_RESPONSE = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\ndata: {\"choices\":[{\"delta\":{\"content\":\"\\tio::printn(\\\"ghost\\\");\"}}]}\n\ndata: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\ndata: [DONE]\n\n";

struct VisualFakeHttp
{
	usz offset;
	bool started;
	bool cancelled;
	bool closed;
}

VisualFakeHttp g_visual_http;

fn bool visual_ai_http_start(void* ctx, ai::AiHttpRequest* request)
{
	(void)request;
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	fake.offset = 0;
	fake.started = true;
	fake.cancelled = false;
	fake.closed = false;
	return true;
}

fn ai::AiHttpIoStatus visual_ai_http_read(void* ctx, char* buffer, sz size, sz* out_len)
{
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	*out_len = 0;
	if (fake.cancelled) return ai::AiHttpIoStatus.CANCELLED;
	if (fake.closed) return ai::AiHttpIoStatus.EOF;
	if (size <= 0) return ai::AiHttpIoStatus.WOULD_BLOCK;
	usz remaining = VISUAL_AI_HTTP_RESPONSE.len - fake.offset;
	if (remaining == 0) return ai::AiHttpIoStatus.EOF;
	usz take = (usz)size < remaining ? (usz)size : remaining;
	for (usz i = 0; i < take; i++)
	{
		buffer[i] = VISUAL_AI_HTTP_RESPONSE[fake.offset + i];
	}
	fake.offset += take;
	*out_len = (sz)take;
	return ai::AiHttpIoStatus.DATA;
}

fn bool visual_ai_http_alive(void* ctx)
{
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	return fake.started && !fake.cancelled && !fake.closed;
}

fn void visual_ai_http_cancel(void* ctx)
{
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	fake.cancelled = true;
}

fn void visual_ai_http_close(void* ctx)
{
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	fake.closed = true;
}

fn String visual_ai_http_last_error(void* ctx)
{
	(void)ctx;
	return "";
}

fn ai::AiErrorKind visual_ai_http_last_error_kind(void* ctx)
{
	(void)ctx;
	return ai::AiErrorKind.NONE;
}

fn ai::AiHttpTransport visual_ai_http_transport()
{
	return {
		.ctx = &g_visual_http,
		.start = &visual_ai_http_start,
		.read = &visual_ai_http_read,
		.is_alive = &visual_ai_http_alive,
		.cancel = &visual_ai_http_cancel,
		.close = &visual_ai_http_close,
		.last_error = &visual_ai_http_last_error,
		.last_error_kind = &visual_ai_http_last_error_kind,
	};
}

fn String visual_join_path(Allocator allocator, String dir, String name)
{
	if (dir.len > 0 && (dir[^1] == '/' || dir[^1] == '\\')) return string::format(allocator, "%s%s", dir, name);
	return string::format(allocator, "%s/%s", dir, name);
}

fn String visual_shot_path(Allocator allocator, String dir, String name)
{
	return string::format(allocator, "%s.png", visual_join_path(allocator, dir, name));
}

fn void visual_json_string(DString* out, String s)
{
	out.append_char('"');
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		switch (c)
		{
			case '"':
				out.append_string("\\\"");
			case '\\':
				out.append_string("\\\\");
			case '\n':
				out.append_string("\\n");
			case '\r':
				out.append_string("\\r");
			case '\t':
				out.append_string("\\t");
			case '\b':
				out.append_string("\\b");
			case '\f':
				out.append_string("\\f");
			default:
				if ((int)c < 32)
				{
					(void)out.appendf("\\u%04x", (int)(int)c);
				}
				else
				{
					out.append_char(c);
				}
		}
	}
	out.append_char('"');
}

fn String visual_manifest_json(Allocator allocator)
{
	DString out;
	out.init(allocator, 2048);
	out.append_string("{\n");
	out.append_string("  \"version\": 1,\n");
	out.append_string("  \"suite\": \"yun-visual\",\n");
	(void)out.appendf("  \"window\": { \"width\": %d, \"height\": %d },\n", VISUAL_WINDOW_WIDTH, VISUAL_WINDOW_HEIGHT);
	(void)out.appendf("  \"dt\": %.9f,\n", (double)VISUAL_FRAME_DT);
	(void)out.appendf("  \"settle_frames\": %d,\n", VISUAL_SETTLE_FRAMES);
	out.append_string("  \"states\": [\n");
	for (usz i = 0; i < VISUAL_STATE_NAMES.len; i++)
	{
		String name = VISUAL_STATE_NAMES[i];
		out.append_string("    { \"name\": ");
		visual_json_string(&out, name);
		(void)out.appendf(
			", \"index\": %d, \"image\": \"%s.png\", \"snapshot\": \"snapshots/%s.json\" }",
			(int)i,
			name,
			name
		);
		if (i + 1 < VISUAL_STATE_NAMES.len) out.append_char(',');
		out.append_char('\n');
	}
	out.append_string("  ]\n}\n");
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String visual_snapshot_json(Allocator allocator, VisualSnapshot* snap)
{
	DString out;
	out.init(allocator, 1024);
	out.append_string("{\n  \"name\": ");
	visual_json_string(&out, snap.name);
	(void)out.appendf(",\n  \"index\": %d", snap.index);
	out.append_string(",\n  \"ui_mode\": ");
	visual_json_string(&out, snap.ui_mode);
	out.append_string(",\n  \"camera_mode\": ");
	visual_json_string(&out, snap.camera_mode);
	out.append_string(",\n  \"topbar_position\": ");
	visual_json_string(&out, snap.topbar_position);
	out.append_string(",\n  \"theme\": ");
	visual_json_string(&out, snap.theme);
	(void)out.appendf(",\n  \"cards\": %d", snap.cards);
	(void)out.appendf(",\n  \"folders\": %d", snap.folders);
	(void)out.appendf(",\n  \"selected\": %d", snap.selected);
	(void)out.appendf(",\n  \"selected_count\": %d", snap.selected_count);
	(void)out.appendf(",\n  \"focused\": %d", snap.focused);
	out.append_string(",\n  \"selected_name\": ");
	visual_json_string(&out, snap.selected_name);
	out.append_string(",\n  \"focused_name\": ");
	visual_json_string(&out, snap.focused_name);
	(void)out.appendf(",\n  \"zoom\": %.3f", (double)snap.zoom);
	out.append_string(",\n  \"focus\": {\n");
	(void)out.appendf("    \"active\": %s,\n", snap.focus_active ? "true" : "false");
	(void)out.appendf("    \"card\": %d,\n", snap.focus_card);
	out.append_string("    \"card_name\": ");
	visual_json_string(&out, snap.focus_card_name);
	out.append_string("\n  }");
	out.append_string(",\n  \"layout\": {\n");
	out.append_string("    \"card_layout\": ");
	visual_json_string(&out, snap.card_layout);
	(void)out.appendf(",\n    \"cards_open\": %d", snap.cards_open);
	(void)out.appendf(",\n    \"cards_closed\": %d", snap.cards_closed);
	out.append_string(",\n    \"card_style\": ");
	visual_json_string(&out, snap.card_style);
	(void)out.appendf(",\n    \"closed_height\": %.3f\n  }", (double)snap.closed_height);
	out.append_string(",\n  \"arrows\": {\n    \"mode\": ");
	visual_json_string(&out, snap.arrows_mode);
	out.append_string("\n  },\n  \"grid\": {\n    \"style\": ");
	visual_json_string(&out, snap.grid_style);
	(void)out.appendf(",\n    \"line_width\": %.3f", (double)snap.grid_line_width);
	(void)out.appendf(",\n    \"dot_radius\": %.3f", (double)snap.grid_dot_radius);
	(void)out.appendf(",\n    \"cross_size\": %.3f\n  }", (double)snap.grid_cross_size);
	(void)out.appendf(",\n  \"minimap\": {\n    \"zoom_threshold\": %.3f", (double)snap.minimap_zoom_threshold);
	(void)out.appendf(",\n    \"visible\": %s\n  }", snap.minimap_visible ? "true" : "false");
	out.append_string(",\n  \"overlays\": {\n");
	(void)out.appendf("    \"settings\": %s,\n", snap.settings_open ? "true" : "false");
	(void)out.appendf("    \"connections\": %s,\n", snap.connections_open ? "true" : "false");
	(void)out.appendf("    \"source_control\": %s,\n", snap.source_control_open ? "true" : "false");
	(void)out.appendf("    \"console\": %s,\n", snap.console_open ? "true" : "false");
	(void)out.appendf("    \"problems\": %s,\n", snap.problems_open ? "true" : "false");
	(void)out.appendf("    \"search\": %s,\n", snap.search_open ? "true" : "false");
	(void)out.appendf("    \"symbols\": %s,\n", snap.symbols_open ? "true" : "false");
	(void)out.appendf("    \"palette\": %s,\n", snap.palette_open ? "true" : "false");
	(void)out.appendf("    \"browser\": %s,\n", snap.browser_open ? "true" : "false");
	(void)out.appendf("    \"image_picker\": %s,\n", snap.image_picker_open ? "true" : "false");
	(void)out.appendf("    \"vim_command\": %s,\n", snap.vim_command_open ? "true" : "false");
	(void)out.appendf("    \"context_menu\": %s,\n", snap.context_menu_open ? "true" : "false");
	(void)out.appendf("    \"ai_panel\": %s,\n", snap.ai_panel_open ? "true" : "false");
	(void)out.appendf("    \"notifications\": %d\n", snap.notifications);
	out.append_string("  },\n  \"ai_panel\": {\n");
	(void)out.appendf("    \"open\": %s,\n", snap.ai_panel_open ? "true" : "false");
	(void)out.appendf("    \"focused\": %s,\n", snap.ai_panel_focused ? "true" : "false");
	(void)out.appendf("    \"sessions\": %d,\n", snap.ai_sessions);
	(void)out.appendf("    \"active_session\": %d,\n", snap.ai_active_session);
	(void)out.appendf("    \"entries\": %d,\n", snap.ai_entries);
	(void)out.appendf("    \"streaming\": %s,\n", snap.ai_streaming ? "true" : "false");
	(void)out.appendf("    \"permissions\": %d,\n", snap.ai_permissions);
	(void)out.appendf("    \"proposals\": %d,\n", snap.ai_proposals);
	(void)out.appendf("    \"diff_preview\": %s,\n", snap.ai_diff_open ? "true" : "false");
	(void)out.appendf("    \"slash_open\": %s,\n", snap.ai_slash_open ? "true" : "false");
	(void)out.appendf("    \"chooser_open\": %s,\n", snap.ai_chooser_open ? "true" : "false");
	(void)out.appendf("    \"context_menu_open\": %s,\n", snap.ai_context_menu_open ? "true" : "false");
	(void)out.appendf("    \"renaming\": %s,\n", snap.ai_renaming ? "true" : "false");
	out.append_string("    \"model\": ");
	visual_json_string(&out, snap.ai_model);
	out.append_string(",\n    \"variant\": ");
	visual_json_string(&out, snap.ai_variant);
	out.append_string("\n  },\n  \"features\": {\n");
	(void)out.appendf("    \"explorer_open\": %s,\n", snap.explorer_open ? "true" : "false");
	(void)out.appendf("    \"colored_cards\": %d,\n", snap.colored_cards);
	(void)out.appendf("    \"colored_folders\": %d,\n", snap.colored_folders);
	(void)out.appendf("    \"folded_ranges\": %d\n  }", snap.folded_ranges);
	out.append_string(",\n  \"focused_dirty\": ");
	out.append_string(snap.focused_dirty ? "true" : "false");
	out.append_string(",\n  \"findbar\": {\n    \"open\": ");
	out.append_string(snap.findbar_open ? "true" : "false");
	out.append_string(",\n    \"query\": ");
	visual_json_string(&out, snap.find_query);
	out.append_string(",\n    \"replacement\": ");
	visual_json_string(&out, snap.find_replace);
	out.append_string(",\n    \"replace_field\": ");
	out.append_string(snap.find_replace_field ? "true" : "false");
	(void)out.appendf(",\n    \"current\": %d", snap.find_current);
	(void)out.appendf(",\n    \"total\": %d", snap.find_total);
	out.append_string(",\n    \"capped\": ");
	out.append_string(snap.find_capped ? "true" : "false");
	out.append_string("\n  },\n  \"skin\": {\n");
	out.append_string("    \"image_scope\": ");
	visual_json_string(&out, snap.skin_image_scope);
	(void)out.appendf(",\n    \"app_image\": %s", snap.skin_app_image ? "true" : "false");
	(void)out.appendf(",\n    \"card_image\": %s", snap.skin_card_image ? "true" : "false");
	(void)out.appendf(",\n    \"card_opacity\": %.3f", (double)snap.skin_card_opacity);
	(void)out.appendf(",\n    \"card_fps\": %.3f", (double)snap.skin_card_fps);
	(void)out.appendf(",\n    \"app_opacity\": %.3f", (double)snap.skin_app_opacity);
	(void)out.appendf(",\n    \"app_fps\": %.3f", (double)snap.skin_app_fps);
	out.append_string(",\n    \"surface_images\": {\n");
	for (int i = 0; i < (int)skin::SurfaceId.COUNT; i++)
	{
		out.append_string("      ");
		visual_json_string(&out, skin::surface_name((skin::SurfaceId)i));
		(void)out.appendf(
			": %s%s\n",
			snap.surface_images[i] ? "true" : "false",
			i + 1 < (int)skin::SurfaceId.COUNT ? "," : ""
		);
	}
	out.append_string("    }\n");
	if (!snap.ai_ghost_visible && !snap.update_notice_visible)
	{
		out.append_string("  }\n}\n");
	}
	else
	{
		out.append_string("  }");
		if (snap.update_notice_visible)
		{
			out.append_string(",\n  \"update_notice\": {\n");
			out.append_string("    \"visible\": true,\n");
			out.append_string("    \"version\": ");
			visual_json_string(&out, snap.update_notice_version);
			out.append_string("\n  }");
		}
		if (snap.ai_ghost_visible)
		{
			out.append_string(",\n  \"ai_ghost\": {\n");
			out.append_string("    \"visible\": true,\n");
			out.append_string("    \"text\": ");
			visual_json_string(&out, (String)snap.ai_ghost_text[0:snap.ai_ghost_text_len]);
			(void)out.appendf(",\n    \"cursor\": %d\n  }", snap.ai_ghost_cursor);
		}
		out.append_string("\n}\n");
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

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

fn String visual_skin_scope_name()
{
	switch (skin::image_scope())
	{
		case SELECTED:
			return "selected";
		case ALL:
			return "all";
	}
}

fn void visual_snapshot_copy_text(String text, char* buffer, int* out_len, int capacity)
{
	int count = (int)text.len;
	if (count > capacity) count = capacity;
	for (int i = 0; i < count; i++) buffer[i] = text[i];
	*out_len = count;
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
			for (usz i = 0; i < copy_len; i++) snap.vim_text[i] = table.byte_at(i);
			snap.vim_text_len = (int)copy_len;
		}
	}
	snap.findbar_open = app.find_bar != null && app.find_bar.open;
	snap.find_query = app.find_bar != null ? app.find_bar.query_view() : "";
	snap.find_replace = app.find_bar != null ? app.find_bar.replace_view() : "";
	snap.find_replace_field = app.find_bar != null && app.find_bar.field == find::FindField.REPLACE;
	snap.find_current = app.find_bar != null ? app.find_bar.current : 0;
	snap.find_total = app.find_bar != null ? app.find_bar.total : 0;
	snap.find_capped = app.find_bar != null && app.find_bar.capped;
	snap.skin_image_scope = visual_skin_scope_name();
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

fn bool visual_clear_output(String dir)
{
	if (!path::exists((Path)dir)) return true;
	if (!path::is_dir((Path)dir)) return false;
	PathList? entries = path::ls(tmem, (Path)dir, no_dirs: false, no_symlinks: true, recursive: false, relative: false);
	if (catch err = entries) return false;
	foreach (Path entry : entries)
	{
		if (path::is_dir(entry))
		{
			if (catch err = path::rmtree(entry)) return false;
		}
		else
		{
			if (catch err = path::delete(entry)) return false;
		}
	}
	return true;
}

fn double visual_suite_frame_now(bool visual_mode, float dt)
{
	if (!visual_mode) return rl::get_time();
	g_visual_clock += (double)dt;
	return g_visual_clock;
}

fn int visual_suite_exit_code()
{
	return g_visual_failed ? 1 : 0;
}

fn void visual_suite_prepare_config(config::Config* config, String root)
{
	config.reset();
	skin::reset();
	if (root.len > 0) config.load_project(root);
	settings::Settings* s = &config.settings;
	s.set_string(settings::SettingId.APP_THEME, "dark", settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.APP_TOPBAR_POSITION, "top", settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.APP_ANIMATIONS, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.APP_EXTERNAL_RELOAD, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.APP_SLEEP_EDITORS, false, settings::SettingLayer.GLOBAL);
	s.set_float(settings::SettingId.APP_UI_SCALE, 1.0, settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.APP_UI_FONT_SIZE, 16, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.APP_UI_FONT_FAMILY, "JetBrains Mono", settings::SettingLayer.GLOBAL);
	s.set_float(settings::SettingId.APP_NOTIFICATIONS_TTL, 4.0, settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.APP_NOTIFICATIONS_MAX, 5, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.APP_NOTIFICATIONS_POSITION, "bottom_left", settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.EDITOR_FONT_SIZE, 16, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.EDITOR_FONT_FAMILY, "JetBrains Mono", settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.EDITOR_CARET_BLINK_MS, 0, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.EDITOR_AUTOSAVE, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.CANVAS_SMOOTHING, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.LSP_ENABLED, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.MODS_ENABLED, false, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.CONSOLE_PTY, false, settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.CONSOLE_SHELL, "", settings::SettingLayer.GLOBAL);
	s.set_int(settings::SettingId.GIT_DEBOUNCE_MS, 0, settings::SettingLayer.GLOBAL);
	s.set_bool(settings::SettingId.APP_UPDATES_ENABLED, false, settings::SettingLayer.GLOBAL);
	s.mark_all_changed();
	config.lsp_enabled = false;
}

fn void visual_suite_close(App* app)
{
	ai_inline_reset(app);
	if (app.ai && app.ai.enabled())
	{
		app.config.settings.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		app.ai.apply_settings(&app.config.settings, (String)app.project.root);
	}
	if (app.project.focus_card >= 0) app.project.end_focus(app.canvas);
	close_overlays(app);
	ai_panel_reset_visual(app);
	if (app.find_bar)
	{
		visual_findbar_clear(app.find_bar);
		app.find_bar.close();
		app.find_bar.field = find::FindField.QUERY;
	}
	theme::set_by_name("yun_dark");
	app.config.settings.set_string(settings::SettingId.APP_THEME, "yun_dark", settings::SettingLayer.GLOBAL);
	app.connections.close();
	app.git_panel.close();
	app.console_manager.close();
	app.console_manager.reset((String)app.project.root);
	app.browser.open = false;
	if (app.explorer)
	{
		app.explorer.open = false;
		app.explorer.focused = false;
		app.explorer.selected_row = -1;
	}
	app.notifier.update(1000.0f);
	app.bar.init();
	skin::reset();
	app.settings_panel.page = settings::SettingPage.GENERAL;
	app.settings_panel.scope = settings::SettingLayer.GLOBAL;
	app.settings_panel.skin_surface = skin::SurfaceId.APP;
	app.config.settings.set_bool(settings::SettingId.CONSOLE_PTY, false, settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.CONSOLE_SHELL, "", settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.EDITOR_VIM_MODE, settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.CANVAS_GRID_STYLE, "lines", settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.CANVAS_GRID_LINE_WIDTH, settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.CANVAS_GRID_DOT_RADIUS, settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.CANVAS_GRID_CROSS_SIZE, settings::SettingLayer.GLOBAL);
	app.config.settings.clear(settings::SettingId.CANVAS_GRID_CELL, settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.MINIMAP_ENABLED, true, settings::SettingLayer.GLOBAL);
	app.config.settings.set_float(settings::SettingId.MINIMAP_ZOOM_THRESHOLD, 0.0, settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.ARROWS_ENABLED, true, settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.ARROWS_RELATED_ONLY, true, settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.ARROWS_DRAW_ON_TOP, false, settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.APP_TOPBAR_POSITION, "top", settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.CANVAS_CARD_LAYOUT, "deck", settings::SettingLayer.GLOBAL);
	app.config.settings.set_bool(settings::SettingId.APP_UPDATES_ENABLED, false, settings::SettingLayer.GLOBAL);
	app.config.clear_update_state();
	app.project.card_layout = project::CardLayout.DECK;
	topbar::set_position(topbar::TopBarPosition.TOP);
	*app.ui_mode = UiMode.MOVE;
}

fn void visual_suite_reset_baseline(App* app)
{
	project::Project* project = app.project;
	if (project.focus_card >= 0) project.end_focus(app.canvas);
	*app.ui_mode = UiMode.MOVE;
	*app.focus_saved_mode = UiMode.MOVE;
	*app.edit_grace_frames = 0;
	project.grabbing = false;
	project.selected_cluster = -1;
	project.current_folder = project::ROOT_FOLDER;
	for (sz i = 0; i < project.folders.len(); i++)
	{
		project.folders[i].collapsed = false;
		project.folders[i].color = card::ColorTag.NONE;
	}
	if (app.explorer)
	{
		app.explorer.open = false;
		app.explorer.focused = false;
		app.explorer.built = false;
		app.explorer.selected_row = -1;
		app.explorer.scroll = 0;
	}
	for (sz i = 0; i < project.cards.len(); i++)
	{
		project.cards[i].open = true;
		project.cards[i].preview = false;
		project.cards[i].color = card::ColorTag.NONE;
		editor::destroy_folds(&project.cards[i], project.allocator);
	}
	project.focused = -1;
	project.clear_selection();
	project.grab_accum_valid = false;
	project.grab_moved = false;
	project.focus_toggle_requested = false;
	project.drag_card = false;
	project.drag_index = -1;
	project.drag_group.clear();
	project.drag_card_moved = false;
	project.drag_collapse_on_release = false;
	project.marquee_active = false;
	project.marquee_dragging = false;
	project.drag_cluster = false;
	project.drag_cluster_index = -1;
	project.drag_cluster_title = false;
	project.cluster_moved = false;
	project.resizing = false;
	project.resize_card = -1;
	project.resize_handle = -1;
	project.selecting = false;
	project.drop_failed = false;
	project.hover_card = -1;
	project.hover_cluster = -1;
	project.clear_jump();
	project.vim_state.reset();
	for (sz i = 0; i < project.cards.len(); i++)
	{
		project.cards[i].scroll = 0.0f;
		project.cards[i].scroll_x = 0.0f;
		project.cards[i].preview_scroll = 0.0f;
		project.cards[i].cursor = 0;
		project.cards[i].selection_anchor = 0;
		project.cards[i].preferred_column = 0;
	}
	if (project.cards.len() > 0)
	{
		int index = project.focus(0);
		project.select_card(index);
		editor::ensure_buffer(&project.cards[index], project.allocator);
	}
	project.layout();
	app.canvas.velocity = { 0.0f, 0.0f };
	app.canvas.unfollow();
	app.canvas.camera_manual = true;
	app.canvas.free_camera();
	apply_chrome_insets(app.canvas, app.git_panel, false, 0.0f);
	app.canvas.camera.offset = { app.canvas.usable_offset_x(), app.canvas.usable_offset_y() };
	app.canvas.target.offset = app.canvas.camera.offset;
	Rect bounds;
	if (project.content_bounds(&bounds))
	{
		app.canvas.fit_zoom(bounds, rl::get_screen_width(), rl::get_screen_height());
		app.canvas.camera = app.canvas.target;
	}
	else
	{
		app.canvas.camera.target = { 0.0f, 0.0f };
		app.canvas.camera.zoom = 1.0f;
		app.canvas.target = app.canvas.camera;
	}
}

fn void visual_suite_set_browser_display_root(App* app)
{
	if (((String)app.browser.dir).len) ((String)app.browser.dir).free(app.browser.allocator);
	app.browser.dir = (Path)VISUAL_DISPLAY_ROOT.copy(app.browser.allocator);
}

fn void visual_suite_set_picker_display_root(App* app)
{
	if (app.settings_panel.image_picker.dir.len)
	{
		app.settings_panel.image_picker.dir.free(app.settings_panel.image_picker.allocator);
	}
	app.settings_panel.image_picker.dir = VISUAL_DISPLAY_ROOT.copy(app.settings_panel.image_picker.allocator);
}

fn void visual_suite_park_pointer()
{
	void* window = visual_glfw_window();
	if (window != null) visual_glfw_cursor(window, -4096.0, -4096.0);
}

fn void visual_suite_fit_effective_cards(App* app, project::Project* project, float padding_px)
{
	if (project.cards.len() == 0) return;
	Rect bounds = { };
	bool has    = false;
	for (sz i = 0; i < project.cards.len(); i++)
	{
		Rect r = project.cards[i].effective_rect();
		if (r.width <= 0.0f || r.height <= 0.0f) continue;
		if (!has)
		{
			bounds = r;
			has = true;
		}
		else
		{
			float x0 = math::min(bounds.x, r.x);
			float y0 = math::min(bounds.y, r.y);
			float x1 = math::max(bounds.x + bounds.width, r.x + r.width);
			float y1 = math::max(bounds.y + bounds.height, r.y + r.height);
			bounds = { .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 };
		}
	}
	if (!has || bounds.width <= 0.0f || bounds.height <= 0.0f) return;
	Rect usable   = app.canvas.usable_rect();
	float pad     = padding_px;
	float avail_w = math::max(1.0f, usable.width - pad * 2.0f);
	float avail_h = math::max(1.0f, usable.height - pad * 2.0f);
	float zoom    = math::min(avail_w / bounds.width, avail_h / bounds.height);
	if (zoom <= 0.0f) zoom = 0.45f;
	app.canvas.camera.zoom = zoom;
	app.canvas.target.zoom = zoom;
	app.canvas.camera.target[0] = bounds.x + bounds.width * 0.5f;
	app.canvas.camera.target[1] = bounds.y + bounds.height * 0.5f;
	app.canvas.target.target = app.canvas.camera.target;
}

fn void visual_suite_show_grid(App* app, project::Project* project, String style)
{
	app.config.settings.set_string(settings::SettingId.CANVAS_GRID_STYLE, style, settings::SettingLayer.GLOBAL);
	if (project.cards.len() > 0)
	{
		int index = project.focus(0);
		project.selected = index;
		editor::ensure_buffer(&project.cards[index], project.allocator);
	}
	Rect bounds;
	if (project.content_bounds(&bounds))
	{
		app.canvas.camera.target = { bounds.x + bounds.width / 2.0f, bounds.y + bounds.height / 2.0f };
		app.canvas.target.target = app.canvas.camera.target;
	}
	app.canvas.camera.zoom = 0.5f;
	app.canvas.target.zoom = 0.5f;
}

fn void visual_suite_show_style(App* app, project::Project* project, String style)
{
	skin::set_preset(style, settings::SettingLayer.PROJECT);
	int chosen = -1;
	if (project.folders.len() > 0)
	{
		project.enter_folder(0);
		for (sz i = 0; i < project.cards.len(); i++)
		{
			if (project.cards[i].folder == 0)
			{
				chosen = (int)i;
				break;
			}
		}
	}
	if (chosen < 0) chosen = project.cards.len() > 0 ? 0 : -1;
	for (sz i = 0; i < project.cards.len(); i++) project.cards[i].open = (int)i == chosen;
	if (chosen >= 0)
	{
		int index = project.focus(chosen);
		project.selected = index;
		editor::ensure_buffer(&project.cards[index], project.allocator);
	}
	Rect bounds;
	if (project.folders.len() > 0)
	{
		bounds = project.cluster_visual_bounds(0);
	}
	else if (project.content_bounds(&bounds))
	{
	}
	app.canvas.camera.target = { bounds.x + bounds.width / 2.0f, bounds.y + bounds.height / 2.0f };
	app.canvas.target.target = app.canvas.camera.target;
	app.canvas.camera.zoom = 0.65f;
	app.canvas.target.zoom = 0.65f;
}

fn void visual_suite_show_style_panel(App* app, project::Project* project, String style)
{
	visual_suite_show_style(app, project, style);
	app.settings_panel.show();
}

fn void visual_suite_set_theme(App* app, String theme_name)
{
	(void)theme::set_by_name(theme_name);
	app.config.settings.set_string(settings::SettingId.APP_THEME, theme_name, settings::SettingLayer.GLOBAL);
}

fn void visual_suite_show_style_theme(App* app, project::Project* project, String style, String theme_name)
{
	visual_suite_set_theme(app, theme_name);
	visual_suite_show_style(app, project, style);
}

fn void visual_suite_show_style_panel_theme(App* app, project::Project* project, String style, String theme_name)
{
	visual_suite_set_theme(app, theme_name);
	visual_suite_show_style(app, project, style);
	app.settings_panel.show();
}

fn int visual_find_card(project::Project* project, String name)
{
	for (sz i = 0; i < project.cards.len(); i++)
	{
		if (project.cards[i].name.compare_to(name) == 0) return (int)i;
	}
	return -1;
}

fn void visual_findbar_clear(findbar::FindBar* bar)
{
	bar.open_for(find::FindField.QUERY);
	while (bar.query_view().len > 0) bar.backspace();
	bar.open_for(find::FindField.REPLACE);
	while (bar.replace_view().len > 0) bar.backspace();
}

fn void visual_findbar_type(findbar::FindBar* bar, find::FindField field, String text)
{
	bar.open_for(field);
	for (usz i = 0; i < text.len; i++) (void)bar.append_codepoint((int)text[i]);
}

fn void visual_pan_card(App* app, project::Project* project, int index, float zoom, float pan_x, float pan_y)
{
	Rect card = project.cards[index].rect;
	app.canvas.camera_manual = true;
	app.canvas.free_camera();
	app.canvas.velocity = { 0.0f, 0.0f };
	app.canvas.camera.zoom = zoom;
	app.canvas.target.zoom = zoom;
	app.canvas.camera.target = {
		card.x + card.width * 0.5f + pan_x,
		card.y + card.height * 0.5f + pan_y,
	};
	app.canvas.target.target = app.canvas.camera.target;
}

fn bool visual_suite_setup(App* app, project::Project* project, int state)
{
	visual_suite_park_pointer();
	visual_suite_close(app);
	app.config.settings.set_string(settings::SettingId.APP_TOPBAR_POSITION, "top", settings::SettingLayer.GLOBAL);
	topbar::set_position(topbar::TopBarPosition.TOP);
	visual_suite_reset_baseline(app);
	switch (state)
	{
		case 0:
			if (project.cards.len() > 0)
			{
				int index = project.focus(0);
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
			}
		case 1:
			app.settings_panel.show();
		case 2:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("web.ts") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			app.connections.show();
		case 3:
			app.git_panel.open();
		case 4:
			app.console_manager.open();
			focus_console(app);
		case 5:
			app.problems.show();
		case 6:
			app.search.show_replace();
		case 7:
			app.symbols.show(project);
		case 8:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("demo.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			app.connections.show();
		case 9:
			app.palette.show();
		case 10:
			app.browser.open_at((String)project.root);
			visual_suite_set_browser_display_root(app);
		case 11:
			app.config.settings.set_string(
				settings::SettingId.APP_TOPBAR_POSITION,
				"bottom",
				settings::SettingLayer.GLOBAL
			);
			topbar::set_position(topbar::TopBarPosition.BOTTOM);
		case 12:
			app.config.settings.set_string(
				settings::SettingId.APP_TOPBAR_POSITION,
				"left",
				settings::SettingLayer.GLOBAL
			);
			topbar::set_position(topbar::TopBarPosition.LEFT);
		case 13:
			app.config.settings.set_string(
				settings::SettingId.APP_TOPBAR_POSITION,
				"right",
				settings::SettingLayer.GLOBAL
			);
			topbar::set_position(topbar::TopBarPosition.RIGHT);
		case 14:
			*app.ui_mode = UiMode.TOP_BAR;
			app.bar.selected = 1;
			app.bar.expand[1] = 1.0f;
		case 15:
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
				if (!terminal_console.start_terminal(80, 24)) return false;
			}
			else
			{
				return false;
			}
		case 16:
			app.config.settings.set_bool(settings::SettingId.EDITOR_VIM_MODE, true, settings::SettingLayer.GLOBAL);
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("demo.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			*app.ui_mode = UiMode.EDIT;
			app.vim_command.show();
			int demo_index = visual_find_card(project, "demo.c3");
			if (demo_index >= 0) visual_pan_card(app, project, demo_index, 0.85f, 0.0f, 0.0f);
		case 17:
			app.notifier.push("Visual regression check");
		case 18:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("arrow_main.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
		case 19:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("arrow_main.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			Rect bounds;
			if (project.content_bounds(&bounds))
			{
				app.canvas.camera.target = {
					bounds.x + bounds.width / 2.0f,
					bounds.y + bounds.height / 2.0f,
				};
				app.canvas.target.target = app.canvas.camera.target;
			}
			app.canvas.camera.zoom = 0.05f;
			app.canvas.target.zoom = 0.05f;
		case 20:
			app.settings_panel.show_page(settings::SettingPage.SKIN);
		case 21:
			@pool()
			{
				String image_path = string::format(tmem, "%s/preview.png", (String)project.root);
				app.settings_panel.show_page(settings::SettingPage.SKIN);
				app.settings_panel.scope = settings::SettingLayer.PROJECT;
				app.settings_panel.skin_surface = skin::SurfaceId.APP;
				skin::set_surface_image(skin::SurfaceId.APP, image_path, settings::SettingLayer.PROJECT);
				app.settings_panel.open_image_picker(true, (String)project.root);
				app.settings_panel.image_picker.select_path(image_path);
			};
			app.settings_panel.image_picker.sync_preview(1.0e9);
			app.settings_panel.image_picker.update_preview(1.0e9 + 1.0);
			if (app.settings_panel.image_picker.preview.width <= 0) return false;
			visual_suite_set_picker_display_root(app);
		case 22:
			@pool()
			{
				String image_path = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.CARD, image_path, settings::SettingLayer.PROJECT);
				skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);
				if (project.cards.len() > 0)
				{
					int index = project.focus(0);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					Rect card = project.cards[index].rect;
					app.canvas.camera.target = { card.x + card.width / 2.0f, card.y + card.height / 2.0f };
					app.canvas.target.target = app.canvas.camera.target;
					app.canvas.camera.zoom = 1.0f;
					app.canvas.target.zoom = 1.0f;
				}
			};
		case 23:
			visual_suite_show_grid(app, project, "dots");
		case 24:
			visual_suite_show_grid(app, project, "crosses");
		case 25:
			visual_suite_show_grid(app, project, "diamonds");
		case 26:
			visual_suite_show_style(app, project, "paper");
		case 27:
			visual_suite_show_style(app, project, "blueprint");
		case 28:
			visual_suite_show_style_panel(app, project, "paper");
		case 29:
			visual_suite_show_style_panel(app, project, "blueprint");
		case 30:
			visual_suite_show_style(app, project, "terminal");
		case 31:
			visual_suite_show_style_panel(app, project, "terminal");
		case 32:
			visual_suite_show_style_theme(app, project, "paper", "yun_light");
		case 33:
			visual_suite_show_style_theme(app, project, "blueprint", "yun_light");
		case 34:
			visual_suite_show_style_theme(app, project, "terminal", "yun_light");
		case 35:
			visual_suite_show_style_panel_theme(app, project, "paper", "yun_light");
		case 36:
			if (project.folders.len() > 0)
			{
				project.folders[0].collapsed = true;
				project.current_folder = project::ROOT_FOLDER;
				project.select_folder(0);
				project.invalidate_bounds();
				Rect bounds = project.cluster_visual_bounds(0);
				app.canvas.camera.target = {
					bounds.x + bounds.width / 2.0f,
					bounds.y + bounds.height / 2.0f,
				};
				app.canvas.target.target = app.canvas.camera.target;
				app.canvas.camera.zoom = 0.10f;
				app.canvas.target.zoom = 0.10f;
			}
		case 37:
			@pool()
			{
				String image_path = string::format(tmem, "%s/preview.png", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.FOCUS_BACKDROP, image_path, settings::SettingLayer.PROJECT);
				for (sz i = 0; i < project.cards.len(); i++)
				{
					if (project.cards[i].name.compare_to("demo.c3") == 0)
					{
						(void)project.focus((int)i);
						editor::ensure_buffer(&project.cards[i], project.allocator);
						run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
						break;
					}
				}
			};
		case 38:
			@pool()
			{
				String image_path = string::format(tmem, "%s/preview.png", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.MENU, image_path, settings::SettingLayer.PROJECT);
				String[] items = { "Open File", "Rename", "Delete", "Cancel" };
				app.context_menu.open_at({ 360.0f, 220.0f }, items);
			};
		case 39:
			@pool()
			{
				String app_path   = string::format(tmem, "%s/preview.png", (String)project.root);
				String panel_path = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.APP, app_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(skin::SurfaceId.PANEL, panel_path, settings::SettingLayer.PROJECT);
				app.palette.show();
			};
		case 40:
			@pool()
			{
				visual_suite_show_style(app, project, "paper");
				String card_path         = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				String editor_path       = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				String closed_path       = string::format(tmem, "%s/preview.png", (String)project.root);
				String folder_path       = string::format(tmem, "%s/wallpaper.bmp", (String)project.root);
				String folder_title_path = string::format(tmem, "%s/preview.png", (String)project.root);
				skin::set_surface_image(skin::SurfaceId.CARD, card_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(skin::SurfaceId.CARD_EDITOR, editor_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(skin::SurfaceId.CLOSED_CARD, closed_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(skin::SurfaceId.FOLDER, folder_path, settings::SettingLayer.PROJECT);
				skin::set_surface_image(
					skin::SurfaceId.FOLDER_TITLE,
					folder_title_path,
					settings::SettingLayer.PROJECT
				);
				skin::set_image_scope(skin::ImageScope.ALL, settings::SettingLayer.PROJECT);
			};
		case 41:
			app.config.settings.set_bool(settings::SettingId.MINIMAP_ENABLED, true, settings::SettingLayer.GLOBAL);
			app.config.settings.set_float(
				settings::SettingId.MINIMAP_ZOOM_THRESHOLD,
				0.0,
				settings::SettingLayer.GLOBAL
			);
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("demo.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					Rect card = project.cards[index].rect;
					app.canvas.camera.target = { card.x + card.width * 0.5f, card.y + card.height * 0.5f };
					app.canvas.target.target = app.canvas.camera.target;
					app.canvas.camera.zoom = 1.5f;
					app.canvas.target.zoom = 1.5f;
					break;
				}
			}
		case 42:
			app.config.settings.set_bool(settings::SettingId.ARROWS_ENABLED, true, settings::SettingLayer.GLOBAL);
			app.config.settings.set_bool(settings::SettingId.ARROWS_RELATED_ONLY, false, settings::SettingLayer.GLOBAL);
			app.config.settings.set_bool(settings::SettingId.ARROWS_DRAW_ON_TOP, true, settings::SettingLayer.GLOBAL);
			for (sz i = 0; i < project.cards.len(); i++)
			{
				project.cards[i].open = false;
				if (project.cards[i].name.compare_to("arrow_main.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
				}
			}
			if (project.folders.len() > 0) project.enter_folder(0);
			project.layout();
			visual_suite_fit_effective_cards(app, project, 84.0f);
		case 43:
			app.config.settings.set_string(
				settings::SettingId.CANVAS_CARD_LAYOUT,
				"grid",
				settings::SettingLayer.GLOBAL
			);
			project.set_card_layout(project::CardLayout.GRID);
			visual_suite_show_style(app, project, "paper");
			for (sz i = 0; i < project.cards.len(); i++) project.cards[i].open = false;
			project.layout();
			visual_suite_fit_effective_cards(app, project, 48.0f);
		case 44:
			app.config.settings.set_string(
				settings::SettingId.CANVAS_GRID_STYLE,
				"crosses",
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_LINE_WIDTH,
				2.5,
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_CROSS_SIZE,
				6.0,
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_DOT_RADIUS,
				3.0,
				settings::SettingLayer.GLOBAL
			);
			if (project.cards.len() > 0)
			{
				int index = project.focus(0);
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
			}
			Rect grid_bounds;
			if (project.content_bounds(&grid_bounds))
			{
				app.canvas.camera.target = {
					grid_bounds.x + grid_bounds.width * 0.5f,
					grid_bounds.y + grid_bounds.height * 0.5f,
				};
				app.canvas.target.target = app.canvas.camera.target;
			}
			app.canvas.camera.zoom = 0.5f;
			app.canvas.target.zoom = 0.5f;
		case 45:
			app.config.settings.set_string(
				settings::SettingId.CANVAS_GRID_STYLE,
				"dots",
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_DOT_RADIUS,
				3.0,
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_LINE_WIDTH,
				2.5,
				settings::SettingLayer.GLOBAL
			);
			app.config.settings.set_float(
				settings::SettingId.CANVAS_GRID_CROSS_SIZE,
				6.0,
				settings::SettingLayer.GLOBAL
			);
			if (project.cards.len() > 0)
			{
				int index = project.focus(0);
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
			}
			Rect dot_bounds;
			if (project.content_bounds(&dot_bounds))
			{
				app.canvas.camera.target = {
					dot_bounds.x + dot_bounds.width * 0.5f,
					dot_bounds.y + dot_bounds.height * 0.5f,
				};
				app.canvas.target.target = app.canvas.camera.target;
			}
			app.canvas.camera.zoom = 0.5f;
			app.canvas.target.zoom = 0.5f;
		case 46:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("demo.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
			app.git_panel.open();
		case 47:
			for (sz i = 0; i < project.cards.len(); i++)
			{
				if (project.cards[i].name.compare_to("demo.c3") == 0)
				{
					int index = project.focus((int)i);
					project.selected = index;
					editor::ensure_buffer(&project.cards[index], project.allocator);
					break;
				}
			}
			app.canvas.free_camera();
			run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
			app.connections.show();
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
		case 53:
			{
				app.config.settings.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
				app.config.settings.set_string(
					settings::SettingId.AI_PROVIDER,
					"openai-compatible",
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_string(
					settings::SettingId.AI_MODEL,
					"visual-model",
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_bool(
					settings::SettingId.AI_INLINE_COMPLETION,
					true,
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_int(
					settings::SettingId.AI_INLINE_DEBOUNCE_MS,
					0,
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_bool(
					settings::SettingId.AI_CONTEXT_OPEN_FILES,
					false,
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_bool(
					settings::SettingId.AI_CONTEXT_DIAGNOSTICS,
					false,
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_bool(
					settings::SettingId.AI_CONTEXT_IMPORTS,
					false,
					settings::SettingLayer.GLOBAL
				);
				app.ai.apply_settings(&app.config.settings, (String)project.root);
				if (!app.ai.enabled()) return false;
				if (!app.ai.set_http_transport(visual_ai_http_transport())) return false;
				int card_index = visual_find_card(project, "demo.c3");
				if (card_index < 0) return false;
				int index = project.focus(card_index);
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
				FileCard* card = &project.cards[index];
				if (!card.buffer || card.buffer.line_count() == 0) return false;
				if (!editor::reload_buffer(card, project.allocator)) return false;
				usz line = 4;
				if (line >= card.buffer.line_count()) line = card.buffer.line_count() - 1;
				card.cursor = card.buffer.line_start(line);
				card.selection_anchor = card.cursor;
				card.preferred_column = 0;
				card.scroll = 0.0f;
				card.scroll_x = 0.0f;
				*app.ui_mode = UiMode.EDIT;
				*app.edit_grace_frames = 0;
				project.editing = true;
				visual_pan_card(app, project, index, 0.9f, 0.0f, 0.0f);
				ai_inline_trigger_explicit(app, (long)(g_visual_clock * 1000.0));
			}
		case 54:
			ai_panel_visual_setup(app, 0);
		case 55:
			ai_panel_visual_setup(app, 1);
		case 56:
			ai_panel_visual_setup(app, 2);
		case 57:
			ai_panel_visual_setup(app, 3);
		case 58:
			ai_panel_visual_setup(app, 4);
		case 59:
			{
				int card_index = visual_find_card(project, "demo.c3");
				if (card_index < 0) return false;
				int index = project.focus(card_index);
				if (index < 0) return false;
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
				*app.ui_mode = UiMode.EDIT;
				run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
				if (project.focus_card < 0) return false;
				ai_panel_visual_setup(app, 5);
			}
		case 60:
			ai_panel_visual_setup(app, 5);
			ai_panel_open_chooser(app, ai::AiPanelChooserKind.ACP_MODEL);
			if (!app.ai_panel || !app.ai_panel.chooser_open) return false;
			ai::ai_panel_chooser_filter_insert_text(app.ai_panel, app.ai_panel.allocator, "deepseek");
			app.ai_panel.chooser_selected = 0;
			app.ai_panel.chooser_scroll = 0;
		case 61:
			ai_panel_visual_setup(app, 6);
			if (!app.ai_panel) return false;
			app.ai_panel.transcript_scroll = 0.0f;
			app.ai_panel.transcript_pinned = true;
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

fn int visual_string_count(String text, String needle)
{
	if (needle.len == 0) return 0;
	int count = 0;
	for (usz i = 0; i + needle.len <= text.len; i++)
	{
		bool match = true;
		for (usz j = 0; j < needle.len; j++)
		{
			if (text[i + j] != needle[j])
			{
				match = false;
				break;
			}
		}
		if (match)
		{
			count++;
			i += needle.len - 1;
		}
	}
	return count;
}

fn bool visual_terminal_prompt_ready(App* app)
{
	Console* terminal_console = app.console_manager.active_console();
	if (!terminal_console || !terminal_console.pty.running) return false;
	bool ready = false;
	@pool()
	{
		String text = terminal_console.terminal.copy_text(tmem);
		ready = visual_string_count(text, "$") >= 1;
	};
	return ready;
}

fn bool visual_terminal_ready(App* app)
{
	Console* terminal_console = app.console_manager.active_console();
	if (!terminal_console || !terminal_console.pty.running) return false;
	bool ready = false;
	@pool()
	{
		String text = terminal_console.terminal.copy_text(tmem);
		ready = text.contains("Yun terminal ready") && visual_string_count(text, "$") >= 2;
	};
	return ready;
}

fn bool visual_shell_ready(App* app)
{
	Console* terminal_console = app.console_manager.active_console();
	if (!terminal_console || !terminal_console.pty.running) return false;
	bool ready = false;
	@pool()
	{
		String text = terminal_console.terminal.copy_text(tmem);
		ready = text.contains("Yun shell ready") && visual_string_count(text, "$") >= 2;
	};
	return ready;
}

fn bool visual_git_ready(App* app)
{
	if (!app.git.checked) return false;
	if (!app.git.is_repo) return true;
	if (app.git.busy || app.git.refreshing || app.git.in_flight_id != 0) return false;
	return app.git.branches_loaded && app.git.has_status;
}

fn bool visual_imports_ready(App* app)
{
	return !app.import_index.scanning && !app.import_index.edges_dirty;
}

fn bool visual_symbols_ready(App* app)
{
	return app.symbols.auto_scan && !app.symbols.scanning && !app.symbols.dirty;
}

fn bool visual_symbol_before(App* app, symbols::SymbolRef a, symbols::SymbolRef b)
{
	symbols::CardSymbols* fa = &app.symbols.files[(sz)a.file];
	symbols::CardSymbols* fb = &app.symbols.files[(sz)b.file];
	int path_cmp             = fa.path.compare_to(fb.path);
	if (path_cmp != 0) return path_cmp < 0;
	symbols::Symbol* sa = &fa.symbols[(sz)a.index];
	symbols::Symbol* sb = &fb.symbols[(sz)b.index];
	if (sa.line != sb.line) return sa.line < sb.line;
	if (sa.column != sb.column) return sa.column < sb.column;
	return sa.name.compare_to(sb.name) < 0;
}

fn void visual_sort_symbols(App* app)
{
	List{symbols::SymbolRef}* matches = &app.symbols.matches;
	for (sz i = 1; i < matches.len(); i++)
	{
		sz j = i;
		while (j > 0 && visual_symbol_before(app, matches.get(j), matches.get(j - 1)))
		{
			matches.swap(j - 1, j);
			j--;
		}
	}
}

fn bool visual_state_ready(App* app, int state)
{
	if (!visual_imports_ready(app)) return false;
	if (!visual_git_ready(app)) return false;
	if (app.symbols.auto_scan && app.symbols.scanning) return false;
	if (state == 7 && !visual_symbols_ready(app)) return false;
	if (state == 15 && !visual_terminal_ready(app)) return false;
	if (state == 52 && !visual_shell_ready(app)) return false;
	if (state == 53 && !ai_inline_ghost_visible(app)) return false;
	return true;
}

fn void visual_suite_fail(App* app, String message)
{
	@pool()
	{
		io::printfn("visual suite: error: %s", message.zstr_tcopy());
	};
	g_visual_failed = true;
	g_visual.active = false;
	if (g_visual.dir.len) g_visual.dir.free(mem);
	g_visual.dir = "";
	*app.quit_requested = true;
}

fn void visual_suite_begin(App* app, project::Project* project, String dir)
{
	if (g_visual.active) return;
	g_visual_failed = false;
	g_visual.active = true;
	g_visual.dir = dir.copy(mem);
	g_visual.state = 0;
	g_visual.frame = 0;
	g_visual.settle = 0;
	g_visual.terminal_sent = false;
	bool ok = true;
	@pool()
	{
		if (!visual_clear_output(dir)) ok = false;
		if (ok)
		{
			if (catch err = path::mkdir((Path)dir, recursive: true)) ok = false;
		}
		if (ok)
		{
			String snapshots = visual_join_path(tmem, dir, VISUAL_SNAPSHOT_DIR);
			if (catch err = path::mkdir((Path)snapshots, recursive: true)) ok = false;
		}
		if (ok)
		{
			String manifest_path = visual_join_path(tmem, dir, VISUAL_MANIFEST_FILE);
			String manifest      = visual_manifest_json(tmem);
			if (catch err = file::save((Path)manifest_path, manifest.ptr[0:manifest.len])) ok = false;
		}
		if (ok)
		{
			(void)path::rmtree((Path)".yun/visual-tmp");
			if (catch err = path::mkdir((Path)".yun/visual-tmp", recursive: true)) ok = false;
		}
	};
	if (!ok)
	{
		visual_suite_fail(app, "could not prepare output directory");
		return;
	}
	if (!visual_suite_setup(app, project, 0))
	{
		visual_suite_fail(app, "state setup failed: canvas");
		return;
	}
	@pool()
	{
		io::printfn("visual suite: writing to %s", dir.zstr_tcopy());
	};
}

fn bool visual_suite_capture(App* app, project::Project* project)
{
	bool ok = true;
	@pool()
	{
		String name     = VISUAL_STATE_NAMES[(sz)g_visual.state];
		String target   = visual_shot_path(tmem, g_visual.dir, name);
		String temp_rel = string::format(tmem, ".yun/visual-tmp/%s.png", name);
		String cwd      = rl::get_working_directory().str_view();
		String temp_abs = string::format(tmem, "%s/%s", cwd, temp_rel);
		io::printfn("visual suite: %s", target.zstr_tcopy());
		rl::gl_draw_render_batch_active();
		rl::take_screenshot(temp_rel.zstr_tcopy());
		char[]? shot = file::load(tmem, temp_abs);
		if (catch load_err = shot)
		{
			ok = false;
		}
		else
		{
			if (catch save_err = file::save((Path)target, shot)) ok = false;
			if (ok)
			{
				VisualSnapshot snap  = visual_capture_snapshot(app, project, name, g_visual.state);
				String json          = visual_snapshot_json(tmem, &snap);
				String snapshot_path = string::format(tmem, "%s/%s/%s.json", g_visual.dir, VISUAL_SNAPSHOT_DIR, name);
				if (catch snap_err = file::save((Path)snapshot_path, json.ptr[0:json.len])) ok = false;
			}
		}
		(void)file::delete(temp_abs);
	};
	return ok;
}

fn void visual_suite_tick(App* app, project::Project* project)
{
	if (!g_visual.active) return;
	visual_suite_park_pointer();
	g_visual.frame++;
	if ((g_visual.state == 15 || g_visual.state == 52) && !g_visual.terminal_sent)
	{
		if (!visual_terminal_prompt_ready(app))
		{
			if (g_visual.frame >= VISUAL_MAX_FRAMES)
			{
				@pool()
				{
					visual_suite_fail(app, "state terminal timed out waiting for prompt");
				};
			}
			return;
		}
		Console* terminal_console = app.console_manager.active_console();
		if (!terminal_console || !terminal_console.pty.running)
		{
			visual_suite_fail(app, "terminal process is not running");
			return;
		}
		if (g_visual.state == 15)
		{
			terminal_console.pty.write("printf 'Yun terminal %s\\n' ready\n");
		}
		else
		{
			terminal_console.pty.write("printf 'Yun shell %s\\n' ready\r");
		}
		g_visual.terminal_sent = true;
		return;
	}
	bool ready = visual_state_ready(app, g_visual.state);
	if (!ready)
	{
		if (g_visual.frame >= VISUAL_MAX_FRAMES)
		{
			@pool()
			{
				visual_suite_fail(
					app,
					string::format(
						tmem,
						"state %s timed out waiting for readiness",
						VISUAL_STATE_NAMES[(sz)g_visual.state]
					)
				);
			};
		}
		return;
	}
	if (g_visual.state == 7 && g_visual.settle == 0) visual_sort_symbols(app);
	if (g_visual.state == 8 && g_visual.settle == 0)
	{
		(void)app.connections.enter_detail_list(project, app.symbols);
	}
	g_visual.settle++;
	if (g_visual.settle < VISUAL_SETTLE_FRAMES) return;
	if (!visual_suite_capture(app, project))
	{
		@pool()
		{
			visual_suite_fail(
				app,
				string::format(tmem, "could not capture state %s", VISUAL_STATE_NAMES[(sz)g_visual.state])
			);
		};
		return;
	}
	g_visual.state++;
	g_visual.frame = 0;
	g_visual.settle = 0;
	if (g_visual.state >= VISUAL_STATE_COUNT)
	{
		g_visual.active = false;
		if (g_visual.dir.len) g_visual.dir.free(mem);
		g_visual.dir = "";
		*app.quit_requested = true;
		return;
	}
	if (!visual_suite_setup(app, project, g_visual.state))
	{
		@pool()
		{
			visual_suite_fail(
				app,
				string::format(tmem, "state setup failed: %s", VISUAL_STATE_NAMES[(sz)g_visual.state])
			);
		};
		return;
	}
}
fn void input_script_prepare_config(config::Config* config)
{
	config.load_global();
	config.settings.mark_all_changed();
	config.lsp_enabled = false;
}