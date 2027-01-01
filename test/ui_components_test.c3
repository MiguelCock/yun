module yun::ui @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;

fn void test_component_registry_descriptors_are_complete_and_unique()
{
	assert(component_descriptor_count() == (int)ComponentKind.COUNT);
	for (int i = 0; i < (int)ComponentKind.COUNT; i++)
	{
		ComponentKind kind       = (ComponentKind)i;
		ComponentDescriptor desc = component_descriptor(kind);
		assert(desc.kind == kind);
		assert(desc.name.len > 0);
		assert(desc.states != 0);
		assert((desc.states & COMPONENT_STATES_ALL) == desc.states);
		for (int j = i + 1; j < (int)ComponentKind.COUNT; j++)
		{
			assert(desc.name.compare_to(component_descriptor((ComponentKind)j).name) != 0);
		}
		ComponentKind found;
		assert(component_kind_by_name(desc.name, &found));
		assert(found == kind);
	}
	ComponentDescriptor button = component_descriptor(ComponentKind.BUTTON);
	assert(button.focusable);
	assert(button.states == COMPONENT_STATES_ALL);
	ComponentDescriptor toggle = component_descriptor(ComponentKind.TOGGLE);
	assert(toggle.togglable);
	ComponentDescriptor field = component_descriptor(ComponentKind.TEXT_FIELD);
	assert(field.editable && field.focusable);
	ComponentDescriptor scroll = component_descriptor(ComponentKind.SCROLL_AREA);
	assert(scroll.scrollable);
	ComponentDescriptor tip = component_descriptor(ComponentKind.TOOLTIP);
	assert(tip.layer == InteractionLayer.TOOLTIP);
	assert(tip.states == COMPONENT_STATE_REST);
	ComponentDescriptor dialog = component_descriptor(ComponentKind.DIALOG);
	assert(dialog.layer == InteractionLayer.OVERLAY && dialog.focusable);
	ComponentKind ignored;
	assert(!component_kind_by_name("nope", &ignored));
	assert(component_descriptor(ComponentKind.BUTTON).name.compare_to("button") == 0);
}

fn void test_control_state_extended_precedence_and_inputs()
{
	assert(control_state_from({ .dragging = true }) == ControlState.DRAG);
	assert(control_state_from({ .dragging = true, .pressed = true }) == ControlState.DRAG);
	assert(control_state_from({ .error = true }) == ControlState.ERROR);
	assert(control_state_from({ .error = true, .hovered = true }) == ControlState.ERROR);
	assert(control_state_from({ .loading = true }) == ControlState.LOADING);
	assert(control_state_from({ .loading = true, .error = true }) == ControlState.LOADING);
	assert(control_state_from({ .disabled = true, .loading = true }) == ControlState.DISABLED);
	assert(control_state_from({ .pressed = true, .hovered = true }) == ControlState.PRESSED);

	Rect r           = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	RLVector2 inside = { 20.0f, 30.0f };
	Control control;
	control.update(r, control_input(inside, false, false, false, true, false, false, false, false, true, false));
	assert(control.error && control.state == ControlState.ERROR);
	control.update(r, control_input(inside, false, false, false, true, false, false, false, false, false, true));
	assert(control.loading && control.state == ControlState.LOADING);
	control.update(r, control_input(inside, false, false, false, true, false, false, false, true, false, false));
	assert(control.dragging && control.state == ControlState.DRAG);

	RLColor normal   = { 1, 2, 3, 4 };
	RLColor hover    = { 5, 6, 7, 8 };
	RLColor pressed  = { 9, 10, 11, 12 };
	RLColor disabled = { 13, 14, 15, 16 };
	assert(control_fill(ControlState.DRAG, normal, hover, pressed, disabled)[0] == 9);
	assert(control_fill(ControlState.ERROR, normal, hover, pressed, disabled)[0] == 1);
	assert(control_fill(ControlState.LOADING, normal, hover, pressed, disabled)[0] == 13);
	assert(control_text(ControlState.LOADING, normal, disabled)[0] == 13);
	assert(control_text(ControlState.ERROR, normal, disabled)[0] == 1);
}

fn void test_component_style_semantic_tokens_and_contrast()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	String[] presets = { "classic", "paper", "blueprint", "terminal" };
	ControlState[] states = {
		ControlState.NORMAL,
		ControlState.HOVER,
		ControlState.PRESSED,
		ControlState.FOCUSED,
		ControlState.SELECTED,
		ControlState.TOGGLED,
		ControlState.DISABLED,
		ControlState.DRAG,
		ControlState.ERROR,
		ControlState.LOADING,
	};
	for (int ti = 0; ti < theme::count(); ti++)
	{
		theme::set_index(ti);
		for (usz pi = 0; pi < presets.len; pi++)
		{
			skin::set_preset(presets[pi], settings::SettingLayer.PROJECT);
			style::sync_chrome();
			Theme* t           = theme::current();
			ComponentStyle cs  = component_style();
			ButtonStyle button = button_style();
			ChipStyle chip     = chip_style();
			ListRowStyle row   = list_row_style();
			assert(test_support::color_same_rgba(cs.normal, t.control_bg));
			assert(test_support::color_same_rgba(cs.hover, t.control_hover));
			assert(test_support::color_same_rgba(cs.selected, t.control_selected));
			assert(test_support::color_same_rgba(cs.focus, t.focus_ring));
			assert(test_support::color_same_rgba(button.error, t.control_bg));
			assert(test_support::color_same_rgba(chip.error, t.control_bg));
			assert(test_support::color_same_rgba(row.error, t.control_bg));
			for (usz si = 0; si < states.len; si++)
			{
				ControlState state = states[si];
				RLColor fill       = component_fill(state, cs);
				RLColor text       = component_text_color(state, cs);
				assert(fill[3] == 255);
				assert(text[3] == 255);
				if (state == ControlState.ERROR)
				{
					assert(theme::contrast(text, fill) >= 4.5f);
					assert(theme::contrast(button_text_color(state, button), button_fill(state, button)) >= 4.5f);
					assert(theme::contrast(chip_text_color(state, chip), chip_fill(state, chip)) >= 4.5f);
					assert(theme::contrast(list_row_text_color(state, row), list_row_fill(state, row)) >= 4.5f);
				}
				if (state == ControlState.LOADING)
				{
					assert(theme::contrast(text, fill) >= 3.2f);
				}
				if (state == ControlState.SELECTED || state == ControlState.TOGGLED)
				{
					assert(theme::contrast(text, fill) >= 4.5f);
				}
				if (state == ControlState.DISABLED)
				{
					assert(test_support::color_same_rgba(text, t.control_text_disabled));
				}
			}
		}
	}
}

fn void test_component_style_scales_with_ui_scale()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	set_ui_scale(1.0f);
	set_dpi(1.0f, 1.0f);
	ComponentStyle base = component_style();
	assert(base.padding_x == pxf(8.0f));
	assert(base.gap == pxf(6.0f));
	TextFieldStyle field = text_field_style();
	assert(test_support::color_same_rgba(field.selection, theme::current().editor_selection));
	set_ui_scale(1.5f);
	ComponentStyle scaled = component_style();
	assert(math::is_approx(scaled.padding_x, base.padding_x * 1.5f, 0.001f));
	assert(math::is_approx(scaled.radius, base.radius * 1.5f, 0.001f));
	set_ui_scale(1.0f);
}