module yun::project;

import std::math;
import yun::card;
import yun::editor;

fn void Project.refresh_sleep(&self, Rect visible, float zoom)
{
	int awake         = 0;
	int asleep        = 0;
	int visible_cards = 0;
	int hidden_cards  = 0;
	int culled_cards  = 0;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		bool in_area  = rect_intersects(self.cards[i].rect, visible);
		bool in_scope = self.card_visible((int)i);
		if (in_area)
		{
			if (in_scope)
			{
				visible_cards++;
			}
			else
			{
				hidden_cards++;
			}
		}
		else
		{
			culled_cards++;
		}
		if (!self.sleep_editors)
		{
			self.cards[i].sleeping = false;
			awake++;
			continue;
		}
		bool is_focused = (int)i == self.focused || (int)i == self.focus_card;
		bool big_enough = self.cards[i].rect.width * zoom >= CARD_MIN_DRAW_PX;
		bool on_screen  = in_scope && self.cards[i].open && big_enough && in_area;
		bool wake       = is_focused || on_screen;
		self.cards[i].sleeping = !wake;
		if (wake)
		{
			if (self.cards[i].buffer_unloaded)
			{
				self.cards[i].buffer_unloaded = false;
				if (self.cards[i].open && !self.cards[i].missing)
				{
					editor::ensure_buffer(&self.cards[i], self.allocator);
				}
			}
			awake++;
		}
		else
		{
			if (self.cards[i].buffer && !self.cards[i].dirty && !is_focused)
			{
				if (editor::unload_buffer(&self.cards[i], self.allocator))
				{
					self.cards[i].buffer_unloaded = true;
				}
			}
			asleep++;
		}
	}
	self.awake_count = awake;
	self.asleep_count = asleep;
	self.stat_visible_cards = visible_cards;
	self.stat_hidden_cards = hidden_cards;
	self.stat_culled_cards = culled_cards;
}

fn void Project.poll_external(&self, double now)
{
	if (!self.external_reload) return;
	if (self.pending_reload >= 0) return;
	if (now - self.last_poll < self.poll_seconds) return;
	self.last_poll = now;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		FileCard* card = &self.cards[i];
		if (!card.buffer || card.missing || card.sleeping) continue;
		if (editor::file_changed(card))
		{
			self.pending_reload = (int)i;
			return;
		}
	}
}