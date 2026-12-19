module yun::project;

import libc;
import raylib6::rl;
import std::collections::list;
import std::io::file;
import std::io::path;
import std::math;
import yun::card;
import yun::editor;
import yun::highlight;
import yun::lsp;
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

fn String? Project.copy_into_root(&self, String abs)
{
	@pool()
	{
		String name    = collision_name(tmem, file_stem(abs), file_ext(abs), 0);
		Path? appended = self.root.append(self.allocator, name);
		if (catch err = appended) return COPY_FAILED~;
		Path dest = appended;

		int index = 1;
		while (path::exists(dest))
		{
			String alt = collision_name(tmem, file_stem(abs), file_ext(abs), index);
			Path? next = self.root.append(self.allocator, alt);
			if (catch err = next)
			{
				((String)dest).free(self.allocator);
				return COPY_FAILED~;
			}
			((String)dest).free(self.allocator);
			dest = next;
			index++;
		}

		char[]? data = file::load(tmem, abs);
		if (catch err = data)
		{
			((String)dest).free(self.allocator);
			return COPY_FAILED~;
		}
		if (catch err = file::save(dest, data))
		{
			((String)dest).free(self.allocator);
			return COPY_FAILED~;
		}
		return (String)dest;
	};
}

fn String? Project.external_copy(&self, String abs)
{
	@pool()
	{
		Path? base = self.root.append(tmem, ".yun");
		if (catch err = base) return COPY_FAILED~;
		Path? dir = base.append(tmem, "external");
		if (catch err = dir) return COPY_FAILED~;
		if (catch err = path::mkdir(dir, recursive: true)) return COPY_FAILED~;

		String name    = rl::get_file_name((ZString)abs.ptr).str_view();
		Path? appended = dir.append(self.allocator, name);
		if (catch err = appended) return COPY_FAILED~;
		Path dest = appended;

		int index = 1;
		while (path::exists(dest))
		{
			String alt = string::format(tmem, "%d_%s", index, name);
			Path? next = dir.append(self.allocator, alt);
			if (catch err = next)
			{
				((String)dest).free(self.allocator);
				return COPY_FAILED~;
			}
			((String)dest).free(self.allocator);
			dest = next;
			index++;
		}

		char[]? data = file::load(tmem, abs);
		if (catch err = data)
		{
			((String)dest).free(self.allocator);
			return COPY_FAILED~;
		}
		if (catch err = file::save((String)dest, data))
		{
			((String)dest).free(self.allocator);
			return COPY_FAILED~;
		}
		return (String)dest;
	};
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

fn int Project.create_file(&self, int folder_index, String name, RLVector2 world_pos)
{
	if (!is_valid_name(name)) return -1;
	String dir = self.folder_path(folder_index);
	@pool()
	{
		String candidate = collision_name(tmem, file_stem(name), file_ext(name), 0);
		Path? appended   = ((Path)dir).append(self.allocator, candidate);
		if (catch err = appended) return -1;
		Path dest = appended;

		int index = 1;
		while (path::exists(dest))
		{
			String alt = collision_name(tmem, file_stem(name), file_ext(name), index);
			Path? next = ((Path)dir).append(self.allocator, alt);
			if (catch err = next)
			{
				((String)dest).free(self.allocator);
				return -1;
			}
			((String)dest).free(self.allocator);
			dest = next;
			index++;
		}

		File? created = file::open(dest, "w");
		if (catch err = created)
		{
			((String)dest).free(self.allocator);
			return -1;
		}
		(void)created.close();

		self.focused = self.append_card((String)dest, world_pos);
		((String)dest).free(self.allocator);
		self.select_card(self.focused);
		return self.focused;
	};
}

fn int Project.create_folder_on_disk(&self, int parent_index, String name, RLVector2 world_pos)
{
	if (!is_valid_name(name)) return -1;
	String dir = self.folder_path(parent_index);

	Path? appended = ((Path)dir).append(self.allocator, name);
	if (catch err = appended) return -1;
	Path dest = appended;
	if (path::exists(dest))
	{
		((String)dest).free(self.allocator);
		return -1;
	}
	if (catch err = path::mkdir(dest, recursive: false))
	{
		((String)dest).free(self.allocator);
		return -1;
	}

	int index = self.add_folder((String)dest, parent_index);
	((String)dest).free(self.allocator);
	self.folders[index].bounds = {
		.x = world_pos[0],
		.y = world_pos[1],
		.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH),
		.height = ui::pxf(CLUSTER_COLLAPSED_BODY),
	};
	self.folders[index].body = self.folders[index].bounds;
	self.invalidate_folder_bounds(parent_index);
	return index;
}

fn void Project.remove_card(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	FileCard* card = &self.cards[index];
	int folder     = card.folder;
	self.adjust_folder_card_count(folder, -1);
	editor::destroy_buffer(card, self.allocator);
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

fn void Project.refresh_card_path_state(&self, FileCard* card, String old_path)
{
	lsp::lsp_did_close(old_path);
	if (card.highlight)
	{
		highlight::destroy(card.highlight, self.allocator);
		card.highlight = null;
	}
	bool new_markdown = markdown::is_markdown_path((String)card.path);
	if ((!new_markdown || !card.buffer) && card.view)
	{
		markdown::view_destroy(card.view, self.allocator);
		card.view = null;
	}
	if (card.buffer)
	{
		card.highlight = highlight::create(self.allocator, card.buffer, (String)card.path);
		if (new_markdown)
		{
			if (!card.view)
			{
				card.view = markdown::view_create(self.allocator);
			}
			else
			{
				markdown::view_mark_dirty(card.view);
			}
		}
		lsp::lsp_did_open((String)card.path, card.buffer);
	}
}

fn bool Project.rename_card(&self, int index, String new_name)
{
	if (index < 0 || index >= (int)self.cards.len()) return false;
	if (!is_valid_name(new_name)) return false;

	FileCard* card = &self.cards[index];
	String dir     = rl::get_prev_directory_path((ZString)((String)card.path).ptr).str_view().copy(self.allocator);
	defer dir.free(self.allocator);

	Path? appended = ((Path)dir).append(self.allocator, new_name);
	if (catch err = appended) return false;
	Path dest = appended;
	defer ((String)dest).free(self.allocator);
	if (path::exists(dest)) return false;

	bool renamed = false;
	@pool()
	{
		renamed = libc::rename(((String)card.path).zstr_tcopy(), ((String)dest).zstr_tcopy()) == 0;
	};
	if (!renamed) return false;

	String old_path = (String)card.path;
	String old_name = card.name;
	int old_folder  = card.folder;
	card.path = (Path)((String)dest).copy(self.allocator);
	card.name = new_name.copy(self.allocator);
	int new_folder = self.folder_for((String)card.path);
	if (old_folder != new_folder)
	{
		self.adjust_folder_card_count(old_folder, -1);
		self.adjust_folder_card_count(new_folder, 1);
	}
	card.folder = new_folder;
	self.cards_revision++;
	self.invalidate_folder_bounds(old_folder);
	if (new_folder != old_folder) self.invalidate_folder_bounds(new_folder);
	self.refresh_card_path_state(card, old_path);
	old_path.free(self.allocator);
	old_name.free(self.allocator);
	editor::stamp_file(card);
	return true;
}

fn int Project.duplicate_card(&self, int index, RLVector2 world_pos)
{
	if (index < 0 || index >= (int)self.cards.len()) return -1;

	String src = (String)self.cards[index].path;
	String dir = rl::get_prev_directory_path((ZString)src.ptr).str_view().copy(self.allocator);
	defer dir.free(self.allocator);
	String stem = file_stem(src).copy(self.allocator);
	defer stem.free(self.allocator);
	String ext = file_ext(src).copy(self.allocator);
	defer ext.free(self.allocator);

	String name    = collision_name(self.allocator, stem, ext, 0);
	Path? appended = ((Path)dir).append(self.allocator, name);
	name.free(self.allocator);
	if (catch err = appended) return -1;
	Path dest = appended;

	int counter = 1;
	while (path::exists(dest))
	{
		String alt = collision_name(self.allocator, stem, ext, counter);
		Path? next = ((Path)dir).append(self.allocator, alt);
		alt.free(self.allocator);
		if (catch err = next)
		{
			((String)dest).free(self.allocator);
			return -1;
		}
		((String)dest).free(self.allocator);
		dest = next;
		counter++;
	}

	char[]? data = file::load(self.allocator, src);
	if (catch err = data)
	{
		((String)dest).free(self.allocator);
		return -1;
	}
	defer alloc::free(self.allocator, data.ptr);
	if (catch err = file::save(dest, data))
	{
		((String)dest).free(self.allocator);
		return -1;
	}

	RLVector2 offset = { world_pos[0] + 24.0f, world_pos[1] + 24.0f };
	int result       = self.append_card((String)dest, offset);
	((String)dest).free(self.allocator);
	return result;
}

fn bool Project.delete_card_file(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return false;
	Path path = self.cards[index].path;
	if (catch err = path::delete(path)) return false;
	self.remove_card(index);
	return true;
}

fn bool Project.move_card_to_path(&self, int card_index, int folder_index, String dest_path)
{
	if (card_index < 0 || card_index >= (int)self.cards.len()) return false;
	if (folder_index != ROOT_FOLDER && (folder_index < 0 || folder_index >= (int)self.folders.len())) return false;
	if (path::exists((Path)dest_path)) return false;
	String from = (String)self.cards[card_index].path;
	if (libc::rename((ZString)from.ptr, (ZString)dest_path.ptr) != 0)
	{
		char[]? data = file::load(self.allocator, from);
		if (catch err = data) return false;
		defer alloc::free(self.allocator, data.ptr);
		if (catch err = file::save(dest_path, data))
		{
			if (catch cleanup_err = path::delete((Path)dest_path))
			{
			}
			return false;
		}
		if (catch err = file::delete(from))
		{
			if (catch cleanup_err = path::delete((Path)dest_path))
			{
			}
			return false;
		}
	}

	String old_path = (String)self.cards[card_index].path;
	String old_name = self.cards[card_index].name;
	int old_folder  = self.cards[card_index].folder;
	int new_folder  = folder_index;
	if (old_folder != new_folder)
	{
		self.adjust_folder_card_count(old_folder, -1);
		self.adjust_folder_card_count(new_folder, 1);
	}
	self.cards[card_index].path = (Path)dest_path.copy(self.allocator);
	self.cards[card_index].name = rl::get_file_name((ZString)dest_path.ptr).str_view().copy(self.allocator);
	self.cards[card_index].folder = new_folder;
	self.cards_revision++;
	self.invalidate_folder_bounds(old_folder);
	if (new_folder != old_folder) self.invalidate_folder_bounds(new_folder);
	self.refresh_card_path_state(&self.cards[card_index], old_path);
	old_path.free(self.allocator);
	old_name.free(self.allocator);
	editor::stamp_file(&self.cards[card_index]);
	return true;
}

fn bool Project.move_card_to_folder(&self, int card_index, int folder_index)
{
	if (card_index < 0 || card_index >= (int)self.cards.len()) return false;
	if (folder_index != ROOT_FOLDER && (folder_index < 0 || folder_index >= (int)self.folders.len())) return false;
	String from = (String)self.cards[card_index].path;
	String dir  = folder_index < 0
		? path_trim_trailing_separators((String)self.root)
		: (String)self.folders[folder_index].path;

	String name    = collision_name(self.allocator, file_stem(from), file_ext(from), 0);
	Path? appended = ((Path)dir).append(self.allocator, name);
	name.free(self.allocator);
	if (catch err = appended) return false;
	Path dest       = appended;
	String dest_str = (String)dest;

	int index = 1;
	while (path::exists(dest))
	{
		String alt = collision_name(self.allocator, file_stem(from), file_ext(from), index);
		Path? next = ((Path)dir).append(self.allocator, alt);
		alt.free(self.allocator);
		if (catch err = next)
		{
			dest_str.free(self.allocator);
			return false;
		}
		dest_str.free(self.allocator);
		dest = next;
		dest_str = (String)dest;
		index++;
	}

	bool moved = self.move_card_to_path(card_index, folder_index, dest_str);
	dest_str.free(self.allocator);
	return moved;
}

fn bool Project.move_selection_to_folder(&self, int folder_index)
{
	if (folder_index != ROOT_FOLDER && (folder_index < 0 || folder_index >= (int)self.folders.len())) return false;
	String dir = folder_index < 0
		? path_trim_trailing_separators((String)self.root)
		: (String)self.folders[folder_index].path;
	if (!path::is_dir((Path)dir)) return false;
	bool ok = false;
	@pool()
	{
		List{int} selected;
		selected.init(tmem);
		for (sz i = 0; i < self.cards.len(); i++)
		{
			if (self.is_card_selected((int)i)) selected.push((int)i);
		}
		if (selected.len() == 0) return false;

		List{int} move_indices;
		List{int} old_folders;
		List{String} old_paths;
		List{String} planned;
		List{String} destinations;
		move_indices.init(tmem);
		old_folders.init(tmem);
		old_paths.init(tmem);
		planned.init(tmem);
		destinations.init(tmem);
		for (sz i = 0; i < selected.len(); i++)
		{
			int index      = selected[i];
			FileCard* card = &self.cards[index];
			if (card.folder == folder_index) continue;
			if (!path::is_file(card.path)) return false;
			String from   = (String)card.path;
			String dest   = "";
			int collision = 0;
			bool found    = false;
			while (collision < 1000000)
			{
				String candidate = collision_name(tmem, file_stem(from), file_ext(from), collision);
				Path? appended   = ((Path)dir).append(tmem, candidate);
				if (catch err = appended) return false;
				String path   = (String)appended;
				bool conflict = path::exists((Path)path);
				if (!conflict)
				{
					for (sz p = 0; p < planned.len(); p++)
					{
						if (planned[p].compare_to(path) == 0)
						{
							conflict = true;
							break;
						}
					}
				}
				if (!conflict)
				{
					dest = path;
					found = true;
					break;
				}
				collision++;
			}
			if (!found) return false;
			planned.push(dest);
			move_indices.push(index);
			old_folders.push(card.folder);
			old_paths.push(((String)card.path).copy(tmem));
			destinations.push(dest);
		}
		if (move_indices.len() > 0)
		{
			int moved = 0;
			for (sz i = 0; i < move_indices.len(); i++)
			{
				if (!self.move_card_to_path(move_indices[i], folder_index, destinations[i])) break;
				moved++;
			}
			if (moved < (int)move_indices.len())
			{
				for (int j = moved - 1; j >= 0; j--)
				{
					(void)self.move_card_to_path(move_indices[(sz)j], old_folders[(sz)j], old_paths[(sz)j]);
				}
				return false;
			}
		}
		ok = true;
	};
	if (!ok) return false;
	if (folder_index >= 0 && self.folders[folder_index].collapsed) self.toggle_collapse(folder_index);
	return true;
}

fn void Project.toggle_preview(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	FileCard* card = &self.cards[index];
	if (!markdown::is_markdown_path((String)card.path)) return;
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