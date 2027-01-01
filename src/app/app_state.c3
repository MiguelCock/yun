module yun;

import raylib6::rl;
import std::collections::list;
import yun::ai;
import yun::browser;
import yun::canvas;
import yun::config;
import yun::console;
import yun::context;
import yun::editor;
import yun::findbar;
import yun::fonts;
import yun::git;
import yun::imports;
import yun::input;
import yun::keymap;
import yun::lsp;
import yun::menu;
import yun::mods;
import yun::notify;
import yun::palette;
import yun::problems;
import yun::project;
import yun::prompt;
import yun::search;
import yun::settings_panel;
import yun::symbols;
import yun::topbar;
import yun::update;
import yun::vim_command;

enum UiMode : int
{
	MOVE,
	EDIT,
	TOP_BAR,
	CONSOLE,
	SCM,
	DIFF,
	CONFLICT,
	HISTORY,
}

struct App
{
	project::Project* project;
	canvas::Canvas* canvas;
	config::Config* config;
	browser::Browser* browser;
	notify::Notifier* notifier;
	prompt::Prompt* name_prompt;
	vim_command::CommandLine* vim_command;
	palette::Palette* palette;
	settings_panel::Panel* settings_panel;
	findbar::FindBar* find_bar;
	problems::Problems* problems;
	connections::Connections* connections;
	Explorer* explorer;
	menu::Menu* theme_menu;
	menu::Menu* profile_menu;
	menu::Menu* context_menu;
	menu::Menu* close_menu;
	menu::Menu* delete_menu;
	menu::Menu* reload_menu;
	menu::Menu* recovery_menu;
	menu::Menu* definition_menu;
	search::Search* search;
	symbols::Symbols* symbols;
	imports::ImportIndex* import_index;
	console::ConsoleManager* console_manager;
	console::Console* console;
	console::ConsolePanel* console_panel;
	git::State* git;
	git::Panel* git_panel;
	git::DiffView* diff_view;
	git::ConflictView* conflict_view;
	git::HistoryView* history_view;
	editor::EditorMetrics metrics;
	bool* project_open;
	bool* content_changed;
	bool* quit_requested;
	bool suppress_workspace_save;
	UiMode* ui_mode;
	UiMode* focus_saved_mode;
	UiMode* console_saved_mode;
	UiMode* scm_saved_mode;
	UiMode* diff_saved_mode;
	UiMode* conflict_saved_mode;
	UiMode* history_saved_mode;
	int* edit_grace_frames;
	topbar::TopBar* bar;
	keymap::Keymap* keymap;
	context::ContextItem[context::CONTEXT_MAX_ITEMS] context_items;
	usz context_item_count;
	int context_card;
	int context_parent;
	context::ContextTarget context_target;
	RLVector2 context_world;
	int context_offset;
	int context_color;
	int pending_rename_card;
	int pending_delete_card;
	usz* pending_rename_offset;
	int* pending_kind;
	int* pending_parent;
	RLVector2* pending_world;
	mods::Mods* mods;
	ai::AiService* ai;
	ai::AiPanel* ai_panel;
	AiInlineState* ai_inline;
	update::UpdateCheck* update;
}

const String FONT_PATH                 = "assets/fonts/JetBrainsMono-Regular.ttf";
const float GRAB_MOVE_SPEED            = 700.0f;
const float GRAB_MOVE_FINE_SPEED       = 250.0f;
const float FREE_CAMERA_PAN_SPEED      = 700.0f;
const float FREE_CAMERA_PAN_FINE_SPEED = 250.0f;

<* Shell state owned by main for the session, frame phases, and stable App pointers. *>
struct Shell
{
	bool visual_window;
	bool visual_mode_arg;
	bool matrix_mode_arg;
	bool input_script_mode;
	String input_script_path;
	String input_script_out;
	bool selftest;
	String visual_dir;
	String matrix_dir;
	String semantic_dump_path;
	bool deterministic_mode;
	bool benchmark_on;
	bool benchmark_uncapped;
	bool benchmark_synthetic;
	bool benchmark_panel;
	int benchmark_cards;
	int benchmark_frames;
	bool open_path;

	RLFont font;
	int ui_size;
	bool dpi_ready;
	float dpi_font_scale;
	float dpi_layout_scale;
	int font_size;
	RLFont editor_font;
	editor::EditorMetrics metrics;

	canvas::Canvas canvas;
	project::Project project;
	notify::Notifier notifier;
	config::Config config;
	mods::Mods mods;
	lsp::Lsp lsp;
	imports::ImportIndex import_index;
	browser::Browser browser;
	menu::Menu context_menu;
	menu::Menu reload_menu;
	menu::Menu recovery_menu;
	menu::Menu theme_menu;
	menu::Menu profile_menu;
	menu::Menu close_menu;
	menu::Menu delete_menu;
	prompt::Prompt name_prompt;
	vim_command::CommandLine vim_cmd;
	topbar::TopBar bar;
	palette::Palette palette;
	findbar::FindBar find_bar;
	problems::Problems problems;
	connections::Connections connections;
	Explorer explorer;
	settings_panel::Panel settings_panel;
	search::Search search;
	symbols::Symbols symbols;
	console::ConsoleManager console_manager;
	git::State git_state;
	git::Panel git_panel;
	git::DiffView diff_view;
	git::ConflictView conflict_view;
	git::HistoryView history_view;
	console::Console* console;
	console::ConsolePanel* console_panel;
	keymap::Keymap keymap;
	fonts::Fonts fonts;
	ai::AiService ai;
	ai::AiPanel ai_panel;
	AiInlineState ai_inline;
	update::UpdateCheck update_check;

	int pending_kind;
	int pending_parent;
	usz pending_rename_offset;
	RLVector2 pending_world;
	menu::Menu definition_menu;
	List{lsp::DefinitionTarget} pending_definitions;
	List{lsp::CodeActionItem} pending_actions;
	int definition_menu_kind;

	App app;

	bool project_open;
	bool quit_requested;
	project::OpenJob* open_job;
	bool opening;
	bool content_changed;
	double font_indicator_until;
	UiMode ui_mode;
	UiMode focus_saved_mode;
	UiMode console_saved_mode;
	UiMode scm_saved_mode;
	UiMode diff_saved_mode;
	UiMode conflict_saved_mode;
	UiMode history_saved_mode;
	int edit_grace_frames;
	bool arrow_hovered_cache;
	bool diagnostics_logged;
	input::RepeatState move_repeat;
	ulong last_git_error_revision;
	ulong last_git_action_revision;
	int icon_prepare_revision;
	int icon_prepare_stamp;
	double last_recovery_journal;
	int last_mod_focus;
	usz last_mod_anchor;
	usz last_mod_cursor;
	float last_closed_height;
	int frame_count;
	double prof_update;
	double prof_scan;
	double prof_draw;
	double prof_frame;
	double bench_sum;
	double bench_max;
	double bench_min;
	int bench_over;
	int bench_samples;
	int bench_warmup;
	double bench_draw_sum;
	double bench_draw_min;
	double bench_draw_max;
	double bench_record_sum;
	double bench_submit_sum;
	ulong bench_flushes;
	ulong bench_legacy_blocks;
	ulong bench_submit_failures;
	ulong bench_commands;
	ulong bench_glyphs;
	ulong bench_last_flushes;
	ulong bench_last_legacy_blocks;
	ulong bench_last_submit_failures;
	ulong bench_last_commands;
	ulong bench_last_glyphs;

	HoverInfo hover;
	bool arrow_hovered;
	bool bench_ready;
	double frame_start;
	double scan_ms;
	double update_ms;
	double draw_ms;
	double draw_record_ms;
	double draw_submit_ms;
	float dt;
	double frame_now;
	RLVector2 mouse;
	RLVector2 world;
	bool over_top;
	bool panel_key_consumed;
	bool font_wheel;
}

<* Populates the App pointer table from the stable Shell fields. *>
fn void init_app(Shell* s)
{
	s.app = {
		.project = &s.project,
		.canvas = &s.canvas,
		.config = &s.config,
		.browser = &s.browser,
		.notifier = &s.notifier,
		.name_prompt = &s.name_prompt,
		.vim_command = &s.vim_cmd,
		.palette = &s.palette,
		.settings_panel = &s.settings_panel,
		.find_bar = &s.find_bar,
		.problems = &s.problems,
		.connections = &s.connections,
		.explorer = &s.explorer,
		.theme_menu = &s.theme_menu,
		.profile_menu = &s.profile_menu,
		.context_menu = &s.context_menu,
		.close_menu = &s.close_menu,
		.delete_menu = &s.delete_menu,
		.reload_menu = &s.reload_menu,
		.recovery_menu = &s.recovery_menu,
		.definition_menu = &s.definition_menu,
		.search = &s.search,
		.symbols = &s.symbols,
		.import_index = &s.import_index,
		.console_manager = &s.console_manager,
		.console = s.console,
		.console_panel = s.console_panel,
		.git = &s.git_state,
		.git_panel = &s.git_panel,
		.diff_view = &s.diff_view,
		.conflict_view = &s.conflict_view,
		.history_view = &s.history_view,
		.metrics = s.metrics,
		.project_open = &s.project_open,
		.content_changed = &s.content_changed,
		.quit_requested = &s.quit_requested,
		.suppress_workspace_save = s.input_script_mode,
		.ui_mode = &s.ui_mode,
		.focus_saved_mode = &s.focus_saved_mode,
		.console_saved_mode = &s.console_saved_mode,
		.scm_saved_mode = &s.scm_saved_mode,
		.diff_saved_mode = &s.diff_saved_mode,
		.conflict_saved_mode = &s.conflict_saved_mode,
		.history_saved_mode = &s.history_saved_mode,
		.edit_grace_frames = &s.edit_grace_frames,
		.bar = &s.bar,
		.keymap = &s.keymap,
		.context_item_count = 0,
		.context_card = -1,
		.context_parent = project::ROOT_FOLDER,
		.context_target = context::ContextTarget.CANVAS,
		.context_world = { 0.0f, 0.0f },
		.context_offset = -1,
		.context_color = 0,
		.pending_rename_card = -1,
		.pending_delete_card = -1,
		.pending_rename_offset = &s.pending_rename_offset,
		.pending_kind = &s.pending_kind,
		.pending_parent = &s.pending_parent,
		.pending_world = &s.pending_world,
		.mods = &s.mods,
		.ai = &s.ai,
		.ai_panel = &s.ai_panel,
		.ai_inline = &s.ai_inline,
		.update = &s.update_check,
	};
	s.palette.mods = &s.mods;
}