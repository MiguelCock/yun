module yun::git;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::theme;
import yun::ui;

const int HISTORY_MAX_VISIBLE = 40;

struct HistoryView
{
	Allocator allocator;
	bool open;
	bool close_requested;
	String path;
	String requested_hash;
	int selected;
	int scroll;
	int file_selected;
	int file_scroll;
	bool file_focus;
	ulong commits_seen;
	ulong files_seen;
	ui::InteractionScope focus_capture;
}

fn void HistoryView.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.close_requested = false;
	self.path = "";
	self.requested_hash = "";
	self.selected = 0;
	self.scroll = 0;
	self.file_selected = 0;
	self.file_scroll = 0;
	self.file_focus = false;
	self.commits_seen = 0;
	self.files_seen = 0;
	self.focus_capture = 0;
}

fn void HistoryView.destroy(&self)
{
	self.release_focus_targets();
	if (self.path.len > 0) self.path.free(self.allocator);
	if (self.requested_hash.len > 0) self.requested_hash.free(self.allocator);
}

fn void HistoryView.open_history(&self, State* git, String path)
{
	self.release_focus_targets();
	if (self.path.len > 0) self.path.free(self.allocator);
	self.path = path.len > 0 ? path.copy(self.allocator) : "";
	self.open = true;
	self.close_requested = false;
	self.selected = 0;
	self.scroll = 0;
	self.file_selected = 0;
	self.file_scroll = 0;
	self.file_focus = false;
	if (self.requested_hash.len > 0) self.requested_hash.free(self.allocator);
	self.requested_hash = "";
	self.commits_seen = 0;
	self.files_seen = 0;
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
	git.request_history(path);
}

fn void HistoryView.request_selected_files(&self, State* git)
{
	if (self.selected < 0 || self.selected >= (int)git.commits.len()) return;
	GitCommit* commit = git.commits.get_ref(self.selected);
	if (self.requested_hash.len > 0 && self.requested_hash.compare_to(commit.hash) == 0) return;
	if (self.requested_hash.len > 0) self.requested_hash.free(self.allocator);
	self.requested_hash = commit.hash.copy(self.allocator);
	self.file_selected = 0;
	self.file_scroll = 0;
	git.request_commit_files(commit.hash);
}

fn void HistoryView.sync(&self, State* git)
{
	if (git.commits_revision != self.commits_seen)
	{
		self.commits_seen = git.commits_revision;
		if (self.selected >= (int)git.commits.len()) self.selected = (int)git.commits.len() - 1;
		if (self.selected < 0) self.selected = 0;
		if (self.requested_hash.len > 0)
		{
			self.requested_hash.free(self.allocator);
			self.requested_hash = "";
		}
	}
	if (git.commit_files_revision != self.files_seen)
	{
		self.files_seen = git.commit_files_revision;
		if (self.file_selected >= (int)git.commit_files.len()) self.file_selected = (int)git.commit_files.len() - 1;
		if (self.file_selected < 0) self.file_selected = 0;
	}
	if (git.commits.len() > 0) self.request_selected_files(git);
}

fn Rect HistoryView.rect(&self, Canvas* canvas)
{
	(void)canvas;
	return git_overlay_rect();
}

fn int HistoryView.visible_commits(&self, Canvas* canvas)
{
	Rect panel = self.rect(canvas);
	int rows   = (int)((panel.height - ui::pxf(80.0f)) / ui::pxf(34.0f));
	return rows < 1 ? 1 : rows;
}

fn int HistoryView.visible_files(&self, Canvas* canvas)
{
	Rect panel = self.rect(canvas);
	int rows   = (int)((panel.height - ui::pxf(150.0f)) / ui::pxf(21.0f));
	return rows < 1 ? 1 : rows;
}

fn void HistoryView.draw(&self, State* git, Canvas* canvas)
{
	if (!self.open) return;
	Theme* t = theme::current();
	ui::modal_scrim(ui::screen_rect());
	Rect panel           = self.rect(canvas);
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(panel, style);
	Rect header = ui::panel_header_rect(panel, ui::pxf(42.0f));
	ui::panel_header_surface(header, style);
	@pool()
	{
		String title = self.path.len > 0 ? string::format(tmem, "History  %s", self.path) : "History";
		ui::text_draw_ex(
			ui::font(),
			title.zstr_tcopy(),
			{ header.x + ui::pxf(14.0f), header.y + ui::pxf(11.0f) },
			(float)ui::tpx(ui::TYPE_TITLE),
			0.0f,
			style.header_text
		);
	};
	rl::draw_rectangle_rec(
		{ .x = header.x, .y = header.y + header.height - 1.0f, .width = header.width, .height = 1.0f },
		style.separator
	);

	float list_w = panel.width * 0.46f;
	float body_y = panel.y + header.height;
	float body_h = panel.height - header.height - ui::pxf(34.0f);
	Rect list    = { .x = panel.x, .y = body_y, .width = list_w, .height = body_h };
	Rect details = { .x = list.x + list_w, .y = body_y, .width = panel.width - list_w, .height = body_h };
	rl::draw_rectangle_rec(
		{ .x = details.x, .y = details.y, .width = 1.0f, .height = details.height },
		style.separator
	);

	if (git.commits.len() == 0)
	{
		draw_branch_text(list, "Loading history...", t.panel_dim);
	}
	else
	{
		rl::begin_scissor_mode((int)list.x, (int)list.y, (int)list.width, (int)list.height);
		int visible = self.visible_commits(canvas);
		int last    = math::min(self.scroll + visible, (int)git.commits.len());
		for (int i = self.scroll; i < last; i++)
		{
			GitCommit* commit = git.commits.get_ref((sz)i);
			float y           = list.y + (float)(i - self.scroll) * ui::pxf(34.0f);
			bool selected_row = i == self.selected && !self.file_focus;
			if (selected_row)
			{
				ui::row(
					{
						.x = list.x + ui::pxf(4.0f),
						.y = y,
						.width = list.width - ui::pxf(8.0f),
						.height = ui::pxf(32.0f)
					},
					t.panel_selected
				);
			}
			@pool()
			{
				String short_hash = commit.short_hash;
				ui::text_draw_ex(
					ui::font(),
					short_hash.zstr_tcopy(),
					{ list.x + ui::pxf(10.0f), y + ui::pxf(2.0f) },
					(float)ui::tpx(ui::TYPE_CAPTION),
					0.0f,
					selected_row ? t.selection_text : t.git_renamed
				);
				String meta = string::format(tmem, "%s  %s", commit.date, commit.subject);
				ui::text_draw_ex(
					ui::font(),
					meta.zstr_tcopy(),
					{ list.x + ui::pxf(68.0f), y + ui::pxf(2.0f) },
					(float)ui::tpx(ui::TYPE_CAPTION),
					0.0f,
					selected_row ? t.selection_text : t.panel_text
				);
			};
		}
		rl::end_scissor_mode();
	}

	if (self.selected >= 0 && self.selected < (int)git.commits.len())
	{
		GitCommit* commit = git.commits.get_ref(self.selected);
		@pool()
		{
			String meta = string::format(tmem, "%s  %s  %s", commit.short_hash, commit.author, commit.date);
			ui::text_draw_ex(
				ui::font(),
				meta.zstr_tcopy(),
				{ details.x + ui::pxf(12.0f), details.y + ui::pxf(8.0f) },
				(float)ui::tpx(ui::TYPE_SMALL),
				0.0f,
				t.panel_dim
			);
			ui::text_draw_ex(
				ui::font(),
				commit.subject.zstr_tcopy(),
				{ details.x + ui::pxf(12.0f), details.y + ui::pxf(28.0f) },
				(float)ui::tpx(ui::TYPE_BODY),
				0.0f,
				t.panel_text
			);
		};
		float files_y = details.y + ui::pxf(54.0f);
		ui::text_draw_ex(
			ui::font(),
			"Changed files",
			{ details.x + ui::pxf(12.0f), files_y },
			(float)ui::tpx(ui::TYPE_SMALL),
			0.0f,
			t.panel_header
		);
		files_y += ui::pxf(20.0f);
		rl::begin_scissor_mode(
			(int)details.x,
			(int)files_y,
			(int)details.width,
			(int)(details.y + details.height - files_y)
		);
		int visible_files = self.visible_files(canvas);
		int last_file     = math::min(self.file_scroll + visible_files, (int)git.commit_files.len());
		for (int fi = self.file_scroll; fi < last_file; fi++)
		{
			sz i                = (sz)fi;
			GitCommitFile* file = git.commit_files.get_ref(i);
			float y             = files_y + (float)(fi - self.file_scroll) * ui::pxf(21.0f);
			bool selected_file  = i == (sz)self.file_selected && self.file_focus;
			if (selected_file)
			{
				ui::row(
					{
						.x = details.x + ui::pxf(4.0f),
						.y = y,
						.width = details.width - ui::pxf(8.0f),
						.height = ui::pxf(20.0f)
					},
					t.panel_selected
				);
			}
			char[2] badge = { state_char(file.state), 0 };
			ui::text_draw_ex(
				ui::font(),
				(ZString)&badge[0],
				{ details.x + ui::pxf(12.0f), y + ui::pxf(2.0f) },
				(float)ui::tpx(ui::TYPE_SMALL),
				0.0f,
				selected_file ? t.selection_text : t.git_modified
			);
			@pool()
			{
				ui::text_draw_ex(
					ui::font(),
					file.path.zstr_tcopy(),
					{ details.x + ui::pxf(28.0f), y + ui::pxf(2.0f) },
					(float)ui::tpx(ui::TYPE_SMALL),
					0.0f,
					selected_file ? t.selection_text : t.panel_text
				);
			};
		}
		rl::end_scissor_mode();
	}

	Rect footer = ui::footer_rect(panel, ui::pxf(34.0f));
	ui::footer_draw(
		ui::font(),
		footer,
		"Up/Down: commit    Tab: files    Enter: open diff    R: refresh    Esc: close",
		(float)ui::tpx(ui::TYPE_SMALL)
	);
}

fn void draw_branch_text(Rect area, String text, RLColor color)
{
	ui::text_draw_ex(
		ui::font(),
		text.zstr_tcopy(),
		{ area.x + ui::pxf(12.0f), area.y + ui::pxf(10.0f) },
		(float)ui::tpx(ui::TYPE_BODY),
		0.0f,
		color
	);
}