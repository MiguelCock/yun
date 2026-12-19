module yun::project;

import raylib6::rl;
import std::math;
import yun::card;

fn bool Project.camera_target_rect(&self, Rect* out)
{
	if (self.focus_card >= 0) return false;
	if (self.has_explicit_empty_selection()) return false;
	if (self.editing && self.focused >= 0 && self.focused < (int)self.cards.len())
	{
		Rect r = self.cards[self.focused].effective_rect();
		if (r.width > 0.0f && r.height > 0.0f)
		{
			*out = r;
			return true;
		}
	}
	if (self.selected_cluster >= 0 && self.selected_cluster < (int)self.folders.len() && self.cluster_visible(
		self.selected_cluster
	))
	{
		Rect r = self.cluster_visual_bounds(self.selected_cluster);
		if (r.width > 0.0f && r.height > 0.0f)
		{
			*out = r;
			return true;
		}
	}
	if (self.selected >= 0 && self.selected < (int)self.cards.len() && self.card_visible(self.selected))
	{
		Rect r = self.cards[self.selected].effective_rect();
		if (r.width > 0.0f && r.height > 0.0f)
		{
			*out = r;
			return true;
		}
	}
	if (self.focused >= 0 && self.focused < (int)self.cards.len() && self.card_visible(self.focused))
	{
		Rect r = self.cards[self.focused].effective_rect();
		if (r.width > 0.0f && r.height > 0.0f)
		{
			*out = r;
			return true;
		}
	}
	return false;
}

fn bool Project.camera_crosshair_target(&self, RLVector2 world, bool* out_folder, int* out_index)
{
	if (self.focus_card >= 0) return false;
	int card = self.hit_test(world);
	if (card >= 0)
	{
		*out_folder = false;
		*out_index = card;
		return true;
	}
	int folder = self.cluster_hit(world);
	if (folder >= 0 && folder < (int)self.folders.len() && self.cluster_visible(folder))
	{
		*out_folder = true;
		*out_index = folder;
		return true;
	}
	return false;
}