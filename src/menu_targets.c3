module yun::menu;

import std::math;
import yun::card;
import yun::ui;

fn void menu_register_targets(Menu* menu, Rect panel)
{
	ui::interaction_unregister_target_prefix("menu.row.");
	ui::interaction_unregister_target_prefix("menu.swatch.");
	ui::interaction_register_target(ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 999), "menu", panel);
	ui::interaction_register_panel_rows(
		(uint)ui::InteractionLayer.POPUP,
		1000,
		"menu.row.",
		panel,
		2.0f,
		(float)ui::px(MENU_PADDING_Y),
		(float)ui::px(MENU_ROW_HEIGHT),
		0,
		menu.rows()
	);
	if (!menu.color_row) return;
	for (int i = 0; i < (int)card::ColorTag.COUNT; i++)
	{
		ui::interaction_register_target_indexed(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 1500u + (uint)i),
			"menu.swatch.",
			i,
			menu.swatch_rect(i)
		);
	}
}