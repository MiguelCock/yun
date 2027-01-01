# Upstream and local patch

Source: https://github.com/c3lang/vendor/tree/bd2c68640b998edeaabfc8f405e1920296311d88/libraries/vulkan.c3l

Local patch: removed `linked-libraries` entries from `manifest.json` so Yun can keep
runtime Vulkan loading (`std::gfx::load_vulkan()` plus dynamic proc lookup) without a
link-time Vulkan dependency or a Vulkan dev package at build time. The bindings'
types, structs, constants, and declarations are otherwise unmodified.
