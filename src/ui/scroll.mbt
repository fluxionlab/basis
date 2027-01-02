///|
/// Cascade (`..`) builder for arbitrarily nestable native scroll containers (`D-02`).
pub struct ScrollViewBuilder {
  priv core : UiCore
  priv record : ViewRecord?
}

///|
fn create_scroll_view_record(
  ctx : ViewCtx,
  has_custom_content_size : Bool,
) -> ViewRecord? {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_style = @layout.flex_column().with_overflow_y(
        @layout.Overflow::Scroll,
      )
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
      let record = make_base_record(
        vid,
        @ui_wire.ViewKind::ScrollView,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::ScrollArea,
      )
      let ss = ScrollState::new()
      ss.has_custom_content_size = has_custom_content_size
      record.scroll_state = Some(ss)
      ctx.core.views[vid] = record
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      ctx.core.topology_dirty = true
      Some(record)
    }
    None => None
  }
}

///|
/// Creates a Run-Once arbitrarily nestable native scroll container.
pub fn scroll_view(ctx : ViewCtx) -> ScrollViewBuilder {
  { core: ctx.core, record: create_scroll_view_record(ctx, false), }
}

///|
fn refresh_scroll_overflow_style(core : UiCore, rec : ViewRecord) -> Unit {
  if rec.layout_node.is_valid() {
    match rec.style_source.val {
      Static(s) =>
        ignore(
          core.engine.set_style(
            rec.layout_node,
            UiCore::resolve_box_style(rec, s),
          ),
        )
      Reactive(_) =>
        ignore(
          core.engine.set_style(
            rec.layout_node,
            UiCore::resolve_box_style(rec, rec.base_style.val),
          ),
        )
    }
  }
}

///|
pub fn ScrollViewBuilder::style(
  self : ScrollViewBuilder,
  s : @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::bind_style(
  self : ScrollViewBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::position(
  self : ScrollViewBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::horizontal(
  self : ScrollViewBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.scroll_state {
        Some(ss) if ss.horizontal_enabled != enabled => {
          ss.horizontal_enabled = enabled
          refresh_scroll_overflow_style(self.core, rec)
          self.core.dirty_scroll_props[rec.id] = ()
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::vertical(
  self : ScrollViewBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.scroll_state {
        Some(ss) if ss.vertical_enabled != enabled => {
          ss.vertical_enabled = enabled
          refresh_scroll_overflow_style(self.core, rec)
          self.core.dirty_scroll_props[rec.id] = ()
        }
        _ => ()
      }
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::background(
  self : ScrollViewBuilder,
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
pub fn ScrollViewBuilder::bind_background(
  self : ScrollViewBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::border(
  self : ScrollViewBuilder,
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
pub fn ScrollViewBuilder::bind_border(
  self : ScrollViewBuilder,
  getter : () -> (Color, Double),
) -> Unit {
  match self.record {
    Some(rec) => bind_box_border(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::corner_radius(
  self : ScrollViewBuilder,
  radius : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_corner_radius(self.core, rec, radius)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::opacity(
  self : ScrollViewBuilder,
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
pub fn ScrollViewBuilder::bind_opacity(
  self : ScrollViewBuilder,
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::a11y(
  self : ScrollViewBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::ScrollArea,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::bind_a11y_label(
  self : ScrollViewBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::on_scroll(
  self : ScrollViewBuilder,
  handler : (ScrollEvent) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.scroll_state {
        Some(ss) => {
          let slot_opt = bind_scoped_callback(
            self.core.rt,
            rec.owner,
            ss.on_scroll_slot,
            handler,
          )
          ss.on_scroll_slot = slot_opt
          match slot_opt {
            Some(slot) => self.core.scroll_handlers[rec.id] = slot
            None => ()
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::on_pointer(
  self : ScrollViewBuilder,
  handler : (PointerEvent) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_pointer_handler(self.core, rec, handler)
    None => ()
  }
}

///|
pub fn ScrollViewBuilder::children(
  self : ScrollViewBuilder,
  build : (ViewCtx) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) if rec.layout_node.is_valid() => {
      let child_ctx : ViewCtx = {
        core: self.core,
        owner: rec.owner,
        parent_view_id: rec.id,
        parent_layout: rec.layout_node,
        slot_list: rec.slots,
        in_stack: false,
      }
      self.core.rt.untrack(() => rec.owner.with_scope(() => build(child_ctx)))
    }
    _ => ()
  }
}

///|
pub fn ScrollViewBuilder::test_id(
  self : ScrollViewBuilder,
  id : String,
) -> Unit {
  match self.record {
    Some(rec) => set_box_test_id(self.core, rec, id)
    None => ()
  }
}

///|
/// Terminates a `scroll_view` cascade with `Unit` (zero `ignore(...)` warnings).
pub fn ScrollViewBuilder::mount(self : ScrollViewBuilder) -> Unit {
  ignore(self)
}

///|
/// Terminates a `scroll_view` cascade and returns its lightweight `ViewHandle`.
pub fn ScrollViewBuilder::handle(self : ScrollViewBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}
