module yun::render;

import vulkan;

import std::core::mem::alloc;

alias VkEnumerateInstanceExtensionPropertiesFn = fn VkResult(
	ZString layer_name,
	uint* count,
	VkExtensionProperties* properties
);

fn bool render_vulkan_extension_list_contains(String[] names, String target)
{
	for (usz i = 0; i < names.len; i++)
	{
		if (names[i].compare_to(target) == 0) return true;
	}
	return false;
}

fn uint render_vulkan_build_required_extensions(String[] platform_required, String active_extension, String[] out_names)
{
	if (out_names.len == 0 || active_extension.len == 0) return 0;
	if (!render_vulkan_extension_list_contains(platform_required, "VK_KHR_surface")) return 0;
	if (!render_vulkan_extension_list_contains(platform_required, active_extension)) return 0;
	out_names[0] = "VK_KHR_surface";
	if (active_extension.compare_to("VK_KHR_surface") == 0) return 1;
	if (out_names.len < 2) return 0;
	out_names[1] = active_extension;
	return 2;
}

fn bool render_vulkan_instance_extensions_valid(String[] required, String[] filtered)
{
	if (required.len == 0 || filtered.len < required.len) return false;
	if (!render_vulkan_extension_list_contains(required, "VK_KHR_surface")) return false;
	if (!render_vulkan_extension_list_contains(filtered, "VK_KHR_surface")) return false;
	for (usz i = 0; i < required.len; i++)
	{
		if (!render_vulkan_extension_list_contains(filtered, required[i])) return false;
	}
	return true;
}

fn String render_vulkan_extension_property_name(VkExtensionProperties* property)
{
	if (property == null) return "";
	ZString name = (ZString)&property.extensionName[0];
	return name.str_view();
}

fn uint render_vulkan_filter_extensions_from_properties(
	String[] required,
	VkExtensionProperties[] properties,
	String[] out_names
)
{
	uint count    = 0;
	uint capacity = (uint)out_names.len;
	for (usz r = 0; r < required.len; r++)
	{
		bool found = false;
		for (usz i = 0; i < properties.len; i++)
		{
			String name = render_vulkan_extension_property_name(&properties[i]);
			if (name.compare_to(required[r]) == 0)
			{
				found = true;
				break;
			}
		}
		if (!found) continue;
		if (count < capacity) out_names[count] = required[r];
		count++;
	}
	return count;
}

fn bool render_vulkan_query_instance_extensions(
	Allocator allocator,
	VkExtensionProperties[]* out_properties,
	RenderError* error
)
{
	if (out_properties == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "extension properties output is required");
		return false;
	}
	*out_properties = { };
	void* proc = g_vk.get_instance_proc((VkInstance)0, "vkEnumerateInstanceExtensionProperties");
	if (proc == null)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan instance extension enumeration is unavailable");
		return false;
	}
	VkEnumerateInstanceExtensionPropertiesFn enumerate = (VkEnumerateInstanceExtensionPropertiesFn)proc;
	VkExtensionProperties[] properties                 = { };
	uint capacity                                      = 0;
	for (int attempt = 0; attempt < 4; attempt++)
	{
		uint count      = 0;
		VkResult result = enumerate(null, &count, null);
		if (result != VkResult.SUCCESS)
		{
			if (properties.ptr != null) alloc::free(allocator, properties.ptr);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan instance extension enumeration failed");
			return false;
		}
		if (count == 0)
		{
			if (properties.ptr != null) alloc::free(allocator, properties.ptr);
			return true;
		}
		if (count > capacity)
		{
			if (properties.ptr != null) alloc::free(allocator, properties.ptr);
			properties = alloc::alloc_array(allocator, VkExtensionProperties, (sz)count);
			capacity = count;
		}
		uint written = capacity;
		result = enumerate(null, &written, properties.ptr);
		if (result == VkResult.SUCCESS)
		{
			*out_properties = properties[0:(sz)written];
			return true;
		}
		if (result != VkResult.INCOMPLETE)
		{
			alloc::free(allocator, properties.ptr);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan instance extension enumeration failed");
			return false;
		}
	}
	if (properties.ptr != null) alloc::free(allocator, properties.ptr);
	render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan instance extension enumeration kept changing");
	return false;
}