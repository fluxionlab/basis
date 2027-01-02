///|
fn UiCore::sync_confirmed_text_input(
  self : UiCore,
  view_id : Int32,
  ti : TextInputRecord,
) -> Unit {
  match self.confirmed.views.get(view_id) {
    Some(cv) =>
      self.confirmed.views[view_id] = {
        ..cv,
        text_input_props: Some(ti.to_wire(font_scale=self.font_scale_val)),
      }
    None => ()
  }
}

///|
fn UiCore::apply_external_text_write(
  self : UiCore,
  rec : ViewRecord,
  next_text : String,
  explicit_basis : Int32?,
) -> Bool {
  guard rec.text_input is Some(ti) else { return false }
  let bv = match explicit_basis {
    Some(b) => b
    None => ti.native_version
  }
  if bv < ti.native_version {
    self.stale_text_writes_ignored = self.stale_text_writes_ignored + 1
    return false
  }
  if ti.marked_start >= 0 {
    // Active IME composition: stash external write without disrupting marked text.
    ti.pending_write = Some((next_text, bv))
    return true
  }
  if next_text == ti.live_text {
    return true
  }
  let len = next_text.length()
  ti.live_text = next_text
  ti.sel_start = len
  ti.sel_end = len
  ti.marked_start = -1
  ti.marked_end = -1
  ti.props_basis_version = bv
  ti.apply_text_selection = true
  self.dirty_text_inputs[rec.id] = ()
  true
}

///|
fn UiCore::apply_native_text_snapshot(
  self : UiCore,
  rec : ViewRecord,
  snap : @ui_wire.WireTextInputSnapshot,
) -> Bool {
  guard rec.text_input is Some(ti) else { return false }
  if snap.version() <= ti.native_version {
    return false
  }
  let was_pinned = ti.focused || ti.marked_start >= 0
  let old_text = ti.live_text
  let old_focused = ti.focused
  ti.native_version = snap.version()
  ti.live_text = snap.text()
  ti.sel_start = snap.sel_start()
  ti.sel_end = snap.sel_end()
  ti.marked_start = snap.marked_start()
  ti.marked_end = snap.marked_end()
  ti.focused = snap.focused()
  ti.props_basis_version = snap.version()
  ti.apply_text_selection = false
  self.sync_confirmed_text_input(rec.id, ti)
  // If composition ended, validate any stashed pending external write against current version.
  if ti.marked_start < 0 {
    match ti.pending_write {
      Some((pw_text, pw_basis)) => {
        ti.pending_write = None
        if pw_basis == ti.native_version {
          if pw_text != ti.live_text {
            let len = pw_text.length()
            ti.live_text = pw_text
            ti.sel_start = len
            ti.sel_end = len
            ti.marked_start = -1
            ti.marked_end = -1
            ti.props_basis_version = pw_basis
            ti.apply_text_selection = true
            self.dirty_text_inputs[rec.id] = ()
          }
        } else {
          // Expired version: discard so user's committed composition wins.
          self.stale_text_writes_ignored = self.stale_text_writes_ignored + 1
        }
      }
      None => ()
    }
  }
  let now_pinned = ti.focused || ti.marked_start >= 0
  if now_pinned != was_pinned {
    self.virtual_list_dirty = true
  }
  if ti.live_text != old_text {
    match ti.on_change_slot {
      Some(slot) => ignore(slot.call(ti.live_text))
      None => ()
    }
  }
  match ti.on_state_change_slot {
    Some(slot) => ignore(slot.call(ti.to_state()))
    None => ()
  }
  if ti.focused != old_focused {
    self.plain_scroll_kb_dirty = true
    match ti.on_focus_slot {
      Some(slot) => ignore(slot.call(ti.focused))
      None => ()
    }
  }
  true
}

///|
fn UiCore::apply_native_text_focus(
  self : UiCore,
  rec : ViewRecord,
  focused : Bool,
) -> Bool {
  guard rec.text_input is Some(ti) else { return false }
  let was_pinned = ti.focused || ti.marked_start >= 0
  let old_focused = ti.focused
  ti.focused = focused
  self.sync_confirmed_text_input(rec.id, ti)
  let now_pinned = ti.focused || ti.marked_start >= 0
  if now_pinned != was_pinned {
    self.virtual_list_dirty = true
  }
  if focused != old_focused {
    self.plain_scroll_kb_dirty = true
    match ti.on_focus_slot {
      Some(slot) => ignore(slot.call(focused))
      None => ()
    }
    match ti.on_state_change_slot {
      Some(slot) => ignore(slot.call(ti.to_state()))
      None => ()
    }
  }
  true
}

///|
/// Cascade (`..`) builder for composable native single-line and multi-line text inputs (`D-03`).
pub struct TextFieldBuilder {
  priv core : UiCore
  priv record : ViewRecord?
}

///|
fn create_text_input(ctx : ViewCtx, multiline : Bool) -> TextFieldBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_h = if multiline { 88.0 } else { 36.0 }
      let default_style = @layout.flex_column()
        .with_height(@layout.px(default_h))
        .with_flex_shrink(0.0)
      let initial_style = if ctx.in_stack {
        default_style.with_position(@layout.Position::Absolute)
      } else {
        default_style
      }
      let layout_node = ctx.core.engine.create_node(
        style=initial_style,
        user_tag=vid.to_uint64(),
        owner=scope,
      )
      ctx.slot_list.push(ChildSlot::Direct(vid))
      let sibling_idx = index_of_direct_in_slots(
        ctx.core.parent_slots(ctx.parent_view_id),
        vid,
      )
      ignore(
        ctx.core.engine.insert_child_at(
          ctx.parent_layout,
          sibling_idx,
          layout_node,
        ),
      )
      let kind = if multiline {
        @ui_wire.ViewKind::MultilineTextField
      } else {
        @ui_wire.ViewKind::TextField
      }
      let record = make_base_record(
        vid,
        kind,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::TextField,
      )
      record.visual.bg_rgba = Color::white().to_rgba_u32()
      record.visual.border_rgba = Color::rgb(203, 213, 225).to_rgba_u32()
      record.visual.border_width = 1.0
      record.visual.corner_radius = 6.0
      record.text_input = Some(TextInputRecord::new(multiline))
      ctx.core.views[vid] = record
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), }
    }
    None => { core: ctx.core, record: None, }
  }
}

///|
/// Creates a Run-Once composable single-line native text field (`UITextField` / `EditText`).
pub fn text_field(ctx : ViewCtx) -> TextFieldBuilder {
  create_text_input(ctx, false)
}

///|
/// Creates a Run-Once composable multi-line native text input (`UITextView` / multi-line `EditText`).
pub fn multiline_text_field(ctx : ViewCtx) -> TextFieldBuilder {
  create_text_input(ctx, true)
}

///|
pub fn TextFieldBuilder::value(self : TextFieldBuilder, text : String) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          match ti.value_effect {
            Some(h) => {
              h.dispose()
              ti.value_effect = None
            }
            None => ()
          }
          if !ti.initialized_value && ti.native_version == 0 {
            ti.initialized_value = true
            let len = text.length()
            ti.live_text = text
            ti.sel_start = len
            ti.sel_end = len
            ti.marked_start = -1
            ti.marked_end = -1
            ti.props_basis_version = 0
            ti.apply_text_selection = true
            self.core.dirty_text_inputs[rec.id] = ()
          } else {
            ignore(self.core.apply_external_text_write(rec, text, None))
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::bind_value(
  self : TextFieldBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          match ti.value_effect {
            Some(h) => {
              h.dispose()
              ti.value_effect = None
            }
            None => ()
          }
          let core = self.core
          let eff = rec.owner.with_scope(() => {
            @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
              let next_text = getter()
              if !ti.initialized_value && ti.native_version == 0 {
                ti.initialized_value = true
                let len = next_text.length()
                ti.live_text = next_text
                ti.sel_start = len
                ti.sel_end = len
                ti.marked_start = -1
                ti.marked_end = -1
                ti.props_basis_version = 0
                ti.apply_text_selection = true
                core.dirty_text_inputs[rec.id] = ()
              } else {
                ignore(core.apply_external_text_write(rec, next_text, None))
              }
            })
          })
          ti.value_effect = Some(eff)
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::placeholder(
  self : TextFieldBuilder,
  text : String,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          match ti.placeholder_effect {
            Some(h) => {
              h.dispose()
              ti.placeholder_effect = None
            }
            None => ()
          }
          if ti.placeholder != text {
            ti.placeholder = text
            self.core.dirty_text_inputs[rec.id] = ()
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::bind_placeholder(
  self : TextFieldBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          match ti.placeholder_effect {
            Some(h) => {
              h.dispose()
              ti.placeholder_effect = None
            }
            None => ()
          }
          let core = self.core
          let eff = rec.owner.with_scope(() => {
            @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
              let next_ph = getter()
              if ti.placeholder != next_ph {
                ti.placeholder = next_ph
                core.dirty_text_inputs[rec.id] = ()
              }
            })
          })
          ti.placeholder_effect = Some(eff)
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::font_size(
  self : TextFieldBuilder,
  size : Double,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          let fs = if is_finite_f64(size) && size > 0.0 { size } else { 15.0 }
          if ti.font_size != fs {
            ti.font_size = fs
            self.core.dirty_text_inputs[rec.id] = ()
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::color(self : TextFieldBuilder, color : Color) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          match ti.text_color_effect {
            Some(h) => {
              h.dispose()
              ti.text_color_effect = None
            }
            None => ()
          }
          let rgba = color.to_rgba_u32()
          if ti.text_rgba != rgba {
            ti.text_rgba = rgba
            self.core.dirty_text_inputs[rec.id] = ()
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::bind_color(
  self : TextFieldBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          match ti.text_color_effect {
            Some(h) => {
              h.dispose()
              ti.text_color_effect = None
            }
            None => ()
          }
          let core = self.core
          let eff = rec.owner.with_scope(() => {
            @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
              let rgba = getter().to_rgba_u32()
              if ti.text_rgba != rgba {
                ti.text_rgba = rgba
                core.dirty_text_inputs[rec.id] = ()
              }
            })
          })
          ti.text_color_effect = Some(eff)
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::editable(
  self : TextFieldBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) if ti.editable != enabled => {
          ti.editable = enabled
          self.core.dirty_text_inputs[rec.id] = ()
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::autofill(
  self : TextFieldBuilder,
  kind : @ui_wire.AutofillKind,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) if ti.autofill_kind != kind => {
          ti.autofill_kind = kind
          self.core.dirty_text_inputs[rec.id] = ()
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::secure(
  self : TextFieldBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) if ti.secure != enabled => {
          ti.secure = enabled
          self.core.dirty_text_inputs[rec.id] = ()
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::keyboard_type(
  self : TextFieldBuilder,
  kind : @ui_wire.KeyboardType,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) if ti.keyboard_type != kind => {
          ti.keyboard_type = kind
          self.core.dirty_text_inputs[rec.id] = ()
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::return_key_type(
  self : TextFieldBuilder,
  kind : @ui_wire.ReturnKeyType,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) if ti.return_key_type != kind => {
          ti.return_key_type = kind
          self.core.dirty_text_inputs[rec.id] = ()
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::autocorrect(
  self : TextFieldBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) if ti.autocorrect != enabled => {
          ti.autocorrect = enabled
          self.core.dirty_text_inputs[rec.id] = ()
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::style(
  self : TextFieldBuilder,
  s : @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::bind_style(
  self : TextFieldBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::position(
  self : TextFieldBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::background(
  self : TextFieldBuilder,
  color : Color,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.bg_effect {
        Some(h) => {
          h.dispose()
          rec.bg_effect = None
        }
        None => ()
      }
      set_box_bg(self.core, rec, color)
    }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::bind_background(
  self : TextFieldBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::border(
  self : TextFieldBuilder,
  color : Color,
  width : Double,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.border_effect {
        Some(h) => {
          h.dispose()
          rec.border_effect = None
        }
        None => ()
      }
      set_box_border(self.core, rec, color, width)
    }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::bind_border(
  self : TextFieldBuilder,
  getter : () -> (Color, Double),
) -> Unit {
  match self.record {
    Some(rec) => bind_box_border(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::corner_radius(
  self : TextFieldBuilder,
  radius : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_corner_radius(self.core, rec, radius)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::opacity(
  self : TextFieldBuilder,
  value : Double,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.opacity_effect {
        Some(h) => {
          h.dispose()
          rec.opacity_effect = None
        }
        None => ()
      }
      set_box_opacity(self.core, rec, value)
    }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::bind_opacity(
  self : TextFieldBuilder,
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::a11y(
  self : TextFieldBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::TextField,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::bind_a11y_label(
  self : TextFieldBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::on_change(
  self : TextFieldBuilder,
  handler : (String) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          let slot_opt = bind_scoped_callback(
            self.core.rt,
            rec.owner,
            ti.on_change_slot,
            handler,
          )
          ti.on_change_slot = slot_opt
          match slot_opt {
            Some(slot) => self.core.text_input_change_handlers[rec.id] = slot
            None => ()
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::on_state_change(
  self : TextFieldBuilder,
  handler : (TextInputState) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          let slot_opt = bind_scoped_callback(
            self.core.rt,
            rec.owner,
            ti.on_state_change_slot,
            handler,
          )
          ti.on_state_change_slot = slot_opt
          match slot_opt {
            Some(slot) => self.core.text_input_state_handlers[rec.id] = slot
            None => ()
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::on_focus(
  self : TextFieldBuilder,
  handler : (Bool) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) => {
          let slot_opt = bind_scoped_callback(
            self.core.rt,
            rec.owner,
            ti.on_focus_slot,
            handler,
          )
          ti.on_focus_slot = slot_opt
          match slot_opt {
            Some(slot) => self.core.text_input_focus_handlers[rec.id] = slot
            None => ()
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::on_submit(
  self : TextFieldBuilder,
  handler : () -> Unit,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.text_input {
        Some(ti) if !ti.multiline => {
          let slot_opt = bind_scoped_action(
            self.core.rt,
            rec.owner,
            ti.on_submit_slot,
            handler,
          )
          ti.on_submit_slot = slot_opt
          match slot_opt {
            Some(slot) => self.core.text_input_submit_handlers[rec.id] = slot
            None => ()
          }
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn TextFieldBuilder::on_pointer(
  self : TextFieldBuilder,
  handler : (PointerEvent) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_pointer_handler(self.core, rec, handler)
    None => ()
  }
}

///|
pub fn TextFieldBuilder::test_id(self : TextFieldBuilder, id : String) -> Unit {
  match self.record {
    Some(rec) => set_box_test_id(self.core, rec, id)
    None => ()
  }
}

///|
/// Terminates a `text_field` / `multiline_text_field` cascade with `Unit` (zero `ignore(...)`).
pub fn TextFieldBuilder::mount(self : TextFieldBuilder) -> Unit {
  ignore(self)
}

///|
/// Terminates a `text_field` / `multiline_text_field` cascade and returns its `ViewHandle`.
pub fn TextFieldBuilder::handle(self : TextFieldBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}
