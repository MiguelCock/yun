module yun::skin;

import std::collections::list;
import yun::image;
import yun::render;

alias RenderAssetTextureCreateFn = fn render::RenderTexture(render::RenderTextureDesc desc, render::RenderError* error);
alias RenderAssetTextureUploadFn = fn bool(
	render::RenderTexture texture,
	render::RenderTextureUpload upload,
	render::RenderError* error
);
alias RenderAssetTextureDestroyFn = fn bool(render::RenderTexture texture);
alias RenderAssetTextureLiveFn = fn bool(render::RenderTexture texture);

struct RenderAssetOps
{
	RenderAssetTextureCreateFn create_texture;
	RenderAssetTextureUploadFn upload_texture;
	RenderAssetTextureDestroyFn destroy_texture;
	RenderAssetTextureLiveFn live_texture;
}

RenderAssetOps g_render_asset_ops;

fn render::RenderTexture render_asset_texture_create(render::RenderTextureDesc desc, render::RenderError* error)
{
	if (g_render_asset_ops.create_texture != null) return g_render_asset_ops.create_texture(desc, error);
	return render::render_texture_create(desc, error);
}

fn bool render_asset_texture_upload(
	render::RenderTexture texture,
	render::RenderTextureUpload upload,
	render::RenderError* error
)
{
	if (g_render_asset_ops.upload_texture != null)
	{
		return g_render_asset_ops.upload_texture(texture, upload, error);
	}
	return render::render_texture_upload(texture, upload, error);
}

fn bool render_asset_texture_destroy(render::RenderTexture texture)
{
	if (g_render_asset_ops.destroy_texture != null) return g_render_asset_ops.destroy_texture(texture);
	return render::render_texture_destroy(texture);
}

fn bool render_asset_texture_live(render::RenderTexture texture)
{
	if (g_render_asset_ops.live_texture != null) return g_render_asset_ops.live_texture(texture);
	return render::render_texture_live(texture);
}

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

fn bool render_asset_drop_frame_at(RenderAsset* asset, sz index, TextureBudget* budget)
{
	render::RenderTexture texture = asset.frames[index];
	if (render_asset_texture_live(texture))
	{
		if (!render_asset_texture_destroy(texture)) return false;
	}
	asset.frames.remove_at(index);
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
	return true;
}

fn bool render_asset_drop_last_frame(RenderAsset* asset, TextureBudget* budget)
{
	if (asset.frames.len() == 0) return true;
	return render_asset_drop_frame_at(asset, asset.frames.len() - 1, budget);
}

fn bool render_asset_release_frames(RenderAsset* asset, TextureBudget* budget)
{
	if (asset == null) return true;
	bool all_released = true;
	sz i              = asset.frames.len();
	while (i > 0)
	{
		i--;
		if (!render_asset_drop_frame_at(asset, i, budget)) all_released = false;
	}
	if (asset.frames.len() == 0) asset.texture_bytes = 0;
	asset.loaded_limit = (int)asset.frames.len();
	asset.ok = asset.frames.len() > 0;
	return all_released;
}

fn void render_asset_destroy(RenderAsset* asset, TextureBudget* budget)
{
	if (asset == null) return;
	if (!render_asset_release_frames(asset, budget) || asset.frames.len() > 0) return;
	asset.frames.free();
	*asset = { };
}

fn bool render_asset_trim(RenderAsset* asset, int keep, TextureBudget* budget)
{
	if (asset == null || keep < 0) return false;
	while ((int)asset.frames.len() > keep)
	{
		if (!render_asset_drop_last_frame(asset, budget)) break;
	}
	if (asset.loaded_limit > (int)asset.frames.len()) asset.loaded_limit = (int)asset.frames.len();
	asset.ok = asset.frames.len() > 0;
	return (int)asset.frames.len() <= keep;
}

fn bool render_asset_load(
	RenderAsset* asset,
	String path,
	TextureBudget* budget,
	int max_dim,
	int max_frames,
	render::RenderError* error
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
	if (!render_asset_release_frames(asset, budget))
	{
		render::RenderErrorKind kind = render::render_frame_active()
			? render::RenderErrorKind.FRAME_ACTIVE
			: render::RenderErrorKind.BACKEND_FAILURE;
		render::render_error_set(
			error,
			kind,
			kind == render::RenderErrorKind.FRAME_ACTIVE
				? "cannot replace texture frames while a frame is active"
				: "failed to release previous texture frames"
		);
		return false;
	}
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
			if (asset.frames.len() == 0)
			{
				render::render_error_set(error, render::RenderErrorKind.LIMIT, "texture budget is exhausted");
			}
			break;
		}
		desc.width = frame.width;
		desc.height = frame.height;
		render::RenderTexture texture = render_asset_texture_create(desc, error);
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
			uploaded = render_asset_texture_upload(texture, upload, error);
		}
		frame.free();
		if (!uploaded)
		{
			if (texture != 0)
			{
				asset.frames.push(texture);
				asset.texture_bytes += bytes;
				asset.loaded_limit++;
			}
			else
			{
				texture_budget_release(budget, bytes);
			}
			upload_failed = true;
			break;
		}
		asset.frames.push(texture);
		asset.texture_bytes += bytes;
		asset.loaded_limit++;
	}
	if (upload_failed)
	{
		if (render_asset_release_frames(asset, budget))
		{
			asset.frame_width = 0;
			asset.frame_height = 0;
		}
		return false;
	}
	asset.ok = asset.frames.len() > 0;
	if (!asset.ok)
	{
		asset.frame_width = 0;
		asset.frame_height = 0;
		asset.texture_bytes = 0;
	}
	return asset.ok;
}