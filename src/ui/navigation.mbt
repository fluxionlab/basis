///|
priv struct NavPageEntry {
  key : String
  scope : @delta.OwnerScope
  slot : DynamicSlot
  wrapper_view_id : Int32
  wrapper_layout_node : @layout.LayoutNodeId
  disposed : Ref[Bool]
}

///|
priv struct NavOverlayRecord {
  view_id : Int32
  is_sheet : Bool
  core : UiCore
  owner : @delta.OwnerScope
  container_record : ViewRecord
  mut root_page : NavPageEntry?
  pushed_pages : Array[NavPageEntry]
  departing_overlays : Array[NavPageEntry]
  mut last_tx : Int32
  mut active_tx : Int32
  mut progress : Double
  mut pending_restore_focus : Bool
  mut detached : Bool
  disposal_counter : Ref[Int32]
  mut commit_count : Int32
  mut cancel_count : Int32
  depth_atom : @delta.Atom[Int32]
  top_key_atom : @delta.Atom[String]
  open_atom : @delta.Atom[Bool]
  tx_atom : @delta.Atom[Int32]
  progress_atom : @delta.Atom[Double]
  mut on_dismiss_slot : @delta.ScopedAction?
  mut on_tx_cancel_slot : @delta.ScopedCallback[Int32, Unit]?
  mut on_tx_commit_slot : @delta.ScopedCallback[Int32, Unit]?
  mut nav_ctrl_binding_ref : Ref[NavOverlayRecord?]?
  mut sheet_ctrl_binding_ref : Ref[NavOverlayRecord?]?
}

///|
fn NavOverlayRecord::active_page_view_id(self : NavOverlayRecord) -> Int32 {
  if !self.pushed_pages.is_empty() {
    self.pushed_pages[self.pushed_pages.length() - 1].wrapper_view_id
  } else {
    match self.root_page {
      Some(rp) => rp.wrapper_view_id
      None => 0
    }
  }
}

///|
fn NavOverlayRecord::can_dismiss_or_pop(self : NavOverlayRecord) -> Bool {
  !self.pushed_pages.is_empty()
}

///|
fn NavOverlayRecord::to_wire(
  self : NavOverlayRecord,
  include_restore_focus~ : Bool = true,
) -> @ui_wire.WireNavOverlayProps {
  let has_overlay = !self.pushed_pages.is_empty()
  @ui_wire.WireNavOverlayProps::new(
    active_page_view_id=self.active_page_view_id(),
    transaction_id=self.active_tx,
    modal_a11y_isolate=has_overlay,
    restore_focus=include_restore_focus && self.pending_restore_focus,
    sheet_open=self.is_sheet && has_overlay,
    progress=self.progress,
  )
}

///|
fn NavOverlayRecord::to_stats(self : NavOverlayRecord) -> NavOverlayStats {
  let depth = if self.is_sheet {
    self.pushed_pages.length()
  } else {
    (if self.root_page is Some(_) { 1 } else { 0 }) + self.pushed_pages.length()
  }
  {
    depth,
    sheet_open: self.is_sheet && !self.pushed_pages.is_empty(),
    active_page_view_id: self.active_page_view_id(),
    active_transaction_id: self.active_tx,
    last_transaction_id: self.last_tx,
    progress: self.progress,
    departing_count: self.departing_overlays.length(),
    disposal_count: self.disposal_counter.val,
    commit_count: self.commit_count,
    cancel_count: self.cancel_count,
  }
}

///|
fn NavOverlayRecord::sync_atoms(self : NavOverlayRecord) -> Unit {
  let depth = if self.is_sheet {
    self.pushed_pages.length()
  } else {
    (if self.root_page is Some(_) { 1 } else { 0 }) + self.pushed_pages.length()
  }
  let top_key = if !self.pushed_pages.is_empty() {
    self.pushed_pages[self.pushed_pages.length() - 1].key
  } else {
    match self.root_page {
      Some(rp) => rp.key
      None => ""
    }
  }
  let is_open = self.is_sheet && !self.pushed_pages.is_empty()
  self.core.rt.batch(() => {
    self.depth_atom.set(depth)
    self.top_key_atom.set(top_key)
    self.open_atom.set(is_open)
    self.tx_atom.set(self.active_tx)
    self.progress_atom.set(self.progress)
  })
}

///|
fn NavOverlayRecord::mount_entry(
  self : NavOverlayRecord,
  key : String,
  build : (ViewCtx) -> Unit,
  is_sheet_panel : Bool,
) -> NavPageEntry? {
  guard !self.core.disposed &&
    self.core.rt.try_create_child_scope(owner=self.owner) is Some(page_scope) else {
    return None
  }
  let entry_disposed : Ref[Bool] = Ref(false)
  let disp_counter = self.disposal_counter
  page_scope.on_cleanup(() => {
    if !entry_disposed.val {
      entry_disposed.val = true
      disp_counter.val = disp_counter.val + 1
    }
  })
  let dyn_slot : DynamicSlot = { id: self.core.allocate_slot_id(), slots: [], }
  self.container_record.slots.push(ChildSlot::Dynamic(dyn_slot))
  let slot_ctx : ViewCtx = {
    core: self.core,
    owner: page_scope,
    parent_view_id: self.view_id,
    parent_layout: self.container_record.layout_node,
    slot_list: dyn_slot.slots,
    in_stack: !is_sheet_panel,
  }
  let wrapper_style = if is_sheet_panel {
    @layout.flex_column().with_width(@layout.percent(1.0))
  } else {
    @layout.flex_column()
    .with_position(@layout.Position::Absolute)
    .with_inset(@layout.dim_edges_uniform(@layout.px(0.0)))
    .with_size(@layout.percent(1.0), @layout.percent(1.0))
  }
  let wrapper_handle = self.core.rt.untrack(() => {
    page_scope.with_scope(() => {
      let cb = column(slot_ctx)
      cb.style(wrapper_style)
      cb.a11y(
        role=if is_sheet_panel {
          @ui_wire.A11yRole::Sheet
        } else {
          @ui_wire.A11yRole::Group
        },
        label=key,
      )
      cb.children(page_ctx => build(page_ctx))
      cb.handle()
    })
  })
  let wid = wrapper_handle.view_id()
  let wlayout = match self.core.views.get(wid) {
    Some(r) => r.layout_node
    None => @layout.LayoutNodeId::invalid()
  }
  Some({
    key,
    scope: page_scope,
    slot: dyn_slot,
    wrapper_view_id: wid,
    wrapper_layout_node: wlayout,
    disposed: entry_disposed,
  })
}

///|
fn NavOverlayRecord::detach_to_departing(
  self : NavOverlayRecord,
  entry : NavPageEntry,
) -> Unit {
  // 1. Detach all nested nav overlays & canvases (cancelling active canvas pointers) immediately.
  if entry.wrapper_view_id > 0 {
    self.core.detach_departing_subtree(entry.wrapper_view_id)
  }
  // 2. Remove from container slots and layout tree so next flush emits RemoveChild + DestroyView.
  ignore(remove_dynamic_from_slots(self.container_record.slots, entry.slot.id))
  if self.container_record.layout_node.is_valid() &&
    entry.wrapper_layout_node.is_valid() {
    ignore(
      self.core.engine.remove_child(
        self.container_record.layout_node,
        entry.wrapper_layout_node,
      ),
    )
  }
  // 3. Keep OwnerScope alive in departing_overlays until host confirms downlink frame.
  self.departing_overlays.push(entry)
  self.core.topology_dirty = true
  self.core.dirty_nav_overlays[self.view_id] = ()
}

///|
fn NavOverlayRecord::dispose_all_departing(self : NavOverlayRecord) -> Unit {
  if self.departing_overlays.is_empty() {
    return
  }
  let batch = self.departing_overlays.copy()
  self.departing_overlays.clear()
  for entry in batch {
    if !entry.disposed.val {
      entry.scope.dispose()
    }
    entry.slot.slots.clear()
  }
}

///|
fn NavOverlayRecord::on_frame_accepted(self : NavOverlayRecord) -> Unit {
  self.pending_restore_focus = false
  self.dispose_all_departing()
}

///|
/// Reconnect semantics (`D-02`, `B-02`):
/// Dispose ONLY pending departing overlays; 100% preserve active pushed pages and open sheet,
/// and reset transient interactive gesture state (`last_tx = 0, active_tx = 0, progress = 0.0`).
fn NavOverlayRecord::prepare_for_reconnect(self : NavOverlayRecord) -> Unit {
  self.dispose_all_departing()
  self.last_tx = 0
  self.active_tx = 0
  self.progress = 0.0
  self.pending_restore_focus = false
  self.sync_atoms()
}

///|
fn NavOverlayRecord::push_page(
  self : NavOverlayRecord,
  key : String,
  build : (ViewCtx) -> Unit,
) -> Bool {
  if self.core.disposed || self.detached || self.is_sheet {
    return false
  }
  // Cancel any in-flight gesture cleanly before programmatic push.
  if self.active_tx != 0 {
    self.active_tx = 0
    self.progress = 0.0
  }
  self.pending_restore_focus = false
  match self.mount_entry(key, build, false) {
    Some(entry) => {
      self.pushed_pages.push(entry)
      self.core.topology_dirty = true
      self.core.dirty_nav_overlays[self.view_id] = ()
      self.sync_atoms()
      true
    }
    None => false
  }
}

///|
fn NavOverlayRecord::pop_page(self : NavOverlayRecord) -> Bool {
  if self.core.disposed ||
    self.detached ||
    self.is_sheet ||
    self.pushed_pages.is_empty() {
    return false
  }
  self.active_tx = 0
  self.progress = 0.0
  match self.pushed_pages.pop() {
    Some(entry) => {
      self.pending_restore_focus = true
      self.commit_count = self.commit_count + 1
      self.detach_to_departing(entry)
      self.sync_atoms()
      true
    }
    None => false
  }
}

///|
fn NavOverlayRecord::open_sheet(
  self : NavOverlayRecord,
  key : String,
  build : (ViewCtx) -> Unit,
) -> Bool {
  if self.core.disposed ||
    self.detached ||
    !self.is_sheet ||
    !self.pushed_pages.is_empty() {
    return false
  }
  self.active_tx = 0
  self.progress = 0.0
  self.pending_restore_focus = false
  match self.mount_entry(key, build, true) {
    Some(entry) => {
      self.pushed_pages.push(entry)
      self.core.topology_dirty = true
      self.core.dirty_nav_overlays[self.view_id] = ()
      self.sync_atoms()
      true
    }
    None => false
  }
}

///|
fn NavOverlayRecord::dismiss_sheet(self : NavOverlayRecord) -> Bool {
  if self.core.disposed ||
    self.detached ||
    !self.is_sheet ||
    self.pushed_pages.is_empty() {
    return false
  }
  self.active_tx = 0
  self.progress = 0.0
  match self.pushed_pages.pop() {
    Some(entry) => {
      self.pending_restore_focus = true
      self.commit_count = self.commit_count + 1
      self.detach_to_departing(entry)
      self.sync_atoms()
      match self.on_dismiss_slot {
        Some(slot) => ignore(slot.run())
        None => ()
      }
      true
    }
    None => false
  }
}

///|
fn NavOverlayRecord::handle_transaction(
  self : NavOverlayRecord,
  tx : @ui_wire.WireNavTransaction,
) -> Bool {
  if self.core.disposed || self.detached || !self.can_dismiss_or_pop() {
    return false
  }
  let tx_id = tx.transaction_id()
  match tx.phase() {
    Start => {
      guard self.active_tx == 0 && tx_id > self.last_tx else { return false }
      self.last_tx = tx_id
      self.active_tx = tx_id
      self.progress = tx.progress()
      self.core.dirty_nav_overlays[self.view_id] = ()
      self.sync_atoms()
      true
    }
    Progress => {
      guard self.active_tx == tx_id else { return false }
      self.progress = tx.progress()
      // Pure visual overlay update: do NOT set topology_dirty!
      self.core.dirty_nav_overlays[self.view_id] = ()
      self.sync_atoms()
      true
    }
    Cancel => {
      guard self.active_tx == tx_id else { return false }
      self.active_tx = 0
      self.progress = 0.0
      self.cancel_count = self.cancel_count + 1
      self.core.dirty_nav_overlays[self.view_id] = ()
      self.sync_atoms()
      match self.on_tx_cancel_slot {
        Some(slot) => ignore(slot.call(tx_id))
        None => ()
      }
      true
    }
    Commit => {
      guard self.active_tx == tx_id else { return false }
      self.active_tx = 0
      self.progress = 0.0
      match self.pushed_pages.pop() {
        Some(entry) => {
          self.pending_restore_focus = true
          self.commit_count = self.commit_count + 1
          self.detach_to_departing(entry)
          self.sync_atoms()
          match self.on_tx_commit_slot {
            Some(slot) => ignore(slot.call(tx_id))
            None => ()
          }
          if self.is_sheet {
            match self.on_dismiss_slot {
              Some(slot) => ignore(slot.run())
              None => ()
            }
          }
          true
        }
        None => false
      }
    }
  }
}

///|
/// Controller for a mounted `navigation_stack`. Automatically unlinks on cleanup
/// to prevent Perceus RC cycles.
pub struct NavController {
  priv binding : Ref[NavOverlayRecord?]
}

///|
pub fn NavController::new() -> NavController {
  { binding: Ref(None), }
}

///|
pub fn NavController::is_mounted(self : NavController) -> Bool {
  self.binding.val is Some(_)
}

///|
pub fn NavController::view_handle(self : NavController) -> ViewHandle {
  match self.binding.val {
    Some(o) => { id: o.view_id, }
    None => ViewHandle::invalid()
  }
}

///|
/// Pushes a Run-Once `ViewCtx` page subtree onto the stack inside an isolated child `@delta.OwnerScope`.
pub fn NavController::push(
  self : NavController,
  key : String,
  build : (ViewCtx) -> Unit,
) -> Bool {
  match self.binding.val {
    Some(o) => o.push_page(key, build)
    None => false
  }
}

///|
/// Programmatically pops the top pushed page (moves it to `departing_overlays` until host confirms).
pub fn NavController::pop(self : NavController) -> Bool {
  match self.binding.val {
    Some(o) => o.pop_page()
    None => false
  }
}

///|
/// Reactive stack depth (`1` = root page only).
pub fn NavController::depth(self : NavController) -> Int32 {
  match self.binding.val {
    Some(o) => o.depth_atom.get()
    None => 0
  }
}

///|
pub fn NavController::can_pop(self : NavController) -> Bool {
  self.depth() > 1
}

///|
/// Reactive key of the currently visible top page.
pub fn NavController::top_key(self : NavController) -> String {
  match self.binding.val {
    Some(o) => o.top_key_atom.get()
    None => ""
  }
}

///|
pub fn NavController::active_transaction_id(self : NavController) -> Int32 {
  match self.binding.val {
    Some(o) => o.tx_atom.get()
    None => 0
  }
}

///|
pub fn NavController::transition_progress(self : NavController) -> Double {
  match self.binding.val {
    Some(o) => o.progress_atom.get()
    None => 0.0
  }
}

///|
pub fn NavController::stats(self : NavController) -> NavOverlayStats? {
  match self.binding.val {
    Some(o) => Some(o.to_stats())
    None => None
  }
}

///|
/// Controller for a mounted `bottom_sheet`. Automatically unlinks on cleanup
/// to prevent Perceus RC cycles.
pub struct BottomSheetController {
  priv binding : Ref[NavOverlayRecord?]
}

///|
pub fn BottomSheetController::new() -> BottomSheetController {
  { binding: Ref(None), }
}

///|
pub fn BottomSheetController::is_mounted(self : BottomSheetController) -> Bool {
  self.binding.val is Some(_)
}

///|
pub fn BottomSheetController::view_handle(
  self : BottomSheetController,
) -> ViewHandle {
  match self.binding.val {
    Some(o) => { id: o.view_id, }
    None => ViewHandle::invalid()
  }
}

///|
/// Opens the bottom sheet with a Run-Once `ViewCtx` subtree inside an isolated child `@delta.OwnerScope`.
pub fn BottomSheetController::open(
  self : BottomSheetController,
  build : (ViewCtx) -> Unit,
  key~ : String = "sheet",
) -> Bool {
  match self.binding.val {
    Some(o) => o.open_sheet(key, build)
    None => false
  }
}

///|
/// Programmatically dismisses the bottom sheet (moves it to `departing_overlays` until host confirms).
pub fn BottomSheetController::dismiss(self : BottomSheetController) -> Bool {
  match self.binding.val {
    Some(o) => o.dismiss_sheet()
    None => false
  }
}

///|
/// Reactive open state of the bottom sheet.
pub fn BottomSheetController::is_open(self : BottomSheetController) -> Bool {
  match self.binding.val {
    Some(o) => o.open_atom.get()
    None => false
  }
}

///|
pub fn BottomSheetController::active_transaction_id(
  self : BottomSheetController,
) -> Int32 {
  match self.binding.val {
    Some(o) => o.tx_atom.get()
    None => 0
  }
}

///|
pub fn BottomSheetController::transition_progress(
  self : BottomSheetController,
) -> Double {
  match self.binding.val {
    Some(o) => o.progress_atom.get()
    None => 0.0
  }
}

///|
pub fn BottomSheetController::stats(
  self : BottomSheetController,
) -> NavOverlayStats? {
  match self.binding.val {
    Some(o) => Some(o.to_stats())
    None => None
  }
}

///|
/// Cascade (`..`) builder for arbitrarily composable interactive navigation stacks (`D-02`).
pub struct NavStackBuilder {
  priv core : UiCore
  priv record : ViewRecord?
  priv overlay : NavOverlayRecord?
}

///|
/// Creates a Run-Once composable interactive `navigation_stack` mounting `root` as its base page.
pub fn navigation_stack(
  ctx : ViewCtx,
  controller~ : NavController,
  root~ : (ViewCtx) -> Unit,
  root_key~ : String = "root",
) -> NavStackBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_style = @layout.flex_column()
        .with_flex_grow(1.0)
        .with_size(@layout.percent(1.0), @layout.percent(1.0))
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
        @ui_wire.ViewKind::NavigationStack,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::Group,
      )
      let (depth_atom, top_key_atom, open_atom, tx_atom, progress_atom) = scope.with_scope(() => {
          (
            @delta.atom(ctx.core.rt, 1),
            @delta.atom(ctx.core.rt, root_key),
            @delta.atom(ctx.core.rt, false),
            @delta.atom(ctx.core.rt, 0),
            @delta.atom(ctx.core.rt, 0.0),
          )
        },
      )
      let overlay : NavOverlayRecord = {
        view_id: vid,
        is_sheet: false,
        core: ctx.core,
        owner: scope,
        container_record: record,
        root_page: None,
        pushed_pages: [],
        departing_overlays: [],
        last_tx: 0,
        active_tx: 0,
        progress: 0.0,
        pending_restore_focus: false,
        detached: false,
        disposal_counter: Ref(0),
        commit_count: 0,
        cancel_count: 0,
        depth_atom,
        top_key_atom,
        open_atom,
        tx_atom,
        progress_atom,
        on_dismiss_slot: None,
        on_tx_cancel_slot: None,
        on_tx_commit_slot: None,
        nav_ctrl_binding_ref: Some(controller.binding),
        sheet_ctrl_binding_ref: None,
      }
      controller.binding.val = Some(overlay)
      ctx.core.views[vid] = record
      ctx.core.nav_overlays[vid] = overlay
      ctx.core.dirty_nav_overlays[vid] = ()
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      let core = ctx.core
      scope.on_cleanup(() => {
        overlay.detached = true
        match overlay.on_dismiss_slot {
          Some(s) => s.clear()
          None => ()
        }
        match overlay.on_tx_cancel_slot {
          Some(s) => s.clear()
          None => ()
        }
        match overlay.on_tx_commit_slot {
          Some(s) => s.clear()
          None => ()
        }
        overlay.on_dismiss_slot = None
        overlay.on_tx_cancel_slot = None
        overlay.on_tx_commit_slot = None
        match overlay.nav_ctrl_binding_ref {
          Some(r) => {
            match r.val {
              Some(bound) if physical_equal(bound, overlay) => r.val = None
              _ => ()
            }
            overlay.nav_ctrl_binding_ref = None
          }
          None => ()
        }
        overlay.dispose_all_departing()
        overlay.pushed_pages.clear()
        overlay.root_page = None
        core.nav_overlays.remove(vid)
        core.dirty_nav_overlays.remove(vid)
      })
      overlay.root_page = overlay.mount_entry(root_key, root, false)
      overlay.sync_atoms()
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), overlay: Some(overlay), }
    }
    None => { core: ctx.core, record: None, overlay: None, }
  }
}

///|
pub fn NavStackBuilder::style(
  self : NavStackBuilder,
  s : @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn NavStackBuilder::bind_style(
  self : NavStackBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn NavStackBuilder::position(
  self : NavStackBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn NavStackBuilder::background(
  self : NavStackBuilder,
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
pub fn NavStackBuilder::bind_background(
  self : NavStackBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn NavStackBuilder::a11y(
  self : NavStackBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::Group,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn NavStackBuilder::on_transaction_cancel(
  self : NavStackBuilder,
  handler : (Int32) -> Unit,
) -> Unit {
  match self.overlay {
    Some(o) =>
      o.on_tx_cancel_slot = bind_scoped_callback(
        self.core.rt,
        o.owner,
        o.on_tx_cancel_slot,
        handler,
      )
    None => ()
  }
}

///|
pub fn NavStackBuilder::on_transaction_commit(
  self : NavStackBuilder,
  handler : (Int32) -> Unit,
) -> Unit {
  match self.overlay {
    Some(o) =>
      o.on_tx_commit_slot = bind_scoped_callback(
        self.core.rt,
        o.owner,
        o.on_tx_commit_slot,
        handler,
      )
    None => ()
  }
}

///|
/// Terminates a `navigation_stack` cascade with `Unit` (zero `ignore(...)` warnings).
pub fn NavStackBuilder::mount(self : NavStackBuilder) -> Unit {
  ignore(self)
}

///|
/// Terminates a `navigation_stack` cascade and returns its lightweight `ViewHandle`.
pub fn NavStackBuilder::handle(self : NavStackBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}

///|
/// Cascade (`..`) builder for arbitrarily composable interactive bottom sheets (`D-02`).
pub struct BottomSheetBuilder {
  priv core : UiCore
  priv record : ViewRecord?
  priv overlay : NavOverlayRecord?
}

///|
/// Creates a Run-Once composable interactive `bottom_sheet` container.
pub fn bottom_sheet(
  ctx : ViewCtx,
  controller~ : BottomSheetController,
) -> BottomSheetBuilder {
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let vid = ctx.core.allocate_view_id()
      let default_style = @layout.flex_column()
        .with_position(@layout.Position::Absolute)
        .with_inset(@layout.dim_edges_uniform(@layout.px(0.0)))
        .with_justify_content(@layout.JustifyContent::FlexEnd)
      let layout_node = ctx.core.engine.create_node(
        style=default_style,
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
        @ui_wire.ViewKind::BottomSheet,
        ctx.in_stack,
        scope,
        layout_node,
        default_style,
        @ui_wire.A11yRole::Sheet,
      )
      record.explicit_position = Some(@layout.Position::Absolute)
      let (depth_atom, top_key_atom, open_atom, tx_atom, progress_atom) = scope.with_scope(() => {
          (
            @delta.atom(ctx.core.rt, 0),
            @delta.atom(ctx.core.rt, ""),
            @delta.atom(ctx.core.rt, false),
            @delta.atom(ctx.core.rt, 0),
            @delta.atom(ctx.core.rt, 0.0),
          )
        },
      )
      let overlay : NavOverlayRecord = {
        view_id: vid,
        is_sheet: true,
        core: ctx.core,
        owner: scope,
        container_record: record,
        root_page: None,
        pushed_pages: [],
        departing_overlays: [],
        last_tx: 0,
        active_tx: 0,
        progress: 0.0,
        pending_restore_focus: false,
        detached: false,
        disposal_counter: Ref(0),
        commit_count: 0,
        cancel_count: 0,
        depth_atom,
        top_key_atom,
        open_atom,
        tx_atom,
        progress_atom,
        on_dismiss_slot: None,
        on_tx_cancel_slot: None,
        on_tx_commit_slot: None,
        nav_ctrl_binding_ref: None,
        sheet_ctrl_binding_ref: Some(controller.binding),
      }
      controller.binding.val = Some(overlay)
      ctx.core.views[vid] = record
      ctx.core.nav_overlays[vid] = overlay
      ctx.core.dirty_nav_overlays[vid] = ()
      ctx.core.register_view_cleanup(record, ctx.slot_list)
      let core = ctx.core
      scope.on_cleanup(() => {
        overlay.detached = true
        match overlay.on_dismiss_slot {
          Some(s) => s.clear()
          None => ()
        }
        match overlay.on_tx_cancel_slot {
          Some(s) => s.clear()
          None => ()
        }
        match overlay.on_tx_commit_slot {
          Some(s) => s.clear()
          None => ()
        }
        overlay.on_dismiss_slot = None
        overlay.on_tx_cancel_slot = None
        overlay.on_tx_commit_slot = None
        match overlay.sheet_ctrl_binding_ref {
          Some(r) => {
            match r.val {
              Some(bound) if physical_equal(bound, overlay) => r.val = None
              _ => ()
            }
            overlay.sheet_ctrl_binding_ref = None
          }
          None => ()
        }
        overlay.dispose_all_departing()
        overlay.pushed_pages.clear()
        core.nav_overlays.remove(vid)
        core.dirty_nav_overlays.remove(vid)
      })
      ctx.core.topology_dirty = true
      { core: ctx.core, record: Some(record), overlay: Some(overlay), }
    }
    None => { core: ctx.core, record: None, overlay: None, }
  }
}

///|
pub fn BottomSheetBuilder::style(
  self : BottomSheetBuilder,
  s : @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn BottomSheetBuilder::bind_style(
  self : BottomSheetBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn BottomSheetBuilder::position(
  self : BottomSheetBuilder,
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn BottomSheetBuilder::background(
  self : BottomSheetBuilder,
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
pub fn BottomSheetBuilder::bind_background(
  self : BottomSheetBuilder,
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn BottomSheetBuilder::a11y(
  self : BottomSheetBuilder,
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::Sheet,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn BottomSheetBuilder::on_dismiss(
  self : BottomSheetBuilder,
  handler : () -> Unit,
) -> Unit {
  match self.overlay {
    Some(o) =>
      o.on_dismiss_slot = bind_scoped_action(
        self.core.rt,
        o.owner,
        o.on_dismiss_slot,
        handler,
      )
    None => ()
  }
}

///|
pub fn BottomSheetBuilder::on_transaction_cancel(
  self : BottomSheetBuilder,
  handler : (Int32) -> Unit,
) -> Unit {
  match self.overlay {
    Some(o) =>
      o.on_tx_cancel_slot = bind_scoped_callback(
        self.core.rt,
        o.owner,
        o.on_tx_cancel_slot,
        handler,
      )
    None => ()
  }
}

///|
pub fn BottomSheetBuilder::on_transaction_commit(
  self : BottomSheetBuilder,
  handler : (Int32) -> Unit,
) -> Unit {
  match self.overlay {
    Some(o) =>
      o.on_tx_commit_slot = bind_scoped_callback(
        self.core.rt,
        o.owner,
        o.on_tx_commit_slot,
        handler,
      )
    None => ()
  }
}

///|
/// Terminates a `bottom_sheet` cascade with `Unit` (zero `ignore(...)` warnings).
pub fn BottomSheetBuilder::mount(self : BottomSheetBuilder) -> Unit {
  ignore(self)
}

///|
/// Terminates a `bottom_sheet` cascade and returns its lightweight `ViewHandle`.
pub fn BottomSheetBuilder::handle(self : BottomSheetBuilder) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id, }
    None => ViewHandle::invalid()
  }
}
