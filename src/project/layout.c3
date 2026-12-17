module yun::project;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::core::mem::alloc;
import std::math;
import yun::card;
import yun::editor;
import yun::skin;
import yun::ui;

fn float Project.layout_card_height(&self, int index, float open_height)
{
	if (self.cards[index].open) return open_height;
	return ui::pxf(skin::closed_height());
}

fn void Project.place_cards_grid(&self, List{int}* cards, float base_x, float base_y, float cw, float ch, float cg)
{
	int count = (int)cards.len();
	int cols  = count < CLUSTER_COLUMNS ? (count < 1 ? 1 : count) : CLUSTER_COLUMNS;
	float y   = base_y;
	for (int start = 0; start < count; start += cols)
	{
		int end     = math::min(start + cols, count);
		float row_h = 0.0f;
		for (int k = start; k < end; k++)
		{
			row_h = math::max(row_h, self.layout_card_height((*cards)[k], ch));
		}
		for (int k = start; k < end; k++)
		{
			int col = k - start;
			self.cards[(*cards)[k]].rect = {
				.x = base_x + (float)col * (cw + cg),
				.y = y,
				.width = cw,
				.height = ch,
			};
		}
		y += row_h + cg;
	}
}

fn void Project.place_cards_block(&self, List{int}* cards, float base_x, float base_y, float cw, float ch, float cg)
{
	if (self.card_layout == CardLayout.GRID)
	{
		self.place_cards_grid(cards, base_x, base_y, cw, ch, cg);
		return;
	}
	int count = (int)cards.len();
	int per   = math::min(count, STACK_CARDS);
	if (per < 1) return;
	float step_y  = ui::pxf(card::CARD_TITLE_HEIGHT) + ui::pxf(STACK_GAP);
	float step_x  = self.card_layout == CardLayout.FAN ? ui::pxf(STACK_FAN_X)
		: self.card_layout == CardLayout.DECK ? ui::pxf(STACK_DIAGONAL_X)
		: 0.0f;
	float stack_w = cw + (float)(per - 1) * step_x;
	for (int k = 0; k < count; k++)
	{
		int stack = k / per;
		int pos   = k % per;
		self.cards[(*cards)[k]].rect = {
			.x = base_x + (float)stack * (stack_w + cg) + (float)pos * step_x,
			.y = base_y + (float)pos * step_y,
			.width = cw,
			.height = ch,
		};
	}
}

fn void Project.set_card_layout(&self, CardLayout layout)
{
	if ((int)layout < (int)CardLayout.GRID || (int)layout > (int)CardLayout.FAN) return;
	if (self.card_layout == layout) return;
	self.card_layout = layout;
	(void)self.layout_idle();
}

fn RLVector2 Project.card_block_size(&self, List{int}* cards, float cw, float ch, float cg)
{
	int count = (int)cards.len();
	if (count == 0) return { 0.0f, 0.0f };
	if (self.card_layout == CardLayout.GRID)
	{
		int cols = count < CLUSTER_COLUMNS ? count : CLUSTER_COLUMNS;
		float y  = 0.0f;
		int row  = 0;
		for (int start = 0; start < count; start += cols)
		{
			int end     = math::min(start + cols, count);
			float row_h = 0.0f;
			for (int k = start; k < end; k++)
			{
				row_h = math::max(row_h, self.layout_card_height((*cards)[k], ch));
			}
			if (row > 0) y += cg;
			y += row_h;
			row++;
		}
		return { (float)cols * (cw + cg) - cg, y };
	}
	int per       = math::min(count, STACK_CARDS);
	int stacks    = (count + per - 1) / per;
	float step_y  = ui::pxf(card::CARD_TITLE_HEIGHT) + ui::pxf(STACK_GAP);
	float step_x  = self.card_layout == CardLayout.FAN ? ui::pxf(STACK_FAN_X)
		: self.card_layout == CardLayout.DECK ? ui::pxf(STACK_DIAGONAL_X)
		: 0.0f;
	float stack_w = cw + (float)(per - 1) * step_x;
	float block_h = 0.0f;
	for (int stack = 0; stack < stacks; stack++)
	{
		int start     = stack * per;
		int end       = math::min(start + per, count);
		float stack_h = 0.0f;
		for (int k = start; k < end; k++)
		{
			int pos = k - start;
			stack_h = math::max(stack_h, (float)pos * step_y + self.layout_card_height((*cards)[k], ch));
		}
		block_h = math::max(block_h, stack_h);
	}
	return { (float)stacks * (stack_w + cg) - cg, block_h };
}

fn RLVector2 Project.flow_pack(&self, List{RLVector2}* items, float gap, float target_w, RLVector2[] positions)
{
	RLVector2 cursor = { 0.0f, 0.0f };
	float row_h      = 0.0f;
	float max_x      = 0.0f;
	for (sz i = 0; i < items.len(); i++)
	{
		RLVector2 it = (*items)[i];
		if (cursor[0] > 0.0f && cursor[0] + it[0] > target_w)
		{
			cursor[0] = 0.0f;
			cursor[1] += row_h + gap;
			row_h = 0.0f;
		}
		if ((usz)i < positions.len) positions[(usz)i] = cursor;
		cursor[0] += it[0] + gap;
		row_h = math::max(row_h, it[1]);
		max_x = math::max(max_x, cursor[0] - gap);
	}
	return { max_x, cursor[1] + row_h };
}

fn RLVector2 Project.chip_size(&self)
{
	return { ui::pxf(CLUSTER_COLLAPSED_WIDTH), ui::pxf(CLUSTER_COLLAPSED_BODY) };
}

fn RLVector2 Project.visual_size(&self, int index, RLVector2[] full_sizes)
{
	if (self.folders[index].collapsed) return self.chip_size();
	return full_sizes[(usz)index];
}

fn RLVector2 Project.measure_level(
	&self,
	int index,
	List{int}[]* cards_by,
	List{int}[]* children_by,
	RLVector2[] full_sizes,
	float cw,
	float ch,
	float cg,
	float gap
)
{
	if (full_sizes[(usz)index][0] > 0.0f) return full_sizes[(usz)index];

	List{int} folder_cards = (*cards_by)[(usz)(index + 1)];
	List{int} folder_kids  = (*children_by)[(usz)index];
	RLVector2 chip         = self.chip_size();
	if (folder_cards.len() == 0 && folder_kids.len() == 0)
	{
		full_sizes[(usz)index] = chip;
		return chip;
	}

	for (sz i = 0; i < folder_kids.len(); i++)
	{
		self.measure_level(folder_kids[i], cards_by, children_by, full_sizes, cw, ch, cg, gap);
	}
	List{RLVector2} items;
	items.init(tmem);
	for (sz i = 0; i < folder_kids.len(); i++) items.push(self.visual_size(folder_kids[i], full_sizes));
	if (folder_cards.len() > 0) items.push(self.card_block_size(&folder_cards, cw, ch, cg));

	RLVector2[] positions = alloc::new_array(tmem, RLVector2, items.len());
	float area            = 0.0f;
	for (sz i = 0; i < items.len(); i++) area += items[i][0] * items[i][1];
	RLVector2 content = self.flow_pack(&items, gap, math::sqrt(area), positions);
	items.free();

	float pad   = ui::pxf(CLUSTER_PADDING);
	float title = ui::pxf(CLUSTER_TITLE_HEIGHT);
	RLVector2 size = {
		.x = math::max(chip[0], content[0] + pad * 2.0f),
		.y = math::max(chip[1], title + content[1] + pad * 2.0f),
	};
	full_sizes[(usz)index] = size;
	return size;
}

fn void Project.place_level(
	&self,
	int index,
	RLVector2 origin,
	List{int}[]* cards_by,
	List{int}[]* children_by,
	RLVector2[] full_sizes
)
{
	RLVector2 body_size = self.chip_size();
	self.folders[index].body = {
		.x = origin[0],
		.y = origin[1],
		.width = body_size[0],
		.height = body_size[1],
	};
	float pad           = ui::pxf(CLUSTER_PADDING);
	float title         = ui::pxf(CLUSTER_TITLE_HEIGHT);
	RLVector2 card_size = editor::default_card_size(self.card_metrics);
	float cw            = card_size[0];
	float ch            = card_size[1];
	float cg            = ui::pxf((float)CARD_GAP);
	float gap           = ui::pxf(CLUSTER_GAP);

	float content_x = origin[0] + pad;
	float content_y = origin[1] + title + pad;

	List{int} folder_cards = (*cards_by)[(usz)(index + 1)];
	List{int} folder_kids  = (*children_by)[(usz)index];

	List{RLVector2} items;
	items.init(tmem);
	for (sz i = 0; i < folder_kids.len(); i++) items.push(self.visual_size(folder_kids[i], full_sizes));
	if (folder_cards.len() > 0) items.push(self.card_block_size(&folder_cards, cw, ch, cg));

	RLVector2[] positions = alloc::new_array(tmem, RLVector2, (usz)(items.len() == 0 ? 1 : items.len()));
	float area            = 0.0f;
	for (sz i = 0; i < items.len(); i++) area += items[i][0] * items[i][1];
	self.flow_pack(&items, gap, math::sqrt(area), positions);
	items.free();

	for (sz i = 0; i < folder_kids.len(); i++)
	{
		RLVector2 p = positions[i];
		self.place_level(folder_kids[i], { content_x + p[0], content_y + p[1] }, cards_by, children_by, full_sizes);
	}
	if (folder_cards.len() > 0)
	{
		RLVector2 p = positions[folder_kids.len()];
		self.place_cards_block(&folder_cards, content_x + p[0], content_y + p[1], cw, ch, cg);
	}

	if (folder_cards.len() == 0 && folder_kids.len() == 0)
	{
		self.folders[index].bounds = { .x = origin[0], .y = origin[1], .width = body_size[0], .height = body_size[1] };
		self.folders[index].bounds_valid = true;
	}
	else
	{
		self.folders[index].bounds_valid = false;
	}
}

fn void Project.layout(&self)
{
	int nf              = (int)self.folders.len();
	RLVector2 card_size = editor::default_card_size(self.card_metrics);
	float cw            = card_size[0];
	float ch            = card_size[1];
	float cg            = ui::pxf((float)CARD_GAP);
	float gap           = ui::pxf(CLUSTER_GAP);

	@pool()
	{
		List{int}[] cards_by = alloc::new_array(tmem, List{int}, (usz)(nf + 1));
		for (usz i = 0; i < cards_by.len; i++) cards_by[i].init(tmem);
		for (sz i = 0; i < self.cards.len(); i++) cards_by[(usz)(self.cards[i].folder + 1)].push((int)i);
		for (int i = 0; i < nf; i++) self.folders[i].card_count = (int)cards_by[(usz)(i + 1)].len();
		for (int i = nf - 1; i >= 0; i--)
		{
			int parent = self.folders[i].parent;
			if (parent >= 0 && parent < nf) self.folders[parent].card_count += self.folders[i].card_count;
		}

		List{int}[] children_by = { };
		if (nf > 0)
		{
			children_by = alloc::new_array(tmem, List{int}, (usz)nf);
			for (usz i = 0; i < children_by.len; i++) children_by[i].init(tmem);
			for (sz i = 0; i < self.folders.len(); i++)
			{
				int p = self.folders[i].parent;
				if (p >= 0 && p < nf) children_by[(usz)p].push((int)i);
			}
		}

		List{int} root_cards = cards_by[0];
		List{int} tops;
		tops.init(tmem);
		for (sz i = 0; i < self.folders.len(); i++)
		{
			if (self.folders[i].parent == ROOT_FOLDER) tops.push((int)i);
		}

		RLVector2[] full_sizes = alloc::new_array(tmem, RLVector2, (usz)(nf == 0 ? 1 : nf));
		for (int i = 0; i < nf; i++)
		{
			self.measure_level(i, &cards_by, &children_by, full_sizes, cw, ch, cg, gap);
		}

		List{RLVector2} items;
		items.init(tmem);
		for (sz i = 0; i < tops.len(); i++) items.push(self.visual_size(tops[i], full_sizes));
		if (root_cards.len() > 0) items.push(self.card_block_size(&root_cards, cw, ch, cg));

		if (items.len() > 0)
		{
			RLVector2[] positions = alloc::new_array(tmem, RLVector2, (usz)items.len());
			float area            = 0.0f;
			for (sz i = 0; i < items.len(); i++) area += items[i][0] * items[i][1];
			self.flow_pack(&items, gap, math::sqrt(area), positions);

			for (sz i = 0; i < tops.len(); i++)
			{
				self.place_level(tops[i], positions[i], &cards_by, &children_by, full_sizes);
			}
			if (root_cards.len() > 0)
			{
				RLVector2 p = positions[tops.len()];
				self.place_cards_block(&root_cards, p[0], p[1], cw, ch, cg);
			}
		}
	};
	self.invalidate_bounds();
	self.ensure_folder_bounds();
}

fn void Project.rebuild_all_folder_bounds(&self)
{
	int nf = (int)self.folders.len();
	if (nf == 0) return;
	@pool()
	{
		bool[] found  = alloc::new_array(tmem, bool, nf);
		float[] min_x = alloc::new_array(tmem, float, nf);
		float[] min_y = alloc::new_array(tmem, float, nf);
		float[] max_x = alloc::new_array(tmem, float, nf);
		float[] max_y = alloc::new_array(tmem, float, nf);
		for (sz i = 0; i < self.cards.len(); i++)
		{
			int folder = self.cards[i].folder;
			if (folder < 0 || folder >= nf) continue;
			Rect r   = self.cards[i].effective_rect();
			float x  = r.x;
			float y  = r.y;
			float x1 = r.x + r.width;
			float y1 = r.y + r.height;
			if (!found[folder])
			{
				min_x[folder] = x;
				min_y[folder] = y;
				max_x[folder] = x1;
				max_y[folder] = y1;
				found[folder] = true;
			}
			else
			{
				min_x[folder] = math::min(min_x[folder], x);
				min_y[folder] = math::min(min_y[folder], y);
				max_x[folder] = math::max(max_x[folder], x1);
				max_y[folder] = math::max(max_y[folder], y1);
			}
		}
		float pad   = ui::pxf(CLUSTER_PADDING);
		float title = ui::pxf(CLUSTER_TITLE_HEIGHT);
		for (int i = nf - 1; i >= 0; i--)
		{
			Rect full;
			if (found[i])
			{
				full = {
					.x = min_x[i] - pad,
					.y = min_y[i] - pad - title,
					.width = (max_x[i] - min_x[i]) + pad * 2.0f,
					.height = (max_y[i] - min_y[i]) + pad * 2.0f + title,
				};
				self.folders[i].bounds = full;
			}
			else
			{
				full = self.folders[i].bounds;
			}
			self.folders[i].bounds_valid = true;
			Rect visual = full;
			if (self.folders[i].collapsed)
			{
				Rect body = self.folders[i].body;
				if (body.width > 0.0f && body.height > 0.0f)
				{
					visual = body;
				}
				else
				{
					visual = {
						.x = full.x,
						.y = full.y,
						.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH),
						.height = ui::pxf(CLUSTER_COLLAPSED_BODY),
					};
				}
			}
			int parent = self.folders[i].parent;
			if (parent < 0 || parent >= nf) continue;
			float x  = visual.x;
			float y  = visual.y;
			float x1 = visual.x + visual.width;
			float y1 = visual.y + visual.height;
			if (!found[parent])
			{
				min_x[parent] = x;
				min_y[parent] = y;
				max_x[parent] = x1;
				max_y[parent] = y1;
				found[parent] = true;
			}
			else
			{
				min_x[parent] = math::min(min_x[parent], x);
				min_y[parent] = math::min(min_y[parent], y);
				max_x[parent] = math::max(max_x[parent], x1);
				max_y[parent] = math::max(max_y[parent], y1);
			}
		}
	};
}

fn void Project.ensure_folder_bounds(&self)
{
	bool dirty = false;
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if (self.folders[i].bounds_valid) continue;
		dirty = true;
		break;
	}
	if (!dirty) return;
	self.rebuild_all_folder_bounds();
}

fn void Project.place_unrestored(&self)
{
	RLVector2 card_size = editor::default_card_size(self.card_metrics);
	@pool()
	{
		HashMap{int, int} counts;
		counts.init(tmem);
		for (sz i = 0; i < self.cards.len(); i++)
		{
			FileCard* card = &self.cards[i];
			if (card.restored) continue;
			Rect anchor = { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
			if (card.folder >= 0) anchor = self.cluster_visual_bounds(card.folder);
			int slot       = 0;
			int*? existing = counts.get_ref(card.folder);
			if (try v = existing) slot = *v;
			counts.set(card.folder, slot + 1);
			int col = slot % CLUSTER_COLUMNS;
			int row = slot / CLUSTER_COLUMNS;
			card.rect = {
				.x = anchor.x + ui::pxf(CLUSTER_PADDING) + (float)col * (card_size[0] + ui::pxf((float)CARD_GAP)),
				.y = anchor.y + anchor.height + ui::pxf(
					(float)CARD_GAP
				) + (float)row * (card_size[1] + ui::pxf((float)CARD_GAP)),
				.width = card_size[0],
				.height = card_size[1],
			};
			card.restored = true;
		}
		counts.free();
	};
	self.invalidate_bounds();
}

fn void Project.scale_geometry(&self, float factor)
{
	if (factor == 1.0f) return;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		self.cards[i].rect.x *= factor;
		self.cards[i].rect.y *= factor;
		self.cards[i].rect.width *= factor;
		self.cards[i].rect.height *= factor;
	}
	for (sz i = 0; i < self.folders.len(); i++)
	{
		self.folders[i].bounds.x *= factor;
		self.folders[i].bounds.y *= factor;
		self.folders[i].bounds.width *= factor;
		self.folders[i].bounds.height *= factor;
		self.folders[i].body.x *= factor;
		self.folders[i].body.y *= factor;
		self.folders[i].body.width *= factor;
		self.folders[i].body.height *= factor;
		self.folders[i].bounds_valid = false;
	}
	self.grid_dirty = true;
	self.content_bounds_valid = false;
}

fn bool Project.layout_idle(&self)
{
	if (self.focus_card >= 0 || self.editing || self.grabbing || self.drag_card || self.drag_cluster || self.resizing
		|| self.selecting)
	{
		return false;
	}
	self.layout();
	return true;
}

fn bool Project.layout_conflict(&self, int index)
{
	Rect area   = self.cluster_bounds(index);
	String root = (String)self.folders[index].path;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (!self.card_visible((int)i)) continue;
		if (path_is_inside(root, (String)self.cards[i].path)) continue;
		if (rect_intersects(area, self.cards[i].effective_rect())) return true;
	}
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if ((int)i == index) continue;
		String path = (String)self.folders[i].path;
		if (path_is_inside(root, path) || path_is_inside(path, root)) continue;
		if (!self.cluster_visible((int)i)) continue;
		if (rect_intersects(area, self.cluster_visual_bounds((int)i))) return true;
	}
	return false;
}

fn void Project.toggle_collapse(&self, int index)
{
	if (index < 0 || index >= (int)self.folders.len()) return;
	if (!self.folders[index].collapsed)
	{
		Rect full = self.cluster_bounds(index);
		self.folders[index].body.x = full.x;
		self.folders[index].body.y = full.y;
	}
	if (self.folders[index].body.width <= 0.0f)
	{
		self.folders[index].body.width = ui::pxf(CLUSTER_COLLAPSED_WIDTH);
		self.folders[index].body.height = ui::pxf(CLUSTER_COLLAPSED_BODY);
	}
	bool expanding = self.folders[index].collapsed;
	self.folders[index].collapsed = !self.folders[index].collapsed;
	if (self.bounds_batch_depth > 0)
	{
		self.bounds_batch_pending = true;
	}
	else
	{
		if (expanding)
		{
			String folder_path = (String)self.folders[index].path;
			for (sz i = 0; i < self.folders.len(); i++)
			{
				if (path_is_inside(folder_path, (String)self.folders[i].path)) self.folders[i].bounds_valid = false;
			}
		}
		else
		{
			self.folders[index].bounds_valid = false;
		}
		int parent = self.folders[index].parent;
		while (parent >= 0 && parent < (int)self.folders.len())
		{
			self.folders[parent].bounds_valid = false;
			parent = self.folders[parent].parent;
		}
	}
	self.grid_dirty = true;
	self.content_bounds_valid = false;
	if (expanding && self.layout_conflict(index)) self.layout();
}

fn void Project.move_cluster(&self, int index, RLVector2 delta)
{
	bool grid_clean = !self.grid_dirty;
	String root     = (String)self.folders[index].path;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (!path_is_inside(root, (String)self.cards[i].path)) continue;
		Rect old_rect = self.cards[i].rect;
		self.cards[i].move_by(delta);
		if (grid_clean && self.card_visible((int)i))
		{
			self.grid.update_rect(old_rect, self.cards[i].rect, (int)i);
		}
	}
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if (path_is_inside(root, (String)self.folders[i].path))
		{
			self.folders[i].bounds.x += delta[0];
			self.folders[i].bounds.y += delta[1];
			self.folders[i].body.x += delta[0];
			self.folders[i].body.y += delta[1];
		}
	}
	int parent = self.folders[index].parent;
	while (parent >= 0 && parent < (int)self.folders.len())
	{
		self.folders[parent].bounds_valid = false;
		parent = self.folders[parent].parent;
	}
	self.content_bounds_valid = false;
}