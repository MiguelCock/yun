module yun::editor @test;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::card;

fn void test_effective_rect_and_marker()
{
	FileCard card = { .rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f }, .open = true };
	assert(card.effective_rect().height == 160.0f);
	assert(card.minimize_marker_hit({ 230.0f, 10.0f }, 1.0f, true));

	card.open = false;
	assert(card.effective_rect().height > card::CARD_TITLE_HEIGHT);
	assert(!card.contains({ 50.0f, 100.0f }));
	assert(card.contains({ 50.0f, 10.0f }));
}

fn void test_min_card_size()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	assert(min_card_width(metrics) == 704.0f);
	assert(min_card_height(metrics) == 526.0f);
}

fn void test_resize_handle_at()
{
	RLCamera2D camera = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	FileCard card     = { .rect = { .x = 0.0f, .y = 0.0f, .width = 200.0f, .height = 100.0f }, .open = true };
	assert(card.resize_handle_at({ 0.0f, 0.0f }, camera) == 0);
	assert(card.resize_handle_at({ 200.0f, 50.0f }, camera) == 3);
	assert(card.resize_handle_at({ 100.0f, 100.0f }, camera) == 5);
	assert(card.resize_handle_at({ 100.0f, 50.0f }, camera) == -1);
	assert(card.resize_handle_at({ 300.0f, 300.0f }, camera) == -1);

	card.open = false;
	assert(card.resize_handle_at({ 0.0f, 0.0f }, camera) == -1);
}

fn void test_resize_from()
{
	FileCard card = { .rect = { .x = 100.0f, .y = 100.0f, .width = 400.0f, .height = 300.0f }, .open = true };
	float min_w   = 200.0f;
	float min_h   = 150.0f;

	card.resize_from(3, { 50.0f, 0.0f }, min_w, min_h);
	assert(card.rect.x == 100.0f && card.rect.width == 450.0f);

	card.resize_from(7, { 50.0f, 0.0f }, min_w, min_h);
	assert(card.rect.x == 150.0f && card.rect.width == 400.0f);

	card.resize_from(5, { 0.0f, 50.0f }, min_w, min_h);
	assert(card.rect.y == 100.0f && card.rect.height == 350.0f);

	card.resize_from(1, { 0.0f, 50.0f }, min_w, min_h);
	assert(card.rect.y == 150.0f && card.rect.height == 300.0f);

	card.resize_from(7, { 10000.0f, 0.0f }, min_w, min_h);
	assert(card.rect.width == min_w);
}

fn void test_title_markers()
{
	FileCard card = { .rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f }, .open = true };
	assert(!card.preview_marker_hit({ 175.0f, 10.0f }, 1.0f, true));
	card.path = (Path)"note.md";
	assert(card.preview_marker_hit({ 175.0f, 10.0f }, 1.0f, true));
	assert(card.maximize_marker_hit({ 200.0f, 10.0f }, 1.0f, true));
	assert(card.minimize_marker_hit({ 225.0f, 10.0f }, 1.0f, true));
	assert(!card.maximize_marker_hit({ 225.0f, 10.0f }, 1.0f, true));
	assert(!card.minimize_marker_hit({ 200.0f, 10.0f }, 1.0f, true));
	assert(!card.preview_marker_hit({ 100.0f, 10.0f }, 1.0f, true));
}

fn void test_region_at()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	RLCamera2D camera     = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	FileCard card         = { .rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f }, .open = true };
	assert(region_at(&card, { 175.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
	card.path = (Path)"note.md";

	assert(region_at(&card, { 100.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
	assert(region_at(&card, { 100.0f, 80.0f }, metrics, camera, true) == CardRegion.BODY);
	assert(region_at(&card, { 230.0f, 10.0f }, metrics, camera, true) == CardRegion.MINIMIZE);
	assert(region_at(&card, { 205.0f, 10.0f }, metrics, camera, true) == CardRegion.MAXIMIZE);
	assert(region_at(&card, { 175.0f, 10.0f }, metrics, camera, true) == CardRegion.PREVIEW);
	assert(region_at(&card, { 5.0f, 5.0f }, metrics, camera, true) == CardRegion.HANDLE);
	assert(region_at(&card, { 400.0f, 400.0f }, metrics, camera, true) == CardRegion.NONE);

	card.open = false;
	assert(region_at(&card, { 100.0f, 120.0f }, metrics, camera, true) == CardRegion.NONE);
	assert(region_at(&card, { 100.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
}

fn void test_region_at_hides_unfit_title_buttons()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	RLCamera2D camera     = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	FileCard card = {
		.rect = { .x = 0.0f, .y = 0.0f, .width = 80.0f, .height = 160.0f },
		.open = true,
		.path = (Path)"note.md",
	};
	assert(region_at(&card, { 9.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
	assert(region_at(&card, { 38.0f, 10.0f }, metrics, camera, true) == CardRegion.MAXIMIZE);
	assert(region_at(&card, { 67.0f, 10.0f }, metrics, camera, true) == CardRegion.MINIMIZE);
	card.path = (Path)"main.c3";
	assert(region_at(&card, { 38.0f, 10.0f }, metrics, camera, true) == CardRegion.MAXIMIZE);
	assert(region_at(&card, { 9.0f, 10.0f }, metrics, camera, true) == CardRegion.TITLE);
}

fn void test_title_button_rects()
{
	FileCard card = { .rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f }, .open = true };
	Rect preview  = card.title_button_rect(0, 1.0f);
	Rect maximize = card.title_button_rect(1, 1.0f);
	Rect minimize = card.title_button_rect(2, 1.0f);
	assert(preview.x == 156.0f);
	assert(maximize.x == 185.0f);
	assert(minimize.x == 214.0f);
	assert(minimize.x + minimize.width == 240.0f);
	assert(preview.x + preview.width < maximize.x);
	assert(maximize.x + maximize.width < minimize.x);
}

fn void test_region_at_disables_hidden_title_buttons()
{
	EditorMetrics metrics = { .char_width = 8.0f, .line_height = 16.0f, .padding_x = 8.0f, .padding_y = 6.0f };
	RLCamera2D camera     = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
	FileCard card = {
		.rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f },
		.open = true,
		.path = (Path)"note.md",
	};
	assert(region_at(&card, { 175.0f, 10.0f }, metrics, camera, true) == CardRegion.PREVIEW);
	assert(region_at(&card, { 175.0f, 10.0f }, metrics, camera, false) == CardRegion.TITLE);
	assert(region_at(&card, { 205.0f, 10.0f }, metrics, camera, true) == CardRegion.MAXIMIZE);
	assert(region_at(&card, { 205.0f, 10.0f }, metrics, camera, false) == CardRegion.TITLE);
	assert(region_at(&card, { 230.0f, 10.0f }, metrics, camera, true) == CardRegion.MINIMIZE);
	assert(region_at(&card, { 230.0f, 10.0f }, metrics, camera, false) == CardRegion.TITLE);
}