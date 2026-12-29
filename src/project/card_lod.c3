module yun::project;

enum CardLodMode : int
{
	DETAIL,
	TITLE,
	SIMPLE,
}

fn CardLodMode card_lod_mode(bool focused, bool selected, bool hovered, float on_screen_width)
{
	if (!focused && on_screen_width < CARD_LOD_MIN_PX) return CardLodMode.SIMPLE;
	if (!focused && on_screen_width < CARD_DETAIL_MIN_PX && !selected && !hovered) return CardLodMode.TITLE;
	return CardLodMode.DETAIL;
}

fn CardLodMode Project.card_lod_at(&self, int index, float zoom)
{
	if (index < 0 || index >= (int)self.cards.len()) return CardLodMode.DETAIL;
	bool stack        = self.card_layout != CardLayout.GRID;
	bool focus_live   = self.editing || self.focus_card >= 0;
	bool is_focused   = index == self.focused && (!stack || focus_live);
	bool is_selected  = self.is_card_selected(index);
	bool is_hovered   = index == self.hover_card;
	float on_screen_w = self.cards[index].rect.width * zoom;
	return card_lod_mode(is_focused, is_selected, is_hovered, on_screen_w);
}