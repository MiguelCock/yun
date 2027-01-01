module yun::project;

import libc;
import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math::geometry;
import yun::card;
import yun::editor;
import yun::markdown;
import yun::ui;

fn void Project.adjust_focus_after_remove(&self, int index)
{
	if (self.focus_card == index)
	{
		self.focus_card = -1;
		self.focus_saved_focused = -1;
		self.focus_saved_rect = { };
	}
	else if (self.focus_card > index)
	{
		self.focus_card--;
	}
	if (self.focus_saved_focused == index)
	{
		self.focus_saved_focused = -1;
	}
	else if (self.focus_saved_focused > index)
	{
		self.focus_saved_focused--;
	}
}

fn void Project.adjust_transient_after_remove(&self, int index)
{
	if (self.hover_card == index)
	{
		self.hover_card = -1;
	}
	else if (self.hover_card > index)
	{
		self.hover_card--;
	}
	if (self.pending_reload == index)
	{
		self.pending_reload = -1;
	}
	else if (self.pending_reload > index)
	{
		self.pending_reload--;
	}
	if (self.pending_close == index)
	{
		self.pending_close = -1;
	}
	else if (self.pending_close > index)
	{
		self.pending_close--;
	}
	if (self.resize_card == index)
	{
		self.resizing = false;
		self.resize_card = -1;
		self.resize_handle = -1;
	}
	else if (self.resize_card > index)
	{
		self.resize_card--;
	}
	for (sz i = 0; i < self.drag_group.len();)
	{
		int current = self.drag_group[i].index;
		if (current == index)
		{
			self.drag_group.remove_at(i);
			continue;
		}
		if (current > index) self.drag_group[i].index = current - 1;
		i++;
	}
	if (self.drag_index == index)
	{
		self.drag_card = false;
		self.drag_index = -1;
		self.drag_group.clear();
		self.drag_card_moved = false;
		self.drag_collapse_on_release = false;
	}
	else if (self.drag_index > index)
	{
		self.drag_index--;
	}
	if (self.drag_card && self.drag_group.len() == 0)
	{
		self.drag_card = false;
		self.drag_index = -1;
		self.drag_card_moved = false;
		self.drag_collapse_on_release = false;
	}
}

fn void Project.discard_ephemeral(&self, int keep)
{
	bool removed = false;
	for (sz i = self.cards.len(); i > 0; i--)
	{
		sz index = i - 1;
		if (!self.cards[index].ephemeral) continue;
		if ((int)index == keep) continue;
		FileCard card = self.cards[index];
		editor::destroy_buffer(&self.cards[index], self.allocator);
		editor::destroy_folds(&self.cards[index], self.allocator);
		@pool()
		{
			(void)libc::remove(((String)card.path).zstr_tcopy());
		};
		self.cards.remove_at(index);
		self.adjust_focus_after_remove((int)index);
		self.adjust_transient_after_remove((int)index);
		removed = true;
		if (((String)card.path).len) ((String)card.path).free(self.allocator);
		if (card.name.len) card.name.free(self.allocator);
		if (self.focused > (int)index)
		{
			self.focused--;
		}
		else if (self.focused == (int)index)
		{
			self.focused = -1;
			self.hover_card = -1;
		}
		self.selection_after_remove((int)index);
	}
	if (removed)
	{
		self.cards_revision++;
		self.order_revision++;
		self.request_bounds_invalidation();
	}
}

fn int Project.find_card(&self, String abs)
{
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (((String)self.cards[i].path).compare_to(abs) == 0) return (int)i;
	}
	return -1;
}

fn void Project.invalidate_folder_bounds(&self, int folder)
{
	if (self.bounds_batch_depth > 0)
	{
		self.bounds_batch_pending = true;
		self.grid_dirty = true;
		self.content_bounds_valid = false;
		return;
	}
	int current = folder;
	while (current >= 0 && current < (int)self.folders.len())
	{
		self.folders[current].bounds_valid = false;
		current = self.folders[current].parent;
	}
	self.grid_dirty = true;
	self.content_bounds_valid = false;
}

fn int Project.add_folder(&self, String folder_path, int parent)
{
	String normalized = path_trim_trailing_separators(folder_path);
	FolderCluster cluster = {
		.path = (Path)normalized.copy(self.allocator),
		.bounds = { .x = 0.0f, .y = 0.0f, .width = ui::pxf(320.0f), .height = ui::pxf(220.0f) },
		.body = {
			.x = 0.0f,
			.y = 0.0f,
			.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH),
			.height = ui::pxf(CLUSTER_COLLAPSED_BODY)
		},
		.collapsed = false,
		.parent = parent,
		.bounds_valid = false,
		.card_count = 0,
	};
	self.folders.push(cluster);
	int index = (int)(self.folders.len() - 1);
	self.folder_index.set((String)self.folders[index].path, index);
	return index;
}

fn void Project.ensure_grid(&self)
{
	if (!self.grid_dirty) return;
	self.grid.clear();
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (!self.card_visible((int)i)) continue;
		self.grid.insert(self.cards[i].rect, (int)i);
	}
	self.grid_dirty = false;
}

fn void Project.visible_cards(&self, Rect visible, List{int}* out)
{
	self.ensure_grid();
	self.grid.query_rect(visible, out);
	if (out.len() > 1) libc::qsort(out.entries, (usz)out.size, (usz)int::size, &int_compare);
}

fn void Project.invalidate_bounds_after_geometry(&self, int card_index, Rect old_rect)
{
	if (card_index < 0 || card_index >= (int)self.cards.len()) return;
	bool grid_clean = !self.grid_dirty;
	self.invalidate_folder_bounds(self.cards[card_index].folder);
	if (!grid_clean) return;
	if (self.card_visible(card_index))
	{
		self.grid.update_rect(old_rect, self.cards[card_index].rect, card_index);
	}
	self.grid_dirty = false;
}

fn void Project.set_editor_metrics(&self, EditorMetrics metrics)
{
	self.card_metrics = metrics;
}

fn RLVector2 Project.default_card_size(&self)
{
	return editor::default_card_size(self.card_metrics);
}

fn void Project.set_card_open(&self, int index, bool open)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	if (self.cards[index].open == open) return;
	self.cards[index].open = open;
	int folder = self.cards[index].folder;
	self.invalidate_folder_bounds(folder);
}

fn void Project.adjust_folder_card_count(&self, int folder, int delta)
{
	int current = folder;
	while (current >= 0 && current < (int)self.folders.len())
	{
		self.folders[current].card_count += delta;
		current = self.folders[current].parent;
	}
}

fn int Project.append_card(&self, String abs, RLVector2 world_pos)
{
	RLVector2 size = editor::default_card_size(self.card_metrics);
	FileCard card = {
		.path = (Path)abs.copy(self.allocator),
		.name = rl::get_file_name((ZString)abs.ptr)
		.str_view()
		.copy(
			self.allocator
		), .rect = {
			.x = world_pos[0] - size[0] / 2.0f,
			.y = world_pos[1] - size[1] / 2.0f,
			.width = size[0],
			.height = size[1],
		}, .open = true, .dirty = false, .folder = self.folder_for(abs), };
	self.cards.push(card);
	int index = (int)(self.cards.len() - 1);
	self.adjust_folder_card_count(card.folder, 1);
	self.cards_revision++;
	self.invalidate_folder_bounds(card.folder);
	return index;
}

fn int Project.add_card(&self, String abs, RLVector2 world_pos)
{
	int existing = self.find_card(abs);
	if (existing >= 0)
	{
		self.focused = existing;
		self.select_card(existing);
		return existing;
	}

	String final = abs;
	bool copied  = false;
	if (!path_is_inside((String)self.root, abs))
	{
		String? result = self.copy_into_root(abs);
		if (catch err = result) return -1;
		final = result;
		copied = true;
	}

	self.focused = self.append_card(final, world_pos);
	if (copied) final.free(self.allocator);
	self.select_card(self.focused);
	return self.focused;
}

fn int Project.add_folder_from_disk(&self, String dir, RLVector2 world_pos)
{
	String dir_view = path_trim_trailing_separators(dir);
	if (!path_is_inside((String)self.root, dir_view)) return -1;
	int parent = self.folder_for(dir_view);
	int index  = self.add_folder(dir_view, parent);
	self.folders[index].bounds = {
		.x = world_pos[0],
		.y = world_pos[1],
		.width = ui::pxf(320.0f),
		.height = ui::pxf(220.0f),
	};
	self.folders[index].body = {
		.x = world_pos[0],
		.y = world_pos[1],
		.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH),
		.height = ui::pxf(CLUSTER_COLLAPSED_BODY),
	};
	self.begin_bounds_batch();
	self.request_bounds_invalidation();

	float x             = world_pos[0] + ui::pxf(CLUSTER_PADDING);
	float y             = world_pos[1] + ui::pxf(CLUSTER_TITLE_HEIGHT) + ui::pxf(CLUSTER_PADDING);
	RLVector2 card_size = editor::default_card_size(self.card_metrics);
	int col             = 0;
	@pool()
	{
		PathList? entries = path::ls(tmem, (Path)dir_view, no_dirs: true, recursive: false, relative: false);
		if (catch err = entries)
		{
			self.end_bounds_batch();
			return index;
		}
		foreach (Path entry : entries)
		{
			self.add_card((String)entry, { x + card_size[0] / 2.0f, y + card_size[1] / 2.0f });
			x += card_size[0] + ui::pxf((float)CARD_GAP);
			col++;
			if (col >= CLUSTER_COLUMNS)
			{
				col = 0;
				x = world_pos[0] + ui::pxf(CLUSTER_PADDING);
				y += card_size[1] + ui::pxf((float)CARD_GAP);
			}
		}
	};
	self.end_bounds_batch();
	return index;
}

fn String Project.folder_path(&self, int folder_index)
{
	if (folder_index < 0 || folder_index >= (int)self.folders.len()) return (String)self.root;
	return (String)self.folders[folder_index].path;
}

fn void Project.remove_card(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	FileCard* card = &self.cards[index];
	int folder     = card.folder;
	self.adjust_folder_card_count(folder, -1);
	editor::destroy_buffer(card, self.allocator);
	editor::destroy_folds(card, self.allocator);
	((String)card.path).free(self.allocator);
	card.name.free(self.allocator);
	self.cards.remove_at(index);
	self.adjust_focus_after_remove(index);
	self.adjust_transient_after_remove(index);
	self.cards_revision++;
	if (self.focused == index)
	{
		self.focused = -1;
	}
	else if (self.focused > index)
	{
		self.focused--;
	}
	self.selection_after_remove(index);
	self.invalidate_folder_bounds(folder);
}

fn void Project.toggle_preview(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	FileCard* card = &self.cards[index];
	if (!markdown::is_markdown_path((String)card.path)) return;
	if (self.preview_click_index == index) self.preview_click_index = -1;
	card.preview = !card.preview;
	if (card.preview)
	{
		editor::ensure_buffer(card, self.allocator);
		card.preview_scroll = 0.0f;
	}
	else if (card.view)
	{
		markdown::view_destroy(card.view, self.allocator);
		card.view = null;
	}
}