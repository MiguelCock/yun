module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import std::math::geometry;
import yun::card;

fn int Project.focus(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return self.focused;
	self.focused = index;
	self.selected = index;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = false;
	self.cards[index].selection_anchor = self.cards[index].cursor;
	return index;
}

fn FileCard* Project.focused_card(&self)
{
	if (self.has_explicit_empty_selection() && !self.editing && self.focus_card < 0) return null;
	if (self.focused < 0 || self.focused >= (int)self.cards.len()) return null;
	return &self.cards[self.focused];
}

fn bool Project.focused_preview_active(&self)
{
	if (self.focused < 0 || self.focused >= (int)self.cards.len()) return false;
	return self.cards[self.focused].preview;
}

fn int Project.focus_preserve_source_selection(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return self.focused;
	self.focused = index;
	self.selected = index;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = false;
	return index;
}

fn int Project.next_visible_card(&self, int from, int dir)
{
	int count = (int)self.cards.len();
	if (count == 0) return -1;
	int step    = dir >= 0 ? 1 : -1;
	int current = from;
	for (int i = 0; i < count; i++)
	{
		current += step;
		if (current < 0) current = count - 1;
		if (current >= count) current = 0;
		if (self.card_visible(current)) return current;
	}
	return -1;
}

fn FileCard* Project.selected_card(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.cards.len()) return null;
	return &self.cards[self.selected];
}

fn bool Project.has_explicit_empty_selection(&self)
{
	return self.selection_cleared && self.selected < 0 && self.selected_cluster < 0 && self.selection_group.len() == 0;
}

fn void Project.clear_focused_for_empty_selection(&self)
{
	if (self.editing || self.focus_card >= 0) return;
	self.focused = -1;
}

fn void Project.select_card(&self, int index)
{
	self.selected = index;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = index < 0;
	if (index < 0) self.clear_focused_for_empty_selection();
}

fn void Project.select_folder(&self, int index)
{
	self.selected = -1;
	self.selected_cluster = index;
	self.selection_group.clear();
	self.selection_cleared = false;
}

fn void Project.clear_selection(&self)
{
	self.selected = -1;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = false;
}

fn void Project.clear_selection_explicit(&self)
{
	self.selected = -1;
	self.selected_cluster = -1;
	self.selection_group.clear();
	self.selection_cleared = true;
	self.clear_focused_for_empty_selection();
}

fn void Project.selection_clear_group(&self)
{
	self.selection_group.clear();
}

fn int Project.selection_count(&self)
{
	int count = 0;
	if (self.selected >= 0 && self.selected < (int)self.cards.len()) count++;
	for (sz i = 0; i < self.selection_group.len(); i++)
	{
		int index = self.selection_group[i];
		if (index < 0 || index >= (int)self.cards.len()) continue;
		if (index == self.selected) continue;
		count++;
	}
	return count;
}

fn bool Project.is_card_selected(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return false;
	if (self.selected == index && self.selected_cluster < 0) return true;
	for (sz i = 0; i < self.selection_group.len(); i++)
	{
		if (self.selection_group[i] == index) return true;
	}
	return false;
}

fn void Project.selection_remove_value(&self, int index)
{
	for (sz i = 0; i < self.selection_group.len(); i++)
	{
		if (self.selection_group[i] == index)
		{
			self.selection_group.remove_at(i);
			return;
		}
	}
}

fn void Project.selection_add(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	self.selection_cleared = false;
	if (self.selected < 0 || self.selected >= (int)self.cards.len() || self.selected_cluster >= 0)
	{
		self.selected = index;
		self.selected_cluster = -1;
		self.selection_group.clear();
		return;
	}
	self.selected_cluster = -1;
	if (self.selected == index) return;
	sz pos = 0;
	while (pos < self.selection_group.len() && self.selection_group[pos] < index) pos++;
	if (pos < self.selection_group.len() && self.selection_group[pos] == index) return;
	self.selection_group.insert_at(pos, index);
}

fn void Project.selection_toggle(&self, int index)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	self.selection_cleared = false;
	if (!self.is_card_selected(index))
	{
		if (self.selected < 0 || self.selected >= (int)self.cards.len() || self.selected_cluster >= 0)
		{
			self.select_card(index);
			return;
		}
		self.selection_add(index);
		return;
	}
	if (index != self.selected || self.selected_cluster >= 0)
	{
		self.selection_remove_value(index);
		return;
	}
	self.selected_cluster = -1;
	if (self.selection_group.len() > 0)
	{
		self.selected = self.selection_group[0];
		self.selection_group.remove_at(0);
	}
	else
	{
		self.selected = -1;
		self.selection_cleared = true;
		self.clear_focused_for_empty_selection();
	}
}

fn void Project.selection_retain_valid(&self)
{
	for (sz i = self.selection_group.len(); i > 0; i--)
	{
		int index = self.selection_group[i - 1];
		if (index < 0 || index >= (int)self.cards.len() || index == self.selected)
		{
			self.selection_group.remove_at(i - 1);
		}
	}
	for (sz i = 1; i < self.selection_group.len(); i++)
	{
		int value = self.selection_group[i];
		sz j      = i;
		while (j > 0 && self.selection_group[j - 1] > value)
		{
			self.selection_group[j] = self.selection_group[j - 1];
			j--;
		}
		self.selection_group[j] = value;
	}
	for (sz i = self.selection_group.len(); i > 1; i--)
	{
		if (self.selection_group[i - 1] == self.selection_group[i - 2]) self.selection_group.remove_at(i - 1);
	}
}

fn void Project.selection_after_remove(&self, int index)
{
	if (self.has_explicit_empty_selection()) return;
	for (sz i = 0; i < self.selection_group.len();)
	{
		int current = self.selection_group[i];
		if (current == index)
		{
			self.selection_group.remove_at(i);
			continue;
		}
		if (current > index) self.selection_group[i] = current - 1;
		i++;
	}
	if (self.selected == index)
	{
		if (self.selection_group.len() > 0)
		{
			self.selected = self.selection_group[0];
			self.selection_group.remove_at(0);
		}
		else
		{
			self.selected = -1;
		}
	}
	else if (self.selected > index)
	{
		self.selected--;
	}
	self.selection_cleared = false;
}

fn int Project.select_cards_in_rect(&self, Rect box)
{
	self.selection_group.clear();
	self.selected = -1;
	self.selected_cluster = -1;
	int found = 0;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		int index = (int)i;
		if (!self.card_visible(index)) continue;
		if (!rect_intersects(self.cards[i].effective_rect(), box)) continue;
		if (found == 0)
		{
			self.selected = index;
		}
		else
		{
			self.selection_group.push(index);
		}
		found++;
	}
	self.selection_cleared = found == 0;
	if (found == 0) self.clear_focused_for_empty_selection();
	return found;
}

fn void Project.select_nav_item(&self, NavItem item)
{
	if (item.folder)
	{
		self.select_folder(item.index);
	}
	else
	{
		self.select_card(item.index);
	}
}

fn bool Project.is_selected_item(&self, NavItem item)
{
	if (item.folder) return self.selected_cluster == item.index;
	return self.selected_cluster < 0 && self.selected == item.index;
}

fn Rect Project.nav_item_rect(&self, NavItem item)
{
	if (item.folder) return self.cluster_visual_bounds(item.index);
	return self.cards[item.index].effective_rect();
}

fn RLVector2 rect_center(Rect r)
{
	return r.center();
}

fn RLVector2 Project.nav_item_center(&self, NavItem item)
{
	return rect_center(self.nav_item_rect(item));
}

fn void Project.nav_items(&self, List{NavItem}* out)
{
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (self.cards[i].folder != self.current_folder) continue;
		if (!self.card_visible((int)i)) continue;
		out.push({ .folder = false, .index = (int)i });
	}
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if (self.folders[i].parent != self.current_folder) continue;
		if (!self.cluster_visible((int)i)) continue;
		out.push({ .folder = true, .index = (int)i });
	}
}

fn Rect Project.selected_item_rect(&self)
{
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
	{
		return self.cluster_visual_bounds(self.selected_cluster);
	}
	FileCard* card = self.selected_card();
	if (card) return card.effective_rect();
	return { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
}

fn Rect Project.selection_bounds(&self)
{
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len())
	{
		return self.cluster_visual_bounds(self.selected_cluster);
	}
	bool found  = false;
	Rect bounds = { };
	for (sz i = 0; i < self.cards.len(); i++)
	{
		if (!self.is_card_selected((int)i)) continue;
		Rect r = self.cards[i].effective_rect();
		if (r.width <= 0.0f || r.height <= 0.0f) continue;
		if (!found)
		{
			bounds = r;
			found = true;
			continue;
		}
		float x1 = math::max(bounds.x + bounds.width, r.x + r.width);
		float y1 = math::max(bounds.y + bounds.height, r.y + r.height);
		bounds.x = math::min(bounds.x, r.x);
		bounds.y = math::min(bounds.y, r.y);
		bounds.width = x1 - bounds.x;
		bounds.height = y1 - bounds.y;
	}
	return bounds;
}

fn void Project.ensure_selection(&self)
{
	if (self.current_folder != ROOT_FOLDER)
	{
		if (self.current_folder < 0 || self.current_folder >= (int)self.folders.len() || !self.cluster_visible(
			self.current_folder
		))
		{
			self.current_folder = ROOT_FOLDER;
		}
	}
	if (self.has_explicit_empty_selection())
	{
		self.clear_focused_for_empty_selection();
		return;
	}
	self.selection_cleared = false;
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len() && self.cluster_visible(
		self.selected_cluster
	))
	{
		self.selection_clear_group();
		return;
	}
	self.selection_retain_valid();
	for (sz i = self.selection_group.len(); i > 0; i--)
	{
		int index = self.selection_group[i - 1];
		if (index < 0 || index >= (int)self.cards.len() || !self.card_visible(index))
		{
			self.selection_group.remove_at(i - 1);
		}
	}
	if (self.selected < 0 || self.selected >= (int)self.cards.len() || !self.card_visible(self.selected))
	{
		self.selected = -1;
		if (self.selection_group.len() > 0)
		{
			self.selected = self.selection_group[0];
			self.selection_group.remove_at(0);
			self.selected_cluster = -1;
			return;
		}
	}
	if (self.selected >= 0 && self.selected < (int)self.cards.len())
	{
		self.selected_cluster = -1;
		return;
	}
	if (self.focused >= 0 && self.focused < (int)self.cards.len() && self.card_visible(self.focused))
	{
		self.current_folder = self.cards[self.focused].folder;
		self.select_card(self.focused);
		return;
	}
	@pool()
	{
		List{NavItem} items;
		items.init(tmem);
		self.nav_items(&items);
		if (items.len() > 0)
		{
			self.select_nav_item(items[0]);
		}
		else
		{
			self.clear_selection();
		}
	};
}