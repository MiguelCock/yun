module yun::ai;

import std::core::dstring;

fn bool ai_inline_utf8_continuation(char c)
{
	return (((int)c) & 0xC0) == 0x80;
}

<* Returns a UTF-8 safe prefix length no larger than max_bytes. *>
fn usz ai_inline_utf8_prefix_len(String text, usz max_bytes)
{
	if (max_bytes >= text.len) return text.len;
	if (max_bytes == 0) return 0;
	usz n = max_bytes;
	while (n > 0 && ai_inline_utf8_continuation(text[n])) n--;
	return n;
}

<* Returns a UTF-8 safe start index for a suffix of at most max_bytes bytes. *>
fn usz ai_inline_utf8_suffix_start(String text, usz max_bytes)
{
	if (max_bytes >= text.len) return 0;
	if (max_bytes == 0) return text.len;
	usz start = text.len - max_bytes;
	while (start < text.len && ai_inline_utf8_continuation(text[start])) start++;
	return start;
}

fn String ai_inline_truncate_utf8(Allocator allocator, String text, usz max_bytes)
{
	usz n = ai_inline_utf8_prefix_len(text, max_bytes);
	if (n == 0) return "";
	return text[0:n].copy(allocator);
}

fn usz ai_inline_estimated_tokens(usz bytes)
{
	return (bytes + (usz)AI_INLINE_BYTES_PER_TOKEN - 1) / (usz)AI_INLINE_BYTES_PER_TOKEN;
}

fn bool ai_inline_segment_sensitive(String segment)
{
	String[] names = {
		"secret",
		"secrets",
		"credential",
		"credentials",
		"token",
		"tokens",
		"password",
		"passwords",
		"passwd",
		"apikey",
		"key",
		"keys",
		"private",
		"id_rsa",
		"id_dsa",
		"id_ecdsa",
		"id_ed25519",
		"pem",
		"crt",
		"cer",
		"der",
		"p12",
		"pfx",
		"jks",
		"kdbx",
		"ppk",
		"ovpn",
		"keystore",
		"truststore",
		"gpg",
		"asc",
		"netrc",
		"npmrc",
		"pypirc",
		"htpasswd",
	};
	if (segment.len == 0) return false;
	for (usz i = 0; i < names.len; i++)
	{
		if (ai_ci_equals(segment, names[i])) return true;
	}
	return false;
}

fn bool ai_inline_component_skip(String comp)
{
	return ai_ci_equals(
		comp,
		".git"
	) || ai_ci_equals(
		comp,
		".yun"
	) || ai_ci_equals(
		comp,
		".ssh"
	) || ai_ci_equals(comp, ".gnupg") || ai_ci_equals(comp, ".aws") || ai_ci_equals(comp, ".kube");
}

fn bool ai_inline_has_skipped_component(String path)
{
	usz start = 0;
	for (usz i = 0; i <= path.len; i++)
	{
		bool sep = i == path.len || path[i] == '/' || path[i] == '\\';
		if (!sep) continue;
		usz len = i - start;
		if (len > 0 && ai_inline_component_skip(path[start:len])) return true;
		start = i + 1;
	}
	return false;
}

fn usz ai_inline_basename_start(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	return start;
}

<* Returns true for .git/.yun metadata, secret files, keys, certs, and credentials. *>
fn bool ai_inline_is_secret_path(String path)
{
	if (path.len == 0) return true;
	if (ai_inline_has_skipped_component(path)) return true;
	usz base_start = ai_inline_basename_start(path);
	String base    = path[base_start:path.len - base_start];
	if (base.len == 0) return true;
	if (ai_ci_starts_with(base, ".env")) return true;
	if (ai_ci_equals(
		base,
		"auth.json"
	) || ai_ci_equals(base, ".git-credentials") || ai_ci_equals(base, "service-account.json")) return true;
	if (ai_ci_starts_with(
		base,
		"id_rsa"
	) || ai_ci_starts_with(
		base,
		"id_dsa"
	) || ai_ci_starts_with(base, "id_ecdsa") || ai_ci_starts_with(base, "id_ed25519"))
	{
		return true;
	}
	usz segment_start = 0;
	for (usz i = 0; i <= base.len; i++)
	{
		bool sep = i == base.len || base[i] == '.' || base[i] == '_' || base[i] == '-';
		if (!sep) continue;
		if (i > segment_start && ai_inline_segment_sensitive(base[segment_start:i - segment_start])) return true;
		segment_start = i + 1;
	}
	return false;
}

fn bool ai_inline_has_parent_component(String path)
{
	usz start = 0;
	for (usz i = 0; i <= path.len; i++)
	{
		bool sep = i == path.len || path[i] == '/' || path[i] == '\\';
		if (!sep) continue;
		usz len = i - start;
		if (len == 2 && path[start] == '.' && path[start + 1] == '.') return true;
		start = i + 1;
	}
	return false;
}

fn String ai_inline_trim_root_prefix(String root)
{
	usz end = root.len;
	while (end > 0 && (root[end - 1] == '/' || root[end - 1] == '\\')) end--;
	return root[0:end];
}

<* Lexically checks whether an absolute path lies under project_root without .. escapes. *>
fn bool ai_inline_path_within_root(String project_root, String path)
{
	if (project_root.len == 0 || path.len == 0) return false;
	if (ai_inline_has_parent_component(path)) return false;
	String root = ai_inline_trim_root_prefix(project_root);
	if (root.len == 0)
	{
		if (project_root.len > 0 && (project_root[0] == '/' || project_root[0] == '\\'))
		{
			return path.len > 0 && (path[0] == '/' || path[0] == '\\');
		}
		return false;
	}
	if (path.len < root.len) return false;
	for (usz i = 0; i < root.len; i++)
	{
		char a = path[i];
		char b = root[i];
		if (a == '\\') a = '/';
		if (b == '\\') b = '/';
		if (a != b) return false;
	}
	if (path.len == root.len) return true;
	char next = path[root.len];
	return next == '/' || next == '\\';
}

fn String ai_inline_display_path(Allocator allocator, String project_root, String path)
{
	if (ai_inline_path_within_root(project_root, path))
	{
		String root = ai_inline_trim_root_prefix(project_root);
		usz start   = root.len;
		if (start < path.len && (path[start] == '/' || path[start] == '\\')) start++;
		if (start < path.len) return path[start:path.len - start].copy(allocator);
	}
	return path.len > 0 ? path.copy(allocator) : "".copy(allocator);
}

fn String ai_inline_display_path_view(String project_root, String path)
{
	if (ai_inline_path_within_root(project_root, path))
	{
		String root = ai_inline_trim_root_prefix(project_root);
		usz start   = root.len;
		if (start < path.len && (path[start] == '/' || path[start] == '\\')) start++;
		if (start < path.len) return path[start:path.len - start];
	}
	return path;
}

fn void ai_inline_append_bounded_prefix(DString* out, String text, usz max_bytes, usz* remaining)
{
	if (text.len == 0 || max_bytes == 0 || *remaining == 0) return;
	usz cap = max_bytes < *remaining ? max_bytes : *remaining;
	usz n   = ai_inline_utf8_prefix_len(text, cap);
	if (n == 0) return;
	out.append_bytes(text.ptr[0:n]);
	*remaining -= n;
}

fn void ai_inline_append_bounded_suffix(DString* out, String text, usz max_bytes, usz* remaining)
{
	if (text.len == 0 || max_bytes == 0 || *remaining == 0) return;
	usz cap   = max_bytes < *remaining ? max_bytes : *remaining;
	usz start = ai_inline_utf8_suffix_start(text, cap);
	if (start >= text.len) return;
	usz len = text.len - start;
	out.append_bytes(text.ptr[start:len]);
	*remaining -= len;
}

fn bool ai_inline_append_label(DString* out, String label, usz* remaining)
{
	if (*remaining <= label.len + 8) return false;
	out.append_string(label);
	*remaining -= label.len;
	return true;
}

fn bool ai_inline_open_file_before(AiInlineOpenFile a, AiInlineOpenFile b, String project_root)
{
	String ap = ai_inline_display_path_view(project_root, a.path);
	String bp = ai_inline_display_path_view(project_root, b.path);
	return ap.compare_to(bp) < 0;
}

fn bool ai_inline_diag_severity_name(int severity, String* out)
{
	switch (severity)
	{
		case 1:
			*out = "error";
			return true;
		case 2:
			*out = "warning";
			return true;
		case 3:
			*out = "info";
			return true;
		case 4:
			*out = "hint";
			return true;
		default:
			*out = "diagnostic";
			return true;
	}
}