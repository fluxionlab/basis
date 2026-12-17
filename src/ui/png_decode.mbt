///|
/// Private pure-MoonBit PNG + zlib/DEFLATE decoder (`D-03`, `N-02`).
/// Supports 8-bit non-interlaced PNG color types 0 (Gray), 2 (RGB),
/// 3 (Indexed + PLTE/tRNS), 4 (Gray+Alpha), and 6 (RGBA), stored/fixed/dynamic
/// Huffman DEFLATE streams, and all 5 PNG scanline filters.

///|
fn png_read_u32_be(bytes : Bytes, off : Int32) -> UInt32 {
  let b0 = bytes[off].to_int().reinterpret_as_uint()
  let b1 = bytes[off + 1].to_int().reinterpret_as_uint()
  let b2 = bytes[off + 2].to_int().reinterpret_as_uint()
  let b3 = bytes[off + 3].to_int().reinterpret_as_uint()
  (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

///|
priv struct InflateBitReader {
  data : Array[Byte]
  mut byte_pos : Int32
  mut bit_buf : UInt32
  mut bit_cnt : Int32
}

///|
fn InflateBitReader::new(data : Array[Byte], start : Int32) -> InflateBitReader {
  { data, byte_pos: start, bit_buf: 0U, bit_cnt: 0 }
}

///|
fn InflateBitReader::read_bits(self : InflateBitReader, n : Int32) -> Int32? {
  if n == 0 {
    return Some(0)
  }
  while self.bit_cnt < n {
    if self.byte_pos >= self.data.length() {
      return None
    }
    let b = self.data[self.byte_pos].to_int().reinterpret_as_uint()
    self.byte_pos = self.byte_pos + 1
    self.bit_buf = self.bit_buf | (b << self.bit_cnt)
    self.bit_cnt = self.bit_cnt + 8
  }
  let mask = (1U << n) - 1U
  let val = (self.bit_buf & mask).reinterpret_as_int()
  self.bit_buf = self.bit_buf >> n
  self.bit_cnt = self.bit_cnt - n
  Some(val)
}

///|
fn InflateBitReader::align_byte(self : InflateBitReader) -> Unit {
  let drop = self.bit_cnt & 7
  if drop > 0 {
    self.bit_buf = self.bit_buf >> drop
    self.bit_cnt = self.bit_cnt - drop
  }
}

///|
fn InflateBitReader::read_u16_le_aligned(self : InflateBitReader) -> Int32? {
  self.align_byte()
  let lo = match self.read_bits(8) {
    Some(v) => v
    None => return None
  }
  let hi = match self.read_bits(8) {
    Some(v) => v
    None => return None
  }
  Some(lo | (hi << 8))
}

///|
priv struct HuffTable {
  counts : Array[Int32] // size 16 (lengths 0..15)
  symbols : Array[Int32]
}

///|
fn huff_build(lengths : Array[Int32], num_syms : Int32) -> HuffTable? {
  let counts = Array::make(16, 0)
  for i = 0; i < num_syms; i = i + 1 {
    let l = lengths[i]
    if l < 0 || l > 15 {
      return None
    }
    counts[l] = counts[l] + 1
  }
  let offsets = Array::make(16, 0)
  let mut total = 0
  let mut left = 1
  for bits = 1; bits <= 15; bits = bits + 1 {
    offsets[bits] = total
    total = total + counts[bits]
    left = (left << 1) - counts[bits]
    if left < 0 {
      return None
    }
  }
  let symbols = Array::make(total, 0)
  for sym = 0; sym < num_syms; sym = sym + 1 {
    let l = lengths[sym]
    if l > 0 {
      let idx = offsets[l]
      offsets[l] = idx + 1
      symbols[idx] = sym
    }
  }
  Some({ counts, symbols })
}

///|
fn huff_decode(reader : InflateBitReader, table : HuffTable) -> Int32? {
  let mut code = 0
  let mut first = 0
  let mut index = 0
  for bits = 1; bits <= 15; bits = bits + 1 {
    let bit = match reader.read_bits(1) {
      Some(b) => b
      None => return None
    }
    code = (code << 1) | bit
    let count = table.counts[bits]
    if code - count < first {
      let pos = index + (code - first)
      if pos < 0 || pos >= table.symbols.length() {
        return None
      }
      return Some(table.symbols[pos])
    }
    index = index + count
    first = (first + count) << 1
  }
  None
}

///|
fn build_fixed_lit_table() -> HuffTable? {
  let lens = Array::make(288, 0)
  for i = 0; i <= 143; i = i + 1 {
    lens[i] = 8
  }
  for i = 144; i <= 255; i = i + 1 {
    lens[i] = 9
  }
  for i = 256; i <= 279; i = i + 1 {
    lens[i] = 7
  }
  for i = 280; i <= 287; i = i + 1 {
    lens[i] = 8
  }
  huff_build(lens, 288)
}

///|
fn build_fixed_dist_table() -> HuffTable? {
  let lens = Array::make(32, 5)
  huff_build(lens, 32)
}

///|
fn zlib_inflate(data : Array[Byte], expected_len : Int32) -> Array[Byte]? {
  if data.length() < 6 || expected_len < 0 {
    return None
  }
  let cmf = data[0].to_int()
  let flg = data[1].to_int()
  if (cmf & 0x0f) != 8 || (cmf >> 4) > 7 {
    return None
  }
  if ((cmf << 8) | flg) % 31 != 0 {
    return None
  }
  if (flg & 0x20) != 0 {
    // Preset dictionary not supported in PNG.
    return None
  }
  let len_base : Array[Int32] = [
    3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67,
    83, 99, 115, 131, 163, 195, 227, 258,
  ]
  let len_extra : Array[Int32] = [
    0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5,
    5, 5, 0,
  ]
  let dist_base : Array[Int32] = [
    1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513,
    769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
  ]
  let dist_extra : Array[Int32] = [
    0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10,
    11, 11, 12, 12, 13, 13,
  ]
  let cl_order : Array[Int32] = [
    16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15,
  ]
  let reader = InflateBitReader::new(data, 2)
  let out : Array[Byte] = Array(capacity=expected_len)
  let mut done = false
  while !done {
    let bfinal = match reader.read_bits(1) {
      Some(v) => v
      None => return None
    }
    let btype = match reader.read_bits(2) {
      Some(v) => v
      None => return None
    }
    if btype == 0 {
      let block_len = match reader.read_u16_le_aligned() {
        Some(v) => v
        None => return None
      }
      let nlen = match reader.read_u16_le_aligned() {
        Some(v) => v
        None => return None
      }
      if ((block_len ^ 0xffff) & 0xffff) != nlen {
        return None
      }
      if out.length() + block_len > expected_len {
        return None
      }
      for _i = 0; _i < block_len; _i = _i + 1 {
        let b = match reader.read_bits(8) {
          Some(v) => v
          None => return None
        }
        out.push(b.to_byte())
      }
    } else if btype == 1 || btype == 2 {
      let (lit_tbl, dist_tbl) = if btype == 1 {
        let lt = match build_fixed_lit_table() {
          Some(t) => t
          None => return None
        }
        let dt = match build_fixed_dist_table() {
          Some(t) => t
          None => return None
        }
        (lt, dt)
      } else {
        let hlit = match reader.read_bits(5) {
          Some(v) => v + 257
          None => return None
        }
        let hdist = match reader.read_bits(5) {
          Some(v) => v + 1
          None => return None
        }
        let hclen = match reader.read_bits(4) {
          Some(v) => v + 4
          None => return None
        }
        if hlit > 286 || hdist > 30 {
          return None
        }
        let cl_lens = Array::make(19, 0)
        for i = 0; i < hclen; i = i + 1 {
          match reader.read_bits(3) {
            Some(v) => cl_lens[cl_order[i]] = v
            None => return None
          }
        }
        let cl_tbl = match huff_build(cl_lens, 19) {
          Some(t) => t
          None => return None
        }
        let total_codes = hlit + hdist
        let all_lens = Array::make(total_codes, 0)
        let mut idx = 0
        while idx < total_codes {
          let sym = match huff_decode(reader, cl_tbl) {
            Some(s) => s
            None => return None
          }
          if sym < 16 {
            all_lens[idx] = sym
            idx = idx + 1
          } else if sym == 16 {
            if idx == 0 {
              return None
            }
            let rep = match reader.read_bits(2) {
              Some(v) => v + 3
              None => return None
            }
            let prev = all_lens[idx - 1]
            if idx + rep > total_codes {
              return None
            }
            for _r = 0; _r < rep; _r = _r + 1 {
              all_lens[idx] = prev
              idx = idx + 1
            }
          } else if sym == 17 {
            let rep = match reader.read_bits(3) {
              Some(v) => v + 3
              None => return None
            }
            if idx + rep > total_codes {
              return None
            }
            for _r = 0; _r < rep; _r = _r + 1 {
              all_lens[idx] = 0
              idx = idx + 1
            }
          } else if sym == 18 {
            let rep = match reader.read_bits(7) {
              Some(v) => v + 11
              None => return None
            }
            if idx + rep > total_codes {
              return None
            }
            for _r = 0; _r < rep; _r = _r + 1 {
              all_lens[idx] = 0
              idx = idx + 1
            }
          } else {
            return None
          }
        }
        let lit_lens = Array::make(hlit, 0)
        for i = 0; i < hlit; i = i + 1 {
          lit_lens[i] = all_lens[i]
        }
        let dist_lens = Array::make(hdist, 0)
        for i = 0; i < hdist; i = i + 1 {
          dist_lens[i] = all_lens[hlit + i]
        }
        let lt = match huff_build(lit_lens, hlit) {
          Some(t) => t
          None => return None
        }
        let dt = match huff_build(dist_lens, hdist) {
          Some(t) => t
          None => return None
        }
        (lt, dt)
      }
      while true {
        let sym = match huff_decode(reader, lit_tbl) {
          Some(s) => s
          None => return None
        }
        if sym < 256 {
          if out.length() >= expected_len {
            return None
          }
          out.push(sym.to_byte())
        } else if sym == 256 {
          break
        } else {
          let lidx = sym - 257
          if lidx < 0 || lidx >= 29 {
            return None
          }
          let lex = match reader.read_bits(len_extra[lidx]) {
            Some(v) => v
            None => return None
          }
          let match_len = len_base[lidx] + lex
          let dsym = match huff_decode(reader, dist_tbl) {
            Some(s) => s
            None => return None
          }
          if dsym < 0 || dsym >= 30 {
            return None
          }
          let dex = match reader.read_bits(dist_extra[dsym]) {
            Some(v) => v
            None => return None
          }
          let dist = dist_base[dsym] + dex
          if dist <= 0 || dist > out.length() || out.length() + match_len > expected_len {
            return None
          }
          for _k = 0; _k < match_len; _k = _k + 1 {
            let b = out[out.length() - dist]
            out.push(b)
          }
        }
      }
    } else {
      return None
    }
    if bfinal != 0 {
      done = true
    }
  }
  if out.length() != expected_len {
    return None
  }
  // Verify trailing Adler-32 checksum.
  reader.align_byte()
  let mut a32_stored = 0U
  for _i = 0; _i < 4; _i = _i + 1 {
    let b = match reader.read_bits(8) {
      Some(v) => v.reinterpret_as_uint()
      None => return None
    }
    a32_stored = (a32_stored << 8) | b
  }
  let mut s1 = 1U
  let mut s2 = 0U
  for b in out {
    s1 = (s1 + b.to_int().reinterpret_as_uint()) % 65521U
    s2 = (s2 + s1) % 65521U
  }
  let a32_calc = (s2 << 16) | s1
  if a32_calc != a32_stored {
    return None
  }
  Some(out)
}

///|
fn png_paeth(a : Int32, b : Int32, c : Int32) -> Int32 {
  let p = a + b - c
  let pa = (p - a).abs()
  let pb = (p - b).abs()
  let pc = (p - c).abs()
  if pa <= pb && pa <= pc {
    a
  } else if pb <= pc {
    b
  } else {
    c
  }
}

///|
/// Decodes an 8-bit non-interlaced PNG into `(width, height, rgba8_bytes)`.
fn decode_png_rgba8(bytes : Bytes) -> (Int32, Int32, Bytes)? {
  let len = bytes.length()
  if len < 33 {
    return None
  }
  // PNG 8-byte signature: 89 50 4E 47 0D 0A 1A 0A
  if bytes[0] != b'\x89' ||
    bytes[1] != b'\x50' ||
    bytes[2] != b'\x4e' ||
    bytes[3] != b'\x47' ||
    bytes[4] != b'\x0d' ||
    bytes[5] != b'\x0a' ||
    bytes[6] != b'\x1a' ||
    bytes[7] != b'\x0a' {
    return None
  }
  let mut pos = 8
  let mut width = 0
  let mut height = 0
  let mut color_type = -1
  let mut got_ihdr = false
  let mut got_iend = false
  let idat : Array[Byte] = []
  let palette : Array[Byte] = []
  let trns : Array[Byte] = []
  while pos + 12 <= len {
    let chunk_len_u = png_read_u32_be(bytes, pos)
    if chunk_len_u > 0x7fff0000U {
      return None
    }
    let chunk_len = chunk_len_u.reinterpret_as_int()
    if pos + 12 + chunk_len > len {
      return None
    }
    let ctype = png_read_u32_be(bytes, pos + 4)
    let data_off = pos + 8
    if ctype == 0x49484452U {
      // IHDR
      if got_ihdr || chunk_len != 13 {
        return None
      }
      let w_u = png_read_u32_be(bytes, data_off)
      let h_u = png_read_u32_be(bytes, data_off + 4)
      let bit_depth = bytes[data_off + 8].to_int()
      let ctype_b = bytes[data_off + 9].to_int()
      let comp = bytes[data_off + 10].to_int()
      let filt = bytes[data_off + 11].to_int()
      let interlace = bytes[data_off + 12].to_int()
      if w_u == 0U ||
        w_u > @ui_wire.MAX_IMAGE_DIM.reinterpret_as_uint() ||
        h_u == 0U ||
        h_u > @ui_wire.MAX_IMAGE_DIM.reinterpret_as_uint() ||
        bit_depth != 8 ||
        comp != 0 ||
        filt != 0 ||
        interlace != 0 {
        return None
      }
      if ctype_b != 0 &&
        ctype_b != 2 &&
        ctype_b != 3 &&
        ctype_b != 4 &&
        ctype_b != 6 {
        return None
      }
      width = w_u.reinterpret_as_int()
      height = h_u.reinterpret_as_int()
      color_type = ctype_b
      got_ihdr = true
    } else if ctype == 0x504c5445U {
      // PLTE
      if chunk_len % 3 != 0 || chunk_len > 768 {
        return None
      }
      palette.clear()
      for i = 0; i < chunk_len; i = i + 1 {
        palette.push(bytes[data_off + i])
      }
    } else if ctype == 0x74524e53U {
      // tRNS
      trns.clear()
      for i = 0; i < chunk_len; i = i + 1 {
        trns.push(bytes[data_off + i])
      }
    } else if ctype == 0x49444154U {
      // IDAT
      if !got_ihdr {
        return None
      }
      for i = 0; i < chunk_len; i = i + 1 {
        idat.push(bytes[data_off + i])
      }
    } else if ctype == 0x49454e44U {
      // IEND
      got_iend = true
      break
    }
    pos = pos + 12 + chunk_len
  }
  if !got_ihdr || !got_iend || idat.is_empty() {
    return None
  }
  let bpp = match color_type {
    0 | 3 => 1
    4 => 2
    2 => 3
    6 => 4
    _ => return None
  }
  let row_bytes64 = width.to_int64() * bpp.to_int64()
  let expected64 = (row_bytes64 + 1L) * height.to_int64()
  let out_bytes64 = width.to_int64() * height.to_int64() * 4L
  if expected64 <= 0L ||
    expected64 > 67108864L ||
    out_bytes64 <= 0L ||
    out_bytes64 > 67108864L {
    return None
  }
  let row_bytes = row_bytes64.to_int()
  let expected_len = expected64.to_int()
  let raw = match zlib_inflate(idat, expected_len) {
    Some(r) => r
    None => return None
  }
  let recon = Array::make(row_bytes * height, b'\x00')
  for y = 0; y < height; y = y + 1 {
    let src_row = y * (row_bytes + 1)
    let ftype = raw[src_row].to_int()
    let dst_row = y * row_bytes
    for x = 0; x < row_bytes; x = x + 1 {
      let cur = raw[src_row + 1 + x].to_int()
      let left = if x >= bpp { recon[dst_row + x - bpp].to_int() } else { 0 }
      let up = if y > 0 { recon[dst_row - row_bytes + x].to_int() } else { 0 }
      let up_left = if x >= bpp && y > 0 {
        recon[dst_row - row_bytes + x - bpp].to_int()
      } else {
        0
      }
      let val = match ftype {
        0 => cur
        1 => (cur + left) & 0xff
        2 => (cur + up) & 0xff
        3 => (cur + ((left + up) >> 1)) & 0xff
        4 => (cur + png_paeth(left, up, up_left)) & 0xff
        _ => return None
      }
      recon[dst_row + x] = val.to_byte()
    }
  }
  let rgba = Array::make(width * height * 4, b'\x00')
  for y = 0; y < height; y = y + 1 {
    let src_row = y * row_bytes
    let dst_row = y * width * 4
    for x = 0; x < width; x = x + 1 {
      let d = dst_row + x * 4
      match color_type {
        0 => {
          let g = recon[src_row + x]
          rgba[d] = g
          rgba[d + 1] = g
          rgba[d + 2] = g
          rgba[d + 3] = b'\xff'
        }
        2 => {
          let s = src_row + x * 3
          rgba[d] = recon[s]
          rgba[d + 1] = recon[s + 1]
          rgba[d + 2] = recon[s + 2]
          rgba[d + 3] = b'\xff'
        }
        3 => {
          let pidx = recon[src_row + x].to_int()
          if pidx * 3 + 2 >= palette.length() {
            return None
          }
          rgba[d] = palette[pidx * 3]
          rgba[d + 1] = palette[pidx * 3 + 1]
          rgba[d + 2] = palette[pidx * 3 + 2]
          rgba[d + 3] = if pidx < trns.length() { trns[pidx] } else { b'\xff' }
        }
        4 => {
          let s = src_row + x * 2
          let g = recon[s]
          rgba[d] = g
          rgba[d + 1] = g
          rgba[d + 2] = g
          rgba[d + 3] = recon[s + 1]
        }
        6 => {
          let s = src_row + x * 4
          rgba[d] = recon[s]
          rgba[d + 1] = recon[s + 1]
          rgba[d + 2] = recon[s + 2]
          rgba[d + 3] = recon[s + 3]
        }
        _ => return None
      }
    }
  }
  Some((width, height, Bytes::from_array(rgba)))
}
