module yun::fonts @test;

import std::io::file;

fn void test_monospace_filter()
{
	assert(is_monospace_name("JetBrainsMono-Regular.ttf"));
	assert(is_monospace_name("FiraCode-Bold.otf"));
	assert(is_monospace_name("DejaVuSansMono.ttf"));
	assert(is_monospace_name("Consolas.ttf"));
	assert(!is_monospace_name("Arial.ttf"));
	assert(!is_monospace_name("Times New Roman.ttf"));
}

fn void test_font_filter_constant()
{
	assert(FONT_FILTER.compare_to(".ttf;.otf") == 0);
}

fn void test_bundled_bold_font_asset_exists()
{
	assert(file::exists("assets/fonts/JetBrainsMono-Bold.ttf"));
}

fn void test_strip_extension()
{
	@pool()
	{
		assert(strip_extension(tmem, "FiraCode-Regular.ttf").compare_to("FiraCode-Regular") == 0);
		assert(strip_extension(tmem, "DejaVuSansMono.otf").compare_to("DejaVuSansMono") == 0);
		assert(strip_extension(tmem, "NoExtension").compare_to("NoExtension") == 0);
	};
}

fn void test_destroy_bundled_entry_is_safe()
{
	Fonts f;
	f.allocator = mem;
	f.entries.init(mem);
	f.names.init(mem);
	f.entries.push({ .label = "JetBrains Mono".copy(mem), .path = "" });
	f.names.push(f.entries.get(0).label);
	f.destroy();
}

fn void test_supported_glyph_table()
{
	int[] points = font_glyph_codepoints(tmem);
	assert(points.len > 1000);
	for (int i = 1; i < points.len; i++) assert(points[i - 1] < points[i]);
	assert(font_glyph_supported(' '));
	assert(font_glyph_supported('?'));
	assert(font_glyph_supported(0x2014));
	assert(font_glyph_supported(0x2013));
	assert(font_glyph_supported(0x2192));
	assert(font_glyph_supported(0x201C));
	assert(font_glyph_supported(0x2026));
	assert(font_glyph_supported(0x2500));
	assert(font_glyph_supported(0xFFFD));
	assert(font_glyph_supported(0xE0B0));
	assert(!font_glyph_supported(0x1F600));
	assert(!font_glyph_supported(0x4E2D));
	assert(font_glyph_supported(0x7E));
	assert(!font_glyph_supported(0x7F));
	assert(!font_glyph_supported(0x3000));
}