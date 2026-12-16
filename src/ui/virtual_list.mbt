///|
priv struct FenwickIndex {
  heights : Array[Double]
  bit : Array[Double]
  mut update_ops : Int32
}

///|
fn FenwickIndex::empty() -> FenwickIndex {
  { heights: [], bit: [0.0], update_ops: 0 }
}

///|
fn FenwickIndex::from_heights(hs : Array[Double]) -> FenwickIndex {
  let n = hs.length()
  let heights = hs.copy()
  let bit = Array::make(n + 1, 0.0)
  for i = 0; i < n; i = i + 1 {
    let idx = i + 1
    bit[idx] = bit[idx] + heights[i]
    let parent = idx + (idx & -idx)
    if parent <= n {
      bit[parent] = bit[parent] + bit[idx]
    }
  }
  { heights, bit, update_ops: 0 }
}

///|
fn FenwickIndex::height_at(self : FenwickIndex, idx : Int32) -> Double {
  if idx >= 0 && idx < self.heights.length() {
    self.heights[idx]
  } else {
    0.0
  }
}

///|
fn FenwickIndex::set_height(
  self : FenwickIndex,
  idx : Int32,
  new_h : Double,
) -> Unit {
  let n = self.heights.length()
  if idx < 0 || idx >= n {
    return
  }
  let delta = new_h - self.heights[idx]
  if delta == 0.0 {
    return
  }
  self.heights[idx] = new_h
  self.update_ops = self.update_ops + 1
  let mut i = idx + 1
  while i <= n {
    self.bit[i] = self.bit[i] + delta
    i = i + (i & -i)
  }
}

///|
fn FenwickIndex::prefix_sum(self : FenwickIndex, count : Int32) -> Double {
  let n = self.heights.length()
  let mut i = if count < 0 { 0 } else if count > n { n } else { count }
  let mut sum = 0.0
  while i > 0 {
    sum = sum + self.bit[i]
    i = i - (i & -i)
  }
  sum
}

///|
fn FenwickIndex::total_height(self : FenwickIndex) -> Double {
  self.prefix_sum(self.heights.length())
}

///|
fn FenwickIndex::lower_bound(self : FenwickIndex, target : Double) -> Int32 {
  let n = self.heights.length()
  if n == 0 || target <= 0.0 {
    return 0
  }
  let mut pos = 0
  let mut acc = 0.0
  let mut step = 1
  while step * 2 <= n {
    step = step * 2
  }
  while step > 0 {
    let next = pos + step
    if next <= n && acc + self.bit[next] <= target {
      acc = acc + self.bit[next]
      pos = next
    }
    step = step / 2
  }
  pos
}

///|
priv struct MaxWidthTree {
  n : Int32
  size : Int32
  tree : Array[Double]
  mut queries : Int32
}

///|
fn MaxWidthTree::empty() -> MaxWidthTree {
  { n: 0, size: 1, tree: [0.0, 0.0], queries: 0 }
}

///|
fn MaxWidthTree::from_widths(ws : Array[Double]) -> MaxWidthTree {
  let n = ws.length()
  if n == 0 {
    return MaxWidthTree::empty()
  }
  let mut size = 1
  while size < n {
    size = size * 2
  }
  let tree = Array::make(size * 2, 0.0)
  for i = 0; i < n; i = i + 1 {
    tree[size + i] = ws[i]
  }
  for i = size - 1; i >= 1; i = i - 1 {
    let l = tree[i * 2]
    let r = tree[i * 2 + 1]
    tree[i] = if l >= r { l } else { r }
  }
  { n, size, tree, queries: 0 }
}

///|
fn MaxWidthTree::set_width(
  self : MaxWidthTree,
  idx : Int32,
  new_w : Double,
) -> Unit {
  if idx < 0 || idx >= self.n {
    return
  }
  let mut pos = self.size + idx
  self.tree[pos] = new_w
  pos = pos / 2
  while pos >= 1 {
    let l = self.tree[pos * 2]
    let r = self.tree[pos * 2 + 1]
    self.tree[pos] = if l >= r { l } else { r }
    pos = pos / 2
  }
}

///|
fn MaxWidthTree::query_max(
  self : MaxWidthTree,
  left : Int32,
  right : Int32,
) -> Double {
  if self.n == 0 {
    return 0.0
  }
  let mut l = if left < 0 { 0 } else { left }
  let mut r = if right > self.n { self.n } else { right }
  if l >= r {
    return 0.0
  }
  self.queries = self.queries + 1
  l = l + self.size
  r = r + self.size
  let mut res = 0.0
  while l < r {
    if (l & 1) == 1 {
      if self.tree[l] > res {
        res = self.tree[l]
      }
      l = l + 1
    }
    if (r & 1) == 1 {
      r = r - 1
      if self.tree[r] > res {
        res = self.tree[r]
      }
    }
    l = l / 2
    r = r / 2
  }
  res
}

///|
fn snap_edge_logical(y : Double, scale : Double) -> Double {
  let safe_scale = if is_finite_f64(scale) && scale > 0.0 {
    scale
  } else {
    1.0
  }
  let safe_y = sanitize_non_neg(y)
  let r = @layout.round_rect_to_pixel_grid(
    @layout.Point::zero(),
    @layout.Rect::new(0.0, safe_y, 0.0, 0.0),
    safe_scale,
  )
  sanitize_non_neg(r.y())
}

///|
fn is_subtree_pinned(core : UiCore, view_id : Int32) -> Bool {
  match core.views.get(view_id) {
    Some(v) => {
      match v.text_input {
        Some(ti) if ti.focused || ti.marked_start >= 0 => return true
        _ => ()
      }
      let kids = core.flattened_children(view_id)
      for cid in kids {
        if is_subtree_pinned(core, cid) {
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
/// Per-row reactive context passed once to `render_row` inside each row's
/// dedicated `@delta.OwnerScope` (Run-Once).
pub struct RowItemCtx[T, K] {
  priv key_val : K
  priv item_atom : @delta.Atom[T]
  priv index_atom : @delta.Atom[Int32]
}

///|
pub fn[T, K] RowItemCtx::key(self : RowItemCtx[T, K]) -> K {
  self.key_val
}

///|
pub fn[T, K] RowItemCtx::item(self : RowItemCtx[T, K]) -> T {
  self.item_atom.get()
}

///|
pub fn[T, K] RowItemCtx::peek_item(self : RowItemCtx[T, K]) -> T {
  self.item_atom.peek()
}

///|
pub fn[T, K] RowItemCtx::index(self : RowItemCtx[T, K]) -> Int32 {
  self.index_atom.get()
}

///|
pub fn[T, K] RowItemCtx::peek_index(self : RowItemCtx[T, K]) -> Int32 {
  self.index_atom.peek()
}

///|
priv struct MountedRow[T] {
  scope : @delta.OwnerScope
  wrapper_view_id : Int32
  wrapper_layout : @layout.LayoutNodeId
  item_atom : @delta.Atom[T]
  index_atom : @delta.Atom[Int32]
  mut confirmed_on_host : Bool
  mut last_wrapper_width : Double
}

///|
priv struct VirtualListState[T, K] {
  core : UiCore
  scroll_record : ViewRecord
  scroll_state : ScrollState
  items : @delta.RxList[T]
  key_of_ref : Ref[((T) -> K)?]
  estimate_size_ref : Ref[((T, K) -> (Double, Double))?]
  render_row_ref : Ref[((ViewCtx, RowItemCtx[T, K]) -> Unit)?]
  overscan : Int32
  mut fill_width : Bool
  mut cursor : Array[T]
  mut accepted : Array[T]
  mut accepted_keys : Array[K]
  mut key_to_index : Map[K, Int32]
  measured_heights : Map[K, Double]
  measured_widths : Map[K, Double]
  mut fenwick : FenwickIndex
  mut max_width_tree : MaxWidthTree
  pending_patches : Array[Array[@delta.ListPatch[T]]]
  mut patch_sub : @delta.PatchSubscription?
  mounted : Map[K, MountedRow[T]]
  departing : Map[K, MountedRow[T]]
  gap_nodes : Array[@layout.LayoutNodeId]
  mut last_layout_children : Array[@layout.LayoutNodeId]
  mut viewport_w : Double
  mut viewport_h : Double
  mut offset_x : Double
  mut offset_y : Double
  mut window_start : Int32
  mut window_end : Int32
  mut initialized : Bool
  mut scroll_dirty : Bool
  mut user_scrolled_this_frame : Bool
  mut peak_mounted_rows : Int32
  mut peak_layout_nodes : Int32
  mut patch_batches : Int32
  mut refused_batches : Int32
  mut offset_corrections : Int32
  mut cursor_in_sync : Bool
}

///|
fn[T, K] VirtualListState::estimate_item_size(
  self : VirtualListState[T, K],
  item : T,
  key : K,
) -> (Double, Double) {
  let pixel = 1.0 / (if self.core.scale_val > 0.0 { self.core.scale_val } else { 1.0 })
  match self.estimate_size_ref.val {
    Some(f) => {
      let (rw, rh) = f(item, key)
      let w = if is_finite_f64(rw) && rw > pixel { rw } else { pixel }
      let h = if is_finite_f64(rh) && rh > pixel { rh } else { pixel }
      (w, h)
    }
    None => (pixel, 44.0)
  }
}

///|
fn[T, K : Hash + Eq] VirtualListState::initialize_from_source(
  self : VirtualListState[T, K],
) -> Unit {
  if self.initialized {
    return
  }
  self.initialized = true
  guard self.key_of_ref.val is Some(key_of) else { return }
  let raw = self.items.peek_array()
  self.cursor = raw.copy()
  let n = raw.length()
  let keys : Array[K] = Array(capacity=n)
  let k2i : Map[K, Int32] = Map([])
  let mut unique = true
  for i = 0; i < n; i = i + 1 {
    let k = key_of(raw[i])
    if k2i.contains(k) {
      unique = false
      break
    }
    k2i[k] = i
    keys.push(k)
  }
  if !unique {
    self.refused_batches = self.refused_batches + 1
    self.cursor_in_sync = false
    return
  }
  let hs : Array[Double] = Array(capacity=n)
  let ws : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let (w, h) = self.estimate_item_size(raw[i], keys[i])
    ws.push(w)
    hs.push(h)
  }
  self.accepted = raw.copy()
  self.accepted_keys = keys
  self.key_to_index = k2i
  self.fenwick = FenwickIndex::from_heights(hs)
  self.max_width_tree = MaxWidthTree::from_widths(ws)
  self.cursor_in_sync = true
}

///|
fn[T] apply_splice_to_array(
  arr : Array[T],
  start : Int32,
  delete_count : Int32,
  inserted : Array[T],
) -> Array[T] {
  let n = arr.length()
  let s = if start < 0 { 0 } else if start > n { n } else { start }
  let dc = if delete_count < 0 {
    0
  } else if s + delete_count > n {
    n - s
  } else {
    delete_count
  }
  let out : Array[T] = Array(capacity=n - dc + inserted.length())
  for i = 0; i < s; i = i + 1 {
    out.push(arr[i])
  }
  for x in inserted {
    out.push(x)
  }
  for i = s + dc; i < n; i = i + 1 {
    out.push(arr[i])
  }
  out
}

///|
fn[T, K : Hash + Eq] VirtualListState::capture_scroll_anchor(
  self : VirtualListState[T, K],
  surviving_keys : Map[K, Int32]?,
) -> (K, Double)? {
  let old_n = self.accepted.length()
  if self.offset_y <= 0.0 || old_n == 0 || self.user_scrolled_this_frame {
    return None
  }
  let scale = self.core.scale_val
  let first_idx = self.fenwick.lower_bound(self.offset_y).min(old_n - 1)
  let old_top = snap_edge_logical(self.fenwick.prefix_sum(first_idx), scale)
  let anchor_within = self.offset_y - old_top
  match surviving_keys {
    None => Some((self.accepted_keys[first_idx], anchor_within))
    Some(new_k2i) => {
      for i = first_idx; i < old_n; i = i + 1 {
        let k = self.accepted_keys[i]
        if new_k2i.contains(k) {
          return Some((k, anchor_within))
        }
      }
      for i = first_idx - 1; i >= 0; i = i - 1 {
        let k = self.accepted_keys[i]
        if new_k2i.contains(k) {
          return Some((k, anchor_within))
        }
      }
      None
    }
  }
}

///|
fn[T, K : Hash + Eq] VirtualListState::restore_scroll_anchor(
  self : VirtualListState[T, K],
  anchor : (K, Double)?,
) -> Unit {
  match anchor {
    Some((ak, anchor_within)) =>
      match self.key_to_index.get(ak) {
        Some(new_anchor_idx) => {
          let scale = self.core.scale_val
          let new_top = snap_edge_logical(
            self.fenwick.prefix_sum(new_anchor_idx),
            scale,
          )
          let desired = sanitize_non_neg(new_top + anchor_within)
          if (desired - self.offset_y).abs() > 0.001 {
            self.offset_y = desired
            self.scroll_state.offset_y = desired
            self.scroll_state.pending_offset_correction = true
            self.offset_corrections = self.offset_corrections + 1
          }
        }
        None => ()
      }
    None => ()
  }
}

///|
fn[T, K : Hash + Eq] VirtualListState::consume_pending_patches(
  self : VirtualListState[T, K],
) -> Bool {
  if self.pending_patches.is_empty() {
    return false
  }
  guard self.key_of_ref.val is Some(key_of) else {
    self.pending_patches.clear()
    return false
  }
  let batches = self.pending_patches.copy()
  self.pending_patches.clear()
  self.patch_batches = self.patch_batches + batches.length()

  // Flatten all patches from this tick into one atomic batch.
  let all_patches : Array[@delta.ListPatch[T]] = []
  for b in batches {
    for p in b {
      all_patches.push(p)
    }
  }
  if all_patches.is_empty() {
    return false
  }

  // Fast path 1: pure SetAt with unchanged keys on a valid list (O(k log N)).
  if self.cursor_in_sync {
    let mut all_same_key_set_at = true
    for p in all_patches {
      match p {
        SetAt(index~, new_value~, ..) =>
          if index < 0 ||
            index >= self.accepted.length() ||
            key_of(new_value) != self.accepted_keys[index] {
            all_same_key_set_at = false
            break
          }
        _ => {
          all_same_key_set_at = false
          break
        }
      }
    }
    if all_same_key_set_at {
      let anchor = self.capture_scroll_anchor(None)
      self.core.rt.batch(() => {
        for p in all_patches {
          match p {
            SetAt(index~, new_value~, ..) => {
              let k = self.accepted_keys[index]
              self.cursor[index] = new_value
              self.accepted[index] = new_value
              match self.mounted.get(k) {
                Some(row) => row.item_atom.set(new_value)
                None => {
                  self.measured_heights.remove(k)
                  self.measured_widths.remove(k)
                  let (w, h) = self.estimate_item_size(new_value, k)
                  self.fenwick.set_height(index, h)
                  self.max_width_tree.set_width(index, w)
                }
              }
            }
            _ => ()
          }
        }
      })
      self.restore_scroll_anchor(anchor)
      return true
    }

    // Fast path 2: single Reorder(info) on a valid unique-key list (O(moved * log N)).
    if all_patches.length() == 1 {
      match all_patches[0] {
        Reorder(info) => {
          let anchor = self.capture_scroll_anchor(None)
          info.apply_to_array(self.cursor)
          info.apply_to_array(self.accepted)
          info.apply_to_array(self.accepted_keys)
          self.core.rt.batch(() => {
            info.for_each_moved_dest(dest => {
              if dest >= 0 && dest < self.accepted_keys.length() {
                let k = self.accepted_keys[dest]
                self.key_to_index[k] = dest
                let item = self.accepted[dest]
                let h = match self.measured_heights.get(k) {
                  Some(mh) => mh
                  None => self.estimate_item_size(item, k).1
                }
                let w = match self.measured_widths.get(k) {
                  Some(mw) => mw
                  None => self.estimate_item_size(item, k).0
                }
                self.fenwick.set_height(dest, h)
                self.max_width_tree.set_width(dest, w)
                match self.mounted.get(k) {
                  Some(row) => row.index_atom.set(dest)
                  None => ()
                }
              }
            })
          })
          self.restore_scroll_anchor(anchor)
          return true
        }
        _ => ()
      }
    }
  }

  // General path: apply entire batch to cursor first (supports same-batch delete+insert).
  let touched_set_at_keys : Map[K, Unit] = Map([])
  for p in all_patches {
    match p {
      Splice(start~, delete_count~, inserted~, ..) =>
        self.cursor = apply_splice_to_array(
          self.cursor,
          start,
          delete_count,
          inserted,
        )
      SetAt(index~, new_value~, ..) =>
        if index >= 0 && index < self.cursor.length() {
          self.cursor[index] = new_value
          touched_set_at_keys[key_of(new_value)] = ()
        }
      ReplaceAll(new_items~, ..) => self.cursor = new_items.copy()
      Clear(..) => self.cursor = []
      Reorder(info) => info.apply_to_array(self.cursor)
    }
  }

  // Validate key uniqueness across cursor.
  let n = self.cursor.length()
  let new_keys : Array[K] = Array(capacity=n)
  let new_k2i : Map[K, Int32] = Map([])
  for i = 0; i < n; i = i + 1 {
    let k = key_of(self.cursor[i])
    if new_k2i.contains(k) {
      self.refused_batches = self.refused_batches + 1
      self.cursor_in_sync = false
      return false
    }
    new_k2i[k] = i
    new_keys.push(k)
  }

  // Capture anchor before replacing accepted projection (when scrolled down).
  let anchor = self.capture_scroll_anchor(Some(new_k2i))

  // Build new heights & widths preserving measured sizes for surviving keys.
  let new_hs : Array[Double] = Array(capacity=n)
  let new_ws : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let k = new_keys[i]
    let item = self.cursor[i]
    let (est_w, est_h) = self.estimate_item_size(item, k)
    let h = if touched_set_at_keys.contains(k) && !self.mounted.contains(k) {
      self.measured_heights.remove(k)
      est_h
    } else {
      match self.measured_heights.get(k) {
        Some(mh) => mh
        None => est_h
      }
    }
    let w = if touched_set_at_keys.contains(k) && !self.mounted.contains(k) {
      self.measured_widths.remove(k)
      est_w
    } else {
      match self.measured_widths.get(k) {
        Some(mw) => mw
        None => est_w
      }
    }
    new_hs.push(h)
    new_ws.push(w)
  }

  self.accepted = self.cursor.copy()
  self.accepted_keys = new_keys
  self.key_to_index = new_k2i
  self.fenwick = FenwickIndex::from_heights(new_hs)
  self.max_width_tree = MaxWidthTree::from_widths(new_ws)
  self.cursor_in_sync = true

  // Prune measured maps for deleted keys.
  let stale_mh : Array[K] = []
  for k, _ in self.measured_heights {
    if !self.key_to_index.contains(k) {
      stale_mh.push(k)
    }
  }
  for k in stale_mh {
    self.measured_heights.remove(k)
    self.measured_widths.remove(k)
  }

  // Update surviving mounted rows' reactive atoms in a single batch (preserving OwnerScope!).
  self.core.rt.batch(() => {
    for k, row in self.mounted {
      match self.key_to_index.get(k) {
        Some(new_idx) => {
          row.index_atom.set(new_idx)
          row.item_atom.set(self.accepted[new_idx])
        }
        None => ()
      }
    }
  })

  // Anchor offset restoration when scrolled down.
  self.restore_scroll_anchor(anchor)
  true
}

///|
/// Single authoritative wrapper-width synchronization for `fill_width` rows
/// (shared across already-mounted and `departing`-revived rows, closing DEF-04).
fn[T, K] VirtualListState::sync_row_wrapper_width(
  self : VirtualListState[T, K],
  row : MountedRow[T],
) -> Bool {
  if self.fill_width &&
    self.viewport_w > 0.0 &&
    (row.last_wrapper_width - self.viewport_w).abs() > 0.001 {
    row.last_wrapper_width = self.viewport_w
    let ws = @layout.flex_column()
      .with_width(@layout.px(self.viewport_w))
      .with_flex_shrink(0.0)
    ignore(self.core.engine.set_style(row.wrapper_layout, ws))
    match self.core.views.get(row.wrapper_view_id) {
      Some(rec) => rec.base_style.val = ws
      None => ()
    }
    true
  } else {
    false
  }
}

///|
/// Scans a live row map (`mounted` or `departing`) and retains any row whose
/// key still exists in `self.key_to_index` and whose subtree contains a focused
/// or actively composing text input (closing DEF-04).
fn[T, K : Hash + Eq] VirtualListState::collect_pinned_from(
  self : VirtualListState[T, K],
  rows : Map[K, MountedRow[T]],
  keep_set : Map[Int32, Unit],
  keep_indices : Array[Int32],
) -> Unit {
  for k, row in rows {
    match self.key_to_index.get(k) {
      Some(idx) if !keep_set.contains(idx) =>
        if is_subtree_pinned(self.core, row.wrapper_view_id) {
          keep_set[idx] = ()
          keep_indices.push(idx)
        }
      _ => ()
    }
  }
}

///|
fn[T, K : Hash + Eq] VirtualListState::mount_row(
  self : VirtualListState[T, K],
  idx : Int32,
) -> MountedRow[T]? {
  let k = self.accepted_keys[idx]
  let item = self.accepted[idx]
  // Revive from departing if host hasn't confirmed removal yet (or after reject!).
  match self.departing.get(k) {
    Some(revived) => {
      self.departing.remove(k)
      self.core.rt.batch(() => {
        revived.index_atom.set(idx)
        revived.item_atom.set(item)
      })
      self.mounted[k] = revived
      return Some(revived)
    }
    None => ()
  }
  guard self.render_row_ref.val is Some(render_row) else { return None }
  guard self.core.rt.try_create_child_scope(owner=self.scroll_record.owner)
    is Some(row_scope) else {
    return None
  }
  let wrapper_vid = self.core.allocate_view_id()
  let wrapper_style = if self.fill_width && self.viewport_w > 0.0 {
    @layout.flex_column()
      .with_width(@layout.px(self.viewport_w))
      .with_flex_shrink(0.0)
  } else {
    @layout.flex_column().with_flex_shrink(0.0)
  }
  let wrapper_layout = self.core.engine.create_node(
    style=wrapper_style,
    user_tag=wrapper_vid.to_uint64(),
    owner=row_scope,
  )
  let wrapper_record = make_base_record(
    wrapper_vid,
    @ui_wire.ViewKind::Box,
    false,
    row_scope,
    wrapper_layout,
    wrapper_style,
    @ui_wire.A11yRole::Group,
  )
  self.core.views[wrapper_vid] = wrapper_record
  self.core.register_view_cleanup(wrapper_record, self.scroll_record.slots)

  let (item_atom, index_atom) = row_scope.with_scope(() => {
    (
      @delta.atom_with_eq(self.core.rt, item, (_, _) => false),
      @delta.atom(self.core.rt, idx),
    )
  })
  let row_ctx : ViewCtx = {
    core: self.core,
    owner: row_scope,
    parent_view_id: wrapper_vid,
    parent_layout: wrapper_layout,
    slot_list: wrapper_record.slots,
    in_stack: false,
  }
  let item_ctx : RowItemCtx[T, K] = { key_val: k, item_atom, index_atom }
  self.core.rt.untrack(() => row_scope.with_scope(() => render_row(row_ctx, item_ctx)))
  let row : MountedRow[T] = {
    scope: row_scope,
    wrapper_view_id: wrapper_vid,
    wrapper_layout,
    item_atom,
    index_atom,
    confirmed_on_host: false,
    last_wrapper_width: if self.fill_width { self.viewport_w } else { 0.0 },
  }
  self.mounted[k] = row
  Some(row)
}

///|
fn[T, K] VirtualListState::ensure_gap_node(
  self : VirtualListState[T, K],
  gap_idx : Int32,
  w : Double,
  h : Double,
) -> @layout.LayoutNodeId {
  let style = @layout.block_style()
    .with_size(@layout.px(sanitize_non_neg(w)), @layout.px(sanitize_non_neg(h)))
    .with_flex_shrink(0.0)
  if gap_idx < self.gap_nodes.length() {
    let node = self.gap_nodes[gap_idx]
    ignore(self.core.engine.set_style(node, style))
    node
  } else {
    let node = self.core.engine.create_node(
      style~,
      user_tag=0UL,
      owner=self.scroll_record.owner,
    )
    self.gap_nodes.push(node)
    node
  }
}

///|
fn[T, K] VirtualListState::trim_unused_gaps(
  self : VirtualListState[T, K],
  used_count : Int32,
) -> Unit {
  while self.gap_nodes.length() > used_count {
    match self.gap_nodes.pop() {
      Some(node) => ignore(self.core.engine.remove_node(node))
      None => ()
    }
  }
}

///|
fn[T, K : Hash + Eq] VirtualListState::reconcile_window(
  self : VirtualListState[T, K],
) -> Bool {
  let n = self.accepted.length()
  let scale = self.core.scale_val
  let total_h = snap_edge_logical(self.fenwick.total_height(), scale)
  // Clamp scroll offset to valid scroll extent when viewport height is known.
  if self.viewport_h > 0.0 {
    let max_off = (total_h - self.viewport_h).max(0.0)
    if self.offset_y > max_off {
      self.offset_y = max_off
      self.scroll_state.offset_y = max_off
      self.scroll_state.pending_offset_correction = true
      self.offset_corrections = self.offset_corrections + 1
    }
  }
  let mut changed = false
  if n == 0 || self.viewport_h <= 0.0 {
    // Either empty list or pre-Pass-1 before nested viewport height is known.
    let to_detach : Array[K] = []
    if n == 0 {
      for k, _ in self.mounted {
        to_detach.push(k)
      }
      for k in to_detach {
        match self.mounted.get(k) {
          Some(row) => {
            self.mounted.remove(k)
            if row.confirmed_on_host {
              self.departing[k] = row
            } else {
              row.scope.dispose()
            }
            changed = true
          }
          None => ()
        }
      }
      self.window_start = 0
      self.window_end = 0
    }
    let layout_kids : Array[@layout.LayoutNodeId] = []
    let mut used_gaps = 0
    if total_h > 0.0 {
      let gw = if self.fill_width && self.viewport_w > 0.0 {
        self.viewport_w
      } else {
        self.max_width_tree.query_max(0, n)
      }
      layout_kids.push(self.ensure_gap_node(0, gw, total_h))
      used_gaps = 1
    }
    self.trim_unused_gaps(used_gaps)
    if layout_kids != self.last_layout_children {
      ignore(
        self.core.engine.set_children(
          self.scroll_record.layout_node,
          layout_kids,
        ),
      )
      self.last_layout_children = layout_kids
      changed = true
    }
    if n == 0 && !self.scroll_record.slots.is_empty() {
      self.scroll_record.slots.clear()
      changed = true
    }
    return changed
  }

  let first_vis = self.fenwick.lower_bound(self.offset_y).min(n - 1)
  let last_vis_excl = (self.fenwick.lower_bound(self.offset_y + self.viewport_h) +
    1).min(n)
  let win_start = (first_vis - self.overscan).max(0)
  let win_end = (last_vis_excl + self.overscan).min(n)
  self.window_start = win_start
  self.window_end = win_end

  let keep_set : Map[Int32, Unit] = Map([])
  let keep_indices : Array[Int32] = []
  for i = win_start; i < win_end; i = i + 1 {
    keep_set[i] = ()
    keep_indices.push(i)
  }
  // Retain pinned rows across all live confirmed rows (`mounted ∪ departing`)
  // even when off-screen or awaiting frame-acceptance confirmation.
  self.collect_pinned_from(self.mounted, keep_set, keep_indices)
  self.collect_pinned_from(self.departing, keep_set, keep_indices)
  keep_indices.sort()

  let keep_keys : Map[K, Unit] = Map([])
  for idx in keep_indices {
    keep_keys[self.accepted_keys[idx]] = ()
  }

  // Detach rows no longer in keep_keys.
  let detach_keys : Array[K] = []
  for k, _ in self.mounted {
    if !keep_keys.contains(k) {
      detach_keys.push(k)
    }
  }
  for k in detach_keys {
    match self.mounted.get(k) {
      Some(row) => {
        self.mounted.remove(k)
        if row.confirmed_on_host {
          self.departing[k] = row
        } else {
          // Newly mounted unconfirmed surplus row: dispose immediately (D-02 Pass 2).
          row.scope.dispose()
        }
        changed = true
      }
      None => ()
    }
  }

  // Mount / revive missing rows in keep_indices and sync wrapper width through
  // the single authoritative `sync_row_wrapper_width` path.
  for idx in keep_indices {
    let k = self.accepted_keys[idx]
    let row_opt = match self.mounted.get(k) {
      Some(row) => Some(row)
      None =>
        match self.mount_row(idx) {
          Some(row) => {
            changed = true
            Some(row)
          }
          None => None
        }
    }
    match row_opt {
      Some(row) =>
        if self.sync_row_wrapper_width(row) {
          changed = true
        }
      None => ()
    }
  }

  // Build ordered slots and gap-interleaved layout children.
  let new_slots : Array[ChildSlot] = []
  let new_layout_kids : Array[@layout.LayoutNodeId] = []
  let mut used_gaps = 0
  let mut cursor_idx = 0
  for idx in keep_indices {
    if idx > cursor_idx {
      let top_px = snap_edge_logical(self.fenwick.prefix_sum(cursor_idx), scale)
      let bot_px = snap_edge_logical(self.fenwick.prefix_sum(idx), scale)
      let gh = (bot_px - top_px).max(0.0)
      let gw = if self.fill_width && self.viewport_w > 0.0 {
        self.viewport_w
      } else {
        self.max_width_tree.query_max(cursor_idx, idx)
      }
      new_layout_kids.push(self.ensure_gap_node(used_gaps, gw, gh))
      used_gaps = used_gaps + 1
    }
    let k = self.accepted_keys[idx]
    match self.mounted.get(k) {
      Some(row) => {
        new_slots.push(ChildSlot::Direct(row.wrapper_view_id))
        new_layout_kids.push(row.wrapper_layout)
      }
      None => ()
    }
    cursor_idx = idx + 1
  }
  if cursor_idx < n {
    let top_px = snap_edge_logical(self.fenwick.prefix_sum(cursor_idx), scale)
    let bot_px = snap_edge_logical(self.fenwick.prefix_sum(n), scale)
    let gh = (bot_px - top_px).max(0.0)
    let gw = if self.fill_width && self.viewport_w > 0.0 {
      self.viewport_w
    } else {
      self.max_width_tree.query_max(cursor_idx, n)
    }
    new_layout_kids.push(self.ensure_gap_node(used_gaps, gw, gh))
    used_gaps = used_gaps + 1
  }
  self.trim_unused_gaps(used_gaps)

  let old_flat : Array[Int32] = []
  flatten_slots(self.scroll_record.slots, old_flat)
  let new_flat : Array[Int32] = []
  flatten_slots(new_slots, new_flat)
  if old_flat != new_flat {
    self.scroll_record.slots.clear()
    for s in new_slots {
      self.scroll_record.slots.push(s)
    }
    changed = true
  }
  if new_layout_kids != self.last_layout_children {
    ignore(
      self.core.engine.set_children(
        self.scroll_record.layout_node,
        new_layout_kids,
      ),
    )
    self.last_layout_children = new_layout_kids
    changed = true
  }
  if self.mounted.length() > self.peak_mounted_rows {
    self.peak_mounted_rows = self.mounted.length()
  }
  let node_cnt = self.core.engine.node_count()
  if node_cnt > self.peak_layout_nodes {
    self.peak_layout_nodes = node_cnt
  }
  changed
}

///|
fn[T, K : Hash + Eq] VirtualListState::prepare_pass(
  self : VirtualListState[T, K],
) -> Bool {
  let mut changed = false
  if self.scroll_state.offset_y != self.offset_y {
    self.offset_y = self.scroll_state.offset_y
    self.scroll_dirty = true
  }
  if !self.initialized {
    self.initialize_from_source()
    changed = true
  }
  if self.consume_pending_patches() {
    changed = true
  }
  if changed || self.scroll_dirty || self.core.virtual_list_dirty {
    self.scroll_dirty = false
    if self.reconcile_window() {
      changed = true
    }
  }
  changed
}

///|
fn[T, K : Hash + Eq] VirtualListState::measure_and_reconcile_pass(
  self : VirtualListState[T, K],
) -> Bool {
  let mut changed = false
  match self.core.engine.committed_frame(self.scroll_record.layout_node) {
    Some(frame) => {
      let r = frame.rect()
      let new_vw = sanitize_non_neg(r.width())
      let new_vh = sanitize_non_neg(r.height())
      if (new_vw - self.viewport_w).abs() > 0.001 ||
        (new_vh - self.viewport_h).abs() > 0.001 {
        self.viewport_w = new_vw
        self.viewport_h = new_vh
        changed = true
      }
    }
    None => ()
  }
  // Backfill actual measured heights/widths of mounted rows into Fenwick & MaxWidthTree.
  let scale = self.core.scale_val
  let pixel = 1.0 / (if scale > 0.0 { scale } else { 1.0 })
  let old_n = self.accepted.length()
  let anchor_idx = if self.offset_y > 0.0 && old_n > 0 {
    self.fenwick.lower_bound(self.offset_y).min(old_n - 1)
  } else {
    -1
  }
  let old_anchor_top = if anchor_idx >= 0 {
    snap_edge_logical(self.fenwick.prefix_sum(anchor_idx), scale)
  } else {
    0.0
  }
  let mut heights_changed = false
  let mut above_anchor_changed = false
  for k, row in self.mounted {
    match self.key_to_index.get(k) {
      Some(idx) =>
        match self.core.engine.committed_frame(row.wrapper_layout) {
          Some(rf) => {
            let rr = rf.rect()
            let actual_h = sanitize_non_neg(rr.height()).max(pixel)
            let actual_w = sanitize_non_neg(
              rr.width().max(rf.content_size().width()),
            ).max(pixel)
            let prev_h = self.fenwick.height_at(idx)
            if (actual_h - prev_h).abs() > 0.001 {
              self.measured_heights[k] = actual_h
              self.fenwick.set_height(idx, actual_h)
              heights_changed = true
              if anchor_idx >= 0 && idx < anchor_idx {
                above_anchor_changed = true
              }
            } else {
              self.measured_heights[k] = actual_h
            }
            let prev_w = match self.measured_widths.get(k) {
              Some(mw) => mw
              None => 0.0
            }
            if (actual_w - prev_w).abs() > 0.001 {
              self.measured_widths[k] = actual_w
              self.max_width_tree.set_width(idx, actual_w)
            }
          }
          None => ()
        }
      None => ()
    }
  }
  if above_anchor_changed && anchor_idx >= 0 && !self.user_scrolled_this_frame {
    let new_anchor_top = snap_edge_logical(
      self.fenwick.prefix_sum(anchor_idx),
      scale,
    )
    let delta = new_anchor_top - old_anchor_top
    if delta.abs() > 0.001 {
      let next_off = sanitize_non_neg(self.offset_y + delta)
      self.offset_y = next_off
      self.scroll_state.offset_y = next_off
      self.scroll_state.pending_offset_correction = true
      self.offset_corrections = self.offset_corrections + 1
      changed = true
    }
  }
  if heights_changed || changed {
    if self.reconcile_window() {
      changed = true
    }
    if heights_changed {
      changed = true
    }
  }
  changed
}

///|
fn[T, K] VirtualListState::finalize_scroll_props(
  self : VirtualListState[T, K],
) -> Unit {
  let scale = self.core.scale_val
  let total_h = snap_edge_logical(self.fenwick.total_height(), scale)
  let content_w = if self.fill_width {
    self.viewport_w
  } else {
    snap_edge_logical(
      self.max_width_tree.query_max(0, self.accepted.length()).max(
        self.viewport_w,
      ),
      scale,
    )
  }
  let max_off = if self.viewport_h > 0.0 {
    (total_h - self.viewport_h).max(0.0)
  } else {
    total_h
  }
  if self.offset_y > max_off {
    self.offset_y = max_off
    self.scroll_state.offset_y = max_off
    self.scroll_state.pending_offset_correction = true
  }
  self.scroll_state.content_width = sanitize_non_neg(content_w)
  self.scroll_state.content_height = sanitize_non_neg(total_h)
  self.scroll_state.offset_x = sanitize_non_neg(self.offset_x)
  self.scroll_state.offset_y = sanitize_non_neg(self.offset_y)
  self.user_scrolled_this_frame = false
}

///|
fn[T, K] VirtualListState::on_frame_accepted(
  self : VirtualListState[T, K],
) -> Unit {
  for _, row in self.mounted {
    row.confirmed_on_host = true
  }
  if !self.departing.is_empty() {
    let scopes : Array[@delta.OwnerScope] = []
    for _, row in self.departing {
      scopes.push(row.scope)
    }
    self.departing.clear()
    for s in scopes {
      s.dispose()
    }
  }
}

///|
fn[T, K] VirtualListState::dispose_departing_for_reconnect(
  self : VirtualListState[T, K],
) -> Unit {
  if !self.departing.is_empty() {
    let scopes : Array[@delta.OwnerScope] = []
    for _, row in self.departing {
      scopes.push(row.scope)
    }
    self.departing.clear()
    for s in scopes {
      s.dispose()
    }
  }
  for _, row in self.mounted {
    row.confirmed_on_host = false
  }
}

///|
fn[T, K] VirtualListState::stats(
  self : VirtualListState[T, K],
) -> VirtualListStats {
  let mut pinned_count = 0
  for _, row in self.mounted {
    if is_subtree_pinned(self.core, row.wrapper_view_id) {
      pinned_count = pinned_count + 1
    }
  }
  {
    total_items: self.accepted.length(),
    mounted_rows: self.mounted.length(),
    pinned_rows: pinned_count,
    departing_rows: self.departing.length(),
    peak_mounted_rows: self.peak_mounted_rows,
    peak_layout_nodes: self.peak_layout_nodes,
    window_start: self.window_start,
    window_end: self.window_end,
    scroll_offset_y: sanitize_non_neg(self.offset_y),
    content_width: sanitize_non_neg(self.scroll_state.content_width),
    content_height: sanitize_non_neg(self.scroll_state.content_height),
    patch_batches: self.patch_batches,
    refused_batches: self.refused_batches,
    fenwick_updates: self.fenwick.update_ops,
    max_width_queries: self.max_width_tree.queries,
    offset_corrections: self.offset_corrections,
  }
}

///|
/// Cascade (`..`) builder for 50,000-row variable-height keyed `virtual_list` (`D-02`).
pub struct VirtualListBuilder[T, K] {
  priv core : UiCore
  priv record : ViewRecord?
  priv state : VirtualListState[T, K]?
}

///|
/// Creates a Run-Once arbitrarily nestable keyed virtual list consuming
/// `@delta.RxList[T]` `ListPatch` streams and rendering custom `render_row` subtrees.
pub fn[T, K : Hash + Eq] virtual_list(
  ctx : ViewCtx,
  items : @delta.RxList[T],
  key_of~ : (T) -> K,
  estimate_size~ : (T, K) -> (Double, Double),
  render_row~ : (ViewCtx, RowItemCtx[T, K]) -> Unit,
  overscan~ : Int32 = 2,
) -> VirtualListBuilder[T, K] {
  match create_scroll_view_record(ctx, true) {
    Some(rec) =>
      match rec.scroll_state {
        Some(ss) => {
          let clamped_overscan = if overscan < 0 { 0 } else { overscan }
          let inbox : Array[Array[@delta.ListPatch[T]]] = []
          let key_of_ref : Ref[((T) -> K)?] = Ref(Some(key_of))
          let estimate_size_ref : Ref[((T, K) -> (Double, Double))?] = Ref(
            Some(estimate_size),
          )
          let render_row_ref : Ref[((ViewCtx, RowItemCtx[T, K]) -> Unit)?] = Ref(
            Some(render_row),
          )
          let state : VirtualListState[T, K] = {
            core: ctx.core,
            scroll_record: rec,
            scroll_state: ss,
            items,
            key_of_ref,
            estimate_size_ref,
            render_row_ref,
            overscan: clamped_overscan,
            fill_width: true,
            cursor: [],
            accepted: [],
            accepted_keys: [],
            key_to_index: {},
            measured_heights: {},
            measured_widths: {},
            fenwick: FenwickIndex::empty(),
            max_width_tree: MaxWidthTree::empty(),
            pending_patches: inbox,
            patch_sub: None,
            mounted: {},
            departing: {},
            gap_nodes: [],
            last_layout_children: [],
            viewport_w: 0.0,
            viewport_h: 0.0,
            offset_x: 0.0,
            offset_y: 0.0,
            window_start: 0,
            window_end: 0,
            initialized: false,
            scroll_dirty: true,
            user_scrolled_this_frame: false,
            peak_mounted_rows: 0,
            peak_layout_nodes: 0,
            patch_batches: 0,
            refused_batches: 0,
            offset_corrections: 0,
            cursor_in_sync: true,
          }
          // Capture initial snapshot BEFORE subscribing to RxList patches so mutations
          // between mount() and first flush() are applied exactly once (DEF-02).
          state.initialize_from_source()
          // Capture only inbox in RxList subscription (zero cycle back to controller/scope).
          let sub = rec.owner.with_scope(() => {
            items.on_change(scheduler=ctx.core.scheduler, batch => {
              inbox.push(batch)
            })
          })
          state.patch_sub = Some(sub)
          ss.on_scroll_internal = Some(ev => {
            state.offset_x = ev.offset_x()
            state.offset_y = ev.offset_y()
            if ev.viewport_w() > 0.0 {
              state.viewport_w = ev.viewport_w()
            }
            if ev.viewport_h() > 0.0 {
              state.viewport_h = ev.viewport_h()
            }
            state.scroll_dirty = true
            state.user_scrolled_this_frame = true
            ctx.core.virtual_list_dirty = true
          })
          let hook : VirtualListHook = {
            prepare_pass: () => state.prepare_pass(),
            measure_and_reconcile_pass: () => state.measure_and_reconcile_pass(),
            finalize_scroll_props: () => state.finalize_scroll_props(),
            on_frame_accepted: () => state.on_frame_accepted(),
            dispose_departing_for_reconnect: () => {
              state.dispose_departing_for_reconnect()
            },
            get_stats: () => state.stats(),
            on_scroll_to: (nx, ny) => {
              state.offset_x = nx
              state.offset_y = ny
              state.scroll_dirty = true
              state.user_scrolled_this_frame = false
            },
          }
          ctx.core.virtual_lists[rec.id] = hook
          rec.owner.on_cleanup(() => {
            match state.patch_sub {
              Some(s) => {
                s.dispose()
                state.patch_sub = None
              }
              None => ()
            }
            state.pending_patches.clear()
            state.key_of_ref.val = None
            state.estimate_size_ref.val = None
            state.render_row_ref.val = None
            state.mounted.clear()
            state.departing.clear()
            state.gap_nodes.clear()
            state.last_layout_children.clear()
          })
          { core: ctx.core, record: Some(rec), state: Some(state) }
        }
        None => { core: ctx.core, record: None, state: None }
      }
    None => { core: ctx.core, record: None, state: None }
  }
}

///|
pub fn[T, K] VirtualListBuilder::style(
  self : VirtualListBuilder[T, K],
  s : @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => apply_container_or_button_style(self.core, rec, s)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::bind_style(
  self : VirtualListBuilder[T, K],
  getter : () -> @layout.BoxStyle,
) -> Unit {
  match self.record {
    Some(rec) => bind_container_or_button_style(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::position(
  self : VirtualListBuilder[T, K],
  pos : @layout.Position,
) -> Unit {
  match self.record {
    Some(rec) => set_explicit_position(self.core, rec, pos)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::horizontal(
  self : VirtualListBuilder[T, K],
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
pub fn[T, K] VirtualListBuilder::fill_width(
  self : VirtualListBuilder[T, K],
  enabled : Bool,
) -> Unit {
  match self.state {
    Some(st) => {
      st.fill_width = enabled
      st.scroll_state.align_items_start = !enabled
      match self.record {
        Some(rec) => refresh_scroll_overflow_style(self.core, rec)
        None => ()
      }
    }
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::background(
  self : VirtualListBuilder[T, K],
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
pub fn[T, K] VirtualListBuilder::bind_background(
  self : VirtualListBuilder[T, K],
  getter : () -> Color,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_bg(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::border(
  self : VirtualListBuilder[T, K],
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
pub fn[T, K] VirtualListBuilder::bind_border(
  self : VirtualListBuilder[T, K],
  getter : () -> (Color, Double),
) -> Unit {
  match self.record {
    Some(rec) => bind_box_border(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::corner_radius(
  self : VirtualListBuilder[T, K],
  radius : Double,
) -> Unit {
  match self.record {
    Some(rec) => set_box_corner_radius(self.core, rec, radius)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::opacity(
  self : VirtualListBuilder[T, K],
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
pub fn[T, K] VirtualListBuilder::bind_opacity(
  self : VirtualListBuilder[T, K],
  getter : () -> Double,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_opacity(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::a11y(
  self : VirtualListBuilder[T, K],
  role~ : @ui_wire.A11yRole = @ui_wire.A11yRole::ScrollArea,
  label~ : String = "",
) -> Unit {
  match self.record {
    Some(rec) => set_box_a11y(self.core, rec, role, label)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::bind_a11y_label(
  self : VirtualListBuilder[T, K],
  getter : () -> String,
) -> Unit {
  match self.record {
    Some(rec) => bind_box_a11y_label(self.core, rec, getter)
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::on_scroll(
  self : VirtualListBuilder[T, K],
  handler : (ScrollEvent) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) =>
      match rec.scroll_state {
        Some(ss) => {
          ss.on_scroll_slot.val = Some(handler)
          self.core.scroll_handlers[rec.id] = ss.on_scroll_slot
        }
        None => ()
      }
    None => ()
  }
}

///|
pub fn[T, K] VirtualListBuilder::on_pointer(
  self : VirtualListBuilder[T, K],
  handler : (PointerEvent) -> Unit,
) -> Unit {
  match self.record {
    Some(rec) => attach_pointer_handler(self.core, rec, handler)
    None => ()
  }
}

///|
/// Terminates a `virtual_list` cascade with `Unit` (zero `ignore(...)` warnings).
pub fn[T, K] VirtualListBuilder::mount(
  self : VirtualListBuilder[T, K],
) -> Unit {
  ignore(self)
}

///|
/// Terminates a `virtual_list` cascade and returns its lightweight `ViewHandle`.
pub fn[T, K] VirtualListBuilder::handle(
  self : VirtualListBuilder[T, K],
) -> ViewHandle {
  match self.record {
    Some(rec) => { id: rec.id }
    None => ViewHandle::invalid()
  }
}
