module yun::malformed_input @test;

import yun::lsp;

fn void test_jsonrpc_rejects_malformed_headers_and_lengths()
{
	@pool()
	{
		char[] empty = { };
		usz consumed = 123;
		String? none = lsp::jsonrpc_try_parse(empty, &consumed);
		bool failed  = false;
		if (catch err = none) failed = true;
		assert(failed);
		assert(consumed == 0);

		String partial_header = "Content-Length: 7\r\n";
		consumed = 0;
		String? partial = lsp::jsonrpc_try_parse(partial_header.ptr[0:partial_header.len], &consumed);
		failed = false;
		if (catch err = partial) failed = true;
		assert(failed);
		assert(consumed == 0);

		String header_only = "Content-Length: 7\r\n\r\n";
		consumed = 0;
		String? no_body = lsp::jsonrpc_try_parse(header_only.ptr[0:header_only.len], &consumed);
		failed = false;
		if (catch err = no_body) failed = true;
		assert(failed);
		assert(consumed == 0);

		String partial_body = "Content-Length: 7\r\n\r\n{\"a\":";
		consumed = 0;
		String? short_body = lsp::jsonrpc_try_parse(partial_body.ptr[0:partial_body.len], &consumed);
		failed = false;
		if (catch err = short_body) failed = true;
		assert(failed);
		assert(consumed == 0);

		String lf_only = "Content-Length: 7\n\n{\"a\":1}";
		consumed = 0;
		String? lf_frame = lsp::jsonrpc_try_parse(lf_only.ptr[0:lf_only.len], &consumed);
		failed = false;
		if (catch err = lf_frame) failed = true;
		assert(failed);
		assert(consumed == 0);

		String valid_header = "Content-Type: application/vscode-jsonrpc\r\nContent-Length: 7\r\n\r\n";
		String valid        = string::format(tmem, "%s{\"a\":1}", valid_header);
		consumed = 0;
		String? valid_body = lsp::jsonrpc_try_parse(valid.ptr[0:valid.len], &consumed);
		failed = false;
		if (catch err = valid_body)
		{
			failed = true;
		}
		else
		{
			String body = valid_body;
			assert(body.compare_to("{\"a\":1}") == 0);
		}
		assert(!failed);
		assert(consumed == valid.len);

		String zero_header = "Content-Length: 0\r\n\r\n";
		consumed = 0;
		String? zero_body = lsp::jsonrpc_try_parse(zero_header.ptr[0:zero_header.len], &consumed);
		failed = false;
		if (catch err = zero_body)
		{
			failed = true;
		}
		else
		{
			String body = zero_body;
			assert(body.len == 0);
		}
		assert(!failed);
		assert(consumed == zero_header.len);

		String max_header = "Content-Length: 134217728\r\n\r\n";
		consumed = 0;
		String? max_frame = lsp::jsonrpc_try_parse(max_header.ptr[0:max_header.len], &consumed);
		failed = false;
		if (catch err = max_frame) failed = true;
		assert(failed);
		assert(consumed == 0);

		String[] malformed_headers = {
			"content-length: 2\r\n\r\n",
			"X-Test: 1\r\n\r\n",
			"Content-Length: abc\r\n\r\n",
			"Content-Length: -1\r\n\r\n",
			"Content-Length: 134217729\r\n\r\n",
			"Content-Length: 18446744073709551616\r\n\r\n",
			"Content-Length: 99999999999999999999999999999\r\n\r\n"
		};
		foreach (String header : malformed_headers)
		{
			String frame = string::format(tmem, "%s{}", header);
			consumed = 0;
			String? bad = lsp::jsonrpc_try_parse(frame.ptr[0:frame.len], &consumed);
			failed = false;
			if (catch err = bad) failed = true;
			assert(failed, "malformed JSON-RPC header was accepted: %s", header);
			assert(consumed == header.len, "unexpected consumed length for header: %s", header);
		}
	};
}