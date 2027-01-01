module yun::connections;

import std::math::geometry;
import raylib6::rl;
import std::core::mem::alloc;
import yun::connection_details;
import yun::project;
import yun::symbols;
import yun::ui;

fn ui::ScrollList scroll_list_for(Rect panel, int count, int scroll)
{
	float scale  = ui::scale();
	float list_y = panel.y + HEADER_HEIGHT * scale;
	float list_h = panel.height - HEADER_HEIGHT * scale;
	float list_w = LIST_WIDTH * scale;
	return {
		.bounds = { .x = panel.x + 2.0f, .y = list_y, .width = list_w - 4.0f, .height = list_h },
		.row_height = ROW_HEIGHT * scale,
		.row_count = count,
		.scroll = scroll,
	};
}

fn ui::ScrollList Connections.list_scroll(&self)
{
	return scroll_list_for(self.content_panel_rect(), (int)self.rows.len(), self.scroll);
}

fn int Connections.visible_rows(&self)
{
	ui::ScrollList list = self.list_scroll();
	int rows            = list.visible_rows();
	return rows > 0 ? rows : 1;
}

fn void Connections.clamp_scroll(&self)
{
	ui::ScrollList list = self.list_scroll();
	list.clamp();
	self.scroll = list.scroll;
}

fn void Connections.reveal_selected(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.rows.len()) return;
	ui::ScrollList list = self.list_scroll();
	list.ensure_visible(self.selected);
	self.scroll = list.scroll;
}

fn int Connections.row_at(&self, RLVector2 mouse)
{
	if (!ui::interaction_point_in_clip(mouse)) return -1;
	ui::ScrollList list = self.list_scroll();
	return list.row_at(mouse);
}

fn bool Connections.selected_valid(&self)
{
	return self.selected >= 0 && self.selected < (int)self.rows.len() && self.rows.get(
		(sz)self.selected
	).kind == ConnectionRowKind.MODULE;
}

fn usz Connections.member_buffer_length(&self, project::Project* project)
{
	usz length = 0;
	if (!self.selected_valid()) return 0;
	ConnectionRow row = self.rows.get((sz)self.selected);
	for (sz i = 0; i < row.members.len(); i++)
	{
		ConnectionMember member = row.members.get(i);
		int card                = project.find_card(member.path);
		if (card >= 0 && project.cards[card].buffer) length += project.cards[card].buffer.length();
	}
	return length;
}

fn float Connections.detail_available_height(&self)
{
	float scale       = ui::scale();
	Rect panel        = self.content_panel_rect();
	Rect body         = ui::panel_body_rect(panel, HEADER_HEIGHT * scale);
	float detail_top  = body.y + (float)ui::px(8);
	float detail_h    = panel.y + panel.height - detail_top - (float)ui::px(8);
	float card_bottom = (detail_top - 4.0f) + (detail_h + 8.0f);
	float content_top = detail_top + (float)ui::px(4) + (float)ui::px(44);
	return card_bottom - content_top - (float)ui::px(8);
}

fn float Connections.detail_content_height(&self, float scale)
{
	float height = 0.0f;
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (!symbol.module_fallback) height += DETAIL_ROW * scale;
		height += (float)symbol.usages.len() * USAGE_ROW * scale;
	}
	return height;
}

fn float Connections.detail_row_top(&self, int row_index, float scale)
{
	if (row_index <= 0) return 0.0f;
	float y       = 0.0f;
	int row_count = 0;
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (!symbol.module_fallback) y += DETAIL_ROW * scale;
		for (sz u = 0; u < symbol.usages.len(); u++)
		{
			if (row_count == row_index) return y;
			y += USAGE_ROW * scale;
			row_count++;
		}
	}
	return y;
}

fn void Connections.clamp_detail_scroll(&self)
{
	float scale     = ui::scale();
	float available = self.detail_available_height();
	float content   = self.detail_content_height(scale);
	float unit      = USAGE_ROW * scale;
	float max       = available > 0.0f && content > available && unit > 0.0f ? (content - available) / unit : 0.0f;
	if (self.detail_scroll < 0.0f) self.detail_scroll = 0.0f;
	if (self.detail_scroll > max) self.detail_scroll = max;
}

fn void Connections.reveal_detail_selected(&self)
{
	if (self.detail_selected < 0 || self.detail_selected >= (int)self.detail_rows.len()) return;
	float scale     = ui::scale();
	float available = self.detail_available_height();
	if (available <= 0.0f)
	{
		self.detail_scroll = 0.0f;
		return;
	}
	float unit     = USAGE_ROW * scale;
	float top      = self.detail_row_top(self.detail_selected, scale);
	float bottom   = top + unit;
	float view_top = self.detail_scroll * unit;
	if (top < view_top)
	{
		self.detail_scroll = unit > 0.0f ? top / unit : 0.0f;
	}
	else if (bottom > view_top + available)
	{
		self.detail_scroll = unit > 0.0f ? (bottom - available) / unit : 0.0f;
	}
	self.clamp_detail_scroll();
}

fn int Connections.detail_visible_rows(&self)
{
	float scale     = ui::scale();
	float available = self.detail_available_height();
	float unit      = USAGE_ROW * scale;
	if (available <= 0.0f || unit <= 0.0f) return 1;
	int rows = (int)(available / unit);
	return rows > 0 ? rows : 1;
}

fn void Connections.rebuild_detail_rows(&self)
{
	self.detail_rows.clear();
	for (sz s = 0; s < self.details.symbols.len(); s++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(s);
		for (sz u = 0; u < symbol.usages.len(); u++)
		{
			connection_details::DetailUsage usage = symbol.usages.get(u);
			String path                           = usage.source_path.len > 0
				? usage.source_path
				: (symbol.has_target ? symbol.target_path : "");
			self.detail_rows.push(
				{
					.symbol_index = s,
					.usage_index = u,
					.path = path,
					.line = usage.line,
					.column = usage.column,
				}
			);
		}
	}
	if (self.detail_selected >= (int)self.detail_rows.len()) self.detail_selected = (int)self.detail_rows.len() - 1;
	if (self.detail_selected < 0 && self.focus_level == ConnectionFocusLevel.DETAIL && self.detail_rows.len() > 0)
	{
		self.detail_selected = 0;
	}
}

fn void Connections.ensure_details(&self, project::Project* project, symbols::Symbols* symbols)
{
	if (!self.open || !self.selected_valid())
	{
		if (self.detail_row != -1)
		{
			self.details.clear(self.allocator);
			self.detail_rows.clear();
			self.hits.clear();
			self.detail_row = -1;
			self.detail_selected = -1;
			self.detail_hover = -1;
			self.detail_scroll = 0.0f;
		}
		return;
	}
	usz length = self.member_buffer_length(project);
	if (!self.detail_dirty && self.detail_row == self.selected && self.detail_length == length
		&& self.detail_received == symbols.received
		&& self.detail_symbols_revision == symbols.revision) return;
	symbols.ensure_index(project);
	self.details.clear(self.allocator);
	self.detail_rows.clear();
	self.hits.clear();
	self.detail_row = self.selected;
	self.detail_hover = -1;
	self.detail_dirty = false;
	self.detail_length = length;
	self.detail_received = symbols.received;
	self.detail_symbols_revision = symbols.revision;
	ConnectionRow row = self.rows.get((sz)self.selected);
	for (sz i = 0; i < row.members.len(); i++)
	{
		ConnectionMember member             = row.members.get(i);
		connection_details::Details* cached = self.cached_member_details(project, symbols, member);
		if (cached) self.details.merge_from(self.allocator, cached);
	}
	self.rebuild_detail_rows();
	self.clamp_detail_scroll();
}

fn ConnectionTarget Connections.target_for_selected(&self, project::Project* project, symbols::Symbols* symbols)
{
	ConnectionTarget result = { .valid = false };
	if (!self.open || !self.selected_valid()) return result;
	self.ensure_details(project, symbols);
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (symbol.usages.len() == 0) continue;
		connection_details::DetailUsage usage = symbol.usages.get(0);
		result.valid = true;
		result.path = usage.source_path.len > 0 ? usage.source_path : symbol.target_path;
		result.line = usage.line;
		result.column = usage.column;
		return result;
	}
	ConnectionRow row = self.rows.get((sz)self.selected);
	if (row.members.len() == 0) return result;
	ConnectionMember member = row.members.get(0);
	result.valid = true;
	result.path = member.path;
	result.line = member.line;
	result.column = member.column;
	return result;
}

fn ConnectionTarget Connections.detail_target_for_row(&self, int row_index)
{
	ConnectionTarget result = { .valid = false };
	if (row_index < 0 || row_index >= (int)self.detail_rows.len()) return result;
	ConnectionDetailRow row = self.detail_rows.get((sz)row_index);
	if (row.path.len == 0) return result;
	result.valid = true;
	result.path = row.path;
	result.line = row.line;
	result.column = row.column;
	return result;
}

fn ConnectionTarget Connections.enter_detail_list(&self, project::Project* project, symbols::Symbols* symbols)
{
	ConnectionTarget result = { .valid = false };
	self.ensure_details(project, symbols);
	if (self.detail_rows.len() == 0)
	{
		result = self.target_for_selected(project, symbols);
		if (result.valid) self.focused = false;
		return result;
	}
	self.focus_level = ConnectionFocusLevel.DETAIL;
	if (self.detail_selected < 0 || self.detail_selected >= (int)self.detail_rows.len())
	{
		self.detail_selected = 0;
	}
	self.reveal_detail_selected();
	return result;
}

fn void Connections.select_row(&self, int row, bool reveal, project::Project* project, symbols::Symbols* symbols)
{
	if (row < 0 || row >= (int)self.rows.len()) return;
	if (self.rows.get((sz)row).kind != ConnectionRowKind.MODULE) return;
	if (self.selected != row)
	{
		self.selected = row;
		self.detail_dirty = true;
		self.detail_selected = -1;
		self.detail_hover = -1;
		self.detail_scroll = 0.0f;
	}
	self.focus_level = ConnectionFocusLevel.MODULES;
	self.ensure_details(project, symbols);
	if (reveal) self.reveal_selected();
}

fn void Connections.move_selection(&self, int delta, project::Project* project, symbols::Symbols* symbols)
{
	if (self.rows.len() == 0) return;
	int rows      = (int)self.rows.len();
	int direction = delta >= 0 ? 1 : -1;
	int remaining = delta >= 0 ? delta : -delta;
	int current   = self.selected;
	if (current < 0 || current >= rows) current = direction > 0 ? -1 : rows;
	int found = -1;
	for (int n = 0; n < remaining; n++)
	{
		int next = current;
		bool got = false;
		for (int tries = 0; tries < rows; tries++)
		{
			next += direction;
			if (next < 0) next = rows - 1;
			if (next >= rows) next = 0;
			if (self.rows.get((sz)next).kind == ConnectionRowKind.MODULE)
			{
				got = true;
				break;
			}
		}
		if (!got) break;
		current = next;
		found = current;
	}
	if (found >= 0) self.select_row(found, true, project, symbols);
}

fn void Connections.move_detail_selection(&self, int delta)
{
	int count = (int)self.detail_rows.len();
	if (count == 0)
	{
		self.detail_selected = -1;
		return;
	}
	int current = self.detail_selected;
	if (current < 0 || current >= count) current = delta >= 0 ? 0 : count - 1;
	int next = current + delta;
	if (next < 0) next = 0;
	if (next >= count) next = count - 1;
	self.detail_selected = next;
	self.reveal_detail_selected();
}