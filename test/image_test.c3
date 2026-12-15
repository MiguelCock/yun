module yun::image @test;

import raylib6::rl;
import std::io::path;
import yun::test_support;

fn void test_supported_extensions()
{
	assert(supported("photo.png"));
	assert(supported("photo.PNG"));
	assert(supported("photo.jpg"));
	assert(supported("photo.JPEG"));
	assert(supported("photo.jfif"));
	assert(supported("anim.gif"));
	assert(supported("icon.bmp"));
	assert(!supported("photo.webp"));
	assert(!supported("notes.txt"));
	assert(!supported("noext"));
}

fn void test_jpeg_fallback_decode()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-jpeg");
		defer test_support::temp_dir_cleanup(&tmp);
		Path jpg = tmp.write_small_jpeg(tmem);

		DecodedImage? loaded = load_still((String)jpg);
		if (catch err = loaded)
		{
			test_support::fail("test setup: tiny JPEG fixture did not decode");
			return;
		}
		DecodedImage image = loaded;
		assert(image.fallback);
		assert(image.image.width == 2);
		assert(image.image.height == 2);
		assert(image.image.format == rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
		image.free();
	};
}