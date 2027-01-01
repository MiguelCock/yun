module yun::ui @test;

import std::core::dstring;
import std::math::geometry;
import yun::test_semantics_helpers;
import yun::test_support;

fn void test_semantic_text_strict_utf8_and_bounded_excerpts()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		interaction_reset();
		assert(test_semantics_helpers::semantic_test_value("ab\xE2\x82").compare_to("ab") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\xF0\x9F\x92").compare_to("ab") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\xC0\xAFcd").compare_to("abcd") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\xE0\x80\xAFcd").compare_to("abcd") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\xF0\x80\x80\xAFcd").compare_to("abcd") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\xED\xA0\x80cd").compare_to("abcd") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\xF4\x90\x80\x80cd").compare_to("abcd") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\xE2\x28\xA1cd").compare_to("ab(cd") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\x80cd").compare_to("abcd") == 0);
		assert(test_semantics_helpers::semantic_test_value("ab\xFFcd").compare_to("abcd") == 0);
		assert(test_semantics_helpers::semantic_test_value("he\"llo\x1b[31m!\t").compare_to("he\"llo!") == 0);
		assert(test_semantics_helpers::semantic_test_value("caf\xC3\xA9 \xE2\x82\xAC \xF0\x9F\x98\x80")
			.compare_to("café € 😀") == 0);
		assert(test_semantics_helpers::semantic_test_value("x\xEF\xBF\xBDy").compare_to("x\xEF\xBF\xBDy") == 0);
		String[] invalid_cases = {
			"\xE2",
			"\xE2\x82",
			"\xF0\x9F",
			"\xF0\x9F\x92",
			"\xC0",
			"\xC0\xAF",
			"\xE0\x80\xAF",
			"\xED\xA0\x80",
			"\xF4\x90\x80\x80",
			"\xF5\x80\x80\x80",
			"\x80\x80\xFF\xFF",
		};
		for (usz i = 0; i < invalid_cases.len; i++)
		{
			String out = test_semantics_helpers::semantic_test_value(invalid_cases[i]);
			assert(out.len == 0);
		}
		char[6] small = { };
		String emoji  = "abc\xF0\x9F\x98\x80xyz";
		int small_len = semantic_copy_clean(&small[0], 6, emoji);
		assert(small_len == 3);
		assert(semantic_node_text(&small[0], small_len).compare_to("abc") == 0);
		char[4] small2 = { };
		int small2_len = semantic_copy_clean(&small2[0], 4, "éé");
		assert(small2_len == 2);
		assert(semantic_node_text(&small2[0], small2_len).compare_to("é") == 0);
		assert(semantic_utf8_excerpt_len("abc\xF0\x9F\x98\x80def", 4) == 3);
		assert(semantic_utf8_excerpt_len("abc\xF0\x9F\x98\x80def", 5) == 3);
		assert(semantic_utf8_excerpt_len("abc\xF0\x9F\x98\x80def", 7) == 7);
		assert(semantic_utf8_excerpt_len("éé", 3) == 2);
		assert(semantic_utf8_excerpt_len("éé", 4) == 4);
		assert(semantic_utf8_excerpt_len("\x1b[31mab", 2) == 0);
		assert(semantic_utf8_excerpt_len("\x1b[31mab", 5) == 5);
	};
}

fn void test_semantic_text_dump_escaping_and_deterministic_signature()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		interaction_reset();
		WidgetId id = interaction_widget_id((uint)InteractionLayer.PANEL, 9201);
		SemanticOptions options = semantic_node_options(
			id,
			SemanticRole.BUTTON,
			"A\"B\\C",
			{ 1.0f, 2.0f, 30.0f, 20.0f }
		);
		options.key = "k\"1";
		options.value = "v\"al\tue";
		options.hint = "h\"int";
		options.actions = SEMANTIC_ACTION_ACTIVATE;
		assert(semantic_register(options));
		String text = semantic_dump_text(tmem);
		assert(text.contains("k\\\"1"));
		assert(text.contains("A\\\"B\\\\C"));
		assert(text.contains("v\\\"al ue"));
		assert(!text.contains("A\"B\\C"));
		DString escaped;
		escaped.init(tmem, 64);
		_semantic_text_escape(&escaped, "a\"b\\c\nd\te\x01f");
		String escaped_view = escaped.str_view().copy(tmem);
		escaped.free();
		assert(escaped_view.compare_to("a\\\"b\\\\c\\nd\\te\\x01f") == 0);

		interaction_reset();
		WidgetId a         = interaction_widget_id((uint)InteractionLayer.PANEL, 9301);
		WidgetId b         = interaction_widget_id((uint)InteractionLayer.PANEL, 9302);
		WidgetId c         = interaction_widget_id((uint)InteractionLayer.PANEL, 9303);
		SemanticOptions oa = semantic_node_options(a, SemanticRole.PANEL, "A", { 0.0f, 0.0f, 10.0f, 10.0f });
		oa.key = "a";
		oa.order = 1;
		SemanticOptions ob = semantic_node_options(b, SemanticRole.BUTTON, "B", { 0.0f, 0.0f, 10.0f, 10.0f });
		ob.key = "b";
		ob.parent = a;
		ob.order = 2;
		ob.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
		SemanticOptions oc = semantic_node_options(c, SemanticRole.TEXT, "C", { 0.0f, 0.0f, 10.0f, 10.0f });
		oc.key = "c";
		oc.parent = a;
		oc.order = 3;
		assert(semantic_register(oa) && semantic_register(ob) && semantic_register(oc));
		ulong sig1   = semantic_tree_signature();
		String json1 = semantic_dump_json(tmem);
		interaction_reset();
		assert(semantic_register(oc) && semantic_register(oa) && semantic_register(ob));
		ulong sig2   = semantic_tree_signature();
		String json2 = semantic_dump_json(tmem);
		assert(sig1 == sig2);
		assert(json1.compare_to(json2) == 0);
	};
}