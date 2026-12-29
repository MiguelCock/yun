module yun::malformed_input @test;

import raylib6::rl;
import std::io::path;
import yun::image;
import yun::test_support;

fn void test_image_rejects_corrupt_and_truncated_files()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-images");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png           = tmp.write_small_png(tmem, "valid.png");
		Path jpg           = tmp.write_small_jpeg(tmem, "valid.jpg");
		char[] png_bytes   = test_support::read_file(tmem, png);
		char[] jpg_bytes   = test_support::read_file(tmem, jpg);
		char[] empty_bytes = { };

		Path truncated_png = tmp.write_bytes(tmem, "truncated.png", png_bytes[0:8]);
		Path truncated_jpg = tmp.write_bytes(tmem, "truncated.jpg", jpg_bytes[0:16]);
		Path corrupt_png   = tmp.write_text(tmem, "corrupt.png", "not a png");
		Path corrupt_jpg   = tmp.write_text(tmem, "corrupt.jpg", "not a jpeg");
		Path corrupt_gif   = tmp.write_text(tmem, "corrupt.gif", "GIF89a");
		Path unknown       = tmp.write_text(tmem, "payload.bin", "not an image");
		Path empty_png     = tmp.write_bytes(tmem, "empty.png", empty_bytes);
		Path empty_jpg     = tmp.write_bytes(tmem, "empty.jpg", empty_bytes);
		Path missing       = tmp.child(tmem, "missing.png");

		String[] broken = {
			(String)truncated_png,
			(String)truncated_jpg,
			(String)corrupt_png,
			(String)corrupt_jpg,
			(String)corrupt_gif,
			(String)unknown,
			(String)empty_png,
			(String)empty_jpg,
			(String)missing
		};
		foreach (String path : broken)
		{
			image::DecodedImage? loaded = image::load_still(path);
			bool failed                 = false;
			if (catch err = loaded)
			{
				failed = true;
			}
			else
			{
				image::DecodedImage decoded = loaded;
				decoded.free();
			}
			assert(failed, "image loader accepted malformed input: %s", path);
		}
	};
}

fn void test_image_thumbnail_rejects_corrupt_file()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "malformed-image-thumb");
		defer test_support::temp_dir_cleanup(&tmp);
		Path corrupt             = tmp.write_text(tmem, "corrupt.png", "not a png");
		image::Thumbnail? loaded = image::load_thumbnail((String)corrupt, 64);
		bool failed              = false;
		if (catch err = loaded)
		{
			failed = true;
		}
		else
		{
			image::Thumbnail thumbnail = loaded;
			rl::unload_texture(thumbnail.texture);
		}
		assert(failed, "thumbnail loader accepted a corrupt image");
	};
}