module yun::image @link(env::WIN32, "ucrt", "vcruntime");

faultdef IMAGE_FAILED;

import raylib6::rl;
import std::io::file;
import std::math;

extern fn char* yun_stbi_load_from_memory(
	char* buffer,
	int len,
	int* width,
	int* height,
	int* channels,
	int desired_channels
) @cname("yun_stbi_load_from_memory");
extern fn void yun_stbi_image_free(void* data) @cname("yun_stbi_image_free");

struct DecodedImage
{
	RLImage image;
	bool fallback;
}

struct DecodedAnimation
{
	RLImage image;
	int frames;
	bool fallback;
}

struct Thumbnail
{
	RLTexture2D texture;
	int width;
	int height;
}

fn usz texture_memory_bytes(int width, int height)
{
	if (width <= 0 || height <= 0) return 0;
	return (usz)width * (usz)height * 4;
}

fn void scaled_dimensions(int width, int height, int max_dim, int* out_width, int* out_height)
{
	if (width <= 0 || height <= 0)
	{
		*out_width = 0;
		*out_height = 0;
		return;
	}
	if (max_dim <= 0 || (width <= max_dim && height <= max_dim))
	{
		*out_width = width;
		*out_height = height;
		return;
	}
	float scale       = math::min((float)max_dim / (float)width, (float)max_dim / (float)height);
	int scaled_width  = (int)((float)width * scale);
	int scaled_height = (int)((float)height * scale);
	*out_width = scaled_width > 0 ? scaled_width : 1;
	*out_height = scaled_height > 0 ? scaled_height : 1;
}

fn String extension(String path)
{
	usz start = 0;
	usz dot   = 0;
	bool has  = false;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	for (usz i = start; i < path.len; i++)
	{
		if (path[i] == '.')
		{
			dot = i;
			has = true;
		}
	}
	if (!has || dot + 1 >= path.len) return "";
	return path[dot:path.len - dot];
}

fn bool supported(String path)
{
	String ext = extension(path);
	return ext.compare_to_ignore_case(
		".png"
	) == 0 || ext.compare_to_ignore_case(
		".jpg"
	) == 0 || ext.compare_to_ignore_case(
		".jpeg"
	) == 0 || ext.compare_to_ignore_case(
		".jfif"
	) == 0 || ext.compare_to_ignore_case(".gif") == 0 || ext.compare_to_ignore_case(".bmp") == 0;
}

fn bool is_jpeg(String path)
{
	String ext = extension(path);
	return ext.compare_to_ignore_case(
		".jpg"
	) == 0 || ext.compare_to_ignore_case(".jpeg") == 0 || ext.compare_to_ignore_case(".jfif") == 0;
}

fn DecodedImage? load_jpeg(String path)
{
	if (!is_jpeg(path)) return IMAGE_FAILED~;
	@pool()
	{
		char[]? data = file::load(tmem, path);
		if (catch err = data) return IMAGE_FAILED~;
		int width    = 0;
		int height   = 0;
		int channels = 0;
		char* pixels = yun_stbi_load_from_memory(data.ptr, (int)data.len, &width, &height, &channels, 4);
		if (pixels == null) return IMAGE_FAILED~;
		return {
			.image = {
				.data = pixels,
				.width = width,
				.height = height,
				.mipmaps = 1,
				.format = rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8,
			},
			.fallback = true,
		};
	};
}

fn DecodedImage? load_still(String path)
{
	if (is_jpeg(path)) return load_jpeg(path);
	RLImage image = rl::load_image(path.zstr_tcopy());
	if (image.is_valid()) return { .image = image, .fallback = false };
	return load_jpeg(path);
}

fn void free_stbi_data(RLImage image)
{
	if (image.data != null) yun_stbi_image_free(image.data);
}

fn void DecodedImage.free(&self)
{
	if (self.fallback)
	{
		if (self.image.data != null) yun_stbi_image_free(self.image.data);
		return;
	}
	if (self.image.data != null) rl::unload_image(self.image);
}

fn DecodedAnimation? load_animation(String path)
{
	if (is_jpeg(path))
	{
		DecodedImage? decoded = load_jpeg(path);
		if (catch err = decoded) return IMAGE_FAILED~;
		DecodedImage still = decoded;
		return { .image = still.image, .frames = 1, .fallback = still.fallback };
	}
	int frames    = 0;
	RLImage image = rl::load_image_anim(path.zstr_tcopy(), &frames);
	if (!image.is_valid())
	{
		image = rl::load_image(path.zstr_tcopy());
		frames = 1;
	}
	if (!image.is_valid()) return IMAGE_FAILED~;
	if (frames < 1) frames = 1;
	return { .image = image, .frames = frames, .fallback = false };
}

fn void DecodedAnimation.free(&self)
{
	if (self.fallback)
	{
		if (self.image.data != null) yun_stbi_image_free(self.image.data);
		return;
	}
	if (self.image.data != null) rl::unload_image(self.image);
}

struct PreparedFrame
{
	int width;
	int height;
	char* pixels;
	usz row_stride;
	RLImage backing;
	bool owned;
}

fn void PreparedFrame.free(&self)
{
	if (self.owned && self.backing.data != null) rl::unload_image(self.backing);
}

fn RLImage frame_view(RLImage image, int index)
{
	int frame_bytes = rl::get_pixel_data_size(image.width, image.height, image.format);
	return {
		.data = (char*)image.data + (usz)index * (usz)frame_bytes,
		.width = image.width,
		.height = image.height,
		.mipmaps = 1,
		.format = image.format,
	};
}

fn PreparedFrame? prepare_frame(RLImage frame, int max_dim)
{
	bool copied = false;
	if (frame.format != rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8)
	{
		frame = rl::image_copy(frame);
		copied = true;
		rl::image_format(&frame, rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
	}
	if (max_dim > 0 && (frame.width > max_dim || frame.height > max_dim))
	{
		if (!copied)
		{
			frame = rl::image_copy(frame);
			copied = true;
		}
		int width  = 0;
		int height = 0;
		scaled_dimensions(frame.width, frame.height, max_dim, &width, &height);
		rl::image_resize(&frame, width, height);
	}
	if (frame.data == null || frame.width <= 0 || frame.height <= 0)
	{
		if (copied) rl::unload_image(frame);
		return IMAGE_FAILED~;
	}
	return {
		.width = frame.width,
		.height = frame.height,
		.pixels = (char*)frame.data,
		.row_stride = (usz)frame.width * 4,
		.backing = frame,
		.owned = copied,
	};
}

fn PreparedFrame? prepare_animation_frame(DecodedAnimation* animation, int index, int max_dim)
{
	if (animation == null || index < 0 || index >= animation.frames) return IMAGE_FAILED~;
	RLImage view = frame_view(animation.image, index);
	return prepare_frame(view, max_dim);
}


struct ThumbnailSize
{
	int source_width;
	int source_height;
	int texture_width;
	int texture_height;
}

fn ThumbnailSize thumbnail_size(int width, int height, int max_dim)
{
	int texture_width  = width;
	int texture_height = height;
	if (max_dim > 0 && width > 0 && height > 0 && (width > max_dim || height > max_dim))
	{
		float scale = math::min((float)max_dim / (float)width, (float)max_dim / (float)height);
		texture_width = math::max(1, (int)((float)width * scale));
		texture_height = math::max(1, (int)((float)height * scale));
	}
	return {
		.source_width = width,
		.source_height = height,
		.texture_width = texture_width,
		.texture_height = texture_height,
	};
}

fn Thumbnail? load_thumbnail(String path, int max_dim)
{
	DecodedImage? decoded = load_still(path);
	if (catch err = decoded) return IMAGE_FAILED~;
	DecodedImage image = decoded;
	ThumbnailSize size = thumbnail_size(image.image.width, image.image.height, max_dim);
	if (size.texture_width != image.image.width || size.texture_height != image.image.height)
	{
		rl::image_resize(&image.image, size.texture_width, size.texture_height);
	}
	RLTexture2D texture = rl::load_texture_from_image(image.image);
	Thumbnail result = {
		.texture = texture,
		.width = size.source_width,
		.height = size.source_height,
	};
	image.free();
	if (!texture.is_valid()) return IMAGE_FAILED~;
	texture.set_filter(rl::RLTextureFilter.BILINEAR);
	result.texture = texture;
	return result;
}