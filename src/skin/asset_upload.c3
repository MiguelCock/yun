module yun::skin;

import std::collections::list;
import yun::image;
import yun::render;

struct RenderAsset
{
	List{RenderTexture} frames;
	int frame_width;
	int frame_height;
	int source_frames;
	int loaded_limit;
	usz texture_bytes;
	bool attempted;
	bool ok;
}

fn void render_asset_init(RenderAsset* asset, Allocator allocator)
{
	if (asset == null) return;
	*asset = { };
	asset.frames.init(allocator);
}

fn void render_asset_drop_last_frame(RenderAsset* asset, TextureBudget* budget)
{
	sz last               = asset.frames.len() - 1;
	RenderTexture texture = asset.frames[last];
	if (render::render_initialized() && !render::render_texture_destroy(texture)) return;
	asset.frames.remove_at(last);
	usz bytes = image::texture_memory_bytes(asset.frame_width, asset.frame_height);
	if (bytes <= asset.texture_bytes)
	{
		asset.texture_bytes -= bytes;
	}
	else
	{
		asset.texture_bytes = 0;
	}
	texture_budget_release(budget, bytes);
}

fn void render_asset_release_frames(RenderAsset* asset, TextureBudget* budget)
{
	if (asset == null) return;
	while (asset.frames.len() > 0)
	{
		sz before = asset.frames.len();
		render_asset_drop_last_frame(asset, budget);
		if (asset.frames.len() == before) break;
	}
	asset.loaded_limit = (int)asset.frames.len();
	asset.ok = asset.frames.len() > 0;
}

fn void render_asset_destroy(RenderAsset* asset, TextureBudget* budget)
{
	if (asset == null) return;
	render_asset_release_frames(asset, budget);
	asset.frames.free();
	*asset = { };
}

fn bool render_asset_trim(RenderAsset* asset, int keep, TextureBudget* budget)
{
	if (asset == null || keep < 0) return false;
	while ((int)asset.frames.len() > keep)
	{
		sz before = asset.frames.len();
		render_asset_drop_last_frame(asset, budget);
		if (asset.frames.len() == before) break;
	}
	if (asset.loaded_limit > (int)asset.frames.len()) asset.loaded_limit = (int)asset.frames.len();
	asset.ok = asset.frames.len() > 0;
	return true;
}

fn bool render_asset_load(
	RenderAsset* asset,
	String path,
	TextureBudget* budget,
	int max_dim,
	int max_frames,
	RenderError* error
)
{
	render::render_error_clear(error);
	if (asset == null || budget == null)
	{
		render::render_error_set(
			error,
			render::RenderErrorKind.INVALID_ARGUMENT,
			"render asset and budget are required"
		);
		return false;
	}
	render_asset_release_frames(asset, budget);
	asset.attempted = true;
	asset.frame_width = 0;
	asset.frame_height = 0;
	asset.source_frames = 0;
	image::DecodedAnimation? decoded = image::load_animation(path);
	if (catch err = decoded)
	{
		render::render_error_set(error, render::RenderErrorKind.INVALID_ARGUMENT, "image decode failed");
		return false;
	}
	image::DecodedAnimation animation = decoded;
	defer animation.free();
	int source_frames = animation.frames > 0 ? animation.frames : 1;
	if (source_frames > MAX_GIF_FRAMES) source_frames = MAX_GIF_FRAMES;
	int capped_frames = source_frames;
	if (max_frames > 0 && capped_frames > max_frames) capped_frames = max_frames;
	int effective_max_dim = max_dim > 0 ? max_dim : MAX_GIF_DIM;
	int frame_width       = 0;
	int frame_height      = 0;
	image::scaled_dimensions(
		animation.image.width,
		animation.image.height,
		effective_max_dim,
		&frame_width,
		&frame_height
	);
	asset.source_frames = source_frames;
	asset.frame_width = frame_width;
	asset.frame_height = frame_height;
	if (frame_width <= 0 || frame_height <= 0 || capped_frames <= 0)
	{
		render::render_error_set(error, render::RenderErrorKind.INVALID_ARGUMENT, "decoded image has no frames");
		return false;
	}
	usz frame_bytes = image::texture_memory_bytes(frame_width, frame_height);
	int limit       = frame_limit_for_budget(frame_width, frame_height, capped_frames, budget.limit);
	if (frame_bytes == 0 || limit <= 0)
	{
		render::render_error_set(error, render::RenderErrorKind.LIMIT, "image frames exceed the texture budget");
		return false;
	}
	render::RenderTextureDesc desc = {
		.width = frame_width,
		.height = frame_height,
		.format = render::RenderPixelFormat.RGBA8,
		.filter_linear = true,
		.clamp_to_edge = true,
		.mip_levels = 1,
	};
	bool upload_failed = false;
	for (int f = 0; f < limit; f++)
	{
		image::PreparedFrame? prepared = image::prepare_animation_frame(&animation, f, effective_max_dim);
		if (catch err = prepared)
		{
			render::render_error_set(error, render::RenderErrorKind.INVALID_ARGUMENT, "image frame preparation failed");
			upload_failed = true;
			break;
		}
		image::PreparedFrame frame = prepared;
		usz bytes                  = image::texture_memory_bytes(frame.width, frame.height);
		if (!texture_budget_reserve(budget, bytes))
		{
			frame.free();
			break;
		}
		desc.width = frame.width;
		desc.height = frame.height;
		render::RenderTexture texture = render::render_texture_create(desc, error);
		bool uploaded                 = texture != 0;
		if (uploaded)
		{
			render::RenderTextureUpload upload = {
				.x = 0,
				.y = 0,
				.width = frame.width,
				.height = frame.height,
				.pixels = frame.pixels,
				.row_stride = frame.row_stride,
			};
			uploaded = render::render_texture_upload(texture, upload, error);
			if (!uploaded) render::render_texture_destroy(texture);
		}
		frame.free();
		if (!uploaded)
		{
			texture_budget_release(budget, bytes);
			upload_failed = true;
			break;
		}
		asset.frames.push(texture);
		asset.texture_bytes += bytes;
		asset.loaded_limit++;
	}
	if (upload_failed)
	{
		render_asset_release_frames(asset, budget);
		asset.frame_width = 0;
		asset.frame_height = 0;
		return false;
	}
	asset.ok = asset.frames.len() > 0;
	if (!asset.ok)
	{
		asset.frame_width = 0;
		asset.frame_height = 0;
	}
	return asset.ok;
}