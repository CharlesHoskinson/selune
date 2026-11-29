var $reinterpret_view = new DataView(new ArrayBuffer(8));
function $i64_reinterpret_f64(a) {
  $reinterpret_view.setBigUint64(0, BigInt.asUintN(64, a), false);
  return $reinterpret_view.getFloat64(0, false);
}
function _M0TP49hoskinson11selunecraft3src7physics6RayHit(param0, param1, param2, param3, param4, param5, param6, param7, param8) {
  this.hit = param0;
  this.bx = param1;
  this.by = param2;
  this.bz = param3;
  this.px = param4;
  this.py = param5;
  this.pz = param6;
  this.block_id = param7;
  this.dist = param8;
}
function _M0TPC13ref3RefGORP49hoskinson11selunecraft3src3web11EngineStateE(param0) {
  this.val = param0;
}
function $oob() {
  throw new Error("Index out of bounds");
}
class $PanicError extends Error {}
function $panic(message) {
  throw new $PanicError(message);
}
function _M0TPB13StringBuilder(param0) {
  this.val = param0;
}
function _M0TPC16string10StringView(param0, param1, param2) {
  this.str = param0;
  this.start = param1;
  this.end = param2;
}
var _M0FPB19int__to__string__js = (x, radix) => {
  return x.toString(radix);
};
var _M0FPB21int64__to__string__js = (num, radix) => BigInt.asIntN(64, num).toString(radix);
function $makebytes(a, b) {
  const arr = new Uint8Array(a);
  if (b !== 0) {
    arr.fill(b);
  }
  return arr;
}
function _M0TPB5ArrayGiE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function $make_array_len_and_init(a, b) {
  const arr = new Array(a);
  arr.fill(b);
  return arr;
}
function $f64_convert_i64_u(a) {
  return Number(a);
}
function _M0TP49hoskinson11selunecraft3src5world10Xorshift64(param0) {
  this.state = param0;
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src5world5ChunkE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src5world5Chunk(param0, param1, param2, param3) {
  this.cx = param0;
  this.cz = param1;
  this.blocks = param2;
  this.dirty = param3;
}
function _M0TP49hoskinson11selunecraft3src5world5World(param0, param1, param2, param3) {
  this.seed = param0;
  this.chunks = param1;
  this.dirty_list = param2;
  this.block_light = param3;
}
function _M0TPB5ArrayGUiiEE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src6mesher9ChunkMesh(param0, param1, param2, param3, param4, param5, param6) {
  this.cx = param0;
  this.cz = param1;
  this.solid = param2;
  this.water = param3;
  this.glass = param4;
  this.glass_quads = param5;
  this.quad_count = param6;
}
function _M0TPB5ArrayGdE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src7physics6Player(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16) {
  this.x = param0;
  this.y = param1;
  this.z = param2;
  this.vx = param3;
  this.vy = param4;
  this.vz = param5;
  this.yaw = param6;
  this.pitch = param7;
  this.on_ground = param8;
  this.in_water = param9;
  this.eye_in_water = param10;
  this.flying = param11;
  this.sprinting = param12;
  this.sneaking = param13;
  this.selected_slot = param14;
  this.blocks_broken = param15;
  this.blocks_placed = param16;
}
function $i64_trunc_f64(a) {
  if (Number.isNaN(a)) return 0n;
  if (a >= 9223372036854775807) return 9223372036854775807n;
  if (a <= -9223372036854775808) return 9223372036854775808n;
  return BigInt.asUintN(64, BigInt(Math.trunc(a)));
}
function _M0TP49hoskinson11selunecraft3src3web11EngineState(param0, param1, param2) {
  this.world = param0;
  this.player = param1;
  this.tod = param2;
}
var _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger = { method_0: _M0IPB13StringBuilderPB6Logger13write__string, method_1: _M0IP016_24default__implPB6Logger16write__substringGRPB13StringBuilderE, method_2: _M0IPB13StringBuilderPB6Logger11write__view, method_3: _M0IPB13StringBuilderPB6Logger11write__char, method_4: _M0IP016_24default__implPB6Logger28write__string__interpolationGRPB13StringBuilderE, method_5: _M0IP016_24default__implPB6Logger5writeGRPB13StringBuilderE };
var _M0FPB18double__max__value = $i64_reinterpret_f64(9218868437227405311n);
var _M0FPB18double__min__value = $i64_reinterpret_f64(18442240474082181119n);
var _M0FP49hoskinson11selunecraft3src7physics9ray__missN6recordS1067 = new _M0TP49hoskinson11selunecraft3src7physics6RayHit(false, 0, 0, 0, 0, 0, 0, 0, 0);
var _M0FP49hoskinson11selunecraft3src3web13engine__state = new _M0TPC13ref3RefGORP49hoskinson11selunecraft3src3web11EngineStateE(undefined);
var _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS682 = { _0: -3, _1: -3 };
var _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS683 = { _0: 3, _1: -3 };
var _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS684 = { _0: -3, _1: 3 };
var _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS685 = { _0: 3, _1: 3 };
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGiEE(dst, dst_offset, src, src_offset, len) {
  if (dst === src && dst_offset < src_offset) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < len) {
        const _tmp$2 = dst_offset + i | 0;
        const _tmp$3 = src_offset + i | 0;
        if (_tmp$2 >>> 0 < dst.length) {
          dst[_tmp$2] = _tmp$3 >>> 0 < src.length ? src[_tmp$3] : $oob();
        } else {
          $oob();
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        return;
      }
    }
  } else {
    let _tmp = len - 1 | 0;
    let _tmp$2 = len > 0;
    while (true) {
      const i = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const _tmp$3 = dst_offset + i | 0;
        const _tmp$4 = src_offset + i | 0;
        if (_tmp$3 >>> 0 < dst.length) {
          dst[_tmp$3] = _tmp$4 >>> 0 < src.length ? src[_tmp$4] : $oob();
        } else {
          $oob();
        }
        _tmp = i - 1 | 0;
        _tmp$2 = i > 0;
        continue;
      } else {
        return;
      }
    }
  }
}
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGdEE(dst, dst_offset, src, src_offset, len) {
  if (dst === src && dst_offset < src_offset) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < len) {
        const _tmp$2 = dst_offset + i | 0;
        const _tmp$3 = src_offset + i | 0;
        if (_tmp$2 >>> 0 < dst.length) {
          dst[_tmp$2] = _tmp$3 >>> 0 < src.length ? src[_tmp$3] : $oob();
        } else {
          $oob();
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        return;
      }
    }
  } else {
    let _tmp = len - 1 | 0;
    let _tmp$2 = len > 0;
    while (true) {
      const i = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const _tmp$3 = dst_offset + i | 0;
        const _tmp$4 = src_offset + i | 0;
        if (_tmp$3 >>> 0 < dst.length) {
          dst[_tmp$3] = _tmp$4 >>> 0 < src.length ? src[_tmp$4] : $oob();
        } else {
          $oob();
        }
        _tmp = i - 1 | 0;
        _tmp$2 = i > 0;
        continue;
      } else {
        return;
      }
    }
  }
}
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGUiiEEE(dst, dst_offset, src, src_offset, len) {
  if (dst === src && dst_offset < src_offset) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < len) {
        const _tmp$2 = dst_offset + i | 0;
        const _tmp$3 = src_offset + i | 0;
        if (_tmp$2 >>> 0 < dst.length) {
          dst[_tmp$2] = _tmp$3 >>> 0 < src.length ? src[_tmp$3] : $oob();
        } else {
          $oob();
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        return;
      }
    }
  } else {
    let _tmp = len - 1 | 0;
    let _tmp$2 = len > 0;
    while (true) {
      const i = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const _tmp$3 = dst_offset + i | 0;
        const _tmp$4 = src_offset + i | 0;
        if (_tmp$3 >>> 0 < dst.length) {
          dst[_tmp$3] = _tmp$4 >>> 0 < src.length ? src[_tmp$4] : $oob();
        } else {
          $oob();
        }
        _tmp = i - 1 | 0;
        _tmp$2 = i > 0;
        continue;
      } else {
        return;
      }
    }
  }
}
function _M0MPB18UninitializedArray12unsafe__blitGUiiEE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGUiiEEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGiE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGiEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGdE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGdEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray23unsafe__make__and__blitGUiiEE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGUiiEE(dst, dst_offset, src, src_offset, blit_len);
  return dst;
}
function _M0MPB18UninitializedArray23unsafe__make__and__blitGiE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGiE(dst, dst_offset, src, src_offset, blit_len);
  return dst;
}
function _M0MPB18UninitializedArray23unsafe__make__and__blitGdE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGdE(dst, dst_offset, src, src_offset, blit_len);
  return dst;
}
function _M0MPB13StringBuilder13write__objectGiE(self, obj) {
  _M0IP016_24default__implPB4Show6outputGiE(obj, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0MPB18UninitializedArray23make__and__blit_2einnerGUiiEE(src, allocate_len, len, src_offset, dst_offset) {
  let _tmp;
  if (allocate_len >= 0) {
    let _tmp$2;
    if (len >= 0) {
      let _tmp$3;
      const _p = src.length;
      if (src_offset >= 0 && src_offset <= (_p - len | 0)) {
        _tmp$3 = dst_offset >= 0 && dst_offset <= (allocate_len - len | 0);
      } else {
        _tmp$3 = false;
      }
      _tmp$2 = _tmp$3;
    } else {
      _tmp$2 = false;
    }
    _tmp = _tmp$2;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGUiiEE(src, allocate_len, src_offset, dst_offset, len);
  } else {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "bounds check failed: allocate_len = ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, allocate_len);
    const _p$2 = ", src_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$2}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src_offset);
    const _p$3 = ", dst_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$3}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, dst_offset);
    const _p$4 = ", len = ";
    _string_builder.val = `${_string_builder.val}${_p$4}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, len);
    const _p$5 = ", src.length = ";
    _string_builder.val = `${_string_builder.val}${_p$5}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src.length);
    return $panic(_string_builder.val);
  }
}
function _M0MPB18UninitializedArray23make__and__blit_2einnerGiE(src, allocate_len, len, src_offset, dst_offset) {
  let _tmp;
  if (allocate_len >= 0) {
    let _tmp$2;
    if (len >= 0) {
      let _tmp$3;
      const _p = src.length;
      if (src_offset >= 0 && src_offset <= (_p - len | 0)) {
        _tmp$3 = dst_offset >= 0 && dst_offset <= (allocate_len - len | 0);
      } else {
        _tmp$3 = false;
      }
      _tmp$2 = _tmp$3;
    } else {
      _tmp$2 = false;
    }
    _tmp = _tmp$2;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGiE(src, allocate_len, src_offset, dst_offset, len);
  } else {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "bounds check failed: allocate_len = ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, allocate_len);
    const _p$2 = ", src_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$2}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src_offset);
    const _p$3 = ", dst_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$3}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, dst_offset);
    const _p$4 = ", len = ";
    _string_builder.val = `${_string_builder.val}${_p$4}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, len);
    const _p$5 = ", src.length = ";
    _string_builder.val = `${_string_builder.val}${_p$5}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src.length);
    return $panic(_string_builder.val);
  }
}
function _M0MPB18UninitializedArray23make__and__blit_2einnerGdE(src, allocate_len, len, src_offset, dst_offset) {
  let _tmp;
  if (allocate_len >= 0) {
    let _tmp$2;
    if (len >= 0) {
      let _tmp$3;
      const _p = src.length;
      if (src_offset >= 0 && src_offset <= (_p - len | 0)) {
        _tmp$3 = dst_offset >= 0 && dst_offset <= (allocate_len - len | 0);
      } else {
        _tmp$3 = false;
      }
      _tmp$2 = _tmp$3;
    } else {
      _tmp$2 = false;
    }
    _tmp = _tmp$2;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGdE(src, allocate_len, src_offset, dst_offset, len);
  } else {
    const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
    const _p = "bounds check failed: allocate_len = ";
    _string_builder.val = `${_string_builder.val}${_p}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, allocate_len);
    const _p$2 = ", src_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$2}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src_offset);
    const _p$3 = ", dst_offset = ";
    _string_builder.val = `${_string_builder.val}${_p$3}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, dst_offset);
    const _p$4 = ", len = ";
    _string_builder.val = `${_string_builder.val}${_p$4}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, len);
    const _p$5 = ", src.length = ";
    _string_builder.val = `${_string_builder.val}${_p$5}`;
    _M0MPB13StringBuilder13write__objectGiE(_string_builder, src.length);
    return $panic(_string_builder.val);
  }
}
function _M0MPB13StringBuilder21StringBuilder_2einner(capacity) {
  return capacity >= 0 ? new _M0TPB13StringBuilder("") : $panic("capacity must be non-negative");
}
function _M0IPB13StringBuilderPB6Logger11write__char(self, ch) {
  self.val = `${self.val}${String.fromCodePoint(ch)}`;
}
function _M0IPB13StringBuilderPB6Logger13write__string(self, str) {
  self.val = `${self.val}${str}`;
}
function _M0IP016_24default__implPB6Logger28write__string__interpolationGRPB13StringBuilderE(self, show) {
  show.method_table.method_0(show.self, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0IP016_24default__implPB6Logger5writeGRPB13StringBuilderE(self, show) {
  show.method_table.method_0(show.self, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0MPC16string6String21clamped__view_2einner(self, start, end) {
  const len = self.length;
  let lo;
  if (start <= 0) {
    lo = 0;
  } else {
    if (start >= len) {
      lo = len;
    } else {
      let _tmp;
      const _p = self.charCodeAt(start);
      if (_p >= 56320 && _p <= 57343) {
        const _p$2 = self.charCodeAt(start - 1 | 0);
        _tmp = _p$2 >= 55296 && _p$2 <= 56319;
      } else {
        _tmp = false;
      }
      if (_tmp) {
        lo = start + 1 | 0;
      } else {
        lo = start;
      }
    }
  }
  let hi;
  if (end === undefined) {
    hi = len;
  } else {
    const _Some = end;
    const _e = _Some;
    if (_e <= 0) {
      hi = 0;
    } else {
      if (_e >= len) {
        hi = len;
      } else {
        let _tmp;
        const _p = self.charCodeAt(_e);
        if (_p >= 56320 && _p <= 57343) {
          const _p$2 = self.charCodeAt(_e - 1 | 0);
          _tmp = _p$2 >= 55296 && _p$2 <= 56319;
        } else {
          _tmp = false;
        }
        if (_tmp) {
          hi = _e - 1 | 0;
        } else {
          hi = _e;
        }
      }
    }
  }
  return lo >= hi ? new _M0TPC16string10StringView(self, lo, lo) : new _M0TPC16string10StringView(self, lo, hi);
}
function _M0IP016_24default__implPB6Logger16write__substringGRPB13StringBuilderE(self, value, start, len) {
  _M0IPB13StringBuilderPB6Logger11write__view(self, _M0MPC16string6String21clamped__view_2einner(value, start, start + len | 0));
}
function _M0IP016_24default__implPB4Show6outputGiE(self, logger) {
  logger.method_table.method_0(logger.self, _M0IPC13int3IntPB4Show10to__string(self));
}
function _M0MPC13int3Int18to__string_2einner(self, radix) {
  return _M0FPB19int__to__string__js(self, radix);
}
function _M0MPC15int645Int6418to__string_2einner(self, radix) {
  return _M0FPB21int64__to__string__js(self, radix);
}
function _M0MPC16string10StringView9to__owned(self) {
  return self.str.substring(self.start, self.end);
}
function _M0IPB13StringBuilderPB6Logger11write__view(self, str) {
  self.val = `${self.val}${_M0MPC16string10StringView9to__owned(str)}`;
}
function _M0FPB23array__growth__capacity(current, len, required) {
  if (required < len) {
    $panic("Array capacity overflow");
  }
  const start = current === 0 ? 8 : current;
  let _tmp = start;
  while (true) {
    const space = _tmp;
    if (space < required) {
      const next = Math.imul(space, 2) | 0;
      if (next <= space) {
        return required;
      }
      _tmp = next;
      continue;
    } else {
      return space;
    }
  }
}
function _M0MPC15array5Array8capacityGUiiEE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array8capacityGiE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array8capacityGdE(self) {
  return self.buf.length;
}
function _M0MPC15array5Array14resize__bufferGUiiEE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGUiiEE(old_buf, new_capacity, copy_len, 0, 0);
  self.buf = new_buf;
}
function _M0MPC15array5Array14resize__bufferGiE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGiE(old_buf, new_capacity, copy_len, 0, 0);
  self.buf = new_buf;
}
function _M0MPC15array5Array14resize__bufferGdE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGdE(old_buf, new_capacity, copy_len, 0, 0);
  self.buf = new_buf;
}
function _M0MPC15array5Array7reallocGUiiEE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGUiiEE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGUiiEE(self, new_cap);
}
function _M0MPC15array5Array7reallocGiE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGiE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGiE(self, new_cap);
}
function _M0MPC15array5Array7reallocGdE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGdE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGdE(self, new_cap);
}
function _M0MPC15array5Array4pushGUiiEE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGUiiEE(self, self.len + 1 | 0);
  }
  const length = self.len;
  self.buf[length] = value;
  self.len = length + 1 | 0;
}
function _M0MPC15array5Array4pushGiE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGiE(self, self.len + 1 | 0);
  }
  const length = self.len;
  self.buf[length] = value;
  self.len = length + 1 | 0;
}
function _M0MPC15array5Array4pushGdE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGdE(self, self.len + 1 | 0);
  }
  const length = self.len;
  self.buf[length] = value;
  self.len = length + 1 | 0;
}
function _M0IPC13int3IntPB4Show10to__string(self) {
  return _M0MPC13int3Int18to__string_2einner(self, 10);
}
function _M0MPC16double6Double7to__int(self) {
  return self !== self ? 0 : self >= 2147483647 ? 2147483647 : self <= -2147483648 ? -2147483648 : self | 0;
}
function _M0MPC16double6Double5floor(_tmp) {
  return Math.floor(_tmp);
}
function _M0MPC16double6Double5round(_tmp) {
  return Math.round(_tmp);
}
function _M0MPC15array5Array3popGiE(self) {
  const len = self.len;
  if (len === 0) {
    return undefined;
  } else {
    const index = len - 1 | 0;
    const v = self.buf[index];
    self.len = index;
    return v;
  }
}
function _M0FPC16double5round(d) {
  return _M0MPC16double6Double5round(d);
}
function _M0FPC16double5floor(d) {
  return _M0MPC16double6Double5floor(d);
}
function _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y, z) {
  if (x < 0 || (x >= 112 || (y < 0 || (y >= 48 || (z < 0 || z >= 112))))) {
    return 0;
  }
  const _tmp = self.block_light;
  const _tmp$2 = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + x | 0;
  return _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
}
function _M0FP49hoskinson11selunecraft3src5world15block__emission(id) {
  switch (id) {
    case 10: {
      return 15;
    }
    case 11: {
      return 13;
    }
    default: {
      return 0;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id) {
  return id > 0 && (id !== 5 && (id !== 7 && id !== 9));
}
function _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(id) {
  return !_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id);
}
function _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z) {
  if (x < 0 || (x >= 112 || (y < 0 || (y >= 48 || (z < 0 || z >= 112))))) {
    return 0;
  }
  const cx = x / 16 | 0;
  const cz = z / 16 | 0;
  const lx = x % 16 | 0;
  const lz = z % 16 | 0;
  const _bind = self.chunks;
  const _bind$2 = (Math.imul(cz, 7) | 0) + cx | 0;
  if (_bind$2 < 0 || _bind$2 >= _bind.len) {
    $panic();
  }
  const _tmp = _bind.buf[_bind$2].blocks;
  const _tmp$2 = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  return _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
}
function _M0MP49hoskinson11selunecraft3src5world5World28recompute__all__block__light(self) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 602112) {
      const _tmp$2 = self.block_light;
      if (i >>> 0 < _tmp$2.length) {
        _tmp$2[i] = 0;
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const queue = new _M0TPB5ArrayGiE([], 0);
  let _tmp$2 = 0;
  while (true) {
    const y = _tmp$2;
    if (y < 48) {
      let _tmp$3 = 0;
      while (true) {
        const z = _tmp$3;
        if (z < 112) {
          let _tmp$4 = 0;
          while (true) {
            const x = _tmp$4;
            if (x < 112) {
              const em = _M0FP49hoskinson11selunecraft3src5world15block__emission(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z));
              if (em > 0) {
                const _tmp$5 = self.block_light;
                const _tmp$6 = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + x | 0;
                if (_tmp$6 >>> 0 < _tmp$5.length) {
                  _tmp$5[_tmp$6] = em;
                } else {
                  $oob();
                }
                _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | x);
              }
              _tmp$4 = x + 1 | 0;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = z + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$2 = y + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let head = 0;
  while (true) {
    if (head < queue.len) {
      const _bind = head;
      if (_bind < 0 || _bind >= queue.len) {
        $panic();
      }
      const p = queue.buf[_bind];
      head = head + 1 | 0;
      const x = p & 127;
      const z = p >> 7 & 127;
      const y = p >> 14;
      const _tmp$3 = self.block_light;
      const _tmp$4 = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + x | 0;
      const lv = _tmp$4 >>> 0 < _tmp$3.length ? _tmp$3[_tmp$4] : $oob();
      if (lv <= 1) {
        continue;
      }
      const next_lv = lv - 1 | 0;
      if ((x + 1 | 0) < 112) {
        const _p = x + 1 | 0;
        const nidx = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + _p | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x + 1 | 0, y, z));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = x + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | _p$2);
        }
      }
      if (x > 0) {
        const _p = x - 1 | 0;
        const nidx = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + _p | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x - 1 | 0, y, z));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = x - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | _p$2);
        }
      }
      if ((y + 1 | 0) < 48) {
        const _p = y + 1 | 0;
        const nidx = (Math.imul((Math.imul(_p, 112) | 0) + z | 0, 112) | 0) + x | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y + 1 | 0, z));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = y + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, _p$2 << 14 | z << 7 | x);
        }
      }
      if (y > 0) {
        const _p = y - 1 | 0;
        const nidx = (Math.imul((Math.imul(_p, 112) | 0) + z | 0, 112) | 0) + x | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y - 1 | 0, z));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = y - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, _p$2 << 14 | z << 7 | x);
        }
      }
      if ((z + 1 | 0) < 112) {
        const _p = z + 1 | 0;
        const nidx = (Math.imul((Math.imul(y, 112) | 0) + _p | 0, 112) | 0) + x | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z + 1 | 0));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = z + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | _p$2 << 7 | x);
        }
      }
      if (z > 0) {
        const _p = z - 1 | 0;
        const nidx = (Math.imul((Math.imul(y, 112) | 0) + _p | 0, 112) | 0) + x | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z - 1 | 0));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = z - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | _p$2 << 7 | x);
        }
      }
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx, cz) {
  if (cx < 0 || (cx >= 7 || (cz < 0 || cz >= 7))) {
    return undefined;
  }
  const idx = (Math.imul(cz, 7) | 0) + cx | 0;
  const _bind = self.chunks;
  if (idx < 0 || idx >= _bind.len) {
    $panic();
  }
  const ch = _bind.buf[idx];
  if (!ch.dirty) {
    ch.dirty = true;
    _M0MPC15array5Array4pushGiE(self.dirty_list, idx);
    return;
  } else {
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World25mark__light__dirty__voxel(self, x, z) {
  const cx = x / 16 | 0;
  const cz = z / 16 | 0;
  const lx = x % 16 | 0;
  const lz = z % 16 | 0;
  _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx, cz);
  if (lx === 0 && cx > 0) {
    _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx - 1 | 0, cz);
  }
  if (lx === 15 && (cx + 1 | 0) < 7) {
    _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx + 1 | 0, cz);
  }
  if (lz === 0 && cz > 0) {
    _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx, cz - 1 | 0);
  }
  if (lz === 15 && (cz + 1 | 0) < 7) {
    _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx, cz + 1 | 0);
    return;
  } else {
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__localN12seed__inwardS322(_env, ox, oy, oz, ix, iy, iz) {
  const self = _env._1;
  const queue = _env._0;
  const _tmp = self.block_light;
  const _tmp$2 = (Math.imul((Math.imul(oy, 112) | 0) + oz | 0, 112) | 0) + ox | 0;
  const out_l = _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
  if (out_l > 1) {
    const cand = out_l - 1 | 0;
    const idx = (Math.imul((Math.imul(iy, 112) | 0) + iz | 0, 112) | 0) + ix | 0;
    let _tmp$3;
    const _tmp$4 = self.block_light;
    if (cand > (idx >>> 0 < _tmp$4.length ? _tmp$4[idx] : $oob())) {
      _tmp$3 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, ix, iy, iz));
    } else {
      _tmp$3 = false;
    }
    if (_tmp$3) {
      const _tmp$5 = self.block_light;
      if (idx >>> 0 < _tmp$5.length) {
        _tmp$5[idx] = cand;
      } else {
        $oob();
      }
      _M0MPC15array5Array4pushGiE(queue, iy << 14 | iz << 7 | ix);
      return;
    } else {
      return;
    }
  } else {
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__local(self, bx0, by0, bz0, old_id, new_id) {
  if (_M0FP49hoskinson11selunecraft3src5world15block__emission(old_id) === 0 && _M0FP49hoskinson11selunecraft3src5world15block__emission(new_id) === 0) {
    const any_light = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0 + 1 | 0, by0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0 - 1 | 0, by0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0 + 1 | 0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0 - 1 | 0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0, bz0 + 1 | 0) > 0 || _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0, bz0 - 1 | 0) > 0)))));
    if (!any_light) {
      return undefined;
    }
  }
  const x0 = (bx0 - 16 | 0) < 0 ? 0 : bx0 - 16 | 0;
  const x1 = (bx0 + 16 | 0) >= 112 ? 111 : bx0 + 16 | 0;
  const y0 = (by0 - 16 | 0) < 0 ? 0 : by0 - 16 | 0;
  const y1 = (by0 + 16 | 0) >= 48 ? 47 : by0 + 16 | 0;
  const z0 = (bz0 - 16 | 0) < 0 ? 0 : bz0 - 16 | 0;
  const z1 = (bz0 + 16 | 0) >= 112 ? 111 : bz0 + 16 | 0;
  const sx = (x1 - x0 | 0) + 1 | 0;
  const sy = (y1 - y0 | 0) + 1 | 0;
  const sz = (z1 - z0 | 0) + 1 | 0;
  const old_light = $make_array_len_and_init(Math.imul(Math.imul(sx, sy) | 0, sz) | 0, 0);
  const queue = new _M0TPB5ArrayGiE([], 0);
  let _tmp = y0;
  let _tmp$2 = y0 <= y1;
  while (true) {
    const y = _tmp;
    const _more = _tmp$2;
    if (_more) {
      const ly = y - y0 | 0;
      let _tmp$3 = z0;
      let _tmp$4 = z0 <= z1;
      while (true) {
        const z = _tmp$3;
        const _more$2 = _tmp$4;
        if (_more$2) {
          const lz = z - z0 | 0;
          let _tmp$5 = x0;
          let _tmp$6 = x0 <= x1;
          while (true) {
            const x = _tmp$5;
            const _more$3 = _tmp$6;
            if (_more$3) {
              const lx = x - x0 | 0;
              const vidx = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + x | 0;
              const _tmp$7 = (Math.imul((Math.imul(ly, sz) | 0) + lz | 0, sx) | 0) + lx | 0;
              const _tmp$8 = self.block_light;
              if (_tmp$7 >>> 0 < old_light.length) {
                old_light[_tmp$7] = vidx >>> 0 < _tmp$8.length ? _tmp$8[vidx] : $oob();
              } else {
                $oob();
              }
              const em = _M0FP49hoskinson11selunecraft3src5world15block__emission(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z));
              const _tmp$9 = self.block_light;
              if (vidx >>> 0 < _tmp$9.length) {
                _tmp$9[vidx] = em;
              } else {
                $oob();
              }
              if (em > 0) {
                _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | x);
              }
              _tmp$5 = x + 1 | 0;
              _tmp$6 = x < x1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = z + 1 | 0;
          _tmp$4 = z < z1;
          continue;
        } else {
          break;
        }
      }
      _tmp = y + 1 | 0;
      _tmp$2 = y < y1;
      continue;
    } else {
      break;
    }
  }
  const _env = { _0: queue, _1: self };
  if (x0 > 0) {
    let _tmp$3 = y0;
    let _tmp$4 = y0 <= y1;
    while (true) {
      const y = _tmp$3;
      const _more = _tmp$4;
      if (_more) {
        let _tmp$5 = z0;
        let _tmp$6 = z0 <= z1;
        while (true) {
          const z = _tmp$5;
          const _more$2 = _tmp$6;
          if (_more$2) {
            _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__localN12seed__inwardS322(_env, x0 - 1 | 0, y, z, x0, y, z);
            _tmp$5 = z + 1 | 0;
            _tmp$6 = z < z1;
            continue;
          } else {
            break;
          }
        }
        _tmp$3 = y + 1 | 0;
        _tmp$4 = y < y1;
        continue;
      } else {
        break;
      }
    }
  }
  if ((x1 + 1 | 0) < 112) {
    let _tmp$3 = y0;
    let _tmp$4 = y0 <= y1;
    while (true) {
      const y = _tmp$3;
      const _more = _tmp$4;
      if (_more) {
        let _tmp$5 = z0;
        let _tmp$6 = z0 <= z1;
        while (true) {
          const z = _tmp$5;
          const _more$2 = _tmp$6;
          if (_more$2) {
            _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__localN12seed__inwardS322(_env, x1 + 1 | 0, y, z, x1, y, z);
            _tmp$5 = z + 1 | 0;
            _tmp$6 = z < z1;
            continue;
          } else {
            break;
          }
        }
        _tmp$3 = y + 1 | 0;
        _tmp$4 = y < y1;
        continue;
      } else {
        break;
      }
    }
  }
  if (y0 > 0) {
    let _tmp$3 = z0;
    let _tmp$4 = z0 <= z1;
    while (true) {
      const z = _tmp$3;
      const _more = _tmp$4;
      if (_more) {
        let _tmp$5 = x0;
        let _tmp$6 = x0 <= x1;
        while (true) {
          const x = _tmp$5;
          const _more$2 = _tmp$6;
          if (_more$2) {
            _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__localN12seed__inwardS322(_env, x, y0 - 1 | 0, z, x, y0, z);
            _tmp$5 = x + 1 | 0;
            _tmp$6 = x < x1;
            continue;
          } else {
            break;
          }
        }
        _tmp$3 = z + 1 | 0;
        _tmp$4 = z < z1;
        continue;
      } else {
        break;
      }
    }
  }
  if ((y1 + 1 | 0) < 48) {
    let _tmp$3 = z0;
    let _tmp$4 = z0 <= z1;
    while (true) {
      const z = _tmp$3;
      const _more = _tmp$4;
      if (_more) {
        let _tmp$5 = x0;
        let _tmp$6 = x0 <= x1;
        while (true) {
          const x = _tmp$5;
          const _more$2 = _tmp$6;
          if (_more$2) {
            _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__localN12seed__inwardS322(_env, x, y1 + 1 | 0, z, x, y1, z);
            _tmp$5 = x + 1 | 0;
            _tmp$6 = x < x1;
            continue;
          } else {
            break;
          }
        }
        _tmp$3 = z + 1 | 0;
        _tmp$4 = z < z1;
        continue;
      } else {
        break;
      }
    }
  }
  if (z0 > 0) {
    let _tmp$3 = y0;
    let _tmp$4 = y0 <= y1;
    while (true) {
      const y = _tmp$3;
      const _more = _tmp$4;
      if (_more) {
        let _tmp$5 = x0;
        let _tmp$6 = x0 <= x1;
        while (true) {
          const x = _tmp$5;
          const _more$2 = _tmp$6;
          if (_more$2) {
            _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__localN12seed__inwardS322(_env, x, y, z0 - 1 | 0, x, y, z0);
            _tmp$5 = x + 1 | 0;
            _tmp$6 = x < x1;
            continue;
          } else {
            break;
          }
        }
        _tmp$3 = y + 1 | 0;
        _tmp$4 = y < y1;
        continue;
      } else {
        break;
      }
    }
  }
  if ((z1 + 1 | 0) < 112) {
    let _tmp$3 = y0;
    let _tmp$4 = y0 <= y1;
    while (true) {
      const y = _tmp$3;
      const _more = _tmp$4;
      if (_more) {
        let _tmp$5 = x0;
        let _tmp$6 = x0 <= x1;
        while (true) {
          const x = _tmp$5;
          const _more$2 = _tmp$6;
          if (_more$2) {
            _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__localN12seed__inwardS322(_env, x, y, z1 + 1 | 0, x, y, z1);
            _tmp$5 = x + 1 | 0;
            _tmp$6 = x < x1;
            continue;
          } else {
            break;
          }
        }
        _tmp$3 = y + 1 | 0;
        _tmp$4 = y < y1;
        continue;
      } else {
        break;
      }
    }
  }
  let head = 0;
  while (true) {
    if (head < queue.len) {
      const _bind = head;
      if (_bind < 0 || _bind >= queue.len) {
        $panic();
      }
      const p = queue.buf[_bind];
      head = head + 1 | 0;
      const x = p & 127;
      const z = p >> 7 & 127;
      const y = p >> 14;
      const _tmp$3 = self.block_light;
      const _tmp$4 = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + x | 0;
      const lv = _tmp$4 >>> 0 < _tmp$3.length ? _tmp$3[_tmp$4] : $oob();
      if (lv <= 1) {
        continue;
      }
      const next_lv = lv - 1 | 0;
      if ((x + 1 | 0) <= x1) {
        const _p = x + 1 | 0;
        const nidx = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + _p | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x + 1 | 0, y, z));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = x + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | _p$2);
        }
      }
      if ((x - 1 | 0) >= x0) {
        const _p = x - 1 | 0;
        const nidx = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + _p | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x - 1 | 0, y, z));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = x - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | _p$2);
        }
      }
      if ((y + 1 | 0) <= y1) {
        const _p = y + 1 | 0;
        const nidx = (Math.imul((Math.imul(_p, 112) | 0) + z | 0, 112) | 0) + x | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y + 1 | 0, z));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = y + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, _p$2 << 14 | z << 7 | x);
        }
      }
      if ((y - 1 | 0) >= y0) {
        const _p = y - 1 | 0;
        const nidx = (Math.imul((Math.imul(_p, 112) | 0) + z | 0, 112) | 0) + x | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y - 1 | 0, z));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = y - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, _p$2 << 14 | z << 7 | x);
        }
      }
      if ((z + 1 | 0) <= z1) {
        const _p = z + 1 | 0;
        const nidx = (Math.imul((Math.imul(y, 112) | 0) + _p | 0, 112) | 0) + x | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z + 1 | 0));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = z + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | _p$2 << 7 | x);
        }
      }
      if ((z - 1 | 0) >= z0) {
        const _p = z - 1 | 0;
        const nidx = (Math.imul((Math.imul(y, 112) | 0) + _p | 0, 112) | 0) + x | 0;
        let _tmp$5;
        const _tmp$6 = self.block_light;
        if (next_lv > (nidx >>> 0 < _tmp$6.length ? _tmp$6[nidx] : $oob())) {
          _tmp$5 = _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z - 1 | 0));
        } else {
          _tmp$5 = false;
        }
        if (_tmp$5) {
          const _tmp$7 = self.block_light;
          if (nidx >>> 0 < _tmp$7.length) {
            _tmp$7[nidx] = next_lv;
          } else {
            $oob();
          }
          const _p$2 = z - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | _p$2 << 7 | x);
        }
      }
      continue;
    } else {
      break;
    }
  }
  let _tmp$3 = y0;
  let _tmp$4 = y0 <= y1;
  while (true) {
    const y = _tmp$3;
    const _more = _tmp$4;
    if (_more) {
      const ly = y - y0 | 0;
      let _tmp$5 = z0;
      let _tmp$6 = z0 <= z1;
      while (true) {
        const z = _tmp$5;
        const _more$2 = _tmp$6;
        if (_more$2) {
          const lz = z - z0 | 0;
          let _tmp$7 = x0;
          let _tmp$8 = x0 <= x1;
          while (true) {
            const x = _tmp$7;
            const _more$3 = _tmp$8;
            if (_more$3) {
              const lx = x - x0 | 0;
              const _tmp$9 = self.block_light;
              const _tmp$10 = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + x | 0;
              const _tmp$11 = _tmp$10 >>> 0 < _tmp$9.length ? _tmp$9[_tmp$10] : $oob();
              const _tmp$12 = (Math.imul((Math.imul(ly, sz) | 0) + lz | 0, sx) | 0) + lx | 0;
              if (_tmp$11 !== (_tmp$12 >>> 0 < old_light.length ? old_light[_tmp$12] : $oob())) {
                _M0MP49hoskinson11selunecraft3src5world5World25mark__light__dirty__voxel(self, x, z);
              }
              _tmp$7 = x + 1 | 0;
              _tmp$8 = x < x1;
              continue;
            } else {
              break;
            }
          }
          _tmp$5 = z + 1 | 0;
          _tmp$6 = z < z1;
          continue;
        } else {
          break;
        }
      }
      _tmp$3 = y + 1 | 0;
      _tmp$4 = y < y1;
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, x, y, z, id) {
  if (x < 0 || (x >= 112 || (y < 0 || (y >= 48 || (z < 0 || z >= 112))))) {
    return undefined;
  }
  const cx = x / 16 | 0;
  const cz = z / 16 | 0;
  const lx = x % 16 | 0;
  const lz = z % 16 | 0;
  const _bind = self.chunks;
  const _bind$2 = (Math.imul(cz, 7) | 0) + cx | 0;
  if (_bind$2 < 0 || _bind$2 >= _bind.len) {
    $panic();
  }
  const ch = _bind.buf[_bind$2];
  const _tmp = ch.blocks;
  const _tmp$2 = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  if (_tmp$2 >>> 0 < _tmp.length) {
    _tmp[_tmp$2] = id & 255;
  } else {
    $oob();
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World10set__block(self, x, y, z, id) {
  if (x < 0 || (x >= 112 || (y < 0 || (y >= 48 || (z < 0 || (z >= 112 || (id < 0 || id > 12))))))) {
    return false;
  }
  const cx = x / 16 | 0;
  const cz = z / 16 | 0;
  const lx = x % 16 | 0;
  const lz = z % 16 | 0;
  const idx = (Math.imul(cz, 7) | 0) + cx | 0;
  const lidx = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  const _bind = self.chunks;
  if (idx < 0 || idx >= _bind.len) {
    $panic();
  }
  const _tmp = _bind.buf[idx].blocks;
  const old_id = lidx >>> 0 < _tmp.length ? _tmp[lidx] : $oob();
  const _bind$2 = self.chunks;
  if (idx < 0 || idx >= _bind$2.len) {
    $panic();
  }
  const _tmp$2 = _bind$2.buf[idx].blocks;
  if (lidx >>> 0 < _tmp$2.length) {
    _tmp$2[lidx] = id & 255;
  } else {
    $oob();
  }
  _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx, cz);
  if (lx === 0 && cx > 0) {
    _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx - 1 | 0, cz);
  }
  if (lx === 15 && (cx + 1 | 0) < 7) {
    _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx + 1 | 0, cz);
  }
  if (lz === 0 && cz > 0) {
    _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx, cz - 1 | 0);
  }
  if (lz === 15 && (cz + 1 | 0) < 7) {
    _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx, cz + 1 | 0);
  }
  _M0MP49hoskinson11selunecraft3src5world5World30recompute__block__light__local(self, x, y, z, old_id, id);
  return true;
}
function _M0MP49hoskinson11selunecraft3src5world5World13spawn__height(self, x, z) {
  const clamped_x = x < 0 ? 0 : x >= 112 ? 111 : x;
  const clamped_z = z < 0 ? 0 : z >= 112 ? 111 : z;
  let y = 47;
  while (true) {
    if (y < 0) {
      break;
    }
    const _p = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, clamped_x, y, clamped_z);
    if (_p > 0 && _p !== 5) {
      return y + 1 | 0;
    }
    y = y - 1 | 0;
    continue;
  }
  return 15;
}
function _M0MP49hoskinson11selunecraft3src5world5World17pop__dirty__chunk(self) {
  const _bind = _M0MPC15array5Array3popGiE(self.dirty_list);
  if (_bind === undefined) {
    return -1;
  } else {
    const _Some = _bind;
    const _idx = _Some;
    const _bind$2 = self.chunks;
    if (_idx < 0 || _idx >= _bind$2.len) {
      $panic();
    }
    _bind$2.buf[_idx].dirty = false;
    return _idx;
  }
}
function _M0FP49hoskinson11selunecraft3src5world10splitmix64(x0) {
  let z = BigInt.asUintN(64, x0 + 11400714819323198485n);
  z = BigInt.asUintN(64, BigInt.asUintN(64, z ^ BigInt.asUintN(64, BigInt.asUintN(64, z) >> BigInt(30 & 63))) * 13787848793156543929n);
  z = BigInt.asUintN(64, BigInt.asUintN(64, z ^ BigInt.asUintN(64, BigInt.asUintN(64, z) >> BigInt(27 & 63))) * 10723151780598845931n);
  return BigInt.asUintN(64, z ^ BigInt.asUintN(64, BigInt.asUintN(64, z) >> BigInt(31 & 63)));
}
function _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(seed, x, z) {
  const h1 = _M0FP49hoskinson11selunecraft3src5world10splitmix64(BigInt.asUintN(64, seed ^ BigInt.asUintN(64, BigInt.asUintN(64, BigInt(x)) * 15111065706836454659n)));
  return _M0FP49hoskinson11selunecraft3src5world10splitmix64(BigInt.asUintN(64, h1 ^ BigInt.asUintN(64, BigInt.asUintN(64, BigInt(z)) * 10723151780598845931n)));
}
function _M0FP49hoskinson11selunecraft3src5world12lake__center(seed) {
  const h1 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(BigInt.asUintN(64, seed ^ 5494755781691786574n), 1, 2);
  const h2 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(BigInt.asUintN(64, seed ^ 6000286007810154316n), 3, 4);
  const h3 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(BigInt.asUintN(64, seed ^ 5570758462105734988n), 5, 6);
  const side = BigInt.asUintN(64, BigInt.asUintN(64, h1 & 1n)) === BigInt.asUintN(64, 0n) ? -1 : 1;
  const dx = side * (17 + $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, h2) >> BigInt(11 & 63)))) / 9007199254740992 * 9);
  const dz = ($f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, h3) >> BigInt(11 & 63)))) / 9007199254740992 - 0.5) * 24;
  return { _0: 56 + dx, _1: 61 + dz };
}
function _M0FP49hoskinson11selunecraft3src5world4fade(t) {
  return t * t * t * (t * (t * 6 - 15) + 10);
}
function _M0FP49hoskinson11selunecraft3src5world11fast__floor(x) {
  const i = _M0MPC16double6Double7to__int(x);
  return x < i + 0 ? i - 1 | 0 : i;
}
function _M0FP49hoskinson11selunecraft3src5world16value__noise__2d(seed, x, z) {
  const xi = _M0FP49hoskinson11selunecraft3src5world11fast__floor(x);
  const zi = _M0FP49hoskinson11selunecraft3src5world11fast__floor(z);
  const xf = x - (xi + 0);
  const zf = z - (zi + 0);
  const u = _M0FP49hoskinson11selunecraft3src5world4fade(xf);
  const v = _M0FP49hoskinson11selunecraft3src5world4fade(zf);
  const _p = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(seed, xi, zi);
  const n00 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$2 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(seed, xi + 1 | 0, zi);
  const n10 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$2) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$3 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(seed, xi, zi + 1 | 0);
  const n01 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$3) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$4 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(seed, xi + 1 | 0, zi + 1 | 0);
  const n11 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$4) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$5 = n00 + (n10 - n00) * u;
  const _p$6 = n01 + (n11 - n01) * u;
  return _p$5 + (_p$6 - _p$5) * v;
}
function _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(seed, x, z, octaves, persistence, lacunarity) {
  let amp = 1;
  let freq = 1;
  let total = 0;
  let norm = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < octaves) {
      const oct_seed = BigInt.asUintN(64, seed ^ BigInt.asUintN(64, BigInt.asUintN(64, BigInt(i)) * 5871781006564002453n));
      total = total + _M0FP49hoskinson11selunecraft3src5world16value__noise__2d(oct_seed, x * freq, z * freq) * amp;
      norm = norm + amp;
      amp = amp * persistence;
      freq = freq * lacunarity;
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return norm === 0 ? 0 : total / norm;
}
function _M0FP49hoskinson11selunecraft3src5world23ridged__fbm__2d_2einner(seed, x, z, octaves, persistence, lacunarity) {
  let amp = 1;
  let freq = 1;
  let total = 0;
  let norm = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < octaves) {
      const oct_seed = BigInt.asUintN(64, seed ^ BigInt.asUintN(64, BigInt.asUintN(64, BigInt(i)) * 11562461410679940143n));
      const v = _M0FP49hoskinson11selunecraft3src5world16value__noise__2d(oct_seed, x * freq, z * freq);
      const ridge = 1 - Math.abs(v * 2 - 1);
      total = total + ridge * ridge * amp;
      norm = norm + amp;
      amp = amp * persistence;
      freq = freq * lacunarity;
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return norm === 0 ? 0 : total / norm;
}
function _M0FP49hoskinson11selunecraft3src5world15terrain__height(seed, x, z, lake_cx, lake_cz) {
  const fx = x + 0;
  const fz = z + 0;
  const macro_n = _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(seed, fx * 0.02, fz * 0.02, 4, 0.52, 2);
  const ridge_n = _M0FP49hoskinson11selunecraft3src5world23ridged__fbm__2d_2einner(BigInt.asUintN(64, seed ^ 5929345457307202116n), fx * 0.024, fz * 0.024, 3, 0.52, 2);
  const detail_n = _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(BigInt.asUintN(64, seed ^ 11936128518282651045n), fx * 0.075, fz * 0.075, 2, 0.45, 2);
  const lake_dx = fx - lake_cx;
  const lake_dz = fz - lake_cz;
  const lake_dist_sq = lake_dx * lake_dx + lake_dz * lake_dz;
  let lake_dip;
  if (lake_dist_sq < 256) {
    const t = 1 - lake_dist_sq / 256;
    lake_dip = t * t * 10.5;
  } else {
    lake_dip = 0;
  }
  const edge_dx = (fx - 56) / 56;
  const edge_dz = (fz - 56) / 56;
  const edge_boost = (edge_dx * edge_dx + edge_dz * edge_dz) * 5;
  let h = 7 + macro_n * 16.5 + ridge_n * (13 + edge_boost) + (detail_n - 0.5) * 4 - lake_dip;
  const sp_dx = fx - 56;
  const sp_dz = fz - 59;
  const sp_dist_sq = sp_dx * sp_dx + sp_dz * sp_dz;
  if (sp_dist_sq < 324) {
    const dist = Math.sqrt(sp_dist_sq);
    const blend = 1 - dist / 18;
    const smooth_b = blend * blend * (3 - 2 * blend);
    h = h * (1 - smooth_b) + 18 * smooth_b;
  }
  const hi = _M0MPC16double6Double7to__int(h);
  return hi < 4 ? 4 : hi > 38 ? 38 : hi;
}
function _M0MP49hoskinson11selunecraft3src5world10Xorshift643new(seed) {
  const s = BigInt.asUintN(64, seed) === BigInt.asUintN(64, 0n) ? 11400714819323198485n : seed;
  return new _M0TP49hoskinson11selunecraft3src5world10Xorshift64(s);
}
function _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__u64(self) {
  let x = self.state;
  x = BigInt.asUintN(64, x ^ BigInt.asUintN(64, x << BigInt(13 & 63)));
  x = BigInt.asUintN(64, x ^ BigInt.asUintN(64, BigInt.asUintN(64, x) >> BigInt(7 & 63)));
  x = BigInt.asUintN(64, x ^ BigInt.asUintN(64, x << BigInt(17 & 63)));
  self.state = x;
  return x;
}
function _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self, bound) {
  if (bound <= 0) {
    return 0;
  }
  const _tmp = BigInt.asUintN(64, BigInt(bound));
  if (_tmp === 0n) {
    $panic();
  }
  return Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__u64(self)) % BigInt.asUintN(64, _tmp)))) | 0;
}
function _M0MP49hoskinson11selunecraft3src5world5World21carve__surface__caves(self, heights, lake_cx, lake_cz) {
  const rng = _M0MP49hoskinson11selunecraft3src5world10Xorshift643new(BigInt.asUintN(64, self.seed ^ 14194783083218993154n));
  let sectors_buf = [{ _0: (22 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 7) | 0) - 3 | 0, _1: (22 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 7) | 0) - 3 | 0 }, { _0: (88 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 7) | 0) - 3 | 0, _1: (22 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 7) | 0) - 3 | 0 }, { _0: (22 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 7) | 0) - 3 | 0, _1: (88 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 7) | 0) - 3 | 0 }, { _0: (88 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 7) | 0) - 3 | 0, _1: (88 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 7) | 0) - 3 | 0 }];
  let sectors_len = 4;
  let skip_idx = 0;
  let min_lake_d2 = 1e+18;
  const _bind = sectors_len;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
      if (i < 0 || i >= sectors_len) {
        $panic();
      }
      const _bind$2 = sectors_buf[i];
      const _sx = _bind$2._0;
      const _sz = _bind$2._1;
      const ddx = _sx + 0 - lake_cx;
      const ddz = _sz + 0 - lake_cz;
      const d2 = ddx * ddx + ddz * ddz;
      if (d2 < min_lake_d2) {
        min_lake_d2 = d2;
        skip_idx = i;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$2 = sectors_len;
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < _bind$2) {
      _L: {
        if (i === skip_idx) {
          break _L;
        }
        if (i < 0 || i >= sectors_len) {
          $panic();
        }
        const _bind$3 = sectors_buf[i];
        const _sx = _bind$3._0;
        const _sz = _bind$3._1;
        let peak_x = _sx;
        let peak_z = _sz;
        let peak_h = 0;
        let _tmp$3 = -10;
        let _tmp$4 = true;
        while (true) {
          const dz = _tmp$3;
          const _more = _tmp$4;
          if (_more) {
            _L$2: {
              const wz = _sz + dz | 0;
              if (wz < 14 || wz >= 98) {
                break _L$2;
              }
              let _tmp$5 = -10;
              let _tmp$6 = true;
              while (true) {
                const dx = _tmp$5;
                const _more$2 = _tmp$6;
                if (_more$2) {
                  _L$3: {
                    const wx = _sx + dx | 0;
                    if (wx < 14 || wx >= 98) {
                      break _L$3;
                    }
                    const _tmp$7 = (Math.imul(wz, 112) | 0) + wx | 0;
                    const h = _tmp$7 >>> 0 < heights.length ? heights[_tmp$7] : $oob();
                    if (h > peak_h) {
                      peak_h = h;
                      peak_x = wx;
                      peak_z = wz;
                    }
                    break _L$3;
                  }
                  _tmp$5 = dx + 1 | 0;
                  _tmp$6 = dx < 10;
                  continue;
                } else {
                  break;
                }
              }
              break _L$2;
            }
            _tmp$3 = dz + 1 | 0;
            _tmp$4 = dz < 10;
            continue;
          } else {
            break;
          }
        }
        const vx0 = (peak_x - 56 | 0) + 0;
        const vz0 = (peak_z - 56 | 0) + 0;
        const vlen = Math.sqrt(vx0 * vx0 + vz0 * vz0);
        const dir_x = vlen > 0.001 ? vx0 / vlen : 1;
        const dir_z = vlen > 0.001 ? vz0 / vlen : 0;
        const mx0 = _M0MPC16double6Double7to__int(peak_x + 0 - dir_x * 6);
        const mz0 = _M0MPC16double6Double7to__int(peak_z + 0 - dir_z * 6);
        const mx = mx0 < 10 ? 10 : mx0 > 101 ? 101 : mx0;
        const mz = mz0 < 10 ? 10 : mz0 > 101 ? 101 : mz0;
        const _tmp$5 = (Math.imul(mz, 112) | 0) + mx | 0;
        const mh0 = _tmp$5 >>> 0 < heights.length ? heights[_tmp$5] : $oob();
        const mh = mh0 < 16 ? 16 : mh0;
        const perp_x = -dir_z;
        const sway_sign = (i % 2 | 0) === 0 ? 1 : -1;
        let deep_x = mx;
        let deep_y = 6;
        let deep_z = mz;
        let _tmp$6 = 0;
        while (true) {
          const s = _tmp$6;
          if (s < 24) {
            const t = s + 0;
            const wave = (((s % 8 | 0) - 4 | 0) + 0) * 0.25 * sway_sign;
            const cx = mx + 0 + dir_x * (t * 0.85) + perp_x * wave;
            const cz = mz + 0 + dir_z * (t * 0.85) + dir_x * wave;
            const cy_raw = mh + 0 - 0.5 - t * 0.48;
            const cy = cy_raw < 4.5 ? 4.5 : cy_raw;
            const rad = s < 4 ? 2.25 : s >= 17 ? 2.7 : 2.05;
            const r2 = rad * rad;
            const icx = _M0MPC16double6Double7to__int(cx);
            const icy = _M0MPC16double6Double7to__int(cy);
            const icz = _M0MPC16double6Double7to__int(cz);
            if (s === 20) {
              deep_x = icx;
              deep_y = (icy - 2 | 0) < 2 ? 2 : icy - 2 | 0;
              deep_z = icz;
            }
            const max_dy = s < 3 ? 4 : 2;
            let _tmp$7 = -2;
            let _tmp$8 = -2 <= max_dy;
            while (true) {
              const dy = _tmp$7;
              const _more = _tmp$8;
              if (_more) {
                _L$2: {
                  const by = icy + dy | 0;
                  if (by < 2 || by >= 46) {
                    break _L$2;
                  }
                  let _tmp$9 = -3;
                  let _tmp$10 = true;
                  while (true) {
                    const dz = _tmp$9;
                    const _more$2 = _tmp$10;
                    if (_more$2) {
                      _L$3: {
                        const bz = icz + dz | 0;
                        if (bz < 2 || bz >= 110) {
                          break _L$3;
                        }
                        let _tmp$11 = -3;
                        let _tmp$12 = true;
                        while (true) {
                          const dx = _tmp$11;
                          const _more$3 = _tmp$12;
                          if (_more$3) {
                            _L$4: {
                              const bx = icx + dx | 0;
                              if (bx < 2 || bx >= 110) {
                                break _L$4;
                              }
                              const dxs = bx - 56 | 0;
                              const dzs = bz - 59 | 0;
                              if (((Math.imul(dxs, dxs) | 0) + (Math.imul(dzs, dzs) | 0) | 0) < 225) {
                                break _L$4;
                              }
                              const dxf = dx + 0;
                              const dyf = dy + 0;
                              const dzf = dz + 0;
                              const open_mouth = s < 3 && (dxf * dxf + dzf * dzf <= 3.6 && dy >= -1);
                              const inside_sphere = dxf * dxf + dzf * dzf + dyf * dyf * 1.25 <= r2;
                              if (!open_mouth && !inside_sphere) {
                                break _L$4;
                              }
                              const cur = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, bx, by, bz);
                              const above = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, bx, by + 1 | 0, bz);
                              if (cur === 5 || above === 5) {
                                break _L$4;
                              }
                              _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, bx, by, bz, 0);
                              break _L$4;
                            }
                            _tmp$11 = dx + 1 | 0;
                            _tmp$12 = dx < 3;
                            continue;
                          } else {
                            break;
                          }
                        }
                        break _L$3;
                      }
                      _tmp$9 = dz + 1 | 0;
                      _tmp$10 = dz < 3;
                      continue;
                    } else {
                      break;
                    }
                  }
                  break _L$2;
                }
                _tmp$7 = dy + 1 | 0;
                _tmp$8 = dy < max_dy;
                continue;
              } else {
                break;
              }
            }
            _tmp$6 = s + 1 | 0;
            continue;
          } else {
            break;
          }
        }
        if (deep_x >= 3 && (deep_x < 109 && (deep_z >= 3 && (deep_z < 109 && (deep_y >= 2 && (deep_y < 45 && _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, deep_x, deep_y, deep_z) === 0)))))) {
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, deep_x, deep_y - 1 | 0, deep_z, 3);
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, deep_x, deep_y, deep_z, 11);
        }
        break _L;
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World11place__tree(self, x, ground_y, z, trunk_h) {
  if (x < 3 || (x >= 109 || (z < 3 || z >= 109))) {
    return undefined;
  }
  if (((ground_y + trunk_h | 0) + 3 | 0) >= 48) {
    return undefined;
  }
  let _tmp = 1;
  let _tmp$2 = 1 <= trunk_h;
  while (true) {
    const dy = _tmp;
    const _more = _tmp$2;
    if (_more) {
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, x, ground_y + dy | 0, z, 6);
      _tmp = dy + 1 | 0;
      _tmp$2 = dy < trunk_h;
      continue;
    } else {
      break;
    }
  }
  const top = ground_y + trunk_h | 0;
  let _tmp$3 = -1;
  let _tmp$4 = true;
  while (true) {
    const dy = _tmp$3;
    const _more = _tmp$4;
    if (_more) {
      const radius = dy === 2 ? 1 : 2;
      const _bind = -radius | 0;
      let _tmp$5 = _bind;
      let _tmp$6 = _bind <= radius;
      while (true) {
        const dx = _tmp$5;
        const _more$2 = _tmp$6;
        if (_more$2) {
          const _bind$2 = -radius | 0;
          let _tmp$7 = _bind$2;
          let _tmp$8 = _bind$2 <= radius;
          while (true) {
            const dz = _tmp$7;
            const _more$3 = _tmp$8;
            if (_more$3) {
              _L: {
                if (dy === 2 && (dx !== 0 && dz !== 0)) {
                  break _L;
                }
                if (dy !== 2 && ((dx === radius || dx === (-radius | 0)) && (dz === radius || dz === (-radius | 0)))) {
                  break _L;
                }
                const bx = x + dx | 0;
                const by = top + dy | 0;
                const bz = z + dz | 0;
                if (_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, bx, by, bz) === 0) {
                  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, bx, by, bz, 7);
                }
                break _L;
              }
              _tmp$7 = dz + 1 | 0;
              _tmp$8 = dz < radius;
              continue;
            } else {
              break;
            }
          }
          _tmp$5 = dx + 1 | 0;
          _tmp$6 = dx < radius;
          continue;
        } else {
          break;
        }
      }
      _tmp$3 = dy + 1 | 0;
      _tmp$4 = dy < 2;
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrine(self, heights) {
  const base_y = (7560 >>> 0 < heights.length ? heights[7560] : $oob()) + 1 | 0;
  if ((base_y + 11 | 0) >= 48) {
    return undefined;
  }
  let _tmp = -4;
  let _tmp$2 = true;
  while (true) {
    const dx = _tmp;
    const _more = _tmp$2;
    if (_more) {
      let _tmp$3 = -4;
      let _tmp$4 = true;
      while (true) {
        const dz = _tmp$3;
        const _more$2 = _tmp$4;
        if (_more$2) {
          _L: {
            const wx = 56 + dx | 0;
            const wz = 67 + dz | 0;
            const is_corner = (dx === -4 || dx === 4) && (dz === -4 || dz === 4);
            if (is_corner) {
              break _L;
            }
            const _tmp$5 = (Math.imul(wz, 112) | 0) + wx | 0;
            const th = _tmp$5 >>> 0 < heights.length ? heights[_tmp$5] : $oob();
            const start_y = th < (base_y - 4 | 0) ? th : base_y - 4 | 0;
            let _tmp$6 = start_y;
            let _tmp$7 = start_y <= base_y;
            while (true) {
              const y = _tmp$6;
              const _more$3 = _tmp$7;
              if (_more$3) {
                if (y > 0) {
                  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, wx, y, wz, 8);
                }
                _tmp$6 = y + 1 | 0;
                _tmp$7 = y < base_y;
                continue;
              } else {
                break;
              }
            }
            const _bind = base_y + 1 | 0;
            const _bind$2 = base_y + 10 | 0;
            let _tmp$8 = _bind;
            let _tmp$9 = _bind <= _bind$2;
            while (true) {
              const y = _tmp$8;
              const _more$3 = _tmp$9;
              if (_more$3) {
                _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, wx, y, wz, 0);
                _tmp$8 = y + 1 | 0;
                _tmp$9 = y < _bind$2;
                continue;
              } else {
                break;
              }
            }
            break _L;
          }
          _tmp$3 = dz + 1 | 0;
          _tmp$4 = dz < 4;
          continue;
        } else {
          break;
        }
      }
      _tmp = dx + 1 | 0;
      _tmp$2 = dx < 4;
      continue;
    } else {
      break;
    }
  }
  let _tmp$3 = -2;
  let _tmp$4 = true;
  while (true) {
    const dx = _tmp$3;
    const _more = _tmp$4;
    if (_more) {
      let _tmp$5 = -2;
      let _tmp$6 = true;
      while (true) {
        const dz = _tmp$5;
        const _more$2 = _tmp$6;
        if (_more$2) {
          const abs_dx = dx < 0 ? -dx | 0 : dx;
          const abs_dz = dz < 0 ? -dz | 0 : dz;
          if ((abs_dx === 2 || abs_dz === 2) && !(abs_dx === 2 && abs_dz === 2)) {
            _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56 + dx | 0, base_y, 67 + dz | 0, 5);
          }
          _tmp$5 = dz + 1 | 0;
          _tmp$6 = dz < 2;
          continue;
        } else {
          break;
        }
      }
      _tmp$3 = dx + 1 | 0;
      _tmp$4 = dx < 2;
      continue;
    } else {
      break;
    }
  }
  let pillar_offsets_buf = [_M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS682, _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS683, _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS684, _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS685];
  let pillar_offsets_len = 4;
  const _bind = pillar_offsets_len;
  const _bind$2 = pillar_offsets_buf;
  let _tmp$5 = 0;
  while (true) {
    const _ = _tmp$5;
    if (_ < _bind) {
      const pos = _bind$2[_];
      const _px = pos._0;
      const _pz = pos._1;
      let _tmp$6 = 1;
      let _tmp$7 = true;
      while (true) {
        const dy = _tmp$6;
        const _more = _tmp$7;
        if (_more) {
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56 + _px | 0, base_y + dy | 0, 67 + _pz | 0, 8);
          _tmp$6 = dy + 1 | 0;
          _tmp$7 = dy < 5;
          continue;
        } else {
          break;
        }
      }
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56 + _px | 0, base_y + 6 | 0, 67 + _pz | 0, 10);
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56 + _px | 0, base_y + 7 | 0, 67 + _pz | 0, 8);
      _tmp$5 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$6 = -3;
  let _tmp$7 = true;
  while (true) {
    const dx = _tmp$6;
    const _more = _tmp$7;
    if (_more) {
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56 + dx | 0, base_y + 6 | 0, 64, 8);
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56 + dx | 0, base_y + 6 | 0, 70, 8);
      _tmp$6 = dx + 1 | 0;
      _tmp$7 = dx < 3;
      continue;
    } else {
      break;
    }
  }
  let _tmp$8 = -3;
  let _tmp$9 = true;
  while (true) {
    const dz = _tmp$8;
    const _more = _tmp$9;
    if (_more) {
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 53, base_y + 6 | 0, 67 + dz | 0, 8);
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 59, base_y + 6 | 0, 67 + dz | 0, 8);
      _tmp$8 = dz + 1 | 0;
      _tmp$9 = dz < 3;
      continue;
    } else {
      break;
    }
  }
  let _tmp$10 = -2;
  let _tmp$11 = true;
  while (true) {
    const dx = _tmp$10;
    const _more = _tmp$11;
    if (_more) {
      let _tmp$12 = -2;
      let _tmp$13 = true;
      while (true) {
        const dz = _tmp$12;
        const _more$2 = _tmp$13;
        if (_more$2) {
          const abs_dx = dx < 0 ? -dx | 0 : dx;
          const abs_dz = dz < 0 ? -dz | 0 : dz;
          if (abs_dx === 2 || abs_dz === 2) {
            _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56 + dx | 0, base_y + 7 | 0, 67 + dz | 0, 9);
          }
          _tmp$12 = dz + 1 | 0;
          _tmp$13 = dz < 2;
          continue;
        } else {
          break;
        }
      }
      _tmp$10 = dx + 1 | 0;
      _tmp$11 = dx < 2;
      continue;
    } else {
      break;
    }
  }
  const _bind$3 = pillar_offsets_len;
  const _bind$4 = pillar_offsets_buf;
  let _tmp$12 = 0;
  while (true) {
    const _ = _tmp$12;
    if (_ < _bind$3) {
      const pos = _bind$4[_];
      const _px = pos._0;
      const _pz = pos._1;
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56 + _px | 0, base_y + 6 | 0, 67 + _pz | 0, 10);
      _tmp$12 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, base_y + 1 | 0, 67, 8);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 55, base_y + 1 | 0, 67, 8);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 57, base_y + 1 | 0, 67, 8);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, base_y + 1 | 0, 66, 8);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, base_y + 1 | 0, 68, 8);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, base_y + 2 | 0, 67, 11);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, base_y + 3 | 0, 67, 11);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, base_y + 4 | 0, 67, 10);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 54, base_y + 1 | 0, 63, 11);
  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 58, base_y + 1 | 0, 63, 11);
  let _tmp$13 = 58;
  let _tmp$14 = true;
  while (true) {
    const wz = _tmp$13;
    const _more = _tmp$14;
    if (_more) {
      const _tmp$15 = (Math.imul(wz, 112) | 0) + 56 | 0;
      const ty = _tmp$15 >>> 0 < heights.length ? heights[_tmp$15] : $oob();
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, ty, wz, 8);
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 55, ty, wz, 8);
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 57, ty, wz, 8);
      let _tmp$16 = 1;
      let _tmp$17 = true;
      while (true) {
        const dy = _tmp$16;
        const _more$2 = _tmp$17;
        if (_more$2) {
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, ty + dy | 0, wz, 0);
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 55, ty + dy | 0, wz, 0);
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 57, ty + dy | 0, wz, 0);
          _tmp$16 = dy + 1 | 0;
          _tmp$17 = dy < 4;
          continue;
        } else {
          break;
        }
      }
      _tmp$13 = wz + 1 | 0;
      _tmp$14 = wz < 62;
      continue;
    } else {
      break;
    }
  }
  const by = 5432 >>> 0 < heights.length ? heights[5432] : $oob();
  if ((by + 6 | 0) < 48 && by >= 14) {
    _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, by + 1 | 0, 48, 8);
    _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, by + 2 | 0, 48, 8);
    _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, by + 3 | 0, 48, 11);
    _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, 56, by + 4 | 0, 48, 10);
    return;
  } else {
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, x, y, z) {
  const h1 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(seed, x, z);
  return _M0FP49hoskinson11selunecraft3src5world10splitmix64(BigInt.asUintN(64, h1 ^ BigInt.asUintN(64, BigInt.asUintN(64, BigInt(y)) * 13787848793156543929n)));
}
function _M0FP49hoskinson11selunecraft3src5world16value__noise__3d(seed, x, y, z) {
  const xi = _M0FP49hoskinson11selunecraft3src5world11fast__floor(x);
  const yi = _M0FP49hoskinson11selunecraft3src5world11fast__floor(y);
  const zi = _M0FP49hoskinson11selunecraft3src5world11fast__floor(z);
  const xf = x - (xi + 0);
  const yf = y - (yi + 0);
  const zf = z - (zi + 0);
  const u = _M0FP49hoskinson11selunecraft3src5world4fade(xf);
  const v = _M0FP49hoskinson11selunecraft3src5world4fade(yf);
  const w = _M0FP49hoskinson11selunecraft3src5world4fade(zf);
  const _p = _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, xi, yi, zi);
  const c000 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$2 = _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, xi + 1 | 0, yi, zi);
  const c100 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$2) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$3 = _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, xi, yi + 1 | 0, zi);
  const c010 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$3) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$4 = _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, xi + 1 | 0, yi + 1 | 0, zi);
  const c110 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$4) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$5 = _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, xi, yi, zi + 1 | 0);
  const c001 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$5) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$6 = _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, xi + 1 | 0, yi, zi + 1 | 0);
  const c101 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$6) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$7 = _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, xi, yi + 1 | 0, zi + 1 | 0);
  const c011 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$7) >> BigInt(11 & 63)))) / 9007199254740992;
  const _p$8 = _M0FP49hoskinson11selunecraft3src5world11hash3d__u64(seed, xi + 1 | 0, yi + 1 | 0, zi + 1 | 0);
  const c111 = $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, _p$8) >> BigInt(11 & 63)))) / 9007199254740992;
  const x00 = c000 + (c100 - c000) * u;
  const x10 = c010 + (c110 - c010) * u;
  const x01 = c001 + (c101 - c001) * u;
  const x11 = c011 + (c111 - c011) * u;
  const _p$9 = x00 + (x10 - x00) * v;
  const _p$10 = x01 + (x11 - x01) * v;
  return _p$9 + (_p$10 - _p$9) * w;
}
function _M0FP49hoskinson11selunecraft3src5world7fbm__3d(seed, x, y, z, octaves) {
  let amp = 1;
  let freq = 1;
  let total = 0;
  let norm = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < octaves) {
      const oct_seed = BigInt.asUintN(64, seed ^ BigInt.asUintN(64, BigInt.asUintN(64, BigInt(i)) * 11400714819323198485n));
      total = total + _M0FP49hoskinson11selunecraft3src5world16value__noise__3d(oct_seed, x * freq, y * freq, z * freq) * amp;
      norm = norm + amp;
      amp = amp * 0.5;
      freq = freq * 2;
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return norm === 0 ? 0 : total / norm;
}
function _M0MP49hoskinson11selunecraft3src5world5World8generate(seed) {
  const chunks = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src5world5ChunkE([], 0);
  let _tmp = 0;
  while (true) {
    const cz = _tmp;
    if (cz < 7) {
      let _tmp$2 = 0;
      while (true) {
        const cx = _tmp$2;
        if (cx < 7) {
          _M0MPC15array5Array4pushGUiiEE(chunks, new _M0TP49hoskinson11selunecraft3src5world5Chunk(cx, cz, $makebytes(12288, 0), true));
          _tmp$2 = cx + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = cz + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const world = new _M0TP49hoskinson11selunecraft3src5world5World(seed, chunks, new _M0TPB5ArrayGiE([], 0), $make_array_len_and_init(602112, 0));
  const _bind = _M0FP49hoskinson11selunecraft3src5world12lake__center(seed);
  const _lake_cx = _bind._0;
  const _lake_cz = _bind._1;
  const heights = $make_array_len_and_init(12544, 16);
  let _tmp$2 = 0;
  while (true) {
    const z = _tmp$2;
    if (z < 112) {
      let _tmp$3 = 0;
      while (true) {
        const x = _tmp$3;
        if (x < 112) {
          const _tmp$4 = (Math.imul(z, 112) | 0) + x | 0;
          if (_tmp$4 >>> 0 < heights.length) {
            heights[_tmp$4] = _M0FP49hoskinson11selunecraft3src5world15terrain__height(seed, x, z, _lake_cx, _lake_cz);
          } else {
            $oob();
          }
          _tmp$3 = x + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$2 = z + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const cave_seed = BigInt.asUintN(64, seed ^ 14627333965257922168n);
  let _tmp$3 = 0;
  while (true) {
    const z = _tmp$3;
    if (z < 112) {
      let _tmp$4 = 0;
      while (true) {
        const x = _tmp$4;
        if (x < 112) {
          const _tmp$5 = (Math.imul(z, 112) | 0) + x | 0;
          const h = _tmp$5 >>> 0 < heights.length ? heights[_tmp$5] : $oob();
          const dx_sp = x - 56 | 0;
          const dz_sp = z - 59 | 0;
          const near_landmark = ((Math.imul(dx_sp, dx_sp) | 0) + (Math.imul(dz_sp, dz_sp) | 0) | 0) < 169;
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(world, x, 0, z, 12);
          let _tmp$6 = 1;
          let _tmp$7 = 1 <= h;
          while (true) {
            const y = _tmp$6;
            const _more = _tmp$7;
            if (_more) {
              let block = y === h ? (h <= 15 ? 4 : 1) : y >= (h - 3 | 0) ? (h <= 15 ? 4 : 2) : 3;
              if (!near_landmark && (y >= 2 && (y <= (h - 4 | 0) && y <= 18))) {
                const cn = _M0FP49hoskinson11selunecraft3src5world7fbm__3d(cave_seed, (x + 0) * 0.085, (y + 0) * 0.11, (z + 0) * 0.085, 2);
                if (cn > 0.67) {
                  block = 0;
                }
              }
              _M0MP49hoskinson11selunecraft3src5world5World8set__raw(world, x, y, z, block);
              _tmp$6 = y + 1 | 0;
              _tmp$7 = y < h;
              continue;
            } else {
              break;
            }
          }
          if (h < 14) {
            const _bind$2 = h + 1 | 0;
            let _tmp$8 = _bind$2;
            let _tmp$9 = _bind$2 <= 14;
            while (true) {
              const y = _tmp$8;
              const _more = _tmp$9;
              if (_more) {
                _M0MP49hoskinson11selunecraft3src5world5World8set__raw(world, x, y, z, 5);
                _tmp$8 = y + 1 | 0;
                _tmp$9 = y < 14;
                continue;
              } else {
                break;
              }
            }
          }
          _tmp$4 = x + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$3 = z + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0MP49hoskinson11selunecraft3src5world5World21carve__surface__caves(world, heights, _lake_cx, _lake_cz);
  _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrine(world, heights);
  const rng = _M0MP49hoskinson11selunecraft3src5world10Xorshift643new(BigInt.asUintN(64, seed ^ 1393753992385309920n));
  const forest_seed = BigInt.asUintN(64, seed ^ 17365413631090491393n);
  const occ = $make_array_len_and_init(841, -1);
  const tree_xs = new _M0TPB5ArrayGiE([], 0);
  const tree_zs = new _M0TPB5ArrayGiE([], 0);
  let _tmp$4 = 0;
  while (true) {
    const _attempt = _tmp$4;
    if (_attempt < 720) {
      _L: {
        const tx = 4 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 104) | 0;
        const tz = 4 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 104) | 0;
        const dx_s = tx - 56 | 0;
        const dz_s = tz - 59 | 0;
        if (((Math.imul(dx_s, dx_s) | 0) + (Math.imul(dz_s, dz_s) | 0) | 0) <= 225) {
          break _L;
        }
        const _tmp$5 = (Math.imul(tz, 112) | 0) + tx | 0;
        const h = _tmp$5 >>> 0 < heights.length ? heights[_tmp$5] : $oob();
        if (h < 16 || h > 38) {
          break _L;
        }
        if (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, tx, h, tz) !== 1) {
          break _L;
        }
        const grove = _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(forest_seed, (tx + 0) * 0.045, (tz + 0) * 0.045, 2, 0.5, 2);
        if (grove < 0.28) {
          break _L;
        }
        const gx = tx / 4 | 0;
        const gz = tz / 4 | 0;
        let too_close = false;
        let _tmp$6 = -2;
        let _tmp$7 = true;
        while (true) {
          const dgz = _tmp$6;
          const _more = _tmp$7;
          if (_more) {
            _L$2: {
              const ngz = gz + dgz | 0;
              if (ngz < 0 || ngz >= 29) {
                break _L$2;
              }
              let _tmp$8 = -2;
              let _tmp$9 = true;
              while (true) {
                const dgx = _tmp$8;
                const _more$2 = _tmp$9;
                if (_more$2) {
                  _L$3: {
                    const ngx = gx + dgx | 0;
                    if (ngx < 0 || ngx >= 29) {
                      break _L$3;
                    }
                    const _tmp$10 = (Math.imul(ngz, 29) | 0) + ngx | 0;
                    const ti = _tmp$10 >>> 0 < occ.length ? occ[_tmp$10] : $oob();
                    if (ti >= 0) {
                      if (ti < 0 || ti >= tree_xs.len) {
                        $panic();
                      }
                      const ox = tree_xs.buf[ti] - tx | 0;
                      if (ti < 0 || ti >= tree_zs.len) {
                        $panic();
                      }
                      const oz = tree_zs.buf[ti] - tz | 0;
                      if (((Math.imul(ox, ox) | 0) + (Math.imul(oz, oz) | 0) | 0) < 36) {
                        too_close = true;
                        break;
                      }
                    }
                    break _L$3;
                  }
                  _tmp$8 = dgx + 1 | 0;
                  _tmp$9 = dgx < 2;
                  continue;
                } else {
                  break;
                }
              }
              if (too_close) {
                break;
              }
              break _L$2;
            }
            _tmp$6 = dgz + 1 | 0;
            _tmp$7 = dgz < 2;
            continue;
          } else {
            break;
          }
        }
        if (too_close) {
          break _L;
        }
        const idx = tree_xs.len;
        _M0MPC15array5Array4pushGiE(tree_xs, tx);
        _M0MPC15array5Array4pushGiE(tree_zs, tz);
        const _tmp$8 = (Math.imul(gz, 29) | 0) + gx | 0;
        if (_tmp$8 >>> 0 < occ.length) {
          occ[_tmp$8] = idx;
        } else {
          $oob();
        }
        const trunk_h = 4 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 3) | 0;
        _M0MP49hoskinson11selunecraft3src5world5World11place__tree(world, tx, h, tz, trunk_h);
        break _L;
      }
      _tmp$4 = _attempt + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0MP49hoskinson11selunecraft3src5world5World28recompute__all__block__light(world);
  const chunk_order = new _M0TPB5ArrayGUiiEE([], 0);
  let _tmp$5 = 0;
  while (true) {
    const cz = _tmp$5;
    if (cz < 7) {
      let _tmp$6 = 0;
      while (true) {
        const cx = _tmp$6;
        if (cx < 7) {
          const dx = cx - 3 | 0;
          const dz = cz - 3 | 0;
          const dist_sq = (Math.imul(dx, dx) | 0) + (Math.imul(dz, dz) | 0) | 0;
          _M0MPC15array5Array4pushGUiiEE(chunk_order, { _0: dist_sq, _1: (Math.imul(cz, 7) | 0) + cx | 0 });
          _tmp$6 = cx + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$5 = cz + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$2 = chunk_order.len;
  let _tmp$6 = 1;
  while (true) {
    const i = _tmp$6;
    if (i < _bind$2) {
      if (i < 0 || i >= chunk_order.len) {
        $panic();
      }
      const key = chunk_order.buf[i];
      let j = i;
      while (true) {
        if (j <= 0) {
          break;
        }
        const _bind$3 = j - 1 | 0;
        if (_bind$3 < 0 || _bind$3 >= chunk_order.len) {
          $panic();
        }
        const prev = chunk_order.buf[_bind$3];
        if (prev._0 < key._0 || prev._0 === key._0 && prev._1 < key._1) {
          const _bind$4 = j;
          if (_bind$4 < 0 || _bind$4 >= chunk_order.len) {
            $panic();
          }
          chunk_order.buf[_bind$4] = prev;
          j = j - 1 | 0;
        } else {
          break;
        }
        continue;
      }
      const _bind$3 = j;
      if (_bind$3 < 0 || _bind$3 >= chunk_order.len) {
        $panic();
      }
      chunk_order.buf[_bind$3] = key;
      _tmp$6 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$3 = chunk_order.len;
  const _bind$4 = chunk_order.buf;
  let _tmp$7 = 0;
  while (true) {
    const _ = _tmp$7;
    if (_ < _bind$3) {
      const item = _bind$4[_];
      _M0MPC15array5Array4pushGiE(world.dirty_list, item._1);
      _tmp$7 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return world;
}
function _M0FP49hoskinson11selunecraft3src5world11block__name(id) {
  switch (id) {
    case 0: {
      return "Air";
    }
    case 1: {
      return "Grass";
    }
    case 2: {
      return "Dirt";
    }
    case 3: {
      return "Stone";
    }
    case 4: {
      return "Sand";
    }
    case 5: {
      return "Water";
    }
    case 6: {
      return "Wood";
    }
    case 7: {
      return "Leaves";
    }
    case 8: {
      return "Marble";
    }
    case 9: {
      return "Glass";
    }
    case 10: {
      return "Lantern";
    }
    case 11: {
      return "Tears Crystal";
    }
    case 12: {
      return "Bedrock";
    }
    default: {
      return "Unknown";
    }
  }
}
function _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, x, y, z, block_id, face) {
  switch (block_id) {
    case 1: {
      return face === 0 ? 0 : face === 1 ? 2 : 1;
    }
    case 2: {
      return 2;
    }
    case 3: {
      return 3;
    }
    case 4: {
      return 4;
    }
    case 5: {
      return 5;
    }
    case 6: {
      return face === 0 || face === 1 ? 7 : 6;
    }
    case 7: {
      return 8;
    }
    case 8: {
      if (face !== 0 && face !== 1) {
        let near_emissive;
        const _p = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y + 1 | 0, z);
        if (_p === 10 || _p === 11) {
          near_emissive = true;
        } else {
          let _tmp;
          const _p$2 = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y - 1 | 0, z);
          if (_p$2 === 10 || _p$2 === 11) {
            _tmp = true;
          } else {
            let _tmp$2;
            const _p$3 = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x + 1 | 0, y, z);
            if (_p$3 === 10 || _p$3 === 11) {
              _tmp$2 = true;
            } else {
              let _tmp$3;
              const _p$4 = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x - 1 | 0, y, z);
              if (_p$4 === 10 || _p$4 === 11) {
                _tmp$3 = true;
              } else {
                let _tmp$4;
                const _p$5 = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y, z + 1 | 0);
                if (_p$5 === 10 || _p$5 === 11) {
                  _tmp$4 = true;
                } else {
                  const _p$6 = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y, z - 1 | 0);
                  _tmp$4 = _p$6 === 10 || _p$6 === 11;
                }
                _tmp$3 = _tmp$4;
              }
              _tmp$2 = _tmp$3;
            }
            _tmp = _tmp$2;
          }
          near_emissive = _tmp;
        }
        return near_emissive ? 14 : 9;
      } else {
        return 9;
      }
    }
    case 9: {
      return 10;
    }
    case 10: {
      return 11;
    }
    case 11: {
      return 12;
    }
    case 12: {
      return 13;
    }
    default: {
      return 3;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src6mesher11face__shade(face) {
  switch (face) {
    case 0: {
      return 1;
    }
    case 1: {
      return 0.55;
    }
    case 2: {
      return 0.85;
    }
    case 3: {
      return 0.85;
    }
    default: {
      return 0.75;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src6mesher10vertex__ao(side1, side2, corner) {
  if (side1 && side2) {
    return 0.45;
  } else {
    const occ = ((side1 ? 1 : 0) + (side2 ? 1 : 0) | 0) + (corner ? 1 : 0) | 0;
    const _bind = 3 - occ | 0;
    switch (_bind) {
      case 3: {
        return 1;
      }
      case 2: {
        return 0.82;
      }
      case 1: {
        return 0.65;
      }
      default: {
        return 0.45;
      }
    }
  }
}
function _M0FP49hoskinson11selunecraft3src6mesher16is__ao__occluder(world, x, y, z) {
  return _M0FP49hoskinson11selunecraft3src5world17block__is__opaque(_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y, z));
}
function _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, x, y, z, nx, ny, nz, t1x, t1y, t1z, t2x, t2y, t2z, emissive) {
  if (emissive) {
    return 1;
  }
  const fx = x + nx | 0;
  const fy = y + ny | 0;
  const fz = z + nz | 0;
  const s1 = _M0FP49hoskinson11selunecraft3src6mesher16is__ao__occluder(world, fx + t1x | 0, fy + t1y | 0, fz + t1z | 0);
  const s2 = _M0FP49hoskinson11selunecraft3src6mesher16is__ao__occluder(world, fx + t2x | 0, fy + t2y | 0, fz + t2z | 0);
  const c = _M0FP49hoskinson11selunecraft3src6mesher16is__ao__occluder(world, (fx + t1x | 0) + t2x | 0, (fy + t1y | 0) + t2y | 0, (fz + t1z | 0) + t2z | 0);
  return _M0FP49hoskinson11selunecraft3src6mesher10vertex__ao(s1, s2, c);
}
function _M0FP49hoskinson11selunecraft3src6mesher26sample__face__block__light(world, wx, ly, wz, nx, ny, nz, id, is_em) {
  if (is_em) {
    return 1;
  }
  const nb_l = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(world, wx + nx | 0, ly + ny | 0, wz + nz | 0);
  let lv;
  if (!_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id)) {
    const self_l = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(world, wx, ly, wz);
    lv = self_l > nb_l ? self_l : nb_l;
  } else {
    lv = nb_l;
  }
  return (lv + 0) / 15;
}
function _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x, y, z, u, v, tile, shade, ao, emissive, block_light) {
  _M0MPC15array5Array4pushGdE(buf, x);
  _M0MPC15array5Array4pushGdE(buf, y);
  _M0MPC15array5Array4pushGdE(buf, z);
  _M0MPC15array5Array4pushGdE(buf, u);
  _M0MPC15array5Array4pushGdE(buf, v);
  _M0MPC15array5Array4pushGdE(buf, tile);
  _M0MPC15array5Array4pushGdE(buf, shade);
  _M0MPC15array5Array4pushGdE(buf, ao);
  _M0MPC15array5Array4pushGdE(buf, emissive);
  _M0MPC15array5Array4pushGdE(buf, block_light);
}
function _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x0, y0, z0, u0, v0, ao0, x1, y1, z1, u1, v1, ao1, x2, y2, z2, u2, v2, ao2, x3, y3, z3, u3, v3, ao3, tile, shade, emissive, block_light) {
  if (ao0 + ao2 < ao1 + ao3) {
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light);
    return;
  } else {
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light);
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(block_id, nb_id) {
  return block_id === 5 ? nb_id === 0 : block_id === 9 ? nb_id !== 9 : block_id === 7 ? nb_id !== 7 && !_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(nb_id) : !_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(nb_id);
}
function _M0FP49hoskinson11selunecraft3src6mesher11mesh__chunk(world, chunk_idx) {
  if (chunk_idx < 0 || chunk_idx >= world.chunks.len) {
    return new _M0TP49hoskinson11selunecraft3src6mesher9ChunkMesh(0, 0, new _M0TPB5ArrayGdE([], 0), new _M0TPB5ArrayGdE([], 0), new _M0TPB5ArrayGdE([], 0), 0, 0);
  }
  const _bind = world.chunks;
  if (chunk_idx < 0 || chunk_idx >= _bind.len) {
    $panic();
  }
  const chunk = _bind.buf[chunk_idx];
  const cx = chunk.cx;
  const cz = chunk.cz;
  const base_x = Math.imul(cx, 16) | 0;
  const base_z = Math.imul(cz, 16) | 0;
  const solid = new _M0TPB5ArrayGdE([], 0);
  const water = new _M0TPB5ArrayGdE([], 0);
  const glass = new _M0TPB5ArrayGdE([], 0);
  let glass_quads = 0;
  let quads = 0;
  let _tmp = 0;
  while (true) {
    const ly = _tmp;
    if (ly < 48) {
      let _tmp$2 = 0;
      while (true) {
        const lz = _tmp$2;
        if (lz < 16) {
          const wz = base_z + lz | 0;
          let _tmp$3 = 0;
          while (true) {
            const lx = _tmp$3;
            if (lx < 16) {
              _L: {
                const wx = base_x + lx | 0;
                const id = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly, wz);
                if (id === 0) {
                  break _L;
                }
                const is_water = id === 5;
                const is_glass = id === 9;
                const buf = is_water ? water : is_glass ? glass : solid;
                const is_em = id === 10 || id === 11;
                const em = is_em ? 1 : 0;
                const fx = wx + 0;
                const fy = ly + 0;
                const fz = wz + 0;
                const fx1 = fx + 1;
                const fz1 = fz + 1;
                const fy1 = is_water && _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly + 1 | 0, wz) === 0 ? fy + 0.88 : fy + 1;
                const nb_top = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly + 1 | 0, wz);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_top)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 0);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(0);
                  const bl = _M0FP49hoskinson11selunecraft3src6mesher26sample__face__block__light(world, wx, ly, wz, 0, 1, 0, id, is_em);
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 1, 0, -1, 0, 0, 0, 0, 1, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 1, 0, 1, 0, 0, 0, 0, 1, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 1, 0, 1, 0, 0, 0, 0, -1, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 1, 0, -1, 0, 0, 0, 0, -1, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx, fy1, fz1, 0, 1, ao0, fx1, fy1, fz1, 1, 1, ao1, fx1, fy1, fz, 1, 0, ao2, fx, fy1, fz, 0, 0, ao3, tile, sh, em, bl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                }
                if (ly > 0) {
                  const nb_bot = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly - 1 | 0, wz);
                  if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_bot)) {
                    const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 1);
                    const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(1);
                    const bl = _M0FP49hoskinson11selunecraft3src6mesher26sample__face__block__light(world, wx, ly, wz, 0, -1, 0, id, is_em);
                    const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, -1, 0, -1, 0, 0, 0, 0, -1, is_em);
                    const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, -1, 0, 1, 0, 0, 0, 0, -1, is_em);
                    const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, -1, 0, 1, 0, 0, 0, 0, 1, is_em);
                    const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, -1, 0, -1, 0, 0, 0, 0, 1, is_em);
                    _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx, fy, fz, 0, 0, ao0, fx1, fy, fz, 1, 0, ao1, fx1, fy, fz1, 1, 1, ao2, fx, fy, fz1, 0, 1, ao3, tile, sh, em, bl);
                    quads = quads + 1 | 0;
                    if (is_glass) {
                      glass_quads = glass_quads + 1 | 0;
                    }
                  }
                }
                const nb_east = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx + 1 | 0, ly, wz);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_east)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 2);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(2);
                  const bl = _M0FP49hoskinson11selunecraft3src6mesher26sample__face__block__light(world, wx, ly, wz, 1, 0, 0, id, is_em);
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 1, 0, 0, 0, -1, 0, 0, 0, 1, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 1, 0, 0, 0, -1, 0, 0, 0, -1, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 1, 0, 0, 0, 1, 0, 0, 0, -1, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 1, 0, 0, 0, 1, 0, 0, 0, 1, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx1, fy, fz1, 0, 1, ao0, fx1, fy, fz, 1, 1, ao1, fx1, fy1, fz, 1, 0, ao2, fx1, fy1, fz1, 0, 0, ao3, tile, sh, em, bl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                }
                const nb_west = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx - 1 | 0, ly, wz);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_west)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 3);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(3);
                  const bl = _M0FP49hoskinson11selunecraft3src6mesher26sample__face__block__light(world, wx, ly, wz, -1, 0, 0, id, is_em);
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, -1, 0, 0, 0, -1, 0, 0, 0, -1, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, -1, 0, 0, 0, -1, 0, 0, 0, 1, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, -1, 0, 0, 0, 1, 0, 0, 0, 1, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, -1, 0, 0, 0, 1, 0, 0, 0, -1, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx, fy, fz, 0, 1, ao0, fx, fy, fz1, 1, 1, ao1, fx, fy1, fz1, 1, 0, ao2, fx, fy1, fz, 0, 0, ao3, tile, sh, em, bl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                }
                const nb_south = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly, wz + 1 | 0);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_south)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 4);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(4);
                  const bl = _M0FP49hoskinson11selunecraft3src6mesher26sample__face__block__light(world, wx, ly, wz, 0, 0, 1, id, is_em);
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, 1, -1, 0, 0, 0, -1, 0, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, 1, 1, 0, 0, 0, -1, 0, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, 1, 1, 0, 0, 0, 1, 0, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, 1, -1, 0, 0, 0, 1, 0, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx, fy, fz1, 0, 1, ao0, fx1, fy, fz1, 1, 1, ao1, fx1, fy1, fz1, 1, 0, ao2, fx, fy1, fz1, 0, 0, ao3, tile, sh, em, bl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                }
                const nb_north = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly, wz - 1 | 0);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_north)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 5);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(5);
                  const bl = _M0FP49hoskinson11selunecraft3src6mesher26sample__face__block__light(world, wx, ly, wz, 0, 0, -1, id, is_em);
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, -1, 1, 0, 0, 0, -1, 0, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, -1, -1, 0, 0, 0, -1, 0, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, -1, -1, 0, 0, 0, 1, 0, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, -1, 1, 0, 0, 0, 1, 0, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx1, fy, fz, 0, 1, ao0, fx, fy, fz, 1, 1, ao1, fx, fy1, fz, 1, 0, ao2, fx1, fy1, fz, 0, 0, ao3, tile, sh, em, bl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                }
                break _L;
              }
              _tmp$3 = lx + 1 | 0;
              continue;
            } else {
              break;
            }
          }
          _tmp$2 = lz + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = ly + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0TP49hoskinson11selunecraft3src6mesher9ChunkMesh(cx, cz, solid, water, glass, glass_quads, quads);
}
function _M0FPC14math3sin(_tmp) {
  return Math.sin(_tmp);
}
function _M0FPC14math3cos(_tmp) {
  return Math.cos(_tmp);
}
function _M0FP49hoskinson11selunecraft3src7physics15look__direction(yaw, pitch) {
  const cp = _M0FPC14math3cos(pitch);
  return { _0: _M0FPC14math3sin(yaw) * cp, _1: _M0FPC14math3sin(pitch), _2: _M0FPC14math3cos(yaw) * cp };
}
function _M0FP49hoskinson11selunecraft3src7physics14raycast__voxel(world, ox, oy, oz, dx, dy, dz, max_dist) {
  const len = Math.sqrt(dx * dx + dy * dy + dz * dz);
  if (len < 1e-12 || max_dist <= 0) {
    return _M0FP49hoskinson11selunecraft3src7physics9ray__missN6recordS1067;
  }
  const ndx = dx / len;
  const ndy = dy / len;
  const ndz = dz / len;
  let ix = _M0MPC16double6Double7to__int(_M0FPC16double5floor(ox));
  let iy = _M0MPC16double6Double7to__int(_M0FPC16double5floor(oy));
  let iz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(oz));
  let prev_x = ix;
  let prev_y = iy;
  let prev_z = iz;
  const step_x = ndx > 0 ? 1 : ndx < 0 ? -1 : 0;
  const step_y = ndy > 0 ? 1 : ndy < 0 ? -1 : 0;
  const step_z = ndz > 0 ? 1 : ndz < 0 ? -1 : 0;
  const t_delta_x = ndx === 0 ? 1e+30 : Math.abs(1 / ndx);
  const t_delta_y = ndy === 0 ? 1e+30 : Math.abs(1 / ndy);
  const t_delta_z = ndz === 0 ? 1e+30 : Math.abs(1 / ndz);
  let t_max_x = ndx > 0 ? (_M0FPC16double5floor(ox) + 1 - ox) * t_delta_x : ndx < 0 ? (ox - _M0FPC16double5floor(ox)) * t_delta_x : 1e+30;
  let t_max_y = ndy > 0 ? (_M0FPC16double5floor(oy) + 1 - oy) * t_delta_y : ndy < 0 ? (oy - _M0FPC16double5floor(oy)) * t_delta_y : 1e+30;
  let t_max_z = ndz > 0 ? (_M0FPC16double5floor(oz) + 1 - oz) * t_delta_z : ndz < 0 ? (oz - _M0FPC16double5floor(oz)) * t_delta_z : 1e+30;
  let t = 0;
  let iter = 0;
  while (true) {
    if (t <= max_dist && iter < 256) {
      const blk = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, ix, iy, iz);
      if (blk !== 0 && blk !== 5) {
        return new _M0TP49hoskinson11selunecraft3src7physics6RayHit(true, ix, iy, iz, prev_x, prev_y, prev_z, blk, t);
      }
      prev_x = ix;
      prev_y = iy;
      prev_z = iz;
      if (t_max_x <= t_max_y && t_max_x <= t_max_z) {
        t = t_max_x;
        ix = ix + step_x | 0;
        t_max_x = t_max_x + t_delta_x;
      } else {
        if (t_max_y <= t_max_z) {
          t = t_max_y;
          iy = iy + step_y | 0;
          t_max_y = t_max_y + t_delta_y;
        } else {
          t = t_max_z;
          iz = iz + step_z | 0;
          t_max_z = t_max_z + t_delta_z;
        }
      }
      iter = iter + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return _M0FP49hoskinson11selunecraft3src7physics9ray__missN6recordS1067;
}
function _M0FP49hoskinson11selunecraft3src7physics15raycast__player(world, player, max_dist) {
  const _bind = _M0FP49hoskinson11selunecraft3src7physics15look__direction(player.yaw, player.pitch);
  const _dx = _bind._0;
  const _dy = _bind._1;
  const _dz = _bind._2;
  return _M0FP49hoskinson11selunecraft3src7physics14raycast__voxel(world, player.x, player.y + 1.52, player.z, _dx, _dy, _dz, max_dist);
}
function _M0FP49hoskinson11selunecraft3src7physics13break__target(world, player) {
  const hit = _M0FP49hoskinson11selunecraft3src7physics15raycast__player(world, player, 7);
  let _tmp;
  if (!hit.hit) {
    _tmp = true;
  } else {
    const _p = hit.block_id;
    _tmp = !(_p > 0 && (_p !== 12 && _p !== 5));
  }
  if (_tmp) {
    return 0;
  }
  if (_M0MP49hoskinson11selunecraft3src5world5World10set__block(world, hit.bx, hit.by, hit.bz, 0)) {
    player.blocks_broken = player.blocks_broken + 1 | 0;
    return hit.block_id;
  } else {
    return 0;
  }
}
function _M0FP49hoskinson11selunecraft3src7physics23voxel__overlaps__player(player, bx, by, bz) {
  const vx0 = bx + 0;
  const vx1 = vx0 + 1;
  const vy0 = by + 0;
  const vy1 = vy0 + 1;
  const vz0 = bz + 0;
  const vz1 = vz0 + 1;
  const px0 = player.x - 0.3;
  const px1 = player.x + 0.3;
  const py0 = player.y;
  const py1 = player.y + 1.7;
  const pz0 = player.z - 0.3;
  const pz1 = player.z + 0.3;
  return px0 < vx1 && (px1 > vx0 && (py0 < vy1 && (py1 > vy0 && (pz0 < vz1 && pz1 > vz0))));
}
function _M0FP49hoskinson11selunecraft3src7physics13hotbar__block(slot) {
  const s = ((slot % 9 | 0) + 9 | 0) % 9 | 0;
  switch (s) {
    case 0: {
      return 1;
    }
    case 1: {
      return 2;
    }
    case 2: {
      return 3;
    }
    case 3: {
      return 8;
    }
    case 4: {
      return 6;
    }
    case 5: {
      return 7;
    }
    case 6: {
      return 9;
    }
    case 7: {
      return 10;
    }
    default: {
      return 11;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src7physics13place__target(world, player) {
  const hit = _M0FP49hoskinson11selunecraft3src7physics15raycast__player(world, player, 7);
  if (!hit.hit) {
    return 0;
  }
  if (hit.px === hit.bx && (hit.py === hit.by && hit.pz === hit.bz)) {
    return 0;
  }
  if (hit.px < 0 || (hit.px >= 112 || (hit.py < 1 || (hit.py >= 48 || (hit.pz < 0 || hit.pz >= 112))))) {
    return 0;
  }
  const existing = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, hit.px, hit.py, hit.pz);
  if (existing !== 0 && existing !== 5) {
    return 0;
  }
  if (_M0FP49hoskinson11selunecraft3src7physics23voxel__overlaps__player(player, hit.px, hit.py, hit.pz)) {
    return 0;
  }
  const bid = _M0FP49hoskinson11selunecraft3src7physics13hotbar__block(player.selected_slot);
  if (_M0MP49hoskinson11selunecraft3src5world5World10set__block(world, hit.px, hit.py, hit.pz, bid)) {
    player.blocks_placed = player.blocks_placed + 1 | 0;
    return bid;
  } else {
    return 0;
  }
}
function _M0FP49hoskinson11selunecraft3src7physics22player__eye__in__water(world, x, y, z) {
  const bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(x));
  const bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(z));
  const eye_y = y + 1.52;
  const wy = _M0MPC16double6Double7to__int(_M0FPC16double5floor(eye_y));
  if (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, bx, wy, bz) !== 5) {
    return false;
  }
  if (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, bx, wy + 1 | 0, bz) === 5) {
    return true;
  }
  return eye_y < wy + 0 + 0.88;
}
function _M0FP49hoskinson11selunecraft3src7physics21player__is__in__water(world, x, y, z) {
  const bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(x));
  const bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(z));
  const feet_y = _M0MPC16double6Double7to__int(_M0FPC16double5floor(y + 0.35));
  const chest_y = _M0MPC16double6Double7to__int(_M0FPC16double5floor(y + 1.2));
  return _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, bx, feet_y, bz) === 5 || _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, bx, chest_y, bz) === 5;
}
function _M0MP49hoskinson11selunecraft3src7physics6Player5spawn(world) {
  const sy = _M0MP49hoskinson11selunecraft3src5world5World13spawn__height(world, 56, 56);
  const spawn_y = sy < 1 ? 1.1 : sy + 0 + 0.1;
  const in_w = _M0FP49hoskinson11selunecraft3src7physics21player__is__in__water(world, 56.5, spawn_y, 56.5);
  const eye_w = _M0FP49hoskinson11selunecraft3src7physics22player__eye__in__water(world, 56.5, spawn_y, 56.5);
  return new _M0TP49hoskinson11selunecraft3src7physics6Player(56.5, spawn_y, 56.5, 0, 0, 0, 0, -0.15, false, in_w, eye_w, false, false, false, 0, 0, 0);
}
function _M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, x, y, z) {
  const min_bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(x - 0.3 + 0.0001));
  const max_bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(x + 0.3 - 0.0001));
  const min_by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(y + 0.0001));
  const max_by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(y + 1.7 - 0.0001));
  const min_bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(z - 0.3 + 0.0001));
  const max_bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(z + 0.3 - 0.0001));
  let _tmp = min_by;
  while (true) {
    const by = _tmp;
    if (by <= max_by) {
      if (by < 0) {
        return true;
      }
      let _tmp$2 = min_bz;
      while (true) {
        const bz = _tmp$2;
        if (bz <= max_bz) {
          let _tmp$3 = min_bx;
          while (true) {
            const bx = _tmp$3;
            if (bx <= max_bx) {
              const _p = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, bx, by, bz);
              if (_p > 0 && _p !== 5) {
                return true;
              }
              _tmp$3 = bx + 1 | 0;
              continue;
            } else {
              break;
            }
          }
          _tmp$2 = bz + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = by + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FP49hoskinson11selunecraft3src7physics27feet__has__solid__at__layer(world, x, by, z) {
  if (by < 0) {
    return true;
  }
  const min_bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(x - 0.3 + 0.0001));
  const max_bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(x + 0.3 - 0.0001));
  const min_bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(z - 0.3 + 0.0001));
  const max_bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(z + 0.3 - 0.0001));
  let _tmp = min_bz;
  while (true) {
    const bz = _tmp;
    if (bz <= max_bz) {
      let _tmp$2 = min_bx;
      while (true) {
        const bx = _tmp$2;
        if (bx <= max_bx) {
          const _p = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, bx, by, bz);
          if (_p > 0 && _p !== 5) {
            return true;
          }
          _tmp$2 = bx + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = bz + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FP49hoskinson11selunecraft3src7physics24has__safe__drop__support(world, x, y, z) {
  const by0 = _M0MPC16double6Double7to__int(_M0FPC16double5floor(y - 0.05));
  const by1 = _M0MPC16double6Double7to__int(_M0FPC16double5floor(y - 1.05));
  return _M0FP49hoskinson11selunecraft3src7physics27feet__has__solid__at__layer(world, x, by0, z) || _M0FP49hoskinson11selunecraft3src7physics27feet__has__solid__at__layer(world, x, by1, z);
}
function _M0FP49hoskinson11selunecraft3src7physics13move__axis__x(world, player, dx, allow_step, sneak_guard) {
  if (dx === 0) {
    return undefined;
  }
  const _p = player.x + dx;
  const target_x = _p < 1 ? 1 : _p > 111 ? 111 : _p;
  if (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, target_x, player.y, player.z)) {
    if (sneak_guard && (_M0FP49hoskinson11selunecraft3src7physics24has__safe__drop__support(world, player.x, player.y, player.z) && !_M0FP49hoskinson11selunecraft3src7physics24has__safe__drop__support(world, target_x, player.y, player.z))) {
      let lo = player.x;
      let hi = target_x;
      let _tmp = 0;
      while (true) {
        const _i = _tmp;
        if (_i < 5) {
          const mid = 0.5 * (lo + hi);
          if (_M0FP49hoskinson11selunecraft3src7physics24has__safe__drop__support(world, mid, player.y, player.z) && !_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, mid, player.y, player.z)) {
            lo = mid;
          } else {
            hi = mid;
          }
          _tmp = _i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      player.x = lo;
      player.vx = 0;
      return undefined;
    }
    player.x = target_x;
    return undefined;
  }
  if (allow_step) {
    const step_y = (_M0MPC16double6Double7to__int(_M0FPC16double5floor(player.y + 0.0001)) + 1 | 0) + 0;
    if (step_y - player.y <= 1.02 && (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, step_y, player.z) && (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, target_x, step_y, player.z) && _M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, target_x, step_y - 0.05, player.z)))) {
      player.y = step_y;
      player.x = target_x;
      player.on_ground = true;
      return undefined;
    }
  }
  if (dx > 0) {
    const bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_x + 0.3 - 0.0001));
    const _p$2 = bx + 0 - 0.3 - 0.0001;
    player.x = _p$2 < 1 ? 1 : _p$2 > 111 ? 111 : _p$2;
  } else {
    const bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_x - 0.3 + 0.0001));
    const _p$2 = (bx + 1 | 0) + 0 + 0.3 + 0.0001;
    player.x = _p$2 < 1 ? 1 : _p$2 > 111 ? 111 : _p$2;
  }
  player.vx = 0;
}
function _M0FP49hoskinson11selunecraft3src7physics13move__axis__z(world, player, dz, allow_step, sneak_guard) {
  if (dz === 0) {
    return undefined;
  }
  const _p = player.z + dz;
  const target_z = _p < 1 ? 1 : _p > 111 ? 111 : _p;
  if (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, player.y, target_z)) {
    if (sneak_guard && (_M0FP49hoskinson11selunecraft3src7physics24has__safe__drop__support(world, player.x, player.y, player.z) && !_M0FP49hoskinson11selunecraft3src7physics24has__safe__drop__support(world, player.x, player.y, target_z))) {
      let lo = player.z;
      let hi = target_z;
      let _tmp = 0;
      while (true) {
        const _i = _tmp;
        if (_i < 5) {
          const mid = 0.5 * (lo + hi);
          if (_M0FP49hoskinson11selunecraft3src7physics24has__safe__drop__support(world, player.x, player.y, mid) && !_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, player.y, mid)) {
            lo = mid;
          } else {
            hi = mid;
          }
          _tmp = _i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      player.z = lo;
      player.vz = 0;
      return undefined;
    }
    player.z = target_z;
    return undefined;
  }
  if (allow_step) {
    const step_y = (_M0MPC16double6Double7to__int(_M0FPC16double5floor(player.y + 0.0001)) + 1 | 0) + 0;
    if (step_y - player.y <= 1.02 && (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, step_y, player.z) && (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, step_y, target_z) && _M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, step_y - 0.05, target_z)))) {
      player.y = step_y;
      player.z = target_z;
      player.on_ground = true;
      return undefined;
    }
  }
  if (dz > 0) {
    const bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_z + 0.3 - 0.0001));
    const _p$2 = bz + 0 - 0.3 - 0.0001;
    player.z = _p$2 < 1 ? 1 : _p$2 > 111 ? 111 : _p$2;
  } else {
    const bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_z - 0.3 + 0.0001));
    const _p$2 = (bz + 1 | 0) + 0 + 0.3 + 0.0001;
    player.z = _p$2 < 1 ? 1 : _p$2 > 111 ? 111 : _p$2;
  }
  player.vz = 0;
}
function _M0FP49hoskinson11selunecraft3src7physics13move__axis__y(world, player, dy) {
  if (dy === 0) {
    player.on_ground = _M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, player.y - 0.02, player.z);
    return undefined;
  }
  const max_y = 48 + 0 - 1.7 - 0.1;
  const _p = player.y + dy;
  const target_y = _p < 0 ? 0 : _p > max_y ? max_y : _p;
  if (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, target_y, player.z)) {
    player.y = target_y;
    player.on_ground = false;
    return undefined;
  }
  if (dy < 0) {
    const by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_y + 0.0001));
    const landed_y = by < 0 ? 1 : (by + 1 | 0) + 0;
    player.y = landed_y;
    player.vy = 0;
    player.on_ground = true;
    return;
  } else {
    const by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_y + 1.7 - 0.0001));
    const _p$2 = by + 0 - 1.7 - 0.0001;
    player.y = _p$2 < 1 ? 1 : _p$2 > max_y ? max_y : _p$2;
    player.vy = 0;
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src7physics17accelerate__horiz(player, target_vx, target_vz, accel, dt) {
  const dvx = target_vx - player.vx;
  const dvz = target_vz - player.vz;
  const dlen = Math.sqrt(dvx * dvx + dvz * dvz);
  const max_dv = accel * dt;
  if (dlen <= max_dv || dlen <= 1e-06) {
    player.vx = target_vx;
    player.vz = target_vz;
    return;
  } else {
    const scale = max_dv / dlen;
    player.vx = player.vx + dvx * scale;
    player.vz = player.vz + dvz * scale;
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src7physics11damp__horiz(player, friction, dt) {
  const _p = 1 - friction * dt;
  const damp = _p < 0 ? 0 : _p > 1 ? 1 : _p;
  player.vx = player.vx * damp;
  player.vz = player.vz * damp;
  if (player.vx * player.vx + player.vz * player.vz < 0.0004) {
    player.vx = 0;
    player.vz = 0;
    return;
  } else {
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src7physics20step__player_2einner(world, player, dt, fwd, strafe, vertical, jump, input_mask) {
  player.in_water = _M0FP49hoskinson11selunecraft3src7physics21player__is__in__water(world, player.x, player.y, player.z);
  player.eye_in_water = _M0FP49hoskinson11selunecraft3src7physics22player__eye__in__water(world, player.x, player.y, player.z);
  const clamped_dt = dt < 0 ? 0 : dt > 0.05 ? 0.05 : dt;
  if (clamped_dt <= 0) {
    return undefined;
  }
  const fx = _M0FPC14math3sin(player.yaw);
  const fz = _M0FPC14math3cos(player.yaw);
  const rx = -_M0FPC14math3cos(player.yaw);
  const rz = _M0FPC14math3sin(player.yaw);
  let mx = fx * fwd + rx * strafe;
  let mz = fz * fwd + rz * strafe;
  const mlen = Math.sqrt(mx * mx + mz * mz);
  if (mlen > 1) {
    mx = mx / mlen;
    mz = mz / mlen;
  }
  const sneaking = (input_mask & 128) !== 0 && !player.flying;
  const sprinting = !sneaking && ((input_mask & 64) !== 0 && mlen > 0.001);
  player.sneaking = sneaking;
  player.sprinting = sprinting;
  const base_speed = player.flying ? ((input_mask & 64) !== 0 ? 14.3 : 11) : player.in_water ? 3.4 : sneaking ? 2.43 : sprinting ? 7.02000000000000046 : 5.4;
  const target_vx = mx * base_speed;
  const target_vz = mz * base_speed;
  if (player.flying) {
    if (mlen > 0.0001) {
      _M0FP49hoskinson11selunecraft3src7physics17accelerate__horiz(player, target_vx, target_vz, 60, clamped_dt);
    } else {
      _M0FP49hoskinson11selunecraft3src7physics11damp__horiz(player, 12, clamped_dt);
    }
  } else {
    if (player.in_water) {
      if (mlen > 0.0001) {
        _M0FP49hoskinson11selunecraft3src7physics17accelerate__horiz(player, target_vx, target_vz, 22, clamped_dt);
      } else {
        _M0FP49hoskinson11selunecraft3src7physics11damp__horiz(player, 6, clamped_dt);
      }
    } else {
      if (player.on_ground) {
        if (mlen > 0.0001) {
          _M0FP49hoskinson11selunecraft3src7physics17accelerate__horiz(player, target_vx, target_vz, 50, clamped_dt);
        } else {
          _M0FP49hoskinson11selunecraft3src7physics11damp__horiz(player, 12, clamped_dt);
        }
      } else {
        if (mlen > 0.0001) {
          _M0FP49hoskinson11selunecraft3src7physics17accelerate__horiz(player, target_vx, target_vz, 14, clamped_dt);
        } else {
          _M0FP49hoskinson11selunecraft3src7physics11damp__horiz(player, 1.5, clamped_dt);
        }
      }
    }
  }
  if (player.flying) {
    const v_in = vertical !== 0 ? (vertical < -1 ? -1 : vertical > 1 ? 1 : vertical) : jump ? 1 : 0;
    player.vy = v_in * 11;
    player.on_ground = false;
  } else {
    if (player.in_water) {
      if (jump || vertical > 0) {
        player.vy = 4.2;
      } else {
        if (vertical < 0) {
          player.vy = -3.6;
        } else {
          const _p = player.vy * 0.88 - 5.5 * clamped_dt;
          player.vy = _p < -4.5 ? -4.5 : _p > 4.5 ? 4.5 : _p;
        }
      }
      player.on_ground = false;
    } else {
      if (jump && player.on_ground) {
        player.vy = 8.2;
        player.on_ground = false;
      }
      const _p = player.vy + -22 * clamped_dt;
      player.vy = _p < -40 ? -40 : _p > 40 ? 40 : _p;
    }
  }
  const total_dx = player.vx * clamped_dt;
  const total_dy = player.vy * clamped_dt;
  const total_dz = player.vz * clamped_dt;
  const ax = Math.abs(total_dx);
  const ay = Math.abs(total_dy);
  const az = Math.abs(total_dz);
  const m1 = ax > ay ? ax : ay;
  const max_disp = m1 > az ? m1 : az;
  const steps = max_disp > 0.25 ? _M0MPC16double6Double7to__int(_M0FPC16double5floor(max_disp / 0.25)) + 1 | 0 : 1;
  const inv = 1 / (steps + 0);
  const step_dx = total_dx * inv;
  const step_dy = total_dy * inv;
  const step_dz = total_dz * inv;
  const allow_step = player.on_ground && (!player.flying && (!player.in_water && !jump));
  const sneak_guard = sneaking && (player.on_ground && (!player.flying && (!player.in_water && !jump)));
  let _tmp = 0;
  while (true) {
    const _s = _tmp;
    if (_s < steps) {
      _M0FP49hoskinson11selunecraft3src7physics13move__axis__x(world, player, step_dx, allow_step, sneak_guard);
      _M0FP49hoskinson11selunecraft3src7physics13move__axis__z(world, player, step_dz, allow_step, sneak_guard);
      _M0FP49hoskinson11selunecraft3src7physics13move__axis__y(world, player, step_dy);
      _tmp = _s + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _p = player.x;
  player.x = _p < 1 ? 1 : _p > 111 ? 111 : _p;
  const _p$2 = player.z;
  player.z = _p$2 < 1 ? 1 : _p$2 > 111 ? 111 : _p$2;
  if (player.y < 1) {
    player.y = 1;
    if (player.vy < 0) {
      player.vy = 0;
    }
    player.on_ground = true;
  }
  player.in_water = _M0FP49hoskinson11selunecraft3src7physics21player__is__in__water(world, player.x, player.y, player.z);
  player.eye_in_water = _M0FP49hoskinson11selunecraft3src7physics22player__eye__in__water(world, player.x, player.y, player.z);
}
function _M0FP49hoskinson11selunecraft3src3web12safe__finite(v) {
  return v !== v || (v > _M0FPB18double__max__value || v < _M0FPB18double__min__value) ? 0 : v;
}
function _M0FP49hoskinson11selunecraft3src3web8clamp__d(v, lo, hi) {
  const x = _M0FP49hoskinson11selunecraft3src3web12safe__finite(v);
  return x < lo ? lo : x > hi ? hi : x;
}
function _M0FP49hoskinson11selunecraft3src3web9wrap__tod(t) {
  const x = _M0FP49hoskinson11selunecraft3src3web12safe__finite(t);
  const frac = x - _M0FPC16double5floor(x);
  return frac < 0 ? frac + 1 : frac >= 1 ? 0 : frac;
}
function _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, raw) {
  const v = _M0FP49hoskinson11selunecraft3src3web12safe__finite(raw);
  const scaled_d = _M0FPC16double5round(v * 1000);
  if (scaled_d > 9e+15 || scaled_d < -9e+15) {
    const _p = "0";
    buf.val = `${buf.val}${_p}`;
    return undefined;
  }
  const scaled = $i64_trunc_f64(scaled_d);
  if (BigInt.asUintN(64, scaled) === BigInt.asUintN(64, 0n)) {
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 48);
    return undefined;
  }
  const neg = BigInt.asIntN(64, scaled) < BigInt.asIntN(64, 0n);
  const abs_val = neg ? BigInt.asUintN(64, -scaled) : scaled;
  if (1000n === 0n) {
    $panic();
  }
  const int_part = BigInt.asUintN(64, BigInt.asIntN(64, abs_val) / BigInt.asIntN(64, 1000n));
  if (1000n === 0n) {
    $panic();
  }
  const frac_part = Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asIntN(64, abs_val) % BigInt.asIntN(64, 1000n)))) | 0;
  if (neg) {
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 45);
  }
  const _p = _M0MPC15int645Int6418to__string_2einner(int_part, 10);
  buf.val = `${buf.val}${_p}`;
  if (frac_part === 0) {
    return undefined;
  }
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 46);
  const d1 = frac_part / 100 | 0;
  const d2 = (frac_part / 10 | 0) % 10 | 0;
  const d3 = frac_part % 10 | 0;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 48 + d1 | 0);
  if (d2 !== 0 || d3 !== 0) {
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 48 + d2 | 0);
  }
  if (d3 !== 0) {
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 48 + d3 | 0);
    return;
  } else {
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, s) {
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 34);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < s.length) {
      const c = i >>> 0 < s.length ? s.charCodeAt(i) : $oob();
      switch (c) {
        case 34: {
          const _p = "\\\"";
          buf.val = `${buf.val}${_p}`;
          break;
        }
        case 92: {
          const _p$2 = "\\\\";
          buf.val = `${buf.val}${_p$2}`;
          break;
        }
        case 10: {
          const _p$3 = "\\n";
          buf.val = `${buf.val}${_p$3}`;
          break;
        }
        case 13: {
          const _p$4 = "\\r";
          buf.val = `${buf.val}${_p$4}`;
          break;
        }
        case 9: {
          const _p$5 = "\\t";
          buf.val = `${buf.val}${_p$5}`;
          break;
        }
        default: {
          const _p$6 = _M0MPC16string10StringView9to__owned(_M0MPC16string6String21clamped__view_2einner(s, i, i + 1 | 0));
          buf.val = `${buf.val}${_p$6}`;
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 34);
}
function _M0FP49hoskinson11selunecraft3src3web17write__num__array(buf, arr) {
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 91);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < arr.len) {
      if (i > 0) {
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      }
      if (i < 0 || i >= arr.len) {
        $panic();
      }
      _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, arr.buf[i]);
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
}
function _M0FP49hoskinson11selunecraft3src3web20get__or__init__state() {
  const _bind = _M0FP49hoskinson11selunecraft3src3web13engine__state.val;
  if (_bind === undefined) {
    const w = _M0MP49hoskinson11selunecraft3src5world5World8generate(42n);
    const p = _M0MP49hoskinson11selunecraft3src7physics6Player5spawn(w);
    const st = new _M0TP49hoskinson11selunecraft3src3web11EngineState(w, p, 0.28);
    _M0FP49hoskinson11selunecraft3src3web13engine__state.val = st;
    return st;
  } else {
    const _Some = _bind;
    return _Some;
  }
}
function _M0FP49hoskinson11selunecraft3src3web9look__dir(yaw, pitch) {
  const cp = _M0FPC14math3cos(pitch);
  const dx = _M0FPC14math3sin(yaw) * cp;
  const dy = _M0FPC14math3sin(pitch);
  const dz = _M0FPC14math3cos(yaw) * cp;
  return { _0: dx, _1: dy, _2: dz };
}
function _M0FP49hoskinson11selunecraft3src3web27count__chunk__solid__blocks(w, idx) {
  if (idx < 0 || idx >= w.chunks.len) {
    return 0;
  }
  const _bind = w.chunks;
  if (idx < 0 || idx >= _bind.len) {
    $panic();
  }
  const blocks = _bind.buf[idx].blocks;
  let count = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < blocks.length) {
      if ((i >>> 0 < blocks.length ? blocks[i] : $oob()) !== 0) {
        count = count + 1 | 0;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return count;
}
function _M0FP49hoskinson11selunecraft3src3web14serialize__hud(st) {
  const p = st.player;
  const w = st.world;
  const eye_y = p.y + 1.52;
  const _bind = _M0FP49hoskinson11selunecraft3src3web9look__dir(p.yaw, p.pitch);
  const _dx = _bind._0;
  const _dy = _bind._1;
  const _dz = _bind._2;
  const ray = _M0FP49hoskinson11selunecraft3src7physics14raycast__voxel(w, p.x, eye_y, p.z, _dx, _dy, _dz, 7);
  const _p = p.selected_slot;
  const _p$2 = _p % 9 | 0;
  const slot = _p$2 < 0 ? _p$2 + 9 | 0 : _p$2;
  const block_id = _M0FP49hoskinson11selunecraft3src7physics13hotbar__block(slot);
  const block_name = _M0FP49hoskinson11selunecraft3src5world11block__name(block_id);
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(256);
  const _p$3 = "{\"x\":";
  buf.val = `${buf.val}${_p$3}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.x);
  const _p$4 = ",\"y\":";
  buf.val = `${buf.val}${_p$4}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.y);
  const _p$5 = ",\"z\":";
  buf.val = `${buf.val}${_p$5}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.z);
  const _p$6 = ",\"eyeY\":";
  buf.val = `${buf.val}${_p$6}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, eye_y);
  const _p$7 = ",\"yaw\":";
  buf.val = `${buf.val}${_p$7}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.yaw);
  const _p$8 = ",\"pitch\":";
  buf.val = `${buf.val}${_p$8}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.pitch);
  const _p$9 = ",\"onGround\":";
  buf.val = `${buf.val}${_p$9}`;
  const _p$10 = p.on_ground ? "true" : "false";
  buf.val = `${buf.val}${_p$10}`;
  const _p$11 = ",\"inWater\":";
  buf.val = `${buf.val}${_p$11}`;
  const _p$12 = p.in_water ? "true" : "false";
  buf.val = `${buf.val}${_p$12}`;
  const _p$13 = ",\"eye_in_water\":";
  buf.val = `${buf.val}${_p$13}`;
  const _p$14 = p.eye_in_water ? "true" : "false";
  buf.val = `${buf.val}${_p$14}`;
  const _p$15 = ",\"flying\":";
  buf.val = `${buf.val}${_p$15}`;
  const _p$16 = p.flying ? "true" : "false";
  buf.val = `${buf.val}${_p$16}`;
  const _p$17 = ",\"sprinting\":";
  buf.val = `${buf.val}${_p$17}`;
  const _p$18 = p.sprinting ? "true" : "false";
  buf.val = `${buf.val}${_p$18}`;
  const _p$19 = ",\"sneaking\":";
  buf.val = `${buf.val}${_p$19}`;
  const _p$20 = p.sneaking ? "true" : "false";
  buf.val = `${buf.val}${_p$20}`;
  const _p$21 = ",\"slot\":";
  buf.val = `${buf.val}${_p$21}`;
  const _p$22 = _M0MPC13int3Int18to__string_2einner(slot, 10);
  buf.val = `${buf.val}${_p$22}`;
  const _p$23 = ",\"blockId\":";
  buf.val = `${buf.val}${_p$23}`;
  const _p$24 = _M0MPC13int3Int18to__string_2einner(block_id, 10);
  buf.val = `${buf.val}${_p$24}`;
  const _p$25 = ",\"blockName\":";
  buf.val = `${buf.val}${_p$25}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, block_name);
  const _p$26 = ",\"broken\":";
  buf.val = `${buf.val}${_p$26}`;
  const _p$27 = _M0MPC13int3Int18to__string_2einner(p.blocks_broken, 10);
  buf.val = `${buf.val}${_p$27}`;
  const _p$28 = ",\"placed\":";
  buf.val = `${buf.val}${_p$28}`;
  const _p$29 = _M0MPC13int3Int18to__string_2einner(p.blocks_placed, 10);
  buf.val = `${buf.val}${_p$29}`;
  const _p$30 = ",\"dirty\":";
  buf.val = `${buf.val}${_p$30}`;
  const _p$31 = _M0MPC13int3Int18to__string_2einner(w.dirty_list.len, 10);
  buf.val = `${buf.val}${_p$31}`;
  const _p$32 = ",\"tod\":";
  buf.val = `${buf.val}${_p$32}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, st.tod);
  const _p$33 = ",\"hit\":";
  buf.val = `${buf.val}${_p$33}`;
  const _p$34 = ray.hit ? "true" : "false";
  buf.val = `${buf.val}${_p$34}`;
  const _p$35 = ",\"bx\":";
  buf.val = `${buf.val}${_p$35}`;
  const _p$36 = _M0MPC13int3Int18to__string_2einner(ray.bx, 10);
  buf.val = `${buf.val}${_p$36}`;
  const _p$37 = ",\"by\":";
  buf.val = `${buf.val}${_p$37}`;
  const _p$38 = _M0MPC13int3Int18to__string_2einner(ray.by, 10);
  buf.val = `${buf.val}${_p$38}`;
  const _p$39 = ",\"bz\":";
  buf.val = `${buf.val}${_p$39}`;
  const _p$40 = _M0MPC13int3Int18to__string_2einner(ray.bz, 10);
  buf.val = `${buf.val}${_p$40}`;
  const _p$41 = ",\"px\":";
  buf.val = `${buf.val}${_p$41}`;
  const _p$42 = _M0MPC13int3Int18to__string_2einner(ray.px, 10);
  buf.val = `${buf.val}${_p$42}`;
  const _p$43 = ",\"py\":";
  buf.val = `${buf.val}${_p$43}`;
  const _p$44 = _M0MPC13int3Int18to__string_2einner(ray.py, 10);
  buf.val = `${buf.val}${_p$44}`;
  const _p$45 = ",\"pz\":";
  buf.val = `${buf.val}${_p$45}`;
  const _p$46 = _M0MPC13int3Int18to__string_2einner(ray.pz, 10);
  buf.val = `${buf.val}${_p$46}`;
  const _p$47 = ",\"hitBlock\":";
  buf.val = `${buf.val}${_p$47}`;
  const _p$48 = _M0MPC13int3Int18to__string_2einner(ray.block_id, 10);
  buf.val = `${buf.val}${_p$48}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web8mc__init(seed) {
  const s64 = BigInt.asUintN(64, BigInt(seed));
  const w = _M0MP49hoskinson11selunecraft3src5world5World8generate(s64);
  const p = _M0MP49hoskinson11selunecraft3src7physics6Player5spawn(w);
  const st = new _M0TP49hoskinson11selunecraft3src3web11EngineState(w, p, 0.28);
  _M0FP49hoskinson11selunecraft3src3web13engine__state.val = st;
  return _M0FP49hoskinson11selunecraft3src3web14serialize__hud(st);
}
function _M0FP49hoskinson11selunecraft3src3web8mc__step(dt, fwd, strafe, vert, yaw, pitch, jump, toggle_fly, time_speed, input_mask) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const p = st.player;
  const w = st.world;
  const clamped_dt = _M0FP49hoskinson11selunecraft3src3web8clamp__d(dt, 0, 0.1);
  const mask = input_mask & 255;
  p.yaw = _M0FP49hoskinson11selunecraft3src3web12safe__finite(yaw);
  p.pitch = _M0FP49hoskinson11selunecraft3src3web8clamp__d(pitch, -1.55, 1.55);
  if (toggle_fly) {
    p.flying = !p.flying;
    if (p.flying) {
      p.vy = 0;
    }
  }
  _M0FP49hoskinson11selunecraft3src7physics20step__player_2einner(w, p, clamped_dt, _M0FP49hoskinson11selunecraft3src3web8clamp__d(fwd, -1, 1), _M0FP49hoskinson11selunecraft3src3web8clamp__d(strafe, -1, 1), _M0FP49hoskinson11selunecraft3src3web8clamp__d(vert, -1, 1), jump, mask);
  st.tod = _M0FP49hoskinson11selunecraft3src3web9wrap__tod(st.tod + clamped_dt * _M0FP49hoskinson11selunecraft3src3web12safe__finite(time_speed));
  return _M0FP49hoskinson11selunecraft3src3web14serialize__hud(st);
}
function _M0FP49hoskinson11selunecraft3src3web13mc__set__slot(slot) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const _p = slot % 9 | 0;
  const s = _p < 0 ? _p + 9 | 0 : _p;
  st.player.selected_slot = s;
  return _M0FP49hoskinson11selunecraft3src7physics13hotbar__block(s);
}
function _M0FP49hoskinson11selunecraft3src3web13mc__set__time(tod) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  st.tod = _M0FP49hoskinson11selunecraft3src3web9wrap__tod(tod);
}
function _M0FP49hoskinson11selunecraft3src3web9mc__break() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  return _M0FP49hoskinson11selunecraft3src7physics13break__target(st.world, st.player);
}
function _M0FP49hoskinson11selunecraft3src3web9mc__place() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  return _M0FP49hoskinson11selunecraft3src7physics13place__target(st.world, st.player);
}
function _M0FP49hoskinson11selunecraft3src3web16mc__dirty__count() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const _p = st.world;
  return _p.dirty_list.len;
}
function _M0FP49hoskinson11selunecraft3src3web20mc__pop__chunk__mesh() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const w = st.world;
  const idx = _M0MP49hoskinson11selunecraft3src5world5World17pop__dirty__chunk(w);
  if (idx < 0) {
    return "";
  }
  const mesh = _M0FP49hoskinson11selunecraft3src6mesher11mesh__chunk(w, idx);
  const solid_blocks = _M0FP49hoskinson11selunecraft3src3web27count__chunk__solid__blocks(w, idx);
  const est_bytes = 160 + (Math.imul((mesh.solid.len + mesh.water.len | 0) + mesh.glass.len | 0, 6) | 0) | 0;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(est_bytes);
  const _p = "{\"idx\":";
  buf.val = `${buf.val}${_p}`;
  const _p$2 = _M0MPC13int3Int18to__string_2einner(idx, 10);
  buf.val = `${buf.val}${_p$2}`;
  const _p$3 = ",\"cx\":";
  buf.val = `${buf.val}${_p$3}`;
  const _p$4 = _M0MPC13int3Int18to__string_2einner(mesh.cx, 10);
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = ",\"cz\":";
  buf.val = `${buf.val}${_p$5}`;
  const _p$6 = _M0MPC13int3Int18to__string_2einner(mesh.cz, 10);
  buf.val = `${buf.val}${_p$6}`;
  const _p$7 = ",\"quads\":";
  buf.val = `${buf.val}${_p$7}`;
  const _p$8 = _M0MPC13int3Int18to__string_2einner(mesh.quad_count, 10);
  buf.val = `${buf.val}${_p$8}`;
  const _p$9 = ",\"glass_quads\":";
  buf.val = `${buf.val}${_p$9}`;
  const _p$10 = _M0MPC13int3Int18to__string_2einner(mesh.glass_quads, 10);
  buf.val = `${buf.val}${_p$10}`;
  const _p$11 = ",\"solidBlocks\":";
  buf.val = `${buf.val}${_p$11}`;
  const _p$12 = _M0MPC13int3Int18to__string_2einner(solid_blocks, 10);
  buf.val = `${buf.val}${_p$12}`;
  const _p$13 = ",\"worldVoxels\":";
  buf.val = `${buf.val}${_p$13}`;
  const _p$14 = _M0MPC13int3Int18to__string_2einner(602112, 10);
  buf.val = `${buf.val}${_p$14}`;
  const _p$15 = ",\"solid\":";
  buf.val = `${buf.val}${_p$15}`;
  _M0FP49hoskinson11selunecraft3src3web17write__num__array(buf, mesh.solid);
  const _p$16 = ",\"water\":";
  buf.val = `${buf.val}${_p$16}`;
  _M0FP49hoskinson11selunecraft3src3web17write__num__array(buf, mesh.water);
  const _p$17 = ",\"glass\":";
  buf.val = `${buf.val}${_p$17}`;
  _M0FP49hoskinson11selunecraft3src3web17write__num__array(buf, mesh.glass);
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web18mc__bench__raycast(n) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const w = st.world;
  const count = n < 1 ? 1 : n > 100000 ? 100000 : n;
  const eye_x = st.player.x;
  const eye_y = st.player.y + 1.52;
  const eye_z = st.player.z;
  let hits = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < count) {
      const angle = (i + 0) * 0.0174532925199432955;
      const pitch = -0.35 + ((i % 7 | 0) + 0) * 0.1;
      const _bind = _M0FP49hoskinson11selunecraft3src3web9look__dir(angle, pitch);
      const _dx = _bind._0;
      const _dy = _bind._1;
      const _dz = _bind._2;
      const r = _M0FP49hoskinson11selunecraft3src7physics14raycast__voxel(w, eye_x, eye_y, eye_z, _dx, _dy, _dz, 7);
      if (r.hit) {
        hits = hits + 1 | 0;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return hits;
}
function _M0FP49hoskinson11selunecraft3src3web15mc__bench__step(n) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const w = st.world;
  const count = n < 1 ? 1 : n > 100000 ? 100000 : n;
  const sim_p = new _M0TP49hoskinson11selunecraft3src7physics6Player(st.player.x, st.player.y, st.player.z, 0, 0, 0, st.player.yaw, 0, st.player.on_ground, st.player.in_water, st.player.eye_in_water, false, false, false, st.player.selected_slot, 0, 0);
  let acc = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < count) {
      const fwd = ((i / 32 | 0) % 2 | 0) === 0 ? 0.5 : -0.5;
      _M0FP49hoskinson11selunecraft3src7physics20step__player_2einner(w, sim_p, 0.016, fwd, 0, 0, (i % 60 | 0) === 0, 0);
      acc = acc + sim_p.x;
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _p = acc;
  if (_p !== _p) {
    return 0;
  } else {
    return count;
  }
}
function _M0FP49hoskinson11selunecraft3src3web15mc__bench__mesh(cx, cz) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  if (cx < 0 || (cx >= 7 || (cz < 0 || cz >= 7))) {
    return 0;
  }
  const idx = (Math.imul(cz, 7) | 0) + cx | 0;
  const mesh = _M0FP49hoskinson11selunecraft3src6mesher11mesh__chunk(st.world, idx);
  return mesh.quad_count;
}
function _M0FP49hoskinson11selunecraft3src3web15mc__bench__tick(iterations) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const w = st.world;
  const n = iterations < 1 ? 1 : iterations > 100000 ? 100000 : iterations;
  const hits = _M0FP49hoskinson11selunecraft3src3web18mc__bench__raycast(n);
  const steps_done = _M0FP49hoskinson11selunecraft3src3web15mc__bench__step(n);
  const spawn_idx = 24;
  const mesh = _M0FP49hoskinson11selunecraft3src6mesher11mesh__chunk(w, spawn_idx);
  const solid_blocks = _M0FP49hoskinson11selunecraft3src3web27count__chunk__solid__blocks(w, spawn_idx);
  const naive_faces = (Math.imul(solid_blocks, 6) | 0) + 0;
  const cull_ratio = naive_faces > 0 ? _M0FP49hoskinson11selunecraft3src3web8clamp__d(1 - (mesh.quad_count + 0) / naive_faces, 0, 1) : 0;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(176);
  const _p = "{\"raycasts\":";
  buf.val = `${buf.val}${_p}`;
  const _p$2 = _M0MPC13int3Int18to__string_2einner(n, 10);
  buf.val = `${buf.val}${_p$2}`;
  const _p$3 = ",\"steps\":";
  buf.val = `${buf.val}${_p$3}`;
  const _p$4 = _M0MPC13int3Int18to__string_2einner(steps_done, 10);
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = ",\"quads\":";
  buf.val = `${buf.val}${_p$5}`;
  const _p$6 = _M0MPC13int3Int18to__string_2einner(mesh.quad_count, 10);
  buf.val = `${buf.val}${_p$6}`;
  const _p$7 = ",\"glass_quads\":";
  buf.val = `${buf.val}${_p$7}`;
  const _p$8 = _M0MPC13int3Int18to__string_2einner(mesh.glass_quads, 10);
  buf.val = `${buf.val}${_p$8}`;
  const _p$9 = ",\"cullRatio\":";
  buf.val = `${buf.val}${_p$9}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, cull_ratio);
  const _p$10 = ",\"worldVoxels\":";
  buf.val = `${buf.val}${_p$10}`;
  const _p$11 = _M0MPC13int3Int18to__string_2einner(602112, 10);
  buf.val = `${buf.val}${_p$11}`;
  const _p$12 = ",\"solidBlocks\":";
  buf.val = `${buf.val}${_p$12}`;
  const _p$13 = _M0MPC13int3Int18to__string_2einner(solid_blocks, 10);
  buf.val = `${buf.val}${_p$13}`;
  const _p$14 = ",\"hits\":";
  buf.val = `${buf.val}${_p$14}`;
  const _p$15 = _M0MPC13int3Int18to__string_2einner(hits, 10);
  buf.val = `${buf.val}${_p$15}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
export { _M0FP49hoskinson11selunecraft3src3web8mc__init as mc_init, _M0FP49hoskinson11selunecraft3src3web8mc__step as mc_step, _M0FP49hoskinson11selunecraft3src3web13mc__set__slot as mc_set_slot, _M0FP49hoskinson11selunecraft3src3web13mc__set__time as mc_set_time, _M0FP49hoskinson11selunecraft3src3web9mc__break as mc_break, _M0FP49hoskinson11selunecraft3src3web9mc__place as mc_place, _M0FP49hoskinson11selunecraft3src3web16mc__dirty__count as mc_dirty_count, _M0FP49hoskinson11selunecraft3src3web20mc__pop__chunk__mesh as mc_pop_chunk_mesh, _M0FP49hoskinson11selunecraft3src3web18mc__bench__raycast as mc_bench_raycast, _M0FP49hoskinson11selunecraft3src3web15mc__bench__step as mc_bench_step, _M0FP49hoskinson11selunecraft3src3web15mc__bench__mesh as mc_bench_mesh, _M0FP49hoskinson11selunecraft3src3web15mc__bench__tick as mc_bench_tick }
