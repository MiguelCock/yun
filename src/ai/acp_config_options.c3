module yun::ai;

import std::collections::list;
import std::collections::object;
import std::core::mem::alloc;

const int ACP_MAX_CONFIG_OPTIONS           = 32;
const int ACP_MAX_CONFIG_OPTION_VALUES     = 256;
const int ACP_MAX_AVAILABLE_COMMANDS       = 64;
const usz ACP_CONFIG_OPTION_ID_BYTES       = 128;
const usz ACP_CONFIG_OPTION_NAME_BYTES     = 256;
const usz ACP_CONFIG_OPTION_DESC_BYTES     = 1024;
const usz ACP_CONFIG_OPTION_CATEGORY_BYTES = 64;
const usz ACP_CONFIG_OPTION_TYPE_BYTES     = 64;
const usz ACP_CONFIG_OPTION_VALUE_BYTES    = 512;
const usz ACP_AVAILABLE_COMMAND_NAME_BYTES = 128;
const usz ACP_AVAILABLE_COMMAND_DESC_BYTES = 1024;
const usz ACP_AVAILABLE_COMMAND_HINT_BYTES = 512;

struct AcpConfigOptionValue
{
	String value;
	String name;
	String description;
}

struct AcpConfigOption
{
	String id;
	String name;
	String description;
	String category;
	String type;
	String current_value;
	List{AcpConfigOptionValue} values;
}

struct AcpConfigOptions
{
	Allocator allocator;
	List{AcpConfigOption} options;
}

struct AcpAvailableCommand
{
	String name;
	String description;
	String input_hint;
}

struct AcpAvailableCommands
{
	Allocator allocator;
	List{AcpAvailableCommand} commands;
}

fn bool acp_str_equals_ci(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		if (ai_redact_lower(a[i]) != ai_redact_lower(b[i])) return false;
	}
	return true;
}

fn bool acp_str_starts_with_ci(String text, String prefix)
{
	if (prefix.len > text.len) return false;
	for (usz i = 0; i < prefix.len; i++)
	{
		if (ai_redact_lower(text[i]) != ai_redact_lower(prefix[i])) return false;
	}
	return true;
}

fn String acp_bounded_copy(Allocator allocator, String text, usz max_bytes)
{
	if (text.len == 0 || max_bytes == 0) return "";
	if (text.len <= max_bytes) return text.copy(allocator);
	usz cut = ai_utf8_prefix_len_safe(text, max_bytes);
	return text[0:cut].copy(allocator);
}

fn void acp_config_option_value_clear(AcpConfigOptionValue* value, Allocator allocator)
{
	ai_str_clear(&value.value, allocator);
	ai_str_clear(&value.name, allocator);
	ai_str_clear(&value.description, allocator);
}

fn void acp_config_option_clear(AcpConfigOption* option, Allocator allocator)
{
	ai_str_clear(&option.id, allocator);
	ai_str_clear(&option.name, allocator);
	ai_str_clear(&option.description, allocator);
	ai_str_clear(&option.category, allocator);
	ai_str_clear(&option.type, allocator);
	ai_str_clear(&option.current_value, allocator);
	for (sz i = 0; i < option.values.len(); i++)
	{
		AcpConfigOptionValue* value = option.values.get_ref(i);
		acp_config_option_value_clear(value, allocator);
	}
	option.values.clear();
	option.values.free();
}

fn void acp_config_options_init(AcpConfigOptions* self, Allocator allocator)
{
	*self = (AcpConfigOptions) { };
	self.allocator = allocator;
	self.options.init(allocator);
}

fn AcpConfigOptions* acp_config_options_new(Allocator allocator)
{
	AcpConfigOptions* options = alloc::new(allocator, AcpConfigOptions);
	acp_config_options_init(options, allocator);
	return options;
}

fn void acp_config_options_clear(AcpConfigOptions* self)
{
	if (!self) return;
	for (sz i = 0; i < self.options.len(); i++)
	{
		AcpConfigOption* option = self.options.get_ref(i);
		acp_config_option_clear(option, self.allocator);
	}
	self.options.clear();
}

fn void acp_config_options_destroy(AcpConfigOptions* self)
{
	if (!self) return;
	acp_config_options_clear(self);
	self.options.free();
}

fn void acp_config_options_free(AcpConfigOptions* self)
{
	if (!self) return;
	Allocator allocator = self.allocator;
	acp_config_options_destroy(self);
	alloc::free(allocator, self);
}

fn AcpConfigOption* acp_config_options_add(
	AcpConfigOptions* self,
	String id,
	String name,
	String description,
	String category,
	String type,
	String current_value
)
{
	if (!self || id.len == 0 || self.options.len() >= (sz)ACP_MAX_CONFIG_OPTIONS) return null;
	AcpConfigOption option;
	option.id = acp_bounded_copy(self.allocator, id, ACP_CONFIG_OPTION_ID_BYTES);
	option.name = acp_bounded_copy(self.allocator, name, ACP_CONFIG_OPTION_NAME_BYTES);
	option.description = acp_bounded_copy(self.allocator, description, ACP_CONFIG_OPTION_DESC_BYTES);
	option.category = acp_bounded_copy(self.allocator, category, ACP_CONFIG_OPTION_CATEGORY_BYTES);
	option.type = acp_bounded_copy(self.allocator, type, ACP_CONFIG_OPTION_TYPE_BYTES);
	option.current_value = acp_bounded_copy(self.allocator, current_value, ACP_CONFIG_OPTION_VALUE_BYTES);
	option.values.init(self.allocator);
	self.options.push(option);
	return self.options.get_ref(self.options.len() - 1);
}

fn void acp_config_option_add_value(
	AcpConfigOption* option,
	Allocator allocator,
	String value,
	String name,
	String description
)
{
	if (!option || value.len == 0 || option.values.len() >= (sz)ACP_MAX_CONFIG_OPTION_VALUES) return;
	AcpConfigOptionValue item = {
		.value = acp_bounded_copy(allocator, value, ACP_CONFIG_OPTION_VALUE_BYTES),
		.name = acp_bounded_copy(allocator, name, ACP_CONFIG_OPTION_NAME_BYTES),
		.description = acp_bounded_copy(allocator, description, ACP_CONFIG_OPTION_DESC_BYTES),
	};
	option.values.push(item);
}

fn AcpConfigOption* acp_config_options_find(AcpConfigOptions* self, String id)
{
	if (!self || id.len == 0) return null;
	for (sz i = 0; i < self.options.len(); i++)
	{
		if (self.options.get_ref(i).id.compare_to(id) == 0) return self.options.get_ref(i);
	}
	return null;
}

fn AcpConfigOption* acp_config_options_find_ci_id(AcpConfigOptions* self, String id)
{
	if (!self || id.len == 0) return null;
	for (sz i = 0; i < self.options.len(); i++)
	{
		if (acp_str_equals_ci(self.options.get_ref(i).id, id)) return self.options.get_ref(i);
	}
	return null;
}

fn AcpConfigOption* acp_config_options_find_category(AcpConfigOptions* self, String category)
{
	if (!self || category.len == 0) return null;
	for (sz i = 0; i < self.options.len(); i++)
	{
		if (acp_str_equals_ci(self.options.get_ref(i).category, category)) return self.options.get_ref(i);
	}
	return null;
}

fn AcpConfigOption* acp_config_options_find_model(AcpConfigOptions* self)
{
	if (!self) return null;
	AcpConfigOption* option = acp_config_options_find_ci_id(self, "model");
	if (option) return option;
	return acp_config_options_find_category(self, "model");
}

fn AcpConfigOption* acp_config_options_find_variant(AcpConfigOptions* self)
{
	if (!self) return null;
	AcpConfigOption* option = acp_config_options_find_ci_id(self, "effort");
	if (option) return option;
	option = acp_config_options_find_ci_id(self, "thought_level");
	if (option) return option;
	option = acp_config_options_find_ci_id(self, "reasoning_effort");
	if (option) return option;
	option = acp_config_options_find_category(self, "effort");
	if (option) return option;
	option = acp_config_options_find_category(self, "thought_level");
	if (option) return option;
	return acp_config_options_find_category(self, "reasoning");
}

fn AcpConfigOption* acp_config_options_find_mode(AcpConfigOptions* self)
{
	if (!self) return null;
	AcpConfigOption* option = acp_config_options_find_ci_id(self, "mode");
	if (option) return option;
	return acp_config_options_find_category(self, "mode");
}

fn void acp_config_options_copy(AcpConfigOptions* dest, AcpConfigOptions* source)
{
	if (!dest) return;
	acp_config_options_clear(dest);
	if (!source) return;
	for (sz i = 0; i < source.options.len(); i++)
	{
		AcpConfigOption* src = source.options.get_ref(i);
		AcpConfigOption* out = acp_config_options_add(
			dest,
			src.id,
			src.name,
			src.description,
			src.category,
			src.type,
			src.current_value
		);
		if (!out) break;
		for (sz v = 0; v < src.values.len(); v++)
		{
			AcpConfigOptionValue item = src.values.get(v);
			acp_config_option_add_value(out, dest.allocator, item.value, item.name, item.description);
		}
	}
}

fn void acp_parse_config_option_list(AcpConfigOptions* options, Object* array)
{
	if (!options || !array || !array.is_array() || array.is_null()) return;
	sz count = array.get_len();
	if (count > (sz)ACP_MAX_CONFIG_OPTIONS) count = (sz)ACP_MAX_CONFIG_OPTIONS;
	for (sz i = 0; i < count; i++)
	{
		Object* item = array.get_at(i);
		if (!item || !item.is_map() || item.is_null()) continue;
		String id = "";
		if (!acp_obj_string(item, "id", &id) || id.len == 0) continue;
		if (acp_config_options_find(options, id) != null) continue;
		String name        = "";
		String description = "";
		String category    = "";
		String type        = "";
		String current     = "";
		(void)acp_obj_string(item, "name", &name);
		(void)acp_obj_string(item, "description", &description);
		(void)acp_obj_string(item, "category", &category);
		(void)acp_obj_string(item, "type", &type);
		(void)acp_obj_string(item, "currentValue", &current);
		AcpConfigOption* option = acp_config_options_add(options, id, name, description, category, type, current);
		if (!option) break;
		Object* values = acp_obj_array(item, "options");
		if (values)
		{
			sz value_count = values.get_len();
			if (value_count > (sz)ACP_MAX_CONFIG_OPTION_VALUES) value_count = (sz)ACP_MAX_CONFIG_OPTION_VALUES;
			for (sz v = 0; v < value_count; v++)
			{
				Object* value_obj = values.get_at(v);
				if (!value_obj || !value_obj.is_map() || value_obj.is_null()) continue;
				String value = "";
				if (!acp_obj_string(value_obj, "value", &value) || value.len == 0) continue;
				String value_name = "";
				String value_desc = "";
				(void)acp_obj_string(value_obj, "name", &value_name);
				(void)acp_obj_string(value_obj, "description", &value_desc);
				acp_config_option_add_value(option, options.allocator, value, value_name, value_desc);
			}
		}
		if (option.current_value.len == 0 && option.values.len() > 0)
		{
			ai_str_set(&option.current_value, options.allocator, option.values.get_ref(0).value);
		}
	}
}

fn void acp_parse_legacy_models(AcpConfigOptions* options, Object* result)
{
	if (!options || !result || !result.is_map() || result.is_null()) return;
	Object* models = acp_obj_map(result, "models");
	if (!models) return;
	if (acp_config_options_find(options, "model") != null) return;
	String current = "";
	(void)acp_obj_string(models, "currentModelId", &current);
	Object* available = acp_obj_array(models, "availableModels");
	if (!available && current.len == 0) return;
	AcpConfigOption* option = acp_config_options_add(options, "model", "Model", "", "model", "select", current);
	if (!option) return;
	if (available)
	{
		sz count = available.get_len();
		if (count > (sz)ACP_MAX_CONFIG_OPTION_VALUES) count = (sz)ACP_MAX_CONFIG_OPTION_VALUES;
		for (sz i = 0; i < count; i++)
		{
			Object* item = available.get_at(i);
			if (!item || !item.is_map() || item.is_null()) continue;
			String value = "";
			if (!acp_obj_string(item, "modelId", &value) || value.len == 0) continue;
			String name        = "";
			String description = "";
			(void)acp_obj_string(item, "name", &name);
			(void)acp_obj_string(item, "description", &description);
			acp_config_option_add_value(option, options.allocator, value, name, description);
		}
	}
	if (option.current_value.len == 0 && option.values.len() > 0)
	{
		ai_str_set(&option.current_value, options.allocator, option.values.get_ref(0).value);
	}
}

fn bool acp_result_has_config_options(Object* result)
{
	if (!result || !result.is_map() || result.is_null()) return false;
	if (acp_obj_array(result, "configOptions")) return true;
	if (acp_obj_map(result, "models")) return true;
	return false;
}

fn AcpConfigOptions* acp_parse_result_config_options(Allocator allocator, Object* result)
{
	if (!acp_result_has_config_options(result)) return null;
	AcpConfigOptions* options = acp_config_options_new(allocator);
	Object* array             = acp_obj_array(result, "configOptions");
	if (array) acp_parse_config_option_list(options, array);
	acp_parse_legacy_models(options, result);
	return options;
}