module yun::findbar;

import raylib6::rl;
import std::math;
import yun::card;
import yun::editor;
import yun::find;
import yun::lsp;
import yun::text;
import yun::theme;
import yun::ui;

fn void draw_field(RLFont font, Rect field, String text, bool active, RLCamera2D* camera)
{
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = (float)ui::px(4);
	style.padding_y = (float)ui::px(3);
	ui::text_field_draw(
		font,
		field,
		{
			.text = text,
			.placeholder = "",
			.caret = text.len,
			.scroll = 0.0f,
			.active = active,
		},
		(float)ui::tpx(15),
		ui::control_state_from({ .focused = active }),
		style,
		camera
	);
}

fn void draw_chip(RLFont font, Rect chip, String label, bool toggled)
{
	ui::ChipStyle style = ui::chip_style();
	style.padding_x = 0.0f;
	ui::chip_draw(font, chip, label, (float)ui::tpx(13), ui::control_state_from({ .toggled = toggled }), style);
}

fn void FindBar.draw_matches(
	&self,
	Rect card_rect,
	PieceTable* table,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	lsp::InlayHint[] hints,
	float bottom_reserve = 0.0f,
	FoldSet* folds = null
)
{
	if (!self.open || self.total == 0) return;
	Rect text = editor::text_rect(card_rect, metrics, table.line_count(), bottom_reserve);
	editor::draw_matches(
		table,
		text,
		scroll_y,
		scroll_x,
		metrics,
		camera,
		self.starts.entries[0:self.starts.len()],
		(usz)self.total,
		self.query_view().len,
		(usz)self.current,
		hints,
		theme::current().editor_match,
		theme::current().editor_match_current,
		folds
	);
}

fn void FindBar.draw(&self, Rect card_rect, EditorMetrics metrics, RLFont font, RLCamera2D camera)
{
	if (!self.open) return;
	if (self.vim_search) return;

	Rect bar                 = self.bar_rect(card_rect, metrics);
	ui::PanelStyle bar_style = ui::panel_style();
	bar_style.radius = 0.0f;
	ui::panel_header_draw(font, bar, "", (float)ui::tpx(13), bar_style);

	float x      = bar.x + (float)ui::px(PADDING);
	float y      = bar.y + (float)ui::px(PADDING) - (float)ui::px(2);
	float height = (float)ui::px(ROW_HEIGHT);

	Rect query_field = { .x = x, .y = y, .width = (float)ui::px(150), .height = height };
	draw_field(font, query_field, self.query_view(), self.field == find::FindField.QUERY, &camera);
	x += query_field.width + (float)ui::px(6);

	Rect replace_field = { .x = x, .y = y, .width = (float)ui::px(150), .height = height };
	draw_field(font, replace_field, self.replace_view(), self.field == find::FindField.REPLACE, &camera);
	x += replace_field.width + (float)ui::px(8);

	Rect word_chip = { .x = x, .y = y, .width = (float)ui::px(52), .height = height };
	draw_chip(font, word_chip, "Word", self.whole_word);
	x += word_chip.width + (float)ui::px(4);

	Rect case_chip = { .x = x, .y = y, .width = (float)ui::px(44), .height = height };
	draw_chip(font, case_chip, "Case", self.case_sensitive);
	x += case_chip.width + (float)ui::px(8);

	@pool()
	{
		String count = self.total > 0
			? string::format(tmem, "%d/%d%s", self.current + 1, self.total, self.capped ? "+" : "")
			: "0/0";
		ui::text_draw_ex(
			font,
			(ZString)count.ptr,
			{ x, y + (float)ui::px(4) },
			(float)ui::tpx(14),
			0.0f,
			theme::current().panel_dim
		);
	};
}