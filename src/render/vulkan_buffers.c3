module yun::render;

import vulkan;

import std::core::mem;
import std::core::mem::alloc;

fn VkBufferUsageFlags render_vulkan_buffer_usage(RenderBufferKind kind)
{
	VkBufferUsageFlags usage = (VkBufferUsageFlags)(VkBufferUsageFlagBits.TRANSFER_SRC_BIT
		| VkBufferUsageFlagBits.TRANSFER_DST_BIT);
	if (kind == RenderBufferKind.VERTEX || kind == RenderBufferKind.INSTANCE)
	{
		usage |= RENDER_VK_BUFFER_USAGE_VERTEX;
	}
	else if (kind == RenderBufferKind.INDEX)
	{
		usage |= RENDER_VK_BUFFER_USAGE_INDEX;
	}
	else if (kind == RenderBufferKind.UNIFORM)
	{
		usage |= RENDER_VK_BUFFER_USAGE_UNIFORM;
	}
	else if (kind == RenderBufferKind.STORAGE)
	{
		usage |= RENDER_VK_BUFFER_USAGE_STORAGE;
	}
	return usage;
}

fn RenderBuffer render_vulkan_buffer_create(void* ctx, RenderBufferDesc desc, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return 0;
	}
	VkBufferUsageFlags usage           = render_vulkan_buffer_usage(desc.kind);
	VkMemoryPropertyFlags memory_flags = desc.memory == RenderMemoryKind.DEVICE
		? RENDER_VK_MEMORY_DEVICE_LOCAL
		: RENDER_VK_MEMORY_HOST_VISIBLE;
	for (uint i = 0; i < (uint)VULKAN_MAX_BUFFERS; i++)
	{
		if (state.resources.buffers[i].in_use) continue;
		VkBuffer buffer;
		VkDeviceMemory memory;
		if (!render_vulkan_create_buffer(
			state,
			(VkDeviceSize)desc.size,
			usage,
			memory_flags,
			&buffer,
			&memory,
			error
		)) return 0;
		VulkanBufferSlot slot = {
			.generation = render_next_resource_generation(),
			.in_use = true,
			.size = desc.size,
			.kind = desc.kind,
			.memory = desc.memory,
			.buffer = buffer,
			.memory_handle = memory,
		};
		state.resources.buffers[i] = slot;
		return render_handle_make(RENDER_HANDLE_KIND_BUFFER, RENDER_BACKEND_TAG_VULKAN, slot.generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "Vulkan buffer table is full");
	return 0;
}

fn bool render_vulkan_buffer_destroy(void* ctx, RenderBuffer buffer)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	uint index;
	if (!render_vulkan_lookup_buffer(&state.resources, buffer, &index)) return false;
	render_vulkan_buffer_slot_destroy(state, &state.resources.buffers[index]);
	return true;
}

fn bool render_vulkan_buffer_write(void* ctx, RenderBuffer buffer, usz offset, void* data, usz size, RenderError* error)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return false;
	}
	uint index;
	if (!render_vulkan_lookup_buffer(&state.resources, buffer, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid buffer handle");
		return false;
	}
	VulkanBufferSlot* slot = &state.resources.buffers[index];
	if (offset > slot.size || size > slot.size - offset)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "buffer write is out of bounds");
		return false;
	}
	if (size == 0)
	{
		slot.writes++;
		return true;
	}
	if (slot.memory != RenderMemoryKind.DEVICE)
	{
		void* mapped;
		if (g_vk.map_memory(
			state.device,
			slot.memory_handle,
			0,
			(VkDeviceSize)slot.size,
			(VkMemoryMapFlags)0,
			&mapped
		) != VkResult.SUCCESS)
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory map failed");
			return false;
		}
		mem::copy((char*)mapped + offset, data, (sz)size);
		g_vk.unmap_memory(state.device, slot.memory_handle);
		slot.writes++;
		state.resources.buffer_writes++;
		return true;
	}
	VkBuffer staging_buffer;
	VkDeviceMemory staging_memory;
	if (!render_vulkan_create_buffer(
		state,
		(VkDeviceSize)size,
		RENDER_VK_BUFFER_USAGE_TRANSFER_SRC,
		RENDER_VK_MEMORY_HOST_VISIBLE,
		&staging_buffer,
		&staging_memory,
		error
	)) return false;
	void* mapped;
	if (g_vk.map_memory(
		state.device,
		staging_memory,
		0,
		(VkDeviceSize)size,
		(VkMemoryMapFlags)0,
		&mapped
	) != VkResult.SUCCESS)
	{
		render_vulkan_destroy_buffer_handles(state, &staging_buffer, &staging_memory);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan staging buffer map failed");
		return false;
	}
	mem::copy(mapped, data, (sz)size);
	g_vk.unmap_memory(state.device, staging_memory);
	if (!render_vulkan_begin_transient(state, error))
	{
		render_vulkan_destroy_buffer_handles(state, &staging_buffer, &staging_memory);
		return false;
	}
	render_vulkan_cmd_memory_barrier(
		state,
		RENDER_VK_STAGE_HOST,
		RENDER_VK_STAGE_TRANSFER,
		RENDER_VK_ACCESS_HOST_WRITE,
		RENDER_VK_ACCESS_TRANSFER_READ
	);
	VkBufferCopy region = {
		.srcOffset = 0,
		.dstOffset = (VkDeviceSize)offset,
		.size = (VkDeviceSize)size,
	};
	g_vk.cmd_copy_buffer(state.command_buffer, staging_buffer, slot.buffer, 1, &region);
	bool ok = render_vulkan_end_transient(state, error);
	render_vulkan_destroy_buffer_handles(state, &staging_buffer, &staging_memory);
	if (!ok) return false;
	slot.writes++;
	state.resources.buffer_writes++;
	return true;
}

fn bool render_vulkan_buffer_read(
	void* ctx,
	RenderBuffer buffer,
	Allocator allocator,
	char[]* out_data,
	RenderError* error
)
{
	VulkanOffscreenState* state = (VulkanOffscreenState*)ctx;
	if (state.device == (VkDevice)0)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "Vulkan backend is not initialized");
		return false;
	}
	uint index;
	if (!render_vulkan_lookup_buffer(&state.resources, buffer, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid buffer handle");
		return false;
	}
	VulkanBufferSlot* slot = &state.resources.buffers[index];
	char[] out             = alloc::alloc_array(allocator, char, (sz)slot.size);
	if (slot.memory != RenderMemoryKind.DEVICE)
	{
		void* mapped;
		if (g_vk.map_memory(
			state.device,
			slot.memory_handle,
			0,
			(VkDeviceSize)slot.size,
			(VkMemoryMapFlags)0,
			&mapped
		) != VkResult.SUCCESS)
		{
			alloc::free(allocator, out.ptr);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan buffer memory map failed");
			return false;
		}
		mem::copy(out.ptr, mapped, (sz)slot.size);
		g_vk.unmap_memory(state.device, slot.memory_handle);
		*out_data = out;
		return true;
	}
	VkBuffer staging_buffer;
	VkDeviceMemory staging_memory;
	if (!render_vulkan_create_buffer(
		state,
		(VkDeviceSize)slot.size,
		RENDER_VK_BUFFER_USAGE_TRANSFER_DST,
		RENDER_VK_MEMORY_HOST_VISIBLE,
		&staging_buffer,
		&staging_memory,
		error
	))
	{
		alloc::free(allocator, out.ptr);
		return false;
	}
	if (!render_vulkan_begin_transient(state, error))
	{
		render_vulkan_destroy_buffer_handles(state, &staging_buffer, &staging_memory);
		alloc::free(allocator, out.ptr);
		return false;
	}
	VkBufferCopy region = {
		.srcOffset = 0,
		.dstOffset = 0,
		.size = (VkDeviceSize)slot.size,
	};
	g_vk.cmd_copy_buffer(state.command_buffer, slot.buffer, staging_buffer, 1, &region);
	bool ok = render_vulkan_end_transient(state, error);
	if (ok)
	{
		void* mapped;
		if (g_vk.map_memory(
			state.device,
			staging_memory,
			0,
			(VkDeviceSize)slot.size,
			(VkMemoryMapFlags)0,
			&mapped
		) != VkResult.SUCCESS)
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan staging buffer map failed");
			ok = false;
		}
		else
		{
			mem::copy(out.ptr, mapped, (sz)slot.size);
			g_vk.unmap_memory(state.device, staging_memory);
		}
	}
	render_vulkan_destroy_buffer_handles(state, &staging_buffer, &staging_memory);
	if (!ok)
	{
		alloc::free(allocator, out.ptr);
		return false;
	}
	*out_data = out;
	return true;
}