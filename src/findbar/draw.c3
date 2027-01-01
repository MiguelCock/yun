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

fn void draw_field(RLFont font, Rect field, String text, bool active, ui::WidgetId widget, RLCamera2D* camera)
{
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = (float)ui::px(ui::SPACE_4);
	style.padding_y = (float)ui::px(ui::SPACE_2);
	ui::ControlState state;
	if (active)
	{
		state = ui::ControlState.FOCUSED;
	}
	else
	{
		bool hovered = ui::interaction_is_hovered(widget);
		state = ui::control_state_from(
			{
				.hovered = hovered,
				.pressed = hovered && ui::interaction_pointer_down(rl::RLMouseButton.LEFT),
			}
		);
	}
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
		ui::type_label(),
		state,
		style,
		camera
	);
}

fn void draw_chip(RLFont font, Rect chip, String label, bool toggled, ui::WidgetId widget)
{
	ui::ChipStyle style = ui::chip_style();
	style.padding_x = 0.0f;
	bool hovered = ui::interaction_is_hovered(widget);
	bool pressed = hovered && ui::interaction_pointer_down(rl::RLMouseButton.LEFT);
	ui::ControlState state = ui::control_state_from(
		{
			.hovered = hovered,
			.pressed = pressed,
			.toggled = toggled,
		}
	);
	ui::chip_draw(font, chip, label, ui::type_body(), state, style);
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
	ui::panel_header_draw(font, bar, "", ui::type_body(), bar_style);

	Rect query_field   = self.query_rect(card_rect, metrics);
	Rect replace_field = self.replace_rect(card_rect, metrics);
	Rect word_chip     = self.word_rect(card_rect, metrics);
	Rect case_chip     = self.case_rect(card_rect, metrics);
	float x            = case_chip.x + case_chip.width + (float)ui::px(8);
	float y            = query_field.y;
	draw_field(font, query_field, self.query_view(), self.field == find::FindField.QUERY, self.query_widget(), &camera);
	draw_field(
		font,
		replace_field,
		self.replace_view(),
		self.field == find::FindField.REPLACE,
		self.replace_widget(),
		&camera
	);
	draw_chip(font, word_chip, "Word", self.whole_word, self.word_widget());
	draw_chip(font, case_chip, "Case", self.case_sensitive, self.case_widget());

	@pool()
	{
		String count = self.total > 0
			? string::format(tmem, "%d/%d%s", self.current + 1, self.total, self.capped ? "+" : "")
			: "0/0";
		ui::text_draw_ex(
			font,
			(ZString)count.ptr,
			{ x, ui::text_center_y(query_field, ui::type_small()) },
			ui::type_small(),
			0.0f,
			theme::current().panel_dim
		);
	};
}