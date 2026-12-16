module yun::project @test;

fn void test_card_lod_mode_thresholds()
{
	assert(card_lod_mode(false, false, false, 0.0f) == CardLodMode.SIMPLE);
	assert(card_lod_mode(false, false, false, CARD_LOD_MIN_PX - 0.01f) == CardLodMode.SIMPLE);
	assert(card_lod_mode(false, false, false, CARD_LOD_MIN_PX) == CardLodMode.TITLE);
	assert(card_lod_mode(false, false, false, 100.0f) == CardLodMode.TITLE);
	assert(card_lod_mode(false, false, false, CARD_DETAIL_MIN_PX - 0.01f) == CardLodMode.TITLE);
	assert(card_lod_mode(false, false, false, CARD_DETAIL_MIN_PX) == CardLodMode.DETAIL);
	assert(card_lod_mode(false, false, false, 400.0f) == CardLodMode.DETAIL);

	assert(card_lod_mode(true, false, false, 10.0f) == CardLodMode.DETAIL);
	assert(card_lod_mode(false, true, false, 100.0f) == CardLodMode.DETAIL);
	assert(card_lod_mode(false, false, true, 100.0f) == CardLodMode.DETAIL);

	assert(card_lod_mode(false, true, false, CARD_LOD_MIN_PX - 0.01f) == CardLodMode.SIMPLE);
	assert(card_lod_mode(false, false, true, CARD_LOD_MIN_PX - 0.01f) == CardLodMode.SIMPLE);
	assert(card_lod_mode(false, true, false, CARD_LOD_MIN_PX) == CardLodMode.DETAIL);
}