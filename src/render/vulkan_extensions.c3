module yun::render;

import vulkan;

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

fn uint render_vulkan_filter_instance_extensions(String[] required, String[] available, String[] out_names)
{
	uint count    = 0;
	uint capacity = (uint)out_names.len;
	if (capacity == 0) return 0;
	for (usz i = 0; i < required.len && count < capacity; i++)
	{
		if (!render_vulkan_extension_list_contains(available, required[i])) continue;
		out_names[count] = required[i];
		count++;
	}
	return count;
}

fn bool render_vulkan_instance_extensions_valid(String[] required, String[] filtered)
{
	if (filtered.len == 0) return false;
	if (!render_vulkan_extension_list_contains(filtered, "VK_KHR_surface")) return false;
	bool requires_platform_surface = false;
	for (usz i = 0; i < required.len; i++)
	{
		if (required[i].compare_to("VK_KHR_surface") == 0) continue;
		requires_platform_surface = true;
		if (render_vulkan_extension_list_contains(filtered, required[i])) return true;
	}
	return !requires_platform_surface;
}

fn String render_vulkan_extension_property_name(VkExtensionProperties* property)
{
	if (property == null) return "";
	ZString name = (ZString)&property.extensionName[0];
	return name.str_view();
}

fn bool render_vulkan_query_instance_extensions(
	VkExtensionProperties[] out_properties,
	uint* out_count,
	RenderError* error
)
{
	if (out_count == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "extension count output is required");
		return false;
	}
	*out_count = 0;
	void* proc = g_vk.get_instance_proc((VkInstance)0, "vkEnumerateInstanceExtensionProperties");
	if (proc == null)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan instance extension enumeration is unavailable");
		return false;
	}
	VkEnumerateInstanceExtensionPropertiesFn enumerate = (VkEnumerateInstanceExtensionPropertiesFn)proc;
	uint count                                         = 0;
	VkResult result                                    = enumerate(null, &count, null);
	if (result != VkResult.SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan instance extension enumeration failed");
		return false;
	}
	if (count == 0) return true;
	uint capacity = (uint)out_properties.len;
	if (capacity == 0)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "Vulkan instance extension buffer is empty");
		return false;
	}
	if (count > capacity) count = capacity;
	result = enumerate(null, &count, &out_properties[0]);
	if (result != VkResult.SUCCESS && result != VkResult.INCOMPLETE)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "Vulkan instance extension enumeration failed");
		return false;
	}
	*out_count = count;
	return true;
}