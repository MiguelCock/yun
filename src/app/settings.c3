module yun;

import raylib6::rl;
import std::math;
import yun::ai;
import yun::canvas;
import yun::config;
import yun::console;
import yun::editor;
import yun::fonts;
import yun::git;
import yun::icons;
import yun::imports;
import yun::minimap;
import yun::mods;
import yun::notify;
import yun::project;
import yun::search;
import yun::settings;
import yun::theme;
import yun::topbar;
import yun::ui;

fn void set_git_settings(config::Config* config)
{
	git::GitSettings gs = {
		.binary = config.settings.get_string(settings::SettingId.GIT_BINARY),
		.auto_refresh = config.settings.get_bool(settings::SettingId.GIT_AUTO_REFRESH),
		.debounce_ms = (int)config.settings.get_int(settings::SettingId.GIT_DEBOUNCE_MS),
		.confirm_discard = config.settings.get_bool(settings::SettingId.GIT_CONFIRM_DISCARD),
		.default_remote = config.settings.get_string(settings::SettingId.GIT_DEFAULT_REMOTE),
	};
	git::set_settings(gs);
}

fn void set_console_settings(config::Config* config)
{
	String notify               = config.settings.get_string(settings::SettingId.CONSOLE_NOTIFY);
	console::ConsoleNotify mode = console::ConsoleNotify.FAILURE;
	if (notify.compare_to("never") == 0)
	{
		mode = console::ConsoleNotify.NEVER;
	}
	else if (notify.compare_to("always") == 0)
	{
		mode = console::ConsoleNotify.ALWAYS;
	}
	console::ConsoleSettings cs = {
		.max_lines = (int)config.settings.get_int(settings::SettingId.CONSOLE_MAX_LINES),
		.max_output_kb = (int)config.settings.get_int(settings::SettingId.CONSOLE_MAX_OUTPUT_KB),
		.history_size = (int)config.settings.get_int(settings::SettingId.CONSOLE_HISTORY_SIZE),
		.panel_height = (float)config.settings.get_int(settings::SettingId.CONSOLE_PANEL_HEIGHT),
		.auto_scroll = config.settings.get_bool(settings::SettingId.CONSOLE_AUTO_SCROLL),
		.autocomplete = config.settings.get_bool(settings::SettingId.CONSOLE_AUTOCOMPLETE),
		.wheel_lines = (int)config.settings.get_int(settings::SettingId.CONSOLE_WHEEL_LINES),
		.ansi_colors = config.settings.get_bool(settings::SettingId.CONSOLE_ANSI_COLORS),
		.show_headers = config.settings.get_bool(settings::SettingId.CONSOLE_SHOW_HEADERS),
		.clear_on_run = config.settings.get_bool(settings::SettingId.CONSOLE_CLEAR_ON_RUN),
		.kill_on_close = config.settings.get_bool(settings::SettingId.CONSOLE_KILL_ON_CLOSE),
		.notify = mode,
		.persist_history = config.settings.get_bool(settings::SettingId.CONSOLE_PERSIST_HISTORY),
		.restore_sessions = config.settings.get_bool(settings::SettingId.CONSOLE_RESTORE_SESSIONS),
		.pty = config.settings.get_bool(settings::SettingId.CONSOLE_PTY),
		.shell = config.settings.get_string(settings::SettingId.CONSOLE_SHELL),
	};
	console::set_settings(cs);
}

fn void apply_chrome_insets(canvas::Canvas* canvas, git::Panel* git_panel, bool console_visible, float console_height)
{
	topbar::TopBarPosition bar_position = topbar::position();
	float thickness                     = topbar::thickness_for(bar_position);
	canvas.top_inset = bar_position == topbar::TopBarPosition.TOP ? thickness : 0.0f;
	canvas.bottom_inset = bar_position == topbar::TopBarPosition.BOTTOM ? thickness : 0.0f;
	float bar_left = bar_position == topbar::TopBarPosition.LEFT ? thickness : 0.0f;
	canvas.right_inset = bar_position == topbar::TopBarPosition.RIGHT ? thickness : 0.0f;

	bool git_visible = git_panel != null && git_panel.visible;
	canvas.left_inset = bar_left + (git_visible ? git_panel.width(canvas) : 0.0f);
	if (git_panel != null)
	{
		git_panel.bottom_inset = (console_visible
			? ui::pxf(console_height)
			: 0.0f) + (bar_position == topbar::TopBarPosition.BOTTOM ? thickness : 0.0f);
	}
}

fn void apply_card_layout(project::Project* project, config::Config* config)
{
	String card_layout = config.settings.get_string(settings::SettingId.CANVAS_CARD_LAYOUT);
	if (card_layout.compare_to("grid") == 0)
	{
		project.card_layout = project::CardLayout.GRID;
	}
	else if (card_layout.compare_to("fan") == 0)
	{
		project.card_layout = project::CardLayout.FAN;
	}
	else
	{
		project.card_layout = project::CardLayout.DECK;
	}
}

fn void apply_canvas_settings(config::Config* config)
{
	canvas::CanvasSettings cs = canvas::settings();
	cs.min_zoom = (float)config.settings.get_float(settings::SettingId.CANVAS_ZOOM_MIN);
	cs.max_zoom = (float)config.settings.get_float(settings::SettingId.CANVAS_ZOOM_MAX);
	cs.zoom_step = (float)config.settings.get_float(settings::SettingId.CANVAS_ZOOM_STEP);
	cs.key_pan_step = (float)config.settings.get_float(settings::SettingId.CANVAS_KEY_PAN_STEP);
	cs.pan_responsiveness = (float)config.settings.get_float(settings::SettingId.CANVAS_PAN_SMOOTHING);
	cs.zoom_responsiveness = (float)config.settings.get_float(settings::SettingId.CANVAS_ZOOM_SMOOTHING);
	cs.smoothing = config.settings.get_bool(settings::SettingId.CANVAS_SMOOTHING);
	cs.follow_selection = config.settings.get_bool(settings::SettingId.CANVAS_FOLLOW_SELECTION);
	cs.inertia_friction = (float)config.settings.get_float(settings::SettingId.CANVAS_INERTIA_FRICTION);
	cs.inertia_min_speed = (float)config.settings.get_float(settings::SettingId.CANVAS_INERTIA_MIN_SPEED);
	cs.drag_threshold = (float)config.settings.get_float(settings::SettingId.CANVAS_DRAG_THRESHOLD);
	cs.max_pan_delta = (float)config.settings.get_float(settings::SettingId.CANVAS_MAX_PAN_DELTA);
	cs.grid = config.settings.get_bool(settings::SettingId.CANVAS_GRID);
	cs.grid_cell = (float)config.settings.get_int(settings::SettingId.CANVAS_GRID_CELL);
	cs.grid_line_width = (float)config.settings.get_float(settings::SettingId.CANVAS_GRID_LINE_WIDTH);
	cs.grid_dot_radius = (float)config.settings.get_float(settings::SettingId.CANVAS_GRID_DOT_RADIUS);
	cs.grid_cross_size = (float)config.settings.get_float(settings::SettingId.CANVAS_GRID_CROSS_SIZE);
	cs.grid_min_px = (float)config.settings.get_float(settings::SettingId.CANVAS_GRID_MIN_PX);
	cs.grid_max_px = (float)config.settings.get_float(settings::SettingId.CANVAS_GRID_MAX_PX);
	cs.grid_style = canvas::grid_style_for_name(config.settings.get_string(settings::SettingId.CANVAS_GRID_STYLE));
	cs.snap_to_grid = config.settings.get_bool(settings::SettingId.CANVAS_SNAP_TO_GRID);
	cs.snap_step = (float)config.settings.get_int(settings::SettingId.CANVAS_SNAP_STEP);
	cs.jump_zoom_min = (float)config.settings.get_float(settings::SettingId.CANVAS_JUMP_ZOOM_MIN);
	cs.jump_zoom_target = (float)config.settings.get_float(settings::SettingId.CANVAS_JUMP_ZOOM_TARGET);
	canvas::set_settings(cs);
}

fn void apply_settings(
	config::Config* config,
	fonts::Fonts* fonts,
	notify::Notifier* notifier,
	project::Project* project,
	canvas::Canvas* canvas,
	int* font_size,
	RLFont* editor_font,
	editor::EditorMetrics* metrics,
	int* ui_size,
	RLFont* ui_font,
	console::ConsoleManager* console_manager,
	mods::Mods* mods,
	ai::AiService* ai_service,
	ai::AiPanel* ai_panel,
	long now_ms
)
{
	apply_card_layout(project, config);
	if (ai_service && (ai_service.enabled() || config.settings.has_section_change("ai")))
	{
		ai_service.apply_settings(&config.settings, (String)project.root);
	}
	if (ai_service && ai_panel) ai_panel_after_service_update(ai_panel, ai_service, now_ms);
	if (mods)
	{
		mods.apply_settings(
			config.settings.get_bool(settings::SettingId.MODS_ENABLED),
			config.settings.get_bool(settings::SettingId.MODS_ALLOW_RENDER),
			config.settings.get_bool(settings::SettingId.MODS_ALLOW_INPUT)
		);
	}
	if (config.settings.consume_change(settings::SettingId.APP_THEME))
	{
		if (!theme::set_by_name(config.settings.get_string(settings::SettingId.APP_THEME)))
		{
			notifier.push("Unknown theme in config; using default");
		}
	}
	if (config.settings.consume_change(settings::SettingId.CANVAS_FOLLOW_SELECTION))
	{
		if (config.settings.get_bool(settings::SettingId.CANVAS_FOLLOW_SELECTION))
		{
			canvas.lock_camera();
		}
		else
		{
			canvas.free_camera();
		}
	}

	topbar::set_position(
		topbar::position_from_name(config.settings.get_string(settings::SettingId.APP_TOPBAR_POSITION))
	);
	ui::set_animations(config.settings.get_bool(settings::SettingId.APP_ANIMATIONS));
	ui::set_glass_mode(ui::glass_mode_from_name(config.settings.get_string(settings::SettingId.APP_GLASS)));

	bool ui_scale_changed = false;
	if (config.settings.consume_change(settings::SettingId.APP_UI_SCALE))
	{
		float next = (float)config.settings.get_float(settings::SettingId.APP_UI_SCALE);
		if (next < 0.5f) next = 0.5f;
		if (next > 2.0f) next = 2.0f;
		float current = ui::ui_scale();
		if (next != current)
		{
			float ratio = next / current;
			ui::set_ui_scale(next);
			project.scale_geometry(ratio);
			canvas.camera.target = { canvas.camera.target[0] * ratio, canvas.camera.target[1] * ratio };
			ui_scale_changed = true;
		}
	}

	bool ui_changed = false;
	if (config.settings.consume_change(settings::SettingId.APP_UI_FONT_SIZE))
	{
		int next = (int)config.settings.get_int(settings::SettingId.APP_UI_FONT_SIZE);
		if (next < 8) next = 8;
		if (next > 32) next = 32;
		if (next != *ui_size)
		{
			*ui_size = next;
			ui_changed = true;
		}
	}
	if (config.settings.consume_change(settings::SettingId.APP_UI_FONT_FAMILY))
	{
		ui_changed = true;
	}

	ui::set_corner_radius((float)config.settings.get_int(settings::SettingId.APP_CORNER_RADIUS));
	String notice_position = config.settings.get_string(settings::SettingId.APP_NOTIFICATIONS_POSITION);
	int notice_pos         = 3;
	if (notice_position.compare_to("top_left") == 0)
	{
		notice_pos = 0;
	}
	else if (notice_position.compare_to("top_right") == 0)
	{
		notice_pos = 1;
	}
	else if (notice_position.compare_to("bottom_left") == 0)
	{
		notice_pos = 2;
	}
	notifier.configure(
		(float)config.settings.get_float(settings::SettingId.APP_NOTIFICATIONS_TTL),
		(int)config.settings.get_int(settings::SettingId.APP_NOTIFICATIONS_MAX),
		notice_pos
	);
	project.external_reload = config.settings.get_bool(settings::SettingId.APP_EXTERNAL_RELOAD);
	project.poll_seconds = config.settings.get_float(settings::SettingId.APP_RELOAD_POLL);
	project.sleep_editors = config.settings.get_bool(settings::SettingId.APP_SLEEP_EDITORS);
	project.jump_highlight_seconds = (double)config.settings.get_int(
		settings::SettingId.APP_JUMP_HIGHLIGHT_MS
	) / 1000.0;
	config.lsp_enabled = config.settings.get_bool(settings::SettingId.LSP_ENABLED);
	project.autosave_enabled = config.settings.get_bool(settings::SettingId.EDITOR_AUTOSAVE);
	project.autosave_interval = config.settings.get_float(settings::SettingId.EDITOR_AUTOSAVE_INTERVAL);
	search::set_settings(
		{
			.max_file_mb = (int)config.settings.get_int(settings::SettingId.SEARCH_MAX_FILE_MB),
			.max_matches_per_file = (int)config.settings.get_int(settings::SettingId.SEARCH_MAX_MATCHES_PER_FILE),
			.max_results = (int)config.settings.get_int(settings::SettingId.SEARCH_MAX_RESULTS),
			.workers = (int)config.settings.get_int(settings::SettingId.SEARCH_WORKERS),
			.debounce_ms = (int)config.settings.get_int(settings::SettingId.SEARCH_DEBOUNCE_MS),
			.preview_length = (int)config.settings.get_int(settings::SettingId.SEARCH_PREVIEW_MAX),
		}
	);
	String ui_icon_theme = config.settings.get_string(settings::SettingId.APP_UI_ICON_THEME);
	icons::set_ui_theme(
		ui_icon_theme.compare_to("vector") == 0 ? icons::UiIconTheme.VECTOR : icons::UiIconTheme.CODICONS
	);
	String file_icon_theme          = config.settings.get_string(settings::SettingId.APP_FILE_ICON_THEME);
	icons::FileIconTheme file_theme = icons::FileIconTheme.MATERIAL;
	if (file_icon_theme.compare_to("vscode") == 0)
	{
		file_theme = icons::FileIconTheme.VSCODE;
	}
	else if (file_icon_theme.compare_to("none") == 0)
	{
		file_theme = icons::FileIconTheme.NONE;
	}
	icons::set_file_theme(file_theme);
	project.skip_nested_repos = config.settings.get_bool(settings::SettingId.APP_SKIP_SUBMODULES);

	editor::EditorSettings es = editor::settings();
	es.line_height = (float)config.settings.get_float(settings::SettingId.EDITOR_LINE_HEIGHT);
	es.padding_x = (float)config.settings.get_int(settings::SettingId.EDITOR_PADDING_X);
	es.padding_y = (float)config.settings.get_int(settings::SettingId.EDITOR_PADDING_Y);
	es.caret_blink_ms = (int)config.settings.get_int(settings::SettingId.EDITOR_CARET_BLINK_MS);
	es.scroll_margin_lines = (int)config.settings.get_int(settings::SettingId.EDITOR_SCROLL_MARGIN_LINES);
	es.wheel_scroll_lines = (int)config.settings.get_int(settings::SettingId.EDITOR_WHEEL_SCROLL_LINES);
	es.show_line_numbers = config.settings.get_bool(settings::SettingId.EDITOR_SHOW_LINE_NUMBERS);
	es.vim_mode = config.settings.get_bool(settings::SettingId.EDITOR_VIM_MODE);
	es.indent_width = (int)config.settings.get_int(settings::SettingId.EDITOR_INDENT_WIDTH);
	es.indent_spaces = config.settings.get_string(settings::SettingId.EDITOR_INDENT_STYLE).compare_to("spaces") == 0;
	es.auto_indent = config.settings.get_bool(settings::SettingId.EDITOR_AUTO_INDENT);
	es.auto_closing_pairs = config.settings.get_bool(settings::SettingId.EDITOR_AUTO_CLOSING_PAIRS);
	es.history_budget = (usz)config.settings.get_int(settings::SettingId.EDITOR_UNDO_MB) * 1024u * 1024u;
	es.diagnostic_segments = (int)config.settings.get_int(settings::SettingId.EDITOR_DIAGNOSTIC_SEGMENTS);
	es.highlight_max_mb = (int)config.settings.get_int(settings::SettingId.EDITOR_HIGHLIGHT_MAX_MB);

	apply_canvas_settings(config);

	minimap::MinimapSettings ms = minimap::settings();
	ms.enabled = config.settings.get_bool(settings::SettingId.MINIMAP_ENABLED);
	ms.size = (float)config.settings.get_float(settings::SettingId.MINIMAP_SIZE);
	ms.zoom_threshold = (float)config.settings.get_float(settings::SettingId.MINIMAP_ZOOM_THRESHOLD);
	minimap::set_settings(ms);

	imports::ImportSettings is = imports::settings();
	is.enabled = config.settings.get_bool(settings::SettingId.ARROWS_ENABLED);
	is.related_only = config.settings.get_bool(settings::SettingId.ARROWS_RELATED_ONLY);
	is.draw_on_top = config.settings.get_bool(settings::SettingId.ARROWS_DRAW_ON_TOP);
	is.min_zoom = (float)config.settings.get_float(settings::SettingId.ARROWS_MIN_ZOOM);
	is.labels = config.settings.get_bool(settings::SettingId.ARROWS_LABELS);
	is.line_thickness = (float)config.settings.get_float(settings::SettingId.ARROWS_LINE_THICKNESS);
	is.hover_thickness = (float)config.settings.get_float(settings::SettingId.ARROWS_HOVER_THICKNESS);
	is.arrowhead_size = (float)config.settings.get_float(settings::SettingId.ARROWS_ARROWHEAD_SIZE);
	is.hit_tolerance = (float)config.settings.get_float(settings::SettingId.ARROWS_HIT_TOLERANCE);
	is.rescan_debounce = (float)config.settings.get_float(settings::SettingId.ARROWS_RESCAN_DEBOUNCE);
	is.scan_workers = (int)config.settings.get_int(settings::SettingId.ARROWS_SCAN_WORKERS);
	is.internal_style = imports::parse_arrow_style(
		config.settings.get_string(settings::SettingId.ARROWS_INTERNAL_STYLE)
	);
	is.dash_length = (float)config.settings.get_float(settings::SettingId.ARROWS_DASH_LENGTH);
	is.dash_gap = (float)config.settings.get_float(settings::SettingId.ARROWS_DASH_GAP);
	imports::set_settings(is);

	set_console_settings(config);
	console_manager.apply_settings(console::settings());
	set_git_settings(config);

	bool font_changed    = false;
	bool metrics_changed = false;

	if (config.settings.consume_change(settings::SettingId.EDITOR_FONT_SIZE))
	{
		int next = editor::clamp_font_size((int)config.settings.get_int(settings::SettingId.EDITOR_FONT_SIZE));
		if (next != *font_size)
		{
			*font_size = next;
			font_changed = true;
		}
	}
	if (config.settings.consume_change(settings::SettingId.EDITOR_FONT_FAMILY))
	{
		font_changed = true;
		String family = config.settings.get_string(settings::SettingId.EDITOR_FONT_FAMILY);
		if (family.len > 0 && family.compare_to("JetBrains Mono") != 0 && fonts.path_for(family).len == 0)
		{
			notifier.push("Unknown font; using bundled font");
		}
	}
	if (config.settings.consume_change(
		settings::SettingId.EDITOR_LINE_HEIGHT
	) || config.settings.consume_change(
		settings::SettingId.EDITOR_PADDING_X
	) || config.settings.consume_change(settings::SettingId.EDITOR_PADDING_Y))
	{
		metrics_changed = true;
	}

	bool reload_editor = font_changed || ui_scale_changed;
	bool reload_ui     = ui_changed || ui_scale_changed;

	if (!reload_ui && !reload_editor && !metrics_changed)
	{
		editor::set_settings(es);
		for (sz i = 0; i < project.cards.len(); i++)
		{
			if (project.cards[i].history) project.cards[i].history.budget = es.history_budget;
		}
		return;
	}

	float old_lh = metrics.line_height;
	float old_cw = metrics.char_width;
	editor::set_settings(es);
	for (sz i = 0; i < project.cards.len(); i++)
	{
		if (project.cards[i].history) project.cards[i].history.budget = es.history_budget;
	}

	if (ui_changed)
	{
		String family = config.settings.get_string(settings::SettingId.APP_UI_FONT_FAMILY);
		if (family.len > 0 && family.compare_to("JetBrains Mono") != 0 && fonts.path_for(family).len == 0)
		{
			notifier.push("Unknown font; using bundled font");
		}
	}
	if (reload_ui)
	{
		String family = config.settings.get_string(settings::SettingId.APP_UI_FONT_FAMILY);
		ui::configure_fonts(fonts, family);
		ui::set_font(*ui_font, *ui_size);
	}

	float draw_size = (float)ui::draw_px(*font_size);
	if (reload_editor)
	{
		String family = config.settings.get_string(settings::SettingId.EDITOR_FONT_FAMILY);
		int atlas     = (int)math::round(draw_size * ui::render_scale());
		if (atlas < 1) atlas = 1;
		reload_editor_font(fonts, editor_font, atlas, draw_size, family, metrics);
	}
	else if (metrics_changed)
	{
		*metrics = editor::metrics_for_font(*editor_font, draw_size);
	}
	project.set_editor_metrics(*metrics);

	if (ui_scale_changed)
	{
		canvas.camera.offset = { canvas.usable_offset_x(), canvas.usable_offset_y() };
	}

	if (reload_editor || metrics_changed)
	{
		float lh_ratio = old_lh > 0.0f ? metrics.line_height / old_lh : 1.0f;
		float cw_ratio = old_cw > 0.0f ? metrics.char_width / old_cw : 1.0f;
		for (sz i = 0; i < project.cards.len(); i++)
		{
			project.cards[i].scroll *= lh_ratio;
			project.cards[i].scroll_x *= cw_ratio;
		}
		project.reveal_focused(*metrics);
	}
}

fn int parse_int(String s)
{
	int value = 0;
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		if (c < '0' || c > '9') break;
		value = value * 10 + (int)(c - '0');
	}
	return value;
}