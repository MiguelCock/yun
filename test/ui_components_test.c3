module yun::ui @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;

fn void test_component_registry_descriptors_are_complete_and_relevant()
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
		if (!desc.focusable) assert((desc.states & COMPONENT_STATE_FOCUSED) == 0);
		for (int j = i + 1; j < (int)ComponentKind.COUNT; j++)
		{
			assert(desc.name.compare_to(component_descriptor((ComponentKind)j).name) != 0);
		}
		ComponentKind found;
		assert(component_kind_by_name(desc.name, &found));
		assert(found == kind);
	}
	ComponentDescriptor button = component_descriptor(ComponentKind.BUTTON);
	assert(button.focusable && button.togglable && !button.editable);
	assert(button.states == COMPONENT_STATES_ALL);
	ComponentDescriptor chip = component_descriptor(ComponentKind.CHIP);
	assert(chip.focusable && chip.togglable && chip.states == COMPONENT_STATES_ALL);
	ComponentDescriptor row = component_descriptor(ComponentKind.LIST_ROW);
	assert(row.focusable && !row.togglable && !row.editable);
	assert((row.states & COMPONENT_STATE_SELECTED) != 0);
	assert((row.states & COMPONENT_STATE_TOGGLED) == 0);
	ComponentDescriptor chooser = component_descriptor(ComponentKind.CHOOSER_ROW);
	assert(!chooser.editable && !chooser.togglable && !chooser.focusable);
	assert(chooser.layer == InteractionLayer.POPUP);
	ComponentDescriptor menu = component_descriptor(ComponentKind.MENU_ITEM);
	assert(menu.focusable && !menu.editable && !menu.togglable);
	assert((menu.states & COMPONENT_STATE_FOCUSED) != 0);
	assert((menu.states & COMPONENT_STATE_DRAG) == 0);
	ComponentDescriptor field = component_descriptor(ComponentKind.TEXT_FIELD);
	assert(field.editable && field.focusable && field.states == COMPONENT_STATES_BASE);
	ComponentDescriptor scroll = component_descriptor(ComponentKind.SCROLL_AREA);
	assert(scroll.scrollable && !scroll.focusable);
	ComponentDescriptor tip = component_descriptor(ComponentKind.TOOLTIP);
	assert(tip.layer == InteractionLayer.TOOLTIP);
	assert(tip.states == COMPONENT_STATE_REST);
	ComponentKind ignored;
	assert(!component_kind_by_name("nope", &ignored));
	assert(component_descriptor(ComponentKind.BUTTON).name.compare_to("button") == 0);
}

fn void test_component_update_for_uses_descriptor_capabilities()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	WidgetId chooser_id      = interaction_widget_id((uint)InteractionLayer.POPUP, 401);
	Rect bounds              = { .x = 0.0f, .y = 0.0f, .width = 80.0f, .height = 24.0f };
	ComponentOptions options = component_options();
	options.selected = true;
	options.toggled = true;
	options.draggable = true;
	options.error = true;
	options.loading = true;
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 1.0));
	ComponentState chooser = component_update_for(ComponentKind.CHOOSER_ROW, chooser_id, bounds, options);
	assert(chooser.selected && !chooser.toggled && !chooser.dragging);
	assert(chooser.error && chooser.loading);
	assert(!chooser.focused);

	WidgetId field_id              = interaction_widget_id((uint)InteractionLayer.PANEL, 402);
	ComponentOptions field_options = component_options();
	field_options.selected = true;
	field_options.toggled = true;
	field_options.draggable = true;
	field_options.error = true;
	field_options.loading = true;
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 2.0));
	ComponentState field = component_update_for(ComponentKind.TEXT_FIELD, field_id, bounds, field_options);
	assert(!field.selected && !field.toggled && !field.dragging && !field.error && !field.loading);
	assert(field.state == ControlState.NORMAL);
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
	assert(control_state_from({ .hovered = true, .selected = true }) == ControlState.HOVER);
	assert(control_state_from({ .selected = true, .toggled = true }) == ControlState.SELECTED);
	assert(control_state_from({ .toggled = true, .focused = true }) == ControlState.TOGGLED);
	assert(control_state_from({ .focused = true }) == ControlState.FOCUSED);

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
	for (usz i = 0; i < states.len; i++)
	{
		ControlState state = states[i];
		assert(control_focus_visible(state, true) == (state != ControlState.DISABLED));
		assert(control_focus_visible(state, false) == (state == ControlState.FOCUSED));
	}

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

fn void test_component_styles_contrast_across_themes_and_presets()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	String[] presets = { "classic", "paper", "blueprint", "terminal" };
	ControlState[] checked = {
		ControlState.SELECTED,
		ControlState.TOGGLED,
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
			ButtonStyle button = button_style();
			ChipStyle chip     = chip_style();
			ListRowStyle row   = list_row_style();
			TextFieldStyle tf  = text_field_style();
			MenuItemStyle menu = menu_item_style();
			assert(test_support::color_same_rgba(button.error, t.control_bg));
			assert(test_support::color_same_rgba(chip.error, t.control_bg));
			assert(test_support::color_same_rgba(row.error, t.control_bg));
			assert(theme::contrast(button.error_text, button.error) >= 4.5f);
			assert(theme::contrast(chip.error_text, chip.error) >= 4.5f);
			assert(theme::contrast(row.error_text, row.error) >= 4.5f);
			assert(theme::contrast(menu.selected_text, menu.selected_fill) >= 4.5f);
			assert(theme::contrast(menu.text, menu.hover_fill) >= 4.5f);
			assert(theme::contrast(tf.text, tf.bg) >= 4.5f);
			assert(theme::contrast(tf.placeholder, tf.bg) >= 3.2f);
			for (usz si = 0; si < checked.len; si++)
			{
				ControlState state = checked[si];
				RLColor bf         = button_fill(state, button);
				RLColor bt         = button_text_color(state, button);
				RLColor cf         = chip_fill(state, chip);
				RLColor ct         = chip_text_color(state, chip);
				RLColor rf         = list_row_fill(state, row);
				RLColor rt         = list_row_text_color(state, row);
				assert(bf[3] == 255 && cf[3] == 255 && rf[3] == 255);
				assert(bt[3] == 255 && ct[3] == 255 && rt[3] == 255);
				if (state == ControlState.ERROR)
				{
					assert(theme::contrast(bt, bf) >= 4.5f);
					assert(theme::contrast(ct, cf) >= 4.5f);
					assert(theme::contrast(rt, rf) >= 4.5f);
				}
				else if (state == ControlState.LOADING)
				{
					assert(theme::contrast(bt, bf) >= 3.2f);
					assert(theme::contrast(ct, cf) >= 3.2f);
					assert(theme::contrast(rt, rf) >= 3.2f);
				}
				else
				{
					assert(theme::contrast(bt, bf) >= 4.5f);
					assert(theme::contrast(ct, cf) >= 4.5f);
					assert(theme::contrast(rt, rf) >= 4.5f);
				}
			}
		}
	}
}

fn void test_shared_styles_scale_with_ui_scale()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	set_ui_scale(1.0f);
	set_dpi(1.0f, 1.0f);
	ButtonStyle button_base = button_style();
	ChipStyle chip_base     = chip_style();
	ListRowStyle row_base   = list_row_style();
	TextFieldStyle tf_base  = text_field_style();
	assert(button_base.padding_x == pxf(8.0f));
	assert(chip_base.padding_x == pxf(8.0f));
	assert(row_base.gap == pxf(8.0f));
	set_ui_scale(1.5f);
	ButtonStyle button_scaled = button_style();
	ChipStyle chip_scaled     = chip_style();
	ListRowStyle row_scaled   = list_row_style();
	TextFieldStyle tf_scaled  = text_field_style();
	assert(math::is_approx(button_scaled.padding_x, button_base.padding_x * 1.5f, 0.001f));
	assert(math::is_approx(button_scaled.radius, button_base.radius * 1.5f, 0.001f));
	assert(math::is_approx(chip_scaled.padding_x, chip_base.padding_x * 1.5f, 0.001f));
	assert(math::is_approx(row_scaled.gap, row_base.gap * 1.5f, 0.001f));
	assert(math::is_approx(tf_scaled.padding_x, tf_base.padding_x * 1.5f, 0.001f));
	set_ui_scale(1.0f);
}