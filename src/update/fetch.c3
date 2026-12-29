module yun::update;

import std::atomic::types;
import std::core::dstring;
import std::os::env;
import std::os::posix;
import std::os::process;
import std::thread;
import std::thread::channel;
import std::time::clock;
import yun::version;

const int POLL_MS            = 2;
const int FETCH_TIMEOUT_MS   = 15000;
const int READ_CHUNK         = 4096;
const int MAX_RESPONSE_BYTES = 1048576;
const int MAX_STDERR_BYTES   = 4096;

enum UpdateEvent : int
{
	NONE,
	MANUAL_AVAILABLE,
	MANUAL_UP_TO_DATE,
	MANUAL_FAILED,
}

enum UpdateManualResult : int
{
	STARTED,
	DISABLED,
	BUSY,
	FAILED,
}

struct UpdateFetchResult
{
	bool ok;
	String tag;
	String url;
	String error;
}

struct UpdateCheck
{
	Allocator allocator;
	Thread worker;
	bool worker_running;
	bool active_manual;
	Atomic{bool} cancel;
	UnboundedChannel{UpdateFetchResult}* results;
	String last_error;
	String curl_path;
	Process opener;
	bool opener_active;
}

fn void update_result_free(UpdateFetchResult* result)
{
	if (result.tag.len > 0) result.tag.free(mem);
	if (result.url.len > 0) result.url.free(mem);
	if (result.error.len > 0) result.error.free(mem);
	result.tag = "";
	result.url = "";
	result.error = "";
}

fn void update_set_error(UpdateCheck* self, String message)
{
	if (self.last_error.len > 0) self.last_error.free(self.allocator);
	self.last_error = message.len > 0 ? message.copy(self.allocator) : "";
}

fn void update_set_result_error(UpdateFetchResult* result, String message)
{
	if (result.error.len > 0) result.error.free(mem);
	result.error = message.copy(mem);
}

fn int update_drain_process(Process* process, DString* out, DString* err, bool* oversized)
{
	char[READ_CHUNK] chunk;
	while (true)
	{
		sz? read = process.read_stdout(&chunk[0], (sz)chunk.len);
		sz got   = 0;
		if (try value = read) got = value;
		if (got <= 0) break;
		if ((sz)out.len() + got > MAX_RESPONSE_BYTES)
		{
			*oversized = true;
			break;
		}
		out.append_string((String)chunk[0:got]);
	}
	while (true)
	{
		sz? read = process.read_stderr(&chunk[0], (sz)chunk.len);
		sz got   = 0;
		if (try value = read) got = value;
		if (got <= 0) break;
		if ((sz)err.len() + got > MAX_STDERR_BYTES)
		{
			sz room = MAX_STDERR_BYTES - (sz)err.len();
			if (room > 0) err.append_string((String)chunk[0:room]);
		}
		else
		{
			err.append_string((String)chunk[0:got]);
		}
	}
	return 0;
}

fn bool update_fetch_release(UpdateCheck* self, UpdateFetchResult* result)
{
	result.ok = false;
	result.tag = "";
	result.url = "";
	result.error = "";
	DString user_agent_text;
	user_agent_text.init(self.allocator);
	user_agent_text.append_string("User-Agent: Yun/");
	user_agent_text.append_string(version::APP_VERSION);
	String user_agent = user_agent_text.str_view();
	String curl_exe   = self.curl_path.len > 0 ? self.curl_path : "curl";
	String[] argv = {
		curl_exe,
		"--fail",
		"--silent",
		"--show-error",
		"--location",
		"--max-redirs",
		"3",
		"--connect-timeout",
		"5",
		"--max-time",
		"10",
		"--max-filesize",
		"1048576",
		"--proto",
		"=https",
		"--header",
		"Accept: application/vnd.github+json",
		"--header",
		"X-GitHub-Api-Version: 2022-11-28",
		"--header",
		user_agent,
		"--url",
		RELEASE_API_URL,
	};
	process::SpawnOptions options = process::SpawnOptions.INHERIT_ENV | process::SpawnOptions.ASYNC_OUTPUT;
	$if env::WIN32:
		options = options | process::SpawnOptions.NO_WINDOW;
	$endif
	Process? spawned = process::spawn(argv, options, { }, process::CAPTURE, process::CAPTURE, process::CAPTURE);
	user_agent_text.free();
	if (catch err = spawned)
	{
		update_set_result_error(result, "Could not start curl; install curl to check for updates");
		return false;
	}
	Process process = spawned;
	defer (void)process.destroy();
	DString out;
	out.init(self.allocator);
	defer out.free();
	DString err;
	err.init(self.allocator);
	defer err.free();
	Clock start    =  clock::now();
	bool alive     =  true;
	bool timed_out =  false;
	bool cancelled =  false;
	bool oversized =  false;
	int exit_code  = -1;
	while (true)
	{
		(void)update_drain_process(&process, &out, &err, &oversized);
		if (oversized)
		{
			(void)process.terminate();
			break;
		}
		$if env::WIN32:
			bool? running = process.is_running();
			if (try value = running)
			{
				alive = value;
			}
			else
			{
				alive = false;
			}
			if (!alive) break;
		$else
			int status = 0;
			int child  = (int)process.child;
			int waited = child > 0 ? (int)posix::waitpid(child, &status, posix::WNOHANG) : -1;
			if (waited == 0)
			{
				alive = true;
			}
			else
			{
				if (waited == child)
				{
					exit_code = posix::wIFEXITED(status) ? (int)posix::wEXITSTATUS(status) : 1;
				}
				else
				{
					exit_code = -1;
				}
				process.return_status = exit_code;
				process.child = 0;
				process.is_alive = false;
				alive = false;
			}
			if (!alive) break;
		$endif
		if (self.cancel.load())
		{
			cancelled = true;
			(void)process.terminate();
			break;
		}
		if (start.to_now().to_ms() > FETCH_TIMEOUT_MS)
		{
			timed_out = true;
			(void)process.terminate();
			break;
		}
		thread::sleep_ms(POLL_MS);
	}
	if (cancelled)
	{
		$if env::WIN32:
			(void)process.terminate();
			(void)process.join();
		$else
			int child = (int)process.child;
			if (child > 0)
			{
				int status = 0;
				(void)posix::waitpid(child, &status, 0);
				process.child = 0;
				process.is_alive = false;
			}
		$endif
		return false;
	}
	if (oversized || timed_out)
	{
		$if env::WIN32:
			(void)process.join();
		$else
			int child = (int)process.child;
			if (child > 0)
			{
				int status = 0;
				(void)posix::waitpid(child, &status, 0);
				process.child = 0;
				process.is_alive = false;
			}
		$endif
		if (oversized)
		{
			update_set_result_error(result, "Release response too large");
		}
		else
		{
			update_set_result_error(result, "Update check timed out");
		}
		return false;
	}
	(void)update_drain_process(&process, &out, &err, &oversized);
	if (oversized)
	{
		update_set_result_error(result, "Release response too large");
		return false;
	}
	$if env::WIN32:
		int? joined = process.join();
		if (try value = joined) exit_code = (int)value;
	$else
		if (process.child != 0)
		{
			int status = 0;
			(void)posix::waitpid(process.child, &status, 0);
			exit_code = posix::wIFEXITED(status) ? (int)posix::wEXITSTATUS(status) : 1;
			process.child = 0;
			process.is_alive = false;
		}
	$endif
	if (exit_code != 0)
	{
		update_set_result_error(result, "Update check failed");
		return false;
	}
	String tag = "";
	String url = "";
	if (!release_json_parse(self.allocator, out.str_view(), &tag, &url))
	{
		update_set_result_error(result, "Invalid release response");
		return false;
	}
	result.ok = true;
	result.tag = tag;
	result.url = url;
	return true;
}

fn int update_worker_main(void* arg)
{
	UpdateCheck* self        = (UpdateCheck*)arg;
	UpdateFetchResult result = { };
	(void)update_fetch_release(self, &result);
	if (self.cancel.load())
	{
		update_result_free(&result);
		return 0;
	}
	if (self.results != null)
	{
		if (catch err = self.results.push(result))
		{
			update_result_free(&result);
		}
	}
	return 0;
}