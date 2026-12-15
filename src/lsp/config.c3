module yun::lsp;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::core::mem::alloc;
import yun::language;

fn void Lsp.set_root(&self, String root)
{
	self.shutdown_all();
	self.root_uri = path_to_uri(self.allocator, root);
	self.has_root = true;
}

fn String lsp_language_for_path(String path)
{
	return language::lsp_for_path(path);
}

fn String lsp_default_command(String language)
{
	return language::lsp_command(language);
}

fn void lsp_split_command(Allocator allocator, String command, List{String}* out)
{
	DString current;
	current.init(allocator, command.len);
	bool has_current = false;

	usz i = 0;
	while (i < command.len)
	{
		char c = command[i];
		if (c == ' ' || c == '\t' || c == '\n' || c == '\r')
		{
			if (has_current)
			{
				out.push(current.str_view().copy(allocator));
				current.clear();
				has_current = false;
			}
			i++;
			continue;
		}
		if (c == '"' || c == '\'')
		{
			char quote = c;
			has_current = true;
			i++;
			while (i < command.len && command[i] != quote)
			{
				char ch = command[i];
				if (ch == '\\' && quote == '"' && i + 1 < command.len)
				{
					i++;
					ch = command[i];
				}
				current.append_char(ch);
				i++;
			}
			if (i < command.len) i++;
			continue;
		}
		has_current = true;
		current.append_char(c);
		i++;
	}

	if (has_current)
	{
		out.push(current.str_view().copy(allocator));
	}
	current.free();
}

fn LspClient* Lsp.client_for(&self, String language)
{
	for (sz i = 0; i < self.clients.len(); i++)
	{
		if (self.clients[i].language.compare_to(language) == 0) return self.clients[i];
	}
	return null;
}

fn LspClient* Lsp.ensure_client(&self, String language)
{
	LspClient* existing = self.client_for(language);
	if (existing) return existing;
	if (!self.has_root) return null;
	if (self.config && !self.config.lsp_enabled) return null;

	String command = "";
	if (self.config) command = self.config.lsp_command(language);
	if (command.len == 0) command = lsp_default_command(language);
	if (command.len == 0) return null;

	LspClient* client = alloc::new(self.allocator, LspClient);
	client.init(self.allocator, language, self.root_uri);

	bool spawned = false;
	@pool()
	{
		List{String} argv;
		argv.init(tmem);
		lsp_split_command(tmem, command, &argv);
		if (argv.len() > 0) spawned = client.spawn(argv.entries[0:argv.len()]);
	};
	if (!spawned)
	{
		client.status = LspStatus.ERROR;
		client.init_failures = 1;
		self.clients.push(client);
		return null;
	}
	if (!client.start_threads())
	{
		client.stop();
		client.status = LspStatus.ERROR;
		client.init_failures = 1;
		self.clients.push(client);
		return null;
	}

	@pool()
	{
		Object* params = lsp_initialize_params(tmem, self.root_uri);
		(void)client.send_request("initialize", params);
	};
	if (client.status == LspStatus.ERROR)
	{
		client.init_failures = 1;
		self.clients.push(client);
		return null;
	}
	client.status = LspStatus.STARTING;
	self.clients.push(client);
	return client;
}

fn sz Lsp.doc_index(&self, String path)
{
	for (sz i = 0; i < self.docs.len(); i++)
	{
		if (self.docs[i].path.compare_to(path) == 0) return i;
	}
	return -1;
}