module yun::update;

import std::collections::object;
import std::core::ascii;
import std::encoding::json;
import std::time;
import yun::version;

const String RELEASE_API_URL      = "https://api.github.com/repos/MiguelCock/yun/releases/latest";
const String RELEASE_PAGE_PREFIX  = "https://github.com/MiguelCock/yun/releases/";
const long CHECK_INTERVAL_SECONDS = 24 * 60 * 60;
const long BACKOFF_FIRST_SECONDS  = 60 * 60;
const long BACKOFF_SECOND_SECONDS = 6 * 60 * 60;
const long BACKOFF_MAX_SECONDS    = 24 * 60 * 60;
const int MAX_FAILURE_COUNT       = 3;
const int MAX_RELEASE_TAG_LEN     = 64;
const int MAX_RELEASE_URL_LEN     = 512;

fn long now_seconds()
{
	return (long)(time::now() / (long)1_000_000);
}

struct SemVersion
{
	long major;
	long minor;
	long patch;
	String prerelease;
	bool has_prerelease;
}

fn bool semver_parse_digits(String text, usz* index, long* out)
{
	usz start = *index;
	while (*index < text.len && text[*index] >= '0' && text[*index] <= '9')
	{
		(*index)++;
	}
	if (*index == start) return false;
	if (*index - start > 1 && text[start] == '0') return false;
	long value = 0;
	for (usz i = start; i < *index; i++)
	{
		int digit = (int)(text[i] - '0');
		if (value > (long::max - digit) / 10) return false;
		value = value * 10 + digit;
	}
	*out = value;
	return true;
}

fn bool semver_parse_prerelease(String text, usz start, usz end, String* out)
{
	if (start >= end) return false;
	usz identifier_start    = start;
	bool identifier_numeric = true;
	for (usz i = start; i <= end; i++)
	{
		bool at_end = i == end;
		char c      = at_end ? '.' : text[i];
		if (c == '.')
		{
			if (i == identifier_start) return false;
			if (identifier_numeric && i - identifier_start > 1 && text[identifier_start] == '0') return false;
			identifier_start = i + 1;
			identifier_numeric = true;
			continue;
		}
		if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '-'))
		{
			return false;
		}
		if (c < '0' || c > '9') identifier_numeric = false;
	}
	*out = text[start:end - start];
	return true;
}

fn bool semver_parse_build_metadata(String text, usz start, usz end)
{
	if (start >= end) return false;
	usz identifier_start = start;
	for (usz i = start; i <= end; i++)
	{
		bool at_end = i == end;
		char c      = at_end ? '.' : text[i];
		if (c == '.')
		{
			if (i == identifier_start) return false;
			identifier_start = i + 1;
			continue;
		}
		if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '-'))
		{
			return false;
		}
	}
	return true;
}

<* Parses `vX.Y.Z`, `X.Y.Z`, prerelease and build metadata. Returns false on malformed input. *>
fn bool semver_parse(String text, SemVersion* out)
{
	out.major = 0;
	out.minor = 0;
	out.patch = 0;
	out.prerelease = "";
	out.has_prerelease = false;
	if (text.len == 0) return false;
	usz index = 0;
	if (text[0] == 'v' || text[0] == 'V') index = 1;
	if (!semver_parse_digits(text, &index, &out.major)) return false;
	if (index >= text.len || text[index] != '.') return false;
	index++;
	if (!semver_parse_digits(text, &index, &out.minor)) return false;
	if (index >= text.len || text[index] != '.') return false;
	index++;
	if (!semver_parse_digits(text, &index, &out.patch)) return false;
	if (index == text.len) return true;
	if (text[index] == '-')
	{
		usz start = index + 1;
		usz end   = start;
		while (end < text.len && text[end] != '+') end++;
		if (!semver_parse_prerelease(text, start, end, &out.prerelease)) return false;
		out.has_prerelease = true;
		index = end;
	}
	if (index < text.len && text[index] == '+')
	{
		if (!semver_parse_build_metadata(text, index + 1, text.len)) return false;
		index = text.len;
	}
	return index == text.len;
}

fn bool semver_identifier_numeric(String identifier)
{
	if (identifier.len == 0) return false;
	for (usz i = 0; i < identifier.len; i++)
	{
		if (!ascii::is_digit(identifier[i])) return false;
	}
	return true;
}

fn int semver_compare_numeric_identifier(String a, String b)
{
	usz ai = 0;
	while (ai < a.len && a[ai] == '0') ai++;
	usz bi = 0;
	while (bi < b.len && b[bi] == '0') bi++;
	usz alen = a.len - ai;
	usz blen = b.len - bi;
	if (alen != blen) return alen < blen ? -1 : 1;
	int cmp = a[ai..].compare_to(b[bi..]);
	if (cmp < 0) return -1;
	if (cmp > 0) return 1;
	return 0;
}

fn int semver_compare_prerelease(SemVersion a, SemVersion b)
{
	if (!a.has_prerelease && !b.has_prerelease) return 0;
	if (!a.has_prerelease) return 1;
	if (!b.has_prerelease) return -1;
	usz ai = 0;
	usz bi = 0;
	while (true)
	{
		usz a_end = ai;
		while (a_end < a.prerelease.len && a.prerelease[a_end] != '.') a_end++;
		usz b_end = bi;
		while (b_end < b.prerelease.len && b.prerelease[b_end] != '.') b_end++;
		String a_id = a.prerelease[ai:a_end - ai];
		String b_id = b.prerelease[bi:b_end - bi];
		bool a_num  = semver_identifier_numeric(a_id);
		bool b_num  = semver_identifier_numeric(b_id);
		int cmp     = 0;
		if (a_num && b_num)
		{
			cmp = semver_compare_numeric_identifier(a_id, b_id);
		}
		else if (a_num != b_num)
		{
			cmp = a_num ? -1 : 1;
		}
		else
		{
			int text_cmp = a_id.compare_to(b_id);
			if (text_cmp < 0) cmp = -1;
			if (text_cmp > 0) cmp = 1;
		}
		if (cmp != 0) return cmp;
		bool a_done = a_end >= a.prerelease.len;
		bool b_done = b_end >= b.prerelease.len;
		if (a_done && b_done) return 0;
		if (a_done) return -1;
		if (b_done) return 1;
		ai = a_end + 1;
		bi = b_end + 1;
	}
}

fn int semver_compare(SemVersion a, SemVersion b)
{
	if (a.major != b.major) return a.major < b.major ? -1 : 1;
	if (a.minor != b.minor) return a.minor < b.minor ? -1 : 1;
	if (a.patch != b.patch) return a.patch < b.patch ? -1 : 1;
	return semver_compare_prerelease(a, b);
}

<* Compares two version strings, setting out to -1, 0, or 1. Returns false when either is malformed. *>
fn bool version_compare(String a, String b, int* out)
{
	SemVersion left;
	SemVersion right;
	if (!semver_parse(a, &left) || !semver_parse(b, &right)) return false;
	*out = semver_compare(left, right);
	return true;
}

fn bool version_is_newer(String candidate, String baseline)
{
	int cmp = 0;
	if (!version_compare(candidate, baseline, &cmp)) return false;
	return cmp > 0;
}

fn bool release_url_valid(String url)
{
	if (url.len == 0 || url.len > MAX_RELEASE_URL_LEN) return false;
	if (!url.starts_with(RELEASE_PAGE_PREFIX)) return false;
	for (usz i = 0; i < url.len; i++)
	{
		char c = url[i];
		if (c <= ' ' || (int)c >= 127) return false;
	}
	return true;
}

<* Parses GitHub's latest-release JSON into owned tag and html_url strings. *>
fn bool release_json_parse(Allocator allocator, String json_text, String* out_tag, String* out_url)
{
	*out_tag = "";
	*out_url = "";
	Object*? parsed = json::parse(allocator, json_text);
	if (catch err = parsed) return false;
	Object* obj = parsed;
	String tag  = "";
	String url  = "";
	bool ok     = false;
	if (obj.is_map())
	{
		String? tag_opt = obj.get_string("tag_name");
		String? url_opt = obj.get_string("html_url");
		if (try tag_value = tag_opt)
		{
			if (try url_value = url_opt)
			{
				tag = tag_value;
				url = url_value;
				SemVersion version;
				if (tag.len > 0 && tag.len <= MAX_RELEASE_TAG_LEN && release_url_valid(
					url
				) && semver_parse(tag, &version))
				{
					*out_tag = tag.copy(allocator);
					*out_url = url.copy(allocator);
					ok = true;
				}
			}
		}
	}
	obj.free();
	return ok;
}

fn long update_backoff_seconds(int failures)
{
	if (failures <= 0) return CHECK_INTERVAL_SECONDS;
	if (failures == 1) return BACKOFF_FIRST_SECONDS;
	if (failures == 2) return BACKOFF_SECOND_SECONDS;
	return BACKOFF_MAX_SECONDS;
}

fn int update_next_failures(int failures)
{
	if (failures < 0) return 1;
	if (failures >= MAX_FAILURE_COUNT) return MAX_FAILURE_COUNT;
	return failures + 1;
}

fn bool update_due(long now_sec, long last_check, int failures)
{
	if (last_check <= 0) return true;
	if (last_check > now_sec) return true;
	return now_sec - last_check >= update_backoff_seconds(failures);
}

fn bool update_newer_than_current(String version)
{
	return version_is_newer(version, version::APP_VERSION);
}

fn bool update_dismissed_covers(String dismissed, String version)
{
	if (dismissed.len == 0) return false;
	int cmp = 0;
	if (!version_compare(dismissed, version, &cmp)) return false;
	return cmp >= 0;
}