///|
/// Build context threaded through Run-Once component trees (`D-03`).
pub struct ViewCtx {
  priv core : UiCore
  priv owner : @delta.OwnerScope
  priv parent_view_id : Int32
  priv parent_layout : @layout.LayoutNodeId
  priv slot_list : Array[ChildSlot]
  priv in_stack : Bool
}

///|
pub fn ViewCtx::runtime(self : ViewCtx) -> @delta.Runtime {
  self.core.rt
}

///|
pub fn ViewCtx::scheduler(self : ViewCtx) -> @delta.QueueScheduler {
  self.core.scheduler.inner
}

///|
pub fn ViewCtx::scope(self : ViewCtx) -> @delta.OwnerScope {
  self.owner
}

///|
pub fn ViewCtx::viewport_width(self : ViewCtx) -> Double {
  self.core.viewport_w.get()
}

///|
pub fn ViewCtx::viewport_height(self : ViewCtx) -> Double {
  self.core.viewport_h.get()
}

///|
pub fn ViewCtx::scale_factor(self : ViewCtx) -> Double {
  self.core.scale_factor.get()
}

///|
pub fn ViewCtx::dark_mode(self : ViewCtx) -> Bool {
  self.core.dark_mode.get()
}

///|
pub fn ViewCtx::safe_area(self : ViewCtx) -> SafeAreaInsets {
  self.core.safe_area.get()
}

///|
/// Reactive soft-keyboard bottom avoidance inset in logical points (`D-03`).
pub fn ViewCtx::keyboard_inset(self : ViewCtx) -> Double {
  self.core.keyboard_inset.get()
}

///|
/// Reactive dynamic type font scale multiplier `(0.0, 8.0]` (`D-03`).
pub fn ViewCtx::font_scale(self : ViewCtx) -> Double {
  self.core.font_scale.get()
}

///|
/// Queues a tactile haptic feedback command for the next downlink frame (`D-03`).
pub fn ViewCtx::trigger_haptic(
  self : ViewCtx,
  kind : @ui_wire.HapticKind,
  view? : ViewHandle,
) -> Unit {
  if self.core.disposed {
    return
  }
  let seq = self.core.next_haptic_seq
  self.core.next_haptic_seq = seq + 1
  let vid = match view {
    Some(h) if h.is_valid() => h.view_id()
    _ => 0
  }
  self.core.pending_haptics.push((vid, kind, seq))
  self.core.notify_dirty_outside_flush()
}

///|
/// Requests the host to schedule a UI-thread flush without polling (`D-05`).
pub fn ViewCtx::request_frame(self : ViewCtx) -> Unit {
  if self.core.disposed {
    return
  }
  match self.core.wake_handler.val {
    Some(f) => f()
    None => ()
  }
}

///|
pub fn[T : Eq] ViewCtx::atom(self : ViewCtx, initial : T) -> @delta.Atom[T] {
  self.owner.with_scope(() => @delta.atom(self.core.rt, initial))
}

///|
pub fn[T : Eq] ViewCtx::computed(
  self : ViewCtx,
  compute : () -> T,
) -> @delta.Computed[T] {
  self.owner.with_scope(() => @delta.computed(self.core.rt, compute))
}

///|
/// Registers an in-memory image (`ImageData::Png` or `ImageData::Rgba8`) bound
/// to this `ViewCtx`'s `OwnerScope` so it is automatically unregistered on unmount.
pub fn ViewCtx::register_image(self : ViewCtx, data : ImageData) -> ImageHandle {
  self.core.register_image_internal(data, self.owner)
}

///|
/// Registers PNG-encoded bytes as an in-memory image bound to this `ViewCtx`'s `OwnerScope`.
pub fn ViewCtx::register_png_image(
  self : ViewCtx,
  bytes : Bytes,
) -> ImageHandle {
  self.register_image(ImageData::Png(bytes))
}

///|
/// Registers straight RGBA8 pixels (`width * height * 4` bytes) bound to this `ViewCtx`'s `OwnerScope`.
pub fn ViewCtx::register_rgba8_image(
  self : ViewCtx,
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> ImageHandle {
  self.register_image(ImageData::Rgba8(width~, height~, pixels~))
}

///|
/// Explicitly unregisters a previously registered memory image (idempotent).
pub fn ViewCtx::unregister_image(self : ViewCtx, handle : ImageHandle) -> Bool {
  self.core.unregister_image_internal(handle.image_id())
}

///|
pub fn ViewCtx::reorder_children(
  self : ViewCtx,
  parent : ViewHandle,
  new_order : Array[Int32],
) -> Bool {
  self.core.reorder_children_internal(parent.view_id(), new_order)
}

///|
/// Executes `build` once inside a dedicated child `@delta.OwnerScope`.
/// Silently aborts if the parent scope is already dead or disposing.
pub fn ViewCtx::component(self : ViewCtx, build : (ViewCtx) -> Unit) -> Unit {
  match self.core.rt.try_create_child_scope(owner=self.owner) {
    Some(child_scope) => {
      let child_ctx : ViewCtx = {
        core: self.core,
        owner: child_scope,
        parent_view_id: self.parent_view_id,
        parent_layout: self.parent_layout,
        slot_list: self.slot_list,
        in_stack: self.in_stack,
      }
      self.core.rt.untrack(() => child_scope.with_scope(() => build(child_ctx)))
    }
    None => ()
  }
}

///|
/// Conditionally mounts or disposes a Run-Once subtree inside an isolated child
/// `@delta.OwnerScope` while preserving its exact sibling slot order in the parent.
pub fn ViewCtx::mount_dynamic(
  self : ViewCtx,
  visible : () -> Bool,
  build : (ViewCtx) -> Unit,
) -> Unit {
  guard self.core.rt.try_create_child_scope(owner=self.owner)
    is Some(slot_scope) else {
    return
  }
  let core = self.core
  let parent_view_id = self.parent_view_id
  let parent_layout = self.parent_layout
  let owner_slot_list = self.slot_list
  let in_stack = self.in_stack
  let dyn_slot : DynamicSlot = { id: core.allocate_slot_id(), slots: [], }
  owner_slot_list.push(ChildSlot::Dynamic(dyn_slot))
  let active_scope : Ref[@delta.OwnerScope?] = Ref(None)
  let mounted : Ref[Bool] = Ref(false)
  let visible_fn : Ref[(() -> Bool)?] = Ref(Some(visible))
  let build_fn : Ref[((ViewCtx) -> Unit)?] = Ref(Some(build))
  slot_scope.on_cleanup(() => {
    visible_fn.val = None
    build_fn.val = None
    match active_scope.val {
      Some(s) => {
        active_scope.val = None
        mounted.val = false
        s.dispose()
      }
      None => ()
    }
    dyn_slot.slots.clear()
    ignore(remove_dynamic_from_slots(owner_slot_list, dyn_slot.id))
  })
  ignore(
    slot_scope.with_scope(() => {
      @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
        let should_mount = match visible_fn.val {
          Some(f) => f()
          None => false
        }
        if should_mount && !mounted.val {
          match core.rt.try_create_child_scope(owner=slot_scope) {
            Some(child_scope) => {
              active_scope.val = Some(child_scope)
              mounted.val = true
              let child_ctx : ViewCtx = {
                core,
                owner: child_scope,
                parent_view_id,
                parent_layout,
                slot_list: dyn_slot.slots,
                in_stack,
              }
              match build_fn.val {
                Some(b) =>
                  core.rt.untrack(() => {
                    child_scope.with_scope(() => b(child_ctx))
                  })
                None => ()
              }
            }
            None => ()
          }
        } else if !should_mount && mounted.val {
          mounted.val = false
          match active_scope.val {
            Some(s) => {
              active_scope.val = None
              s.dispose()
            }
            None => ()
          }
          dyn_slot.slots.clear()
          core.topology_dirty = true
        }
      })
    }),
  )
}

///|
/// Mounts a keyed Run-Once subtree inside an isolated child `@delta.OwnerScope`
/// while preserving its exact sibling slot order in the parent (`REQ-02`, `D-02`):
/// - `None -> Some(k)`: mounts `build(k, ctx)`.
/// - `Some(k1) -> Some(k2)` with `k1 == k2`: keeps existing instance alive (zero rebuild).
/// - `Some(k1) -> Some(k2)` with `k1 != k2`: cleanly disposes old scope, then mounts `build(k2, ctx)`.
/// - `Some(k1) -> None`: cleanly disposes old scope.
pub fn[K : Eq] ViewCtx::mount_keyed(
  self : ViewCtx,
  key : () -> K?,
  build : (K, ViewCtx) -> Unit,
) -> Unit {
  guard self.core.rt.try_create_child_scope(owner=self.owner)
    is Some(slot_scope) else {
    return
  }
  let core = self.core
  let parent_view_id = self.parent_view_id
  let parent_layout = self.parent_layout
  let owner_slot_list = self.slot_list
  let in_stack = self.in_stack
  let dyn_slot : DynamicSlot = { id: core.allocate_slot_id(), slots: [], }
  owner_slot_list.push(ChildSlot::Dynamic(dyn_slot))
  let active_scope : Ref[@delta.OwnerScope?] = Ref(None)
  let active_key : Ref[K?] = Ref(None)
  let key_fn : Ref[(() -> K?)?] = Ref(Some(key))
  let build_fn : Ref[((K, ViewCtx) -> Unit)?] = Ref(Some(build))
  slot_scope.on_cleanup(() => {
    key_fn.val = None
    build_fn.val = None
    active_key.val = None
    match active_scope.val {
      Some(s) => {
        active_scope.val = None
        s.dispose()
      }
      None => ()
    }
    dyn_slot.slots.clear()
    ignore(remove_dynamic_from_slots(owner_slot_list, dyn_slot.id))
  })
  ignore(
    slot_scope.with_scope(() => {
      @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
        let next_key = match key_fn.val {
          Some(f) => f()
          None => None
        }
        let unchanged = match (active_key.val, next_key) {
          (None, None) => true
          (Some(old_k), Some(new_k)) => old_k == new_k
          _ => false
        }
        if unchanged {
          return
        }
        match active_scope.val {
          Some(s) => {
            active_scope.val = None
            active_key.val = None
            s.dispose()
            dyn_slot.slots.clear()
            core.topology_dirty = true
          }
          None => ()
        }
        match next_key {
          Some(k) =>
            match core.rt.try_create_child_scope(owner=slot_scope) {
              Some(child_scope) => {
                active_scope.val = Some(child_scope)
                active_key.val = Some(k)
                let child_ctx : ViewCtx = {
                  core,
                  owner: child_scope,
                  parent_view_id,
                  parent_layout,
                  slot_list: dyn_slot.slots,
                  in_stack,
                }
                match build_fn.val {
                  Some(b) =>
                    core.rt.untrack(() => {
                      child_scope.with_scope(() => b(k, child_ctx))
                    })
                  None => ()
                }
                core.topology_dirty = true
              }
              None => ()
            }
          None => ()
        }
      })
    }),
  )
}

///|
priv struct ForEachEntry[T] {
  scope : @delta.OwnerScope
  slot : DynamicSlot
  val_ref : Ref[T]
  ver : @delta.Atom[Int32]
}

///|
/// Non-virtualized keyed child list reconciler (`REQ-03`, `D-04`).
/// Maintains an independent child `@delta.OwnerScope` and `DynamicSlot` per live key,
/// deduplicates duplicate keys (keeping the first occurrence), updates surviving items
/// in place through `getter()` without requiring `T : Eq`, and synchronizes the parent's
/// complete flattened layout children so static siblings stay in exact order.
pub fn[T, K : Hash + Eq] ViewCtx::for_each(
  self : ViewCtx,
  items : () -> Array[T],
  key_of~ : (T) -> K,
  render~ : (ViewCtx, K, () -> T) -> Unit,
) -> Unit {
  guard self.core.rt.try_create_child_scope(owner=self.owner)
    is Some(slot_scope) else {
    return
  }
  let core = self.core
  let parent_view_id = self.parent_view_id
  let parent_layout = self.parent_layout
  let owner_slot_list = self.slot_list
  let in_stack = self.in_stack
  let dyn_slot : DynamicSlot = { id: core.allocate_slot_id(), slots: [], }
  owner_slot_list.push(ChildSlot::Dynamic(dyn_slot))
  let entries : Map[K, ForEachEntry[T]] = Map([])
  let active_keys : Array[K] = []
  let items_fn : Ref[(() -> Array[T])?] = Ref(Some(items))
  let key_of_fn : Ref[((T) -> K)?] = Ref(Some(key_of))
  let render_fn : Ref[((ViewCtx, K, () -> T) -> Unit)?] = Ref(Some(render))
  slot_scope.on_cleanup(() => {
    items_fn.val = None
    key_of_fn.val = None
    render_fn.val = None
    let scopes : Array[@delta.OwnerScope] = []
    for _, entry in entries {
      scopes.push(entry.scope)
    }
    entries.clear()
    active_keys.clear()
    for s in scopes {
      s.dispose()
    }
    dyn_slot.slots.clear()
    ignore(remove_dynamic_from_slots(owner_slot_list, dyn_slot.id))
  })
  ignore(
    slot_scope.with_scope(() => {
      @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
        let raw_items = match items_fn.val {
          Some(f) => f()
          None => return
        }
        core.rt.untrack(() => {
          guard key_of_fn.val is Some(kf) else { return }
          guard render_fn.val is Some(rf) else { return }
          let next_keys : Array[K] = []
          let next_vals : Map[K, T] = Map([])
          for item in raw_items {
            let k = kf(item)
            if !next_vals.contains(k) {
              next_keys.push(k)
              next_vals[k] = item
            }
          }
          let removed_keys : Array[K] = []
          for k, _ in entries {
            if !next_vals.contains(k) {
              removed_keys.push(k)
            }
          }
          let mut topology_changed = false
          for k in removed_keys {
            match entries.get(k) {
              Some(entry) => {
                entries.remove(k)
                entry.scope.dispose()
                entry.slot.slots.clear()
                topology_changed = true
              }
              None => ()
            }
          }
          core.rt.batch(() => {
            for k in next_keys {
              match (entries.get(k), next_vals.get(k)) {
                (Some(entry), Some(v)) => {
                  entry.val_ref.val = v
                  entry.ver.set(entry.ver.peek() + 1)
                }
                _ => ()
              }
            }
          })
          let new_dyn_slots : Array[ChildSlot] = []
          for k in next_keys {
            match entries.get(k) {
              Some(entry) => new_dyn_slots.push(ChildSlot::Dynamic(entry.slot))
              None =>
                match
                  (
                    next_vals.get(k),
                    core.rt.try_create_child_scope(owner=slot_scope),
                  ) {
                  (Some(init_val), Some(child_scope)) => {
                    let item_slot : DynamicSlot = {
                      id: core.allocate_slot_id(),
                      slots: [],
                    }
                    let val_ref : Ref[T] = Ref(init_val)
                    let ver = child_scope.with_scope(() => {
                      @delta.atom(core.rt, 0)
                    })
                    let getter : () -> T = () => {
                      ignore(ver.get())
                      val_ref.val
                    }
                    entries[k] = {
                      scope: child_scope,
                      slot: item_slot,
                      val_ref,
                      ver,
                    }
                    new_dyn_slots.push(ChildSlot::Dynamic(item_slot))
                    let child_ctx : ViewCtx = {
                      core,
                      owner: child_scope,
                      parent_view_id,
                      parent_layout,
                      slot_list: item_slot.slots,
                      in_stack,
                    }
                    child_scope.with_scope(() => rf(child_ctx, k, getter))
                    topology_changed = true
                  }
                  _ => ()
                }
            }
          }
          if !topology_changed {
            if active_keys.length() != next_keys.length() {
              topology_changed = true
            } else {
              for i = 0; i < next_keys.length(); i = i + 1 {
                if active_keys[i] != next_keys[i] {
                  topology_changed = true
                  break
                }
              }
            }
          }
          if topology_changed {
            active_keys.clear()
            dyn_slot.slots.clear()
            for k in next_keys {
              active_keys.push(k)
            }
            for s in new_dyn_slots {
              dyn_slot.slots.push(s)
            }
            let flat_ids = core.flattened_children(parent_view_id)
            let flat_layout_kids : Array[@layout.LayoutNodeId] = []
            for vid in flat_ids {
              match core.views.get(vid) {
                Some(v) if v.layout_node.is_valid() =>
                  flat_layout_kids.push(v.layout_node)
                _ => ()
              }
            }
            ignore(core.engine.set_children(parent_layout, flat_layout_kids))
            core.topology_dirty = true
          }
        })
      })
    }),
  )
}

///|
fn make_base_record(
  id : Int32,
  kind : @ui_wire.ViewKind,
  in_stack : Bool,
  owner : @delta.OwnerScope,
  layout_node : @layout.LayoutNodeId,
  default_style : @layout.BoxStyle,
  default_role : @ui_wire.A11yRole,
) -> ViewRecord {
  {
    id,
    kind,
    in_stack,
    owner,
    layout_node,
    text_layout_scope: None,
    text_layout_node: @layout.LayoutNodeId::invalid(),
    slots: [],
    visual: BoxVisualState::default(default_role),
    explicit_position: None,
    style_source: Ref(StyleSource::Static(default_style)),
    base_style: Ref(default_style),
    style_effect: None,
    text_fn: None,
    text_style: Ref(@layout.TextStyle::default()),
    text_align: TextAlign::Start,
    text_ellipsis: false,
    base_font_family: @layout.TextStyle::default().font_family(),
    text_rgba: Color::rgb(24, 28, 36).to_rgba_u32(),
    image_source: "",
    image_request_id: 0,
    image_tint: 0U,
    intrinsic_size: Ref(None),
    bg_effect: None,
    border_effect: None,
    opacity_effect: None,
    a11y_effect: None,
    disabled_effect: None,
    hidden_effect: None,
    text_color_effect: None,
    font_weight_effect: None,
    image_tint_effect: None,
    press_slot: None,
    press_state_slot: None,
    is_pressed: false,
    pointer_slot: None,
    image_loaded_slot: None,
    image_failed_slot: None,
    scroll_state: None,
    text_input: None,
  }
}

///|
fn set_box_bg(core : UiCore, rec : ViewRecord, color : Color) -> Unit {
  let rgba = color.to_rgba_u32()
  if rec.visual.bg_rgba != rgba {
    rec.visual.bg_rgba = rgba
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn bind_box_bg(core : UiCore, rec : ViewRecord, getter : () -> Color) -> Unit {
  match rec.bg_effect {
    Some(h) => {
      h.dispose()
      rec.bg_effect = None
    }
    None => ()
  }
  let eff = rec.owner.with_scope(() => {
    @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
      set_box_bg(core, rec, getter())
    })
  })
  rec.bg_effect = Some(eff)
}

///|
fn set_box_border(
  core : UiCore,
  rec : ViewRecord,
  color : Color,
  width : Double,
) -> Unit {
  let rgba = color.to_rgba_u32()
  let w = sanitize_non_neg(width)
  if rec.visual.border_rgba != rgba || rec.visual.border_width != w {
    rec.visual.border_rgba = rgba
    rec.visual.border_width = w
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn bind_box_border(
  core : UiCore,
  rec : ViewRecord,
  getter : () -> (Color, Double),
) -> Unit {
  match rec.border_effect {
    Some(h) => {
      h.dispose()
      rec.border_effect = None
    }
    None => ()
  }
  let eff = rec.owner.with_scope(() => {
    @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
      let (col, w) = getter()
      set_box_border(core, rec, col, w)
    })
  })
  rec.border_effect = Some(eff)
}

///|
fn set_box_corner_radius(
  core : UiCore,
  rec : ViewRecord,
  radius : Double,
) -> Unit {
  let r = sanitize_non_neg(radius)
  if rec.visual.corner_radius != r {
    rec.visual.corner_radius = r
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn set_box_opacity(core : UiCore, rec : ViewRecord, opacity : Double) -> Unit {
  let o = sanitize_opacity(opacity)
  if rec.visual.opacity != o {
    rec.visual.opacity = o
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn bind_box_opacity(
  core : UiCore,
  rec : ViewRecord,
  getter : () -> Double,
) -> Unit {
  match rec.opacity_effect {
    Some(h) => {
      h.dispose()
      rec.opacity_effect = None
    }
    None => ()
  }
  let eff = rec.owner.with_scope(() => {
    @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
      set_box_opacity(core, rec, getter())
    })
  })
  rec.opacity_effect = Some(eff)
}

///|
fn set_box_a11y(
  core : UiCore,
  rec : ViewRecord,
  role : @ui_wire.A11yRole,
  label : String,
) -> Unit {
  match rec.a11y_effect {
    Some(h) => {
      h.dispose()
      rec.a11y_effect = None
    }
    None => ()
  }
  if rec.visual.a11y_role != role || rec.visual.a11y_label != label {
    rec.visual.a11y_role = role
    rec.visual.a11y_label = label
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn bind_box_a11y_label(
  core : UiCore,
  rec : ViewRecord,
  getter : () -> String,
) -> Unit {
  match rec.a11y_effect {
    Some(h) => {
      h.dispose()
      rec.a11y_effect = None
    }
    None => ()
  }
  let eff = rec.owner.with_scope(() => {
    @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
      let next_label = getter()
      if rec.visual.a11y_label != next_label {
        rec.visual.a11y_label = next_label
        core.dirty_box_styles[rec.id] = ()
      }
    })
  })
  rec.a11y_effect = Some(eff)
}

///|
fn set_box_test_id(core : UiCore, rec : ViewRecord, id : String) -> Unit {
  if rec.visual.test_id != id {
    rec.visual.test_id = id
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn set_box_disabled(core : UiCore, rec : ViewRecord, disabled : Bool) -> Unit {
  if rec.visual.disabled != disabled {
    rec.visual.disabled = disabled
    core.dirty_box_styles[rec.id] = ()
    if disabled && rec.is_pressed {
      rec.is_pressed = false
      match core.press_state_handlers.get(rec.id) {
        Some(slot) => core.rt.untrack(() => ignore(slot.call(false)))
        None => ()
      }
    }
  }
}

///|
fn bind_box_disabled(
  core : UiCore,
  rec : ViewRecord,
  getter : () -> Bool,
) -> Unit {
  match rec.disabled_effect {
    Some(h) => {
      h.dispose()
      rec.disabled_effect = None
    }
    None => ()
  }
  let eff = rec.owner.with_scope(() => {
    @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
      set_box_disabled(core, rec, getter())
    })
  })
  rec.disabled_effect = Some(eff)
}

///|
fn set_box_hidden(core : UiCore, rec : ViewRecord, hidden : Bool) -> Unit {
  if rec.visual.hidden != hidden {
    rec.visual.hidden = hidden
    core.dirty_box_styles[rec.id] = ()
    core.apply_view_layout_style(rec)
    core.topology_dirty = true
  }
}

///|
fn bind_box_hidden(
  core : UiCore,
  rec : ViewRecord,
  getter : () -> Bool,
) -> Unit {
  match rec.hidden_effect {
    Some(h) => {
      h.dispose()
      rec.hidden_effect = None
    }
    None => ()
  }
  let eff = rec.owner.with_scope(() => {
    @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
      set_box_hidden(core, rec, getter())
    })
  })
  rec.hidden_effect = Some(eff)
}

///|
fn set_box_pressed_opacity(
  core : UiCore,
  rec : ViewRecord,
  opacity : Double,
) -> Unit {
  let o = sanitize_opacity(opacity)
  if rec.visual.pressed_opacity != o {
    rec.visual.pressed_opacity = o
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn set_box_hit_slop_edges(
  core : UiCore,
  rec : ViewRecord,
  top : Double,
  left : Double,
  bottom : Double,
  right : Double,
) -> Unit {
  let t = sanitize_non_neg(top)
  let l = sanitize_non_neg(left)
  let b = sanitize_non_neg(bottom)
  let r = sanitize_non_neg(right)
  if rec.visual.hit_slop_top != t ||
    rec.visual.hit_slop_left != l ||
    rec.visual.hit_slop_bottom != b ||
    rec.visual.hit_slop_right != r {
    rec.visual.hit_slop_top = t
    rec.visual.hit_slop_left = l
    rec.visual.hit_slop_bottom = b
    rec.visual.hit_slop_right = r
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn attach_press_handler(
  core : UiCore,
  rec : ViewRecord,
  handler : () -> Unit,
) -> Unit {
  let slot_opt = bind_scoped_action(core.rt, rec.owner, rec.press_slot, handler)
  rec.press_slot = slot_opt
  match slot_opt {
    Some(slot) => core.press_handlers[rec.id] = slot
    None => ()
  }
}

///|
fn attach_press_state_handler(
  core : UiCore,
  rec : ViewRecord,
  handler : (Bool) -> Unit,
) -> Unit {
  let slot_opt = bind_scoped_callback(
    core.rt,
    rec.owner,
    rec.press_state_slot,
    handler,
  )
  rec.press_state_slot = slot_opt
  match slot_opt {
    Some(slot) => core.press_state_handlers[rec.id] = slot
    None => ()
  }
  if !rec.visual.pointer_events {
    rec.visual.pointer_events = true
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn attach_pointer_handler(
  core : UiCore,
  rec : ViewRecord,
  handler : (PointerEvent) -> Unit,
) -> Unit {
  let slot_opt = bind_scoped_callback(
    core.rt,
    rec.owner,
    rec.pointer_slot,
    handler,
  )
  rec.pointer_slot = slot_opt
  match slot_opt {
    Some(slot) => core.pointer_handlers[rec.id] = slot
    None => ()
  }
  if !rec.visual.pointer_events {
    rec.visual.pointer_events = true
    core.dirty_box_styles[rec.id] = ()
  }
}

///|
fn apply_container_or_button_style(
  core : UiCore,
  rec : ViewRecord,
  style : @layout.BoxStyle,
) -> Unit {
  rec.style_source.val = StyleSource::Static(style)
  rec.base_style.val = style
  if rec.layout_node.is_valid() {
    ignore(core.engine.unbind_style(rec.layout_node))
    ignore(
      core.engine.set_style(
        rec.layout_node,
        UiCore::resolve_box_style(rec, style),
      ),
    )
  }
}

///|
fn bind_container_or_button_style(
  core : UiCore,
  rec : ViewRecord,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  rec.style_source.val = StyleSource::Reactive(getter)
  if rec.layout_node.is_valid() {
    ignore(
      core.engine.bind_style(rec.layout_node, scheduler=core.scheduler, () => {
        let s = getter()
        rec.base_style.val = s
        UiCore::resolve_box_style(rec, s)
      }),
    )
  }
}

///|
fn set_explicit_position(
  core : UiCore,
  rec : ViewRecord,
  pos : @layout.Position,
) -> Unit {
  rec.explicit_position = Some(pos)
  if rec.kind == @ui_wire.ViewKind::Image {
    core.apply_image_layout_style(rec)
  } else {
    match rec.style_source.val {
      Static(s) =>
        if rec.layout_node.is_valid() {
          ignore(
            core.engine.set_style(
              rec.layout_node,
              UiCore::resolve_box_style(rec, s),
            ),
          )
        }
      Reactive(getter) =>
        if rec.layout_node.is_valid() {
          ignore(
            core.engine.bind_style(rec.layout_node, scheduler=core.scheduler, () => {
              let s = getter()
              rec.base_style.val = s
              UiCore::resolve_box_style(rec, s)
            }),
          )
        }
    }
  }
}

///|
/// Cascade (`..`) builder for `column`, `row`, `stack`, and `box` containers.
pub struct ContainerBuilder {
  priv core : UiCore
  priv record : ViewRecord?
  priv is_stack : Bool
}

///|
fn create_container(
  ctx : ViewCtx,
  kind : @ui_wire.ViewKind,
  default_style : @layout.BoxStyle,
  is_stack : Bool,
) -> ContainerBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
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
        kind,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::Group,
      )
      ctx.core.views[vid] = record
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), is_stack, }
    }
    None => { core: ctx.core, record: None, is_stack, }
  }
}

///|
/// Creates a Run-Once vertical flex container (`FlexDirection::Column`).
pub fn column(ctx : ViewCtx) -> ContainerBuilder {
  create_container(ctx, @ui_wire.ViewKind::Column, @layout.flex_column(), false)
}

///|
/// Creates a Run-Once horizontal flex container (`FlexDirection::Row`).
pub fn row(ctx : ViewCtx) -> ContainerBuilder {
  create_container(ctx, @ui_wire.ViewKind::Row, @layout.flex_row(), false)
}

///|
/// Creates a Run-Once overlay container whose direct children default to
/// `@layout.Position::Absolute` unless overridden via `.position(...)`.
pub fn stack(ctx : ViewCtx) -> ContainerBuilder {
  create_container(ctx, @ui_wire.ViewKind::Stack, @layout.flex_column(), true)
}

///|
/// Creates a Run-Once styled box container (`FlexDirection::Column`).
pub fn box(ctx : ViewCtx) -> ContainerBuilder {
  create_container(ctx, @ui_wire.ViewKind::Box, @layout.flex_column(), false)
}

///|
/// Creates a keep-alive offstage container (`column(ctx)..bind_hidden(hidden)`).
/// While `hidden()` is `true`, it occupies `0x0` layout space, sets
/// `BOX_STYLE_FLAG_HIDDEN`, and freezes descendant `ScrollView`/`VirtualList`
/// and text input state so restoring visibility preserves them (`REQ-04`, `D-05`).
pub fn offstage(ctx : ViewCtx, hidden : () -> Bool) -> ContainerBuilder {
  column(ctx)..bind_hidden(hidden)
}

///|
pub fn ContainerBuilder::style(
  self : ContainerBuilder,
  s : @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn ContainerBuilder::bind_style(
  self : ContainerBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ContainerBuilder::position(
  self : ContainerBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn ContainerBuilder::background(
  self : ContainerBuilder,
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
pub fn ContainerBuilder::bind_background(
  self : ContainerBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ContainerBuilder::border(
  self : ContainerBuilder,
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
pub fn ContainerBuilder::bind_border(
  self : ContainerBuilder,
  getter : () -> (Color, Double),
) -> Unit {
  match self.record {
    Some(rec) => bind_box_border(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ContainerBuilder::corner_radius(
  self : ContainerBuilder,
  radius : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_corner_radius(self.core, rec, radius)
    None => ()
  }
}

///|
pub fn ContainerBuilder::clips_to_bounds(
  self : ContainerBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) if rec.visual.clips_to_bounds != enabled => {
      rec.visual.clips_to_bounds = enabled
      self.core.dirty_box_styles[rec.id] = ()
    }
    _ => ()
  }
}

///|
pub fn ContainerBuilder::blocks_pointer_events(
  self : ContainerBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) if rec.visual.blocks_pointer_events != enabled => {
      rec.visual.blocks_pointer_events = enabled
      self.core.dirty_box_styles[rec.id] = ()
    }
    _ => ()
  }
}

///|
pub fn ContainerBuilder::hidden(
  self : ContainerBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.hidden_effect {
        Some(h) => {
          h.dispose()
          rec.hidden_effect = None
        }
        None => ()
      }
      set_box_hidden(self.core, rec, enabled)
    }
    None => ()
  }
}

///|
pub fn ContainerBuilder::bind_hidden(
  self : ContainerBuilder,
  getter : () -> Bool,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_hidden(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ContainerBuilder::test_id(self : ContainerBuilder, id : String) -> Unit {
  match self.record {
    Some(rec) => set_box_test_id(self.core, rec, id)
    None => ()
  }
}

///|
pub fn ContainerBuilder::opacity(
  self : ContainerBuilder,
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
pub fn ContainerBuilder::bind_opacity(
  self : ContainerBuilder,
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ContainerBuilder::a11y(
  self : ContainerBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::Group,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn ContainerBuilder::bind_a11y_label(
  self : ContainerBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ContainerBuilder::on_pointer(
  self : ContainerBuilder,
  handler : (PointerEvent) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_pointer_handler(self.core, rec, handler)
    None => ()
  }
}

///|
pub fn ContainerBuilder::children(
  self : ContainerBuilder,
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
        in_stack: self.is_stack,
      }
      self.core.rt.untrack(() => rec.owner.with_scope(() => build(child_ctx)))
    }
    _ => ()
  }
}

///|
/// Terminates a container cascade with `Unit` (zero `ignore(...)` warnings).
pub fn ContainerBuilder::mount(self : ContainerBuilder) -> Unit {
  ignore(self)
}

///|
/// Terminates a container cascade and returns its lightweight `ViewHandle`.
pub fn ContainerBuilder::handle(self : ContainerBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}

///|
/// Cascade (`..`) builder for nestable native pressable containers (`REQ-01`, `D-02`).
pub struct PressableBuilder {
  priv core : UiCore
  priv record : ViewRecord?
}

///|
/// Creates a Run-Once nestable interactive pressable container (`ViewKind::Pressable`,
/// default `flex_column()`, `A11yRole::Button`, `pressed_opacity = 1.0`).
pub fn pressable(ctx : ViewCtx) -> PressableBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_style = @layout.flex_column()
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
        @ui_wire.ViewKind::Pressable,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::Button,
      )
      ctx.core.views[vid] = record
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), }
    }
    None => { core: ctx.core, record: None, }
  }
}

///|
pub fn PressableBuilder::style(
  self : PressableBuilder,
  s : @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn PressableBuilder::bind_style(
  self : PressableBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn PressableBuilder::position(
  self : PressableBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn PressableBuilder::background(
  self : PressableBuilder,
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
pub fn PressableBuilder::bind_background(
  self : PressableBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn PressableBuilder::border(
  self : PressableBuilder,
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
pub fn PressableBuilder::bind_border(
  self : PressableBuilder,
  getter : () -> (Color, Double),
) -> Unit {
  match self.record {
    Some(rec) => bind_box_border(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn PressableBuilder::corner_radius(
  self : PressableBuilder,
  radius : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_corner_radius(self.core, rec, radius)
    None => ()
  }
}

///|
pub fn PressableBuilder::clips_to_bounds(
  self : PressableBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) if rec.visual.clips_to_bounds != enabled => {
      rec.visual.clips_to_bounds = enabled
      self.core.dirty_box_styles[rec.id] = ()
    }
    _ => ()
  }
}

///|
pub fn PressableBuilder::opacity(
  self : PressableBuilder,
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
pub fn PressableBuilder::bind_opacity(
  self : PressableBuilder,
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn PressableBuilder::a11y(
  self : PressableBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::Button,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn PressableBuilder::bind_a11y_label(
  self : PressableBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn PressableBuilder::test_id(self : PressableBuilder, id : String) -> Unit {
  match self.record {
    Some(rec) => set_box_test_id(self.core, rec, id)
    None => ()
  }
}

///|
pub fn PressableBuilder::disabled(
  self : PressableBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.disabled_effect {
        Some(h) => {
          h.dispose()
          rec.disabled_effect = None
        }
        None => ()
      }
      set_box_disabled(self.core, rec, enabled)
    }
    None => ()
  }
}

///|
pub fn PressableBuilder::bind_disabled(
  self : PressableBuilder,
  getter : () -> Bool,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_disabled(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn PressableBuilder::hidden(
  self : PressableBuilder,
  enabled : Bool,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.hidden_effect {
        Some(h) => {
          h.dispose()
          rec.hidden_effect = None
        }
        None => ()
      }
      set_box_hidden(self.core, rec, enabled)
    }
    None => ()
  }
}

///|
pub fn PressableBuilder::bind_hidden(
  self : PressableBuilder,
  getter : () -> Bool,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_hidden(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn PressableBuilder::pressed_opacity(
  self : PressableBuilder,
  value : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_pressed_opacity(self.core, rec, value)
    None => ()
  }
}

///|
pub fn PressableBuilder::hit_slop(
  self : PressableBuilder,
  inset : Double,
) -> Unit {
  match self.record {
    Some(rec) =>
      set_box_hit_slop_edges(self.core, rec, inset, inset, inset, inset)
    None => ()
  }
}

///|
pub fn PressableBuilder::hit_slop_edges(
  self : PressableBuilder,
  top~ : Double = 0.0,
  left~ : Double = 0.0,
  bottom~ : Double = 0.0,
  right~ : Double = 0.0,
) -> Unit {
  match self.record {
    Some(rec) =>
      set_box_hit_slop_edges(self.core, rec, top, left, bottom, right)
    None => ()
  }
}

///|
pub fn PressableBuilder::on_press(
  self : PressableBuilder,
  handler : () -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_press_handler(self.core, rec, handler)
    None => ()
  }
}

///|
pub fn PressableBuilder::on_press_state(
  self : PressableBuilder,
  handler : (Bool) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_press_state_handler(self.core, rec, handler)
    None => ()
  }
}

///|
pub fn PressableBuilder::on_pointer(
  self : PressableBuilder,
  handler : (PointerEvent) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_pointer_handler(self.core, rec, handler)
    None => ()
  }
}

///|
pub fn PressableBuilder::children(
  self : PressableBuilder,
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
/// Terminates a pressable cascade with `Unit` (zero `ignore(...)` warnings).
pub fn PressableBuilder::mount(self : PressableBuilder) -> Unit {
  ignore(self)
}

///|
/// Terminates a pressable cascade and returns its lightweight `ViewHandle`.
pub fn PressableBuilder::handle(self : PressableBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}

///|
/// Cascade (`..`) builder for reactive or static text views.
pub struct TextBuilder {
  priv core : UiCore
  priv record : ViewRecord?
}

///|
/// Creates a Run-Once reactive text element with a dedicated `text_layout_scope`.
pub fn text(ctx : ViewCtx, content : () -> String) -> TextBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_style = @layout.BoxStyle::default()
      let record = make_base_record(
        vid,
        @ui_wire.ViewKind::Text,
        ctx.in_stack,
        scope,
        @layout.LayoutNodeId::invalid(),
        default_style,
        @ui_wire.A11yRole::Text,
      )
      record.text_fn = bind_scoped_cell(
        ctx.core.rt,
        scope,
        record.text_fn,
        content,
      )
      ctx.slot_list.push(ChildSlot::Direct(vid))
      let sibling_idx = index_of_direct_in_slots(
        ctx.core.parent_slots(ctx.parent_view_id),
        vid,
      )
      ctx.core.views[vid] = record
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      ctx.core.mount_text_layout_for_text_view(
        record,
        ctx.parent_layout,
        sibling_idx,
      )
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), }
    }
    None => { core: ctx.core, record: None, }
  }
}

///|
/// Creates a Run-Once static text element.
pub fn static_text(ctx : ViewCtx, value : String) -> TextBuilder {
  text(ctx, () => value)
}

///|
pub fn TextBuilder::style(self : TextBuilder, s : @layout.BoxStyle) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn TextBuilder::bind_style(
  self : TextBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextBuilder::position(
  self : TextBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
fn refresh_text_binding(core : UiCore, rec : ViewRecord) -> Unit {
  if rec.text_layout_node.is_valid() {
    let text_fn_cell = rec.text_fn
    let ts_ref = rec.text_style
    ignore(
      core.engine.bind_text(rec.text_layout_node, scheduler=core.scheduler, () => {
        let s = match text_fn_cell {
          Some(cell) =>
            match cell.get() {
              Some(f) => f()
              None => ""
            }
          None => ""
        }
        (s, scaled_text_style(core, ts_ref.val))
      }),
    )
  }
}

///|
fn apply_text_style_meta(core : UiCore, rec : ViewRecord) -> Unit {
  let encoded_family = @ui_wire.encode_text_layout_meta(
    rec.base_font_family,
    rec.text_align.to_code(),
    rec.text_ellipsis,
  )
  let next_ts = rec.text_style.val.with_font_family(encoded_family)
  if rec.text_style.val != next_ts {
    rec.text_style.val = next_ts
    refresh_text_binding(core, rec)
  }
}

///|
pub fn TextBuilder::text_style(
  self : TextBuilder,
  ts : @layout.TextStyle,
) -> Unit {
  match self.record {
    Some(rec) => {
      let (clean_family, _, _) = @ui_wire.decode_text_layout_meta(
        ts.font_family(),
      )
      rec.base_font_family = clean_family
      let encoded_family = @ui_wire.encode_text_layout_meta(
        rec.base_font_family,
        rec.text_align.to_code(),
        rec.text_ellipsis,
      )
      rec.text_style.val = ts.with_font_family(encoded_family)
      refresh_text_binding(self.core, rec)
    }
    None => ()
  }
}

///|
pub fn TextBuilder::font_size(self : TextBuilder, size : Double) -> Unit {
  match self.record {
    Some(rec) => {
      rec.text_style.val = rec.text_style.val.with_font_size(size)
      refresh_text_binding(self.core, rec)
    }
    None => ()
  }
}

///|
pub fn TextBuilder::font_weight(
  self : TextBuilder,
  weight : FontWeight,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.font_weight_effect {
        Some(h) => {
          h.dispose()
          rec.font_weight_effect = None
        }
        None => ()
      }
      let next_w = @layout.FontWeight::new(weight.to_code())
      if rec.text_style.val.font_weight() != next_w {
        rec.text_style.val = rec.text_style.val.with_font_weight(next_w)
        refresh_text_binding(self.core, rec)
      }
    }
    None => ()
  }
}

///|
pub fn TextBuilder::bind_font_weight(
  self : TextBuilder,
  getter : () -> FontWeight,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.font_weight_effect {
        Some(h) => {
          h.dispose()
          rec.font_weight_effect = None
        }
        None => ()
      }
      let core = self.core
      let eff = rec.owner.with_scope(() => {
        @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
          let next_w = @layout.FontWeight::new(getter().to_code())
          if rec.text_style.val.font_weight() != next_w {
            rec.text_style.val = rec.text_style.val.with_font_weight(next_w)
            core.rt.untrack(() => refresh_text_binding(core, rec))
          }
        })
      })
      rec.font_weight_effect = Some(eff)
    }
    None => ()
  }
}

///|
pub fn TextBuilder::text_align(self : TextBuilder, align : TextAlign) -> Unit {
  match self.record {
    Some(rec) if rec.text_align != align => {
      rec.text_align = align
      apply_text_style_meta(self.core, rec)
    }
    _ => ()
  }
}

///|
pub fn TextBuilder::max_lines(self : TextBuilder, lines : Int32) -> Unit {
  match self.record {
    Some(rec) => {
      let next_ml : Int32? = if lines > 0 { Some(lines) } else { None }
      if rec.text_style.val.max_lines() != next_ml {
        rec.text_style.val = rec.text_style.val.with_max_lines(next_ml)
        refresh_text_binding(self.core, rec)
      }
    }
    None => ()
  }
}

///|
pub fn TextBuilder::ellipsis(self : TextBuilder, enabled : Bool) -> Unit {
  match self.record {
    Some(rec) if rec.text_ellipsis != enabled => {
      rec.text_ellipsis = enabled
      apply_text_style_meta(self.core, rec)
    }
    _ => ()
  }
}

///|
fn set_text_color_internal(
  core : UiCore,
  rec : ViewRecord,
  color : Color,
) -> Unit {
  let rgba = color.to_rgba_u32()
  if rec.text_rgba != rgba {
    rec.text_rgba = rgba
    core.dirty_text_visuals[rec.id] = ()
  }
}

///|
fn bind_text_color_internal(
  core : UiCore,
  rec : ViewRecord,
  getter : () -> Color,
) -> Unit {
  match rec.text_color_effect {
    Some(h) => {
      h.dispose()
      rec.text_color_effect = None
    }
    None => ()
  }
  let eff = rec.owner.with_scope(() => {
    @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
      set_text_color_internal(core, rec, getter())
    })
  })
  rec.text_color_effect = Some(eff)
}

///|
pub fn TextBuilder::color(self : TextBuilder, color : Color) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.text_color_effect {
        Some(h) => {
          h.dispose()
          rec.text_color_effect = None
        }
        None => ()
      }
      set_text_color_internal(self.core, rec, color)
    }
    None => ()
  }
}

///|
pub fn TextBuilder::bind_color(
  self : TextBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_text_color_internal(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextBuilder::background(self : TextBuilder, color : Color) -> Unit {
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
pub fn TextBuilder::bind_background(
  self : TextBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextBuilder::opacity(self : TextBuilder, value : Double) -> Unit {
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
pub fn TextBuilder::bind_opacity(
  self : TextBuilder,
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextBuilder::a11y(
  self : TextBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::Text,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn TextBuilder::bind_a11y_label(
  self : TextBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn TextBuilder::test_id(self : TextBuilder, id : String) -> Unit {
  match self.record {
    Some(rec) => set_box_test_id(self.core, rec, id)
    None => ()
  }
}

///|
pub fn TextBuilder::mount(self : TextBuilder) -> Unit {
  ignore(self)
}

///|
pub fn TextBuilder::handle(self : TextBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}

///|
/// Cascade (`..`) builder for interactive mobile button views.
pub struct ButtonBuilder {
  priv core : UiCore
  priv record : ViewRecord?
}

///|
/// Creates a Run-Once interactive button with a dedicated child `text_layout_scope`
/// and auto-cleared `on_press` / `on_pointer` callback slots.
pub fn button(ctx : ViewCtx, label : () -> String) -> ButtonBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_style = @layout.flex_row()
        .with_align_items(@layout.AlignItems::Center)
        .with_justify_content(@layout.JustifyContent::Center)
        .with_padding(@layout.edges_xy(14.0, 8.0))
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
        @ui_wire.ViewKind::Button,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::Button,
      )
      record.visual.bg_rgba = Color::rgb(37, 99, 235).to_rgba_u32()
      record.visual.corner_radius = 8.0
      record.text_rgba = Color::white().to_rgba_u32()
      record.text_align = TextAlign::Center
      let init_family = @ui_wire.encode_text_layout_meta(
        record.base_font_family,
        record.text_align.to_code(),
        record.text_ellipsis,
      )
      record.text_style.val = record.text_style.val.with_font_family(
        init_family,
      )
      record.text_fn = bind_scoped_cell(
        ctx.core.rt,
        scope,
        record.text_fn,
        label,
      )
      ctx.core.views[vid] = record
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      ctx.core.mount_text_layout_for_button_view(record)
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), }
    }
    None => { core: ctx.core, record: None, }
  }
}

///|
/// Creates a Run-Once button with a static label.
pub fn static_button(ctx : ViewCtx, label : String) -> ButtonBuilder {
  button(ctx, () => label)
}

///|
pub fn ButtonBuilder::style(self : ButtonBuilder, s : @layout.BoxStyle) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn ButtonBuilder::bind_style(
  self : ButtonBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ButtonBuilder::position(
  self : ButtonBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn ButtonBuilder::text_style(
  self : ButtonBuilder,
  ts : @layout.TextStyle,
) -> Unit {
  match self.record {
    Some(rec) => {
      let (clean_family, _, _) = @ui_wire.decode_text_layout_meta(
        ts.font_family(),
      )
      rec.base_font_family = clean_family
      let encoded_family = @ui_wire.encode_text_layout_meta(
        rec.base_font_family,
        rec.text_align.to_code(),
        rec.text_ellipsis,
      )
      rec.text_style.val = ts.with_font_family(encoded_family)
      refresh_text_binding(self.core, rec)
    }
    None => ()
  }
}

///|
pub fn ButtonBuilder::font_size(self : ButtonBuilder, size : Double) -> Unit {
  match self.record {
    Some(rec) => {
      rec.text_style.val = rec.text_style.val.with_font_size(size)
      refresh_text_binding(self.core, rec)
    }
    None => ()
  }
}

///|
pub fn ButtonBuilder::font_weight(
  self : ButtonBuilder,
  weight : FontWeight,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.font_weight_effect {
        Some(h) => {
          h.dispose()
          rec.font_weight_effect = None
        }
        None => ()
      }
      let next_w = @layout.FontWeight::new(weight.to_code())
      if rec.text_style.val.font_weight() != next_w {
        rec.text_style.val = rec.text_style.val.with_font_weight(next_w)
        refresh_text_binding(self.core, rec)
      }
    }
    None => ()
  }
}

///|
pub fn ButtonBuilder::bind_font_weight(
  self : ButtonBuilder,
  getter : () -> FontWeight,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.font_weight_effect {
        Some(h) => {
          h.dispose()
          rec.font_weight_effect = None
        }
        None => ()
      }
      let core = self.core
      let eff = rec.owner.with_scope(() => {
        @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
          let next_w = @layout.FontWeight::new(getter().to_code())
          if rec.text_style.val.font_weight() != next_w {
            rec.text_style.val = rec.text_style.val.with_font_weight(next_w)
            core.rt.untrack(() => refresh_text_binding(core, rec))
          }
        })
      })
      rec.font_weight_effect = Some(eff)
    }
    None => ()
  }
}

///|
pub fn ButtonBuilder::text_align(
  self : ButtonBuilder,
  align : TextAlign,
) -> Unit {
  match self.record {
    Some(rec) if rec.text_align != align => {
      rec.text_align = align
      apply_text_style_meta(self.core, rec)
    }
    _ => ()
  }
}

///|
pub fn ButtonBuilder::max_lines(self : ButtonBuilder, lines : Int32) -> Unit {
  match self.record {
    Some(rec) => {
      let next_ml : Int32? = if lines > 0 { Some(lines) } else { None }
      if rec.text_style.val.max_lines() != next_ml {
        rec.text_style.val = rec.text_style.val.with_max_lines(next_ml)
        refresh_text_binding(self.core, rec)
      }
    }
    None => ()
  }
}

///|
pub fn ButtonBuilder::ellipsis(self : ButtonBuilder, enabled : Bool) -> Unit {
  match self.record {
    Some(rec) if rec.text_ellipsis != enabled => {
      rec.text_ellipsis = enabled
      apply_text_style_meta(self.core, rec)
    }
    _ => ()
  }
}

///|
pub fn ButtonBuilder::text_color(self : ButtonBuilder, color : Color) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.text_color_effect {
        Some(h) => {
          h.dispose()
          rec.text_color_effect = None
        }
        None => ()
      }
      set_text_color_internal(self.core, rec, color)
    }
    None => ()
  }
}

///|
pub fn ButtonBuilder::bind_text_color(
  self : ButtonBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_text_color_internal(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ButtonBuilder::background(self : ButtonBuilder, color : Color) -> Unit {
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
pub fn ButtonBuilder::bind_background(
  self : ButtonBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ButtonBuilder::border(
  self : ButtonBuilder,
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
pub fn ButtonBuilder::bind_border(
  self : ButtonBuilder,
  getter : () -> (Color, Double),
) -> Unit {
  match self.record {
    Some(rec) => bind_box_border(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ButtonBuilder::corner_radius(
  self : ButtonBuilder,
  radius : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_corner_radius(self.core, rec, radius)
    None => ()
  }
}

///|
pub fn ButtonBuilder::opacity(self : ButtonBuilder, value : Double) -> Unit {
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
pub fn ButtonBuilder::bind_opacity(
  self : ButtonBuilder,
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ButtonBuilder::a11y(
  self : ButtonBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::Button,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn ButtonBuilder::bind_a11y_label(
  self : ButtonBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ButtonBuilder::test_id(self : ButtonBuilder, id : String) -> Unit {
  match self.record {
    Some(rec) => set_box_test_id(self.core, rec, id)
    None => ()
  }
}

///|
pub fn ButtonBuilder::disabled(self : ButtonBuilder, enabled : Bool) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.disabled_effect {
        Some(h) => {
          h.dispose()
          rec.disabled_effect = None
        }
        None => ()
      }
      set_box_disabled(self.core, rec, enabled)
    }
    None => ()
  }
}

///|
pub fn ButtonBuilder::bind_disabled(
  self : ButtonBuilder,
  getter : () -> Bool,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_disabled(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ButtonBuilder::pressed_opacity(
  self : ButtonBuilder,
  value : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_pressed_opacity(self.core, rec, value)
    None => ()
  }
}

///|
pub fn ButtonBuilder::hit_slop(self : ButtonBuilder, inset : Double) -> Unit {
  match self.record {
    Some(rec) =>
      set_box_hit_slop_edges(self.core, rec, inset, inset, inset, inset)
    None => ()
  }
}

///|
pub fn ButtonBuilder::hit_slop_edges(
  self : ButtonBuilder,
  top~ : Double = 0.0,
  left~ : Double = 0.0,
  bottom~ : Double = 0.0,
  right~ : Double = 0.0,
) -> Unit {
  match self.record {
    Some(rec) =>
      set_box_hit_slop_edges(self.core, rec, top, left, bottom, right)
    None => ()
  }
}

///|
pub fn ButtonBuilder::on_press(
  self : ButtonBuilder,
  handler : () -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_press_handler(self.core, rec, handler)
    None => ()
  }
}

///|
pub fn ButtonBuilder::on_pointer(
  self : ButtonBuilder,
  handler : (PointerEvent) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_pointer_handler(self.core, rec, handler)
    None => ()
  }
}

///|
pub fn ButtonBuilder::mount(self : ButtonBuilder) -> Unit {
  ignore(self)
}

///|
pub fn ButtonBuilder::handle(self : ButtonBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}

///|
/// Cascade (`..`) builder for asynchronous image views with intrinsic size backfill.
pub struct ImageBuilder {
  priv core : UiCore
  priv record : ViewRecord?
}

///|
fn create_image_view(
  ctx : ViewCtx,
  initial_source : String,
  reactive_source : (() -> String)?,
) -> ImageBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_style = @layout.BoxStyle::default()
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
        @ui_wire.ViewKind::Image,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::Image,
      )
      ctx.core.views[vid] = record
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      match reactive_source {
        Some(getter) =>
          ignore(
            scope.with_scope(() => {
              @delta.autorun_with_options(
                ctx.core.rt,
                scheduler=ctx.core.scheduler,
                _ctx => {
                  let next_src = getter()
                  if record.image_request_id == 0 ||
                    record.image_source != next_src {
                    record.image_source = next_src
                    record.image_request_id = ctx.core.allocate_image_request_id()
                    record.intrinsic_size.val = None
                    ctx.core.apply_image_layout_style(record)
                    ctx.core.dirty_images[vid] = ()
                  }
                },
              )
            }),
          )
        None => {
          record.image_source = initial_source
          record.image_request_id = ctx.core.allocate_image_request_id()
          ctx.core.dirty_images[vid] = ()
        }
      }
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), }
    }
    None => { core: ctx.core, record: None, }
  }
}

///|
/// Creates a Run-Once static-source image element.
pub fn image(ctx : ViewCtx, source : String) -> ImageBuilder {
  create_image_view(ctx, source, None)
}

///|
/// Creates a Run-Once reactive-source image element (allocates a fresh `request_id`
/// whenever `source()` changes, discarding stale async callbacks).
pub fn image_reactive(ctx : ViewCtx, source : () -> String) -> ImageBuilder {
  create_image_view(ctx, "", Some(source))
}

///|
pub fn ImageBuilder::style(self : ImageBuilder, s : @layout.BoxStyle) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.style_effect {
        Some(h) => {
          h.dispose()
          rec.style_effect = None
        }
        None => ()
      }
      rec.base_style.val = s
      self.core.apply_image_layout_style(rec)
    }
    None => ()
  }
}

///|
pub fn ImageBuilder::bind_style(
  self : ImageBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.style_effect {
        Some(h) => {
          h.dispose()
          rec.style_effect = None
        }
        None => ()
      }
      let eff = rec.owner.with_scope(() => {
        @delta.autorun_with_options(
          self.core.rt,
          scheduler=self.core.scheduler,
          _ctx => {
            rec.base_style.val = getter()
            self.core.apply_image_layout_style(rec)
          },
        )
      })
      rec.style_effect = Some(eff)
    }
    None => ()
  }
}

///|
pub fn ImageBuilder::position(
  self : ImageBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn ImageBuilder::tint(self : ImageBuilder, color : Color) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.image_tint_effect {
        Some(h) => {
          h.dispose()
          rec.image_tint_effect = None
        }
        None => ()
      }
      let rgba = color.to_rgba_u32()
      if rec.image_tint != rgba {
        rec.image_tint = rgba
        self.core.dirty_images[rec.id] = ()
      }
    }
    None => ()
  }
}

///|
pub fn ImageBuilder::bind_tint(
  self : ImageBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => {
      match rec.image_tint_effect {
        Some(h) => {
          h.dispose()
          rec.image_tint_effect = None
        }
        None => ()
      }
      let eff = rec.owner.with_scope(() => {
        @delta.autorun_with_options(
          self.core.rt,
          scheduler=self.core.scheduler,
          _ctx => {
            let rgba = getter().to_rgba_u32()
            if rec.image_tint != rgba {
              rec.image_tint = rgba
              self.core.dirty_images[rec.id] = ()
            }
          },
        )
      })
      rec.image_tint_effect = Some(eff)
    }
    None => ()
  }
}

///|
pub fn ImageBuilder::background(self : ImageBuilder, color : Color) -> Unit {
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
pub fn ImageBuilder::bind_background(
  self : ImageBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ImageBuilder::corner_radius(
  self : ImageBuilder,
  radius : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_corner_radius(self.core, rec, radius)
    None => ()
  }
}

///|
pub fn ImageBuilder::opacity(self : ImageBuilder, value : Double) -> Unit {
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
pub fn ImageBuilder::bind_opacity(
  self : ImageBuilder,
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ImageBuilder::a11y(
  self : ImageBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::Image,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn ImageBuilder::bind_a11y_label(
  self : ImageBuilder,
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn ImageBuilder::on_loaded(
  self : ImageBuilder,
  handler : (Double, Double) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => {
      let slot_opt = bind_scoped_callback(
        self.core.rt,
        rec.owner,
        rec.image_loaded_slot,
        pair => handler(pair.0, pair.1),
      )
      rec.image_loaded_slot = slot_opt
      match slot_opt {
        Some(slot) => self.core.image_loaded_handlers[rec.id] = slot
        None => ()
      }
    }
    None => ()
  }
}

///|
pub fn ImageBuilder::on_failed(
  self : ImageBuilder,
  handler : () -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => {
      let slot_opt = bind_scoped_action(
        self.core.rt,
        rec.owner,
        rec.image_failed_slot,
        handler,
      )
      rec.image_failed_slot = slot_opt
      match slot_opt {
        Some(slot) => self.core.image_failed_handlers[rec.id] = slot
        None => ()
      }
    }
    None => ()
  }
}

///|
pub fn ImageBuilder::test_id(self : ImageBuilder, id : String) -> Unit {
  match self.record {
    Some(rec) => set_box_test_id(self.core, rec, id)
    None => ()
  }
}

///|
pub fn ImageBuilder::mount(self : ImageBuilder) -> Unit {
  ignore(self)
}

///|
pub fn ImageBuilder::handle(self : ImageBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}
