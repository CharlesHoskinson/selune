var $reinterpret_view = new DataView(new ArrayBuffer(8));
function $i64_reinterpret_f64(a) {
  $reinterpret_view.setBigUint64(0, BigInt.asUintN(64, a), false);
  return $reinterpret_view.getFloat64(0, false);
}
function _M0TPC28internal7strconv9FloatInfo(param0, param1, param2) {
  this.mantissa_bits = param0;
  this.exponent_bits = param1;
  this.bias = param2;
}
function _M0DTPC14json4Json4Null() {}
_M0DTPC14json4Json4Null.prototype.$tag = 0;
var _M0DTPC14json4Json4Null__ = new _M0DTPC14json4Json4Null();
function _M0DTPC14json4Json4True() {}
_M0DTPC14json4Json4True.prototype.$tag = 1;
var _M0DTPC14json4Json4True__ = new _M0DTPC14json4Json4True();
function _M0DTPC14json4Json5False() {}
_M0DTPC14json4Json5False.prototype.$tag = 2;
var _M0DTPC14json4Json5False__ = new _M0DTPC14json4Json5False();
function _M0DTPC14json4Json6Number(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC14json4Json6Number.prototype.$tag = 3;
function _M0DTPC14json4Json6String(param0) {
  this._0 = param0;
}
_M0DTPC14json4Json6String.prototype.$tag = 4;
function _M0DTPC14json4Json5Array(param0) {
  this._0 = param0;
}
_M0DTPC14json4Json5Array.prototype.$tag = 5;
function _M0DTPC14json4Json6Object(param0) {
  this._0 = param0;
}
_M0DTPC14json4Json6Object.prototype.$tag = 6;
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
function _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty() {}
_M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty.prototype.$tag = 0;
var _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__ = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty();
function _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack.prototype.$tag = 1;
var _M0FPB22uint64__to__string__js = (num, radix) => num.toString(radix);
function _M0TPC16string10StringView(param0, param1, param2) {
  this.str = param0;
  this.start = param1;
  this.end = param2;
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
var _M0FPB12random__seed = () => {
  const cryptoObj = globalThis.crypto;
  if (cryptoObj != null && typeof cryptoObj.getRandomValues === "function") {
    try {
      const array = new Uint32Array(1);
      cryptoObj.getRandomValues(array);
      return array[0] | 0; // Convert to signed 32
    } catch (_) {
      // The host refuses Web Crypto here, e.g. Workers at module load
    }
  }
  return Math.floor(Math.random() * 0x100000000) | 0; // Fallback to Math.random
};
function _M0TPB6Hasher(param0) {
  this.acc = param0;
}
var _M0FPB19int__to__string__js = (x, radix) => {
  return x.toString(radix);
};
var _M0FPB21int64__to__string__js = (num, radix) => BigInt.asIntN(64, num).toString(radix);
function _M0TPB4IterGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(param0, param1) {
  this.f = param0;
  this.size_hint = param1;
}
function $make_array_len_and_init(a, b) {
  const arr = new Array(a);
  arr.fill(b);
  return arr;
}
function _M0TPB9ArrayViewGkE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function $makebytes(a, b) {
  const arr = new Uint8Array(a);
  if (b !== 0) {
    arr.fill(b);
  }
  return arr;
}
function _M0TPB3MapGsRPC14json4JsonE(param0, param1, param2, param3, param4, param5, param6) {
  this.entries = param0;
  this.size = param1;
  this.capacity = param2;
  this.capacity_mask = param3;
  this.grow_at = param4;
  this.head = param5;
  this.tail = param6;
}
function _M0TPB3MapGiiE(param0, param1, param2, param3, param4, param5, param6) {
  this.entries = param0;
  this.size = param1;
  this.capacity = param2;
  this.capacity_mask = param3;
  this.grow_at = param4;
  this.head = param5;
  this.tail = param6;
}
function _M0TPB3MapGibE(param0, param1, param2, param3, param4, param5, param6) {
  this.entries = param0;
  this.size = param1;
  this.capacity = param2;
  this.capacity_mask = param3;
  this.grow_at = param4;
  this.head = param5;
  this.tail = param6;
}
function _M0TPB5EntryGsRPC14json4JsonE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB5EntryGiiE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB5EntryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB5EntryGibE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB5EntryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(param0, param1, param2, param3, param4, param5) {
  this.prev = param0;
  this.next = param1;
  this.psl = param2;
  this.hash = param3;
  this.key = param4;
  this.value = param5;
}
function _M0TPB8MutLocalGORPB5EntryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(param0) {
  this.val = param0;
}
function _M0TPB8MutLocalGiE(param0) {
  this.val = param0;
}
function _M0DTPC16result6ResultGuRPB7FailureE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGuRPB7FailureE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGuRPB7FailureE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGuRPB7FailureE2Ok.prototype.$tag = 1;
function _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar.prototype.$tag = 6;
function _M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof() {}
_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof.prototype.$tag = 5;
var _M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__ = new _M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof();
function _M0DTPC15error5Error54moonbitlang_2fcore_2fjson_2eParseError_2eInvalidNumber(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC15error5Error54moonbitlang_2fcore_2fjson_2eParseError_2eInvalidNumber.prototype.$tag = 4;
function _M0DTPC15error5Error59moonbitlang_2fcore_2fjson_2eParseError_2eInvalidIdentEscape(param0) {
  this._0 = param0;
}
_M0DTPC15error5Error59moonbitlang_2fcore_2fjson_2eParseError_2eInvalidIdentEscape.prototype.$tag = 3;
function _M0DTPC15error5Error53moonbitlang_2fcore_2fjson_2eParseError_2eDuplicateKey(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC15error5Error53moonbitlang_2fcore_2fjson_2eParseError_2eDuplicateKey.prototype.$tag = 2;
function _M0DTPC15error5Error59moonbitlang_2fcore_2fjson_2eParseError_2eDepthLimitExceeded() {}
_M0DTPC15error5Error59moonbitlang_2fcore_2fjson_2eParseError_2eDepthLimitExceeded.prototype.$tag = 1;
function _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(param0) {
  this._0 = param0;
}
_M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure.prototype.$tag = 0;
function _M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGdRPB7FailureE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGdRPB7FailureE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGdRPB7FailureE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGdRPB7FailureE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok.prototype.$tag = 1;
function _M0TPC28internal7strconv6Number(param0, param1, param2, param3) {
  this.exponent = param0;
  this.mantissa = param1;
  this.negative = param2;
  this.many_digits = param3;
}
function _M0DTPC16result6ResultGdRPC15error5ErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGdRPC15error5ErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGdRPC15error5ErrorE2Ok.prototype.$tag = 1;
function $i64_clz(a) {
  a = BigInt.asUintN(64, a);
  if (a === 0n) return 64;
  const hi = Number(a >> 32n);
  if (hi !== 0) {
    return Math.clz32(hi);
  }
  return 32 + Math.clz32(Number(a & 0xffffffffn));
}
function _M0TPC28internal7strconv12EiselProduct(param0, param1) {
  this.lo = param0;
  this.hi = param1;
}
function _M0TPC28internal7strconv7Decimal(param0, param1, param2, param3, param4, param5) {
  this.digits = param0;
  this.digits_num = param1;
  this.decimal_point = param2;
  this.negative = param3;
  this.truncated = param4;
  this.overflowed = param5;
}
function _M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE2Ok.prototype.$tag = 1;
function $f64_convert_i64_u(a) {
  return Number(a);
}
function _M0DTPC16option6OptionGdE4None() {}
_M0DTPC16option6OptionGdE4None.prototype.$tag = 0;
var _M0DTPC16option6OptionGdE4None__ = new _M0DTPC16option6OptionGdE4None();
function _M0DTPC16option6OptionGdE4Some(param0) {
  this._0 = param0;
}
_M0DTPC16option6OptionGdE4Some.prototype.$tag = 1;
function _M0TPC14json8Position(param0, param1) {
  this.line = param0;
  this.column = param1;
}
function _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGiRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGiRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGuRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGuRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function $f64_convert_i64(a) {
  return Number(BigInt.asIntN(64, a));
}
function _M0TPC14json11LexedNumber(param0, param1) {
  this.repr = param0;
  this.value = param1;
}
function _M0TPC14json14JsonNumberScan(param0, param1, param2, param3, param4) {
  this.negative = param0;
  this.is_integer = param1;
  this.mantissa = param2;
  this.exponent = param3;
  this.many_digits = param4;
}
function _M0TPC14json12ParseContext(param0, param1, param2, param3, param4) {
  this.offset = param0;
  this.input = param1;
  this.end_offset = param2;
  this.reject_duplicate_keys = param3;
  this.preserve_number_repr = param4;
}
function _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE3Err(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE3Err.prototype.$tag = 0;
function _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(param0) {
  this._0 = param0;
}
_M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok.prototype.$tag = 1;
function _M0TPB9ArrayViewGUsRPC14json4JsonEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB5ArrayGRPC14json4JsonE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0DTPC14json11ParserStack9Outermost() {}
_M0DTPC14json11ParserStack9Outermost.prototype.$tag = 0;
var _M0DTPC14json11ParserStack9Outermost__ = new _M0DTPC14json11ParserStack9Outermost();
function _M0DTPC14json11ParserStack11InsideArray(param0, param1) {
  this._0 = param0;
  this._1 = param1;
}
_M0DTPC14json11ParserStack11InsideArray.prototype.$tag = 1;
function _M0DTPC14json11ParserStack12InsideObject(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTPC14json11ParserStack12InsideObject.prototype.$tag = 2;
function _M0TP49hoskinson11selunecraft3src5world10Xorshift64(param0) {
  this.state = param0;
}
function _M0TPB5ArrayGiE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src5world5ChunkE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src5world5Chunk(param0, param1, param2, param3, param4, param5) {
  this.cx = param0;
  this.cz = param1;
  this.blocks = param2;
  this.meta = param3;
  this.light = param4;
  this.dirty = param5;
}
function _M0TP49hoskinson11selunecraft3src5world5World(param0, param1, param2, param3, param4, param5) {
  this.seed = param0;
  this.chunks = param1;
  this.dirty_list = param2;
  this.update_queue = param3;
  this.update_head = param4;
  this.update_queued = param5;
}
function _M0TPB9ArrayViewGUibEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB5ArrayGUiiEE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src5world17FallingBlockSpawnE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src5world17FallingBlockSpawn(param0, param1, param2, param3, param4) {
  this.x = param0;
  this.y = param1;
  this.z = param2;
  this.block_id = param3;
  this.meta = param4;
}
function _M0TP49hoskinson11selunecraft3src7physics6Player(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17, param18, param19) {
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
  this.highest_air_y = param17;
  this.fall_distance = param18;
  this.last_landed_fall = param19;
}
function _M0TP49hoskinson11selunecraft3src8survival6Vitals(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10) {
  this.health = param0;
  this.hunger = param1;
  this.oxygen = param2;
  this.dead = param3;
  this.death_cause = param4;
  this.hunger_timer_ms = param5;
  this.regen_timer_ms = param6;
  this.starve_timer_ms = param7;
  this.oxygen_drain_ms = param8;
  this.oxygen_refill_ms = param9;
  this.drown_timer_ms = param10;
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(param0, param1, param2, param3, param4, param5) {
  this.item = param0;
  this.count = param1;
  this.durability = param2;
  this.x = param3;
  this.y = param4;
  this.z = param5;
}
function _M0TP49hoskinson11selunecraft3src8survival8SkyState(param0, param1) {
  this.tod = param0;
  this.lunar_phase = param1;
}
function _M0TP49hoskinson11selunecraft3src8survival6Recipe(param0, param1, param2, param3, param4) {
  this.id = param0;
  this.kind = param1;
  this.output = param2;
  this.output_count = param3;
  this.needs_table = param4;
}
function _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(param0, param1, param2) {
  this._0 = param0;
  this._1 = param1;
  this._2 = param2;
}
_M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped.prototype.$tag = 0;
function _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind9Shapeless(param0) {
  this._0 = param0;
}
_M0DTP49hoskinson11selunecraft3src8survival10RecipeKind9Shapeless.prototype.$tag = 1;
function _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival6RecipeE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival6ItemIdE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src8survival13BreakProgress(param0, param1, param2, param3, param4, param5, param6) {
  this.active = param0;
  this.bx = param1;
  this.by = param2;
  this.bz = param3;
  this.elapsed_ms = param4;
  this.required_ms = param5;
  this.stage = param6;
}
function _M0TP49hoskinson11selunecraft3src8survival9Inventory(param0, param1, param2) {
  this.slots = param0;
  this.cursor = param1;
  this.craft_grid = param2;
}
function _M0TP49hoskinson11selunecraft3src8survival7Furnace(param0, param1, param2, param3, param4, param5, param6, param7) {
  this.input = param0;
  this.fuel = param1;
  this.output = param2;
  this.burn_left_ms = param3;
  this.burn_total_ms = param4;
  this.progress_ms = param5;
  this.state = param6;
  this.alloy_primed = param7;
}
function _M0TP49hoskinson11selunecraft3src8survival12FurnaceStore(param0) {
  this.furnaces = param0;
}
function _M0TPB9ArrayViewGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TP49hoskinson11selunecraft3src8survival9Container(param0) {
  this.slots = param0;
}
function _M0TP49hoskinson11selunecraft3src8survival14ContainerStore(param0) {
  this.chests = param0;
}
function _M0TPB9ArrayViewGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TP49hoskinson11selunecraft3src8entities11EntityWorld(param0, param1, param2, param3, param4, param5, param6, param7) {
  this.mobs = param0;
  this.items = param1;
  this.falling = param2;
  this.rng = param3;
  this.mob_count = param4;
  this.item_count = param5;
  this.falling_count = param6;
  this.spawn_timer_ms = param7;
}
function _M0TP49hoskinson11selunecraft3src8entities3Mob(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17) {
  this.kind = param0;
  this.x = param1;
  this.y = param2;
  this.z = param3;
  this.vx = param4;
  this.vy = param5;
  this.vz = param6;
  this.yaw = param7;
  this.health = param8;
  this.ai = param9;
  this.invuln_ms = param10;
  this.state_timer_ms = param11;
  this.attack_cd_ms = param12;
  this.burn_timer_ms = param13;
  this.burning = param14;
  this.is_small = param15;
  this.anim = param16;
  this.last_astar_nodes = param17;
}
function _M0TP49hoskinson11selunecraft3src8entities10ItemEntity(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9) {
  this.item = param0;
  this.count = param1;
  this.durability = param2;
  this.x = param3;
  this.y = param4;
  this.z = param5;
  this.vx = param6;
  this.vy = param7;
  this.vz = param8;
  this.age_ms = param9;
}
function _M0TP49hoskinson11selunecraft3src8entities12FallingBlock(param0, param1, param2, param3, param4, param5) {
  this.block_id = param0;
  this.meta = param1;
  this.x = param2;
  this.y = param3;
  this.z = param4;
  this.tick_acc_ms = param5;
}
function _M0TP49hoskinson11selunecraft3src8entities9AudioHint(param0, param1, param2, param3) {
  this.cue = param0;
  this.x = param1;
  this.y = param2;
  this.z = param3;
}
function _M0TP49hoskinson11selunecraft3src8entities8PathStep(param0, param1, param2, param3, param4) {
  this.found = param0;
  this.next_x = param1;
  this.next_y = param2;
  this.next_z = param3;
  this.nodes_expanded = param4;
}
function _M0TPB9ArrayViewGUiiEE(param0, param1, param2) {
  this.buf = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src8entities9AudioHintE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src6mesher9ChunkMesh(param0, param1, param2, param3, param4, param5, param6, param7, param8) {
  this.cx = param0;
  this.cz = param1;
  this.solid = param2;
  this.water = param3;
  this.glass = param4;
  this.cutout = param5;
  this.glass_quads = param6;
  this.cutout_quads = param7;
  this.quad_count = param8;
}
function _M0TPB5ArrayGdE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
var _M0FP49hoskinson11selunecraft3src3web14js__f32__empty = () => new Float32Array(0);
function _M0TP49hoskinson11selunecraft3src3web11EngineState(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9, param10, param11, param12, param13, param14, param15, param16, param17, param18, param19, param20, param21, param22) {
  this.world = param0;
  this.player = param1;
  this.mode = param2;
  this.difficulty = param3;
  this.vitals = param4;
  this.inv = param5;
  this.chests = param6;
  this.furnaces = param7;
  this.mining = param8;
  this.sky = param9;
  this.entities = param10;
  this.rng = param11;
  this.break_held = param12;
  this.open_screen = param13;
  this.open_pos = param14;
  this.tick_acc_ms = param15;
  this.spawn_grace_ms = param16;
  this.has_seen_night = param17;
  this.audio_queue = param18;
  this.last_bin_solid = param19;
  this.last_bin_water = param20;
  this.last_bin_glass = param21;
  this.last_bin_cutout = param22;
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src3web10AudioEventE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function $i64_trunc_f64(a) {
  if (Number.isNaN(a)) return 0n;
  if (a >= 9223372036854775807) return 9223372036854775807n;
  if (a <= -9223372036854775808) return 9223372036854775808n;
  return BigInt.asUintN(64, BigInt(Math.trunc(a)));
}
function _M0TP49hoskinson11selunecraft3src8survival8BlockPos(param0, param1, param2) {
  this.x = param0;
  this.y = param1;
  this.z = param2;
}
var _M0FP49hoskinson11selunecraft3src3web20js__f32__from__fixed = (a) => new Float32Array(a);
function _M0TP49hoskinson11selunecraft3src3web10AudioEvent(param0, param1, param2, param3) {
  this.cue = param0;
  this.x = param1;
  this.y = param2;
  this.z = param3;
}
var _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger = { method_0: _M0IPB13StringBuilderPB6Logger13write__string, method_1: _M0IP016_24default__implPB6Logger16write__substringGRPB13StringBuilderE, method_2: _M0IPB13StringBuilderPB6Logger11write__view, method_3: _M0IPB13StringBuilderPB6Logger11write__char, method_4: _M0IP016_24default__implPB6Logger28write__string__interpolationGRPB13StringBuilderE, method_5: _M0IP016_24default__implPB6Logger5writeGRPB13StringBuilderE };
var _M0FPB18double__max__value = $i64_reinterpret_f64(9218868437227405311n);
var _M0FPB18double__min__value = $i64_reinterpret_f64(18442240474082181119n);
var _M0MPB4Iter4nextN6constrS369GURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE = 0;
var _M0MPB4Iter4nextN6constrS370GURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE = 0;
var _M0MPB4Iter4IterN6constrS389GURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE = 0;
var _M0FPC16double14not__a__number = $i64_reinterpret_f64(9221120237041090561n);
var _M0FPC16double8infinity = $i64_reinterpret_f64(9218868437227405312n);
var _M0FPC16double13neg__infinity = $i64_reinterpret_f64(18442240474082181120n);
var _M0FPC28internal7strconv15range__err__str = "value out of range";
var _M0FPC28internal7strconv16syntax__err__str = "invalid syntax";
var _M0FPC28internal7strconv17min__19digit__int = 1000000000000000000n;
var _M0FPC28internal7strconv27eisel__lemire__pow10__table = [18054884314459144840n, 1671618768450675795n, 11284302696536965525n, 1044761730281672372n, 14105378370671206906n, 5917638181279478369n, 17631722963339008632n, 16620419763454123769n, 11019826852086880395n, 10387762352158827356n, 13774783565108600494n, 8373016921771146291n, 17218479456385750618n, 1242899115359157055n, 10761549660241094136n, 5388497965526861063n, 13451937075301367670n, 6735622456908576329n, 16814921344126709587n, 17642900107990496220n, 10509325840079193492n, 8720969558280366185n, 13136657300098991865n, 10901211947850457732n, 16420821625123739831n, 18238200953240460069n, 10263013515702337394n, 18316404623416369399n, 12828766894627921743n, 13672133742415685941n, 16035958618284902179n, 12478481159592219522n, 10022474136428063862n, 5493207715531443249n, 12528092670535079827n, 16089881681269079869n, 15660115838168849784n, 15500666083158961933n, 9787572398855531115n, 9687916301974351208n, 12234465498569413894n, 7498209359040551106n, 15293081873211767368n, 149389661945913074n, 9558176170757354605n, 93368538716195671n, 11947720213446693256n, 4728396691822632493n, 14934650266808366570n, 5910495864778290617n, 9334156416755229106n, 8305745933913819539n, 11667695520944036383n, 1158810380537498616n, 14584619401180045478n, 15283571030954036982n, 18230774251475056848n, 9881091751837770420n, 11394233907171910530n, 6175682344898606512n, 14242792383964888162n, 16942974967978033949n, 17803490479956110203n, 11955346673117766628n, 11127181549972568877n, 5166248661484910190n, 13908976937465711096n, 11069496845283525642n, 17386221171832138870n, 13836871056604407053n, 10866388232395086794n, 4036358391950366504n, 13582985290493858492n, 14268820026792733938n, 16978731613117323115n, 17836025033490917422n, 10611707258198326947n, 8841672636718129437n, 13264634072747908684n, 6440404777470273892n, 16580792590934885855n, 8050505971837842365n, 10362995369334303659n, 11949095260039733334n, 12953744211667879574n, 10324683056622278764n, 16192180264584849468n, 3682481783923072647n, 10120112665365530917n, 11524923151806696212n, 12650140831706913647n, 571095884476206553n, 15812676039633642058n, 14548927910877421904n, 9882922524771026286n, 13704765962725776594n, 12353653155963782858n, 7907585416552444934n, 15442066444954728573n, 661109733835780360n, 9651291528096705358n, 2719036592861056677n, 12064114410120881697n, 12622167777931096654n, 15080143012651102122n, 1942651667131707105n, 9425089382906938826n, 5825843310384704845n, 11781361728633673532n, 16505676174835656864n, 14726702160792091916n, 2185351144835019464n, 18408377700990114895n, 2731688931043774330n, 11505236063118821809n, 8624834609543440812n, 14381545078898527261n, 15392729280356688919n, 17976931348623159077n, 5405853545163697437n, 11235582092889474423n, 5684501474941004850n, 14044477616111843029n, 2493940825248868159n, 17555597020139803786n, 7729112049988473103n, 10972248137587377366n, 9442381049670183593n, 13715310171984221708n, 2579604275232953683n, 17144137714980277135n, 3224505344041192104n, 10715086071862673209n, 8932844867666826921n, 13393857589828341511n, 15777742103010921555n, 16742321987285426889n, 15110491610336264040n, 10463951242053391806n, 2526528228819083169n, 13079939052566739757n, 12381532322878629770n, 16349923815708424697n, 1641857348316123500n, 10218702384817765435n, 12555375888766046947n, 12773377981022206794n, 11082533842530170780n, 15966722476277758493n, 4629795266307937667n, 9979201547673599058n, 5199465050656154994n, 12474001934591998822n, 15722703350174969551n, 15592502418239998528n, 10430007150863936130n, 9745314011399999080n, 6518754469289960081n, 12181642514249998850n, 8148443086612450102n, 15227053142812498563n, 962181821410786819n, 9516908214257811601n, 16742264702877599426n, 11896135267822264502n, 7092772823314835570n, 14870169084777830627n, 18089338065998320271n, 9293855677986144142n, 8999993282035256217n, 11617319597482680178n, 2026619565689294464n, 14521649496853350222n, 11756646493966393888n, 18152061871066687778n, 5472436080603216552n, 11345038669416679861n, 8031958568804398249n, 14181298336770849826n, 14651634229432885715n, 17726622920963562283n, 9091170749936331336n, 11079139325602226427n, 3376138709496513133n, 13848924157002783033n, 18055231442152805128n, 17311155196253478792n, 8733981247408842698n, 10819471997658424245n, 5458738279630526686n, 13524339997073030306n, 11435108867965546262n, 16905424996341287883n, 5070514048102157020n, 10565890622713304927n, 863228270850154185n, 13207363278391631158n, 14914093393844856443n, 16509204097989538948n, 9419244705451294746n, 10318252561243461842n, 15110399977761835024n, 12897815701554327303n, 9664627935347517973n, 16122269626942909129n, 7469098900757009562n, 10076418516839318205n, 16197401859041600736n, 12595523146049147757n, 6411694268519837208n, 15744403932561434696n, 12626303854077184414n, 9840252457850896685n, 7891439908798240259n, 12300315572313620856n, 14475985904425188227n, 15375394465392026070n, 18094982380531485284n, 9609621540870016294n, 6697677969404790399n, 12012026926087520367n, 17595469498610763806n, 15015033657609400459n, 17382650854836066854n, 9384396036005875287n, 8558313775058847832n, 11730495045007344109n, 6086206200396171886n, 14663118806259180136n, 12219443768922602761n, 18328898507823975170n, 15274304711153253452n, 11455561567389984481n, 14158126462898171311n, 14319451959237480602n, 3862600023340550427n, 17899314949046850752n, 14051622066030463842n, 11187071843154281720n, 8782263791269039901n, 13983839803942852150n, 10977829739086299876n, 17479799754928565188n, 4498915137003099037n, 10924874846830353242n, 12035193997481712706n, 13656093558537941553n, 5820620459997365075n, 17070116948172426941n, 11887461593424094248n, 10668823092607766838n, 9735506505103752857n, 13336028865759708548n, 2946011094524915263n, 16670036082199635685n, 3682513868156144079n, 10418772551374772303n, 4607414176811284001n, 13023465689218465379n, 1147581702586717097n, 16279332111523081723n, 15269535183515560084n, 10174582569701926077n, 7237616480483531100n, 12718228212127407596n, 13658706619031801779n, 15897785265159259495n, 17073383273789752224n, 9936115790724537184n, 17588393573759676996n, 12420144738405671481n, 3538747893490044629n, 15525180923007089351n, 9035120885289943691n, 9703238076879430844n, 12564479580947296663n, 12129047596099288555n, 15705599476184120828n, 15161309495124110694n, 15020313326802763131n, 9475818434452569184n, 4776009810824339053n, 11844773043065711480n, 5970012263530423816n, 14805966303832139350n, 7462515329413029771n, 9253728939895087094n, 52386062455755702n, 11567161174868858867n, 9288854614924470436n, 14458951468586073584n, 6999382250228200141n, 18073689335732591980n, 8749227812785250177n, 11296055834832869987n, 14691639419845557168n, 14120069793541087484n, 13752863256379558556n, 17650087241926359355n, 17191079070474448196n, 11031304526203974597n, 8438581409832836170n, 13789130657754968246n, 15159912780718433117n, 17236413322193710308n, 9726518939043265588n, 10772758326371068942n, 15302446373756816800n, 13465947907963836178n, 9904685930341245193n, 16832434884954795223n, 3157485376071780683n, 10520271803096747014n, 8890957387685944783n, 13150339753870933768n, 1890324697752655170n, 16437924692338667210n, 2362905872190818963n, 10273702932711667006n, 6088502188546649756n, 12842128665889583757n, 16833999772538088003n, 16052660832361979697n, 7207441660390446292n, 10032913020226237310n, 16033866083812498692n, 12541141275282796638n, 10818960567910847557n, 15676426594103495798n, 4300328673033783639n, 9797766621314684873n, 16522763475928278486n, 12247208276643356092n, 6818396289628184396n, 15309010345804195115n, 8522995362035230495n, 9568131466127621947n, 3021029092058325107n, 11960164332659527433n, 17611344420355070096n, 14950205415824409292n, 8179122470161673908n, 9343878384890255807n, 14335323580705822000n, 11679847981112819759n, 13307468457454889596n, 14599809976391024699n, 12022649553391224092n, 18249762470488780874n, 10416625923311642211n, 11406101544055488046n, 11122077220497164286n, 14257626930069360058n, 4679224488766679549n, 17822033662586700072n, 15072402647813125244n, 11138771039116687545n, 9420251654883203278n, 13923463798895859431n, 16387000587031392001n, 17404329748619824289n, 15872064715361852097n, 10877706092887390181n, 3002511419460075705n, 13597132616109237726n, 8364825292752482535n, 16996415770136547158n, 1232659579085827361n, 10622759856335341973n, 14605470292210805812n, 13278449820419177467n, 4421779809981343554n, 16598062275523971834n, 915538744049291538n, 10373788922202482396n, 5183897733458195115n, 12967236152753102995n, 6479872166822743894n, 16209045190941378744n, 3488154190101041964n, 10130653244338361715n, 2180096368813151227n, 12663316555422952143n, 16560178516298602746n, 15829145694278690179n, 16088537126945865529n, 9893216058924181362n, 7749492695127472003n, 12366520073655226703n, 463493832054564196n, 15458150092069033378n, 14414425345350368957n, 9661343807543145861n, 13620701859271368502n, 12076679759428932327n, 3190819268807046916n, 15095849699286165408n, 17823582141290972357n, 9434906062053853380n, 11139738838306857723n, 11793632577567316725n, 13924673547883572154n, 14742040721959145907n, 3570783879572301480n, 18427550902448932383n, 18298537904747540562n, 11517219314030582739n, 18354115218108294707n, 14396524142538228424n, 18330958004207980480n, 17995655178172785531n, 4466953431550423984n, 11247284486357990957n, 486002885505321038n, 14059105607947488696n, 5219189625309039202n, 17573882009934360870n, 6523987031636299002n, 10983676256208975543n, 17912549950054850588n, 13729595320261219429n, 17779001419141175331n, 17161994150326524287n, 8388693718644305452n, 10726246343954077679n, 12160462601793772764n, 13407807929942597099n, 10588892233814828051n, 16759759912428246374n, 8624429273841147159n, 10474849945267653984n, 778582277723329070n, 13093562431584567480n, 973227847154161338n, 16366953039480709350n, 1216534808942701673n, 10229345649675443343n, 14595392310871352257n, 12786682062094304179n, 13632554370161802418n, 15983352577617880224n, 12429006944274865118n, 9989595361011175140n, 7768129340171790699n, 12486994201263968925n, 9710161675214738374n, 15608742751579961156n, 16749388112445810871n, 9755464219737475723n, 1244995533423855986n, 12194330274671844653n, 15391302472061983695n, 15242912843339805817n, 5404070034795315907n, 9526820527087378635n, 14906758817815542202n, 11908525658859223294n, 14021762503842039848n, 14885657073574029118n, 8303831092947774002n, 9303535670983768199n, 578208414664970847n, 11629419588729710248n, 14557818573613377271n, 14536774485912137810n, 18197273217016721589n, 18170968107390172263n, 13523219484416126178n, 11356855067118857664n, 15369541205401160717n, 14196068833898572081n, 765182433041899281n, 17745086042373215101n, 5568164059729762005n, 11090678776483259438n, 5785945546544795205n, 13863348470604074297n, 16455803970035769814n, 17329185588255092872n, 6734696907262548556n, 10830740992659433045n, 4209185567039092847n, 13538426240824291306n, 9873167977226253963n, 16923032801030364133n, 3118087934678041646n, 10576895500643977583n, 4254647968387469981n, 13221119375804971979n, 706623942056949572n, 16526399219756214973n, 14718337982853350677n, 10328999512347634358n, 11504804248497038125n, 12911249390434542948n, 5157633273766521849n, 16139061738043178685n, 6447041592208152311n, 10086913586276986678n, 6335244004343789146n, 12608641982846233347n, 17142427042284512241n, 15760802478557791684n, 16816347784428252397n, 9850501549098619803n, 1286845328412881940n, 12313126936373274753n, 15443614715798266137n, 15391408670466593442n, 5469460339465668959n, 9619630419041620901n, 8030098730593431003n, 12024538023802026126n, 14649309431669176658n, 15030672529752532658n, 9088264752731695015n, 9394170331095332911n, 10291851488884697288n, 11742712913869166139n, 8253128342678483706n, 14678391142336457674n, 5704724409920716729n, 18347988927920572092n, 16354277549255671720n, 11467493079950357558n, 998051431430019017n, 14334366349937946947n, 10470936326142299579n, 17917957937422433684n, 8476984389250486570n, 11198723710889021052n, 14521487280136329914n, 13998404638611276315n, 18151859100170412392n, 17498005798264095394n, 18078137856785627587n, 10936253623915059621n, 15910522178918405146n, 13670317029893824527n, 6053094668365842720n, 17087896287367280659n, 2954682317029915496n, 10679935179604550411n, 17987577512639554849n, 13349918974505688014n, 17872785872372055657n, 16687398718132110018n, 13117610303610293764n, 10429624198832568761n, 12810192458183821506n, 13037030248540710952n, 2177682517447613171n, 16296287810675888690n, 2722103146809516464n, 10185179881672430431n, 6313000485183335694n, 12731474852090538039n, 3279564588051781713n, 15914343565113172548n, 17934513790346890853n, 9946464728195732843n, 1985699082112030975n, 12433080910244666053n, 16317181907922202431n, 15541351137805832567n, 6561419329620589327n, 9713344461128645354n, 11018416108653950185n, 12141680576410806693n, 4549648098962661924n, 15177100720513508366n, 10298746142130715309n, 9485687950320942729n, 1825030320404309164n, 11857109937901178411n, 6892973918932774359n, 14821387422376473014n, 4004531380238580045n, 9263367138985295633n, 16337890167931276240n, 11579208923731619542n, 6587304654631931588n, 14474011154664524427n, 17457502855144690293n, 18092513943330655534n, 17210192550503474962n, 11307821214581659709n, 6144684325637283947n, 14134776518227074636n, 12292541425473992838n, 17668470647783843295n, 15365676781842491048n, 11042794154864902059n, 16521077016292638761n, 13803492693581127574n, 16039660251938410547n, 17254365866976409468n, 10826203278068237376n, 10783978666860255917n, 15989749085647424168n, 13479973333575319897n, 6152128301777116498n, 16849966666969149871n, 12301846395648783526n, 10531229166855718669n, 14606183024921571560n, 13164036458569648337n, 4422670725869800738n, 16455045573212060421n, 10140024425764638826n, 10284403483257537763n, 8643358275316593218n, 12855504354071922204n, 6192511825718353619n, 16069380442589902755n, 7740639782147942024n, 10043362776618689222n, 2532056854628769813n, 12554203470773361527n, 12388443105140738074n, 15692754338466701909n, 10873867862998534689n, 9807971461541688693n, 9102010423587778132n, 12259964326927110866n, 15989199047912110569n, 15324955408658888583n, 10763126773035362404n, 9578097130411805364n, 13644483260788183358n, 11972621413014756705n, 17055604075985229198n, 14965776766268445882n, 7484447039699372786n, 9353610478917778676n, 9289465418239495895n, 11692013098647223345n, 11611831772799369869n, 14615016373309029182n, 679731660717048624n, 18268770466636286477n, 10073036612751086588n, 11417981541647679048n, 8601490892183123069n, 14272476927059598810n, 10751863615228903837n, 17840596158824498513n, 4216457482181353988n, 11150372599265311570n, 14164500972431816002n, 13937965749081639463n, 8482254178684994195n, 17422457186352049329n, 5991131704928854840n, 10889035741470030830n, 15273672361649004035n, 13611294676837538538n, 9868718415206479236n, 17014118346046923173n, 3112525982153323237n, 10633823966279326983n, 4251171748059520975n, 13292279957849158729n, 702278666647013314n, 16615349947311448411n, 5489534351736154547n, 10384593717069655257n, 1125115960621402640n, 12980742146337069071n, 6018080969204141204n, 16225927682921336339n, 2910915193077788601n, 10141204801825835211n, 17960223060169475539n, 12676506002282294014n, 17838592806784456520n, 15845632502852867518n, 13074868971625794843n, 9903520314283042199n, 3560107088838733872n, 12379400392853802748n, 18285191916330581053n, 15474250491067253436n, 4409745821703674700n, 9671406556917033397n, 11979463175419572495n, 12089258196146291747n, 1139270913992301907n, 15111572745182864683n, 15259146697772541096n, 9444732965739290427n, 7231123676894144233n, 11805916207174113034n, 4427218577690292387n, 14757395258967641292n, 14757395258967641292n, 9223372036854775808n, 0n, 11529215046068469760n, 0n, 14411518807585587200n, 0n, 18014398509481984000n, 0n, 11258999068426240000n, 0n, 14073748835532800000n, 0n, 17592186044416000000n, 0n, 10995116277760000000n, 0n, 13743895347200000000n, 0n, 17179869184000000000n, 0n, 10737418240000000000n, 0n, 13421772800000000000n, 0n, 16777216000000000000n, 0n, 10485760000000000000n, 0n, 13107200000000000000n, 0n, 16384000000000000000n, 0n, 10240000000000000000n, 0n, 12800000000000000000n, 0n, 16000000000000000000n, 0n, 10000000000000000000n, 0n, 12500000000000000000n, 0n, 15625000000000000000n, 0n, 9765625000000000000n, 0n, 12207031250000000000n, 0n, 15258789062500000000n, 0n, 9536743164062500000n, 0n, 11920928955078125000n, 0n, 14901161193847656250n, 0n, 9313225746154785156n, 4611686018427387904n, 11641532182693481445n, 5764607523034234880n, 14551915228366851806n, 11817445422220181504n, 18189894035458564758n, 5548434740920451072n, 11368683772161602973n, 17302829768357445632n, 14210854715202003717n, 7793479155164643328n, 17763568394002504646n, 14353534962383192064n, 11102230246251565404n, 4359273333062107136n, 13877787807814456755n, 5449091666327633920n, 17347234759768070944n, 2199678564482154496n, 10842021724855044340n, 1374799102801346560n, 13552527156068805425n, 1718498878501683200n, 16940658945086006781n, 6759809616554491904n, 10587911840678754238n, 6530724019560251392n, 13234889800848442797n, 17386777061305090048n, 16543612251060553497n, 7898413271349198848n, 10339757656912845935n, 16465723340661719040n, 12924697071141057419n, 15970468157399760896n, 16155871338926321774n, 15351399178322313216n, 10097419586828951109n, 4982938468024057856n, 12621774483536188886n, 10840359103457460224n, 15777218104420236108n, 4327076842467049472n, 9860761315262647567n, 11927795063396681728n, 12325951644078309459n, 10298057810818464256n, 15407439555097886824n, 8260886245095692416n, 9629649721936179265n, 5163053903184807760n, 12037062152420224081n, 11065503397408397604n, 15046327690525280101n, 18443565265187884909n, 9403954806578300063n, 13833071299956122020n, 11754943508222875079n, 12679653106517764621n, 14693679385278593849n, 11237880364719817872n, 18367099231598242312n, 212292400617608628n, 11479437019748901445n, 132682750386005392n, 14349296274686126806n, 4777539456409894645n, 17936620343357658507n, 15195296357367144114n, 11210387714598536567n, 7191217214140771119n, 14012984643248170709n, 4377335499248575995n, 17516230804060213386n, 10083355392488107898n, 10947644252537633366n, 10913783138732455340n, 13684555315672041708n, 4418856886560793367n, 17105694144590052135n, 5523571108200991709n, 10691058840368782584n, 10369760970266701674n, 13363823550460978230n, 12962201212833377092n, 16704779438076222788n, 6979379479186945558n, 10440487148797639242n, 13585484211346616781n, 13050608935997049053n, 7758483227328495169n, 16313261169996311316n, 14309790052588006865n, 10195788231247694572n, 18166990819722280098n, 12744735289059618216n, 4261994450943298507n, 15930919111324522770n, 5327493063679123134n, 9956824444577826731n, 7941369183226839863n, 12446030555722283414n, 5315025460606161924n, 15557538194652854267n, 15867153862612478214n, 9723461371658033917n, 7611128154919104931n, 12154326714572542396n, 14125596212076269068n, 15192908393215677995n, 17656995265095336336n, 9495567745759798747n, 8729779031470891258n, 11869459682199748434n, 6300537770911226168n, 14836824602749685542n, 17099044250493808518n, 9273015376718553464n, 6075216638131242420n, 11591269220898191830n, 7594020797664053025n, 14489086526122739788n, 269153960225290473n, 18111358157653424735n, 336442450281613091n, 11319598848533390459n, 7127805559067090038n, 14149498560666738074n, 4298070930406474644n, 17686873200833422592n, 14595960699862869113n, 11054295750520889120n, 9122475437414293195n, 13817869688151111400n, 11403094296767866494n, 17272337110188889250n, 14253867870959833118n, 10795210693868055781n, 13520353437777283602n, 13494013367335069727n, 3065383741939440791n, 16867516709168837158n, 17666787732706464701n, 10542197943230523224n, 6430056314514152534n, 13177747429038154030n, 8037570393142690668n, 16472184286297692538n, 823590954573587527n, 10295115178936057836n, 5126430365035880108n, 12868893973670072295n, 6408037956294850135n, 16086117467087590369n, 3398361426941174765n, 10053823416929743980n, 13653190937906703988n, 12567279271162179975n, 17066488672383379985n, 15709099088952724969n, 16721424822051837077n, 9818186930595453106n, 3533361486141316317n, 12272733663244316382n, 13640073894531421205n, 15340917079055395478n, 7826720331309500698n, 9588073174409622174n, 280014188641050032n, 11985091468012027717n, 9573389772656088348n, 14981364335015034646n, 16578423234247498339n, 9363352709384396654n, 5749828502977298558n, 11704190886730495817n, 16410657665576399005n, 14630238608413119772n, 6678264026688335045n, 18287798260516399715n, 8347830033360418806n, 11429873912822749822n, 2911550761636567802n, 14287342391028437277n, 12862810488900485560n, 17859177988785546597n, 2243455055843443238n, 11161986242990966623n, 3708002419115845976n, 13952482803738708279n, 23317005467419566n, 17440603504673385348n, 13864204312116438170n, 10900377190420865842n, 17888499731927549664n, 13625471488026082303n, 13137252628054661272n, 17031839360032602879n, 11809879766640938686n, 10644899600020376799n, 14298703881791668535n, 13306124500025470999n, 13261693833812197764n, 16632655625031838749n, 11965431273837859301n, 10395409765644899218n, 9784237555362356015n, 12994262207056124023n, 3006924907348169211n, 16242827758820155028n, 17593714189467375226n, 10151767349262596893n, 1772699331562333708n, 12689709186578246116n, 6827560182880305039n, 15862136483222807645n, 8534450228600381299n, 9913835302014254778n, 7639874402088932264n, 12392294127517818473n, 326470965756389522n, 15490367659397273091n, 5019774725622874806n, 9681479787123295682n, 831516194300602802n, 12101849733904119602n, 10262767279730529310n, 15127312167380149503n, 3605087062808385830n, 9454570104612593439n, 9170708441896323000n, 11818212630765741799n, 6851699533943015846n, 14772765788457177249n, 3952938399001381903n, 9232978617785735780n, 13999801545444333449n, 11541223272232169725n, 17499751931805416812n, 14426529090290212157n, 8039631859474607303n, 18033161362862765196n, 14661225842770647033n, 11270725851789228247n, 18386638188586430203n, 14088407314736535309n, 18371611717305649850n, 17610509143420669137n, 9129456591349898601n, 11006568214637918210n, 17235125415662156385n, 13758210268297397763n, 12320534732722919674n, 17197762835371747204n, 10788982397476261688n, 10748601772107342002n, 15966486035277439363n, 13435752215134177503n, 10734735507242023396n, 16794690268917721879n, 8806733365625141341n, 10496681418073576174n, 12421737381156795194n, 13120851772591970218n, 6303799689591218185n, 16401064715739962772n, 17103121648843798539n, 10250665447337476733n, 1466078993672598279n, 12813331809171845916n, 6444284760518135752n, 16016664761464807395n, 8055355950647669691n, 10010415475915504622n, 2728754459941099604n, 12513019344894380777n, 12634315111781150314n, 15641274181117975972n, 1957835834444274180n, 9775796363198734982n, 10447019433382447170n, 12219745453998418728n, 3835402254873283155n, 15274681817498023410n, 4794252818591603944n, 9546676135936264631n, 7608094030047140369n, 11933345169920330789n, 4898431519131537557n, 14916681462400413486n, 10734725417341809851n, 9322925914000258429n, 2097517367411243253n, 11653657392500323036n, 7233582727691441970n, 14567071740625403795n, 9041978409614302462n, 18208839675781754744n, 6690786993590490174n, 11380524797363596715n, 4181741870994056359n, 14225655996704495894n, 615491320315182544n, 17782069995880619867n, 9992736187248753989n, 11113793747425387417n, 3939617107816777291n, 13892242184281734271n, 9536207403198359517n, 17365302730352167839n, 7308573235570561493n, 10853314206470104899n, 11485387299872682789n, 13566642758087631124n, 9745048106413465582n, 16958303447609538905n, 12181310133016831978n, 10598939654755961816n, 695789805494438130n, 13248674568444952270n, 869737256868047663n, 16560843210556190337n, 10310543607939835386n, 10350527006597618960n, 17973304801030866876n, 12938158758247023701n, 4019886927579031980n, 16172698447808779626n, 9636544677901177879n, 10107936529880487266n, 10634526442115624078n, 12634920662350609083n, 4069786015789754290n, 15793650827938261354n, 475546501309804958n, 9871031767461413346n, 4908902581746016003n, 12338789709326766682n, 15359500264037295811n, 15423487136658458353n, 9976003293191843956n, 9639679460411536470n, 17764217104313372233n, 12049599325514420588n, 12981899343536939483n, 15061999156893025735n, 16227374179421174354n, 9413749473058141084n, 17059637889779315827n, 11767186841322676356n, 2877803288514593168n, 14708983551653345445n, 3597254110643241460n, 18386229439566681806n, 9108253656731439729n, 11491393399729176129n, 1080972517029761926n, 14364241749661470161n, 5962901664714590312n, 17955302187076837701n, 12065313099320625794n, 11222063866923023563n, 9846663696289085073n, 14027579833653779454n, 7696643601933968437n, 17534474792067224318n, 397432465562684739n, 10959046745042015198n, 14083453346258841674n, 13698808431302518998n, 8380944645968776284n, 17123510539128148748n, 1252808770606194547n, 10702194086955092967n, 10006377518483647400n, 13377742608693866209n, 7896285879677171346n, 16722178260867332761n, 14482043368023852087n, 10451361413042082976n, 2133748077373825698n, 13064201766302603720n, 2667185096717282123n, 16330252207878254650n, 3333981370896602653n, 10206407629923909156n, 6695424375237764562n, 12758009537404886445n, 8369280469047205703n, 15947511921756108056n, 15073286604736395033n, 9967194951097567535n, 9420804127960246895n, 12458993688871959419n, 7164319141522920715n, 15573742111089949274n, 4343712908476262990n, 9733588819431218296n, 7326506586225052273n, 12166986024289022870n, 9158133232781315341n, 15208732530361278588n, 2224294504121868368n, 9505457831475799117n, 10613556101930943538n, 11881822289344748896n, 17878631145841067327n, 14852277861680936121n, 3901544858591782542n, 9282673663550585075n, 13967680582688333849n, 11603342079438231344n, 12847914709933029407n, 14504177599297789180n, 16059893387416286759n, 18130221999122236476n, 1628122660560806833n, 11331388749451397797n, 10240948699705280078n, 14164235936814247246n, 17412871893058988002n, 17705294921017809058n, 12542717829468959195n, 11065809325636130661n, 12450884661845487401n, 13832261657045163327n, 1728547772024695539n, 17290327071306454158n, 15995742770313033136n, 10806454419566533849n, 5385653213018257806n, 13508068024458167311n, 11343752534700210161n, 16885085030572709139n, 9568004649947874797n, 10553178144107943212n, 3674159897003727796n, 13191472680134929015n, 4592699871254659745n, 16489340850168661269n, 1129188820640936778n, 10305838031355413293n, 3011586022114279438n, 12882297539194266616n, 8376168546070237202n, 16102871923992833270n, 10470210682587796502n, 10064294952495520794n, 1932195658189984910n, 12580368690619400992n, 11638616609592256945n, 15725460863274251240n, 14548270761990321182n, 9828413039546407025n, 9092669226243950738n, 12285516299433008781n, 15977522551232326327n, 15356895374291260977n, 6136845133758244197n, 9598059608932038110n, 15364743254667372383n, 11997574511165047638n, 9982557031479439671n, 14996968138956309548n, 3254824252494523781n, 9373105086847693467n, 11257637194663853171n, 11716381358559616834n, 9460360474902428559n, 14645476698199521043n, 2602078556773259891n, 18306845872749401303n, 17087656251248738576n, 11441778670468375814n, 17597314184671543466n, 14302223338085469768n, 12773270693984653525n, 17877779172606837210n, 15966588367480816906n, 11173611982879273256n, 14590803748102898470n, 13967014978599091570n, 18238504685128623088n, 17458768723248864463n, 13574758819556003052n, 10911730452030540289n, 15401753289863583763n, 13639663065038175362n, 5417133557047315992n, 17049578831297719202n, 15994788983163920798n, 10655986769561074501n, 14608429132904838403n, 13319983461951343127n, 4425478360848884291n, 16649979327439178909n, 920161932633717460n, 10406237079649486818n, 2880944217109767365n, 13007796349561858522n, 12824552308241985014n, 16259745436952323153n, 6807318348447705459n, 10162340898095201970n, 15783789013848285672n, 12702926122619002463n, 10506364230455581282n, 15878657653273753079n, 8521269269642088699n, 9924161033296095674n, 12243322321167387293n, 12405201291620119593n, 6080780864604458308n, 15506501614525149491n, 12212662099182960789n, 9691563509078218432n, 5327070802775656541n, 12114454386347773040n, 6658838503469570676n, 15143067982934716300n, 8323548129336963345n, 9464417489334197687n, 14425589617690377899n, 11830521861667747109n, 13420301003685584469n, 14788152327084683887n, 2940318199324816875n, 9242595204427927429n, 8755227902219092403n, 11553244005534909286n, 15555720896201253407n, 14441555006918636608n, 10221279083396790951n, 18051943758648295760n, 12776598854245988689n, 11282464849155184850n, 7985374283903742931n, 14103081061443981063n, 758345818024902856n, 17628851326804976328n, 14782990327813292282n, 11018032079253110205n, 9239368954883307676n, 13772540099066387756n, 16160897212031522499n, 17215675123832984696n, 1754377441329851508n, 10759796952395615435n, 1096485900831157192n, 13449746190494519293n, 15205665431321110202n, 16812182738118149117n, 5172023733869224041n, 10507614211323843198n, 5538357842881958977n, 13134517764154803997n, 16146319340457224530n, 16418147205193504997n, 6347841120289366950n, 10261342003245940623n, 6273243709394548296n, 12826677504057425779n, 3229868618315797466n, 16033346880071782223n, 17872393828176910545n, 10020841800044863889n, 18087775170251650946n, 12526052250056079862n, 8774660907532399971n, 15657565312570099828n, 1744954097560724156n, 9785978320356312392n, 10313968347830228405n, 12232472900445390490n, 12892460434787785506n, 15290591125556738113n, 6892203506629956075n, 9556619453472961320n, 15836842237712192307n, 11945774316841201651n, 1349308723430688768n, 14932217896051502063n, 15521693959570524672n, 9332636185032188789n, 16618587752372659776n, 11665795231290235987n, 6938176635183661008n, 14582244039112794984n, 4061034775552188356n, 18227805048890993730n, 5076293469440235445n, 11392378155556871081n, 7784369436827535057n, 14240472694446088851n, 14342147814461806725n, 17800590868057611064n, 13315998749649870503n, 11125369292536006915n, 8322499218531169064n, 13906711615670008644n, 5791438004736573426n, 17383389519587510805n, 7239297505920716783n, 10864618449742194253n, 6830403950414141941n, 13580773062177742816n, 13149690956445065330n, 16975966327722178520n, 16437113695556331663n, 10609978954826361575n, 10273196059722707289n, 13262473693532951969n, 8229809056225996208n, 16578092116916189961n, 14898947338709883164n, 10361307573072618726n, 2394313059052595121n, 12951634466340773407n, 12216263360670519709n, 16189543082925966759n, 10658643182410761733n, 10118464426828729224n, 13579181016647807939n, 12648080533535911530n, 16973976270809759924n, 15810100666919889413n, 11994098301657424097n, 9881312916824930883n, 9802154447749584012n, 12351641146031163604n, 7641007041259592112n, 15439551432538954505n, 9551258801574490140n, 9649719645336846565n, 17498751797052526097n, 12062149556671058207n, 8038381691033493909n, 15077686945838822759n, 5436291095364479483n];
var _M0FPC28internal7strconv12double__info = new _M0TPC28internal7strconv9FloatInfo(52, 11, -1023);
var _M0FPC28internal7strconv25min__exponent__fast__path = 18446744073709551594n;
var _M0FPC28internal7strconv25max__exponent__fast__path = 22n;
var _M0FPC28internal7strconv36max__exponent__disguised__fast__path = 37n;
var _M0FPC28internal7strconv25max__mantissa__fast__path = 9007199254740992n;
var _M0FPC28internal7strconv6powtab = [1, 3, 6, 9, 13, 16, 19, 23, 26, 29, 33, 36, 39, 43, 46, 49, 53, 56, 59];
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1247 = { _0: 0, _1: "" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1248 = { _0: 1, _1: "5" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1249 = { _0: 1, _1: "25" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1250 = { _0: 1, _1: "125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1251 = { _0: 2, _1: "625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1252 = { _0: 2, _1: "3125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1253 = { _0: 2, _1: "15625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1254 = { _0: 3, _1: "78125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1255 = { _0: 3, _1: "390625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1256 = { _0: 3, _1: "1953125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1257 = { _0: 4, _1: "9765625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1258 = { _0: 4, _1: "48828125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1259 = { _0: 4, _1: "244140625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1260 = { _0: 4, _1: "1220703125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1261 = { _0: 5, _1: "6103515625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1262 = { _0: 5, _1: "30517578125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1263 = { _0: 5, _1: "152587890625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1264 = { _0: 6, _1: "762939453125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1265 = { _0: 6, _1: "3814697265625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1266 = { _0: 6, _1: "19073486328125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1267 = { _0: 7, _1: "95367431640625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1268 = { _0: 7, _1: "476837158203125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1269 = { _0: 7, _1: "2384185791015625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1270 = { _0: 7, _1: "11920928955078125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1271 = { _0: 8, _1: "59604644775390625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1272 = { _0: 8, _1: "298023223876953125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1273 = { _0: 8, _1: "1490116119384765625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1274 = { _0: 9, _1: "7450580596923828125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1275 = { _0: 9, _1: "37252902984619140625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1276 = { _0: 9, _1: "186264514923095703125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1277 = { _0: 10, _1: "931322574615478515625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1278 = { _0: 10, _1: "4656612873077392578125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1279 = { _0: 10, _1: "23283064365386962890625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1280 = { _0: 10, _1: "116415321826934814453125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1281 = { _0: 11, _1: "582076609134674072265625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1282 = { _0: 11, _1: "2910383045673370361328125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1283 = { _0: 11, _1: "14551915228366851806640625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1284 = { _0: 12, _1: "72759576141834259033203125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1285 = { _0: 12, _1: "363797880709171295166015625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1286 = { _0: 12, _1: "1818989403545856475830078125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1287 = { _0: 13, _1: "9094947017729282379150390625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1288 = { _0: 13, _1: "45474735088646411895751953125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1289 = { _0: 13, _1: "227373675443232059478759765625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1290 = { _0: 13, _1: "1136868377216160297393798828125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1291 = { _0: 14, _1: "5684341886080801486968994140625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1292 = { _0: 14, _1: "28421709430404007434844970703125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1293 = { _0: 14, _1: "142108547152020037174224853515625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1294 = { _0: 15, _1: "710542735760100185871124267578125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1295 = { _0: 15, _1: "3552713678800500929355621337890625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1296 = { _0: 15, _1: "17763568394002504646778106689453125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1297 = { _0: 16, _1: "88817841970012523233890533447265625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1298 = { _0: 16, _1: "444089209850062616169452667236328125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1299 = { _0: 16, _1: "2220446049250313080847263336181640625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1300 = { _0: 16, _1: "11102230246251565404236316680908203125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1301 = { _0: 17, _1: "55511151231257827021181583404541015625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1302 = { _0: 17, _1: "277555756156289135105907917022705078125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1303 = { _0: 17, _1: "1387778780781445675529539585113525390625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1304 = { _0: 18, _1: "6938893903907228377647697925567626953125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1305 = { _0: 18, _1: "34694469519536141888238489627838134765625" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1306 = { _0: 18, _1: "173472347597680709441192448139190673828125" };
var _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1307 = { _0: 19, _1: "867361737988403547205962240695953369140625" };
var _M0FPC28internal7strconv19left__shift__cheats = [_M0FPC28internal7strconv19left__shift__cheatsN5tupleS1247, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1248, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1249, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1250, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1251, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1252, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1253, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1254, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1255, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1256, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1257, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1258, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1259, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1260, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1261, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1262, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1263, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1264, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1265, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1266, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1267, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1268, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1269, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1270, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1271, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1272, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1273, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1274, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1275, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1276, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1277, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1278, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1279, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1280, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1281, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1282, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1283, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1284, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1285, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1286, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1287, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1288, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1289, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1290, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1291, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1292, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1293, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1294, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1295, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1296, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1297, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1298, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1299, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1300, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1301, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1302, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1303, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1304, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1305, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1306, _M0FPC28internal7strconv19left__shift__cheatsN5tupleS1307];
var _M0FPC28internal7strconv10int__pow10 = [1n, 10n, 100n, 1000n, 10000n, 100000n, 1000000n, 10000000n, 100000000n, 1000000000n, 10000000000n, 100000000000n, 1000000000000n, 10000000000000n, 100000000000000n, 1000000000000000n];
var _M0FPC28internal7strconv5table = [1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000, 100000000000, 1e+12, 1e+13, 1e+14, 1e+15, 1e+16, 1e+17, 1e+18, 1e+19, 1e+20, 1e+21, 1e+22, 0, 0, 0, 0, 0, 0, 0, 0, 0];
var _M0FPC28internal7strconv12checked__mulN6constrS1473 = 0n;
var _M0FPC14json4null = _M0DTPC14json4Json4Null__;
var _M0FPC14json17int__pow10__table = [1n, 10n, 100n, 1000n, 10000n, 100000n, 1000000n, 10000000n, 100000000n, 1000000000n, 10000000000n, 100000000000n, 1000000000000n, 10000000000000n, 100000000000000n, 1000000000000000n];
var _M0FPC14json12pow10__table = [1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000, 100000000000, 1e+12, 1e+13, 1e+14, 1e+15, 1e+16, 1e+17, 1e+18, 1e+19, 1e+20, 1e+21, 1e+22, 0, 0, 0, 0, 0, 0, 0, 0, 0];
var _M0FPC14json12checked__mulN6constrS1752 = 0n;
var _M0FP49hoskinson11selunecraft3src7physics9ray__missN6recordS3283 = new _M0TP49hoskinson11selunecraft3src7physics6RayHit(false, 0, 0, 0, 0, 0, 0, 0, 0);
var _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipeN6constrS3636 = 29;
var _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipeN6constrS3637 = 29;
var _M0FP49hoskinson11selunecraft3src8survival11axe__recipeN6constrS3641 = 29;
var _M0FP49hoskinson11selunecraft3src8survival11axe__recipeN6constrS3642 = 29;
var _M0FP49hoskinson11selunecraft3src8survival14shovel__recipeN6constrS3646 = 29;
var _M0FP49hoskinson11selunecraft3src8survival14shovel__recipeN6constrS3647 = 29;
var _M0FP49hoskinson11selunecraft3src8survival13sword__recipeN6constrS3651 = 29;
var _M0MP49hoskinson11selunecraft3src8survival8GameMode10from__nameN6constrS3702 = 0;
var _M0MP49hoskinson11selunecraft3src8survival8GameMode10from__nameN6constrS3703 = 1;
var _M0MP49hoskinson11selunecraft3src8survival10Difficulty10from__nameN6constrS3707 = 0;
var _M0MP49hoskinson11selunecraft3src8survival10Difficulty10from__nameN6constrS3708 = 1;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3749 = 0;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3750 = 1;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3751 = 2;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3752 = 3;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3753 = 4;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3754 = 5;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3755 = 6;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3756 = 7;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3757 = 8;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3758 = 9;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3759 = 10;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3760 = 11;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3761 = 12;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3762 = 13;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3763 = 14;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3764 = 15;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3765 = 16;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3766 = 17;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3767 = 18;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3768 = 19;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3769 = 20;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3770 = 21;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3771 = 22;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3772 = 23;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3773 = 24;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3774 = 25;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3775 = 26;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3776 = 43;
var _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3777 = 28;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3814 = 4;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3815 = 0;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3816 = 1;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3817 = 2;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3818 = 3;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3819 = 5;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3820 = 6;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3821 = 7;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3822 = 8;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3823 = 9;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3824 = 10;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3825 = 11;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3826 = 12;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3827 = 13;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3828 = 14;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3829 = 15;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3830 = 16;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3831 = 17;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3832 = 18;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3833 = 19;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3834 = 20;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3835 = 21;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3836 = 22;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3837 = 23;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3838 = 24;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3839 = 25;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3840 = 26;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3841 = 27;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3842 = 28;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3843 = 29;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3844 = 30;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3845 = 31;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3846 = 32;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3847 = 33;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3848 = 34;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3849 = 35;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3850 = 36;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3851 = 37;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3852 = 38;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3853 = 39;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3854 = 40;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3855 = 41;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3856 = 42;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3857 = 43;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3858 = 44;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3859 = 45;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3860 = 46;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3861 = 47;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3862 = 48;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3863 = 49;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3864 = 50;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3865 = 51;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3866 = 52;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3867 = 53;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3868 = 54;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3869 = 55;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3870 = 56;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3871 = 57;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3872 = 58;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3873 = 59;
var _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3874 = 60;
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4035 = 7;
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4036 = { _0: _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4035, _1: false };
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4037 = 32;
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4038 = { _0: _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4037, _1: false };
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4039 = 34;
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4040 = { _0: _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4039, _1: false };
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4041 = 2;
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4042 = { _0: _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4041, _1: false };
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4043 = 41;
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4044 = { _0: _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4043, _1: false };
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4045 = 44;
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4046 = { _0: _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4045, _1: false };
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4047 = 36;
var _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4048 = { _0: _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN6constrS4047, _1: false };
var _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__keyN6constrS4441 = 0;
var _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__keyN6constrS4442 = 1;
var _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__keyN6constrS4443 = 2;
var _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__keyN6constrS4444 = 3;
var _M0FP49hoskinson11selunecraft3src3web13engine__state = new _M0TPC13ref3RefGORP49hoskinson11selunecraft3src3web11EngineStateE(undefined);
var _M0FPB4seed = _M0FPB12random__seed();
var _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS2253 = { _0: -3, _1: -3 };
var _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS2254 = { _0: 3, _1: -3 };
var _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS2255 = { _0: -3, _1: 3 };
var _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS2256 = { _0: 3, _1: 3 };
var _M0FP49hoskinson11selunecraft3src5world13climate__axisN5tupleS2335 = { _0: 0.8660254, _1: 0.5 };
var _M0FP49hoskinson11selunecraft3src5world13climate__axisN5tupleS2336 = { _0: -0.5, _1: 0.8660254 };
var _M0FP49hoskinson11selunecraft3src5world13climate__axisN5tupleS2337 = { _0: -0.8660254, _1: -0.5 };
var _M0FP49hoskinson11selunecraft3src5world13climate__axisN5tupleS2338 = { _0: 0.5, _1: -0.8660254 };
var _M0MP49hoskinson11selunecraft3src8survival9Inventory22new__survival__starterN6constrS3885 = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(18, 8, 0);
var _M0MP49hoskinson11selunecraft3src8survival9Inventory22new__survival__starterN6constrS3886 = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(42, 6, 0);
var _M0MP49hoskinson11selunecraft3src5world5World11world__hashN5primeS3187 = 1099511628211n;
var _M0FPC28internal7strconv17parse__scientificN8exp__numS1345 = 0n;
var _M0FP49hoskinson11selunecraft3src3web20selected__slot__infoN5tupleS5403 = { _0: 0, _1: "Hand", _2: "", _3: 0, _4: 0, _5: 0 };
var _M0FP49hoskinson11selunecraft3src8survival17calc__break__timeN5tupleS3718 = { _0: 0, _1: false };
var _M0FP49hoskinson11selunecraft3src8entities16find__next__stepN5tupleS4619 = { _0: 1, _1: 0 };
var _M0FP49hoskinson11selunecraft3src8entities16find__next__stepN5tupleS4620 = { _0: -1, _1: 0 };
var _M0FP49hoskinson11selunecraft3src8entities16find__next__stepN5tupleS4621 = { _0: 0, _1: 1 };
var _M0FP49hoskinson11selunecraft3src8entities16find__next__stepN5tupleS4622 = { _0: 0, _1: -1 };
var _M0MP49hoskinson11selunecraft3src5world5World18water__has__feederN5tupleS3208 = { _0: 1, _1: 0 };
var _M0MP49hoskinson11selunecraft3src5world5World18water__has__feederN5tupleS3209 = { _0: -1, _1: 0 };
var _M0MP49hoskinson11selunecraft3src5world5World18water__has__feederN5tupleS3210 = { _0: 0, _1: 1 };
var _M0MP49hoskinson11selunecraft3src5world5World18water__has__feederN5tupleS3211 = { _0: 0, _1: -1 };
var _M0MP49hoskinson11selunecraft3src5world5World20step__block__updatesN5tupleS3227 = { _0: 1, _1: 0 };
var _M0MP49hoskinson11selunecraft3src5world5World20step__block__updatesN5tupleS3228 = { _0: -1, _1: 0 };
var _M0MP49hoskinson11selunecraft3src5world5World20step__block__updatesN5tupleS3229 = { _0: 0, _1: 1 };
var _M0MP49hoskinson11selunecraft3src5world5World20step__block__updatesN5tupleS3230 = { _0: 0, _1: -1 };
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3655 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3656 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3657 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3658 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3659 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3660 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3661 = 30;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3662 = 29;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3663 = 10;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3664 = 10;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3665 = 10;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3666 = 10;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3667 = 10;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3668 = 10;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3669 = 10;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3670 = 10;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3671 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3672 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3673 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3674 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3675 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3676 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3677 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3678 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3679 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3680 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3681 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3682 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3683 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3684 = 11;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3685 = 32;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3686 = 7;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3687 = 18;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3688 = 7;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3689 = 32;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3690 = 2;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3691 = 2;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3692 = 2;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3693 = 2;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3694 = 35;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3695 = 35;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3696 = 35;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3697 = 35;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3698 = 37;
var _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3699 = 29;
function _M0MPC16uint646UInt6418to__string_2einner(self, radix) {
  return _M0FPB22uint64__to__string__js(self, radix);
}
function _M0MPC16string10StringView12unsafe__view(self, start, end) {
  return new _M0TPC16string10StringView(self.str, self.start + start | 0, self.start + end | 0);
}
function _M0FPB13consume4__acc(acc, input) {
  const _p = (acc >>> 0) + ((Math.imul(input, -1028477379) | 0) >>> 0) | 0;
  return Math.imul(_p << 17 | (_p >>> 15 | 0), 668265263) | 0;
}
function _M0MPB6Hasher8consume4(self, input) {
  self.acc = _M0FPB13consume4__acc(self.acc, input);
}
function _M0MPB6Hasher13combine__uint(self, value) {
  self.acc = (self.acc >>> 0) + (4 >>> 0) | 0;
  _M0MPB6Hasher8consume4(self, value);
}
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGRP49hoskinson11selunecraft3src8entities9AudioHintEE(dst, dst_offset, src, src_offset, len) {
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
function _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGRP49hoskinson11selunecraft3src8survival6ItemIdEE(dst, dst_offset, src, src_offset, len) {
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
function _M0MPB18UninitializedArray12unsafe__blitGUiiEE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGRP49hoskinson11selunecraft3src8entities9AudioHintEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGiE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGiEE(dst, dst_offset, src, src_offset, len);
}
function _M0MPB18UninitializedArray12unsafe__blitGRP49hoskinson11selunecraft3src8survival6ItemIdE(dst, dst_offset, src, src_offset, len) {
  _M0MPC15array10FixedArray12unsafe__blitGRPB17UnsafeMaybeUninitGRP49hoskinson11selunecraft3src8survival6ItemIdEE(dst, dst_offset, src, src_offset, len);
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
function _M0MPB18UninitializedArray23unsafe__make__and__blitGRP49hoskinson11selunecraft3src8survival6ItemIdE(src, allocate_len, src_offset, dst_offset, blit_len) {
  const dst = new Array(allocate_len);
  _M0MPB18UninitializedArray12unsafe__blitGRP49hoskinson11selunecraft3src8survival6ItemIdE(dst, dst_offset, src, src_offset, blit_len);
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
function _M0MPB18UninitializedArray23make__and__blit_2einnerGRP49hoskinson11selunecraft3src8survival6ItemIdE(src, allocate_len, len, src_offset, dst_offset) {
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
    return _M0MPB18UninitializedArray23unsafe__make__and__blitGRP49hoskinson11selunecraft3src8survival6ItemIdE(src, allocate_len, src_offset, dst_offset, len);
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
function _M0FPB32code__point__of__surrogate__pair(leading, trailing) {
  return (((Math.imul(leading - 55296 | 0, 1024) | 0) + trailing | 0) - 56320 | 0) + 65536 | 0;
}
function _M0MPB6Hasher12combine__int(self, value) {
  _M0MPB6Hasher13combine__uint(self, value);
}
function _M0MPB6Hasher7combineGRP49hoskinson11selunecraft3src8survival8BlockPosE(self, value) {
  _M0IP49hoskinson11selunecraft3src8survival8BlockPosPB4Hash13hash__combine(value, self);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP49hoskinson11selunecraft3src8survival12FurnaceStateE(x, y) {
  return !_M0IP49hoskinson11selunecraft3src8survival12FurnaceStatePB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP49hoskinson11selunecraft3src5world5BiomeE(x, y) {
  return !_M0IP49hoskinson11selunecraft3src5world5BiomePB2Eq5equal(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGORP49hoskinson11selunecraft3src8survival6ItemIdE(x, y) {
  return !_M0IPC16option6OptionPB2Eq5equalGRP49hoskinson11selunecraft3src8survival6ItemIdE(x, y);
}
function _M0IP016_24default__implPB2Eq10not__equalGRP49hoskinson11selunecraft3src8entities7MobKindE(x, y) {
  return !_M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(x, y);
}
function _M0MPB6Hasher14Hasher_2einner(seed) {
  return new _M0TPB6Hasher((seed >>> 0) + (374761393 >>> 0) | 0);
}
function _M0MPB6Hasher6Hasher(seed$46$opt) {
  let seed;
  if (seed$46$opt === undefined) {
    seed = _M0FPB4seed;
  } else {
    const _Some = seed$46$opt;
    seed = _Some;
  }
  return _M0MPB6Hasher14Hasher_2einner(seed);
}
function _M0FPB14avalanche__acc(acc) {
  let acc$2 = acc;
  acc$2 = acc$2 ^ (acc$2 >>> 15 | 0);
  acc$2 = Math.imul(acc$2, -2048144777) | 0;
  acc$2 = acc$2 ^ (acc$2 >>> 13 | 0);
  acc$2 = Math.imul(acc$2, -1028477379) | 0;
  acc$2 = acc$2 ^ (acc$2 >>> 16 | 0);
  return acc$2;
}
function _M0FPB13finalize__acc(acc) {
  return _M0FPB14avalanche__acc(acc);
}
function _M0MPB6Hasher8finalize(self) {
  return _M0FPB13finalize__acc(self.acc);
}
function _M0IP016_24default__implPB4Hash4hashGRP49hoskinson11selunecraft3src8survival8BlockPosE(self) {
  const h = _M0MPB6Hasher6Hasher(undefined);
  _M0MPB6Hasher7combineGRP49hoskinson11selunecraft3src8survival8BlockPosE(h, self);
  return _M0MPB6Hasher8finalize(h);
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
function _M0MPB4Iter4nextGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(self) {
  const _func = self.f;
  const result = _func();
  const _bind = self.size_hint;
  if (result === undefined) {
    self.size_hint = _M0MPB4Iter4nextN6constrS370GURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE;
  } else {
    if (_bind === undefined) {
    } else {
      const _Some = _bind;
      const _n = _Some;
      self.size_hint = _n > 0 ? _n - 1 | 0 : _M0MPB4Iter4nextN6constrS369GURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE;
    }
  }
  return result;
}
function _M0MPC13int3Int18to__string_2einner(self, radix) {
  return _M0FPB19int__to__string__js(self, radix);
}
function _M0MPC15int645Int6418to__string_2einner(self, radix) {
  return _M0FPB21int64__to__string__js(self, radix);
}
function _M0MPB4Iter4IterGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(f, size_hint) {
  let size_hint$2;
  if (size_hint === undefined) {
    size_hint$2 = undefined;
  } else {
    const _Some = size_hint;
    const _n = _Some;
    size_hint$2 = _n > 0 ? _n : _M0MPB4Iter4IterN6constrS389GURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE;
  }
  return new _M0TPB4IterGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(f, size_hint$2);
}
function _M0MPC16string10StringView11code__units(self) {
  const _p = self.str.length;
  let _bind;
  if (_p <= 0) {
    _bind = [];
  } else {
    const _p$2 = $make_array_len_and_init(_p, self.str.charCodeAt(0));
    let _tmp = 1;
    while (true) {
      const _p$3 = _tmp;
      if (_p$3 < _p) {
        if (_p$3 >>> 0 < _p$2.length) {
          _p$2[_p$3] = self.str.charCodeAt(_p$3);
        } else {
          $oob();
        }
        _tmp = _p$3 + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    _bind = _p$2;
  }
  const _bind$2 = self.start;
  const _bind$3 = self.end;
  const _bind$4 = _bind.length;
  const _bind$5 = _bind$2 < 0 ? 0 : _bind$2 > _bind$4 ? _bind$4 : _bind$2;
  const _bind$6 = _bind$3 < 0 ? 0 : _bind$3 > _bind$4 ? _bind$4 : _bind$3;
  return new _M0TPB9ArrayViewGkE(_bind, _bind$5, _bind$6 > _bind$5 ? _bind$6 : _bind$5);
}
function _M0MPC16string10StringView9to__owned(self) {
  return self.str.substring(self.start, self.end);
}
function _M0MPC16string6String24char__length__ge_2einner(self, len, start, end) {
  let end$2;
  if (end === undefined) {
    end$2 = self.length;
  } else {
    const _Some = end;
    end$2 = _Some;
  }
  let _tmp = start;
  let _tmp$2 = 0;
  while (true) {
    const index = _tmp;
    const count = _tmp$2;
    if (index < end$2 && count < len) {
      const c1 = self.charCodeAt(index);
      if (c1 >= 55296 && c1 <= 56319 && (index + 1 | 0) < end$2) {
        const c2 = self.charCodeAt(index + 1 | 0);
        if (c2 >= 56320 && c2 <= 57343) {
          _tmp = index + 2 | 0;
          _tmp$2 = count + 1 | 0;
          continue;
        } else {
          $panic("invalid surrogate pair");
        }
      }
      _tmp = index + 1 | 0;
      _tmp$2 = count + 1 | 0;
      continue;
    } else {
      return count >= len;
    }
  }
}
function _M0MPC16string6String31offset__of__nth__char__backward(self, n, start_offset, end_offset) {
  let _tmp = end_offset;
  let _tmp$2 = 0;
  while (true) {
    const utf16_offset = _tmp;
    const char_count = _tmp$2;
    if ((utf16_offset - 1 | 0) >= start_offset && char_count < n) {
      const c = self.charCodeAt(utf16_offset - 1 | 0);
      if (c >= 56320 && c <= 57343) {
        _tmp = utf16_offset - 2 | 0;
        _tmp$2 = char_count + 1 | 0;
        continue;
      } else {
        _tmp = utf16_offset - 1 | 0;
        _tmp$2 = char_count + 1 | 0;
        continue;
      }
    } else {
      return char_count < n || utf16_offset < start_offset ? undefined : utf16_offset;
    }
  }
}
function _M0MPC16string6String30offset__of__nth__char__forward(self, n, start_offset, end_offset) {
  if (start_offset >= 0 && start_offset <= end_offset) {
    let _tmp = start_offset;
    let _tmp$2 = 0;
    while (true) {
      const utf16_offset = _tmp;
      const char_count = _tmp$2;
      if (utf16_offset < end_offset && char_count < n) {
        const c = self.charCodeAt(utf16_offset);
        if (c >= 55296 && c <= 56319) {
          _tmp = utf16_offset + 2 | 0;
          _tmp$2 = char_count + 1 | 0;
          continue;
        } else {
          _tmp = utf16_offset + 1 | 0;
          _tmp$2 = char_count + 1 | 0;
          continue;
        }
      } else {
        return char_count < n || utf16_offset >= end_offset ? undefined : utf16_offset;
      }
    }
  } else {
    return $panic("Invalid start index");
  }
}
function _M0MPC16string6String29offset__of__nth__char_2einner(self, i, start, end) {
  let end$2;
  if (end === undefined) {
    end$2 = self.length;
  } else {
    const _Some = end;
    end$2 = _Some;
  }
  return i >= 0 ? _M0MPC16string6String30offset__of__nth__char__forward(self, i, start, end$2) : _M0MPC16string6String31offset__of__nth__char__backward(self, -i | 0, start, end$2);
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
function _M0MPC15array5Array8capacityGRP49hoskinson11selunecraft3src8survival6ItemIdE(self) {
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
function _M0MPC15array5Array14resize__bufferGRP49hoskinson11selunecraft3src8survival6ItemIdE(self, new_capacity) {
  const old_buf = self.buf;
  self.buf = [];
  const len = self.len;
  const copy_len = len < new_capacity ? len : new_capacity;
  const new_buf = _M0MPB18UninitializedArray23make__and__blit_2einnerGRP49hoskinson11selunecraft3src8survival6ItemIdE(old_buf, new_capacity, copy_len, 0, 0);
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
function _M0MPC15array5Array7reallocGRP49hoskinson11selunecraft3src8survival6ItemIdE(self, required) {
  const old_cap = _M0MPC15array5Array8capacityGRP49hoskinson11selunecraft3src8survival6ItemIdE(self);
  const new_cap = _M0FPB23array__growth__capacity(old_cap, self.len, required);
  _M0MPC15array5Array14resize__bufferGRP49hoskinson11selunecraft3src8survival6ItemIdE(self, new_cap);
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
function _M0MPC15array5Array4pushGRP49hoskinson11selunecraft3src8survival6ItemIdE(self, value) {
  if (self.len === self.buf.length) {
    _M0MPC15array5Array7reallocGRP49hoskinson11selunecraft3src8survival6ItemIdE(self, self.len + 1 | 0);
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
function _M0FPB36string__contains__code__unit__scalar(str, start, end, code) {
  let _tmp = start;
  while (true) {
    const i = _tmp;
    if (i < end) {
      if (str.charCodeAt(i) === code) {
        return true;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FPB28string__contains__code__unit(str, start, end, code) {
  return _M0FPB36string__contains__code__unit__scalar(str, start, end, code);
}
function _M0MPC16string10StringView20contains__code__unit(self, code) {
  return _M0FPB28string__contains__code__unit(self.str, self.start, self.end, code);
}
function _M0MPC16string10StringView3get(self, idx) {
  return idx >= 0 && idx < (self.end - self.start | 0) ? self.str.charCodeAt(self.start + idx | 0) : -1;
}
function _M0MPC16string10StringView9get__char(self, idx) {
  if (idx >= 0 && idx < (self.end - self.start | 0)) {
    const c = self.str.charCodeAt(self.start + idx | 0);
    if (c >= 55296 && c <= 56319) {
      if ((idx + 1 | 0) < (self.end - self.start | 0)) {
        const next = self.str.charCodeAt(self.start + (idx + 1 | 0) | 0);
        return next >= 56320 && next <= 57343 ? _M0FPB32code__point__of__surrogate__pair(c, next) : -1;
      } else {
        return -1;
      }
    } else {
      return c >= 56320 && c <= 57343 ? -1 : c;
    }
  } else {
    return -1;
  }
}
function _M0IPC13int3IntPB4Show10to__string(self) {
  return _M0MPC13int3Int18to__string_2einner(self, 10);
}
function _M0IPC16option6OptionPB2Eq5equalGRP49hoskinson11selunecraft3src8survival6ItemIdE(self, other) {
  if (self === undefined) {
    return other === undefined;
  } else {
    const _Some = self;
    const _x = _Some;
    if (other === undefined) {
      return false;
    } else {
      const _Some$2 = other;
      const _y = _Some$2;
      return _M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_x, _y);
    }
  }
}
function _M0MPC16option6Option10unwrap__orGcE(self, default$$) {
  if (self === -1) {
    return default$$;
  } else {
    const _Some = self;
    const _t = _Some;
    return _t;
  }
}
function _M0MPC16option6Option10unwrap__orGiE(self, default$$) {
  if (self === undefined) {
    return default$$;
  } else {
    const _Some = self;
    const _t = _Some;
    return _t;
  }
}
function _M0MPC16option6Option3mapGRPC16string10StringViewsE(self, f) {
  if (self === undefined) {
    return undefined;
  } else {
    const _Some = self;
    const _t = _Some;
    return f(_t);
  }
}
function _M0FPB21calc__grow__threshold(capacity) {
  return (Math.imul(capacity / 16 | 0, 13) | 0) + ((Math.imul(capacity % 16 | 0, 13) | 0) / 16 | 0) | 0;
}
function _M0MPC13int3Int20next__power__of__two(self) {
  if (self >= 0) {
    if (self <= 1) {
      return 1;
    }
    if (self > 1073741824) {
      return 1073741824;
    }
    return (2147483647 >> (Math.clz32(self - 1 | 0) - 1 | 0)) + 1 | 0;
  } else {
    return $panic();
  }
}
function _M0FPB8new__mapGsRPC14json4JsonE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind = capacity$2 - 1 | 0;
  const _bind$2 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$3 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$4 = undefined;
  return new _M0TPB3MapGsRPC14json4JsonE(_bind$3, 0, capacity$2, _bind, _bind$2, _bind$4, -1);
}
function _M0FPB8new__mapGiiE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind = capacity$2 - 1 | 0;
  const _bind$2 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$3 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$4 = undefined;
  return new _M0TPB3MapGiiE(_bind$3, 0, capacity$2, _bind, _bind$2, _bind$4, -1);
}
function _M0FPB8new__mapGibE(capacity) {
  const capacity$2 = _M0MPC13int3Int20next__power__of__two(capacity);
  const _bind = capacity$2 - 1 | 0;
  const _bind$2 = _M0FPB21calc__grow__threshold(capacity$2);
  const _bind$3 = $make_array_len_and_init(capacity$2, undefined);
  const _bind$4 = undefined;
  return new _M0TPB3MapGibE(_bind$3, 0, capacity$2, _bind, _bind$2, _bind$4, -1);
}
function _M0FPB21capacity__for__length(length) {
  if (length <= _M0FPB21calc__grow__threshold(1073741824)) {
    let capacity = _M0MPC13int3Int20next__power__of__two(length);
    if (length > _M0FPB21calc__grow__threshold(capacity)) {
      capacity = Math.imul(capacity, 2) | 0;
    }
    return capacity;
  } else {
    return $panic("Map capacity overflow");
  }
}
function _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry) {
  const _bind = self.tail;
  if (_bind === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind >>> 0 < _tmp.length ? _tmp[_bind] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry;
  }
  self.tail = idx;
  self.entries[idx] = entry;
  self.size = self.size + 1 | 0;
}
function _M0MPB3Map20add__entry__to__tailGiiE(self, idx, entry) {
  const _bind = self.tail;
  if (_bind === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind >>> 0 < _tmp.length ? _tmp[_bind] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry;
  }
  self.tail = idx;
  self.entries[idx] = entry;
  self.size = self.size + 1 | 0;
}
function _M0MPB3Map20add__entry__to__tailGibE(self, idx, entry) {
  const _bind = self.tail;
  if (_bind === -1) {
    self.head = entry;
  } else {
    const _tmp = self.entries;
    const _p = _bind >>> 0 < _tmp.length ? _tmp[_bind] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry;
  }
  self.tail = idx;
  self.entries[idx] = entry;
  self.size = self.size + 1 | 0;
}
function _M0MPB3Map10set__entryGsRPC14json4JsonE(self, entry, new_idx) {
  const _bind = entry.next;
  if (_bind === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10set__entryGiiE(self, entry, new_idx) {
  const _bind = entry.next;
  if (_bind === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10set__entryGibE(self, entry, new_idx) {
  const _bind = entry.next;
  if (_bind === undefined) {
    self.tail = new_idx;
  } else {
    const _Some = _bind;
    const _next = _Some;
    _next.prev = new_idx;
  }
  self.entries[new_idx] = entry;
}
function _M0MPB3Map10push__awayGsRPC14json4JsonE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind = self.entries[idx$2];
    if (_bind === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGsRPC14json4JsonE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGsRPC14json4JsonE(self, entry$2, idx$2);
        _tmp = _curr_entry.psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        _tmp$3 = _curr_entry;
        continue;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map10push__awayGiiE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind = self.entries[idx$2];
    if (_bind === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGiiE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGiiE(self, entry$2, idx$2);
        _tmp = _curr_entry.psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        _tmp$3 = _curr_entry;
        continue;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map10push__awayGibE(self, idx, entry) {
  let _tmp = entry.psl + 1 | 0;
  let _tmp$2 = idx + 1 & self.capacity_mask;
  let _tmp$3 = entry;
  while (true) {
    const psl = _tmp;
    const idx$2 = _tmp$2;
    const entry$2 = _tmp$3;
    const _bind = self.entries[idx$2];
    if (_bind === undefined) {
      entry$2.psl = psl;
      _M0MPB3Map10set__entryGibE(self, entry$2, idx$2);
      return;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      if (psl > _curr_entry.psl) {
        entry$2.psl = psl;
        _M0MPB3Map10set__entryGibE(self, entry$2, idx$2);
        _tmp = _curr_entry.psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        _tmp$3 = _curr_entry;
        continue;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx$2 + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map20rehash__place__entryGsRPC14json4JsonE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGsRPC14json4JsonE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, outer);
        return undefined;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map20rehash__place__entryGiiE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGiiE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGiiE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGiiE(self, idx, outer);
        return undefined;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map20rehash__place__entryGibE(self, outer) {
  const hash = outer.hash;
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      outer.psl = psl;
      outer.prev = self.tail;
      _M0MPB3Map20add__entry__to__tailGibE(self, idx, outer);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr = _Some;
      if (psl > _curr.psl) {
        _M0MPB3Map10push__awayGibE(self, idx, _curr);
        outer.psl = psl;
        outer.prev = self.tail;
        _M0MPB3Map20add__entry__to__tailGibE(self, idx, outer);
        return undefined;
      } else {
        _tmp = psl + 1 | 0;
        _tmp$2 = idx + 1 & self.capacity_mask;
        continue;
      }
    }
  }
}
function _M0MPB3Map4growGsRPC14json4JsonE(self) {
  const old_head = self.head;
  const new_capacity = self.capacity << 1;
  self.entries = $make_array_len_and_init(new_capacity, undefined);
  self.capacity = new_capacity;
  self.capacity_mask = new_capacity - 1 | 0;
  self.grow_at = _M0FPB21calc__grow__threshold(self.capacity);
  self.size = 0;
  self.head = undefined;
  self.tail = -1;
  let _tmp = old_head;
  while (true) {
    const x = _tmp;
    if (x === undefined) {
      return;
    } else {
      const _Some = x;
      const _e = _Some;
      const next_in_chain = _e.next;
      _e.next = undefined;
      _M0MPB3Map20rehash__place__entryGsRPC14json4JsonE(self, _e);
      _tmp = next_in_chain;
      continue;
    }
  }
}
function _M0MPB3Map4growGiiE(self) {
  const old_head = self.head;
  const new_capacity = self.capacity << 1;
  self.entries = $make_array_len_and_init(new_capacity, undefined);
  self.capacity = new_capacity;
  self.capacity_mask = new_capacity - 1 | 0;
  self.grow_at = _M0FPB21calc__grow__threshold(self.capacity);
  self.size = 0;
  self.head = undefined;
  self.tail = -1;
  let _tmp = old_head;
  while (true) {
    const x = _tmp;
    if (x === undefined) {
      return;
    } else {
      const _Some = x;
      const _e = _Some;
      const next_in_chain = _e.next;
      _e.next = undefined;
      _M0MPB3Map20rehash__place__entryGiiE(self, _e);
      _tmp = next_in_chain;
      continue;
    }
  }
}
function _M0MPB3Map4growGibE(self) {
  const old_head = self.head;
  const new_capacity = self.capacity << 1;
  self.entries = $make_array_len_and_init(new_capacity, undefined);
  self.capacity = new_capacity;
  self.capacity_mask = new_capacity - 1 | 0;
  self.grow_at = _M0FPB21calc__grow__threshold(self.capacity);
  self.size = 0;
  self.head = undefined;
  self.tail = -1;
  let _tmp = old_head;
  while (true) {
    const x = _tmp;
    if (x === undefined) {
      return;
    } else {
      const _Some = x;
      const _e = _Some;
      const next_in_chain = _e.next;
      _e.next = undefined;
      _M0MPB3Map20rehash__place__entryGibE(self, _e);
      _tmp = next_in_chain;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGsRPC14json4JsonE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGsRPC14json4JsonE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$2 = self.tail;
      const _bind$3 = undefined;
      const entry = new _M0TPB5EntryGsRPC14json4JsonE(_bind$2, _bind$3, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGsRPC14json4JsonE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGsRPC14json4JsonE(self, idx, _curr_entry);
        const _bind$2 = self.tail;
        const _bind$3 = undefined;
        const entry = new _M0TPB5EntryGsRPC14json4JsonE(_bind$2, _bind$3, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGiiE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGiiE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$2 = self.tail;
      const _bind$3 = undefined;
      const entry = new _M0TPB5EntryGiiE(_bind$2, _bind$3, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGiiE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGiiE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGiiE(self, idx, _curr_entry);
        const _bind$2 = self.tail;
        const _bind$3 = undefined;
        const entry = new _M0TPB5EntryGiiE(_bind$2, _bind$3, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGiiE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGsRPC14json4JsonE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$2 = self.tail;
      const _bind$3 = undefined;
      const entry = new _M0TPB5EntryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(_bind$2, _bind$3, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      let _tmp$3;
      if (_curr_entry.hash === hash) {
        const _p = _curr_entry.key;
        _tmp$3 = _p.x === key.x && _p.y === key.y && _p.z === key.z;
      } else {
        _tmp$3 = false;
      }
      if (_tmp$3) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGsRPC14json4JsonE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGsRPC14json4JsonE(self, idx, _curr_entry);
        const _bind$2 = self.tail;
        const _bind$3 = undefined;
        const entry = new _M0TPB5EntryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(_bind$2, _bind$3, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGibE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGibE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$2 = self.tail;
      const _bind$3 = undefined;
      const entry = new _M0TPB5EntryGibE(_bind$2, _bind$3, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGibE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      if (_curr_entry.hash === hash && _curr_entry.key === key) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGibE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGibE(self, idx, _curr_entry);
        const _bind$2 = self.tail;
        const _bind$3 = undefined;
        const entry = new _M0TPB5EntryGibE(_bind$2, _bind$3, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGibE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map15set__with__hashGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self, key, value, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const psl = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      if (self.size >= self.grow_at) {
        _M0MPB3Map4growGsRPC14json4JsonE(self);
        _tmp = 0;
        _tmp$2 = hash & self.capacity_mask;
        continue;
      }
      const _bind$2 = self.tail;
      const _bind$3 = undefined;
      const entry = new _M0TPB5EntryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(_bind$2, _bind$3, psl, hash, key, value);
      _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry);
      return undefined;
    } else {
      const _Some = _bind;
      const _curr_entry = _Some;
      let _tmp$3;
      if (_curr_entry.hash === hash) {
        const _p = _curr_entry.key;
        _tmp$3 = _p.x === key.x && _p.y === key.y && _p.z === key.z;
      } else {
        _tmp$3 = false;
      }
      if (_tmp$3) {
        _curr_entry.value = value;
        return undefined;
      }
      if (psl > _curr_entry.psl) {
        if (self.size >= self.grow_at) {
          _M0MPB3Map4growGsRPC14json4JsonE(self);
          _tmp = 0;
          _tmp$2 = hash & self.capacity_mask;
          continue;
        }
        _M0MPB3Map10push__awayGsRPC14json4JsonE(self, idx, _curr_entry);
        const _bind$2 = self.tail;
        const _bind$3 = undefined;
        const entry = new _M0TPB5EntryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(_bind$2, _bind$3, psl, hash, key, value);
        _M0MPB3Map20add__entry__to__tailGsRPC14json4JsonE(self, idx, entry);
        return undefined;
      }
      _tmp = psl + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map3setGsRPC14json4JsonE(self, key, value) {
  _M0MPB3Map15set__with__hashGsRPC14json4JsonE(self, key, value, _M0IPC16string6StringPB4Hash4hash(key));
}
function _M0MPB3Map3setGiiE(self, key, value) {
  _M0MPB3Map15set__with__hashGiiE(self, key, value, _M0IPC13int3IntPB4Hash4hash(key));
}
function _M0MPB3Map3setGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, key, value) {
  _M0MPB3Map15set__with__hashGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, key, value, _M0IP016_24default__implPB4Hash4hashGRP49hoskinson11selunecraft3src8survival8BlockPosE(key));
}
function _M0MPB3Map3setGibE(self, key, value) {
  _M0MPB3Map15set__with__hashGibE(self, key, value, _M0IPC13int3IntPB4Hash4hash(key));
}
function _M0MPB3Map3setGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self, key, value) {
  _M0MPB3Map15set__with__hashGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self, key, value, _M0IP016_24default__implPB4Hash4hashGRP49hoskinson11selunecraft3src8survival8BlockPosE(key));
}
function _M0MPB3Map3MapGsRPC14json4JsonE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGsRPC14json4JsonE(capacity$2);
  const _bind = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGsRPC14json4JsonE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3MapGiiE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGiiE(capacity$2);
  const _bind = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGiiE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3MapGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGsRPC14json4JsonE(capacity$2);
  const _bind = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3MapGibE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGibE(capacity$2);
  const _bind = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGibE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3MapGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(arr, capacity) {
  const length = arr.end - arr.start | 0;
  let capacity$2;
  if (capacity === undefined) {
    capacity$2 = length === 0 ? 8 : _M0FPB21capacity__for__length(length);
  } else {
    const _Some = capacity;
    const _capacity = _Some;
    capacity$2 = _capacity >= 0 ? _M0FPB21capacity__for__length(_capacity > length ? _capacity : length) : $panic("capacity must be non-negative");
  }
  const m = _M0FPB8new__mapGsRPC14json4JsonE(capacity$2);
  const _bind = arr.end - arr.start | 0;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const e = arr.buf[arr.start + _ | 0];
      _M0MPB3Map3setGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(m, e._0, e._1);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return m;
}
function _M0MPB3Map3getGiiE(self, key) {
  const hash = _M0IPC13int3IntPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return undefined;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return _entry.value;
      }
      if (i > _entry.psl) {
        return undefined;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map3getGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, key) {
  const hash = _M0IP016_24default__implPB4Hash4hashGRP49hoskinson11selunecraft3src8survival8BlockPosE(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return undefined;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      let _tmp$3;
      if (_entry.hash === hash) {
        const _p = _entry.key;
        _tmp$3 = _p.x === key.x && _p.y === key.y && _p.z === key.z;
      } else {
        _tmp$3 = false;
      }
      if (_tmp$3) {
        return _entry.value;
      }
      if (i > _entry.psl) {
        return undefined;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map3getGsRPC14json4JsonE(self, key) {
  const hash = _M0IPC16string6StringPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return undefined;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return _entry.value;
      }
      if (i > _entry.psl) {
        return undefined;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map3getGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self, key) {
  const hash = _M0IP016_24default__implPB4Hash4hashGRP49hoskinson11selunecraft3src8survival8BlockPosE(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return undefined;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      let _tmp$3;
      if (_entry.hash === hash) {
        const _p = _entry.key;
        _tmp$3 = _p.x === key.x && _p.y === key.y && _p.z === key.z;
      } else {
        _tmp$3 = false;
      }
      if (_tmp$3) {
        return _entry.value;
      }
      if (i > _entry.psl) {
        return undefined;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map8containsGsRPC14json4JsonE(self, key) {
  const hash = _M0IPC16string6StringPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return false;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return true;
      }
      if (i > _entry.psl) {
        return false;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map8containsGibE(self, key) {
  const hash = _M0IPC13int3IntPB4Hash4hash(key);
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return false;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        return true;
      }
      if (i > _entry.psl) {
        return false;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map13remove__entryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, entry) {
  const _bind = entry.prev;
  if (_bind === -1) {
    self.head = entry.next;
  } else {
    const _tmp = self.entries;
    const _p = _bind >>> 0 < _tmp.length ? _tmp[_bind] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry.next;
  }
  const _bind$2 = entry.next;
  if (_bind$2 === undefined) {
    self.tail = entry.prev;
    return;
  } else {
    const _Some = _bind$2;
    const _next = _Some;
    _next.prev = entry.prev;
    return;
  }
}
function _M0MPB3Map13remove__entryGibE(self, entry) {
  const _bind = entry.prev;
  if (_bind === -1) {
    self.head = entry.next;
  } else {
    const _tmp = self.entries;
    const _p = _bind >>> 0 < _tmp.length ? _tmp[_bind] : $oob();
    let _tmp$2;
    if (_p === undefined) {
      _tmp$2 = $panic();
    } else {
      const _p$2 = _p;
      _tmp$2 = _p$2;
    }
    _tmp$2.next = entry.next;
  }
  const _bind$2 = entry.next;
  if (_bind$2 === undefined) {
    self.tail = entry.prev;
    return;
  } else {
    const _Some = _bind$2;
    const _next = _Some;
    _next.prev = entry.prev;
    return;
  }
}
function _M0MPB3Map11shift__backGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, idx) {
  let _tmp = idx;
  while (true) {
    const cur = _tmp;
    const next = cur + 1 & self.capacity_mask;
    _L: {
      const _bind = self.entries[next];
      if (_bind === undefined) {
        break _L;
      } else {
        const _Some = _bind;
        const _x = _Some;
        const _x$2 = _x.psl;
        if (_x$2 === 0) {
          break _L;
        } else {
          _x.psl = _x.psl - 1 | 0;
          _M0MPB3Map10set__entryGsRPC14json4JsonE(self, _x, cur);
          _tmp = next;
          continue;
        }
      }
    }
    self.entries[cur] = undefined;
    return;
  }
}
function _M0MPB3Map11shift__backGibE(self, idx) {
  let _tmp = idx;
  while (true) {
    const cur = _tmp;
    const next = cur + 1 & self.capacity_mask;
    _L: {
      const _bind = self.entries[next];
      if (_bind === undefined) {
        break _L;
      } else {
        const _Some = _bind;
        const _x = _Some;
        const _x$2 = _x.psl;
        if (_x$2 === 0) {
          break _L;
        } else {
          _x.psl = _x.psl - 1 | 0;
          _M0MPB3Map10set__entryGibE(self, _x, cur);
          _tmp = next;
          continue;
        }
      }
    }
    self.entries[cur] = undefined;
    return;
  }
}
function _M0MPB3Map18remove__with__hashGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, key, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      let _tmp$3;
      if (_entry.hash === hash) {
        const _p = _entry.key;
        _tmp$3 = _p.x === key.x && _p.y === key.y && _p.z === key.z;
      } else {
        _tmp$3 = false;
      }
      if (_tmp$3) {
        _M0MPB3Map13remove__entryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, _entry);
        _M0MPB3Map11shift__backGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, idx);
        self.size = self.size - 1 | 0;
        return;
      }
      if (i > _entry.psl) {
        return;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map18remove__with__hashGibE(self, key, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      if (_entry.hash === hash && _entry.key === key) {
        _M0MPB3Map13remove__entryGibE(self, _entry);
        _M0MPB3Map11shift__backGibE(self, idx);
        self.size = self.size - 1 | 0;
        return;
      }
      if (i > _entry.psl) {
        return;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map18remove__with__hashGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self, key, hash) {
  let _tmp = 0;
  let _tmp$2 = hash & self.capacity_mask;
  while (true) {
    const i = _tmp;
    const idx = _tmp$2;
    const _bind = self.entries[idx];
    if (_bind === undefined) {
      return;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      let _tmp$3;
      if (_entry.hash === hash) {
        const _p = _entry.key;
        _tmp$3 = _p.x === key.x && _p.y === key.y && _p.z === key.z;
      } else {
        _tmp$3 = false;
      }
      if (_tmp$3) {
        _M0MPB3Map13remove__entryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, _entry);
        _M0MPB3Map11shift__backGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, idx);
        self.size = self.size - 1 | 0;
        return;
      }
      if (i > _entry.psl) {
        return;
      }
      _tmp = i + 1 | 0;
      _tmp$2 = idx + 1 & self.capacity_mask;
      continue;
    }
  }
}
function _M0MPB3Map6removeGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, key) {
  _M0MPB3Map18remove__with__hashGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self, key, _M0IP016_24default__implPB4Hash4hashGRP49hoskinson11selunecraft3src8survival8BlockPosE(key));
}
function _M0MPB3Map6removeGibE(self, key) {
  _M0MPB3Map18remove__with__hashGibE(self, key, _M0IPC13int3IntPB4Hash4hash(key));
}
function _M0MPB3Map6removeGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self, key) {
  _M0MPB3Map18remove__with__hashGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self, key, _M0IP016_24default__implPB4Hash4hashGRP49hoskinson11selunecraft3src8survival8BlockPosE(key));
}
function _M0MPB3Map4iterGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self) {
  const curr_entry = new _M0TPB8MutLocalGORPB5EntryGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(self.head);
  const len = self.size;
  const remaining = new _M0TPB8MutLocalGiE(len);
  return _M0MPB4Iter4IterGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(() => {
    _L: {
      if (remaining.val > 0) {
        const _bind = curr_entry.val;
        if (_bind === undefined) {
          break _L;
        } else {
          const _Some = _bind;
          const _x = _Some;
          const _key = _x.key;
          const _value = _x.value;
          const _next = _x.next;
          curr_entry.val = _next;
          remaining.val = remaining.val - 1 | 0;
          return { _0: _key, _1: _value };
        }
      } else {
        break _L;
      }
    }
    return undefined;
  }, len);
}
function _M0IPC16string6StringPB4Hash4hash(self) {
  let acc = (_M0FPB4seed >>> 0) + (374761393 >>> 0) | 0;
  const _bind = self.length;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
      acc = (acc >>> 0) + (4 >>> 0) | 0;
      const v = self.charCodeAt(i);
      acc = _M0FPB13consume4__acc(acc, v);
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return _M0FPB13finalize__acc(acc);
}
function _M0IPC13int3IntPB4Hash13hash__combine(self, hasher) {
  _M0MPB6Hasher12combine__int(hasher, self);
}
function _M0IPC13int3IntPB4Hash4hash(self) {
  const acc = (((_M0FPB4seed >>> 0) + (374761393 >>> 0) | 0) >>> 0) + (4 >>> 0) | 0;
  return _M0FPB13finalize__acc(_M0FPB13consume4__acc(acc, self));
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
function _M0MPC15array5Array3popGUiiEE(self) {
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
function _M0MPC15array5Array5clearGiE(self) {
  if (0 <= self.len) {
    self.len = 0;
    return;
  } else {
    $panic();
    return;
  }
}
function _M0MPC15array5Array5clearGRP49hoskinson11selunecraft3src3web10AudioEventE(self) {
  if (0 <= self.len) {
    self.len = 0;
    return;
  } else {
    $panic();
    return;
  }
}
function _M0FPC16double5round(d) {
  return _M0MPC16double6Double5round(d);
}
function _M0FPC16double5floor(d) {
  return _M0MPC16double6Double5floor(d);
}
function _M0FPC28internal7strconv10range__errGuE() {
  return new _M0DTPC16result6ResultGuRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv15range__err__str));
}
function _M0FPC28internal7strconv11syntax__errGRPC16string10StringViewE() {
  return new _M0DTPC16result6ResultGRPC16string10StringViewRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv16syntax__err__str));
}
function _M0FPC28internal7strconv11syntax__errGORPC28internal7strconv6NumberE() {
  return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv16syntax__err__str));
}
function _M0FPC28internal7strconv11syntax__errGuE() {
  return new _M0DTPC16result6ResultGuRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv16syntax__err__str));
}
function _M0FPC28internal7strconv11syntax__errGdE() {
  return new _M0DTPC16result6ResultGdRPB7FailureE3Err(new _M0DTPC15error5Error48moonbitlang_2fcore_2fbuiltin_2eFailure_2eFailure(_M0FPC28internal7strconv16syntax__err__str));
}
function _M0EPC16string10StringViewPC28internal7strconv12fold__digitsGlE(self, init, f) {
  let _tmp = self;
  let _tmp$2 = init;
  let _tmp$3 = 0;
  while (true) {
    const str = _tmp;
    const ret = _tmp$2;
    const len = _tmp$3;
    _L: {
      if ((str.end - str.start | 0) >= 1) {
        const _x = str.str.charCodeAt(str.start);
        if (_x >= 48 && _x <= 57) {
          const _x$2 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
          _tmp = _x$2;
          _tmp$2 = f(_x - 48 | 0, ret);
          _tmp$3 = len + 1 | 0;
          continue;
        } else {
          if (_x === 95) {
            const _x$2 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
            _tmp = _x$2;
            continue;
          } else {
            break _L;
          }
        }
      } else {
        break _L;
      }
    }
    return { _0: str, _1: ret, _2: len };
  }
}
function _M0FPC28internal7strconv13parse__digits(s, x) {
  return _M0EPC16string10StringViewPC28internal7strconv12fold__digitsGlE(s, x, (digit, acc) => BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + BigInt.asUintN(64, BigInt(digit >>> 0))));
}
function _M0FPC28internal7strconv20try__parse__19digits(s, x) {
  let x$2 = x;
  let len = 0;
  let _tmp = s;
  while (true) {
    const s$2 = _tmp;
    let s$3;
    _L: {
      if ((s$2.end - s$2.start | 0) >= 1) {
        const _x = s$2.str.charCodeAt(s$2.start);
        if (_x >= 48 && _x <= 57) {
          const _x$2 = new _M0TPC16string10StringView(s$2.str, s$2.start + 1 | 0, s$2.end);
          if (BigInt.asUintN(64, x$2) < BigInt.asUintN(64, _M0FPC28internal7strconv17min__19digit__int)) {
            len = len + 1 | 0;
            x$2 = BigInt.asUintN(64, BigInt.asUintN(64, x$2 * 10n) + BigInt.asUintN(64, BigInt((_x - 48 | 0) >>> 0)));
            _tmp = _x$2;
            continue;
          } else {
            s$3 = s$2;
            break _L;
          }
        } else {
          if (_x === 95) {
            const _x$2 = new _M0TPC16string10StringView(s$2.str, s$2.start + 1 | 0, s$2.end);
            _tmp = _x$2;
            continue;
          } else {
            s$3 = s$2;
            break _L;
          }
        }
      } else {
        s$3 = s$2;
        break _L;
      }
    }
    return { _0: s$3, _1: x$2, _2: len };
  }
}
function _M0FPC28internal7strconv17parse__scientific(s) {
  let s$2 = s;
  let neg_exp = false;
  let rest;
  let ch;
  _L: {
    _L$2: {
      const _bind = s$2;
      if ((_bind.end - _bind.start | 0) >= 1) {
        const _x = _bind.str.charCodeAt(_bind.start);
        switch (_x) {
          case 43: {
            const _x$2 = new _M0TPC16string10StringView(_bind.str, _bind.start + 1 | 0, _bind.end);
            rest = _x$2;
            ch = _x;
            break _L$2;
          }
          case 45: {
            const _x$3 = new _M0TPC16string10StringView(_bind.str, _bind.start + 1 | 0, _bind.end);
            rest = _x$3;
            ch = _x;
            break _L$2;
          }
        }
      }
      break _L;
    }
    neg_exp = ch === 45;
    s$2 = rest;
  }
  _L$2: {
    const _bind = s$2;
    if ((_bind.end - _bind.start | 0) >= 1) {
      const _x = _bind.str.charCodeAt(_bind.start);
      if (_x >= 48 && _x <= 57) {
        const _bind$2 = _M0EPC16string10StringViewPC28internal7strconv12fold__digitsGlE(s$2, _M0FPC28internal7strconv17parse__scientificN8exp__numS1345, (digit, exp_num) => BigInt.asIntN(64, exp_num) < BigInt.asIntN(64, 65536n) ? BigInt.asUintN(64, BigInt.asUintN(64, 10n * exp_num) + BigInt.asUintN(64, BigInt(digit))) : exp_num);
        const _s = _bind$2._0;
        const _exp_num = _bind$2._1;
        return neg_exp ? { _0: _s, _1: BigInt.asUintN(64, -_exp_num) } : { _0: _s, _1: _exp_num };
      } else {
        break _L$2;
      }
    } else {
      break _L$2;
    }
  }
  return undefined;
}
function _M0FPC28internal7strconv13parse__number(s) {
  let s$2;
  let negative;
  _L: {
    let rest;
    _L$2: {
      if ((s.end - s.start | 0) >= 1) {
        const _x = s.str.charCodeAt(s.start);
        switch (_x) {
          case 45: {
            const _x$2 = new _M0TPC16string10StringView(s.str, s.start + 1 | 0, s.end);
            s$2 = _x$2;
            negative = true;
            break _L;
          }
          case 43: {
            const _x$3 = new _M0TPC16string10StringView(s.str, s.start + 1 | 0, s.end);
            rest = _x$3;
            break _L$2;
          }
          default: {
            rest = s;
            break _L$2;
          }
        }
      } else {
        rest = s;
        break _L$2;
      }
    }
    s$2 = rest;
    negative = false;
    break _L;
  }
  if ((s$2.end - s$2.start | 0) === 0) {
    return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(undefined);
  }
  const _bind = _M0FPC28internal7strconv13parse__digits(s$2, 0n);
  const _s = _bind._0;
  const _mantissa = _bind._1;
  const _consumed = _bind._2;
  let mantissa = _mantissa;
  let s$3 = _s;
  let n_digits = _consumed;
  let n_after_dot = 0;
  let exponent = 0n;
  const _bind$2 = s$3;
  if ((_bind$2.end - _bind$2.start | 0) >= 1) {
    const _x = _bind$2.str.charCodeAt(_bind$2.start);
    if (_x === 46) {
      const _x$2 = new _M0TPC16string10StringView(_bind$2.str, _bind$2.start + 1 | 0, _bind$2.end);
      s$3 = _x$2;
      const _bind$3 = _M0FPC28internal7strconv13parse__digits(s$3, mantissa);
      const _new_s = _bind$3._0;
      const _new_mantissa = _bind$3._1;
      const _consumed_digit = _bind$3._2;
      s$3 = _new_s;
      mantissa = _new_mantissa;
      n_after_dot = _consumed_digit;
      exponent = BigInt.asUintN(64, -BigInt.asUintN(64, BigInt(n_after_dot)));
    }
  }
  n_digits = n_digits + n_after_dot | 0;
  if (n_digits === 0) {
    return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(undefined);
  }
  let exp_number = 0n;
  let rest;
  _L$2: {
    _L$3: {
      const _bind$3 = s$3;
      if ((_bind$3.end - _bind$3.start | 0) >= 1) {
        const _x = _bind$3.str.charCodeAt(_bind$3.start);
        switch (_x) {
          case 101: {
            const _x$2 = new _M0TPC16string10StringView(_bind$3.str, _bind$3.start + 1 | 0, _bind$3.end);
            rest = _x$2;
            break _L$3;
          }
          case 69: {
            const _x$3 = new _M0TPC16string10StringView(_bind$3.str, _bind$3.start + 1 | 0, _bind$3.end);
            rest = _x$3;
            break _L$3;
          }
        }
      }
      break _L$2;
    }
    const _bind$3 = _M0FPC28internal7strconv17parse__scientific(rest);
    let _bind$4;
    if (_bind$3 === undefined) {
      return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(undefined);
    } else {
      const _Some = _bind$3;
      _bind$4 = _Some;
    }
    const _new_s = _bind$4._0;
    const _exp_number_val = _bind$4._1;
    s$3 = _new_s;
    exp_number = _exp_number_val;
    exponent = BigInt.asUintN(64, exponent + exp_number);
  }
  const _bind$3 = s$3;
  if ((_bind$3.end - _bind$3.start | 0) === 0) {
    if (n_digits <= 19) {
      return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(new _M0TPC28internal7strconv6Number(exponent, mantissa, negative, false));
    }
    n_digits = n_digits - 19 | 0;
    let many_digits = false;
    let _tmp = s.str;
    let _tmp$2 = s.start;
    let _tmp$3 = s.end;
    _L$3: while (true) {
      const s_str = _tmp;
      const s_start = _tmp$2;
      const s_end = _tmp$3;
      _L$4: {
        let rest$2;
        let ch;
        _L$5: {
          if ((s_end - s_start | 0) >= 1) {
            const _x = s_str.charCodeAt(s_start);
            switch (_x) {
              case 48: {
                const _x$2 = new _M0TPC16string10StringView(s_str, s_start + 1 | 0, s_end);
                rest$2 = _x$2;
                ch = _x;
                break _L$5;
              }
              case 46: {
                const _x$3 = new _M0TPC16string10StringView(s_str, s_start + 1 | 0, s_end);
                rest$2 = _x$3;
                ch = _x;
                break _L$5;
              }
              default: {
                break _L$4;
              }
            }
          } else {
            break _L$4;
          }
        }
        n_digits = n_digits - ((ch - 46 | 0) / 2 | 0) | 0;
        _tmp = rest$2.str;
        _tmp$2 = rest$2.start;
        _tmp$3 = rest$2.end;
        continue;
      }
      break;
    }
    if (n_digits > 0) {
      many_digits = true;
      mantissa = 0n;
      const _bind$4 = _M0FPC28internal7strconv20try__parse__19digits(s, mantissa);
      const _s$2 = _bind$4._0;
      const _new_mantissa = _bind$4._1;
      const _consumed_digit = _bind$4._2;
      mantissa = _new_mantissa;
      let _tmp$4;
      if (BigInt.asUintN(64, mantissa) >= BigInt.asUintN(64, _M0FPC28internal7strconv17min__19digit__int)) {
        _tmp$4 = _consumed_digit;
      } else {
        if (_M0MPC16string6String24char__length__ge_2einner(_s$2.str, 1, _s$2.start, _s$2.end)) {
          const _tmp$5 = _s$2.str;
          const _bind$5 = _M0MPC16string6String29offset__of__nth__char_2einner(_s$2.str, 1, _s$2.start, _s$2.end);
          let _tmp$6;
          if (_bind$5 === undefined) {
            _tmp$6 = _s$2.end;
          } else {
            const _Some = _bind$5;
            _tmp$6 = _Some;
          }
          const _x = new _M0TPC16string10StringView(_tmp$5, _tmp$6, _s$2.end);
          const _bind$6 = _M0FPC28internal7strconv20try__parse__19digits(_x, mantissa);
          const _new_mantissa$2 = _bind$6._1;
          const _consumed_digit$2 = _bind$6._2;
          mantissa = _new_mantissa$2;
          _tmp$4 = _consumed_digit$2;
        } else {
          return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(undefined);
        }
      }
      exponent = BigInt.asUintN(64, BigInt(_tmp$4));
      exponent = BigInt.asUintN(64, exponent + exp_number);
    }
    return new _M0DTPC16result6ResultGORPC28internal7strconv6NumberRPC15error5ErrorE2Ok(new _M0TPC28internal7strconv6Number(exponent, mantissa, negative, many_digits));
  } else {
    return _M0FPC28internal7strconv11syntax__errGORPC28internal7strconv6NumberE();
  }
}
function _M0FPC28internal7strconv15parse__inf__nan(rest) {
  let pos;
  let rest$2;
  _L: {
    let rest$3;
    _L$2: {
      if ((rest.end - rest.start | 0) >= 1) {
        const _x = rest.str.charCodeAt(rest.start);
        switch (_x) {
          case 45: {
            const _x$2 = new _M0TPC16string10StringView(rest.str, rest.start + 1 | 0, rest.end);
            pos = false;
            rest$2 = _x$2;
            break _L;
          }
          case 43: {
            const _x$3 = new _M0TPC16string10StringView(rest.str, rest.start + 1 | 0, rest.end);
            rest$3 = _x$3;
            break _L$2;
          }
          default: {
            rest$3 = rest;
            break _L$2;
          }
        }
      } else {
        rest$3 = rest;
        break _L$2;
      }
    }
    pos = true;
    rest$2 = rest$3;
    break _L;
  }
  let _cursor_305 = 0;
  const _input_end_307 = rest$2.end - rest$2.start | 0;
  let _accept_state_308 = -1;
  let _match_end_309 = -1;
  let _labelled_block_result;
  _L$2: {
    let _labelled_block_result$2;
    _L$3: {
      if ((_cursor_305 + 2 | 0) < _input_end_307) {
        let _labelled_block_result$3;
        _L$4: {
          let _labelled_block_result$4;
          _L$5: {
            const _next_char_330 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
            _cursor_305 = _cursor_305 + 1 | 0;
            if (_next_char_330 < 79) {
              if (_next_char_330 < 74) {
                if (_next_char_330 < 73) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$3 = undefined;
                  break _L$4;
                }
              } else {
                if (_next_char_330 > 77) {
                  _labelled_block_result$4 = undefined;
                  break _L$5;
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            } else {
              if (_next_char_330 > 104) {
                if (_next_char_330 < 110) {
                  if (_next_char_330 < 106) {
                    _labelled_block_result$3 = undefined;
                    break _L$4;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  if (_next_char_330 > 110) {
                    _labelled_block_result = undefined;
                    break _L$2;
                  } else {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  }
                }
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          }
          let _labelled_block_result$5;
          _L$6: {
            const _next_char_328 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
            _cursor_305 = _cursor_305 + 1 | 0;
            if (_next_char_328 < 66) {
              if (_next_char_328 < 65) {
                _labelled_block_result = undefined;
                break _L$2;
              } else {
                _labelled_block_result$5 = undefined;
                break _L$6;
              }
            } else {
              if (_next_char_328 > 96) {
                if (_next_char_328 < 98) {
                  _labelled_block_result$5 = undefined;
                  break _L$6;
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          }
          let _labelled_block_result$6;
          _L$7: {
            const _next_char_326 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
            _cursor_305 = _cursor_305 + 1 | 0;
            if (_next_char_326 < 79) {
              if (_next_char_326 < 78) {
                _labelled_block_result = undefined;
                break _L$2;
              } else {
                _labelled_block_result$6 = undefined;
                break _L$7;
              }
            } else {
              if (_next_char_326 > 109) {
                if (_next_char_326 < 111) {
                  _labelled_block_result$6 = undefined;
                  break _L$7;
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          }
          if (_cursor_305 < _input_end_307) {
            _labelled_block_result = undefined;
            break _L$2;
          } else {
            _accept_state_308 = 0;
            _match_end_309 = _cursor_305;
            _labelled_block_result = undefined;
            break _L$2;
          }
        }
        let _labelled_block_result$4;
        _L$5: {
          const _next_char_324 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
          _cursor_305 = _cursor_305 + 1 | 0;
          if (_next_char_324 < 79) {
            if (_next_char_324 < 78) {
              _labelled_block_result = undefined;
              break _L$2;
            } else {
              _labelled_block_result$4 = undefined;
              break _L$5;
            }
          } else {
            if (_next_char_324 > 109) {
              if (_next_char_324 < 111) {
                _labelled_block_result$4 = undefined;
                break _L$5;
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            } else {
              _labelled_block_result = undefined;
              break _L$2;
            }
          }
        }
        let _labelled_block_result$5;
        _L$6: {
          const _next_char_322 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
          _cursor_305 = _cursor_305 + 1 | 0;
          if (_next_char_322 < 71) {
            if (_next_char_322 < 70) {
              _labelled_block_result = undefined;
              break _L$2;
            } else {
              _labelled_block_result$5 = undefined;
              break _L$6;
            }
          } else {
            if (_next_char_322 > 101) {
              if (_next_char_322 < 103) {
                _labelled_block_result$5 = undefined;
                break _L$6;
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            } else {
              _labelled_block_result = undefined;
              break _L$2;
            }
          }
        }
        if (_cursor_305 < _input_end_307) {
          let _labelled_block_result$6;
          _L$7: {
            const _next_char_320 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
            _cursor_305 = _cursor_305 + 1 | 0;
            if (_next_char_320 < 74) {
              if (_next_char_320 < 73) {
                _labelled_block_result = undefined;
                break _L$2;
              } else {
                _labelled_block_result$6 = undefined;
                break _L$7;
              }
            } else {
              if (_next_char_320 > 104) {
                if (_next_char_320 < 106) {
                  _labelled_block_result$6 = undefined;
                  break _L$7;
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          }
          if ((_cursor_305 + 3 | 0) < _input_end_307) {
            let _labelled_block_result$7;
            _L$8: {
              const _next_char_318 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
              _cursor_305 = _cursor_305 + 1 | 0;
              if (_next_char_318 < 79) {
                if (_next_char_318 < 78) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$7 = undefined;
                  break _L$8;
                }
              } else {
                if (_next_char_318 > 109) {
                  if (_next_char_318 < 111) {
                    _labelled_block_result$7 = undefined;
                    break _L$8;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            let _labelled_block_result$8;
            _L$9: {
              const _next_char_316 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
              _cursor_305 = _cursor_305 + 1 | 0;
              if (_next_char_316 < 74) {
                if (_next_char_316 < 73) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$8 = undefined;
                  break _L$9;
                }
              } else {
                if (_next_char_316 > 104) {
                  if (_next_char_316 < 106) {
                    _labelled_block_result$8 = undefined;
                    break _L$9;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            let _labelled_block_result$9;
            _L$10: {
              const _next_char_314 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
              _cursor_305 = _cursor_305 + 1 | 0;
              if (_next_char_314 < 85) {
                if (_next_char_314 < 84) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$9 = undefined;
                  break _L$10;
                }
              } else {
                if (_next_char_314 > 115) {
                  if (_next_char_314 < 117) {
                    _labelled_block_result$9 = undefined;
                    break _L$10;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            let _labelled_block_result$10;
            _L$11: {
              const _next_char_312 = rest$2.str.charCodeAt(rest$2.start + _cursor_305 | 0);
              _cursor_305 = _cursor_305 + 1 | 0;
              if (_next_char_312 < 90) {
                if (_next_char_312 < 89) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$10 = undefined;
                  break _L$11;
                }
              } else {
                if (_next_char_312 > 120) {
                  if (_next_char_312 < 122) {
                    _labelled_block_result$10 = undefined;
                    break _L$11;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            if (_cursor_305 < _input_end_307) {
              _labelled_block_result = undefined;
              break _L$2;
            } else {
              _labelled_block_result$2 = undefined;
              break _L$3;
            }
          } else {
            _labelled_block_result = undefined;
            break _L$2;
          }
        } else {
          _labelled_block_result$2 = undefined;
          break _L$3;
        }
      } else {
        _labelled_block_result = undefined;
        break _L$2;
      }
    }
    _accept_state_308 = 1;
    _match_end_309 = _cursor_305;
    _labelled_block_result = undefined;
    break _L$2;
  }
  const _bind = _accept_state_308;
  switch (_bind) {
    case 0: {
      return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(_M0FPC16double14not__a__number);
    }
    case 1: {
      return pos ? new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(_M0FPC16double8infinity) : new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(_M0FPC16double13neg__infinity);
    }
    default: {
      return _M0FPC28internal7strconv11syntax__errGdE();
    }
  }
}
function _M0FPC28internal7strconv12checked__mul(a, b) {
  if (BigInt.asUintN(64, a) === BigInt.asUintN(64, 0n) || BigInt.asUintN(64, b) === BigInt.asUintN(64, 0n)) {
    return _M0FPC28internal7strconv12checked__mulN6constrS1473;
  }
  if (BigInt.asUintN(64, a) === BigInt.asUintN(64, 1n)) {
    return b;
  }
  if (BigInt.asUintN(64, b) === BigInt.asUintN(64, 1n)) {
    return a;
  }
  if ($i64_clz(b) === 0 || $i64_clz(a) === 0) {
    return undefined;
  }
  if (b === 0n) {
    $panic();
  }
  const quotient = BigInt.asUintN(64, BigInt.asUintN(64, 18446744073709551615n) / BigInt.asUintN(64, b));
  if (BigInt.asUintN(64, a) > BigInt.asUintN(64, quotient)) {
    return undefined;
  }
  return BigInt.asUintN(64, a * b);
}
function _M0FPC28internal7strconv17check__underscore(str) {
  if (_M0MPC16string10StringView20contains__code__unit(str, 95)) {
    let rest;
    if ((str.end - str.start | 0) >= 1) {
      const _x = str.str.charCodeAt(str.start);
      switch (_x) {
        case 43: {
          const _x$2 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
          rest = _x$2;
          break;
        }
        case 45: {
          const _x$3 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
          rest = _x$3;
          break;
        }
        default: {
          rest = str;
        }
      }
    } else {
      rest = str;
    }
    let rest$2;
    let allow_underscore;
    let hex;
    _L: {
      let _cursor_223 = 0;
      const _input_end_225 = rest.end - rest.start | 0;
      let _accept_state_226 = -1;
      let _match_end_227 = -1;
      let _labelled_block_result;
      _L$2: {
        if ((_cursor_223 + 1 | 0) < _input_end_225) {
          if (rest.str.charCodeAt(rest.start + _cursor_223 | 0) === 48) {
            _cursor_223 = _cursor_223 + 1 | 0;
            let _labelled_block_result$2;
            _L$3: {
              let _labelled_block_result$3;
              _L$4: {
                let _labelled_block_result$4;
                _L$5: {
                  const _next_char_229 = rest.str.charCodeAt(rest.start + _cursor_223 | 0);
                  _cursor_223 = _cursor_223 + 1 | 0;
                  if (_next_char_229 < 89) {
                    if (_next_char_229 < 79) {
                      if (_next_char_229 === 66) {
                        _labelled_block_result$2 = undefined;
                        break _L$3;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    } else {
                      if (_next_char_229 > 79) {
                        if (_next_char_229 < 88) {
                          _labelled_block_result = undefined;
                          break _L$2;
                        } else {
                          _labelled_block_result$4 = undefined;
                          break _L$5;
                        }
                      } else {
                        _labelled_block_result$3 = undefined;
                        break _L$4;
                      }
                    }
                  } else {
                    if (_next_char_229 > 97) {
                      if (_next_char_229 < 112) {
                        if (_next_char_229 < 99) {
                          _labelled_block_result$2 = undefined;
                          break _L$3;
                        } else {
                          if (_next_char_229 > 110) {
                            _labelled_block_result$3 = undefined;
                            break _L$4;
                          } else {
                            _labelled_block_result = undefined;
                            break _L$2;
                          }
                        }
                      } else {
                        if (_next_char_229 > 119) {
                          if (_next_char_229 < 121) {
                            _labelled_block_result$4 = undefined;
                            break _L$5;
                          } else {
                            _labelled_block_result = undefined;
                            break _L$2;
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      }
                    } else {
                      _labelled_block_result = undefined;
                      break _L$2;
                    }
                  }
                }
                _accept_state_226 = 2;
                _match_end_227 = _cursor_223;
                _labelled_block_result = undefined;
                break _L$2;
              }
              _accept_state_226 = 1;
              _match_end_227 = _cursor_223;
              _labelled_block_result = undefined;
              break _L$2;
            }
            _accept_state_226 = 0;
            _match_end_227 = _cursor_223;
            _labelled_block_result = undefined;
            break _L$2;
          } else {
            _labelled_block_result = undefined;
            break _L$2;
          }
        } else {
          _labelled_block_result = undefined;
          break _L$2;
        }
      }
      const _bind = _accept_state_226;
      switch (_bind) {
        case 2: {
          const rest$3 = _M0MPC16string10StringView12unsafe__view(rest, _match_end_227, _input_end_225);
          rest$2 = rest$3;
          allow_underscore = true;
          hex = true;
          break _L;
        }
        case 1: {
          const rest$4 = _M0MPC16string10StringView12unsafe__view(rest, _match_end_227, _input_end_225);
          rest$2 = rest$4;
          allow_underscore = true;
          hex = false;
          break _L;
        }
        case 0: {
          const rest$5 = _M0MPC16string10StringView12unsafe__view(rest, _match_end_227, _input_end_225);
          rest$2 = rest$5;
          allow_underscore = true;
          hex = false;
          break _L;
        }
        default: {
          rest$2 = rest;
          allow_underscore = false;
          hex = false;
          break _L;
        }
      }
    }
    let _tmp = rest$2.str;
    let _tmp$2 = rest$2.start;
    let _tmp$3 = rest$2.end;
    let _tmp$4 = allow_underscore;
    let _tmp$5 = false;
    while (true) {
      const rest_str = _tmp;
      const rest_start = _tmp$2;
      const rest_end = _tmp$3;
      const allow_underscore$2 = _tmp$4;
      const follow_underscore = _tmp$5;
      let rest$3;
      _L$2: {
        _L$3: {
          let rest$4;
          _L$4: {
            _L$5: {
              let rest$5;
              _L$6: {
                let rest$6;
                _L$7: {
                  if ((rest_end - rest_start | 0) === 0) {
                    return true;
                  } else {
                    if ((rest_end - rest_start | 0) === 1) {
                      const _x = rest_str.charCodeAt(rest_start);
                      if (_x === 95) {
                        return false;
                      } else {
                        if (_x >= 48 && _x <= 57) {
                          const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                          rest$6 = _x$2;
                          break _L$7;
                        } else {
                          if (_x >= 97 && _x <= 102) {
                            const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                            if (hex) {
                              rest$5 = _x$2;
                              break _L$6;
                            } else {
                              if (_x === 101) {
                                if (follow_underscore === true) {
                                  break _L$5;
                                } else {
                                  rest$4 = _x$2;
                                  break _L$4;
                                }
                              } else {
                                if (follow_underscore === true) {
                                  break _L$3;
                                } else {
                                  rest$3 = _x$2;
                                  break _L$2;
                                }
                              }
                            }
                          } else {
                            if (_x >= 65 && _x <= 70) {
                              const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                              if (hex) {
                                rest$5 = _x$2;
                                break _L$6;
                              } else {
                                if (_x === 69) {
                                  if (follow_underscore === true) {
                                    break _L$5;
                                  } else {
                                    rest$4 = _x$2;
                                    break _L$4;
                                  }
                                } else {
                                  if (follow_underscore === true) {
                                    break _L$3;
                                  } else {
                                    rest$3 = _x$2;
                                    break _L$2;
                                  }
                                }
                              }
                            } else {
                              if (_x === 46) {
                                if (follow_underscore === true) {
                                  break _L$5;
                                } else {
                                  const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                  rest$4 = _x$2;
                                  break _L$4;
                                }
                              } else {
                                if (_x === 43) {
                                  if (follow_underscore === true) {
                                    break _L$5;
                                  } else {
                                    const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                    rest$4 = _x$2;
                                    break _L$4;
                                  }
                                } else {
                                  if (_x === 45) {
                                    if (follow_underscore === true) {
                                      break _L$5;
                                    } else {
                                      const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                      rest$4 = _x$2;
                                      break _L$4;
                                    }
                                  } else {
                                    if (follow_underscore === true) {
                                      break _L$3;
                                    } else {
                                      const _bind = _M0MPC16string6String29offset__of__nth__char_2einner(rest_str, 1, rest_start, rest_end);
                                      let _tmp$6;
                                      if (_bind === undefined) {
                                        _tmp$6 = rest_end;
                                      } else {
                                        const _Some = _bind;
                                        _tmp$6 = _Some;
                                      }
                                      const _x$2 = new _M0TPC16string10StringView(rest_str, _tmp$6, rest_end);
                                      rest$3 = _x$2;
                                      break _L$2;
                                    }
                                  }
                                }
                              }
                            }
                          }
                        }
                      }
                    } else {
                      const _x = rest_str.charCodeAt(rest_start);
                      if (_x === 95) {
                        if (allow_underscore$2 === false) {
                          return false;
                        } else {
                          const _bind = rest_start + 1 | 0;
                          _tmp$2 = _bind;
                          _tmp$4 = false;
                          _tmp$5 = true;
                          continue;
                        }
                      } else {
                        if (_x >= 48 && _x <= 57) {
                          const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                          rest$6 = _x$2;
                          break _L$7;
                        } else {
                          if (_x >= 97 && _x <= 102) {
                            const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                            if (hex) {
                              rest$5 = _x$2;
                              break _L$6;
                            } else {
                              if (_x === 101) {
                                if (follow_underscore === true) {
                                  break _L$5;
                                } else {
                                  rest$4 = _x$2;
                                  break _L$4;
                                }
                              } else {
                                if (follow_underscore === true) {
                                  break _L$3;
                                } else {
                                  rest$3 = _x$2;
                                  break _L$2;
                                }
                              }
                            }
                          } else {
                            if (_x >= 65 && _x <= 70) {
                              const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                              if (hex) {
                                rest$5 = _x$2;
                                break _L$6;
                              } else {
                                if (_x === 69) {
                                  if (follow_underscore === true) {
                                    break _L$5;
                                  } else {
                                    rest$4 = _x$2;
                                    break _L$4;
                                  }
                                } else {
                                  if (follow_underscore === true) {
                                    break _L$3;
                                  } else {
                                    rest$3 = _x$2;
                                    break _L$2;
                                  }
                                }
                              }
                            } else {
                              if (_x === 46) {
                                if (follow_underscore === true) {
                                  break _L$5;
                                } else {
                                  const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                  rest$4 = _x$2;
                                  break _L$4;
                                }
                              } else {
                                if (_x === 43) {
                                  if (follow_underscore === true) {
                                    break _L$5;
                                  } else {
                                    const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                    rest$4 = _x$2;
                                    break _L$4;
                                  }
                                } else {
                                  if (_x === 45) {
                                    if (follow_underscore === true) {
                                      break _L$5;
                                    } else {
                                      const _x$2 = new _M0TPC16string10StringView(rest_str, rest_start + 1 | 0, rest_end);
                                      rest$4 = _x$2;
                                      break _L$4;
                                    }
                                  } else {
                                    if (follow_underscore === true) {
                                      break _L$3;
                                    } else {
                                      const _bind = _M0MPC16string6String29offset__of__nth__char_2einner(rest_str, 1, rest_start, rest_end);
                                      let _tmp$6;
                                      if (_bind === undefined) {
                                        _tmp$6 = rest_end;
                                      } else {
                                        const _Some = _bind;
                                        _tmp$6 = _Some;
                                      }
                                      const _x$2 = new _M0TPC16string10StringView(rest_str, _tmp$6, rest_end);
                                      rest$3 = _x$2;
                                      break _L$2;
                                    }
                                  }
                                }
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }
                _tmp = rest$6.str;
                _tmp$2 = rest$6.start;
                _tmp$3 = rest$6.end;
                _tmp$4 = true;
                _tmp$5 = false;
                continue;
              }
              _tmp = rest$5.str;
              _tmp$2 = rest$5.start;
              _tmp$3 = rest$5.end;
              _tmp$4 = true;
              _tmp$5 = false;
              continue;
            }
            return false;
          }
          _tmp = rest$4.str;
          _tmp$2 = rest$4.start;
          _tmp$3 = rest$4.end;
          _tmp$4 = false;
          _tmp$5 = false;
          continue;
        }
        return false;
      }
      _tmp = rest$3.str;
      _tmp$2 = rest$3.start;
      _tmp$3 = rest$3.end;
      _tmp$4 = false;
      _tmp$5 = false;
      continue;
    }
  } else {
    return true;
  }
}
function _M0FPC28internal7strconv14eisel__umul128(a, b) {
  const a_lo = BigInt.asUintN(64, a & 4294967295n);
  const a_hi = BigInt.asUintN(64, BigInt.asUintN(64, a) >> BigInt(32 & 63));
  const b_lo = BigInt.asUintN(64, b & 4294967295n);
  const b_hi = BigInt.asUintN(64, BigInt.asUintN(64, b) >> BigInt(32 & 63));
  const x = BigInt.asUintN(64, a_lo * b_lo);
  const y = BigInt.asUintN(64, BigInt.asUintN(64, a_hi * b_lo) + BigInt.asUintN(64, BigInt.asUintN(64, x) >> BigInt(32 & 63)));
  const z = BigInt.asUintN(64, BigInt.asUintN(64, a_lo * b_hi) + BigInt.asUintN(64, y & 4294967295n));
  const hi = BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, a_hi * b_hi) + BigInt.asUintN(64, BigInt.asUintN(64, y) >> BigInt(32 & 63))) + BigInt.asUintN(64, BigInt.asUintN(64, z) >> BigInt(32 & 63)));
  return new _M0TPC28internal7strconv12EiselProduct(BigInt.asUintN(64, a * b), hi);
}
function _M0FPC28internal7strconv20try__eisel__lemire64(mantissa, exponent, negative) {
  if (BigInt.asUintN(64, mantissa) === BigInt.asUintN(64, 0n)) {
    return negative ? $i64_reinterpret_f64(9223372036854775808n) : 0;
  }
  if (BigInt.asIntN(64, exponent) < BigInt.asIntN(64, 18446744073709551268n) || BigInt.asIntN(64, exponent) > BigInt.asIntN(64, 347n)) {
    return _M0FPC16double14not__a__number;
  }
  const exponent$2 = Number(BigInt.asIntN(32, exponent)) | 0;
  const table_index = Math.imul(exponent$2 - -348 | 0, 2) | 0;
  const pow_hi = table_index >>> 0 < _M0FPC28internal7strconv27eisel__lemire__pow10__table.length ? _M0FPC28internal7strconv27eisel__lemire__pow10__table[table_index] : $oob();
  const _p = table_index + 1 | 0;
  const pow_lo = _p >>> 0 < _M0FPC28internal7strconv27eisel__lemire__pow10__table.length ? _M0FPC28internal7strconv27eisel__lemire__pow10__table[_p] : $oob();
  const pow_exp2 = 1 + (Math.imul(exponent$2, 108853) >> 15) | 0;
  const leading_zeros = $i64_clz(mantissa);
  const normalized = BigInt.asUintN(64, mantissa << BigInt(leading_zeros & 63));
  let result_exp2 = ((pow_exp2 + 63 | 0) + 1023 | 0) - leading_zeros | 0;
  const product = _M0FPC28internal7strconv14eisel__umul128(normalized, pow_hi);
  let product_hi = product.hi;
  let product_lo = product.lo;
  if (BigInt.asUintN(64, BigInt.asUintN(64, product_hi & 511n)) === BigInt.asUintN(64, 511n) && BigInt.asUintN(64, BigInt.asUintN(64, product_lo + normalized)) < BigInt.asUintN(64, normalized)) {
    const wider = _M0FPC28internal7strconv14eisel__umul128(normalized, pow_lo);
    let merged_hi = product_hi;
    const merged_lo = BigInt.asUintN(64, product_lo + wider.hi);
    if (BigInt.asUintN(64, merged_lo) < BigInt.asUintN(64, product_lo)) {
      merged_hi = BigInt.asUintN(64, merged_hi + 1n);
    }
    if (BigInt.asUintN(64, BigInt.asUintN(64, merged_hi & 511n)) === BigInt.asUintN(64, 511n) && (BigInt.asUintN(64, BigInt.asUintN(64, merged_lo + 1n)) === BigInt.asUintN(64, 0n) && BigInt.asUintN(64, BigInt.asUintN(64, wider.lo + normalized)) < BigInt.asUintN(64, normalized))) {
      return _M0FPC16double14not__a__number;
    }
    product_hi = merged_hi;
    product_lo = merged_lo;
  }
  const top_bit = Number(BigInt.asIntN(32, BigInt.asUintN(64, BigInt.asUintN(64, product_hi) >> BigInt(63 & 63)))) | 0;
  let result_mantissa = BigInt.asUintN(64, BigInt.asUintN(64, product_hi) >> BigInt(top_bit + 9 & 63));
  result_exp2 = result_exp2 - (1 - top_bit | 0) | 0;
  if (BigInt.asUintN(64, product_lo) === BigInt.asUintN(64, 0n) && (BigInt.asUintN(64, BigInt.asUintN(64, product_hi & 511n)) === BigInt.asUintN(64, 0n) && BigInt.asUintN(64, BigInt.asUintN(64, result_mantissa & 3n)) === BigInt.asUintN(64, 1n))) {
    return _M0FPC16double14not__a__number;
  }
  result_mantissa = BigInt.asUintN(64, result_mantissa + BigInt.asUintN(64, result_mantissa & 1n));
  result_mantissa = BigInt.asUintN(64, BigInt.asUintN(64, result_mantissa) >> BigInt(1 & 63));
  if (BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, result_mantissa) >> BigInt(53 & 63))) > BigInt.asUintN(64, 0n)) {
    result_mantissa = BigInt.asUintN(64, BigInt.asUintN(64, result_mantissa) >> BigInt(1 & 63));
    result_exp2 = result_exp2 + 1 | 0;
  }
  if (result_exp2 <= 0 || result_exp2 >= 2047) {
    return _M0FPC16double14not__a__number;
  }
  const exponent_bits = BigInt.asUintN(64, BigInt.asUintN(64, BigInt(result_exp2 >>> 0)) << BigInt(52 & 63));
  let result_bits = BigInt.asUintN(64, exponent_bits | BigInt.asUintN(64, result_mantissa & 4503599627370495n));
  if (negative) {
    result_bits = BigInt.asUintN(64, result_bits | 9223372036854775808n);
  }
  return $i64_reinterpret_f64(result_bits);
}
function _M0MPC28internal7strconv7Decimal9new__priv() {
  return new _M0TPC28internal7strconv7Decimal($makebytes(800, 0), 0, 0, false, false, 0);
}
function _M0MPC28internal7strconv7Decimal4trim(self) {
  while (true) {
    let _tmp;
    if (self.digits_num > 0) {
      const _tmp$2 = self.digits;
      const _tmp$3 = self.digits_num - 1 | 0;
      _tmp = (_tmp$3 >>> 0 < _tmp$2.length ? _tmp$2[_tmp$3] : $oob()) === 0;
    } else {
      _tmp = false;
    }
    if (_tmp) {
      self.digits_num = self.digits_num - 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (self.digits_num === 0) {
    self.decimal_point = 0;
    return;
  } else {
    return;
  }
}
function _M0FPC28internal7strconv26parse__decimal__from__view(str) {
  const d = _M0MPC28internal7strconv7Decimal9new__priv();
  let has_dp = false;
  let has_digits = false;
  let rest;
  _L: {
    _L$2: {
      if ((str.end - str.start | 0) >= 1) {
        const _x = str.str.charCodeAt(str.start);
        switch (_x) {
          case 45: {
            const _x$2 = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
            d.negative = true;
            rest = _x$2;
            break;
          }
          case 43: {
            rest = new _M0TPC16string10StringView(str.str, str.start + 1 | 0, str.end);
            break;
          }
          default: {
            break _L$2;
          }
        }
      } else {
        break _L$2;
      }
      break _L;
    }
    rest = str;
  }
  let rest$2;
  let _tmp = rest;
  while (true) {
    const rest$3 = _tmp;
    let rest$4;
    _L$2: {
      _L$3: {
        if ((rest$3.end - rest$3.start | 0) >= 1) {
          const _x = rest$3.str.charCodeAt(rest$3.start);
          if (_x === 95) {
            const _x$2 = new _M0TPC16string10StringView(rest$3.str, rest$3.start + 1 | 0, rest$3.end);
            _tmp = _x$2;
            continue;
          } else {
            if (_x === 46) {
              const _x$2 = new _M0TPC16string10StringView(rest$3.str, rest$3.start + 1 | 0, rest$3.end);
              if (!has_dp) {
                has_dp = true;
                d.decimal_point = d.digits_num;
                _tmp = _x$2;
                continue;
              } else {
                const _bind = _M0FPC28internal7strconv11syntax__errGuE();
                if (_bind.$tag === 1) {
                  const _ok = _bind;
                  _ok._0;
                } else {
                  return _bind;
                }
              }
            } else {
              if (_x >= 48 && _x <= 57) {
                const _x$2 = new _M0TPC16string10StringView(rest$3.str, rest$3.start + 1 | 0, rest$3.end);
                has_digits = true;
                if (_x === 48 && d.digits_num === 0) {
                  d.decimal_point = d.decimal_point - 1 | 0;
                  _tmp = _x$2;
                  continue;
                }
                if (d.digits_num < d.digits.length) {
                  const _tmp$2 = d.digits;
                  const _tmp$3 = d.digits_num;
                  if (_tmp$3 >>> 0 < _tmp$2.length) {
                    _tmp$2[_tmp$3] = (_x - 48 | 0) & 255;
                  } else {
                    $oob();
                  }
                  d.digits_num = d.digits_num + 1 | 0;
                } else {
                  if (!has_dp) {
                    d.overflowed = d.overflowed + 1 | 0;
                  }
                  if (_x !== 48) {
                    d.truncated = true;
                  }
                }
                _tmp = _x$2;
                continue;
              } else {
                rest$4 = rest$3;
                break _L$3;
              }
            }
          }
        } else {
          rest$4 = rest$3;
          break _L$3;
        }
        break _L$2;
      }
      rest$2 = rest$4;
      break;
    }
    continue;
  }
  if (has_digits) {
    if (!has_dp) {
      d.decimal_point = d.digits_num;
    }
    let rest$3;
    let rest$4;
    _L$2: {
      _L$3: {
        if ((rest$2.end - rest$2.start | 0) >= 1) {
          const _x = rest$2.str.charCodeAt(rest$2.start);
          switch (_x) {
            case 101: {
              const _x$2 = new _M0TPC16string10StringView(rest$2.str, rest$2.start + 1 | 0, rest$2.end);
              rest$4 = _x$2;
              break _L$3;
            }
            case 69: {
              const _x$3 = new _M0TPC16string10StringView(rest$2.str, rest$2.start + 1 | 0, rest$2.end);
              rest$4 = _x$3;
              break _L$3;
            }
            default: {
              rest$3 = rest$2;
            }
          }
        } else {
          rest$3 = rest$2;
        }
        break _L$2;
      }
      let exp_sign = 1;
      let rest$5;
      if ((rest$4.end - rest$4.start | 0) >= 1) {
        const _x = rest$4.str.charCodeAt(rest$4.start);
        switch (_x) {
          case 43: {
            rest$5 = new _M0TPC16string10StringView(rest$4.str, rest$4.start + 1 | 0, rest$4.end);
            break;
          }
          case 45: {
            const _x$2 = new _M0TPC16string10StringView(rest$4.str, rest$4.start + 1 | 0, rest$4.end);
            exp_sign = -1;
            rest$5 = _x$2;
            break;
          }
          default: {
            rest$5 = rest$4;
          }
        }
      } else {
        rest$5 = rest$4;
      }
      _L$4: {
        _L$5: {
          if ((rest$5.end - rest$5.start | 0) >= 1) {
            const _x = rest$5.str.charCodeAt(rest$5.start);
            if (_x >= 48 && _x <= 57) {
              const effective_dp = d.decimal_point + d.overflowed | 0;
              const exp_limit = exp_sign > 0 ? (effective_dp < 311 ? 311 - effective_dp | 0 : 0) : effective_dp > -331 ? effective_dp + 331 | 0 : 0;
              let exp = 0;
              let rest$6;
              let _tmp$2 = rest$5;
              while (true) {
                const rest$7 = _tmp$2;
                let rest$8;
                _L$6: {
                  if ((rest$7.end - rest$7.start | 0) >= 1) {
                    const _x$2 = rest$7.str.charCodeAt(rest$7.start);
                    if (_x$2 === 95) {
                      const _x$3 = new _M0TPC16string10StringView(rest$7.str, rest$7.start + 1 | 0, rest$7.end);
                      _tmp$2 = _x$3;
                      continue;
                    } else {
                      if (_x$2 >= 48 && _x$2 <= 57) {
                        const _x$3 = new _M0TPC16string10StringView(rest$7.str, rest$7.start + 1 | 0, rest$7.end);
                        if (exp < exp_limit) {
                          exp = (Math.imul(exp, 10) | 0) + (_x$2 - 48 | 0) | 0;
                          if (exp > exp_limit) {
                            exp = exp_limit;
                          }
                        }
                        _tmp$2 = _x$3;
                        continue;
                      } else {
                        rest$8 = rest$7;
                        break _L$6;
                      }
                    }
                  } else {
                    rest$8 = rest$7;
                    break _L$6;
                  }
                }
                rest$6 = rest$8;
                break;
              }
              d.decimal_point = d.decimal_point + (Math.imul(exp_sign, exp) | 0) | 0;
              rest$3 = rest$6;
            } else {
              break _L$5;
            }
          } else {
            break _L$5;
          }
          break _L$4;
        }
        const _bind = _M0FPC28internal7strconv11syntax__errGRPC16string10StringViewE();
        if (_bind.$tag === 1) {
          const _ok = _bind;
          rest$3 = _ok._0;
        } else {
          return _bind;
        }
      }
    }
    if ((rest$3.end - rest$3.start | 0) === 0) {
      _M0MPC28internal7strconv7Decimal4trim(d);
      return new _M0DTPC16result6ResultGRPC28internal7strconv7DecimalRPC15error5ErrorE2Ok(d);
    } else {
      return _M0FPC28internal7strconv11syntax__errGRPC16string10StringViewE();
    }
  } else {
    return _M0FPC28internal7strconv11syntax__errGRPC16string10StringViewE();
  }
}
function _M0FPC28internal7strconv20parse__decimal__priv(str) {
  return _M0FPC28internal7strconv26parse__decimal__from__view(str);
}
function _M0FPC28internal7strconv14assemble__bits(mantissa, exponent, negative) {
  const biased_exp = exponent - _M0FPC28internal7strconv12double__info.bias | 0;
  let bits = BigInt.asUintN(64, mantissa & BigInt.asUintN(64, BigInt.asUintN(64, 1n << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)) - 1n));
  const exp_bits = BigInt.asUintN(64, BigInt(biased_exp & ((1 << _M0FPC28internal7strconv12double__info.exponent_bits) - 1 | 0)));
  bits = BigInt.asUintN(64, bits | BigInt.asUintN(64, exp_bits << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)));
  if (negative) {
    bits = BigInt.asUintN(64, bits | BigInt.asUintN(64, BigInt.asUintN(64, 1n << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)) << BigInt(_M0FPC28internal7strconv12double__info.exponent_bits & 63)));
  }
  return bits;
}
function _M0MPC28internal7strconv7Decimal17should__round__up(self, d) {
  if (d < 0 || d >= self.digits_num) {
    return false;
  }
  let _tmp;
  const _tmp$2 = self.digits;
  if ((d >>> 0 < _tmp$2.length ? _tmp$2[d] : $oob()) === 5) {
    _tmp = (d + 1 | 0) === self.digits_num;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    if (self.truncated) {
      return true;
    }
    let _tmp$3;
    if (d > 0) {
      const _tmp$4 = self.digits;
      const _tmp$5 = d - 1 | 0;
      _tmp$3 = ((_tmp$5 >>> 0 < _tmp$4.length ? _tmp$4[_tmp$5] : $oob()) % 2 | 0) !== 0;
    } else {
      _tmp$3 = false;
    }
    return _tmp$3;
  }
  const _tmp$3 = self.digits;
  return (d >>> 0 < _tmp$3.length ? _tmp$3[d] : $oob()) >= 5;
}
function _M0MPC28internal7strconv7Decimal16rounded__integer(self) {
  if (self.decimal_point > 20) {
    return 18446744073709551615n;
  }
  let _tmp = 0n;
  let _tmp$2 = 0;
  while (true) {
    const n = _tmp;
    const i = _tmp$2;
    if (i < self.decimal_point && i < self.digits_num) {
      const _tmp$3 = BigInt.asUintN(64, n * 10n);
      const _tmp$4 = self.digits;
      const _p = i >>> 0 < _tmp$4.length ? _tmp$4[i] : $oob();
      _tmp = BigInt.asUintN(64, _tmp$3 + BigInt.asUintN(64, BigInt(_p)));
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      let n$2;
      let _tmp$3 = n;
      let _tmp$4 = i;
      while (true) {
        const n$3 = _tmp$3;
        const i$2 = _tmp$4;
        if (i$2 < self.decimal_point) {
          _tmp$3 = BigInt.asUintN(64, n$3 * 10n);
          _tmp$4 = i$2 + 1 | 0;
          continue;
        } else {
          n$2 = n$3;
          break;
        }
      }
      return _M0MPC28internal7strconv7Decimal17should__round__up(self, self.decimal_point) ? BigInt.asUintN(64, n$2 + 1n) : n$2;
    }
  }
}
function _M0MPC28internal7strconv7Decimal11new__digits(self, s) {
  const new_digits = (s >>> 0 < _M0FPC28internal7strconv19left__shift__cheats.length ? _M0FPC28internal7strconv19left__shift__cheats[s] : $oob())._0;
  const cheat_num = (s >>> 0 < _M0FPC28internal7strconv19left__shift__cheats.length ? _M0FPC28internal7strconv19left__shift__cheats[s] : $oob())._1;
  const _bind = cheat_num.length;
  let less;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
      const code_unit = cheat_num.charCodeAt(i);
      if (i >= self.digits_num) {
        less = true;
        break;
      }
      const d = code_unit - 48 | 0;
      const _tmp$2 = self.digits;
      if ((i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob()) !== d) {
        const _tmp$3 = self.digits;
        less = (i >>> 0 < _tmp$3.length ? _tmp$3[i] : $oob()) < d;
        break;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      less = false;
      break;
    }
  }
  return less ? new_digits - 1 | 0 : new_digits;
}
function _M0MPC28internal7strconv7Decimal11left__shift(self, s) {
  const new_digits = _M0MPC28internal7strconv7Decimal11new__digits(self, s);
  let read_index = self.digits_num - 1 | 0;
  let write_index = self.digits_num + new_digits | 0;
  let acc = 0n;
  while (true) {
    if (read_index >= 0) {
      const _tmp = self.digits;
      const _tmp$2 = read_index;
      const _p = _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
      const d = BigInt.asUintN(64, BigInt(_p));
      acc = BigInt.asUintN(64, acc + BigInt.asUintN(64, d << BigInt(s & 63)));
      if (10n === 0n) {
        $panic();
      }
      const quo = BigInt.asUintN(64, BigInt.asIntN(64, acc) / BigInt.asIntN(64, 10n));
      const rem = Number(BigInt.asIntN(32, BigInt.asUintN(64, acc - BigInt.asUintN(64, quo * 10n)))) | 0;
      write_index = write_index - 1 | 0;
      if (write_index < self.digits.length) {
        const _tmp$3 = self.digits;
        const _tmp$4 = write_index;
        if (_tmp$4 >>> 0 < _tmp$3.length) {
          _tmp$3[_tmp$4] = rem & 255;
        } else {
          $oob();
        }
      } else {
        if (rem !== 0) {
          self.truncated = true;
        }
      }
      acc = quo;
      read_index = read_index - 1 | 0;
      continue;
    } else {
      break;
    }
  }
  while (true) {
    if (BigInt.asIntN(64, acc) > BigInt.asIntN(64, 0n)) {
      if (10n === 0n) {
        $panic();
      }
      const quo = BigInt.asUintN(64, BigInt.asIntN(64, acc) / BigInt.asIntN(64, 10n));
      const rem = Number(BigInt.asIntN(32, BigInt.asUintN(64, acc - BigInt.asUintN(64, 10n * quo)))) | 0;
      write_index = write_index - 1 | 0;
      if (write_index < self.digits.length) {
        const _tmp = self.digits;
        const _tmp$2 = write_index;
        if (_tmp$2 >>> 0 < _tmp.length) {
          _tmp[_tmp$2] = rem & 255;
        } else {
          $oob();
        }
      } else {
        if (rem !== 0) {
          self.truncated = true;
        }
      }
      acc = quo;
      continue;
    } else {
      break;
    }
  }
  self.digits_num = self.digits_num + new_digits | 0;
  if (self.digits_num > self.digits.length) {
    self.digits_num = self.digits.length;
  }
  self.decimal_point = self.decimal_point + new_digits | 0;
  _M0MPC28internal7strconv7Decimal4trim(self);
}
function _M0MPC28internal7strconv7Decimal12right__shift(self, s) {
  let read_index = 0;
  let write_index = 0;
  let acc = 0n;
  while (true) {
    if (BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, acc) >> BigInt(s & 63))) === BigInt.asUintN(64, 0n)) {
      if (read_index >= self.digits_num) {
        while (true) {
          if (BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, acc) >> BigInt(s & 63))) === BigInt.asUintN(64, 0n)) {
            acc = BigInt.asUintN(64, acc * 10n);
            read_index = read_index + 1 | 0;
            continue;
          } else {
            break;
          }
        }
        break;
      }
      const _tmp = self.digits;
      const _tmp$2 = read_index;
      const d = _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
      acc = BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + BigInt.asUintN(64, BigInt(d)));
      read_index = read_index + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  self.decimal_point = self.decimal_point - (read_index - 1 | 0) | 0;
  const mask = BigInt.asUintN(64, BigInt.asUintN(64, 1n << BigInt(s & 63)) - 1n);
  while (true) {
    if (read_index < self.digits_num) {
      const out = BigInt.asUintN(64, BigInt.asUintN(64, acc) >> BigInt(s & 63));
      const _tmp = self.digits;
      const _tmp$2 = write_index;
      if (_tmp$2 >>> 0 < _tmp.length) {
        _tmp[_tmp$2] = (Number(BigInt.asIntN(32, out)) | 0) & 255;
      } else {
        $oob();
      }
      write_index = write_index + 1 | 0;
      acc = BigInt.asUintN(64, acc & mask);
      const _tmp$3 = self.digits;
      const _tmp$4 = read_index;
      const d = _tmp$4 >>> 0 < _tmp$3.length ? _tmp$3[_tmp$4] : $oob();
      acc = BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + BigInt.asUintN(64, BigInt(d)));
      read_index = read_index + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  while (true) {
    if (BigInt.asUintN(64, acc) > BigInt.asUintN(64, 0n)) {
      const out = BigInt.asUintN(64, BigInt.asUintN(64, acc) >> BigInt(s & 63));
      if (write_index < self.digits.length) {
        const _tmp = self.digits;
        const _tmp$2 = write_index;
        if (_tmp$2 >>> 0 < _tmp.length) {
          _tmp[_tmp$2] = (Number(BigInt.asIntN(32, out)) | 0) & 255;
        } else {
          $oob();
        }
        write_index = write_index + 1 | 0;
      } else {
        if (BigInt.asUintN(64, out) > BigInt.asUintN(64, 0n)) {
          self.truncated = true;
        }
      }
      acc = BigInt.asUintN(64, acc & mask);
      acc = BigInt.asUintN(64, acc * 10n);
      continue;
    } else {
      break;
    }
  }
  self.digits_num = write_index;
  _M0MPC28internal7strconv7Decimal4trim(self);
}
function _M0MPC28internal7strconv7Decimal11shift__priv(self, s) {
  if (self.digits_num === 0) {
    return undefined;
  }
  let s$2 = s;
  if (s$2 > 0) {
    while (true) {
      if (s$2 > 59) {
        _M0MPC28internal7strconv7Decimal11left__shift(self, 59);
        s$2 = s$2 - 59 | 0;
        continue;
      } else {
        break;
      }
    }
    _M0MPC28internal7strconv7Decimal11left__shift(self, s$2);
  }
  if (s$2 < 0) {
    while (true) {
      if (s$2 < -59) {
        _M0MPC28internal7strconv7Decimal12right__shift(self, 59);
        s$2 = s$2 + 59 | 0;
        continue;
      } else {
        break;
      }
    }
    _M0MPC28internal7strconv7Decimal12right__shift(self, -s$2 | 0);
    return;
  } else {
    return;
  }
}
function _M0MPC28internal7strconv7Decimal16to__double__priv(self) {
  let exponent = 0;
  let mantissa = 0n;
  const effective_dp = self.decimal_point + self.overflowed | 0;
  if (self.digits_num === 0 || effective_dp < -330) {
    mantissa = 0n;
    exponent = _M0FPC28internal7strconv12double__info.bias;
    const bits = _M0FPC28internal7strconv14assemble__bits(mantissa, exponent, self.negative);
    return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok($i64_reinterpret_f64(bits));
  }
  if (self.decimal_point > 310) {
    const _bind = _M0FPC28internal7strconv10range__errGuE();
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _ok._0;
    } else {
      return _bind;
    }
  }
  self.decimal_point = self.decimal_point + self.overflowed | 0;
  while (true) {
    if (self.decimal_point > 0) {
      let n;
      if (self.decimal_point >= _M0FPC28internal7strconv6powtab.length) {
        n = 60;
      } else {
        const _p = self.decimal_point;
        n = _p >>> 0 < _M0FPC28internal7strconv6powtab.length ? _M0FPC28internal7strconv6powtab[_p] : $oob();
      }
      _M0MPC28internal7strconv7Decimal11shift__priv(self, -n | 0);
      exponent = exponent + n | 0;
      continue;
    } else {
      break;
    }
  }
  while (true) {
    let _tmp;
    if (self.decimal_point < 0) {
      _tmp = true;
    } else {
      let _tmp$2;
      if (self.decimal_point === 0) {
        const _tmp$3 = self.digits;
        _tmp$2 = (0 >>> 0 < _tmp$3.length ? _tmp$3[0] : $oob()) < 5;
      } else {
        _tmp$2 = false;
      }
      _tmp = _tmp$2;
    }
    if (_tmp) {
      let n;
      if ((-self.decimal_point | 0) >= _M0FPC28internal7strconv6powtab.length) {
        n = 60;
      } else {
        const _p = -self.decimal_point | 0;
        n = _p >>> 0 < _M0FPC28internal7strconv6powtab.length ? _M0FPC28internal7strconv6powtab[_p] : $oob();
      }
      _M0MPC28internal7strconv7Decimal11shift__priv(self, n);
      exponent = exponent - n | 0;
      continue;
    } else {
      break;
    }
  }
  exponent = exponent - 1 | 0;
  if (exponent < (_M0FPC28internal7strconv12double__info.bias + 1 | 0)) {
    const n = (_M0FPC28internal7strconv12double__info.bias + 1 | 0) - exponent | 0;
    _M0MPC28internal7strconv7Decimal11shift__priv(self, -n | 0);
    exponent = exponent + n | 0;
  }
  if ((exponent - _M0FPC28internal7strconv12double__info.bias | 0) >= ((1 << _M0FPC28internal7strconv12double__info.exponent_bits) - 1 | 0)) {
    const _bind = _M0FPC28internal7strconv10range__errGuE();
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _ok._0;
    } else {
      return _bind;
    }
  }
  _M0MPC28internal7strconv7Decimal11shift__priv(self, _M0FPC28internal7strconv12double__info.mantissa_bits + 1 | 0);
  mantissa = _M0MPC28internal7strconv7Decimal16rounded__integer(self);
  if (BigInt.asUintN(64, mantissa) === BigInt.asUintN(64, BigInt.asUintN(64, 2n << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)))) {
    mantissa = BigInt.asUintN(64, BigInt.asIntN(64, mantissa) >> BigInt(1 & 63));
    exponent = exponent + 1 | 0;
    if ((exponent - _M0FPC28internal7strconv12double__info.bias | 0) >= ((1 << _M0FPC28internal7strconv12double__info.exponent_bits) - 1 | 0)) {
      const _bind = _M0FPC28internal7strconv10range__errGuE();
      if (_bind.$tag === 1) {
        const _ok = _bind;
        _ok._0;
      } else {
        return _bind;
      }
    }
  }
  if (BigInt.asUintN(64, BigInt.asUintN(64, mantissa & BigInt.asUintN(64, 1n << BigInt(_M0FPC28internal7strconv12double__info.mantissa_bits & 63)))) === BigInt.asUintN(64, 0n)) {
    exponent = _M0FPC28internal7strconv12double__info.bias;
  }
  const bits = _M0FPC28internal7strconv14assemble__bits(mantissa, exponent, self.negative);
  return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok($i64_reinterpret_f64(bits));
}
function _M0FPC28internal7strconv17pow10__fast__path(exponent) {
  const _p = exponent & 31;
  return _p >>> 0 < _M0FPC28internal7strconv5table.length ? _M0FPC28internal7strconv5table[_p] : $oob();
}
function _M0MPC28internal7strconv6Number14is__fast__path(self) {
  return BigInt.asIntN(64, _M0FPC28internal7strconv25min__exponent__fast__path) <= BigInt.asIntN(64, self.exponent) && (BigInt.asIntN(64, self.exponent) <= BigInt.asIntN(64, _M0FPC28internal7strconv36max__exponent__disguised__fast__path) && (BigInt.asUintN(64, self.mantissa) <= BigInt.asUintN(64, _M0FPC28internal7strconv25max__mantissa__fast__path) && !self.many_digits));
}
function _M0MPC28internal7strconv6Number15try__fast__path(self) {
  if (_M0MPC28internal7strconv6Number14is__fast__path(self)) {
    let value;
    if (BigInt.asIntN(64, self.exponent) <= BigInt.asIntN(64, _M0FPC28internal7strconv25max__exponent__fast__path)) {
      const value$2 = $f64_convert_i64_u(BigInt.asUintN(64, self.mantissa));
      value = BigInt.asIntN(64, self.exponent) < BigInt.asIntN(64, 0n) ? value$2 / _M0FPC28internal7strconv17pow10__fast__path(-(Number(BigInt.asIntN(32, self.exponent)) | 0) | 0) : value$2 * _M0FPC28internal7strconv17pow10__fast__path(Number(BigInt.asIntN(32, self.exponent)) | 0);
    } else {
      const shift = BigInt.asUintN(64, self.exponent - _M0FPC28internal7strconv25max__exponent__fast__path);
      const _tmp = self.mantissa;
      const _p = Number(BigInt.asIntN(32, shift)) | 0;
      const _bind = _M0FPC28internal7strconv12checked__mul(_tmp, _p >>> 0 < _M0FPC28internal7strconv10int__pow10.length ? _M0FPC28internal7strconv10int__pow10[_p] : $oob());
      if (_bind === undefined) {
        return _M0DTPC16option6OptionGdE4None__;
      } else {
        const _Some = _bind;
        const _mantissa = _Some;
        if (BigInt.asUintN(64, _mantissa) > BigInt.asUintN(64, _M0FPC28internal7strconv25max__mantissa__fast__path)) {
          return _M0DTPC16option6OptionGdE4None__;
        }
        value = $f64_convert_i64_u(BigInt.asUintN(64, _mantissa)) * _M0FPC28internal7strconv17pow10__fast__path(Number(BigInt.asIntN(32, _M0FPC28internal7strconv25max__exponent__fast__path)) | 0);
      }
    }
    return new _M0DTPC16option6OptionGdE4Some(self.negative ? -value : value);
  } else {
    return _M0DTPC16option6OptionGdE4None__;
  }
}
function _M0FPC28internal7strconv13parse__double(str) {
  if (!((str.end - str.start | 0) === 0)) {
    if (_M0FPC28internal7strconv17check__underscore(str)) {
      const _bind = _M0FPC28internal7strconv13parse__number(str);
      let _bind$2;
      if (_bind.$tag === 1) {
        const _ok = _bind;
        _bind$2 = _ok._0;
      } else {
        return _bind;
      }
      if (_bind$2 === undefined) {
        return _M0FPC28internal7strconv15parse__inf__nan(str);
      } else {
        const _Some = _bind$2;
        const _num = _Some;
        const _bind$3 = _M0MPC28internal7strconv6Number15try__fast__path(_num);
        if (_bind$3.$tag === 1) {
          const _Some$2 = _bind$3;
          const _value = _Some$2._0;
          return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(_value);
        } else {
          const fast = _num.many_digits ? _M0FPC16double14not__a__number : _M0FPC28internal7strconv20try__eisel__lemire64(_num.mantissa, _num.exponent, _num.negative);
          if (fast !== fast) {
            const _bind$4 = _M0FPC28internal7strconv20parse__decimal__priv(str);
            let _tmp;
            if (_bind$4.$tag === 1) {
              const _ok = _bind$4;
              _tmp = _ok._0;
            } else {
              return _bind$4;
            }
            return _M0MPC28internal7strconv7Decimal16to__double__priv(_tmp);
          } else {
            return new _M0DTPC16result6ResultGdRPC15error5ErrorE2Ok(fast);
          }
        }
      }
    } else {
      return _M0FPC28internal7strconv11syntax__errGdE();
    }
  } else {
    return _M0FPC28internal7strconv11syntax__errGdE();
  }
}
function _M0FPC14json20offset__to__position(input, offset) {
  const _bind = _M0MPC16string10StringView11code__units(input);
  const _bind$2 = _bind.end - _bind.start | 0;
  const _bind$3 = offset < 0 ? 0 : offset > _bind$2 ? _bind$2 : offset;
  const _bind_buf = _bind.buf;
  const _bind_start = _bind.start;
  const _bind_end = _bind$3 + _bind.start | 0;
  const _bind$4 = _bind_end - _bind_start | 0;
  let _tmp = 0;
  let _tmp$2 = 1;
  let _tmp$3 = 0;
  while (true) {
    const _ = _tmp;
    const line = _tmp$2;
    const column = _tmp$3;
    if (_ < _bind$4) {
      const code_unit = _bind_buf[_bind_start + _ | 0];
      if (code_unit === 10) {
        _tmp = _ + 1 | 0;
        _tmp$2 = line + 1 | 0;
        _tmp$3 = 0;
        continue;
      } else {
        _tmp = _ + 1 | 0;
        _tmp$3 = column + 1 | 0;
        continue;
      }
    } else {
      return new _M0TPC14json8Position(line, column);
    }
  }
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGORPC14json4JsonE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGcE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGiE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGsE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, shift) {
  const offset = ctx.offset + shift | 0;
  return new _M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error52moonbitlang_2fcore_2fjson_2eParseError_2eInvalidChar(_M0FPC14json20offset__to__position(ctx.input, offset), _M0MPC16option6Option10unwrap__orGcE(_M0MPC16string10StringView9get__char(ctx.input, offset), 65533)));
}
function _M0MPC14json12ParseContext21lex__skip__whitespace(ctx) {
  const end = ctx.end_offset;
  let _tmp;
  let _tmp$2 = ctx.offset;
  _L: while (true) {
    const offset = _tmp$2;
    if (offset >= end) {
      _tmp = offset;
      break;
    }
    _L$2: {
      const _bind = ctx.input;
      const _bind$2 = _bind.str.charCodeAt(_bind.start + offset | 0);
      switch (_bind$2) {
        case 32: {
          break _L$2;
        }
        case 9: {
          break _L$2;
        }
        case 13: {
          break _L$2;
        }
        case 10: {
          break _L$2;
        }
        default: {
          _tmp = offset;
          break _L;
        }
      }
    }
    _tmp$2 = offset + 1 | 0;
    continue;
  }
  ctx.offset = _tmp;
}
function _M0FPC14json12checked__mul(a, b) {
  if (BigInt.asUintN(64, a) === BigInt.asUintN(64, 0n) || BigInt.asUintN(64, b) === BigInt.asUintN(64, 0n)) {
    return _M0FPC14json12checked__mulN6constrS1752;
  }
  if (BigInt.asUintN(64, a) === BigInt.asUintN(64, 1n)) {
    return b;
  }
  if (BigInt.asUintN(64, b) === BigInt.asUintN(64, 1n)) {
    return a;
  }
  if ($i64_clz(b) === 0 || $i64_clz(a) === 0) {
    return undefined;
  }
  if (b === 0n) {
    $panic();
  }
  const quotient = BigInt.asUintN(64, BigInt.asUintN(64, 18446744073709551615n) / BigInt.asUintN(64, b));
  return BigInt.asUintN(64, a) > BigInt.asUintN(64, quotient) ? undefined : BigInt.asUintN(64, a * b);
}
function _M0FPC14json23json__pow10__fast__path(exponent) {
  const _p = exponent & 31;
  return _p >>> 0 < _M0FPC14json12pow10__table.length ? _M0FPC14json12pow10__table[_p] : $oob();
}
function _M0MPC14json14JsonNumberScan17try__fast__double(self) {
  if (BigInt.asUintN(64, self.mantissa) === BigInt.asUintN(64, 0n)) {
    return self.negative ? -0 : 0;
  }
  if (self.many_digits || (BigInt.asIntN(64, self.exponent) < BigInt.asIntN(64, 18446744073709551594n) || (BigInt.asIntN(64, self.exponent) > BigInt.asIntN(64, 37n) || BigInt.asUintN(64, self.mantissa) > BigInt.asUintN(64, 9007199254740992n)))) {
    return _M0FPC16double14not__a__number;
  }
  let value;
  if (BigInt.asIntN(64, self.exponent) <= BigInt.asIntN(64, 22n)) {
    const value$2 = $f64_convert_i64_u(BigInt.asUintN(64, self.mantissa));
    value = BigInt.asIntN(64, self.exponent) < BigInt.asIntN(64, 0n) ? value$2 / _M0FPC14json23json__pow10__fast__path(-(Number(BigInt.asIntN(32, self.exponent)) | 0) | 0) : value$2 * _M0FPC14json23json__pow10__fast__path(Number(BigInt.asIntN(32, self.exponent)) | 0);
  } else {
    const shift = BigInt.asUintN(64, self.exponent - 22n);
    const _tmp = self.mantissa;
    const _p = Number(BigInt.asIntN(32, shift)) | 0;
    const _bind = _M0FPC14json12checked__mul(_tmp, _p >>> 0 < _M0FPC14json17int__pow10__table.length ? _M0FPC14json17int__pow10__table[_p] : $oob());
    if (_bind === undefined) {
      return _M0FPC16double14not__a__number;
    } else {
      const _Some = _bind;
      const _mantissa = _Some;
      if (BigInt.asUintN(64, _mantissa) > BigInt.asUintN(64, 9007199254740992n)) {
        return _M0FPC16double14not__a__number;
      }
      value = $f64_convert_i64_u(BigInt.asUintN(64, _mantissa)) * _M0FPC14json23json__pow10__fast__path(22);
    }
  }
  return self.negative ? -value : value;
}
function _M0MPC14json12ParseContext17lex__integer__end(ctx, start, end) {
  const _bind = ctx.input;
  const negative = _bind.str.charCodeAt(_bind.start + start | 0) === 45;
  const number_start = negative ? start + 1 | 0 : start;
  let _tmp = number_start;
  let _tmp$2 = 0n;
  while (true) {
    const i = _tmp;
    const acc = _tmp$2;
    if (i >= end) {
      const value = negative ? BigInt.asUintN(64, -acc) : acc;
      const _bind$2 = $f64_convert_i64(BigInt.asIntN(64, value));
      const _bind$3 = undefined;
      return new _M0TPC14json11LexedNumber(_bind$3, _bind$2);
    }
    const _bind$2 = ctx.input;
    const digit = BigInt.asUintN(64, BigInt(_bind$2.str.charCodeAt(_bind$2.start + i | 0) - 48 | 0));
    if (10n === 0n) {
      $panic();
    }
    if (BigInt.asIntN(64, acc) > BigInt.asIntN(64, BigInt.asUintN(64, BigInt.asIntN(64, BigInt.asUintN(64, 9007199254740991n - digit)) / BigInt.asIntN(64, 10n)))) {
      const s = _M0MPC16string10StringView12unsafe__view(ctx.input, start, end);
      let _try_err;
      _L: {
        const _bind$3 = _M0FPC28internal7strconv13parse__double(s);
        let value;
        if (_bind$3.$tag === 1) {
          const _ok = _bind$3;
          value = _ok._0;
        } else {
          const _err = _bind$3;
          _try_err = _err._0;
          break _L;
        }
        const _bind$4 = s;
        return new _M0TPC14json11LexedNumber(_bind$4, value);
      }
      let _tmp$3;
      if (negative) {
        const _bind$3 = s;
        _tmp$3 = new _M0TPC14json11LexedNumber(_bind$3, _M0FPC16double13neg__infinity);
      } else {
        const _bind$3 = s;
        _tmp$3 = new _M0TPC14json11LexedNumber(_bind$3, _M0FPC16double8infinity);
      }
      return _tmp$3;
    }
    _tmp = i + 1 | 0;
    _tmp$2 = BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + digit);
    continue;
  }
}
function _M0MPC14json12ParseContext18scan__json__number(ctx, start, end) {
  const _bind = ctx.input;
  const negative = _bind.str.charCodeAt(_bind.start + start | 0) === 45;
  let has_decimal = false;
  let has_exponent = false;
  let exponent_negative = false;
  let exponent_part = 0n;
  let fractional_digits = 0;
  let mantissa = 0n;
  let significant_digits = 0;
  let seen_nonzero = false;
  const _bind$2 = negative ? start + 1 | 0 : start;
  let _tmp = _bind$2;
  while (true) {
    const i = _tmp;
    if (i < end) {
      _L: {
        _L$2: {
          const _bind$3 = ctx.input;
          const _bind$4 = _bind$3.str.charCodeAt(_bind$3.start + i | 0);
          if (_bind$4 >= 48 && _bind$4 <= 57) {
            const digit = _bind$4 - 48 | 0;
            if (has_exponent) {
              if (BigInt.asIntN(64, exponent_part) < BigInt.asIntN(64, 100000n)) {
                const next_exponent = BigInt.asUintN(64, BigInt.asUintN(64, exponent_part * 10n) + BigInt.asUintN(64, BigInt(digit)));
                exponent_part = BigInt.asIntN(64, next_exponent) > BigInt.asIntN(64, 100000n) ? 100000n : next_exponent;
              }
            } else {
              if (has_decimal) {
                fractional_digits = fractional_digits + 1 | 0;
              }
              if (digit !== 0 || seen_nonzero) {
                seen_nonzero = true;
                significant_digits = significant_digits + 1 | 0;
                if (significant_digits <= 19) {
                  mantissa = BigInt.asUintN(64, BigInt.asUintN(64, mantissa * 10n) + BigInt.asUintN(64, BigInt(digit >>> 0)));
                }
              }
            }
          } else {
            if (_bind$4 === 46) {
              has_decimal = true;
            } else {
              if (_bind$4 === 101) {
                break _L$2;
              } else {
                if (_bind$4 === 69) {
                  break _L$2;
                }
              }
            }
          }
          break _L;
        }
        has_exponent = true;
        if ((i + 1 | 0) < end) {
          const _bind$3 = ctx.input;
          const next = _bind$3.str.charCodeAt(_bind$3.start + (i + 1 | 0) | 0);
          if (next === 45) {
            exponent_negative = true;
          }
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const exponent_part$2 = exponent_negative ? BigInt.asUintN(64, -exponent_part) : exponent_part;
  return new _M0TPC14json14JsonNumberScan(negative, !has_decimal && !has_exponent, mantissa, BigInt.asUintN(64, exponent_part$2 - BigInt.asUintN(64, BigInt(fractional_digits))), significant_digits > 19);
}
function _M0MPC14json12ParseContext18lex__number__value(ctx, start, end) {
  const scan = _M0MPC14json12ParseContext18scan__json__number(ctx, start, end);
  if (scan.is_integer) {
    if (!scan.many_digits && (BigInt.asUintN(64, scan.exponent) === BigInt.asUintN(64, 0n) && BigInt.asUintN(64, scan.mantissa) <= BigInt.asUintN(64, 9007199254740991n))) {
      const v = $f64_convert_i64(BigInt.asIntN(64, scan.mantissa));
      const value = scan.negative ? -v : v;
      const _bind = undefined;
      return new _M0TPC14json11LexedNumber(_bind, value);
    }
    return _M0MPC14json12ParseContext17lex__integer__end(ctx, start, end);
  }
  const fast = _M0MPC14json14JsonNumberScan17try__fast__double(scan);
  if (!(fast !== fast)) {
    const _bind = undefined;
    return new _M0TPC14json11LexedNumber(_bind, fast);
  }
  if (!scan.many_digits) {
    const fast$2 = _M0FPC28internal7strconv20try__eisel__lemire64(scan.mantissa, scan.exponent, scan.negative);
    if (!(fast$2 !== fast$2)) {
      const _bind = undefined;
      return new _M0TPC14json11LexedNumber(_bind, fast$2);
    }
  }
  const s = _M0MPC16string10StringView12unsafe__view(ctx.input, start, end);
  let _try_err;
  _L: {
    const _bind = _M0FPC28internal7strconv13parse__double(s);
    let d;
    if (_bind.$tag === 1) {
      const _ok = _bind;
      d = _ok._0;
    } else {
      const _err = _bind;
      _try_err = _err._0;
      break _L;
    }
    const _bind$2 = undefined;
    return new _M0TPC14json11LexedNumber(_bind$2, d);
  }
  if (scan.negative) {
    const _bind = s;
    return new _M0TPC14json11LexedNumber(_bind, _M0FPC16double13neg__infinity);
  } else {
    const _bind = s;
    return new _M0TPC14json11LexedNumber(_bind, _M0FPC16double8infinity);
  }
}
function _M0MPC14json12ParseContext16lex__number__end(ctx, start, end) {
  const number = _M0MPC14json12ParseContext18lex__number__value(ctx, start, end);
  if (ctx.preserve_number_repr) {
    const _bind = number.value;
    const _bind$2 = _M0MPC16string10StringView12unsafe__view(ctx.input, start, end);
    return new _M0TPC14json11LexedNumber(_bind$2, _bind);
  } else {
    return number;
  }
}
function _M0MPC14json12ParseContext20reject__char_2einnerGcE(ctx, blame) {
  if (ctx.offset < ctx.end_offset) {
    const _tmp = ctx.offset;
    const _bind = _M0MPC16string10StringView9get__char(ctx.input, ctx.offset);
    let _tmp$2;
    if (_bind === -1) {
      _tmp$2 = 1;
    } else {
      const _Some = _bind;
      const _c = _Some;
      const _p = _c;
      _tmp$2 = _p <= 65535 ? 1 : 2;
    }
    ctx.offset = _tmp + _tmp$2 | 0;
    return _M0MPC14json12ParseContext21invalid__char_2einnerGcE(ctx, blame - ctx.offset | 0);
  } else {
    return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext20reject__char_2einnerGiE(ctx, blame) {
  if (ctx.offset < ctx.end_offset) {
    const _tmp = ctx.offset;
    const _bind = _M0MPC16string10StringView9get__char(ctx.input, ctx.offset);
    let _tmp$2;
    if (_bind === -1) {
      _tmp$2 = 1;
    } else {
      const _Some = _bind;
      const _c = _Some;
      const _p = _c;
      _tmp$2 = _p <= 65535 ? 1 : 2;
    }
    ctx.offset = _tmp + _tmp$2 | 0;
    return _M0MPC14json12ParseContext21invalid__char_2einnerGiE(ctx, blame - ctx.offset | 0);
  } else {
    return new _M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext20reject__char_2einnerGuE(ctx, blame) {
  if (ctx.offset < ctx.end_offset) {
    const _tmp = ctx.offset;
    const _bind = _M0MPC16string10StringView9get__char(ctx.input, ctx.offset);
    let _tmp$2;
    if (_bind === -1) {
      _tmp$2 = 1;
    } else {
      const _Some = _bind;
      const _c = _Some;
      const _p = _c;
      _tmp$2 = _p <= 65535 ? 1 : 2;
    }
    ctx.offset = _tmp + _tmp$2 | 0;
    return _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, blame - ctx.offset | 0);
  } else {
    return new _M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext12reject__charGcE(ctx, blame$46$opt) {
  let blame;
  if (blame$46$opt === undefined) {
    blame = ctx.offset;
  } else {
    const _Some = blame$46$opt;
    blame = _Some;
  }
  return _M0MPC14json12ParseContext20reject__char_2einnerGcE(ctx, blame);
}
function _M0MPC14json12ParseContext12reject__charGiE(ctx, blame$46$opt) {
  let blame;
  if (blame$46$opt === undefined) {
    blame = ctx.offset;
  } else {
    const _Some = blame$46$opt;
    blame = _Some;
  }
  return _M0MPC14json12ParseContext20reject__char_2einnerGiE(ctx, blame);
}
function _M0MPC14json12ParseContext16lex__hex__digits(ctx, n) {
  let _tmp;
  let _tmp$2 = 0;
  let _tmp$3 = 0;
  while (true) {
    const _ = _tmp$2;
    const r = _tmp$3;
    if (_ < n) {
      if (ctx.offset < ctx.end_offset) {
        const _bind = ctx.input;
        const unit = _bind.str.charCodeAt(_bind.start + ctx.offset | 0);
        let d;
        if (unit >= 48 && unit <= 57) {
          d = unit - 48 | 0;
        } else {
          if (unit >= 65 && unit <= 70) {
            d = (unit - 65 | 0) + 10 | 0;
          } else {
            if (unit >= 97 && unit <= 102) {
              d = (unit - 97 | 0) + 10 | 0;
            } else {
              const _bind$2 = _M0MPC14json12ParseContext12reject__charGiE(ctx, undefined);
              if (_bind$2.$tag === 1) {
                const _ok = _bind$2;
                d = _ok._0;
              } else {
                return _bind$2;
              }
            }
          }
        }
        ctx.offset = ctx.offset + 1 | 0;
        _tmp$2 = _ + 1 | 0;
        _tmp$3 = r << 4 | d;
        continue;
      } else {
        return new _M0DTPC16result6ResultGiRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
      }
    } else {
      _tmp = r;
      break;
    }
  }
  return new _M0DTPC16result6ResultGiRPC14json10ParseErrorE2Ok(_tmp);
}
function _M0MPC14json12ParseContext19unpaired__surrogateGcE(ctx, escape_start) {
  return _M0MPC14json12ParseContext21invalid__char_2einnerGcE(ctx, escape_start - ctx.offset | 0);
}
function _M0MPC14json12ParseContext20lex__unicode__escape(ctx) {
  const escape_start = ctx.offset - 2 | 0;
  const _bind = _M0MPC14json12ParseContext16lex__hex__digits(ctx, 4);
  let first;
  if (_bind.$tag === 1) {
    const _ok = _bind;
    first = _ok._0;
  } else {
    return _bind;
  }
  if (first >= 55296 && first <= 56319) {
    _L: {
      const _bind$2 = _M0MPC16string10StringView3get(ctx.input, ctx.offset);
      if (_bind$2 === -1) {
        break _L;
      } else {
        const _Some = _bind$2;
        const _x = _Some;
        if (_x === 92) {
          const _scanner_data_461 = ctx.input;
          const _scanner_data_start_462 = _scanner_data_461.start;
          const _scan_cursor_467 = ctx.offset;
          if (_scan_cursor_467 >>> 0 > (_scanner_data_461.end - _scanner_data_461.start | 0) >>> 0) {
            $panic("lexscan: cursor is out of range");
          }
          let _cursor_458 = _scanner_data_start_462 + _scan_cursor_467 | 0;
          const _input_end_460 = _scanner_data_start_462 + (_scanner_data_461.end - _scanner_data_461.start | 0) | 0;
          const _start_459 = _cursor_458;
          let _accept_state_463 = -1;
          let _match_end_464 = -1;
          let _labelled_block_result;
          _L$2: {
            if (_cursor_458 < _input_end_460) {
              const _next_char_466 = _scanner_data_461.str.charCodeAt(_cursor_458);
              _cursor_458 = _cursor_458 + 1 | 0;
              if (_next_char_466 < 93) {
                if (_next_char_466 < 92) {
                  _labelled_block_result = undefined;
                  break _L$2;
                } else {
                  if (_cursor_458 < _input_end_460) {
                    if (_scanner_data_461.str.charCodeAt(_cursor_458) === 117) {
                      _cursor_458 = _cursor_458 + 1 | 0;
                      _accept_state_463 = 1;
                      _match_end_464 = _cursor_458;
                      _labelled_block_result = undefined;
                      break _L$2;
                    } else {
                      _labelled_block_result = undefined;
                      break _L$2;
                    }
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                }
              } else {
                if (_next_char_466 > 56319) {
                  if (_next_char_466 < 57344) {
                    _accept_state_463 = 0;
                    _match_end_464 = _cursor_458;
                    _labelled_block_result = undefined;
                    break _L$2;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            } else {
              _labelled_block_result = undefined;
              break _L$2;
            }
          }
          const _bind$3 = _accept_state_463;
          switch (_bind$3) {
            case 1: {
              const _p = _match_end_464 - _scanner_data_start_462 | 0;
              ctx.offset = _p;
              break;
            }
            case 0: {
              $panic("lexscan: cursor is inside a surrogate pair");
              break;
            }
            default: {
              const _p$2 = _start_459 - _scanner_data_start_462 | 0;
              ctx.offset = _p$2;
              ctx.offset = ctx.offset + 1 | 0;
              const _bind$4 = _M0MPC14json12ParseContext20reject__char_2einnerGuE(ctx, escape_start);
              if (_bind$4.$tag === 1) {
                const _ok = _bind$4;
                _ok._0;
              } else {
                return _bind$4;
              }
            }
          }
          const _bind$5 = _M0MPC14json12ParseContext16lex__hex__digits(ctx, 4);
          let second;
          if (_bind$5.$tag === 1) {
            const _ok = _bind$5;
            second = _ok._0;
          } else {
            return _bind$5;
          }
          return second >= 56320 && second <= 57343 ? new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(((first << 10) + second | 0) - 56613888 | 0) : _M0MPC14json12ParseContext19unpaired__surrogateGcE(ctx, escape_start);
        } else {
          break _L;
        }
      }
    }
    return _M0MPC14json12ParseContext20reject__char_2einnerGcE(ctx, escape_start);
  } else {
    return first >= 56320 && first <= 57343 ? _M0MPC14json12ParseContext19unpaired__surrogateGcE(ctx, escape_start) : new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(first);
  }
}
function _M0MPC14json12ParseContext11lex__escape(ctx) {
  const i = ctx.offset;
  if (i < ctx.end_offset) {
    const _bind = ctx.input;
    const escape = _bind.str.charCodeAt(_bind.start + i | 0);
    ctx.offset = i + 1 | 0;
    _L: {
      switch (escape) {
        case 98: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(8);
        }
        case 102: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(12);
        }
        case 110: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(10);
        }
        case 114: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(13);
        }
        case 116: {
          return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(9);
        }
        case 34: {
          break _L;
        }
        case 92: {
          break _L;
        }
        case 47: {
          break _L;
        }
        case 117: {
          return _M0MPC14json12ParseContext20lex__unicode__escape(ctx);
        }
        default: {
          ctx.offset = i;
          return _M0MPC14json12ParseContext12reject__charGcE(ctx, undefined);
        }
      }
    }
    return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE2Ok(escape);
  } else {
    return new _M0DTPC16result6ResultGcRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext17lex__string__slow(ctx, run_start) {
  const end = ctx.end_offset;
  const _p = end - run_start | 0;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(_p < 32 ? _p : 32);
  const _p$2 = ctx.input;
  const base = _p$2.start;
  const _p$3 = ctx.input;
  const input = _p$3.str;
  let _tmp = ctx.offset;
  let _tmp$2 = run_start;
  let _tmp$3 = 0;
  while (true) {
    const i = _tmp;
    const start = _tmp$2;
    if (i < end) {
      const unit = input.charCodeAt(base + i | 0);
      if (unit <= 92) {
        if (unit < 32) {
          ctx.offset = i + 1 | 0;
          const _bind = _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, -1);
          if (_bind.$tag === 1) {
            const _ok = _bind;
            _ok._0;
          } else {
            return _bind;
          }
        }
        if (unit === 34 || unit === 92) {
          if (start < i) {
            _M0IPB13StringBuilderPB6Logger11write__view(buf, new _M0TPC16string10StringView(input, base + start | 0, base + i | 0));
          }
          if (unit === 34) {
            ctx.offset = i + 1 | 0;
            break;
          }
          ctx.offset = i + 1 | 0;
          const _bind = _M0MPC14json12ParseContext11lex__escape(ctx);
          let _tmp$4;
          if (_bind.$tag === 1) {
            const _ok = _bind;
            _tmp$4 = _ok._0;
          } else {
            return _bind;
          }
          _M0IPB13StringBuilderPB6Logger11write__char(buf, _tmp$4);
          _tmp = ctx.offset;
          _tmp$2 = ctx.offset;
          _tmp$3 = ctx.offset + 32 | 0;
          continue;
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
    }
  }
  return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(buf.val);
}
function _M0MPC14json12ParseContext11lex__string(ctx) {
  const string_start = ctx.offset;
  const end = ctx.end_offset;
  let _tmp = string_start;
  while (true) {
    const i = _tmp;
    if (i < end) {
      const _bind = ctx.input;
      const c = _bind.str.charCodeAt(_bind.start + i | 0);
      if (c === 34) {
        ctx.offset = i + 1 | 0;
        const _p = ctx.input;
        const base = _p.start;
        const _p$2 = ctx.input;
        return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(_p$2.str.substring(base + string_start | 0, base + i | 0));
      } else {
        if (c === 92) {
          ctx.offset = i;
          const _bind$2 = _M0MPC14json12ParseContext17lex__string__slow(ctx, string_start);
          let _tmp$2;
          if (_bind$2.$tag === 1) {
            const _ok = _bind$2;
            _tmp$2 = _ok._0;
          } else {
            return _bind$2;
          }
          return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(_tmp$2);
        } else {
          if (c < 32) {
            ctx.offset = i + 1 | 0;
            const _bind$2 = _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, -1);
            if (_bind$2.$tag === 1) {
              const _ok = _bind$2;
              _ok._0;
            } else {
              return _bind$2;
            }
          }
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
}
function _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx) {
  if (ctx.offset < ctx.end_offset) {
    return _M0MPC14json12ParseContext21invalid__char_2einnerGORPC14json4JsonE(ctx, 0);
  } else {
    return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext16unexpected__charGsE(ctx) {
  if (ctx.offset < ctx.end_offset) {
    return _M0MPC14json12ParseContext21invalid__char_2einnerGsE(ctx, 0);
  } else {
    return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext16unexpected__charGuE(ctx) {
  if (ctx.offset < ctx.end_offset) {
    return _M0MPC14json12ParseContext21invalid__char_2einnerGuE(ctx, 0);
  } else {
    return new _M0DTPC16result6ResultGuRPC14json10ParseErrorE3Err(_M0DTPC15error5Error51moonbitlang_2fcore_2fjson_2eParseError_2eInvalidEof__);
  }
}
function _M0MPC14json12ParseContext17unexpected__tokenGORPC14json4JsonE(ctx) {
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
}
function _M0MPC14json12ParseContext17unexpected__tokenGsE(ctx) {
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  return _M0MPC14json12ParseContext16unexpected__charGsE(ctx);
}
function _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx) {
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  return _M0MPC14json12ParseContext16unexpected__charGuE(ctx);
}
function _M0MPC14json12ParseContext10lex__value(ctx) {
  const _scanner_data_280 = ctx.input;
  const _scanner_data_start_281 = _scanner_data_280.start;
  const _scan_cursor_315 = ctx.offset;
  if (_scan_cursor_315 >>> 0 > (_scanner_data_280.end - _scanner_data_280.start | 0) >>> 0) {
    $panic("lexscan: cursor is out of range");
  }
  let _cursor_277 = _scanner_data_start_281 + _scan_cursor_315 | 0;
  const _input_end_279 = _scanner_data_start_281 + (_scanner_data_280.end - _scanner_data_280.start | 0) | 0;
  const _start_278 = _cursor_277;
  let _accept_state_282 = -1;
  let _match_end_283 = -1;
  let _match_tag_saver_0_284 = -1;
  let _tag_0_297 = -1;
  let _labelled_block_result;
  _L: {
    let _labelled_block_result$2;
    _L$2: {
      let _labelled_block_result$3;
      _L$3: {
        let _labelled_block_result$4;
        _L$4: {
          let _labelled_block_result$5;
          _L$5: {
            let _labelled_block_result$6;
            _L$6: {
              let _labelled_block_result$7;
              _L$7: {
                let _labelled_block_result$8;
                _L$8: {
                  let _labelled_block_result$9;
                  _L$9: {
                    let _labelled_block_result$10;
                    _L$10: {
                      let _labelled_block_result$11;
                      _L$11: {
                        let _labelled_block_result$12;
                        _L$12: {
                          _tag_0_297 = _cursor_277;
                          if (_cursor_277 < _input_end_279) {
                            let _labelled_block_result$13;
                            _L$13: {
                              const _next_char_301 = _scanner_data_280.str.charCodeAt(_cursor_277);
                              _cursor_277 = _cursor_277 + 1 | 0;
                              if (_next_char_301 < 58) {
                                if (_next_char_301 < 33) {
                                  if (_next_char_301 < 13) {
                                    if (_next_char_301 >= 9 && _next_char_301 <= 10) {
                                      _labelled_block_result$13 = undefined;
                                      break _L$13;
                                    } else {
                                      _labelled_block_result = undefined;
                                      break _L;
                                    }
                                  } else {
                                    if (_next_char_301 > 13) {
                                      if (_next_char_301 < 32) {
                                        _labelled_block_result = undefined;
                                        break _L;
                                      } else {
                                        _labelled_block_result$13 = undefined;
                                        break _L$13;
                                      }
                                    } else {
                                      _labelled_block_result$13 = undefined;
                                      break _L$13;
                                    }
                                  }
                                } else {
                                  if (_next_char_301 > 33) {
                                    if (_next_char_301 < 46) {
                                      if (_next_char_301 < 35) {
                                        _labelled_block_result$10 = undefined;
                                        break _L$10;
                                      } else {
                                        if (_next_char_301 > 44) {
                                          _labelled_block_result$12 = undefined;
                                          break _L$12;
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      }
                                    } else {
                                      if (_next_char_301 > 47) {
                                        if (_next_char_301 < 49) {
                                          _labelled_block_result$9 = undefined;
                                          break _L$9;
                                        } else {
                                          _labelled_block_result$11 = undefined;
                                          break _L$11;
                                        }
                                      } else {
                                        _labelled_block_result = undefined;
                                        break _L;
                                      }
                                    }
                                  } else {
                                    _labelled_block_result = undefined;
                                    break _L;
                                  }
                                }
                              } else {
                                if (_next_char_301 > 90) {
                                  if (_next_char_301 < 116) {
                                    if (_next_char_301 < 103) {
                                      if (_next_char_301 < 92) {
                                        _labelled_block_result$3 = undefined;
                                        break _L$3;
                                      } else {
                                        if (_next_char_301 > 101) {
                                          _labelled_block_result$2 = undefined;
                                          break _L$2;
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      }
                                    } else {
                                      if (_next_char_301 > 109) {
                                        if (_next_char_301 < 111) {
                                          _labelled_block_result$4 = undefined;
                                          break _L$4;
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      } else {
                                        _labelled_block_result = undefined;
                                        break _L;
                                      }
                                    }
                                  } else {
                                    if (_next_char_301 > 116) {
                                      if (_next_char_301 < 124) {
                                        if (_next_char_301 < 123) {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        } else {
                                          _labelled_block_result$3 = undefined;
                                          break _L$3;
                                        }
                                      } else {
                                        if (_next_char_301 > 56319) {
                                          if (_next_char_301 < 57344) {
                                            _accept_state_282 = 0;
                                            _match_end_283 = _cursor_277;
                                            _labelled_block_result = undefined;
                                            break _L;
                                          } else {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          }
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      }
                                    } else {
                                      _labelled_block_result$7 = undefined;
                                      break _L$7;
                                    }
                                  }
                                } else {
                                  _labelled_block_result = undefined;
                                  break _L;
                                }
                              }
                            }
                            while (true) {
                              _tag_0_297 = _cursor_277;
                              if (_cursor_277 < _input_end_279) {
                                let _labelled_block_result$14;
                                _L$14: {
                                  const _next_char_299 = _scanner_data_280.str.charCodeAt(_cursor_277);
                                  _cursor_277 = _cursor_277 + 1 | 0;
                                  if (_next_char_299 < 49) {
                                    if (_next_char_299 < 33) {
                                      if (_next_char_299 < 13) {
                                        if (_next_char_299 >= 9 && _next_char_299 <= 10) {
                                          _labelled_block_result$14 = undefined;
                                          break _L$14;
                                        } else {
                                          _labelled_block_result = undefined;
                                          break _L;
                                        }
                                      } else {
                                        if (_next_char_299 > 13) {
                                          if (_next_char_299 < 32) {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          } else {
                                            _labelled_block_result$14 = undefined;
                                            break _L$14;
                                          }
                                        } else {
                                          _labelled_block_result$14 = undefined;
                                          break _L$14;
                                        }
                                      }
                                    } else {
                                      if (_next_char_299 > 33) {
                                        if (_next_char_299 < 45) {
                                          if (_next_char_299 < 35) {
                                            _labelled_block_result$10 = undefined;
                                            break _L$10;
                                          } else {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          }
                                        } else {
                                          if (_next_char_299 > 45) {
                                            if (_next_char_299 < 48) {
                                              _labelled_block_result = undefined;
                                              break _L;
                                            } else {
                                              _labelled_block_result$9 = undefined;
                                              break _L$9;
                                            }
                                          } else {
                                            _labelled_block_result$12 = undefined;
                                            break _L$12;
                                          }
                                        }
                                      } else {
                                        _labelled_block_result = undefined;
                                        break _L;
                                      }
                                    }
                                  } else {
                                    if (_next_char_299 > 57) {
                                      if (_next_char_299 < 110) {
                                        if (_next_char_299 < 92) {
                                          if (_next_char_299 < 91) {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          } else {
                                            _labelled_block_result$3 = undefined;
                                            break _L$3;
                                          }
                                        } else {
                                          if (_next_char_299 > 101) {
                                            if (_next_char_299 < 103) {
                                              _labelled_block_result$2 = undefined;
                                              break _L$2;
                                            } else {
                                              _labelled_block_result = undefined;
                                              break _L;
                                            }
                                          } else {
                                            _labelled_block_result = undefined;
                                            break _L;
                                          }
                                        }
                                      } else {
                                        if (_next_char_299 > 110) {
                                          if (_next_char_299 < 117) {
                                            if (_next_char_299 < 116) {
                                              _labelled_block_result = undefined;
                                              break _L;
                                            } else {
                                              _labelled_block_result$7 = undefined;
                                              break _L$7;
                                            }
                                          } else {
                                            if (_next_char_299 > 122) {
                                              if (_next_char_299 < 124) {
                                                _labelled_block_result$3 = undefined;
                                                break _L$3;
                                              } else {
                                                _labelled_block_result = undefined;
                                                break _L;
                                              }
                                            } else {
                                              _labelled_block_result = undefined;
                                              break _L;
                                            }
                                          }
                                        } else {
                                          _labelled_block_result$4 = undefined;
                                          break _L$4;
                                        }
                                      }
                                    } else {
                                      _labelled_block_result$11 = undefined;
                                      break _L$11;
                                    }
                                  }
                                }
                                continue;
                              } else {
                                _labelled_block_result = undefined;
                                break _L;
                              }
                            }
                          } else {
                            _labelled_block_result = undefined;
                            break _L;
                          }
                        }
                        _accept_state_282 = 1;
                        _match_end_283 = _cursor_277;
                        if (_cursor_277 < _input_end_279) {
                          const _next_char_303 = _scanner_data_280.str.charCodeAt(_cursor_277);
                          _cursor_277 = _cursor_277 + 1 | 0;
                          if (_next_char_303 < 49) {
                            if (_next_char_303 < 48) {
                              _labelled_block_result = undefined;
                              break _L;
                            } else {
                              _labelled_block_result$9 = undefined;
                              break _L$9;
                            }
                          } else {
                            if (_next_char_303 > 57) {
                              _labelled_block_result = undefined;
                              break _L;
                            } else {
                              _labelled_block_result$11 = undefined;
                              break _L$11;
                            }
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L;
                        }
                      }
                      while (true) {
                        _match_tag_saver_0_284 = _tag_0_297;
                        _accept_state_282 = 2;
                        _match_end_283 = _cursor_277;
                        if (_cursor_277 < _input_end_279) {
                          const _next_char_305 = _scanner_data_280.str.charCodeAt(_cursor_277);
                          _cursor_277 = _cursor_277 + 1 | 0;
                          if (_next_char_305 < 58) {
                            if (_next_char_305 < 47) {
                              if (_next_char_305 < 46) {
                                _labelled_block_result = undefined;
                                break _L;
                              } else {
                                _labelled_block_result$8 = undefined;
                                break _L$8;
                              }
                            } else {
                              if (_next_char_305 > 47) {
                                continue;
                              } else {
                                _labelled_block_result = undefined;
                                break _L;
                              }
                            }
                          } else {
                            if (_next_char_305 > 68) {
                              if (_next_char_305 < 101) {
                                if (_next_char_305 < 70) {
                                  _labelled_block_result$6 = undefined;
                                  break _L$6;
                                } else {
                                  _labelled_block_result = undefined;
                                  break _L;
                                }
                              } else {
                                if (_next_char_305 > 101) {
                                  _labelled_block_result = undefined;
                                  break _L;
                                } else {
                                  _labelled_block_result$6 = undefined;
                                  break _L$6;
                                }
                              }
                            } else {
                              _labelled_block_result = undefined;
                              break _L;
                            }
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L;
                        }
                      }
                    }
                    _accept_state_282 = 3;
                    _match_end_283 = _cursor_277;
                    _labelled_block_result = undefined;
                    break _L;
                  }
                  _match_tag_saver_0_284 = _tag_0_297;
                  _accept_state_282 = 2;
                  _match_end_283 = _cursor_277;
                  if (_cursor_277 < _input_end_279) {
                    const _next_char_306 = _scanner_data_280.str.charCodeAt(_cursor_277);
                    _cursor_277 = _cursor_277 + 1 | 0;
                    if (_next_char_306 < 69) {
                      if (_next_char_306 === 46) {
                        _labelled_block_result$8 = undefined;
                        break _L$8;
                      } else {
                        _labelled_block_result = undefined;
                        break _L;
                      }
                    } else {
                      if (_next_char_306 > 69) {
                        if (_next_char_306 === 101) {
                          _labelled_block_result$6 = undefined;
                          break _L$6;
                        } else {
                          _labelled_block_result = undefined;
                          break _L;
                        }
                      } else {
                        _labelled_block_result$6 = undefined;
                        break _L$6;
                      }
                    }
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                }
                _accept_state_282 = 4;
                _match_end_283 = _cursor_277;
                if (_cursor_277 < _input_end_279) {
                  const _next_char_309 = _scanner_data_280.str.charCodeAt(_cursor_277);
                  _cursor_277 = _cursor_277 + 1 | 0;
                  if (_next_char_309 >= 48 && _next_char_309 <= 57) {
                    while (true) {
                      _match_tag_saver_0_284 = _tag_0_297;
                      _accept_state_282 = 2;
                      _match_end_283 = _cursor_277;
                      if (_cursor_277 < _input_end_279) {
                        const _next_char_308 = _scanner_data_280.str.charCodeAt(_cursor_277);
                        _cursor_277 = _cursor_277 + 1 | 0;
                        if (_next_char_308 < 69) {
                          if (_next_char_308 >= 48 && _next_char_308 <= 57) {
                            continue;
                          } else {
                            _labelled_block_result = undefined;
                            break _L;
                          }
                        } else {
                          if (_next_char_308 > 69) {
                            if (_next_char_308 === 101) {
                              _labelled_block_result$6 = undefined;
                              break _L$6;
                            } else {
                              _labelled_block_result = undefined;
                              break _L;
                            }
                          } else {
                            _labelled_block_result$6 = undefined;
                            break _L$6;
                          }
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L;
                      }
                    }
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              }
              _accept_state_282 = 5;
              _match_end_283 = _cursor_277;
              if (_cursor_277 < _input_end_279) {
                if (_scanner_data_280.str.charCodeAt(_cursor_277) === 114) {
                  _cursor_277 = _cursor_277 + 1 | 0;
                  _accept_state_282 = 5;
                  _match_end_283 = _cursor_277;
                  if (_cursor_277 < _input_end_279) {
                    if (_scanner_data_280.str.charCodeAt(_cursor_277) === 117) {
                      _cursor_277 = _cursor_277 + 1 | 0;
                      _accept_state_282 = 5;
                      _match_end_283 = _cursor_277;
                      if (_cursor_277 < _input_end_279) {
                        if (_scanner_data_280.str.charCodeAt(_cursor_277) === 101) {
                          _cursor_277 = _cursor_277 + 1 | 0;
                          _accept_state_282 = 6;
                          _match_end_283 = _cursor_277;
                          _labelled_block_result = undefined;
                          break _L;
                        } else {
                          _labelled_block_result = undefined;
                          break _L;
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L;
                      }
                    } else {
                      _labelled_block_result = undefined;
                      break _L;
                    }
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            }
            _accept_state_282 = 7;
            _match_end_283 = _cursor_277;
            if (_cursor_277 < _input_end_279) {
              let _labelled_block_result$7;
              _L$7: {
                const _next_char_311 = _scanner_data_280.str.charCodeAt(_cursor_277);
                _cursor_277 = _cursor_277 + 1 | 0;
                if (_next_char_311 < 45) {
                  if (_next_char_311 === 43) {
                    _labelled_block_result$7 = undefined;
                    break _L$7;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  if (_next_char_311 > 45) {
                    if (_next_char_311 >= 48 && _next_char_311 <= 57) {
                      _labelled_block_result$5 = undefined;
                      break _L$5;
                    } else {
                      _labelled_block_result = undefined;
                      break _L;
                    }
                  } else {
                    _labelled_block_result$7 = undefined;
                    break _L$7;
                  }
                }
              }
              _accept_state_282 = 7;
              _match_end_283 = _cursor_277;
              if (_cursor_277 < _input_end_279) {
                const _next_char_310 = _scanner_data_280.str.charCodeAt(_cursor_277);
                _cursor_277 = _cursor_277 + 1 | 0;
                if (_next_char_310 >= 48 && _next_char_310 <= 57) {
                  _labelled_block_result$5 = undefined;
                  break _L$5;
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            } else {
              _labelled_block_result = undefined;
              break _L;
            }
          }
          while (true) {
            _match_tag_saver_0_284 = _tag_0_297;
            _accept_state_282 = 2;
            _match_end_283 = _cursor_277;
            if (_cursor_277 < _input_end_279) {
              const _next_char_314 = _scanner_data_280.str.charCodeAt(_cursor_277);
              _cursor_277 = _cursor_277 + 1 | 0;
              if (_next_char_314 >= 48 && _next_char_314 <= 57) {
                continue;
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            } else {
              _labelled_block_result = undefined;
              break _L;
            }
          }
        }
        _accept_state_282 = 5;
        _match_end_283 = _cursor_277;
        if (_cursor_277 < _input_end_279) {
          if (_scanner_data_280.str.charCodeAt(_cursor_277) === 117) {
            _cursor_277 = _cursor_277 + 1 | 0;
            _accept_state_282 = 5;
            _match_end_283 = _cursor_277;
            if (_cursor_277 < _input_end_279) {
              if (_scanner_data_280.str.charCodeAt(_cursor_277) === 108) {
                _cursor_277 = _cursor_277 + 1 | 0;
                _accept_state_282 = 5;
                _match_end_283 = _cursor_277;
                if (_cursor_277 < _input_end_279) {
                  if (_scanner_data_280.str.charCodeAt(_cursor_277) === 108) {
                    _cursor_277 = _cursor_277 + 1 | 0;
                    _accept_state_282 = 8;
                    _match_end_283 = _cursor_277;
                    _labelled_block_result = undefined;
                    break _L;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            } else {
              _labelled_block_result = undefined;
              break _L;
            }
          } else {
            _labelled_block_result = undefined;
            break _L;
          }
        } else {
          _labelled_block_result = undefined;
          break _L;
        }
      }
      _accept_state_282 = 9;
      _match_end_283 = _cursor_277;
      _labelled_block_result = undefined;
      break _L;
    }
    _accept_state_282 = 5;
    _match_end_283 = _cursor_277;
    if (_cursor_277 < _input_end_279) {
      if (_scanner_data_280.str.charCodeAt(_cursor_277) === 97) {
        _cursor_277 = _cursor_277 + 1 | 0;
        _accept_state_282 = 5;
        _match_end_283 = _cursor_277;
        if (_cursor_277 < _input_end_279) {
          if (_scanner_data_280.str.charCodeAt(_cursor_277) === 108) {
            _cursor_277 = _cursor_277 + 1 | 0;
            _accept_state_282 = 5;
            _match_end_283 = _cursor_277;
            if (_cursor_277 < _input_end_279) {
              if (_scanner_data_280.str.charCodeAt(_cursor_277) === 115) {
                _cursor_277 = _cursor_277 + 1 | 0;
                _accept_state_282 = 5;
                _match_end_283 = _cursor_277;
                if (_cursor_277 < _input_end_279) {
                  if (_scanner_data_280.str.charCodeAt(_cursor_277) === 101) {
                    _cursor_277 = _cursor_277 + 1 | 0;
                    _accept_state_282 = 10;
                    _match_end_283 = _cursor_277;
                    _labelled_block_result = undefined;
                    break _L;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            } else {
              _labelled_block_result = undefined;
              break _L;
            }
          } else {
            _labelled_block_result = undefined;
            break _L;
          }
        } else {
          _labelled_block_result = undefined;
          break _L;
        }
      } else {
        _labelled_block_result = undefined;
        break _L;
      }
    } else {
      _labelled_block_result = undefined;
      break _L;
    }
  }
  const _bind = _accept_state_282;
  switch (_bind) {
    case 9: {
      const _p = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p;
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(undefined);
    }
    case 3: {
      const _p$2 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$2;
      const _bind$2 = _M0MPC14json12ParseContext11lex__string(ctx);
      let _p$3;
      if (_bind$2.$tag === 1) {
        const _ok = _bind$2;
        _p$3 = _ok._0;
      } else {
        return _bind$2;
      }
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(new _M0DTPC14json4Json6String(_p$3));
    }
    case 2: {
      const num_start = _match_tag_saver_0_284;
      const num_end = _match_end_283;
      const _p$4 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$4;
      const num_end$2 = ctx.offset;
      const _bind$3 = _M0MPC14json12ParseContext16lex__number__end(ctx, num_end$2 - (num_end - num_start | 0) | 0, num_end$2);
      const _n = _bind$3.value;
      const _repr = _bind$3.repr;
      const repr = _M0MPC16option6Option3mapGRPC16string10StringViewsE(_repr, (repr$2) => _M0MPC16string10StringView9to__owned(repr$2));
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(new _M0DTPC14json4Json6Number(_n, repr));
    }
    case 8: {
      const _p$5 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$5;
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(_M0FPC14json4null);
    }
    case 6: {
      const _p$6 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$6;
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(_M0DTPC14json4Json4True__);
    }
    case 10: {
      const _p$7 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$7;
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok(_M0DTPC14json4Json5False__);
    }
    case 1: {
      const _p$8 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$8;
      return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
    }
    case 4: {
      const _p$9 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$9;
      return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
    }
    case 7: {
      const _p$10 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$10;
      return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
    }
    case 5: {
      const _p$11 = _match_end_283 - _scanner_data_start_281 | 0;
      ctx.offset = _p$11;
      return _M0MPC14json12ParseContext16unexpected__charGORPC14json4JsonE(ctx);
    }
    case 0: {
      return new _M0DTPC16result6ResultGORPC14json4JsonRPC14json10ParseErrorE2Ok($panic("lexscan: cursor is inside a surrogate pair"));
    }
    default: {
      const _p$12 = _start_278 - _scanner_data_start_281 | 0;
      ctx.offset = _p$12;
      return _M0MPC14json12ParseContext17unexpected__tokenGORPC14json4JsonE(ctx);
    }
  }
}
function _M0MPC14json12ParseContext12make_2einner(input, reject_duplicate_keys, preserve_number_repr) {
  return new _M0TPC14json12ParseContext(0, input, input.end - input.start | 0, reject_duplicate_keys, preserve_number_repr);
}
function _M0MPC14json12ParseContext26lex__empty__container__end(ctx, close) {
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  let _tmp;
  if (ctx.offset < ctx.end_offset) {
    const _bind = ctx.input;
    _tmp = _bind.str.charCodeAt(_bind.start + ctx.offset | 0) === close;
  } else {
    _tmp = false;
  }
  if (_tmp) {
    ctx.offset = ctx.offset + 1 | 0;
    return true;
  } else {
    return false;
  }
}
function _M0MPC14json12ParseContext19lex__property__name(ctx, map) {
  const _scanner_data_640 = ctx.input;
  const _scanner_data_start_641 = _scanner_data_640.start;
  const _scan_cursor_651 = ctx.offset;
  if (_scan_cursor_651 >>> 0 > (_scanner_data_640.end - _scanner_data_640.start | 0) >>> 0) {
    $panic("lexscan: cursor is out of range");
  }
  let _cursor_637 = _scanner_data_start_641 + _scan_cursor_651 | 0;
  const _input_end_639 = _scanner_data_start_641 + (_scanner_data_640.end - _scanner_data_640.start | 0) | 0;
  const _start_638 = _cursor_637;
  let _accept_state_642 = -1;
  let _match_end_643 = -1;
  let _labelled_block_result;
  _L: {
    let _labelled_block_result$2;
    _L$2: {
      if (_cursor_637 < _input_end_639) {
        let _labelled_block_result$3;
        _L$3: {
          const _next_char_649 = _scanner_data_640.str.charCodeAt(_cursor_637);
          _cursor_637 = _cursor_637 + 1 | 0;
          if (_next_char_649 < 32) {
            if (_next_char_649 < 11) {
              if (_next_char_649 < 9) {
                _labelled_block_result = undefined;
                break _L;
              } else {
                _labelled_block_result$3 = undefined;
                break _L$3;
              }
            } else {
              if (_next_char_649 > 12) {
                if (_next_char_649 < 14) {
                  _labelled_block_result$3 = undefined;
                  break _L$3;
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              } else {
                _labelled_block_result = undefined;
                break _L;
              }
            }
          } else {
            if (_next_char_649 > 32) {
              if (_next_char_649 < 35) {
                if (_next_char_649 < 34) {
                  _labelled_block_result = undefined;
                  break _L;
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                }
              } else {
                if (_next_char_649 > 56319) {
                  if (_next_char_649 < 57344) {
                    _accept_state_642 = 0;
                    _match_end_643 = _cursor_637;
                    _labelled_block_result = undefined;
                    break _L;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              }
            } else {
              _labelled_block_result$3 = undefined;
              break _L$3;
            }
          }
        }
        while (true) {
          if (_cursor_637 < _input_end_639) {
            let _labelled_block_result$4;
            _L$4: {
              const _next_char_647 = _scanner_data_640.str.charCodeAt(_cursor_637);
              _cursor_637 = _cursor_637 + 1 | 0;
              if (_next_char_647 < 14) {
                if (_next_char_647 < 11) {
                  if (_next_char_647 < 9) {
                    _labelled_block_result = undefined;
                    break _L;
                  } else {
                    _labelled_block_result$4 = undefined;
                    break _L$4;
                  }
                } else {
                  if (_next_char_647 > 12) {
                    _labelled_block_result$4 = undefined;
                    break _L$4;
                  } else {
                    _labelled_block_result = undefined;
                    break _L;
                  }
                }
              } else {
                if (_next_char_647 > 31) {
                  if (_next_char_647 < 34) {
                    if (_next_char_647 < 33) {
                      _labelled_block_result$4 = undefined;
                      break _L$4;
                    } else {
                      _labelled_block_result = undefined;
                      break _L;
                    }
                  } else {
                    if (_next_char_647 > 34) {
                      _labelled_block_result = undefined;
                      break _L;
                    } else {
                      _labelled_block_result$2 = undefined;
                      break _L$2;
                    }
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L;
                }
              }
            }
            continue;
          } else {
            _labelled_block_result = undefined;
            break _L;
          }
        }
      } else {
        _labelled_block_result = undefined;
        break _L;
      }
    }
    _accept_state_642 = 1;
    _match_end_643 = _cursor_637;
    _labelled_block_result = undefined;
    break _L;
  }
  const _bind = _accept_state_642;
  switch (_bind) {
    case 1: {
      const _p = _match_end_643 - _scanner_data_start_641 | 0;
      ctx.offset = _p;
      break;
    }
    case 0: {
      $panic("lexscan: cursor is inside a surrogate pair");
      break;
    }
    default: {
      const _p$2 = _start_638 - _scanner_data_start_641 | 0;
      ctx.offset = _p$2;
      const _bind$2 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
      if (_bind$2.$tag === 1) {
        const _ok = _bind$2;
        _ok._0;
      } else {
        return _bind$2;
      }
    }
  }
  const offset = ctx.offset - 1 | 0;
  const _bind$3 = _M0MPC14json12ParseContext11lex__string(ctx);
  let name;
  if (_bind$3.$tag === 1) {
    const _ok = _bind$3;
    name = _ok._0;
  } else {
    return _bind$3;
  }
  if (ctx.reject_duplicate_keys && _M0MPB3Map8containsGsRPC14json4JsonE(map, name)) {
    return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE3Err(new _M0DTPC15error5Error53moonbitlang_2fcore_2fjson_2eParseError_2eDuplicateKey(_M0FPC14json20offset__to__position(ctx.input, offset), name));
  }
  const _scanner_data_674 = ctx.input;
  const _scanner_data_start_675 = _scanner_data_674.start;
  const _scan_cursor_685 = ctx.offset;
  if (_scan_cursor_685 >>> 0 > (_scanner_data_674.end - _scanner_data_674.start | 0) >>> 0) {
    $panic("lexscan: cursor is out of range");
  }
  let _cursor_671 = _scanner_data_start_675 + _scan_cursor_685 | 0;
  const _input_end_673 = _scanner_data_start_675 + (_scanner_data_674.end - _scanner_data_674.start | 0) | 0;
  const _start_672 = _cursor_671;
  let _accept_state_676 = -1;
  let _match_end_677 = -1;
  let _labelled_block_result$2;
  _L$2: {
    let _labelled_block_result$3;
    _L$3: {
      if (_cursor_671 < _input_end_673) {
        let _labelled_block_result$4;
        _L$4: {
          const _next_char_683 = _scanner_data_674.str.charCodeAt(_cursor_671);
          _cursor_671 = _cursor_671 + 1 | 0;
          if (_next_char_683 < 32) {
            if (_next_char_683 < 11) {
              if (_next_char_683 < 9) {
                _labelled_block_result$2 = undefined;
                break _L$2;
              } else {
                _labelled_block_result$4 = undefined;
                break _L$4;
              }
            } else {
              if (_next_char_683 > 12) {
                if (_next_char_683 < 14) {
                  _labelled_block_result$4 = undefined;
                  break _L$4;
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                }
              } else {
                _labelled_block_result$2 = undefined;
                break _L$2;
              }
            }
          } else {
            if (_next_char_683 > 32) {
              if (_next_char_683 < 59) {
                if (_next_char_683 < 58) {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                } else {
                  _labelled_block_result$3 = undefined;
                  break _L$3;
                }
              } else {
                if (_next_char_683 > 56319) {
                  if (_next_char_683 < 57344) {
                    _accept_state_676 = 0;
                    _match_end_677 = _cursor_671;
                    _labelled_block_result$2 = undefined;
                    break _L$2;
                  } else {
                    _labelled_block_result$2 = undefined;
                    break _L$2;
                  }
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                }
              }
            } else {
              _labelled_block_result$4 = undefined;
              break _L$4;
            }
          }
        }
        while (true) {
          if (_cursor_671 < _input_end_673) {
            let _labelled_block_result$5;
            _L$5: {
              const _next_char_681 = _scanner_data_674.str.charCodeAt(_cursor_671);
              _cursor_671 = _cursor_671 + 1 | 0;
              if (_next_char_681 < 14) {
                if (_next_char_681 < 11) {
                  if (_next_char_681 < 9) {
                    _labelled_block_result$2 = undefined;
                    break _L$2;
                  } else {
                    _labelled_block_result$5 = undefined;
                    break _L$5;
                  }
                } else {
                  if (_next_char_681 > 12) {
                    _labelled_block_result$5 = undefined;
                    break _L$5;
                  } else {
                    _labelled_block_result$2 = undefined;
                    break _L$2;
                  }
                }
              } else {
                if (_next_char_681 > 31) {
                  if (_next_char_681 < 58) {
                    if (_next_char_681 < 33) {
                      _labelled_block_result$5 = undefined;
                      break _L$5;
                    } else {
                      _labelled_block_result$2 = undefined;
                      break _L$2;
                    }
                  } else {
                    if (_next_char_681 > 58) {
                      _labelled_block_result$2 = undefined;
                      break _L$2;
                    } else {
                      _labelled_block_result$3 = undefined;
                      break _L$3;
                    }
                  }
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$2;
                }
              }
            }
            continue;
          } else {
            _labelled_block_result$2 = undefined;
            break _L$2;
          }
        }
      } else {
        _labelled_block_result$2 = undefined;
        break _L$2;
      }
    }
    _accept_state_676 = 1;
    _match_end_677 = _cursor_671;
    _labelled_block_result$2 = undefined;
    break _L$2;
  }
  const _bind$4 = _accept_state_676;
  switch (_bind$4) {
    case 1: {
      const _p$3 = _match_end_677 - _scanner_data_start_675 | 0;
      ctx.offset = _p$3;
      return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok(name);
    }
    case 0: {
      return new _M0DTPC16result6ResultGsRPC14json10ParseErrorE2Ok($panic("lexscan: cursor is inside a surrogate pair"));
    }
    default: {
      const _p$4 = _start_672 - _scanner_data_start_675 | 0;
      ctx.offset = _p$4;
      return _M0MPC14json12ParseContext17unexpected__tokenGsE(ctx);
    }
  }
}
function _M0MPC14json12ParseContext18stack__safe__parse(ctx, stack) {
  let _tmp;
  let _tmp$2 = stack;
  _L: while (true) {
    const stack$2 = _tmp$2;
    const _bind = _M0MPC14json12ParseContext10lex__value(ctx);
    let _bind$2;
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _bind$2 = _ok._0;
    } else {
      return _bind;
    }
    let value;
    if (_bind$2 === undefined) {
      const _bind$3 = ctx.input;
      if (_bind$3.str.charCodeAt(_bind$3.start + (ctx.offset - 1 | 0) | 0) === 123) {
        const _bind$4 = [];
        const map = _M0MPB3Map3MapGsRPC14json4JsonE(new _M0TPB9ArrayViewGUsRPC14json4JsonEE(_bind$4, 0, 0), undefined);
        if (_M0MPC14json12ParseContext26lex__empty__container__end(ctx, 125)) {
          value = new _M0DTPC14json4Json6Object(map);
        } else {
          const _bind$5 = _M0MPC14json12ParseContext19lex__property__name(ctx, map);
          let last_key;
          if (_bind$5.$tag === 1) {
            const _ok = _bind$5;
            last_key = _ok._0;
          } else {
            return _bind$5;
          }
          _tmp$2 = new _M0DTPC14json11ParserStack12InsideObject(map, last_key, stack$2);
          continue;
        }
      } else {
        const vec = new _M0TPB5ArrayGRPC14json4JsonE([], 0);
        if (_M0MPC14json12ParseContext26lex__empty__container__end(ctx, 93)) {
          value = new _M0DTPC14json4Json5Array(vec);
        } else {
          _tmp$2 = new _M0DTPC14json11ParserStack11InsideArray(vec, stack$2);
          continue;
        }
      }
    } else {
      const _Some = _bind$2;
      value = _Some;
    }
    let _tmp$3 = value;
    let _tmp$4 = stack$2;
    _L$2: while (true) {
      const value$2 = _tmp$3;
      const stack$3 = _tmp$4;
      switch (stack$3.$tag) {
        case 0: {
          _tmp = value$2;
          break _L;
        }
        case 1: {
          const _InsideArray = stack$3;
          const _vec = _InsideArray._0;
          const _next = _InsideArray._1;
          _M0MPC15array5Array4pushGUiiEE(_vec, value$2);
          const _scanner_data_524 = ctx.input;
          const _scanner_data_start_525 = _scanner_data_524.start;
          const _scan_cursor_536 = ctx.offset;
          if (_scan_cursor_536 >>> 0 > (_scanner_data_524.end - _scanner_data_524.start | 0) >>> 0) {
            $panic("lexscan: cursor is out of range");
          }
          let _cursor_521 = _scanner_data_start_525 + _scan_cursor_536 | 0;
          const _input_end_523 = _scanner_data_start_525 + (_scanner_data_524.end - _scanner_data_524.start | 0) | 0;
          const _start_522 = _cursor_521;
          let _accept_state_526 = -1;
          let _match_end_527 = -1;
          let _labelled_block_result;
          _L$3: {
            let _labelled_block_result$2;
            _L$4: {
              let _labelled_block_result$3;
              _L$5: {
                if (_cursor_521 < _input_end_523) {
                  let _labelled_block_result$4;
                  _L$6: {
                    const _next_char_534 = _scanner_data_524.str.charCodeAt(_cursor_521);
                    _cursor_521 = _cursor_521 + 1 | 0;
                    if (_next_char_534 < 33) {
                      if (_next_char_534 < 13) {
                        if (_next_char_534 >= 9 && _next_char_534 <= 10) {
                          _labelled_block_result$4 = undefined;
                          break _L$6;
                        } else {
                          _labelled_block_result = undefined;
                          break _L$3;
                        }
                      } else {
                        if (_next_char_534 > 13) {
                          if (_next_char_534 < 32) {
                            _labelled_block_result = undefined;
                            break _L$3;
                          } else {
                            _labelled_block_result$4 = undefined;
                            break _L$6;
                          }
                        } else {
                          _labelled_block_result$4 = undefined;
                          break _L$6;
                        }
                      }
                    } else {
                      if (_next_char_534 > 43) {
                        if (_next_char_534 < 94) {
                          if (_next_char_534 < 45) {
                            _labelled_block_result$2 = undefined;
                            break _L$4;
                          } else {
                            if (_next_char_534 > 92) {
                              _labelled_block_result$3 = undefined;
                              break _L$5;
                            } else {
                              _labelled_block_result = undefined;
                              break _L$3;
                            }
                          }
                        } else {
                          if (_next_char_534 > 56319) {
                            if (_next_char_534 < 57344) {
                              _accept_state_526 = 0;
                              _match_end_527 = _cursor_521;
                              _labelled_block_result = undefined;
                              break _L$3;
                            } else {
                              _labelled_block_result = undefined;
                              break _L$3;
                            }
                          } else {
                            _labelled_block_result = undefined;
                            break _L$3;
                          }
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L$3;
                      }
                    }
                  }
                  while (true) {
                    if (_cursor_521 < _input_end_523) {
                      let _labelled_block_result$5;
                      _L$7: {
                        const _next_char_532 = _scanner_data_524.str.charCodeAt(_cursor_521);
                        _cursor_521 = _cursor_521 + 1 | 0;
                        if (_next_char_532 < 32) {
                          if (_next_char_532 < 11) {
                            if (_next_char_532 < 9) {
                              _labelled_block_result = undefined;
                              break _L$3;
                            } else {
                              _labelled_block_result$5 = undefined;
                              break _L$7;
                            }
                          } else {
                            if (_next_char_532 > 12) {
                              if (_next_char_532 < 14) {
                                _labelled_block_result$5 = undefined;
                                break _L$7;
                              } else {
                                _labelled_block_result = undefined;
                                break _L$3;
                              }
                            } else {
                              _labelled_block_result = undefined;
                              break _L$3;
                            }
                          }
                        } else {
                          if (_next_char_532 > 32) {
                            if (_next_char_532 < 45) {
                              if (_next_char_532 < 44) {
                                _labelled_block_result = undefined;
                                break _L$3;
                              } else {
                                _labelled_block_result$2 = undefined;
                                break _L$4;
                              }
                            } else {
                              if (_next_char_532 > 92) {
                                if (_next_char_532 < 94) {
                                  _labelled_block_result$3 = undefined;
                                  break _L$5;
                                } else {
                                  _labelled_block_result = undefined;
                                  break _L$3;
                                }
                              } else {
                                _labelled_block_result = undefined;
                                break _L$3;
                              }
                            }
                          } else {
                            _labelled_block_result$5 = undefined;
                            break _L$7;
                          }
                        }
                      }
                      continue;
                    } else {
                      _labelled_block_result = undefined;
                      break _L$3;
                    }
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$3;
                }
              }
              _accept_state_526 = 1;
              _match_end_527 = _cursor_521;
              _labelled_block_result = undefined;
              break _L$3;
            }
            _accept_state_526 = 2;
            _match_end_527 = _cursor_521;
            _labelled_block_result = undefined;
            break _L$3;
          }
          const _bind$3 = _accept_state_526;
          switch (_bind$3) {
            case 2: {
              const _p = _match_end_527 - _scanner_data_start_525 | 0;
              ctx.offset = _p;
              _tmp$2 = stack$3;
              continue _L;
            }
            case 1: {
              const _p$2 = _match_end_527 - _scanner_data_start_525 | 0;
              ctx.offset = _p$2;
              _tmp$3 = new _M0DTPC14json4Json5Array(_vec);
              _tmp$4 = _next;
              continue _L$2;
            }
            case 0: {
              $panic("lexscan: cursor is inside a surrogate pair");
              break;
            }
            default: {
              const _p$3 = _start_522 - _scanner_data_start_525 | 0;
              ctx.offset = _p$3;
              const _bind$4 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
              if (_bind$4.$tag === 1) {
                const _ok = _bind$4;
                _ok._0;
              } else {
                return _bind$4;
              }
            }
          }
          break;
        }
        default: {
          const _InsideObject = stack$3;
          const _map = _InsideObject._0;
          const _last_key = _InsideObject._1;
          const _next$2 = _InsideObject._2;
          _M0MPB3Map3setGsRPC14json4JsonE(_map, _last_key, value$2);
          const _scanner_data_562 = ctx.input;
          const _scanner_data_start_563 = _scanner_data_562.start;
          const _scan_cursor_574 = ctx.offset;
          if (_scan_cursor_574 >>> 0 > (_scanner_data_562.end - _scanner_data_562.start | 0) >>> 0) {
            $panic("lexscan: cursor is out of range");
          }
          let _cursor_559 = _scanner_data_start_563 + _scan_cursor_574 | 0;
          const _input_end_561 = _scanner_data_start_563 + (_scanner_data_562.end - _scanner_data_562.start | 0) | 0;
          const _start_560 = _cursor_559;
          let _accept_state_564 = -1;
          let _match_end_565 = -1;
          let _labelled_block_result$2;
          _L$4: {
            let _labelled_block_result$3;
            _L$5: {
              let _labelled_block_result$4;
              _L$6: {
                if (_cursor_559 < _input_end_561) {
                  let _labelled_block_result$5;
                  _L$7: {
                    const _next_char_572 = _scanner_data_562.str.charCodeAt(_cursor_559);
                    _cursor_559 = _cursor_559 + 1 | 0;
                    if (_next_char_572 < 33) {
                      if (_next_char_572 < 13) {
                        if (_next_char_572 >= 9 && _next_char_572 <= 10) {
                          _labelled_block_result$5 = undefined;
                          break _L$7;
                        } else {
                          _labelled_block_result$2 = undefined;
                          break _L$4;
                        }
                      } else {
                        if (_next_char_572 > 13) {
                          if (_next_char_572 < 32) {
                            _labelled_block_result$2 = undefined;
                            break _L$4;
                          } else {
                            _labelled_block_result$5 = undefined;
                            break _L$7;
                          }
                        } else {
                          _labelled_block_result$5 = undefined;
                          break _L$7;
                        }
                      }
                    } else {
                      if (_next_char_572 > 43) {
                        if (_next_char_572 < 126) {
                          if (_next_char_572 < 45) {
                            _labelled_block_result$3 = undefined;
                            break _L$5;
                          } else {
                            if (_next_char_572 > 124) {
                              _labelled_block_result$4 = undefined;
                              break _L$6;
                            } else {
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            }
                          }
                        } else {
                          if (_next_char_572 > 56319) {
                            if (_next_char_572 < 57344) {
                              _accept_state_564 = 0;
                              _match_end_565 = _cursor_559;
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            } else {
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            }
                          } else {
                            _labelled_block_result$2 = undefined;
                            break _L$4;
                          }
                        }
                      } else {
                        _labelled_block_result$2 = undefined;
                        break _L$4;
                      }
                    }
                  }
                  while (true) {
                    if (_cursor_559 < _input_end_561) {
                      let _labelled_block_result$6;
                      _L$8: {
                        const _next_char_570 = _scanner_data_562.str.charCodeAt(_cursor_559);
                        _cursor_559 = _cursor_559 + 1 | 0;
                        if (_next_char_570 < 32) {
                          if (_next_char_570 < 11) {
                            if (_next_char_570 < 9) {
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            } else {
                              _labelled_block_result$6 = undefined;
                              break _L$8;
                            }
                          } else {
                            if (_next_char_570 > 12) {
                              if (_next_char_570 < 14) {
                                _labelled_block_result$6 = undefined;
                                break _L$8;
                              } else {
                                _labelled_block_result$2 = undefined;
                                break _L$4;
                              }
                            } else {
                              _labelled_block_result$2 = undefined;
                              break _L$4;
                            }
                          }
                        } else {
                          if (_next_char_570 > 32) {
                            if (_next_char_570 < 45) {
                              if (_next_char_570 < 44) {
                                _labelled_block_result$2 = undefined;
                                break _L$4;
                              } else {
                                _labelled_block_result$3 = undefined;
                                break _L$5;
                              }
                            } else {
                              if (_next_char_570 > 124) {
                                if (_next_char_570 < 126) {
                                  _labelled_block_result$4 = undefined;
                                  break _L$6;
                                } else {
                                  _labelled_block_result$2 = undefined;
                                  break _L$4;
                                }
                              } else {
                                _labelled_block_result$2 = undefined;
                                break _L$4;
                              }
                            }
                          } else {
                            _labelled_block_result$6 = undefined;
                            break _L$8;
                          }
                        }
                      }
                      continue;
                    } else {
                      _labelled_block_result$2 = undefined;
                      break _L$4;
                    }
                  }
                } else {
                  _labelled_block_result$2 = undefined;
                  break _L$4;
                }
              }
              _accept_state_564 = 1;
              _match_end_565 = _cursor_559;
              _labelled_block_result$2 = undefined;
              break _L$4;
            }
            _accept_state_564 = 2;
            _match_end_565 = _cursor_559;
            _labelled_block_result$2 = undefined;
            break _L$4;
          }
          const _bind$5 = _accept_state_564;
          switch (_bind$5) {
            case 2: {
              const _p$4 = _match_end_565 - _scanner_data_start_563 | 0;
              ctx.offset = _p$4;
              const _bind$6 = _M0MPC14json12ParseContext19lex__property__name(ctx, _map);
              let _tmp$5;
              if (_bind$6.$tag === 1) {
                const _ok = _bind$6;
                _tmp$5 = _ok._0;
              } else {
                return _bind$6;
              }
              _InsideObject._1 = _tmp$5;
              _tmp$2 = stack$3;
              continue _L;
            }
            case 1: {
              const _p$5 = _match_end_565 - _scanner_data_start_563 | 0;
              ctx.offset = _p$5;
              _tmp$3 = new _M0DTPC14json4Json6Object(_map);
              _tmp$4 = _next$2;
              continue _L$2;
            }
            case 0: {
              $panic("lexscan: cursor is inside a surrogate pair");
              break;
            }
            default: {
              const _p$6 = _start_560 - _scanner_data_start_563 | 0;
              ctx.offset = _p$6;
              const _bind$7 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
              if (_bind$7.$tag === 1) {
                const _ok = _bind$7;
                _ok._0;
              } else {
                return _bind$7;
              }
            }
          }
        }
      }
      continue;
    }
    continue;
  }
  return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
}
function _M0MPC14json12ParseContext16parse__container(ctx, remaining_available_depth) {
  const _bind = ctx.input;
  if (_bind.str.charCodeAt(_bind.start + (ctx.offset - 1 | 0) | 0) === 123) {
    return _M0MPC14json12ParseContext13parse__object(ctx, remaining_available_depth);
  } else {
    return _M0MPC14json12ParseContext12parse__array(ctx, remaining_available_depth);
  }
}
function _M0MPC14json12ParseContext12parse__array(ctx, remaining_available_depth) {
  const vec = new _M0TPB5ArrayGRPC14json4JsonE([], 0);
  if (_M0MPC14json12ParseContext26lex__empty__container__end(ctx, 93)) {
    return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(new _M0DTPC14json4Json5Array(vec));
  }
  if (remaining_available_depth <= 0) {
    const _bind = _M0MPC14json12ParseContext18stack__safe__parse(ctx, new _M0DTPC14json11ParserStack11InsideArray(vec, _M0DTPC14json11ParserStack9Outermost__));
    let _tmp;
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _tmp = _ok._0;
    } else {
      return _bind;
    }
    return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
  }
  const child_remaining_available_depth = remaining_available_depth - 1 | 0;
  let _tmp;
  _L: while (true) {
    const _bind = _M0MPC14json12ParseContext10lex__value(ctx);
    let _bind$2;
    if (_bind.$tag === 1) {
      const _ok = _bind;
      _bind$2 = _ok._0;
    } else {
      return _bind;
    }
    let value;
    if (_bind$2 === undefined) {
      const _bind$3 = _M0MPC14json12ParseContext16parse__container(ctx, child_remaining_available_depth);
      if (_bind$3.$tag === 1) {
        const _ok = _bind$3;
        value = _ok._0;
      } else {
        return _bind$3;
      }
    } else {
      const _Some = _bind$2;
      value = _Some;
    }
    _M0MPC15array5Array4pushGUiiEE(vec, value);
    const _scanner_data_604 = ctx.input;
    const _scanner_data_start_605 = _scanner_data_604.start;
    const _scan_cursor_616 = ctx.offset;
    if (_scan_cursor_616 >>> 0 > (_scanner_data_604.end - _scanner_data_604.start | 0) >>> 0) {
      $panic("lexscan: cursor is out of range");
    }
    let _cursor_601 = _scanner_data_start_605 + _scan_cursor_616 | 0;
    const _input_end_603 = _scanner_data_start_605 + (_scanner_data_604.end - _scanner_data_604.start | 0) | 0;
    const _start_602 = _cursor_601;
    let _accept_state_606 = -1;
    let _match_end_607 = -1;
    let _labelled_block_result;
    _L$2: {
      let _labelled_block_result$2;
      _L$3: {
        let _labelled_block_result$3;
        _L$4: {
          if (_cursor_601 < _input_end_603) {
            let _labelled_block_result$4;
            _L$5: {
              const _next_char_614 = _scanner_data_604.str.charCodeAt(_cursor_601);
              _cursor_601 = _cursor_601 + 1 | 0;
              if (_next_char_614 < 33) {
                if (_next_char_614 < 13) {
                  if (_next_char_614 >= 9 && _next_char_614 <= 10) {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  if (_next_char_614 > 13) {
                    if (_next_char_614 < 32) {
                      _labelled_block_result = undefined;
                      break _L$2;
                    } else {
                      _labelled_block_result$4 = undefined;
                      break _L$5;
                    }
                  } else {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  }
                }
              } else {
                if (_next_char_614 > 43) {
                  if (_next_char_614 < 94) {
                    if (_next_char_614 < 45) {
                      _labelled_block_result$2 = undefined;
                      break _L$3;
                    } else {
                      if (_next_char_614 > 92) {
                        _labelled_block_result$3 = undefined;
                        break _L$4;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    }
                  } else {
                    if (_next_char_614 > 56319) {
                      if (_next_char_614 < 57344) {
                        _accept_state_606 = 0;
                        _match_end_607 = _cursor_601;
                        _labelled_block_result = undefined;
                        break _L$2;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    } else {
                      _labelled_block_result = undefined;
                      break _L$2;
                    }
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            while (true) {
              if (_cursor_601 < _input_end_603) {
                let _labelled_block_result$5;
                _L$6: {
                  const _next_char_612 = _scanner_data_604.str.charCodeAt(_cursor_601);
                  _cursor_601 = _cursor_601 + 1 | 0;
                  if (_next_char_612 < 32) {
                    if (_next_char_612 < 11) {
                      if (_next_char_612 < 9) {
                        _labelled_block_result = undefined;
                        break _L$2;
                      } else {
                        _labelled_block_result$5 = undefined;
                        break _L$6;
                      }
                    } else {
                      if (_next_char_612 > 12) {
                        if (_next_char_612 < 14) {
                          _labelled_block_result$5 = undefined;
                          break _L$6;
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    }
                  } else {
                    if (_next_char_612 > 32) {
                      if (_next_char_612 < 45) {
                        if (_next_char_612 < 44) {
                          _labelled_block_result = undefined;
                          break _L$2;
                        } else {
                          _labelled_block_result$2 = undefined;
                          break _L$3;
                        }
                      } else {
                        if (_next_char_612 > 92) {
                          if (_next_char_612 < 94) {
                            _labelled_block_result$3 = undefined;
                            break _L$4;
                          } else {
                            _labelled_block_result = undefined;
                            break _L$2;
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      }
                    } else {
                      _labelled_block_result$5 = undefined;
                      break _L$6;
                    }
                  }
                }
                continue;
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          } else {
            _labelled_block_result = undefined;
            break _L$2;
          }
        }
        _accept_state_606 = 1;
        _match_end_607 = _cursor_601;
        _labelled_block_result = undefined;
        break _L$2;
      }
      _accept_state_606 = 2;
      _match_end_607 = _cursor_601;
      _labelled_block_result = undefined;
      break _L$2;
    }
    const _bind$3 = _accept_state_606;
    switch (_bind$3) {
      case 2: {
        const _p = _match_end_607 - _scanner_data_start_605 | 0;
        ctx.offset = _p;
        continue _L;
      }
      case 1: {
        const _p$2 = _match_end_607 - _scanner_data_start_605 | 0;
        ctx.offset = _p$2;
        _tmp = new _M0DTPC14json4Json5Array(vec);
        break _L;
      }
      case 0: {
        $panic("lexscan: cursor is inside a surrogate pair");
        break;
      }
      default: {
        const _p$3 = _start_602 - _scanner_data_start_605 | 0;
        ctx.offset = _p$3;
        const _bind$4 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
        if (_bind$4.$tag === 1) {
          const _ok = _bind$4;
          _ok._0;
        } else {
          return _bind$4;
        }
      }
    }
    continue;
  }
  return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
}
function _M0MPC14json12ParseContext13parse__object(ctx, remaining_available_depth) {
  const _bind = [];
  const map = _M0MPB3Map3MapGsRPC14json4JsonE(new _M0TPB9ArrayViewGUsRPC14json4JsonEE(_bind, 0, 0), undefined);
  if (_M0MPC14json12ParseContext26lex__empty__container__end(ctx, 125)) {
    return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(new _M0DTPC14json4Json6Object(map));
  }
  if (remaining_available_depth <= 0) {
    const _bind$2 = _M0MPC14json12ParseContext19lex__property__name(ctx, map);
    let name;
    if (_bind$2.$tag === 1) {
      const _ok = _bind$2;
      name = _ok._0;
    } else {
      return _bind$2;
    }
    const _bind$3 = _M0MPC14json12ParseContext18stack__safe__parse(ctx, new _M0DTPC14json11ParserStack12InsideObject(map, name, _M0DTPC14json11ParserStack9Outermost__));
    let _tmp;
    if (_bind$3.$tag === 1) {
      const _ok = _bind$3;
      _tmp = _ok._0;
    } else {
      return _bind$3;
    }
    return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
  }
  const child_remaining_available_depth = remaining_available_depth - 1 | 0;
  let _tmp;
  _L: while (true) {
    const _bind$2 = _M0MPC14json12ParseContext19lex__property__name(ctx, map);
    let name;
    if (_bind$2.$tag === 1) {
      const _ok = _bind$2;
      name = _ok._0;
    } else {
      return _bind$2;
    }
    const _bind$3 = _M0MPC14json12ParseContext10lex__value(ctx);
    let _bind$4;
    if (_bind$3.$tag === 1) {
      const _ok = _bind$3;
      _bind$4 = _ok._0;
    } else {
      return _bind$3;
    }
    let _tmp$2;
    if (_bind$4 === undefined) {
      const _bind$5 = _M0MPC14json12ParseContext16parse__container(ctx, child_remaining_available_depth);
      if (_bind$5.$tag === 1) {
        const _ok = _bind$5;
        _tmp$2 = _ok._0;
      } else {
        return _bind$5;
      }
    } else {
      const _Some = _bind$4;
      _tmp$2 = _Some;
    }
    _M0MPB3Map3setGsRPC14json4JsonE(map, name, _tmp$2);
    const _scanner_data_713 = ctx.input;
    const _scanner_data_start_714 = _scanner_data_713.start;
    const _scan_cursor_725 = ctx.offset;
    if (_scan_cursor_725 >>> 0 > (_scanner_data_713.end - _scanner_data_713.start | 0) >>> 0) {
      $panic("lexscan: cursor is out of range");
    }
    let _cursor_710 = _scanner_data_start_714 + _scan_cursor_725 | 0;
    const _input_end_712 = _scanner_data_start_714 + (_scanner_data_713.end - _scanner_data_713.start | 0) | 0;
    const _start_711 = _cursor_710;
    let _accept_state_715 = -1;
    let _match_end_716 = -1;
    let _labelled_block_result;
    _L$2: {
      let _labelled_block_result$2;
      _L$3: {
        let _labelled_block_result$3;
        _L$4: {
          if (_cursor_710 < _input_end_712) {
            let _labelled_block_result$4;
            _L$5: {
              const _next_char_723 = _scanner_data_713.str.charCodeAt(_cursor_710);
              _cursor_710 = _cursor_710 + 1 | 0;
              if (_next_char_723 < 33) {
                if (_next_char_723 < 13) {
                  if (_next_char_723 >= 9 && _next_char_723 <= 10) {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  } else {
                    _labelled_block_result = undefined;
                    break _L$2;
                  }
                } else {
                  if (_next_char_723 > 13) {
                    if (_next_char_723 < 32) {
                      _labelled_block_result = undefined;
                      break _L$2;
                    } else {
                      _labelled_block_result$4 = undefined;
                      break _L$5;
                    }
                  } else {
                    _labelled_block_result$4 = undefined;
                    break _L$5;
                  }
                }
              } else {
                if (_next_char_723 > 43) {
                  if (_next_char_723 < 126) {
                    if (_next_char_723 < 45) {
                      _labelled_block_result$2 = undefined;
                      break _L$3;
                    } else {
                      if (_next_char_723 > 124) {
                        _labelled_block_result$3 = undefined;
                        break _L$4;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    }
                  } else {
                    if (_next_char_723 > 56319) {
                      if (_next_char_723 < 57344) {
                        _accept_state_715 = 0;
                        _match_end_716 = _cursor_710;
                        _labelled_block_result = undefined;
                        break _L$2;
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    } else {
                      _labelled_block_result = undefined;
                      break _L$2;
                    }
                  }
                } else {
                  _labelled_block_result = undefined;
                  break _L$2;
                }
              }
            }
            while (true) {
              if (_cursor_710 < _input_end_712) {
                let _labelled_block_result$5;
                _L$6: {
                  const _next_char_721 = _scanner_data_713.str.charCodeAt(_cursor_710);
                  _cursor_710 = _cursor_710 + 1 | 0;
                  if (_next_char_721 < 32) {
                    if (_next_char_721 < 11) {
                      if (_next_char_721 < 9) {
                        _labelled_block_result = undefined;
                        break _L$2;
                      } else {
                        _labelled_block_result$5 = undefined;
                        break _L$6;
                      }
                    } else {
                      if (_next_char_721 > 12) {
                        if (_next_char_721 < 14) {
                          _labelled_block_result$5 = undefined;
                          break _L$6;
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      } else {
                        _labelled_block_result = undefined;
                        break _L$2;
                      }
                    }
                  } else {
                    if (_next_char_721 > 32) {
                      if (_next_char_721 < 45) {
                        if (_next_char_721 < 44) {
                          _labelled_block_result = undefined;
                          break _L$2;
                        } else {
                          _labelled_block_result$2 = undefined;
                          break _L$3;
                        }
                      } else {
                        if (_next_char_721 > 124) {
                          if (_next_char_721 < 126) {
                            _labelled_block_result$3 = undefined;
                            break _L$4;
                          } else {
                            _labelled_block_result = undefined;
                            break _L$2;
                          }
                        } else {
                          _labelled_block_result = undefined;
                          break _L$2;
                        }
                      }
                    } else {
                      _labelled_block_result$5 = undefined;
                      break _L$6;
                    }
                  }
                }
                continue;
              } else {
                _labelled_block_result = undefined;
                break _L$2;
              }
            }
          } else {
            _labelled_block_result = undefined;
            break _L$2;
          }
        }
        _accept_state_715 = 1;
        _match_end_716 = _cursor_710;
        _labelled_block_result = undefined;
        break _L$2;
      }
      _accept_state_715 = 2;
      _match_end_716 = _cursor_710;
      _labelled_block_result = undefined;
      break _L$2;
    }
    const _bind$5 = _accept_state_715;
    switch (_bind$5) {
      case 2: {
        const _p = _match_end_716 - _scanner_data_start_714 | 0;
        ctx.offset = _p;
        continue _L;
      }
      case 1: {
        const _p$2 = _match_end_716 - _scanner_data_start_714 | 0;
        ctx.offset = _p$2;
        _tmp = new _M0DTPC14json4Json6Object(map);
        break _L;
      }
      case 0: {
        $panic("lexscan: cursor is inside a surrogate pair");
        break;
      }
      default: {
        const _p$3 = _start_711 - _scanner_data_start_714 | 0;
        ctx.offset = _p$3;
        const _bind$6 = _M0MPC14json12ParseContext17unexpected__tokenGuE(ctx);
        if (_bind$6.$tag === 1) {
          const _ok = _bind$6;
          _ok._0;
        } else {
          return _bind$6;
        }
      }
    }
    continue;
  }
  return new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(_tmp);
}
function _M0FPC14json13parse_2einner(input, max_nesting_depth, reject_duplicate_keys, preserve_number_repr) {
  const ctx = _M0MPC14json12ParseContext12make_2einner(input, reject_duplicate_keys, preserve_number_repr);
  const _bind = _M0MPC14json12ParseContext10lex__value(ctx);
  let _bind$2;
  if (_bind.$tag === 1) {
    const _ok = _bind;
    _bind$2 = _ok._0;
  } else {
    return _bind;
  }
  let val;
  if (_bind$2 === undefined) {
    const _bind$3 = _M0MPC14json12ParseContext16parse__container(ctx, max_nesting_depth);
    if (_bind$3.$tag === 1) {
      const _ok = _bind$3;
      val = _ok._0;
    } else {
      return _bind$3;
    }
  } else {
    const _Some = _bind$2;
    val = _Some;
  }
  _M0MPC14json12ParseContext21lex__skip__whitespace(ctx);
  return ctx.offset >= ctx.end_offset ? new _M0DTPC16result6ResultGRPC14json4JsonRPC14json10ParseErrorE2Ok(val) : _M0MPC14json12ParseContext21invalid__char_2einnerGsE(ctx, 0);
}
function _M0IP49hoskinson11selunecraft3src5world5BiomePB2Eq5equal(_x_827, _x_828) {
  switch (_x_827) {
    case 0: {
      if (_x_828 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_828 === 1) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_828 === 2) {
        return true;
      } else {
        return false;
      }
    }
  }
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
  const lidx = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  const _tmp = ch.blocks;
  if (lidx >>> 0 < _tmp.length) {
    _tmp[lidx] = id & 255;
  } else {
    $oob();
  }
  const _tmp$2 = ch.meta;
  if (lidx >>> 0 < _tmp$2.length) {
    _tmp$2[lidx] = 0;
  } else {
    $oob();
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World16place__moonbirch(self, x, ground_y, z, trunk_h) {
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
function _M0MP49hoskinson11selunecraft3src5world5World17place__silverpine(self, x, ground_y, z, trunk_h) {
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
      _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, x, ground_y + dy | 0, z, 24);
      _tmp = dy + 1 | 0;
      _tmp$2 = dy < trunk_h;
      continue;
    } else {
      break;
    }
  }
  const top = ground_y + trunk_h | 0;
  let _tmp$3 = 0;
  while (true) {
    const layer = _tmp$3;
    if (layer < 5) {
      _L: {
        const by = (top - 2 | 0) + layer | 0;
        if (by >= 47) {
          break _L;
        }
        const radius = layer === 0 || layer === 1 ? 2 : layer === 2 || layer === 3 ? 1 : 0;
        const _bind = -radius | 0;
        let _tmp$4 = _bind;
        let _tmp$5 = _bind <= radius;
        while (true) {
          const dx = _tmp$4;
          const _more = _tmp$5;
          if (_more) {
            const _bind$2 = -radius | 0;
            let _tmp$6 = _bind$2;
            let _tmp$7 = _bind$2 <= radius;
            while (true) {
              const dz = _tmp$6;
              const _more$2 = _tmp$7;
              if (_more$2) {
                _L$2: {
                  if (radius === 2 && ((dx === 2 || dx === -2) && (dz === 2 || dz === -2))) {
                    break _L$2;
                  }
                  if (radius === 1 && (layer === 3 && (dx !== 0 && dz !== 0))) {
                    break _L$2;
                  }
                  const bx = x + dx | 0;
                  const bz = z + dz | 0;
                  if (_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, bx, by, bz) === 0) {
                    _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, bx, by, bz, 25);
                  }
                  break _L$2;
                }
                _tmp$6 = dz + 1 | 0;
                _tmp$7 = dz < radius;
                continue;
              } else {
                break;
              }
            }
            _tmp$4 = dx + 1 | 0;
            _tmp$5 = dx < radius;
            continue;
          } else {
            break;
          }
        }
        break _L;
      }
      _tmp$3 = layer + 1 | 0;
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
  let pillar_offsets_buf = [_M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS2253, _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS2254, _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS2255, _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrineN5tupleS2256];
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
function _M0FP49hoskinson11selunecraft3src5world13climate__axis(seed) {
  const h = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(BigInt.asUintN(64, seed ^ 12757255192619689952n), 11, 23);
  const quadrant = Number(BigInt.asIntN(32, BigInt.asUintN(64, h & 3n))) | 0;
  switch (quadrant) {
    case 0: {
      return _M0FP49hoskinson11selunecraft3src5world13climate__axisN5tupleS2335;
    }
    case 1: {
      return _M0FP49hoskinson11selunecraft3src5world13climate__axisN5tupleS2336;
    }
    case 2: {
      return _M0FP49hoskinson11selunecraft3src5world13climate__axisN5tupleS2337;
    }
    default: {
      return _M0FP49hoskinson11selunecraft3src5world13climate__axisN5tupleS2338;
    }
  }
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
function _M0FP49hoskinson11selunecraft3src5world11climate__at(seed, x, z) {
  const fx = x + 0;
  const fz = z + 0;
  const _bind = _M0FP49hoskinson11selunecraft3src5world13climate__axis(seed);
  const _ax = _bind._0;
  const _az = _bind._1;
  const dx = (fx - 56) / 56;
  const dz = (fz - 56) / 56;
  const along = dx * _ax + dz * _az;
  const across = -dx * _az + dz * _ax;
  const temp_noise = _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(BigInt.asUintN(64, seed ^ 9082091614544370364n), fx * 0.022, fz * 0.022, 3, 0.5, 2);
  const moist_noise = _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(BigInt.asUintN(64, seed ^ 11535249820701962768n), fx * 0.024, fz * 0.024, 3, 0.5, 2);
  let temp = 0.5 + along * 0.44 + (temp_noise - 0.5) * 0.42;
  let moist = 0.52 - along * 0.28 + across * 0.14 + (moist_noise - 0.5) * 0.4;
  const sp_d2 = (fx - 56) * (fx - 56) + (fz - 59) * (fz - 59);
  if (sp_d2 < 324) {
    const blend = 1 - Math.sqrt(sp_d2) / 18;
    const sb = blend * blend * (3 - 2 * blend);
    temp = temp * (1 - sb) + 0.5 * sb;
    moist = moist * (1 - sb) + 0.58 * sb;
  }
  const tc = temp < 0 ? 0 : temp > 1 ? 1 : temp;
  const mc = moist < 0 ? 0 : moist > 1 ? 1 : moist;
  return { _0: tc, _1: mc };
}
function _M0FP49hoskinson11selunecraft3src5world9biome__at(seed, x, z) {
  const _bind = _M0FP49hoskinson11selunecraft3src5world11climate__at(seed, x, z);
  const _temp = _bind._0;
  const _moist = _bind._1;
  return _temp < 0.36 ? 1 : _temp > 0.64 && _moist < 0.54 ? 2 : 0;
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
function _M0FP49hoskinson11selunecraft3src5world12lake__center(seed) {
  const h1 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(BigInt.asUintN(64, seed ^ 5494755781691786574n), 1, 2);
  const h2 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(BigInt.asUintN(64, seed ^ 6000286007810154316n), 3, 4);
  const h3 = _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(BigInt.asUintN(64, seed ^ 5570758462105734988n), 5, 6);
  const side = BigInt.asUintN(64, BigInt.asUintN(64, h1 & 1n)) === BigInt.asUintN(64, 0n) ? -1 : 1;
  const dx = side * (17 + $f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, h2) >> BigInt(11 & 63)))) / 9007199254740992 * 9);
  const dz = ($f64_convert_i64_u(BigInt.asUintN(64, BigInt.asUintN(64, BigInt.asUintN(64, h3) >> BigInt(11 & 63)))) / 9007199254740992 - 0.5) * 24;
  return { _0: 56 + dx, _1: 61 + dz };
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
function _M0FP49hoskinson11selunecraft3src5world10smoothstep(edge0, edge1, x) {
  const t0 = (x - edge0) / (edge1 - edge0);
  const t = t0 < 0 ? 0 : t0 > 1 ? 1 : t0;
  return t * t * (3 - 2 * t);
}
function _M0FP49hoskinson11selunecraft3src5world15terrain__height(seed, x, z, lake_cx, lake_cz) {
  const fx = x + 0;
  const fz = z + 0;
  const _bind = _M0FP49hoskinson11selunecraft3src5world11climate__at(seed, x, z);
  const _temp = _bind._0;
  const _moist = _bind._1;
  const macro_n = _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(seed, fx * 0.022, fz * 0.022, 4, 0.52, 2);
  const ridge_n = _M0FP49hoskinson11selunecraft3src5world23ridged__fbm__2d_2einner(BigInt.asUintN(64, seed ^ 5929345457307202116n), fx * 0.028, fz * 0.028, 3, 0.52, 2);
  const detail_n = _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(BigInt.asUintN(64, seed ^ 11936128518282651045n), fx * 0.075, fz * 0.075, 2, 0.45, 2);
  const h_meadow = 12 + macro_n * 10.5 + (detail_n - 0.5) * 3;
  const h_highlands = 22 + macro_n * 11.5 + ridge_n * 13.5 + (detail_n - 0.5) * 3.5;
  const h_canyon = 6.5 + ridge_n * 31 + (detail_n - 0.5) * 4;
  const w_high = 1 - _M0FP49hoskinson11selunecraft3src5world10smoothstep(0.28, 0.42, _temp);
  const w_canyon = _M0FP49hoskinson11selunecraft3src5world10smoothstep(0.58, 0.7, _temp) * (1 - _M0FP49hoskinson11selunecraft3src5world10smoothstep(0.46, 0.62, _moist));
  const w_meadow_raw = 1 - w_high - w_canyon;
  const w_meadow = w_meadow_raw < 0 ? 0 : w_meadow_raw;
  const w_sum = w_high + w_canyon + w_meadow;
  let h = w_sum > 0.0001 ? (h_meadow * w_meadow + h_highlands * w_high + h_canyon * w_canyon) / w_sum : h_meadow;
  const lake_dx = fx - lake_cx;
  const lake_dz = fz - lake_cz;
  const lake_dist_sq = lake_dx * lake_dx + lake_dz * lake_dz;
  if (lake_dist_sq < 256) {
    const t = 1 - lake_dist_sq / 256;
    h = h - t * t * 11;
  }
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
  return hi < 4 ? 4 : hi > 44 ? 44 : hi;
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
            const cy_raw = mh + 0 - 0.5 - t * 0.52;
            const cy = cy_raw < 4.5 ? 4.5 : cy_raw;
            const rad = s < 4 ? 2.25 : s >= 17 ? 2.7 : 2.05;
            const r2 = rad * rad;
            const icx = _M0MPC16double6Double7to__int(cx);
            const icy = _M0MPC16double6Double7to__int(cy);
            const icz = _M0MPC16double6Double7to__int(cz);
            if (s === 20) {
              deep_x = icx;
              deep_y = (icy - 2 | 0) < 2 ? 2 : (icy - 2 | 0) > 9 ? 9 : icy - 2 | 0;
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
        if (deep_x >= 3 && (deep_x < 109 && (deep_z >= 3 && (deep_z < 109 && (deep_y >= 2 && (deep_y <= 10 && _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, deep_x, deep_y, deep_z) === 0)))))) {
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
function _M0MP49hoskinson11selunecraft3src5world5World16place__ore__vein(self, rng, block_id, min_y, max_y, cluster_min, cluster_max, attempts) {
  const y_span = (max_y - min_y | 0) + 1 | 0;
  if (y_span <= 0) {
    return undefined;
  }
  let _tmp = 0;
  while (true) {
    const _a = _tmp;
    if (_a < attempts) {
      let x = 2 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 108) | 0;
      let y = min_y + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, y_span) | 0;
      let z = 2 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 108) | 0;
      const size = cluster_min + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, (cluster_max - cluster_min | 0) + 1 | 0) | 0;
      let placed = 0;
      const _bind = Math.imul(size, 3) | 0;
      let _tmp$2 = 0;
      while (true) {
        const _step = _tmp$2;
        if (_step < _bind) {
          if (placed >= size) {
            break;
          }
          if (x >= 1 && (x < 111 && (z >= 1 && (z < 111 && (y >= min_y && y <= max_y))))) {
            const cur = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z);
            if (cur === 3 || cur === 26) {
              _M0MP49hoskinson11selunecraft3src5world5World8set__raw(self, x, y, z, block_id);
              placed = placed + 1 | 0;
            }
          }
          const _bind$2 = _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 6);
          switch (_bind$2) {
            case 0: {
              x = x + 1 | 0;
              break;
            }
            case 1: {
              x = x - 1 | 0;
              break;
            }
            case 2: {
              if ((y + 1 | 0) <= max_y) {
                y = y + 1 | 0;
              }
              break;
            }
            case 3: {
              if ((y - 1 | 0) >= min_y) {
                y = y - 1 | 0;
              }
              break;
            }
            case 4: {
              z = z + 1 | 0;
              break;
            }
            default: {
              z = z - 1 | 0;
            }
          }
          _tmp$2 = _step + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = _a + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World14generate__ores(self) {
  const rng = _M0MP49hoskinson11selunecraft3src5world10Xorshift643new(BigInt.asUintN(64, self.seed ^ 785033714523766786n));
  _M0MP49hoskinson11selunecraft3src5world5World16place__ore__vein(self, rng, 15, 5, 40, 4, 8, 220);
  _M0MP49hoskinson11selunecraft3src5world5World16place__ore__vein(self, rng, 16, 4, 28, 3, 6, 150);
  _M0MP49hoskinson11selunecraft3src5world5World16place__ore__vein(self, rng, 17, 2, 14, 2, 5, 90);
  _M0MP49hoskinson11selunecraft3src5world5World16place__ore__vein(self, rng, 11, 1, 10, 1, 4, 48);
}
function _M0FP49hoskinson11selunecraft3src5world15block__emission(id) {
  switch (id) {
    case 10: {
      return 15;
    }
    case 21: {
      return 14;
    }
    case 11: {
      return 13;
    }
    case 28: {
      return 6;
    }
    default: {
      return 0;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src5world27block__emission__with__meta(id, meta) {
  return id === 19 && (meta & 1) !== 0 ? 13 : _M0FP49hoskinson11selunecraft3src5world15block__emission(id);
}
function _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y, z) {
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
  const _tmp = _bind.buf[_bind$2].meta;
  const _tmp$2 = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  return _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
}
function _M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id) {
  return id > 0 && (id <= 31 && (id !== 5 && (id !== 7 && (id !== 25 && (id !== 9 && (id !== 21 && (id !== 22 && (id !== 29 && id !== 30))))))));
}
function _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(id) {
  return !_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id);
}
function _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y, z) {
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
  const _tmp = _bind.buf[_bind$2].light;
  const _tmp$2 = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  return (_tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob()) & 15;
}
function _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x, y, z, lv) {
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
  const lidx = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  const _tmp = ch.light;
  const cur = lidx >>> 0 < _tmp.length ? _tmp[lidx] : $oob();
  const _tmp$2 = ch.light;
  if (lidx >>> 0 < _tmp$2.length) {
    _tmp$2[lidx] = (cur & 240 | lv & 15) & 255;
  } else {
    $oob();
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World28propagate__block__light__bfs(self, queue, x0, x1, y0, y1, z0, z1) {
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
      const lv = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y, z);
      if (lv <= 1) {
        continue;
      }
      const next_lv = lv - 1 | 0;
      if ((x + 1 | 0) <= x1) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x + 1 | 0, y, z) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x + 1 | 0, y, z))) {
          _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x + 1 | 0, y, z, next_lv);
          const _p = x + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | _p);
        }
      }
      if ((x - 1 | 0) >= x0) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x - 1 | 0, y, z) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x - 1 | 0, y, z))) {
          _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x - 1 | 0, y, z, next_lv);
          const _p = x - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | _p);
        }
      }
      if ((y + 1 | 0) <= y1) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y + 1 | 0, z) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y + 1 | 0, z))) {
          _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x, y + 1 | 0, z, next_lv);
          const _p = y + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, _p << 14 | z << 7 | x);
        }
      }
      if ((y - 1 | 0) >= y0) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y - 1 | 0, z) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y - 1 | 0, z))) {
          _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x, y - 1 | 0, z, next_lv);
          const _p = y - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, _p << 14 | z << 7 | x);
        }
      }
      if ((z + 1 | 0) <= z1) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y, z + 1 | 0) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z + 1 | 0))) {
          _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x, y, z + 1 | 0, next_lv);
          const _p = z + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | _p << 7 | x);
        }
      }
      if ((z - 1 | 0) >= z0) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y, z - 1 | 0) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z - 1 | 0))) {
          _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x, y, z - 1 | 0, next_lv);
          const _p = z - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | _p << 7 | x);
        }
      }
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World28recompute__all__block__light(self) {
  const _bind = self.chunks;
  const _bind$2 = _bind.len;
  const _bind$3 = _bind.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const ch = _bind$3[_];
      let _tmp$2 = 0;
      while (true) {
        const i = _tmp$2;
        if (i < 12288) {
          const _tmp$3 = ch.light;
          const _tmp$4 = ch.light;
          if (i >>> 0 < _tmp$3.length) {
            _tmp$3[i] = (i >>> 0 < _tmp$4.length ? _tmp$4[i] : $oob()) & 240 & 255;
          } else {
            $oob();
          }
          _tmp$2 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = _ + 1 | 0;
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
              const em = _M0FP49hoskinson11selunecraft3src5world27block__emission__with__meta(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z), _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y, z));
              if (em > 0) {
                _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x, y, z, em);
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
  _M0MP49hoskinson11selunecraft3src5world5World28propagate__block__light__bfs(self, queue, 0, 111, 0, 47, 0, 111);
}
function _M0FP49hoskinson11selunecraft3src5world23block__sky__attenuation(id) {
  return id === 5 || (id === 7 || id === 25) ? 1 : 0;
}
function _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y, z) {
  if (y >= 48) {
    return 15;
  }
  if (x < 0 || (x >= 112 || (y < 0 || (z < 0 || z >= 112)))) {
    return 15;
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
  const _tmp = _bind.buf[_bind$2].light;
  const _tmp$2 = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  return (_tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob()) >> 4 & 15;
}
function _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x, y, z, lv) {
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
  const lidx = (Math.imul((Math.imul(y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  const _tmp = ch.light;
  const cur = lidx >>> 0 < _tmp.length ? _tmp[lidx] : $oob();
  const _tmp$2 = ch.light;
  if (lidx >>> 0 < _tmp$2.length) {
    _tmp$2[lidx] = (cur & 15 | (lv & 15) << 4) & 255;
  } else {
    $oob();
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World26propagate__sky__light__bfs(self, queue, x0, x1, y0, y1, z0, z1) {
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
      const lv = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y, z);
      if (lv <= 1) {
        continue;
      }
      const next_lv = lv - 1 | 0;
      if ((x + 1 | 0) <= x1) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x + 1 | 0, y, z) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x + 1 | 0, y, z))) {
          _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x + 1 | 0, y, z, next_lv);
          const _p = x + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | _p);
        }
      }
      if ((x - 1 | 0) >= x0) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x - 1 | 0, y, z) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x - 1 | 0, y, z))) {
          _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x - 1 | 0, y, z, next_lv);
          const _p = x - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | z << 7 | _p);
        }
      }
      if ((y + 1 | 0) <= y1) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y + 1 | 0, z) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y + 1 | 0, z))) {
          _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x, y + 1 | 0, z, next_lv);
          const _p = y + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, _p << 14 | z << 7 | x);
        }
      }
      if ((y - 1 | 0) >= y0) {
        const below_id = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y - 1 | 0, z);
        if (_M0FP49hoskinson11selunecraft3src5world23block__transmits__light(below_id)) {
          const down_lv = lv === 15 && _M0FP49hoskinson11selunecraft3src5world23block__sky__attenuation(below_id) === 0 ? 15 : next_lv;
          if (down_lv > _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y - 1 | 0, z)) {
            _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x, y - 1 | 0, z, down_lv);
            const _p = y - 1 | 0;
            _M0MPC15array5Array4pushGiE(queue, _p << 14 | z << 7 | x);
          }
        }
      }
      if ((z + 1 | 0) <= z1) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y, z + 1 | 0) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z + 1 | 0))) {
          _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x, y, z + 1 | 0, next_lv);
          const _p = z + 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | _p << 7 | x);
        }
      }
      if ((z - 1 | 0) >= z0) {
        if (next_lv > _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y, z - 1 | 0) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z - 1 | 0))) {
          _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x, y, z - 1 | 0, next_lv);
          const _p = z - 1 | 0;
          _M0MPC15array5Array4pushGiE(queue, y << 14 | _p << 7 | x);
        }
      }
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World26recompute__all__sky__light(self) {
  const _bind = self.chunks;
  const _bind$2 = _bind.len;
  const _bind$3 = _bind.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const ch = _bind$3[_];
      let _tmp$2 = 0;
      while (true) {
        const i = _tmp$2;
        if (i < 12288) {
          const _tmp$3 = ch.light;
          const _tmp$4 = ch.light;
          if (i >>> 0 < _tmp$3.length) {
            _tmp$3[i] = (i >>> 0 < _tmp$4.length ? _tmp$4[i] : $oob()) & 15 & 255;
          } else {
            $oob();
          }
          _tmp$2 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const queue = new _M0TPB5ArrayGiE([], 0);
  let _tmp$2 = 0;
  while (true) {
    const z = _tmp$2;
    if (z < 112) {
      let _tmp$3 = 0;
      while (true) {
        const x = _tmp$3;
        if (x < 112) {
          let sky = 15;
          let y = 47;
          while (true) {
            if (y < 0) {
              break;
            }
            const id = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z);
            if (_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id)) {
              sky = 0;
            } else {
              if (sky > 0) {
                const att = _M0FP49hoskinson11selunecraft3src5world23block__sky__attenuation(id);
                if (att > 0) {
                  sky = sky > att ? sky - att | 0 : 0;
                }
                if (sky > 0) {
                  _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x, y, z, sky);
                  const _p = y;
                  _M0MPC15array5Array4pushGiE(queue, _p << 14 | z << 7 | x);
                }
              }
            }
            y = y - 1 | 0;
            continue;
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
  _M0MP49hoskinson11selunecraft3src5world5World26propagate__sky__light__bfs(self, queue, 0, 111, 0, 47, 0, 111);
}
function _M0MP49hoskinson11selunecraft3src5world5World21recompute__all__light(self) {
  _M0MP49hoskinson11selunecraft3src5world5World28recompute__all__block__light(self);
  _M0MP49hoskinson11selunecraft3src5world5World26recompute__all__sky__light(self);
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
          _M0MPC15array5Array4pushGUiiEE(chunks, new _M0TP49hoskinson11selunecraft3src5world5Chunk(cx, cz, $makebytes(12288, 0), $makebytes(12288, 0), $makebytes(12288, 0), true));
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
  const _tmp$2 = new _M0TPB5ArrayGiE([], 0);
  const _tmp$3 = new _M0TPB5ArrayGiE([], 0);
  const _bind = [];
  const world = new _M0TP49hoskinson11selunecraft3src5world5World(seed, chunks, _tmp$2, _tmp$3, 0, _M0MPB3Map3MapGibE(new _M0TPB9ArrayViewGUibEE(_bind, 0, 0), undefined));
  const _bind$2 = _M0FP49hoskinson11selunecraft3src5world12lake__center(seed);
  const _lake_cx = _bind$2._0;
  const _lake_cz = _bind$2._1;
  const heights = $make_array_len_and_init(12544, 16);
  const biomes = $make_array_len_and_init(12544, 0);
  let _tmp$4 = 0;
  while (true) {
    const z = _tmp$4;
    if (z < 112) {
      let _tmp$5 = 0;
      while (true) {
        const x = _tmp$5;
        if (x < 112) {
          const col = (Math.imul(z, 112) | 0) + x | 0;
          if (col >>> 0 < biomes.length) {
            biomes[col] = _M0FP49hoskinson11selunecraft3src5world9biome__at(seed, x, z);
          } else {
            $oob();
          }
          if (col >>> 0 < heights.length) {
            heights[col] = _M0FP49hoskinson11selunecraft3src5world15terrain__height(seed, x, z, _lake_cx, _lake_cz);
          } else {
            $oob();
          }
          _tmp$5 = x + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$4 = z + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const cave_seed = BigInt.asUintN(64, seed ^ 14627333965257922168n);
  let _tmp$5 = 0;
  while (true) {
    const z = _tmp$5;
    if (z < 112) {
      let _tmp$6 = 0;
      while (true) {
        const x = _tmp$6;
        if (x < 112) {
          const col = (Math.imul(z, 112) | 0) + x | 0;
          const h = col >>> 0 < heights.length ? heights[col] : $oob();
          const biome = col >>> 0 < biomes.length ? biomes[col] : $oob();
          const dx_sp = x - 56 | 0;
          const dz_sp = z - 59 | 0;
          const near_landmark = ((Math.imul(dx_sp, dx_sp) | 0) + (Math.imul(dz_sp, dz_sp) | 0) | 0) < 169;
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(world, x, 0, z, 12);
          let _tmp$7 = 1;
          let _tmp$8 = 1 <= h;
          while (true) {
            const y = _tmp$7;
            const _more = _tmp$8;
            if (_more) {
              let block;
              switch (biome) {
                case 0: {
                  block = y === h ? (h <= 15 ? 4 : 1) : y >= (h - 3 | 0) ? (h <= 15 ? 4 : 2) : 3;
                  break;
                }
                case 1: {
                  block = y === h ? (h > 38 ? 23 : h >= 32 && BigInt.asUintN(64, BigInt.asUintN(64, _M0FP49hoskinson11selunecraft3src5world11hash2d__u64(seed, x, z) & 3n)) === BigInt.asUintN(64, 0n) ? 3 : h <= 15 ? 4 : 1) : y >= (h - 2 | 0) && h <= 36 ? 2 : 3;
                  break;
                }
                default: {
                  block = y === h ? (h <= 16 ? 27 : 26) : y >= (h - 4 | 0) ? 26 : 3;
                }
              }
              if (!near_landmark && (y >= 2 && (y <= (h - 4 | 0) && y <= 20))) {
                const cn = _M0FP49hoskinson11selunecraft3src5world7fbm__3d(cave_seed, (x + 0) * 0.085, (y + 0) * 0.11, (z + 0) * 0.085, 2);
                if (cn > 0.67) {
                  block = 0;
                }
              }
              _M0MP49hoskinson11selunecraft3src5world5World8set__raw(world, x, y, z, block);
              _tmp$7 = y + 1 | 0;
              _tmp$8 = y < h;
              continue;
            } else {
              break;
            }
          }
          if (h < 14) {
            const _bind$3 = h + 1 | 0;
            let _tmp$9 = _bind$3;
            let _tmp$10 = _bind$3 <= 14;
            while (true) {
              const y = _tmp$9;
              const _more = _tmp$10;
              if (_more) {
                _M0MP49hoskinson11selunecraft3src5world5World8set__raw(world, x, y, z, 5);
                _tmp$9 = y + 1 | 0;
                _tmp$10 = y < 14;
                continue;
              } else {
                break;
              }
            }
          }
          _tmp$6 = x + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$5 = z + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0MP49hoskinson11selunecraft3src5world5World21carve__surface__caves(world, heights, _lake_cx, _lake_cz);
  _M0MP49hoskinson11selunecraft3src5world5World14generate__ores(world);
  _M0MP49hoskinson11selunecraft3src5world5World24build__moonstone__shrine(world, heights);
  const rng = _M0MP49hoskinson11selunecraft3src5world10Xorshift643new(BigInt.asUintN(64, seed ^ 1393753992385309920n));
  const forest_seed = BigInt.asUintN(64, seed ^ 17365413631090491393n);
  const occ = $make_array_len_and_init(841, -1);
  const tree_xs = new _M0TPB5ArrayGiE([], 0);
  const tree_zs = new _M0TPB5ArrayGiE([], 0);
  let _tmp$6 = 0;
  while (true) {
    const _attempt = _tmp$6;
    if (_attempt < 860) {
      _L: {
        const tx = 4 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 104) | 0;
        const tz = 4 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 104) | 0;
        const dx_s = tx - 56 | 0;
        const dz_s = tz - 59 | 0;
        if (((Math.imul(dx_s, dx_s) | 0) + (Math.imul(dz_s, dz_s) | 0) | 0) <= 225) {
          break _L;
        }
        const col = (Math.imul(tz, 112) | 0) + tx | 0;
        const h = col >>> 0 < heights.length ? heights[col] : $oob();
        const biome = col >>> 0 < biomes.length ? biomes[col] : $oob();
        if (h < 16 || h > 39) {
          break _L;
        }
        const surf = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, tx, h, tz);
        if (_M0IP49hoskinson11selunecraft3src5world5BiomePB2Eq5equal(biome, 2)) {
          if ((surf === 26 || surf === 27) && (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, tx, h + 1 | 0, tz) === 0 && _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 6) === 0)) {
            const ch = 2 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 2) | 0;
            let _tmp$7 = 1;
            let _tmp$8 = 1 <= ch;
            while (true) {
              const dy = _tmp$7;
              const _more = _tmp$8;
              if (_more) {
                if ((h + dy | 0) < 47) {
                  _M0MP49hoskinson11selunecraft3src5world5World8set__raw(world, tx, h + dy | 0, tz, 28);
                }
                _tmp$7 = dy + 1 | 0;
                _tmp$8 = dy < ch;
                continue;
              } else {
                break;
              }
            }
          }
          break _L;
        }
        if (surf !== 1) {
          break _L;
        }
        const grove = _M0FP49hoskinson11selunecraft3src5world15fbm__2d_2einner(forest_seed, (tx + 0) * 0.045, (tz + 0) * 0.045, 2, 0.5, 2);
        if (grove < 0.24) {
          break _L;
        }
        const gx = tx / 4 | 0;
        const gz = tz / 4 | 0;
        let too_close = false;
        let _tmp$7 = -2;
        let _tmp$8 = true;
        while (true) {
          const dgz = _tmp$7;
          const _more = _tmp$8;
          if (_more) {
            _L$2: {
              const ngz = gz + dgz | 0;
              if (ngz < 0 || ngz >= 29) {
                break _L$2;
              }
              let _tmp$9 = -2;
              let _tmp$10 = true;
              while (true) {
                const dgx = _tmp$9;
                const _more$2 = _tmp$10;
                if (_more$2) {
                  _L$3: {
                    const ngx = gx + dgx | 0;
                    if (ngx < 0 || ngx >= 29) {
                      break _L$3;
                    }
                    const _tmp$11 = (Math.imul(ngz, 29) | 0) + ngx | 0;
                    const ti = _tmp$11 >>> 0 < occ.length ? occ[_tmp$11] : $oob();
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
                  _tmp$9 = dgx + 1 | 0;
                  _tmp$10 = dgx < 2;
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
            _tmp$7 = dgz + 1 | 0;
            _tmp$8 = dgz < 2;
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
        const _tmp$9 = (Math.imul(gz, 29) | 0) + gx | 0;
        if (_tmp$9 >>> 0 < occ.length) {
          occ[_tmp$9] = idx;
        } else {
          $oob();
        }
        if (_M0IP49hoskinson11selunecraft3src5world5BiomePB2Eq5equal(biome, 1)) {
          const trunk_h = 6 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 3) | 0;
          _M0MP49hoskinson11selunecraft3src5world5World17place__silverpine(world, tx, h, tz, trunk_h);
        } else {
          const trunk_h = 4 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 3) | 0;
          _M0MP49hoskinson11selunecraft3src5world5World16place__moonbirch(world, tx, h, tz, trunk_h);
        }
        break _L;
      }
      _tmp$6 = _attempt + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$7 = 0;
  while (true) {
    const _f = _tmp$7;
    if (_f < 180) {
      _L: {
        const fx = 4 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 104) | 0;
        const fz = 4 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 104) | 0;
        const dx_s = fx - 56 | 0;
        const dz_s = fz - 59 | 0;
        if (((Math.imul(dx_s, dx_s) | 0) + (Math.imul(dz_s, dz_s) | 0) | 0) <= 144) {
          break _L;
        }
        const col = (Math.imul(fz, 112) | 0) + fx | 0;
        if (_M0IP016_24default__implPB2Eq10not__equalGRP49hoskinson11selunecraft3src5world5BiomeE(col >>> 0 < biomes.length ? biomes[col] : $oob(), 0)) {
          break _L;
        }
        const h = col >>> 0 < heights.length ? heights[col] : $oob();
        if (h >= 16 && ((h + 1 | 0) < 48 && (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, fx, h, fz) === 1 && _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, fx, h + 1 | 0, fz) === 0))) {
          const plant = _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 4) === 0 ? 30 : 29;
          _M0MP49hoskinson11selunecraft3src5world5World8set__raw(world, fx, h + 1 | 0, fz, plant);
        }
        break _L;
      }
      _tmp$7 = _f + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0MP49hoskinson11selunecraft3src5world5World21recompute__all__light(world);
  const chunk_order = new _M0TPB5ArrayGUiiEE([], 0);
  let _tmp$8 = 0;
  while (true) {
    const cz = _tmp$8;
    if (cz < 7) {
      let _tmp$9 = 0;
      while (true) {
        const cx = _tmp$9;
        if (cx < 7) {
          const dx = cx - 3 | 0;
          const dz = cz - 3 | 0;
          const dist_sq = (Math.imul(dx, dx) | 0) + (Math.imul(dz, dz) | 0) | 0;
          _M0MPC15array5Array4pushGUiiEE(chunk_order, { _0: dist_sq, _1: (Math.imul(cz, 7) | 0) + cx | 0 });
          _tmp$9 = cx + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$8 = cz + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$3 = chunk_order.len;
  let _tmp$9 = 1;
  while (true) {
    const i = _tmp$9;
    if (i < _bind$3) {
      if (i < 0 || i >= chunk_order.len) {
        $panic();
      }
      const key = chunk_order.buf[i];
      let j = i;
      while (true) {
        if (j <= 0) {
          break;
        }
        const _bind$4 = j - 1 | 0;
        if (_bind$4 < 0 || _bind$4 >= chunk_order.len) {
          $panic();
        }
        const prev = chunk_order.buf[_bind$4];
        if (prev._0 < key._0 || prev._0 === key._0 && prev._1 < key._1) {
          const _bind$5 = j;
          if (_bind$5 < 0 || _bind$5 >= chunk_order.len) {
            $panic();
          }
          chunk_order.buf[_bind$5] = prev;
          j = j - 1 | 0;
        } else {
          break;
        }
        continue;
      }
      const _bind$4 = j;
      if (_bind$4 < 0 || _bind$4 >= chunk_order.len) {
        $panic();
      }
      chunk_order.buf[_bind$4] = key;
      _tmp$9 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$4 = chunk_order.len;
  const _bind$5 = chunk_order.buf;
  let _tmp$10 = 0;
  while (true) {
    const _ = _tmp$10;
    if (_ < _bind$4) {
      const item = _bind$5[_];
      _M0MPC15array5Array4pushGiE(world.dirty_list, item._1);
      _tmp$10 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return world;
}
function _M0FP49hoskinson11selunecraft3src5world20unpack__voxel__index(idx) {
  const x = idx % 112 | 0;
  const rem = idx / 112 | 0;
  const z = rem % 112 | 0;
  const y = rem / 112 | 0;
  return { _0: x, _1: y, _2: z };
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
function _M0MP49hoskinson11selunecraft3src5world5World18mark__voxel__dirty(self, x, z) {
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
function _M0FP49hoskinson11selunecraft3src5world16block__is__solid(id) {
  return id > 0 && (id <= 31 && (id !== 5 && (id !== 21 && (id !== 29 && id !== 30))));
}
function _M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(self, x, y, z) {
  if (x < 0 || (x >= 112 || (y < 0 || (y >= 48 || (z < 0 || z >= 112))))) {
    return false;
  }
  const id = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z);
  return id === 22 ? (_M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y, z) & 1) === 0 : _M0FP49hoskinson11selunecraft3src5world16block__is__solid(id);
}
function _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__bS2905(_env, ox, oy, oz, ix, iy, iz) {
  const self = _env._1;
  const bq = _env._0;
  const out_l = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, ox, oy, oz);
  if (out_l > 1) {
    const cand = out_l - 1 | 0;
    if (cand > _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, ix, iy, iz) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, ix, iy, iz))) {
      _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, ix, iy, iz, cand);
      _M0MPC15array5Array4pushGiE(bq, iy << 14 | iz << 7 | ix);
      return;
    } else {
      return;
    }
  } else {
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__sS2906(_env, ox, oy, oz, ix, iy, iz) {
  const self = _env._1;
  const sq = _env._0;
  const out_l = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, ox, oy, oz);
  if (out_l > 1) {
    const cand = out_l - 1 | 0;
    if (cand > _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, ix, iy, iz) && _M0FP49hoskinson11selunecraft3src5world23block__transmits__light(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, ix, iy, iz))) {
      _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, ix, iy, iz, cand);
      _M0MPC15array5Array4pushGiE(sq, iy << 14 | iz << 7 | ix);
      return;
    } else {
      return;
    }
  } else {
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__local(self, bx0, by0, bz0, old_id, new_id, old_meta, new_meta) {
  const ccx = bx0 / 16 | 0;
  const ccz = bz0 / 16 | 0;
  const min_cx = ccx > 0 ? ccx - 1 | 0 : 0;
  const max_cx = (ccx + 1 | 0) < 7 ? ccx + 1 | 0 : 6;
  const min_cz = ccz > 0 ? ccz - 1 | 0 : 0;
  const max_cz = (ccz + 1 | 0) < 7 ? ccz + 1 | 0 : 6;
  const chunk_x0 = Math.imul(min_cx, 16) | 0;
  const chunk_x1 = (Math.imul(max_cx + 1 | 0, 16) | 0) - 1 | 0;
  const chunk_z0 = Math.imul(min_cz, 16) | 0;
  const chunk_z1 = (Math.imul(max_cz + 1 | 0, 16) | 0) - 1 | 0;
  const old_em = _M0FP49hoskinson11selunecraft3src5world27block__emission__with__meta(old_id, old_meta);
  const new_em = _M0FP49hoskinson11selunecraft3src5world27block__emission__with__meta(new_id, new_meta);
  const need_block = old_em > 0 || (new_em > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0 + 1 | 0, by0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0 - 1 | 0, by0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0 + 1 | 0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0 - 1 | 0, bz0) > 0 || (_M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0, bz0 + 1 | 0) > 0 || _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, bx0, by0, bz0 - 1 | 0) > 0)))))));
  if (need_block) {
    const rx0 = (bx0 - 16 | 0) < chunk_x0 ? chunk_x0 : bx0 - 16 | 0;
    const rx1 = (bx0 + 16 | 0) > chunk_x1 ? chunk_x1 : bx0 + 16 | 0;
    const ry0 = (by0 - 16 | 0) < 0 ? 0 : by0 - 16 | 0;
    const ry1 = (by0 + 16 | 0) >= 48 ? 47 : by0 + 16 | 0;
    const rz0 = (bz0 - 16 | 0) < chunk_z0 ? chunk_z0 : bz0 - 16 | 0;
    const rz1 = (bz0 + 16 | 0) > chunk_z1 ? chunk_z1 : bz0 + 16 | 0;
    const sx = (rx1 - rx0 | 0) + 1 | 0;
    const sy = (ry1 - ry0 | 0) + 1 | 0;
    const sz = (rz1 - rz0 | 0) + 1 | 0;
    const old_bl = $make_array_len_and_init(Math.imul(Math.imul(sx, sy) | 0, sz) | 0, 0);
    const bq = new _M0TPB5ArrayGiE([], 0);
    let _tmp = ry0;
    let _tmp$2 = ry0 <= ry1;
    while (true) {
      const y = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const ly = y - ry0 | 0;
        let _tmp$3 = rz0;
        let _tmp$4 = rz0 <= rz1;
        while (true) {
          const z = _tmp$3;
          const _more$2 = _tmp$4;
          if (_more$2) {
            const lz = z - rz0 | 0;
            let _tmp$5 = rx0;
            let _tmp$6 = rx0 <= rx1;
            while (true) {
              const x = _tmp$5;
              const _more$3 = _tmp$6;
              if (_more$3) {
                const lx = x - rx0 | 0;
                const _tmp$7 = (Math.imul((Math.imul(ly, sz) | 0) + lz | 0, sx) | 0) + lx | 0;
                if (_tmp$7 >>> 0 < old_bl.length) {
                  old_bl[_tmp$7] = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y, z);
                } else {
                  $oob();
                }
                const em = _M0FP49hoskinson11selunecraft3src5world27block__emission__with__meta(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z), _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y, z));
                _M0MP49hoskinson11selunecraft3src5world5World22set__block__light__raw(self, x, y, z, em);
                if (em > 0) {
                  _M0MPC15array5Array4pushGiE(bq, y << 14 | z << 7 | x);
                }
                _tmp$5 = x + 1 | 0;
                _tmp$6 = x < rx1;
                continue;
              } else {
                break;
              }
            }
            _tmp$3 = z + 1 | 0;
            _tmp$4 = z < rz1;
            continue;
          } else {
            break;
          }
        }
        _tmp = y + 1 | 0;
        _tmp$2 = y < ry1;
        continue;
      } else {
        break;
      }
    }
    const _env = { _0: bq, _1: self };
    if (rx0 > 0) {
      let _tmp$3 = ry0;
      let _tmp$4 = ry0 <= ry1;
      while (true) {
        const y = _tmp$3;
        const _more = _tmp$4;
        if (_more) {
          let _tmp$5 = rz0;
          let _tmp$6 = rz0 <= rz1;
          while (true) {
            const z = _tmp$5;
            const _more$2 = _tmp$6;
            if (_more$2) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__bS2905(_env, rx0 - 1 | 0, y, z, rx0, y, z);
              _tmp$5 = z + 1 | 0;
              _tmp$6 = z < rz1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = y + 1 | 0;
          _tmp$4 = y < ry1;
          continue;
        } else {
          break;
        }
      }
    }
    if ((rx1 + 1 | 0) < 112) {
      let _tmp$3 = ry0;
      let _tmp$4 = ry0 <= ry1;
      while (true) {
        const y = _tmp$3;
        const _more = _tmp$4;
        if (_more) {
          let _tmp$5 = rz0;
          let _tmp$6 = rz0 <= rz1;
          while (true) {
            const z = _tmp$5;
            const _more$2 = _tmp$6;
            if (_more$2) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__bS2905(_env, rx1 + 1 | 0, y, z, rx1, y, z);
              _tmp$5 = z + 1 | 0;
              _tmp$6 = z < rz1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = y + 1 | 0;
          _tmp$4 = y < ry1;
          continue;
        } else {
          break;
        }
      }
    }
    if (ry0 > 0) {
      let _tmp$3 = rz0;
      let _tmp$4 = rz0 <= rz1;
      while (true) {
        const z = _tmp$3;
        const _more = _tmp$4;
        if (_more) {
          let _tmp$5 = rx0;
          let _tmp$6 = rx0 <= rx1;
          while (true) {
            const x = _tmp$5;
            const _more$2 = _tmp$6;
            if (_more$2) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__bS2905(_env, x, ry0 - 1 | 0, z, x, ry0, z);
              _tmp$5 = x + 1 | 0;
              _tmp$6 = x < rx1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = z + 1 | 0;
          _tmp$4 = z < rz1;
          continue;
        } else {
          break;
        }
      }
    }
    if ((ry1 + 1 | 0) < 48) {
      let _tmp$3 = rz0;
      let _tmp$4 = rz0 <= rz1;
      while (true) {
        const z = _tmp$3;
        const _more = _tmp$4;
        if (_more) {
          let _tmp$5 = rx0;
          let _tmp$6 = rx0 <= rx1;
          while (true) {
            const x = _tmp$5;
            const _more$2 = _tmp$6;
            if (_more$2) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__bS2905(_env, x, ry1 + 1 | 0, z, x, ry1, z);
              _tmp$5 = x + 1 | 0;
              _tmp$6 = x < rx1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = z + 1 | 0;
          _tmp$4 = z < rz1;
          continue;
        } else {
          break;
        }
      }
    }
    if (rz0 > 0) {
      let _tmp$3 = ry0;
      let _tmp$4 = ry0 <= ry1;
      while (true) {
        const y = _tmp$3;
        const _more = _tmp$4;
        if (_more) {
          let _tmp$5 = rx0;
          let _tmp$6 = rx0 <= rx1;
          while (true) {
            const x = _tmp$5;
            const _more$2 = _tmp$6;
            if (_more$2) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__bS2905(_env, x, y, rz0 - 1 | 0, x, y, rz0);
              _tmp$5 = x + 1 | 0;
              _tmp$6 = x < rx1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = y + 1 | 0;
          _tmp$4 = y < ry1;
          continue;
        } else {
          break;
        }
      }
    }
    if ((rz1 + 1 | 0) < 112) {
      let _tmp$3 = ry0;
      let _tmp$4 = ry0 <= ry1;
      while (true) {
        const y = _tmp$3;
        const _more = _tmp$4;
        if (_more) {
          let _tmp$5 = rx0;
          let _tmp$6 = rx0 <= rx1;
          while (true) {
            const x = _tmp$5;
            const _more$2 = _tmp$6;
            if (_more$2) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__bS2905(_env, x, y, rz1 + 1 | 0, x, y, rz1);
              _tmp$5 = x + 1 | 0;
              _tmp$6 = x < rx1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = y + 1 | 0;
          _tmp$4 = y < ry1;
          continue;
        } else {
          break;
        }
      }
    }
    _M0MP49hoskinson11selunecraft3src5world5World28propagate__block__light__bfs(self, bq, rx0, rx1, ry0, ry1, rz0, rz1);
    let _tmp$3 = ry0;
    let _tmp$4 = ry0 <= ry1;
    while (true) {
      const y = _tmp$3;
      const _more = _tmp$4;
      if (_more) {
        const ly = y - ry0 | 0;
        let _tmp$5 = rz0;
        let _tmp$6 = rz0 <= rz1;
        while (true) {
          const z = _tmp$5;
          const _more$2 = _tmp$6;
          if (_more$2) {
            const lz = z - rz0 | 0;
            let _tmp$7 = rx0;
            let _tmp$8 = rx0 <= rx1;
            while (true) {
              const x = _tmp$7;
              const _more$3 = _tmp$8;
              if (_more$3) {
                const lx = x - rx0 | 0;
                const _tmp$9 = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y, z);
                const _tmp$10 = (Math.imul((Math.imul(ly, sz) | 0) + lz | 0, sx) | 0) + lx | 0;
                if (_tmp$9 !== (_tmp$10 >>> 0 < old_bl.length ? old_bl[_tmp$10] : $oob())) {
                  _M0MP49hoskinson11selunecraft3src5world5World18mark__voxel__dirty(self, x, z);
                }
                _tmp$7 = x + 1 | 0;
                _tmp$8 = x < rx1;
                continue;
              } else {
                break;
              }
            }
            _tmp$5 = z + 1 | 0;
            _tmp$6 = z < rz1;
            continue;
          } else {
            break;
          }
        }
        _tmp$3 = y + 1 | 0;
        _tmp$4 = y < ry1;
        continue;
      } else {
        break;
      }
    }
  }
  let opacity_changed;
  const _p = _M0FP49hoskinson11selunecraft3src5world17block__is__opaque(old_id);
  const _p$2 = _M0FP49hoskinson11selunecraft3src5world17block__is__opaque(new_id);
  if (!(_p === _p$2)) {
    opacity_changed = true;
  } else {
    opacity_changed = _M0FP49hoskinson11selunecraft3src5world23block__sky__attenuation(old_id) !== _M0FP49hoskinson11selunecraft3src5world23block__sky__attenuation(new_id);
  }
  if (opacity_changed) {
    const sx0 = (bx0 - 15 | 0) < chunk_x0 ? chunk_x0 : bx0 - 15 | 0;
    const sx1 = (bx0 + 15 | 0) > chunk_x1 ? chunk_x1 : bx0 + 15 | 0;
    const sz0 = (bz0 - 15 | 0) < chunk_z0 ? chunk_z0 : bz0 - 15 | 0;
    const sz1 = (bz0 + 15 | 0) > chunk_z1 ? chunk_z1 : bz0 + 15 | 0;
    const dx = (sx1 - sx0 | 0) + 1 | 0;
    const dz = (sz1 - sz0 | 0) + 1 | 0;
    const old_sl = $make_array_len_and_init(Math.imul(Math.imul(48, dz) | 0, dx) | 0, 0);
    const sq = new _M0TPB5ArrayGiE([], 0);
    let _tmp = sz0;
    let _tmp$2 = sz0 <= sz1;
    while (true) {
      const z = _tmp;
      const _more = _tmp$2;
      if (_more) {
        const lz = z - sz0 | 0;
        let _tmp$3 = sx0;
        let _tmp$4 = sx0 <= sx1;
        while (true) {
          const x = _tmp$3;
          const _more$2 = _tmp$4;
          if (_more$2) {
            const lx = x - sx0 | 0;
            let sky = 15;
            let y = 47;
            while (true) {
              if (y < 0) {
                break;
              }
              const _tmp$5 = (Math.imul((Math.imul(y, dz) | 0) + lz | 0, dx) | 0) + lx | 0;
              if (_tmp$5 >>> 0 < old_sl.length) {
                old_sl[_tmp$5] = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y, z);
              } else {
                $oob();
              }
              const id = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z);
              if (_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id)) {
                sky = 0;
                _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x, y, z, 0);
              } else {
                const att = _M0FP49hoskinson11selunecraft3src5world23block__sky__attenuation(id);
                if (sky > 0 && att > 0) {
                  sky = sky > att ? sky - att | 0 : 0;
                }
                _M0MP49hoskinson11selunecraft3src5world5World20set__sky__light__raw(self, x, y, z, sky);
                if (sky > 0) {
                  const _p$3 = y;
                  _M0MPC15array5Array4pushGiE(sq, _p$3 << 14 | z << 7 | x);
                }
              }
              y = y - 1 | 0;
              continue;
            }
            _tmp$3 = x + 1 | 0;
            _tmp$4 = x < sx1;
            continue;
          } else {
            break;
          }
        }
        _tmp = z + 1 | 0;
        _tmp$2 = z < sz1;
        continue;
      } else {
        break;
      }
    }
    const _env = { _0: sq, _1: self };
    if (sx0 > 0) {
      let _tmp$3 = 0;
      while (true) {
        const y = _tmp$3;
        if (y < 48) {
          let _tmp$4 = sz0;
          let _tmp$5 = sz0 <= sz1;
          while (true) {
            const z = _tmp$4;
            const _more = _tmp$5;
            if (_more) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__sS2906(_env, sx0 - 1 | 0, y, z, sx0, y, z);
              _tmp$4 = z + 1 | 0;
              _tmp$5 = z < sz1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = y + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
    if ((sx1 + 1 | 0) < 112) {
      let _tmp$3 = 0;
      while (true) {
        const y = _tmp$3;
        if (y < 48) {
          let _tmp$4 = sz0;
          let _tmp$5 = sz0 <= sz1;
          while (true) {
            const z = _tmp$4;
            const _more = _tmp$5;
            if (_more) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__sS2906(_env, sx1 + 1 | 0, y, z, sx1, y, z);
              _tmp$4 = z + 1 | 0;
              _tmp$5 = z < sz1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = y + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
    if (sz0 > 0) {
      let _tmp$3 = 0;
      while (true) {
        const y = _tmp$3;
        if (y < 48) {
          let _tmp$4 = sx0;
          let _tmp$5 = sx0 <= sx1;
          while (true) {
            const x = _tmp$4;
            const _more = _tmp$5;
            if (_more) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__sS2906(_env, x, y, sz0 - 1 | 0, x, y, sz0);
              _tmp$4 = x + 1 | 0;
              _tmp$5 = x < sx1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = y + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
    if ((sz1 + 1 | 0) < 112) {
      let _tmp$3 = 0;
      while (true) {
        const y = _tmp$3;
        if (y < 48) {
          let _tmp$4 = sx0;
          let _tmp$5 = sx0 <= sx1;
          while (true) {
            const x = _tmp$4;
            const _more = _tmp$5;
            if (_more) {
              _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__localN7seed__sS2906(_env, x, y, sz1 + 1 | 0, x, y, sz1);
              _tmp$4 = x + 1 | 0;
              _tmp$5 = x < sx1;
              continue;
            } else {
              break;
            }
          }
          _tmp$3 = y + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
    _M0MP49hoskinson11selunecraft3src5world5World26propagate__sky__light__bfs(self, sq, sx0, sx1, 0, 47, sz0, sz1);
    let _tmp$3 = 0;
    while (true) {
      const y = _tmp$3;
      if (y < 48) {
        let _tmp$4 = sz0;
        let _tmp$5 = sz0 <= sz1;
        while (true) {
          const z = _tmp$4;
          const _more = _tmp$5;
          if (_more) {
            const lz = z - sz0 | 0;
            let _tmp$6 = sx0;
            let _tmp$7 = sx0 <= sx1;
            while (true) {
              const x = _tmp$6;
              const _more$2 = _tmp$7;
              if (_more$2) {
                const lx = x - sx0 | 0;
                const _tmp$8 = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y, z);
                const _tmp$9 = (Math.imul((Math.imul(y, dz) | 0) + lz | 0, dx) | 0) + lx | 0;
                if (_tmp$8 !== (_tmp$9 >>> 0 < old_sl.length ? old_sl[_tmp$9] : $oob())) {
                  _M0MP49hoskinson11selunecraft3src5world5World18mark__voxel__dirty(self, x, z);
                }
                _tmp$6 = x + 1 | 0;
                _tmp$7 = x < sx1;
                continue;
              } else {
                break;
              }
            }
            _tmp$4 = z + 1 | 0;
            _tmp$5 = z < sz1;
            continue;
          } else {
            break;
          }
        }
        _tmp$3 = y + 1 | 0;
        continue;
      } else {
        return;
      }
    }
  } else {
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x, y, z) {
  if (x < 0 || (x >= 112 || (y < 0 || (y >= 48 || (z < 0 || z >= 112))))) {
    return undefined;
  }
  const p = y << 14 | z << 7 | x;
  if (!_M0MPB3Map8containsGibE(self.update_queued, p)) {
    _M0MPB3Map3setGibE(self.update_queued, p, true);
    _M0MPC15array5Array4pushGiE(self.update_queue, p);
    return;
  } else {
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World19schedule__neighbors(self, x, y, z) {
  _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x + 1 | 0, y, z);
  _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x - 1 | 0, y, z);
  _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x, y + 1 | 0, z);
  _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x, y - 1 | 0, z);
  _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x, y, z + 1 | 0);
  _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x, y, z - 1 | 0);
}
function _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, x, y, z, id, meta) {
  if (x < 0 || (x >= 112 || (y < 0 || (y >= 48 || (z < 0 || (z >= 112 || (id < 0 || id > 31))))))) {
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
  const _tmp$2 = _bind$2.buf[idx].meta;
  const old_meta = lidx >>> 0 < _tmp$2.length ? _tmp$2[lidx] : $oob();
  const m = meta & 255;
  const _bind$3 = self.chunks;
  if (idx < 0 || idx >= _bind$3.len) {
    $panic();
  }
  const _tmp$3 = _bind$3.buf[idx].blocks;
  if (lidx >>> 0 < _tmp$3.length) {
    _tmp$3[lidx] = id & 255;
  } else {
    $oob();
  }
  const _bind$4 = self.chunks;
  if (idx < 0 || idx >= _bind$4.len) {
    $panic();
  }
  const _tmp$4 = _bind$4.buf[idx].meta;
  if (lidx >>> 0 < _tmp$4.length) {
    _tmp$4[lidx] = m & 255;
  } else {
    $oob();
  }
  _M0MP49hoskinson11selunecraft3src5world5World18mark__voxel__dirty(self, x, z);
  _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__local(self, x, y, z, old_id, id, old_meta, m);
  if (id === 5 || (id === 4 || id === 27 || (old_id === 5 || id === 0))) {
    _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x, y, z);
    _M0MP49hoskinson11selunecraft3src5world5World19schedule__neighbors(self, x, y, z);
  }
  return true;
}
function _M0MP49hoskinson11selunecraft3src5world5World10set__block(self, x, y, z, id) {
  return _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, x, y, z, id, 0);
}
function _M0MP49hoskinson11selunecraft3src5world5World9set__meta(self, x, y, z, meta) {
  if (x < 0 || (x >= 112 || (y < 0 || (y >= 48 || (z < 0 || z >= 112))))) {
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
  const id = lidx >>> 0 < _tmp.length ? _tmp[lidx] : $oob();
  const _bind$2 = self.chunks;
  if (idx < 0 || idx >= _bind$2.len) {
    $panic();
  }
  const _tmp$2 = _bind$2.buf[idx].meta;
  const old_meta = lidx >>> 0 < _tmp$2.length ? _tmp$2[lidx] : $oob();
  const m = meta & 255;
  if (old_meta === m) {
    return true;
  }
  const _bind$3 = self.chunks;
  if (idx < 0 || idx >= _bind$3.len) {
    $panic();
  }
  const _tmp$3 = _bind$3.buf[idx].meta;
  if (lidx >>> 0 < _tmp$3.length) {
    _tmp$3[lidx] = m & 255;
  } else {
    $oob();
  }
  _M0MP49hoskinson11selunecraft3src5world5World18mark__voxel__dirty(self, x, z);
  if (_M0FP49hoskinson11selunecraft3src5world27block__emission__with__meta(id, old_meta) !== _M0FP49hoskinson11selunecraft3src5world27block__emission__with__meta(id, m)) {
    _M0MP49hoskinson11selunecraft3src5world5World23recompute__light__local(self, x, y, z, id, id, old_meta, m);
  }
  return true;
}
function _M0MP49hoskinson11selunecraft3src5world5World19apply__saved__voxel(self, idx, id, meta) {
  if (idx < 0 || (idx >= 602112 || (id < 0 || id > 31))) {
    return false;
  }
  const _bind = _M0FP49hoskinson11selunecraft3src5world20unpack__voxel__index(idx);
  const _x = _bind._0;
  const _y = _bind._1;
  const _z = _bind._2;
  const cx = _x / 16 | 0;
  const cz = _z / 16 | 0;
  const lx = _x % 16 | 0;
  const lz = _z % 16 | 0;
  const cidx = (Math.imul(cz, 7) | 0) + cx | 0;
  const lidx = (Math.imul((Math.imul(_y, 16) | 0) + lz | 0, 16) | 0) + lx | 0;
  const _bind$2 = self.chunks;
  if (cidx < 0 || cidx >= _bind$2.len) {
    $panic();
  }
  const _tmp = _bind$2.buf[cidx].blocks;
  if (lidx >>> 0 < _tmp.length) {
    _tmp[lidx] = id & 255;
  } else {
    $oob();
  }
  const _bind$3 = self.chunks;
  if (cidx < 0 || cidx >= _bind$3.len) {
    $panic();
  }
  const _tmp$2 = _bind$3.buf[cidx].meta;
  if (lidx >>> 0 < _tmp$2.length) {
    _tmp$2[lidx] = meta & 255;
  } else {
    $oob();
  }
  _M0MP49hoskinson11selunecraft3src5world5World18mark__voxel__dirty(self, _x, _z);
  return true;
}
function _M0MP49hoskinson11selunecraft3src5world5World11place__door(self, x, y, z, facing) {
  if (x < 0 || (x >= 112 || (y < 1 || ((y + 1 | 0) >= 48 || (z < 0 || z >= 112))))) {
    return false;
  }
  const low_cur = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z);
  const high_cur = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y + 1 | 0, z);
  if (low_cur !== 0 && low_cur !== 5 || high_cur !== 0 && high_cur !== 5) {
    return false;
  }
  const f = (facing & 3) << 4;
  const ok1 = _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, x, y, z, 22, f);
  const ok2 = _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, x, y + 1 | 0, z, 22, f | 2);
  return ok1 && ok2;
}
function _M0MP49hoskinson11selunecraft3src5world5World12toggle__door(self, x, y, z) {
  if (_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z) !== 22) {
    return false;
  }
  const meta = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y, z);
  const is_upper = (meta & 2) !== 0;
  const lower_y = is_upper ? y - 1 | 0 : y;
  const upper_y = lower_y + 1 | 0;
  const new_open = meta & 1 ^ 1;
  const facing = meta & 240;
  if (lower_y >= 0 && _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, lower_y, z) === 22) {
    _M0MP49hoskinson11selunecraft3src5world5World9set__meta(self, x, lower_y, z, facing | new_open);
  }
  if (upper_y < 48 && _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, upper_y, z) === 22) {
    _M0MP49hoskinson11selunecraft3src5world5World9set__meta(self, x, upper_y, z, facing | 2 | new_open);
  }
  return true;
}
function _M0MP49hoskinson11selunecraft3src5world5World17break__door__pair(self, x, y, z) {
  if (_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z) !== 22) {
    return undefined;
  }
  const meta = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y, z);
  const is_upper = (meta & 2) !== 0;
  const other_y = is_upper ? y - 1 | 0 : y + 1 | 0;
  _M0MP49hoskinson11selunecraft3src5world5World10set__block(self, x, y, z, 0);
  if (other_y >= 0 && (other_y < 48 && _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, other_y, z) === 22)) {
    _M0MP49hoskinson11selunecraft3src5world5World10set__block(self, x, other_y, z, 0);
    return;
  } else {
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World13spawn__height(self, x, z) {
  const clamped_x = x < 0 ? 0 : x >= 112 ? 111 : x;
  const clamped_z = z < 0 ? 0 : z >= 112 ? 111 : z;
  let y = 47;
  while (true) {
    if (y < 0) {
      break;
    }
    if (_M0FP49hoskinson11selunecraft3src5world16block__is__solid(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, clamped_x, y, clamped_z))) {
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
function _M0MP49hoskinson11selunecraft3src5world5World16mark__all__dirty(self) {
  let _tmp = 0;
  while (true) {
    const cz = _tmp;
    if (cz < 7) {
      let _tmp$2 = 0;
      while (true) {
        const cx = _tmp$2;
        if (cx < 7) {
          _M0MP49hoskinson11selunecraft3src5world5World18mark__chunk__dirty(self, cx, cz);
          _tmp$2 = cx + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = cz + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5World11world__hash(self) {
  let h = BigInt.asUintN(64, 14695981039346656037n ^ self.seed);
  const _bind = self.chunks;
  const _bind$2 = _bind.len;
  const _bind$3 = _bind.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind$2) {
      const ch = _bind$3[_];
      let _tmp$2 = 0;
      while (true) {
        const i = _tmp$2;
        if (i < 12288) {
          const _tmp$3 = h;
          const _tmp$4 = ch.blocks;
          const _p = i >>> 0 < _tmp$4.length ? _tmp$4[i] : $oob();
          h = BigInt.asUintN(64, BigInt.asUintN(64, _tmp$3 ^ BigInt.asUintN(64, BigInt(_p))) * _M0MP49hoskinson11selunecraft3src5world5World11world__hashN5primeS3187);
          const _tmp$5 = h;
          const _tmp$6 = ch.meta;
          const _p$2 = i >>> 0 < _tmp$6.length ? _tmp$6[i] : $oob();
          h = BigInt.asUintN(64, BigInt.asUintN(64, _tmp$5 ^ BigInt.asUintN(64, BigInt(_p$2))) * _M0MP49hoskinson11selunecraft3src5world5World11world__hashN5primeS3187);
          _tmp$2 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return h;
}
function _M0MP49hoskinson11selunecraft3src5world10Xorshift6412next__double(self) {
  const top = BigInt.asUintN(64, BigInt.asUintN(64, _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__u64(self)) >> BigInt(11 & 63));
  return $f64_convert_i64_u(BigInt.asUintN(64, top)) / 9007199254740992;
}
function _M0MP49hoskinson11selunecraft3src5world5World15get__max__light(self, x, y, z) {
  const bl = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(self, x, y, z);
  const sl = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(self, x, y, z);
  return bl > sl ? bl : sl;
}
function _M0MP49hoskinson11selunecraft3src5world5World21defer__falling__block(self, ev) {
  _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, ev.x, ev.y, ev.z, ev.block_id, ev.meta);
  _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, ev.x, ev.y, ev.z);
}
function _M0MP49hoskinson11selunecraft3src5world5World18water__has__feeder(self, x, y, z, level) {
  if ((y + 1 | 0) < 48 && _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y + 1 | 0, z) === 5) {
    return true;
  }
  let dirs_buf = [_M0MP49hoskinson11selunecraft3src5world5World18water__has__feederN5tupleS3208, _M0MP49hoskinson11selunecraft3src5world5World18water__has__feederN5tupleS3209, _M0MP49hoskinson11selunecraft3src5world5World18water__has__feederN5tupleS3210, _M0MP49hoskinson11selunecraft3src5world5World18water__has__feederN5tupleS3211];
  let dirs_len = 4;
  const _bind = dirs_len;
  const _bind$2 = dirs_buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const d = _bind$2[_];
      const nx = x + d._0 | 0;
      const nz = z + d._1 | 0;
      if (_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, nx, y, nz) === 5) {
        const nlv = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, nx, y, nz) & 7;
        if (nlv < level) {
          return true;
        }
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0MP49hoskinson11selunecraft3src5world5World20step__block__updates(self) {
  const falls = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src5world17FallingBlockSpawnE([], 0);
  let processed = 0;
  while (true) {
    if (processed < 512 && self.update_head < self.update_queue.len) {
      const _bind = self.update_queue;
      const _bind$2 = self.update_head;
      if (_bind$2 < 0 || _bind$2 >= _bind.len) {
        $panic();
      }
      const p = _bind.buf[_bind$2];
      self.update_head = self.update_head + 1 | 0;
      _M0MPB3Map6removeGibE(self.update_queued, p);
      processed = processed + 1 | 0;
      const x = p & 127;
      const z = p >> 7 & 127;
      const y = p >> 14;
      const id = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y, z);
      if (id === 4 || id === 27) {
        if (y > 1) {
          const below = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y - 1 | 0, z);
          if (below === 0 || below === 5) {
            const meta = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y, z);
            _M0MP49hoskinson11selunecraft3src5world5World10set__block(self, x, y, z, 0);
            _M0MPC15array5Array4pushGUiiEE(falls, new _M0TP49hoskinson11selunecraft3src5world17FallingBlockSpawn(x, y, z, id, meta));
            _M0MP49hoskinson11selunecraft3src5world5World23schedule__block__update(self, x, y + 1 | 0, z);
          }
        }
      } else {
        if (id === 5) {
          const level = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y, z) & 7;
          if (level > 0 && !_M0MP49hoskinson11selunecraft3src5world5World18water__has__feeder(self, x, y, z, level)) {
            if (level >= 7) {
              _M0MP49hoskinson11selunecraft3src5world5World10set__block(self, x, y, z, 0);
            } else {
              _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, x, y, z, 5, level + 1 | 0);
            }
            continue;
          }
          if (y > 1) {
            const below = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y - 1 | 0, z);
            if (below === 0) {
              _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, x, y - 1 | 0, z, 5, 1);
              continue;
            } else {
              if (below === 5 && (_M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, x, y - 1 | 0, z) & 7) > 1) {
                _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, x, y - 1 | 0, z, 5, 1);
                continue;
              }
            }
          }
          if (level < 7) {
            const can_spread_horiz = level === 0 || (y <= 0 || _M0FP49hoskinson11selunecraft3src5world16block__is__solid(_M0MP49hoskinson11selunecraft3src5world5World10get__block(self, x, y - 1 | 0, z)));
            if (can_spread_horiz) {
              const next_lv = level + 1 | 0;
              let dirs_buf = [_M0MP49hoskinson11selunecraft3src5world5World20step__block__updatesN5tupleS3227, _M0MP49hoskinson11selunecraft3src5world5World20step__block__updatesN5tupleS3228, _M0MP49hoskinson11selunecraft3src5world5World20step__block__updatesN5tupleS3229, _M0MP49hoskinson11selunecraft3src5world5World20step__block__updatesN5tupleS3230];
              let dirs_len = 4;
              const _bind$3 = dirs_len;
              const _bind$4 = dirs_buf;
              let _tmp = 0;
              while (true) {
                const _ = _tmp;
                if (_ < _bind$3) {
                  const d = _bind$4[_];
                  _L: {
                    const nx = x + d._0 | 0;
                    const nz = z + d._1 | 0;
                    if (nx < 0 || (nx >= 112 || (nz < 0 || nz >= 112))) {
                      break _L;
                    }
                    const nb = _M0MP49hoskinson11selunecraft3src5world5World10get__block(self, nx, y, nz);
                    if (nb === 0) {
                      _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, nx, y, nz, 5, next_lv);
                    } else {
                      if (nb === 5) {
                        const nlv = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(self, nx, y, nz) & 7;
                        if (nlv > next_lv) {
                          _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(self, nx, y, nz, 5, next_lv);
                        }
                      }
                    }
                    break _L;
                  }
                  _tmp = _ + 1 | 0;
                  continue;
                } else {
                  break;
                }
              }
            }
          }
        }
      }
      continue;
    } else {
      break;
    }
  }
  if (self.update_head >= self.update_queue.len) {
    _M0MPC15array5Array5clearGiE(self.update_queue);
    self.update_head = 0;
  } else {
    if (self.update_head >= 1024 && (Math.imul(self.update_head, 2) | 0) >= self.update_queue.len) {
      const rem = new _M0TPB5ArrayGiE([], 0);
      const _bind = self.update_head;
      const _bind$2 = self.update_queue.len;
      let _tmp = _bind;
      while (true) {
        const i = _tmp;
        if (i < _bind$2) {
          const _bind$3 = self.update_queue;
          if (i < 0 || i >= _bind$3.len) {
            $panic();
          }
          _M0MPC15array5Array4pushGiE(rem, _bind$3.buf[i]);
          _tmp = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _M0MPC15array5Array5clearGiE(self.update_queue);
      const _bind$3 = rem.len;
      const _bind$4 = rem.buf;
      let _tmp$2 = 0;
      while (true) {
        const _ = _tmp$2;
        if (_ < _bind$3) {
          const v = _bind$4[_];
          _M0MPC15array5Array4pushGiE(self.update_queue, v);
          _tmp$2 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      self.update_head = 0;
    }
  }
  return { _0: processed, _1: falls };
}
function _M0FP49hoskinson11selunecraft3src5world17block__is__cutout(id) {
  return id === 7 || (id === 25 || (id === 21 || (id === 22 || (id === 29 || id === 30))));
}
function _M0FP49hoskinson11selunecraft3src5world19block__is__emissive(id) {
  return id === 10 || (id === 11 || (id === 21 || id === 28));
}
function _M0FP49hoskinson11selunecraft3src5world20block__is__breakable(id) {
  return id > 0 && (id <= 31 && (id !== 12 && id !== 5));
}
function _M0FP49hoskinson11selunecraft3src5world19block__hardness__ms(id) {
  switch (id) {
    case 0: {
      return 0;
    }
    case 1: {
      return 750;
    }
    case 2: {
      return 650;
    }
    case 3: {
      return 3000;
    }
    case 4: {
      return 600;
    }
    case 5: {
      return 0;
    }
    case 6: {
      return 2000;
    }
    case 7: {
      return 350;
    }
    case 8: {
      return 3200;
    }
    case 9: {
      return 450;
    }
    case 10: {
      return 1200;
    }
    case 11: {
      return 6000;
    }
    case 12: {
      return 0;
    }
    case 13: {
      return 3000;
    }
    case 14: {
      return 1600;
    }
    case 15: {
      return 3200;
    }
    case 16: {
      return 4000;
    }
    case 17: {
      return 5000;
    }
    case 18: {
      return 1800;
    }
    case 19: {
      return 3200;
    }
    case 20: {
      return 1800;
    }
    case 21: {
      return 200;
    }
    case 22: {
      return 1800;
    }
    case 23: {
      return 500;
    }
    case 24: {
      return 2000;
    }
    case 25: {
      return 350;
    }
    case 26: {
      return 2400;
    }
    case 27: {
      return 600;
    }
    case 28: {
      return 500;
    }
    case 29: {
      return 150;
    }
    case 30: {
      return 200;
    }
    case 31: {
      return 800;
    }
    default: {
      return 1000;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src5world16block__min__tier(id) {
  switch (id) {
    case 3: {
      return 1;
    }
    case 8: {
      return 1;
    }
    case 13: {
      return 1;
    }
    case 15: {
      return 1;
    }
    case 19: {
      return 1;
    }
    case 26: {
      return 1;
    }
    case 16: {
      return 2;
    }
    case 11: {
      return 3;
    }
    case 17: {
      return 3;
    }
    default: {
      return 0;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src5world28block__preferred__tool__kind(id) {
  switch (id) {
    case 3: {
      return 1;
    }
    case 8: {
      return 1;
    }
    case 10: {
      return 1;
    }
    case 11: {
      return 1;
    }
    case 13: {
      return 1;
    }
    case 15: {
      return 1;
    }
    case 16: {
      return 1;
    }
    case 17: {
      return 1;
    }
    case 19: {
      return 1;
    }
    case 26: {
      return 1;
    }
    case 6: {
      return 2;
    }
    case 14: {
      return 2;
    }
    case 18: {
      return 2;
    }
    case 20: {
      return 2;
    }
    case 22: {
      return 2;
    }
    case 24: {
      return 2;
    }
    case 1: {
      return 3;
    }
    case 2: {
      return 3;
    }
    case 4: {
      return 3;
    }
    case 23: {
      return 3;
    }
    case 27: {
      return 3;
    }
    default: {
      return 0;
    }
  }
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
    case 13: {
      return "Cobblestone";
    }
    case 14: {
      return "Moonwood Planks";
    }
    case 15: {
      return "Coal Ore";
    }
    case 16: {
      return "Iron Ore";
    }
    case 17: {
      return "Moonsteel Ore";
    }
    case 18: {
      return "Moonstone Crafting Table";
    }
    case 19: {
      return "Silverfire Furnace";
    }
    case 20: {
      return "Moonstone Chest";
    }
    case 21: {
      return "Torch";
    }
    case 22: {
      return "Moonwood Door";
    }
    case 23: {
      return "Snow";
    }
    case 24: {
      return "Silverpine Log";
    }
    case 25: {
      return "Silverpine Leaves";
    }
    case 26: {
      return "Starlight Sandstone";
    }
    case 27: {
      return "Starlight Sand";
    }
    case 28: {
      return "Glow Cactus";
    }
    case 29: {
      return "Moonflower";
    }
    case 30: {
      return "Starroot";
    }
    case 31: {
      return "Glow Wool";
    }
    default: {
      return "Unknown";
    }
  }
}
function _M0MP49hoskinson11selunecraft3src5world5Biome4name(self) {
  switch (self) {
    case 0: {
      return "Moonmeadow";
    }
    case 1: {
      return "Silverpine Highlands";
    }
    default: {
      return "Starlight Canyon";
    }
  }
}
function _M0FPC14math3sin(_tmp) {
  return Math.sin(_tmp);
}
function _M0FPC14math3cos(_tmp) {
  return Math.cos(_tmp);
}
function _M0FPC14math5atan2(_tmp, _tmp$2) {
  return Math.atan2(_tmp, _tmp$2);
}
function _M0FP49hoskinson11selunecraft3src7physics15look__direction(yaw, pitch) {
  const cp = _M0FPC14math3cos(pitch);
  return { _0: _M0FPC14math3sin(yaw) * cp, _1: _M0FPC14math3sin(pitch), _2: _M0FPC14math3cos(yaw) * cp };
}
function _M0FP49hoskinson11selunecraft3src7physics14raycast__voxel(world, ox, oy, oz, dx, dy, dz, max_dist) {
  const len = Math.sqrt(dx * dx + dy * dy + dz * dz);
  if (len < 1e-12 || max_dist <= 0) {
    return _M0FP49hoskinson11selunecraft3src7physics9ray__missN6recordS3283;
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
  return _M0FP49hoskinson11selunecraft3src7physics9ray__missN6recordS3283;
}
function _M0FP49hoskinson11selunecraft3src7physics15raycast__player(world, player, max_dist) {
  const _bind = _M0FP49hoskinson11selunecraft3src7physics15look__direction(player.yaw, player.pitch);
  const _dx = _bind._0;
  const _dy = _bind._1;
  const _dz = _bind._2;
  return _M0FP49hoskinson11selunecraft3src7physics14raycast__voxel(world, player.x, player.y + 1.52, player.z, _dx, _dy, _dz, max_dist);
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
  const lv = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(world, bx, wy, bz) & 7;
  const top = 0.88 - (lv + 0) * 0.1;
  const surf = top < 0.15 ? 0.15 : top;
  return eye_y < wy + 0 + surf;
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
  return new _M0TP49hoskinson11selunecraft3src7physics6Player(56.5, spawn_y, 56.5, 0, 0, 0, 0, -0.15, false, in_w, eye_w, false, false, false, 0, 0, 0, spawn_y, 0, 0);
}
function _M0MP49hoskinson11selunecraft3src7physics6Player16reset__to__spawn(self, world) {
  const sy = _M0MP49hoskinson11selunecraft3src5world5World13spawn__height(world, 56, 56);
  const spawn_y = sy < 1 ? 1.1 : sy + 0 + 0.1;
  self.x = 56.5;
  self.y = spawn_y;
  self.z = 56.5;
  self.vx = 0;
  self.vy = 0;
  self.vz = 0;
  self.yaw = 0;
  self.pitch = -0.15;
  self.on_ground = false;
  self.in_water = _M0FP49hoskinson11selunecraft3src7physics21player__is__in__water(world, 56.5, spawn_y, 56.5);
  self.eye_in_water = _M0FP49hoskinson11selunecraft3src7physics22player__eye__in__water(world, 56.5, spawn_y, 56.5);
  self.flying = false;
  self.sprinting = false;
  self.sneaking = false;
  self.highest_air_y = spawn_y;
  self.fall_distance = 0;
  self.last_landed_fall = 0;
}
function _M0FP49hoskinson11selunecraft3src7physics21aabb__collides__world(world, x, y, z, half_w, height) {
  const min_bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(x - half_w + 0.0001));
  const max_bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(x + half_w - 0.0001));
  const min_by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(y + 0.0001));
  const max_by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(y + height - 0.0001));
  const min_bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(z - half_w + 0.0001));
  const max_bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(z + half_w - 0.0001));
  let _tmp = min_by;
  while (true) {
    const by = _tmp;
    if (by <= max_by) {
      _L: {
        if (by < 0 || by >= 48) {
          break _L;
        }
        let _tmp$2 = min_bz;
        while (true) {
          const bz = _tmp$2;
          if (bz <= max_bz) {
            let _tmp$3 = min_bx;
            while (true) {
              const bx = _tmp$3;
              if (bx <= max_bx) {
                if (_M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, bx, by, bz)) {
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
        break _L;
      }
      _tmp = by + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, x, y, z) {
  return _M0FP49hoskinson11selunecraft3src7physics21aabb__collides__world(world, x, y, z, 0.3, 1.7);
}
function _M0FP49hoskinson11selunecraft3src7physics27feet__has__solid__at__layer(world, x, by, z) {
  if (by < 0 || by >= 48) {
    return false;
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
          if (_M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, bx, by, bz)) {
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
  const target_x = player.x + dx;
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
    player.x = bx + 0 - 0.3 - 0.0001;
  } else {
    const bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_x - 0.3 + 0.0001));
    player.x = (bx + 1 | 0) + 0 + 0.3 + 0.0001;
  }
  player.vx = 0;
}
function _M0FP49hoskinson11selunecraft3src7physics13move__axis__z(world, player, dz, allow_step, sneak_guard) {
  if (dz === 0) {
    return undefined;
  }
  const target_z = player.z + dz;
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
    player.z = bz + 0 - 0.3 - 0.0001;
  } else {
    const bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_z - 0.3 + 0.0001));
    player.z = (bz + 1 | 0) + 0 + 0.3 + 0.0001;
  }
  player.vz = 0;
}
function _M0FP49hoskinson11selunecraft3src7physics13move__axis__y(world, player, dy) {
  if (dy === 0) {
    player.on_ground = _M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, player.y - 0.02, player.z);
    return undefined;
  }
  const max_y = 48 + 0 + 16;
  const raw_y = player.y + dy;
  const target_y = raw_y > max_y ? max_y : raw_y;
  if (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__solid(world, player.x, target_y, player.z)) {
    player.y = target_y;
    player.on_ground = false;
    return undefined;
  }
  if (dy < 0) {
    const by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_y + 0.0001));
    player.y = (by + 1 | 0) + 0;
    player.vy = 0;
    player.on_ground = true;
    return;
  } else {
    const by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(target_y + 1.7 - 0.0001));
    player.y = by + 0 - 1.7 - 0.0001;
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
  player.last_landed_fall = 0;
  const was_on_ground = player.on_ground;
  player.in_water = _M0FP49hoskinson11selunecraft3src7physics21player__is__in__water(world, player.x, player.y, player.z);
  player.eye_in_water = _M0FP49hoskinson11selunecraft3src7physics22player__eye__in__water(world, player.x, player.y, player.z);
  if (player.in_water || player.flying) {
    player.highest_air_y = player.y;
    player.fall_distance = 0;
  }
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
  player.in_water = _M0FP49hoskinson11selunecraft3src7physics21player__is__in__water(world, player.x, player.y, player.z);
  player.eye_in_water = _M0FP49hoskinson11selunecraft3src7physics22player__eye__in__water(world, player.x, player.y, player.z);
  if (player.in_water || player.flying) {
    player.highest_air_y = player.y;
    player.fall_distance = 0;
    player.last_landed_fall = 0;
    return;
  } else {
    if (player.on_ground) {
      if (!was_on_ground) {
        const drop = player.highest_air_y - player.y;
        if (drop > 0) {
          player.last_landed_fall = drop;
        }
      }
      player.highest_air_y = player.y;
      player.fall_distance = 0;
      return;
    } else {
      if (player.y > player.highest_air_y) {
        player.highest_air_y = player.y;
      }
      const cur_drop = player.highest_air_y - player.y;
      player.fall_distance = cur_drop > 0 ? cur_drop : 0;
      return;
    }
  }
}
function _M0FP59hoskinson11selunecraft3src8survival6kernel13apply__damage(health, dmg) {
  if (dmg >= health) {
    return 0;
  } else {
    const _p = health - dmg | 0;
    return _p < 0 ? 0 : _p > 20 ? 20 : _p;
  }
}
function _M0FP59hoskinson11selunecraft3src8survival6kernel11apply__food(hunger, food) {
  if (food >= (20 - hunger | 0)) {
    return 20;
  } else {
    const _p = hunger + food | 0;
    return _p < 0 ? 0 : _p > 20 ? 20 : _p;
  }
}
function _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(a, b, max) {
  const total = a + b | 0;
  return total <= max ? { _0: total, _1: 0 } : { _0: max, _1: total - max | 0 };
}
function _M0FP59hoskinson11selunecraft3src8survival6kernel12split__stack(count) {
  const take = (count + 1 | 0) / 2 | 0;
  return { _0: take, _1: count - take | 0 };
}
function _M0FP59hoskinson11selunecraft3src8survival6kernel8transfer(src, dst, amount, max_stack) {
  const room = max_stack - dst | 0;
  const avail = amount < src ? amount : src;
  const moved = avail < room ? avail : room;
  return { _0: src - moved | 0, _1: dst + moved | 0 };
}
function _M0FP59hoskinson11selunecraft3src8survival6kernel13furnace__tick(f_in, f_fuel, f_out, burn_left_ms, progress_ms, dt_ms, fuel_burn_ms) {
  let fuel;
  let burn;
  _L: {
    if (burn_left_ms === 0) {
      if (f_fuel > 0 && (fuel_burn_ms > 0 && (f_in > 0 && f_out < 64))) {
        fuel = f_fuel - 1 | 0;
        burn = fuel_burn_ms;
        break _L;
      } else {
        fuel = f_fuel;
        burn = 0;
        break _L;
      }
    } else {
      fuel = f_fuel;
      burn = burn_left_ms;
      break _L;
    }
  }
  if (burn === 0) {
    return { _0: f_in, _1: fuel, _2: f_out, _3: 0, _4: 0, _5: 0 };
  } else {
    const step = dt_ms < burn ? dt_ms : burn;
    const rem_burn = burn - step | 0;
    if (f_in > 0 && f_out < 64) {
      const next_p = progress_ms + step | 0;
      if (next_p >= 10000) {
        const new_in = f_in - 1 | 0;
        const new_out = f_out + 1 | 0;
        const rem_p = new_in > 0 && new_out < 64 ? next_p - 10000 | 0 : 0;
        return { _0: new_in, _1: fuel, _2: new_out, _3: rem_burn, _4: rem_p, _5: 1 };
      } else {
        return { _0: f_in, _1: fuel, _2: f_out, _3: rem_burn, _4: next_p, _5: 0 };
      }
    } else {
      return { _0: f_in, _1: fuel, _2: f_out, _3: rem_burn, _4: 0, _5: 0 };
    }
  }
}
function _M0IP49hoskinson11selunecraft3src8survival12FurnaceStatePB2Eq5equal(_x_638, _x_639) {
  if (_x_638 === 0) {
    if (_x_639 === 0) {
      return true;
    } else {
      return false;
    }
  } else {
    if (_x_639 === 1) {
      return true;
    } else {
      return false;
    }
  }
}
function _M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_x_572, _x_573) {
  switch (_x_572) {
    case 0: {
      if (_x_573 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_573 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_573 === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_573 === 3) {
        return true;
      } else {
        return false;
      }
    }
    case 4: {
      if (_x_573 === 4) {
        return true;
      } else {
        return false;
      }
    }
    case 5: {
      if (_x_573 === 5) {
        return true;
      } else {
        return false;
      }
    }
    case 6: {
      if (_x_573 === 6) {
        return true;
      } else {
        return false;
      }
    }
    case 7: {
      if (_x_573 === 7) {
        return true;
      } else {
        return false;
      }
    }
    case 8: {
      if (_x_573 === 8) {
        return true;
      } else {
        return false;
      }
    }
    case 9: {
      if (_x_573 === 9) {
        return true;
      } else {
        return false;
      }
    }
    case 10: {
      if (_x_573 === 10) {
        return true;
      } else {
        return false;
      }
    }
    case 11: {
      if (_x_573 === 11) {
        return true;
      } else {
        return false;
      }
    }
    case 12: {
      if (_x_573 === 12) {
        return true;
      } else {
        return false;
      }
    }
    case 13: {
      if (_x_573 === 13) {
        return true;
      } else {
        return false;
      }
    }
    case 14: {
      if (_x_573 === 14) {
        return true;
      } else {
        return false;
      }
    }
    case 15: {
      if (_x_573 === 15) {
        return true;
      } else {
        return false;
      }
    }
    case 16: {
      if (_x_573 === 16) {
        return true;
      } else {
        return false;
      }
    }
    case 17: {
      if (_x_573 === 17) {
        return true;
      } else {
        return false;
      }
    }
    case 18: {
      if (_x_573 === 18) {
        return true;
      } else {
        return false;
      }
    }
    case 19: {
      if (_x_573 === 19) {
        return true;
      } else {
        return false;
      }
    }
    case 20: {
      if (_x_573 === 20) {
        return true;
      } else {
        return false;
      }
    }
    case 21: {
      if (_x_573 === 21) {
        return true;
      } else {
        return false;
      }
    }
    case 22: {
      if (_x_573 === 22) {
        return true;
      } else {
        return false;
      }
    }
    case 23: {
      if (_x_573 === 23) {
        return true;
      } else {
        return false;
      }
    }
    case 24: {
      if (_x_573 === 24) {
        return true;
      } else {
        return false;
      }
    }
    case 25: {
      if (_x_573 === 25) {
        return true;
      } else {
        return false;
      }
    }
    case 26: {
      if (_x_573 === 26) {
        return true;
      } else {
        return false;
      }
    }
    case 27: {
      if (_x_573 === 27) {
        return true;
      } else {
        return false;
      }
    }
    case 28: {
      if (_x_573 === 28) {
        return true;
      } else {
        return false;
      }
    }
    case 29: {
      if (_x_573 === 29) {
        return true;
      } else {
        return false;
      }
    }
    case 30: {
      if (_x_573 === 30) {
        return true;
      } else {
        return false;
      }
    }
    case 31: {
      if (_x_573 === 31) {
        return true;
      } else {
        return false;
      }
    }
    case 32: {
      if (_x_573 === 32) {
        return true;
      } else {
        return false;
      }
    }
    case 33: {
      if (_x_573 === 33) {
        return true;
      } else {
        return false;
      }
    }
    case 34: {
      if (_x_573 === 34) {
        return true;
      } else {
        return false;
      }
    }
    case 35: {
      if (_x_573 === 35) {
        return true;
      } else {
        return false;
      }
    }
    case 36: {
      if (_x_573 === 36) {
        return true;
      } else {
        return false;
      }
    }
    case 37: {
      if (_x_573 === 37) {
        return true;
      } else {
        return false;
      }
    }
    case 38: {
      if (_x_573 === 38) {
        return true;
      } else {
        return false;
      }
    }
    case 39: {
      if (_x_573 === 39) {
        return true;
      } else {
        return false;
      }
    }
    case 40: {
      if (_x_573 === 40) {
        return true;
      } else {
        return false;
      }
    }
    case 41: {
      if (_x_573 === 41) {
        return true;
      } else {
        return false;
      }
    }
    case 42: {
      if (_x_573 === 42) {
        return true;
      } else {
        return false;
      }
    }
    case 43: {
      if (_x_573 === 43) {
        return true;
      } else {
        return false;
      }
    }
    case 44: {
      if (_x_573 === 44) {
        return true;
      } else {
        return false;
      }
    }
    case 45: {
      if (_x_573 === 45) {
        return true;
      } else {
        return false;
      }
    }
    case 46: {
      if (_x_573 === 46) {
        return true;
      } else {
        return false;
      }
    }
    case 47: {
      if (_x_573 === 47) {
        return true;
      } else {
        return false;
      }
    }
    case 48: {
      if (_x_573 === 48) {
        return true;
      } else {
        return false;
      }
    }
    case 49: {
      if (_x_573 === 49) {
        return true;
      } else {
        return false;
      }
    }
    case 50: {
      if (_x_573 === 50) {
        return true;
      } else {
        return false;
      }
    }
    case 51: {
      if (_x_573 === 51) {
        return true;
      } else {
        return false;
      }
    }
    case 52: {
      if (_x_573 === 52) {
        return true;
      } else {
        return false;
      }
    }
    case 53: {
      if (_x_573 === 53) {
        return true;
      } else {
        return false;
      }
    }
    case 54: {
      if (_x_573 === 54) {
        return true;
      } else {
        return false;
      }
    }
    case 55: {
      if (_x_573 === 55) {
        return true;
      } else {
        return false;
      }
    }
    case 56: {
      if (_x_573 === 56) {
        return true;
      } else {
        return false;
      }
    }
    case 57: {
      if (_x_573 === 57) {
        return true;
      } else {
        return false;
      }
    }
    case 58: {
      if (_x_573 === 58) {
        return true;
      } else {
        return false;
      }
    }
    case 59: {
      if (_x_573 === 59) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_573 === 60) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP49hoskinson11selunecraft3src8survival8GameModePB2Eq5equal(_x_566, _x_567) {
  if (_x_566 === 0) {
    if (_x_567 === 0) {
      return true;
    } else {
      return false;
    }
  } else {
    if (_x_567 === 1) {
      return true;
    } else {
      return false;
    }
  }
}
function _M0IP49hoskinson11selunecraft3src8survival8BlockPosPB4Hash13hash__combine(_x_554, _x_555) {
  _M0IPC13int3IntPB4Hash13hash__combine(_x_554.x, _x_555);
  _M0IPC13int3IntPB4Hash13hash__combine(_x_554.y, _x_555);
  _M0IPC13int3IntPB4Hash13hash__combine(_x_554.z, _x_555);
}
function _M0MP49hoskinson11selunecraft3src8survival6Vitals3new() {
  return new _M0TP49hoskinson11selunecraft3src8survival6Vitals(20, 20, 10, false, "", 0, 0, 0, 0, 0, 0);
}
function _M0FP49hoskinson11selunecraft3src8survival19mode__takes__damage(mode) {
  if (mode === 0) {
    return true;
  } else {
    return false;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6Vitals14damage_2einner(self, amount, cause, mode, bypass_creative) {
  if (self.dead || amount <= 0) {
    return false;
  }
  if (!bypass_creative && !_M0FP49hoskinson11selunecraft3src8survival19mode__takes__damage(mode)) {
    return false;
  }
  const _p = self.health;
  const cur = _p < 0 ? 0 : _p > 20 ? 20 : _p;
  const next = _M0FP59hoskinson11selunecraft3src8survival6kernel13apply__damage(cur, amount);
  self.health = next;
  if (next === 0) {
    self.dead = true;
    self.death_cause = cause;
  }
  return next < cur;
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId11food__value(self) {
  switch (self) {
    case 41: {
      return 6;
    }
    case 42: {
      return 2;
    }
    case 44: {
      return 5;
    }
    case 40: {
      return 2;
    }
    case 43: {
      return 1;
    }
    default: {
      return 0;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6Vitals3eat(self, item) {
  const food = _M0MP49hoskinson11selunecraft3src8survival6ItemId11food__value(item);
  if (self.dead || (food <= 0 || self.hunger >= 20)) {
    return false;
  }
  const _p = self.hunger;
  const cur = _p < 0 ? 0 : _p > 20 ? 20 : _p;
  self.hunger = _M0FP59hoskinson11selunecraft3src8survival6kernel11apply__food(cur, food);
  return true;
}
function _M0MP49hoskinson11selunecraft3src8survival6Vitals7respawn(self, player, world) {
  self.health = 20;
  self.hunger = 20;
  self.oxygen = 10;
  self.dead = false;
  self.death_cause = "";
  self.hunger_timer_ms = 0;
  self.regen_timer_ms = 0;
  self.starve_timer_ms = 0;
  self.oxygen_drain_ms = 0;
  self.oxygen_refill_ms = 0;
  self.drown_timer_ms = 0;
  _M0MP49hoskinson11selunecraft3src7physics6Player16reset__to__spawn(player, world);
}
function _M0FP49hoskinson11selunecraft3src8survival29difficulty__starvation__floor(diff) {
  if (diff === 0) {
    return 1;
  } else {
    return 0;
  }
}
function _M0FP49hoskinson11selunecraft3src8survival20mode__drains__hunger(mode) {
  if (mode === 0) {
    return true;
  } else {
    return false;
  }
}
function _M0FP49hoskinson11selunecraft3src8survival19mode__drops__blocks(mode) {
  if (mode === 0) {
    return true;
  } else {
    return false;
  }
}
function _M0FP49hoskinson11selunecraft3src8survival20mode__void__death__y(mode) {
  if (mode === 0) {
    return -16;
  } else {
    return -64;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory21drain__all__as__drops(self, x, y, z) {
  const drops = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 36) {
      const _tmp$2 = self.slots;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind.$tag === 1) {
        const _Stack = _bind;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        const _tmp$3 = self.slots;
        if (i >>> 0 < _tmp$3.length) {
          _tmp$3[i] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        } else {
          $oob();
        }
        _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, _c, _d, x, y, z));
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind = self.cursor;
  if (_bind.$tag === 1) {
    const _Stack = _bind;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _d = _Stack._2;
    self.cursor = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
    _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, _c, _d, x, y, z));
  }
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < 9) {
      const _tmp$3 = self.craft_grid;
      const _bind$2 = i >>> 0 < _tmp$3.length ? _tmp$3[i] : $oob();
      if (_bind$2.$tag === 1) {
        const _Stack = _bind$2;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        const _tmp$4 = self.craft_grid;
        if (i >>> 0 < _tmp$4.length) {
          _tmp$4[i] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        } else {
          $oob();
        }
        _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, _c, _d, x, y, z));
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return drops;
}
function _M0MP49hoskinson11selunecraft3src8survival6Vitals12step_2einner(self, dt_ms, mode, diff, player, inv, is_active) {
  if (self.dead || dt_ms <= 0) {
    return { _0: false, _1: new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0) };
  }
  let hurt = false;
  if (player.y < _M0FP49hoskinson11selunecraft3src8survival20mode__void__death__y(mode)) {
    _M0MP49hoskinson11selunecraft3src8survival6Vitals14damage_2einner(self, 20, "Fell into the Astral Void", mode, true);
    hurt = true;
  }
  if (!self.dead && _M0FP49hoskinson11selunecraft3src8survival19mode__takes__damage(mode)) {
    if (player.last_landed_fall > 0) {
      const fall_dmg = _M0MPC16double6Double7to__int(_M0FPC16double5floor(player.last_landed_fall)) - 3 | 0;
      if (fall_dmg > 0) {
        if (_M0MP49hoskinson11selunecraft3src8survival6Vitals14damage_2einner(self, fall_dmg, "Fell from a high place", mode, false)) {
          hurt = true;
        }
      }
    }
  }
  if (!self.dead && _M0FP49hoskinson11selunecraft3src8survival20mode__drains__hunger(mode)) {
    if (is_active) {
      const rate = player.sprinting ? Math.imul(dt_ms, 2) | 0 : dt_ms;
      self.hunger_timer_ms = self.hunger_timer_ms + rate | 0;
      while (true) {
        if (self.hunger_timer_ms >= 40000) {
          self.hunger_timer_ms = self.hunger_timer_ms - 40000 | 0;
          if (self.hunger > 0) {
            const _p = self.hunger - 1 | 0;
            self.hunger = _p < 0 ? 0 : _p > 20 ? 20 : _p;
          }
          continue;
        } else {
          break;
        }
      }
    }
    if (self.hunger >= 18 && (self.health < 20 && self.health > 0)) {
      self.regen_timer_ms = self.regen_timer_ms + dt_ms | 0;
      while (true) {
        if (self.regen_timer_ms >= 4000 && self.health < 20) {
          self.regen_timer_ms = self.regen_timer_ms - 4000 | 0;
          const _p = self.health + 1 | 0;
          self.health = _p < 0 ? 0 : _p > 20 ? 20 : _p;
          continue;
        } else {
          break;
        }
      }
    } else {
      self.regen_timer_ms = 0;
    }
    if (self.hunger === 0 && self.health > 0) {
      const floor_hp = _M0FP49hoskinson11selunecraft3src8survival29difficulty__starvation__floor(diff);
      self.starve_timer_ms = self.starve_timer_ms + dt_ms | 0;
      while (true) {
        if (self.starve_timer_ms >= 4000 && !self.dead) {
          self.starve_timer_ms = self.starve_timer_ms - 4000 | 0;
          if (self.health > floor_hp) {
            if (_M0MP49hoskinson11selunecraft3src8survival6Vitals14damage_2einner(self, 1, "Starved to death", mode, false)) {
              hurt = true;
            }
          }
          continue;
        } else {
          break;
        }
      }
    } else {
      self.starve_timer_ms = 0;
    }
  } else {
    if (!self.dead) {
      self.hunger = 20;
      self.oxygen = 10;
    }
  }
  if (!self.dead && _M0FP49hoskinson11selunecraft3src8survival19mode__takes__damage(mode)) {
    if (player.eye_in_water) {
      self.oxygen_refill_ms = 0;
      let rem = dt_ms;
      if (self.oxygen > 0) {
        self.oxygen_drain_ms = self.oxygen_drain_ms + rem | 0;
        rem = 0;
        while (true) {
          if (self.oxygen_drain_ms >= 1000 && self.oxygen > 0) {
            self.oxygen_drain_ms = self.oxygen_drain_ms - 1000 | 0;
            self.oxygen = self.oxygen - 1 | 0;
            continue;
          } else {
            break;
          }
        }
        if (self.oxygen === 0 && self.oxygen_drain_ms > 0) {
          rem = self.oxygen_drain_ms;
          self.oxygen_drain_ms = 0;
        }
      }
      if (self.oxygen === 0 && rem > 0) {
        self.drown_timer_ms = self.drown_timer_ms + rem | 0;
        while (true) {
          if (self.drown_timer_ms >= 1000 && !self.dead) {
            self.drown_timer_ms = self.drown_timer_ms - 1000 | 0;
            if (_M0MP49hoskinson11selunecraft3src8survival6Vitals14damage_2einner(self, 2, "Drowned in Moonwater", mode, false)) {
              hurt = true;
            }
            continue;
          } else {
            break;
          }
        }
      }
    } else {
      self.oxygen_drain_ms = 0;
      self.drown_timer_ms = 0;
      if (self.oxygen < 10) {
        self.oxygen_refill_ms = self.oxygen_refill_ms + dt_ms | 0;
        while (true) {
          if (self.oxygen_refill_ms >= 200 && self.oxygen < 10) {
            self.oxygen_refill_ms = self.oxygen_refill_ms - 200 | 0;
            self.oxygen = self.oxygen + 1 | 0;
            continue;
          } else {
            break;
          }
        }
      }
    }
  }
  if (self.dead) {
    const drops = _M0FP49hoskinson11selunecraft3src8survival19mode__drops__blocks(mode) ? _M0MP49hoskinson11selunecraft3src8survival9Inventory21drain__all__as__drops(inv, player.x, player.y + 0.5, player.z) : new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
    return { _0: hurt, _1: drops };
  }
  return { _0: hurt, _1: new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0) };
}
function _M0FP49hoskinson11selunecraft3src8survival9wrap__tod(t) {
  if (t !== t || (t > _M0FPB18double__max__value || t < _M0FPB18double__min__value)) {
    return 0;
  }
  const frac = t - _M0FPC16double5floor(t);
  return frac < 0 ? frac + 1 : frac >= 1 ? 0 : frac;
}
function _M0MP49hoskinson11selunecraft3src8survival8SkyState11new_2einner(tod, lunar_phase) {
  const p = ((lunar_phase % 8 | 0) + 8 | 0) % 8 | 0;
  return new _M0TP49hoskinson11selunecraft3src8survival8SkyState(_M0FP49hoskinson11selunecraft3src8survival9wrap__tod(tod), p);
}
function _M0MP49hoskinson11selunecraft3src8survival8SkyState4step(self, dt_seconds) {
  if (dt_seconds <= 0 || (dt_seconds !== dt_seconds || (dt_seconds > _M0FPB18double__max__value || dt_seconds < _M0FPB18double__min__value))) {
    return undefined;
  }
  const raw = self.tod + dt_seconds / 1200;
  const wraps = _M0MPC16double6Double7to__int(_M0FPC16double5floor(raw));
  if (wraps > 0) {
    self.lunar_phase = (self.lunar_phase + wraps | 0) % 8 | 0;
  }
  const next = raw - (wraps + 0);
  if (next >= 0.999999999) {
    self.tod = 0;
    self.lunar_phase = (self.lunar_phase + 1 | 0) % 8 | 0;
    return;
  } else {
    if (next < 0) {
      self.tod = 0;
      return;
    } else {
      self.tod = next;
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival8SkyState11phase__name(self) {
  const _bind = ((self.lunar_phase % 8 | 0) + 8 | 0) % 8 | 0;
  switch (_bind) {
    case 0: {
      return "New Moon";
    }
    case 1: {
      return "Waxing Crescent";
    }
    case 2: {
      return "First Quarter";
    }
    case 3: {
      return "Waxing Gibbous";
    }
    case 4: {
      return "Full Selune";
    }
    case 5: {
      return "Waning Gibbous";
    }
    case 6: {
      return "Last Quarter";
    }
    default: {
      return "Waning Crescent";
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8survival24lunar__night__brightness(phase) {
  const _bind = ((phase % 8 | 0) + 8 | 0) % 8 | 0;
  switch (_bind) {
    case 0: {
      return 0.15;
    }
    case 1: {
      return 0.22;
    }
    case 7: {
      return 0.22;
    }
    case 2: {
      return 0.3;
    }
    case 6: {
      return 0.3;
    }
    case 3: {
      return 0.38;
    }
    case 5: {
      return 0.38;
    }
    default: {
      return 0.45;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8survival18lunar__spawn__mult(phase) {
  const _bind = ((phase % 8 | 0) + 8 | 0) % 8 | 0;
  switch (_bind) {
    case 0: {
      return 1.5;
    }
    case 1: {
      return 1.25;
    }
    case 7: {
      return 1.25;
    }
    case 2: {
      return 1;
    }
    case 6: {
      return 1;
    }
    case 3: {
      return 0.75;
    }
    case 5: {
      return 0.75;
    }
    default: {
      return 0.5;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival8SkyState17night__brightness(self) {
  return _M0FP49hoskinson11selunecraft3src8survival24lunar__night__brightness(self.lunar_phase);
}
function _M0MP49hoskinson11selunecraft3src8survival8SkyState11spawn__mult(self) {
  return _M0FP49hoskinson11selunecraft3src8survival18lunar__spawn__mult(self.lunar_phase);
}
function _M0MP49hoskinson11selunecraft3src8survival8SkyState8daylight(self) {
  const nb = _M0MP49hoskinson11selunecraft3src8survival8SkyState17night__brightness(self);
  const t = self.tod;
  const sun = t >= 0.05 && t <= 0.45 ? 1 : t > 0.45 && t < 0.55 ? 1 - (t - 0.45) / 0.1 : t >= 0.55 && t <= 0.95 ? 0 : t > 0.95 ? (t - 0.95) / 0.1 : 0.5 + t / 0.1;
  const sc = sun < 0 ? 0 : sun > 1 ? 1 : sun;
  return nb + (1 - nb) * sc;
}
function _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipe(id, mat, out) {
  return new _M0TP49hoskinson11selunecraft3src8survival6Recipe(id, new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(3, 3, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([mat, mat, mat, undefined, _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipeN6constrS3636, undefined, undefined, _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipeN6constrS3637, undefined], 9)), out, 1, true);
}
function _M0FP49hoskinson11selunecraft3src8survival11axe__recipe(id, mat, out) {
  return new _M0TP49hoskinson11selunecraft3src8survival6Recipe(id, new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(2, 3, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([mat, mat, mat, _M0FP49hoskinson11selunecraft3src8survival11axe__recipeN6constrS3641, undefined, _M0FP49hoskinson11selunecraft3src8survival11axe__recipeN6constrS3642], 6)), out, 1, true);
}
function _M0FP49hoskinson11selunecraft3src8survival14shovel__recipe(id, mat, out) {
  return new _M0TP49hoskinson11selunecraft3src8survival6Recipe(id, new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(1, 3, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([mat, _M0FP49hoskinson11selunecraft3src8survival14shovel__recipeN6constrS3646, _M0FP49hoskinson11selunecraft3src8survival14shovel__recipeN6constrS3647], 3)), out, 1, true);
}
function _M0FP49hoskinson11selunecraft3src8survival13sword__recipe(id, mat, out) {
  return new _M0TP49hoskinson11selunecraft3src8survival6Recipe(id, new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(1, 3, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([mat, mat, _M0FP49hoskinson11selunecraft3src8survival13sword__recipeN6constrS3651], 3)), out, 1, true);
}
function _M0FP49hoskinson11selunecraft3src8survival12all__recipes() {
  return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival6RecipeE([new _M0TP49hoskinson11selunecraft3src8survival6Recipe("planks_from_wood", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind9Shapeless(new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival6ItemIdE([4], 1)), 11, 4, false), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("planks_from_silverpine", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind9Shapeless(new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival6ItemIdE([21], 1)), 11, 4, false), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("sticks", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(1, 2, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3655, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3656], 2)), 29, 4, false), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("crafting_table", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(2, 2, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3657, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3658, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3659, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3660], 4)), 15, 1, false), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("torch", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(1, 2, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3661, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3662], 2)), 18, 4, false), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("furnace", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(3, 3, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3663, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3664, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3665, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3666, undefined, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3667, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3668, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3669, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3670], 9)), 16, 1, true), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("chest", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(3, 3, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3671, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3672, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3673, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3674, undefined, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3675, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3676, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3677, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3678], 9)), 17, 1, true), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("door", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(2, 3, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3679, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3680, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3681, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3682, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3683, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3684], 6)), 19, 3, true), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("lantern", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(3, 3, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([undefined, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3685, undefined, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3686, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3687, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3688, undefined, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3689, undefined], 9)), 8, 1, true), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("marble", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(2, 2, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3690, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3691, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3692, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3693], 4)), 6, 4, false), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("tears_crystal_block", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(2, 2, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3694, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3695, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3696, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3697], 4)), 9, 1, false), new _M0TP49hoskinson11selunecraft3src8survival6Recipe("torch_from_wisp", new _M0DTP49hoskinson11selunecraft3src8survival10RecipeKind6Shaped(1, 2, new _M0TPB5ArrayGORP49hoskinson11selunecraft3src8survival6ItemIdE([_M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3698, _M0FP49hoskinson11selunecraft3src8survival12all__recipesN6constrS3699], 2)), 18, 4, false), _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipe("wood_pickaxe", 11, 45), _M0FP49hoskinson11selunecraft3src8survival11axe__recipe("wood_axe", 11, 46), _M0FP49hoskinson11selunecraft3src8survival14shovel__recipe("wood_shovel", 11, 47), _M0FP49hoskinson11selunecraft3src8survival13sword__recipe("wood_sword", 11, 48), _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipe("stone_pickaxe", 10, 49), _M0FP49hoskinson11selunecraft3src8survival11axe__recipe("stone_axe", 10, 50), _M0FP49hoskinson11selunecraft3src8survival14shovel__recipe("stone_shovel", 10, 51), _M0FP49hoskinson11selunecraft3src8survival13sword__recipe("stone_sword", 10, 52), _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipe("moonsteel_pickaxe", 34, 53), _M0FP49hoskinson11selunecraft3src8survival11axe__recipe("moonsteel_axe", 34, 54), _M0FP49hoskinson11selunecraft3src8survival14shovel__recipe("moonsteel_shovel", 34, 55), _M0FP49hoskinson11selunecraft3src8survival13sword__recipe("moonsteel_sword", 34, 56), _M0FP49hoskinson11selunecraft3src8survival15pickaxe__recipe("silverfire_pickaxe", 36, 57), _M0FP49hoskinson11selunecraft3src8survival11axe__recipe("silverfire_axe", 36, 58), _M0FP49hoskinson11selunecraft3src8survival14shovel__recipe("silverfire_shovel", 36, 59), _M0FP49hoskinson11selunecraft3src8survival13sword__recipe("silverfire_sword", 36, 60)], 28);
}
function _M0MP49hoskinson11selunecraft3src8survival8GameMode8to__name(self) {
  if (self === 0) {
    return "survival";
  } else {
    return "creative";
  }
}
function _M0MP49hoskinson11selunecraft3src8survival8GameMode10from__name(s) {
  switch (s) {
    case "survival": {
      return _M0MP49hoskinson11selunecraft3src8survival8GameMode10from__nameN6constrS3702;
    }
    case "creative": {
      return _M0MP49hoskinson11selunecraft3src8survival8GameMode10from__nameN6constrS3703;
    }
    default: {
      return undefined;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival10Difficulty8to__name(self) {
  if (self === 0) {
    return "moonmeadow";
  } else {
    return "astral";
  }
}
function _M0MP49hoskinson11selunecraft3src8survival10Difficulty10from__name(s) {
  switch (s) {
    case "moonmeadow": {
      return _M0MP49hoskinson11selunecraft3src8survival10Difficulty10from__nameN6constrS3707;
    }
    case "astral": {
      return _M0MP49hoskinson11selunecraft3src8survival10Difficulty10from__nameN6constrS3708;
    }
    default: {
      return undefined;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8survival22mode__consumes__placed(mode) {
  if (mode === 0) {
    return true;
  } else {
    return false;
  }
}
function _M0FP49hoskinson11selunecraft3src8survival20mode__allows__flight(mode) {
  if (mode === 0) {
    return false;
  } else {
    return true;
  }
}
function _M0FP49hoskinson11selunecraft3src8survival20mode__instant__break(mode) {
  if (mode === 0) {
    return false;
  } else {
    return true;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival13BreakProgress3new() {
  return new _M0TP49hoskinson11selunecraft3src8survival13BreakProgress(false, 0, 0, 0, 0, 0, 0);
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__kind(self) {
  switch (self) {
    case 45: {
      return 1;
    }
    case 49: {
      return 1;
    }
    case 53: {
      return 1;
    }
    case 57: {
      return 1;
    }
    case 46: {
      return 2;
    }
    case 50: {
      return 2;
    }
    case 54: {
      return 2;
    }
    case 58: {
      return 2;
    }
    case 47: {
      return 3;
    }
    case 51: {
      return 3;
    }
    case 55: {
      return 3;
    }
    case 59: {
      return 3;
    }
    case 48: {
      return 4;
    }
    case 52: {
      return 4;
    }
    case 56: {
      return 4;
    }
    case 60: {
      return 4;
    }
    default: {
      return 0;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__tier(self) {
  switch (self) {
    case 45: {
      return 1;
    }
    case 46: {
      return 1;
    }
    case 47: {
      return 1;
    }
    case 48: {
      return 1;
    }
    case 49: {
      return 2;
    }
    case 50: {
      return 2;
    }
    case 51: {
      return 2;
    }
    case 52: {
      return 2;
    }
    case 53: {
      return 3;
    }
    case 54: {
      return 3;
    }
    case 55: {
      return 3;
    }
    case 56: {
      return 3;
    }
    case 57: {
      return 4;
    }
    case 58: {
      return 4;
    }
    case 59: {
      return 4;
    }
    case 60: {
      return 4;
    }
    default: {
      return 0;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId11tool__speed(self) {
  const _bind = _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__tier(self);
  switch (_bind) {
    case 1: {
      return 2;
    }
    case 2: {
      return 4;
    }
    case 3: {
      return 6;
    }
    case 4: {
      return 9;
    }
    default: {
      return 1;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8survival17calc__break__time(block_id, held) {
  const base = _M0FP49hoskinson11selunecraft3src5world19block__hardness__ms(block_id);
  if (base <= 0) {
    return _M0FP49hoskinson11selunecraft3src8survival17calc__break__timeN5tupleS3718;
  }
  const min_tier = _M0FP49hoskinson11selunecraft3src5world16block__min__tier(block_id);
  const pref = _M0FP49hoskinson11selunecraft3src5world28block__preferred__tool__kind(block_id);
  let held_tier;
  let held_kind;
  let held_speed;
  _L: {
    _L$2: {
      if (held.$tag === 1) {
        const _Stack = held;
        const _it = _Stack._0;
        const _c = _Stack._1;
        if (_c > 0) {
          held_tier = _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__tier(_it);
          held_kind = _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__kind(_it);
          held_speed = _M0MP49hoskinson11selunecraft3src8survival6ItemId11tool__speed(_it);
          break _L;
        } else {
          break _L$2;
        }
      } else {
        break _L$2;
      }
    }
    held_tier = 0;
    held_kind = 0;
    held_speed = 1;
    break _L;
  }
  const matching_tool = pref !== 0 && held_kind === pref;
  const tier_ok = min_tier === 0 || matching_tool && held_tier >= min_tier;
  if (!tier_ok) {
    return { _0: Math.imul(base, 5) | 0, _1: false };
  } else {
    const spd = matching_tool && held_speed > 1 ? held_speed : 1;
    const req = base / spd | 0;
    return { _0: req < 50 ? 50 : req, _1: true };
  }
}
function _M0FP49hoskinson11selunecraft3src8survival12crack__stage(elapsed_ms, required_ms) {
  if (elapsed_ms <= 0 || required_ms <= 0) {
    return 0;
  }
  const pct = (Math.imul(elapsed_ms, 100) | 0) / required_ms | 0;
  return pct >= 100 ? 4 : pct >= 75 ? 3 : pct >= 50 ? 2 : pct >= 25 ? 1 : 0;
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId8is__tool(self) {
  return _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__tier(self) > 0;
}
function _M0FP49hoskinson11selunecraft3src8survival16wear__held__tool(inv, selected_slot) {
  const s = ((selected_slot % 9 | 0) + 9 | 0) % 9 | 0;
  const _tmp = inv.slots;
  const _bind = s >>> 0 < _tmp.length ? _tmp[s] : $oob();
  if (_bind.$tag === 1) {
    const _Stack = _bind;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _dur = _Stack._2;
    if (_M0MP49hoskinson11selunecraft3src8survival6ItemId8is__tool(_it) && _c > 0) {
      if (_dur >= 1) {
        const next_dur = _dur - 1 | 0;
        if (next_dur === 0) {
          const _tmp$2 = inv.slots;
          if (s >>> 0 < _tmp$2.length) {
            _tmp$2[s] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          } else {
            $oob();
          }
          return;
        } else {
          const _tmp$2 = inv.slots;
          if (s >>> 0 < _tmp$2.length) {
            _tmp$2[s] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _c, next_dur);
          } else {
            $oob();
          }
          return;
        }
      } else {
        const _tmp$2 = inv.slots;
        if (s >>> 0 < _tmp$2.length) {
          _tmp$2[s] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        } else {
          $oob();
        }
        return;
      }
    } else {
      return;
    }
  } else {
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src8survival17item__from__block(block_id) {
  switch (block_id) {
    case 1: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3749;
    }
    case 2: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3750;
    }
    case 3: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3751;
    }
    case 4: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3752;
    }
    case 6: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3753;
    }
    case 7: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3754;
    }
    case 8: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3755;
    }
    case 9: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3756;
    }
    case 10: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3757;
    }
    case 11: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3758;
    }
    case 13: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3759;
    }
    case 14: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3760;
    }
    case 15: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3761;
    }
    case 16: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3762;
    }
    case 17: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3763;
    }
    case 18: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3764;
    }
    case 19: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3765;
    }
    case 20: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3766;
    }
    case 21: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3767;
    }
    case 22: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3768;
    }
    case 23: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3769;
    }
    case 24: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3770;
    }
    case 25: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3771;
    }
    case 26: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3772;
    }
    case 27: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3773;
    }
    case 28: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3774;
    }
    case 29: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3775;
    }
    case 30: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3776;
    }
    case 31: {
      return _M0FP49hoskinson11selunecraft3src8survival17item__from__blockN6constrS3777;
    }
    default: {
      return undefined;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8survival19block__break__drops(block_id, tier_ok, bx, by, bz, rng) {
  if (!tier_ok) {
    return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
  }
  const x = bx + 0 + 0.5;
  const y = by + 0 + 0.5;
  const z = bz + 0 + 0.5;
  _L: {
    switch (block_id) {
      case 1: {
        return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(1, 1, 0, x, y, z)], 1);
      }
      case 3: {
        return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(10, 1, 0, x, y, z)], 1);
      }
      case 7: {
        break _L;
      }
      case 25: {
        break _L;
      }
      case 9: {
        return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
      }
      case 11: {
        const n = 1 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 3) | 0;
        return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(35, n, 0, x, y, z)], 1);
      }
      case 15: {
        return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(30, 1, 0, x, y, z)], 1);
      }
      case 16: {
        return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(31, 1, 0, x, y, z)], 1);
      }
      case 17: {
        return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(33, 1, 0, x, y, z)], 1);
      }
      case 30: {
        return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(43, 1, 0, x, y, z)], 1);
      }
      default: {
        const _bind = _M0FP49hoskinson11selunecraft3src8survival17item__from__block(block_id);
        if (_bind === undefined) {
          return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
        } else {
          const _Some = _bind;
          const _it = _Some;
          return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, 1, 0, x, y, z)], 1);
        }
      }
    }
  }
  return _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(rng, 20) === 0 ? new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(42, 1, 0, x, y, z)], 1) : new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
}
function _M0FP49hoskinson11selunecraft3src8survival12step__mining(progress, world, inv, selected_slot, mode, held, ray, dt_ms, rng) {
  if (!held || (!ray.hit || !_M0FP49hoskinson11selunecraft3src5world20block__is__breakable(ray.block_id))) {
    progress.active = false;
    progress.elapsed_ms = 0;
    progress.required_ms = 0;
    progress.stage = 0;
    return { _0: 0, _1: new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0) };
  }
  if (_M0FP49hoskinson11selunecraft3src8survival20mode__instant__break(mode)) {
    progress.active = false;
    progress.elapsed_ms = 0;
    progress.required_ms = 0;
    progress.stage = 0;
    const broken = ray.block_id;
    if (broken === 22) {
      _M0MP49hoskinson11selunecraft3src5world5World17break__door__pair(world, ray.bx, ray.by, ray.bz);
    } else {
      _M0MP49hoskinson11selunecraft3src5world5World10set__block(world, ray.bx, ray.by, ray.bz, 0);
    }
    return { _0: broken, _1: new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0) };
  }
  const s = ((selected_slot % 9 | 0) + 9 | 0) % 9 | 0;
  const _tmp = inv.slots;
  const held_slot = s >>> 0 < _tmp.length ? _tmp[s] : $oob();
  const _bind = _M0FP49hoskinson11selunecraft3src8survival17calc__break__time(ray.block_id, held_slot);
  const _req_ms = _bind._0;
  const _tier_ok = _bind._1;
  if (!progress.active || (progress.bx !== ray.bx || (progress.by !== ray.by || progress.bz !== ray.bz))) {
    progress.active = true;
    progress.bx = ray.bx;
    progress.by = ray.by;
    progress.bz = ray.bz;
    progress.elapsed_ms = 0;
    progress.required_ms = _req_ms;
    progress.stage = 0;
  } else {
    progress.required_ms = _req_ms;
  }
  if (dt_ms > 0) {
    progress.elapsed_ms = progress.elapsed_ms + dt_ms | 0;
  }
  progress.stage = _M0FP49hoskinson11selunecraft3src8survival12crack__stage(progress.elapsed_ms, progress.required_ms);
  if (progress.elapsed_ms >= progress.required_ms) {
    const broken = ray.block_id;
    const bx = ray.bx;
    const by = ray.by;
    const bz = ray.bz;
    if (broken === 22) {
      _M0MP49hoskinson11selunecraft3src5world5World17break__door__pair(world, bx, by, bz);
    } else {
      _M0MP49hoskinson11selunecraft3src5world5World10set__block(world, bx, by, bz, 0);
    }
    _M0FP49hoskinson11selunecraft3src8survival16wear__held__tool(inv, s);
    const drops = _M0FP49hoskinson11selunecraft3src8survival19mode__drops__blocks(mode) ? _M0FP49hoskinson11selunecraft3src8survival19block__break__drops(broken, _tier_ok, bx, by, bz, rng) : new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
    progress.active = false;
    progress.elapsed_ms = 0;
    progress.required_ms = 0;
    progress.stage = 0;
    return { _0: broken, _1: drops };
  } else {
    return { _0: 0, _1: new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0) };
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId7to__key(self) {
  switch (self) {
    case 0: {
      return "grass";
    }
    case 1: {
      return "dirt";
    }
    case 2: {
      return "stone";
    }
    case 3: {
      return "sand";
    }
    case 4: {
      return "wood";
    }
    case 5: {
      return "leaves";
    }
    case 6: {
      return "marble";
    }
    case 7: {
      return "glass";
    }
    case 8: {
      return "lantern";
    }
    case 9: {
      return "tears_crystal";
    }
    case 10: {
      return "cobblestone";
    }
    case 11: {
      return "planks";
    }
    case 12: {
      return "coal_ore";
    }
    case 13: {
      return "iron_ore";
    }
    case 14: {
      return "moonsteel_ore";
    }
    case 15: {
      return "crafting_table";
    }
    case 16: {
      return "furnace";
    }
    case 17: {
      return "chest";
    }
    case 18: {
      return "torch";
    }
    case 19: {
      return "door";
    }
    case 20: {
      return "snow";
    }
    case 21: {
      return "silverpine_log";
    }
    case 22: {
      return "silverpine_leaves";
    }
    case 23: {
      return "canyon_sandstone";
    }
    case 24: {
      return "starlight_sand";
    }
    case 25: {
      return "glow_cactus";
    }
    case 26: {
      return "moonflower";
    }
    case 27: {
      return "starroot_block";
    }
    case 28: {
      return "glow_wool";
    }
    case 29: {
      return "stick";
    }
    case 30: {
      return "coal";
    }
    case 31: {
      return "raw_iron";
    }
    case 32: {
      return "iron_ingot";
    }
    case 33: {
      return "raw_moonsteel";
    }
    case 34: {
      return "moonsteel_ingot";
    }
    case 35: {
      return "tears_shard";
    }
    case 36: {
      return "silverfire_ingot";
    }
    case 37: {
      return "wisp_dust";
    }
    case 38: {
      return "umbra_gel";
    }
    case 39: {
      return "shade_bone";
    }
    case 40: {
      return "raw_glow_mutton";
    }
    case 41: {
      return "glow_mutton";
    }
    case 42: {
      return "moonberry";
    }
    case 43: {
      return "starroot";
    }
    case 44: {
      return "baked_starroot";
    }
    case 45: {
      return "wood_pickaxe";
    }
    case 46: {
      return "wood_axe";
    }
    case 47: {
      return "wood_shovel";
    }
    case 48: {
      return "wood_sword";
    }
    case 49: {
      return "stone_pickaxe";
    }
    case 50: {
      return "stone_axe";
    }
    case 51: {
      return "stone_shovel";
    }
    case 52: {
      return "stone_sword";
    }
    case 53: {
      return "moonsteel_pickaxe";
    }
    case 54: {
      return "moonsteel_axe";
    }
    case 55: {
      return "moonsteel_shovel";
    }
    case 56: {
      return "moonsteel_sword";
    }
    case 57: {
      return "silverfire_pickaxe";
    }
    case 58: {
      return "silverfire_axe";
    }
    case 59: {
      return "silverfire_shovel";
    }
    default: {
      return "silverfire_sword";
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__key(s) {
  _L: {
    switch (s) {
      case "grass": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3815;
      }
      case "dirt": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3816;
      }
      case "stone": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3817;
      }
      case "sand": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3818;
      }
      case "wood": {
        break _L;
      }
      case "log": {
        break _L;
      }
      case "wood_log": {
        break _L;
      }
      case "leaves": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3819;
      }
      case "marble": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3820;
      }
      case "glass": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3821;
      }
      case "lantern": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3822;
      }
      case "tears_crystal": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3823;
      }
      case "cobblestone": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3824;
      }
      case "planks": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3825;
      }
      case "coal_ore": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3826;
      }
      case "iron_ore": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3827;
      }
      case "moonsteel_ore": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3828;
      }
      case "crafting_table": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3829;
      }
      case "furnace": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3830;
      }
      case "chest": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3831;
      }
      case "torch": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3832;
      }
      case "door": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3833;
      }
      case "snow": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3834;
      }
      case "silverpine_log": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3835;
      }
      case "silverpine_leaves": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3836;
      }
      case "canyon_sandstone": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3837;
      }
      case "starlight_sand": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3838;
      }
      case "glow_cactus": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3839;
      }
      case "moonflower": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3840;
      }
      case "starroot_block": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3841;
      }
      case "glow_wool": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3842;
      }
      case "stick": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3843;
      }
      case "coal": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3844;
      }
      case "raw_iron": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3845;
      }
      case "iron_ingot": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3846;
      }
      case "raw_moonsteel": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3847;
      }
      case "moonsteel_ingot": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3848;
      }
      case "tears_shard": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3849;
      }
      case "silverfire_ingot": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3850;
      }
      case "wisp_dust": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3851;
      }
      case "umbra_gel": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3852;
      }
      case "shade_bone": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3853;
      }
      case "raw_glow_mutton": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3854;
      }
      case "glow_mutton": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3855;
      }
      case "moonberry": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3856;
      }
      case "starroot": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3857;
      }
      case "baked_starroot": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3858;
      }
      case "wood_pickaxe": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3859;
      }
      case "wood_axe": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3860;
      }
      case "wood_shovel": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3861;
      }
      case "wood_sword": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3862;
      }
      case "stone_pickaxe": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3863;
      }
      case "stone_axe": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3864;
      }
      case "stone_shovel": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3865;
      }
      case "stone_sword": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3866;
      }
      case "moonsteel_pickaxe": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3867;
      }
      case "moonsteel_axe": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3868;
      }
      case "moonsteel_shovel": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3869;
      }
      case "moonsteel_sword": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3870;
      }
      case "silverfire_pickaxe": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3871;
      }
      case "silverfire_axe": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3872;
      }
      case "silverfire_shovel": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3873;
      }
      case "silverfire_sword": {
        return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3874;
      }
      default: {
        return undefined;
      }
    }
  }
  return _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__keyN6constrS3814;
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId13display__name(self) {
  switch (self) {
    case 0: {
      return "Grass";
    }
    case 1: {
      return "Dirt";
    }
    case 2: {
      return "Stone";
    }
    case 3: {
      return "Sand";
    }
    case 4: {
      return "Moonbirch Log";
    }
    case 5: {
      return "Leaves";
    }
    case 6: {
      return "Moon Marble";
    }
    case 7: {
      return "Starlight Glass";
    }
    case 8: {
      return "Silverfire Lantern";
    }
    case 9: {
      return "Tears Crystal";
    }
    case 10: {
      return "Cobblestone";
    }
    case 11: {
      return "Moonwood Planks";
    }
    case 12: {
      return "Coal Ore";
    }
    case 13: {
      return "Iron Ore";
    }
    case 14: {
      return "Moonsteel Ore";
    }
    case 15: {
      return "Moonstone Crafting Table";
    }
    case 16: {
      return "Silverfire Furnace";
    }
    case 17: {
      return "Moonstone Chest";
    }
    case 18: {
      return "Torch";
    }
    case 19: {
      return "Moonwood Door";
    }
    case 20: {
      return "Snow";
    }
    case 21: {
      return "Silverpine Log";
    }
    case 22: {
      return "Silverpine Leaves";
    }
    case 23: {
      return "Starlight Sandstone";
    }
    case 24: {
      return "Starlight Sand";
    }
    case 25: {
      return "Glow Cactus";
    }
    case 26: {
      return "Moonflower";
    }
    case 27: {
      return "Starroot Plant";
    }
    case 28: {
      return "Glow Wool";
    }
    case 29: {
      return "Stick";
    }
    case 30: {
      return "Coal";
    }
    case 31: {
      return "Raw Iron";
    }
    case 32: {
      return "Iron Ingot";
    }
    case 33: {
      return "Raw Moonsteel";
    }
    case 34: {
      return "Moonsteel Ingot";
    }
    case 35: {
      return "Tears Shard";
    }
    case 36: {
      return "Silverfire Ingot";
    }
    case 37: {
      return "Wisp Dust";
    }
    case 38: {
      return "Umbra Gel";
    }
    case 39: {
      return "Shade Bone";
    }
    case 40: {
      return "Raw Glow-Mutton";
    }
    case 41: {
      return "Glow-Mutton";
    }
    case 42: {
      return "Moonberry";
    }
    case 43: {
      return "Starroot";
    }
    case 44: {
      return "Baked Starroot";
    }
    case 45: {
      return "Wood Pickaxe";
    }
    case 46: {
      return "Wood Axe";
    }
    case 47: {
      return "Wood Shovel";
    }
    case 48: {
      return "Wood Sword";
    }
    case 49: {
      return "Stone Pickaxe";
    }
    case 50: {
      return "Stone Axe";
    }
    case 51: {
      return "Stone Shovel";
    }
    case 52: {
      return "Stone Sword";
    }
    case 53: {
      return "Moonsteel Pickaxe";
    }
    case 54: {
      return "Moonsteel Axe";
    }
    case 55: {
      return "Moonsteel Shovel";
    }
    case 56: {
      return "Moonsteel Sword";
    }
    case 57: {
      return "Silverfire Pickaxe";
    }
    case 58: {
      return "Silverfire Axe";
    }
    case 59: {
      return "Silverfire Shovel";
    }
    default: {
      return "Silverfire Sword";
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(self) {
  return _M0MP49hoskinson11selunecraft3src8survival6ItemId8is__tool(self) ? 1 : 64;
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(self) {
  const _bind = _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__tier(self);
  switch (_bind) {
    case 1: {
      return 60;
    }
    case 2: {
      return 132;
    }
    case 3: {
      return 251;
    }
    case 4: {
      return 1562;
    }
    default: {
      return 0;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId13melee__damage(self) {
  return _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__kind(self) === 4 ? 1 + (Math.imul(2, _M0MP49hoskinson11selunecraft3src8survival6ItemId10tool__tier(self)) | 0) | 0 : 1;
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(self) {
  switch (self) {
    case 4: {
      return 15000;
    }
    case 21: {
      return 15000;
    }
    case 11: {
      return 15000;
    }
    case 29: {
      return 5000;
    }
    case 30: {
      return 80000;
    }
    default: {
      return 0;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId16placeable__block(self) {
  switch (self) {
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
      return 4;
    }
    case 4: {
      return 6;
    }
    case 5: {
      return 7;
    }
    case 6: {
      return 8;
    }
    case 7: {
      return 9;
    }
    case 8: {
      return 10;
    }
    case 9: {
      return 11;
    }
    case 10: {
      return 13;
    }
    case 11: {
      return 14;
    }
    case 12: {
      return 15;
    }
    case 13: {
      return 16;
    }
    case 14: {
      return 17;
    }
    case 15: {
      return 18;
    }
    case 16: {
      return 19;
    }
    case 17: {
      return 20;
    }
    case 18: {
      return 21;
    }
    case 19: {
      return 22;
    }
    case 20: {
      return 23;
    }
    case 21: {
      return 24;
    }
    case 22: {
      return 25;
    }
    case 23: {
      return 26;
    }
    case 24: {
      return 27;
    }
    case 25: {
      return 28;
    }
    case 26: {
      return 29;
    }
    case 27: {
      return 30;
    }
    case 28: {
      return 31;
    }
    default: {
      return 0;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival6ItemId8tile__id(self) {
  switch (self) {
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
      return 4;
    }
    case 4: {
      return 6;
    }
    case 5: {
      return 8;
    }
    case 6: {
      return 9;
    }
    case 7: {
      return 10;
    }
    case 8: {
      return 11;
    }
    case 9: {
      return 12;
    }
    case 35: {
      return 12;
    }
    case 10: {
      return 15;
    }
    case 11: {
      return 16;
    }
    case 29: {
      return 16;
    }
    case 12: {
      return 17;
    }
    case 30: {
      return 17;
    }
    case 13: {
      return 18;
    }
    case 31: {
      return 18;
    }
    case 32: {
      return 18;
    }
    case 14: {
      return 19;
    }
    case 33: {
      return 19;
    }
    case 34: {
      return 19;
    }
    case 15: {
      return 20;
    }
    case 16: {
      return 22;
    }
    case 17: {
      return 26;
    }
    case 18: {
      return 29;
    }
    case 19: {
      return 30;
    }
    case 20: {
      return 32;
    }
    case 21: {
      return 33;
    }
    case 22: {
      return 35;
    }
    case 23: {
      return 37;
    }
    case 24: {
      return 38;
    }
    case 25: {
      return 39;
    }
    case 26: {
      return 41;
    }
    case 42: {
      return 41;
    }
    case 27: {
      return 42;
    }
    case 43: {
      return 42;
    }
    case 44: {
      return 42;
    }
    case 28: {
      return 43;
    }
    case 40: {
      return 43;
    }
    case 41: {
      return 43;
    }
    case 36: {
      return 11;
    }
    case 37: {
      return 11;
    }
    case 38: {
      return 13;
    }
    case 39: {
      return 13;
    }
    case 45: {
      return 16;
    }
    case 46: {
      return 16;
    }
    case 47: {
      return 16;
    }
    case 48: {
      return 16;
    }
    case 49: {
      return 15;
    }
    case 50: {
      return 15;
    }
    case 51: {
      return 15;
    }
    case 52: {
      return 15;
    }
    case 53: {
      return 19;
    }
    case 54: {
      return 19;
    }
    case 55: {
      return 19;
    }
    case 56: {
      return 19;
    }
    case 57: {
      return 11;
    }
    case 58: {
      return 11;
    }
    case 59: {
      return 11;
    }
    default: {
      return 11;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory3new() {
  return new _M0TP49hoskinson11selunecraft3src8survival9Inventory($make_array_len_and_init(36, _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__), _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__, $make_array_len_and_init(9, _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__));
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory22new__survival__starter() {
  const inv = _M0MP49hoskinson11selunecraft3src8survival9Inventory3new();
  const _tmp = inv.slots;
  if (0 >>> 0 < _tmp.length) {
    _tmp[0] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(56, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(56));
  } else {
    $oob();
  }
  const _tmp$2 = inv.slots;
  if (1 >>> 0 < _tmp$2.length) {
    _tmp$2[1] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(49, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(49));
  } else {
    $oob();
  }
  const _tmp$3 = inv.slots;
  if (2 >>> 0 < _tmp$3.length) {
    _tmp$3[2] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(46, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(46));
  } else {
    $oob();
  }
  const _tmp$4 = inv.slots;
  if (3 >>> 0 < _tmp$4.length) {
    _tmp$4[3] = _M0MP49hoskinson11selunecraft3src8survival9Inventory22new__survival__starterN6constrS3885;
  } else {
    $oob();
  }
  const _tmp$5 = inv.slots;
  if (4 >>> 0 < _tmp$5.length) {
    _tmp$5[4] = _M0MP49hoskinson11selunecraft3src8survival9Inventory22new__survival__starterN6constrS3886;
  } else {
    $oob();
  }
  return inv;
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory13new__creative() {
  const inv = _M0MP49hoskinson11selunecraft3src8survival9Inventory3new();
  let blocks_buf = [0, 1, 2, 6, 4, 5, 7, 8, 9];
  let blocks_len = 9;
  const _bind = blocks_len;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
      const _tmp$2 = inv.slots;
      if (i < 0 || i >= blocks_len) {
        $panic();
      }
      if (i >>> 0 < _tmp$2.length) {
        _tmp$2[i] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(blocks_buf[i], 64, 0);
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return inv;
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory9get__slot(self, idx) {
  if (idx >= 0 && idx < 36) {
    const _tmp = self.slots;
    return idx >>> 0 < _tmp.length ? _tmp[idx] : $oob();
  } else {
    if (idx >= 36 && idx < 45) {
      const _tmp = self.craft_grid;
      const _tmp$2 = idx - 36 | 0;
      return _tmp$2 >>> 0 < _tmp.length ? _tmp[_tmp$2] : $oob();
    } else {
      return _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, idx, slot) {
  if (idx >= 0 && idx < 36) {
    const _tmp = self.slots;
    if (idx >>> 0 < _tmp.length) {
      _tmp[idx] = slot;
    } else {
      $oob();
    }
    return;
  } else {
    if (idx >= 36 && idx < 45) {
      const _tmp = self.craft_grid;
      const _tmp$2 = idx - 36 | 0;
      if (_tmp$2 >>> 0 < _tmp.length) {
        _tmp[_tmp$2] = slot;
      } else {
        $oob();
      }
      return;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory17add__item_2einner(self, item, count, durability) {
  if (count <= 0) {
    return 0;
  }
  const max_s = _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(item);
  const dur = durability >= 0 ? durability : _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(item);
  let rem = count;
  if (max_s > 1) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < 36) {
        if (rem <= 0) {
          break;
        }
        const _tmp$2 = self.slots;
        const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
        if (_bind.$tag === 1) {
          const _Stack = _bind;
          const _it = _Stack._0;
          const _c = _Stack._1;
          const _d = _Stack._2;
          if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_it, item) && _c < max_s) {
            const add_now = rem > 64 ? 64 : rem;
            const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(_c, add_now, max_s);
            const _merged = _bind$2._0;
            const _left = _bind$2._1;
            const _tmp$3 = self.slots;
            if (i >>> 0 < _tmp$3.length) {
              _tmp$3[i] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _merged, _d);
            } else {
              $oob();
            }
            rem = rem - (add_now - _left | 0) | 0;
          }
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 36) {
      if (rem <= 0) {
        break;
      }
      const _tmp$2 = self.slots;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind.$tag === 0) {
        const put = rem > max_s ? max_s : rem;
        const _tmp$3 = self.slots;
        if (i >>> 0 < _tmp$3.length) {
          _tmp$3[i] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(item, put, dur);
        } else {
          $oob();
        }
        rem = rem - put | 0;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return rem;
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory8can__fit(self, item, count) {
  if (count <= 0) {
    return true;
  }
  const max_s = _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(item);
  let room = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 36) {
      const _tmp$2 = self.slots;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind.$tag === 0) {
        room = room + max_s | 0;
      } else {
        const _Stack = _bind;
        const _it = _Stack._0;
        const _c = _Stack._1;
        if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_it, item) && (max_s > 1 && _c < max_s)) {
          room = room + (max_s - _c | 0) | 0;
        }
      }
      if (room >= count) {
        return true;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory12consume__one(self, slot_idx) {
  if (slot_idx < 0 || slot_idx >= 36) {
    return false;
  }
  const _tmp = self.slots;
  const _bind = slot_idx >>> 0 < _tmp.length ? _tmp[slot_idx] : $oob();
  if (_bind.$tag === 1) {
    const _Stack = _bind;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _d = _Stack._2;
    if (_c <= 1) {
      const _tmp$2 = self.slots;
      if (slot_idx >>> 0 < _tmp$2.length) {
        _tmp$2[slot_idx] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
      } else {
        $oob();
      }
      return true;
    } else {
      const _tmp$2 = self.slots;
      if (slot_idx >>> 0 < _tmp$2.length) {
        _tmp$2[slot_idx] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _c - 1 | 0, _d);
      } else {
        $oob();
      }
      return true;
    }
  } else {
    return false;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory24shift__move__into__range(self, src_idx, start_idx, end_idx) {
  const src = _M0MP49hoskinson11selunecraft3src8survival9Inventory9get__slot(self, src_idx);
  if (src.$tag === 0) {
    return false;
  } else {
    const _Stack = src;
    const _item = _Stack._0;
    const _count = _Stack._1;
    const _dur = _Stack._2;
    const max_s = _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_item);
    let rem = _count;
    if (max_s > 1) {
      let _tmp = start_idx;
      while (true) {
        const i = _tmp;
        if (i < end_idx) {
          if (rem <= 0) {
            break;
          }
          const _tmp$2 = self.slots;
          const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
          if (_bind.$tag === 1) {
            const _Stack$2 = _bind;
            const _it = _Stack$2._0;
            const _c = _Stack$2._1;
            const _d = _Stack$2._2;
            if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_it, _item) && _c < max_s) {
              const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel8transfer(rem, _c, rem, max_s);
              const _new_src = _bind$2._0;
              const _new_dst = _bind$2._1;
              const _tmp$3 = self.slots;
              if (i >>> 0 < _tmp$3.length) {
                _tmp$3[i] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _new_dst, _d);
              } else {
                $oob();
              }
              rem = _new_src;
            }
          }
          _tmp = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
    let _tmp = start_idx;
    while (true) {
      const i = _tmp;
      if (i < end_idx) {
        if (rem <= 0) {
          break;
        }
        const _tmp$2 = self.slots;
        const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
        if (_bind.$tag === 0) {
          const put = rem > max_s ? max_s : rem;
          const _tmp$3 = self.slots;
          if (i >>> 0 < _tmp$3.length) {
            _tmp$3[i] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_item, put, _dur);
          } else {
            $oob();
          }
          rem = rem - put | 0;
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    if (rem === 0) {
      _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, src_idx, _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__);
    } else {
      _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, src_idx, new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_item, rem, _dur));
    }
    return rem < _count;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory11click__slot(self, slot_idx, button, shift) {
  if (slot_idx < 0 || slot_idx >= 45) {
    return false;
  }
  if (shift) {
    if (slot_idx < 9) {
      return _M0MP49hoskinson11selunecraft3src8survival9Inventory24shift__move__into__range(self, slot_idx, 9, 36);
    } else {
      if (slot_idx < 36) {
        return _M0MP49hoskinson11selunecraft3src8survival9Inventory24shift__move__into__range(self, slot_idx, 0, 9);
      } else {
        return _M0MP49hoskinson11selunecraft3src8survival9Inventory24shift__move__into__range(self, slot_idx, 0, 36);
      }
    }
  }
  const target = _M0MP49hoskinson11selunecraft3src8survival9Inventory9get__slot(self, slot_idx);
  if (button === 1) {
    const _bind = self.cursor;
    if (_bind.$tag === 0) {
      if (target.$tag === 0) {
        return false;
      } else {
        const _Stack = target;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel12split__stack(_c);
        const _take = _bind$2._0;
        const _rest = _bind$2._1;
        self.cursor = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _take, _d);
        _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, slot_idx, _rest > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _rest, _d) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__);
        return true;
      }
    } else {
      const _Stack = _bind;
      const _cit = _Stack._0;
      const _cc = _Stack._1;
      const _cd = _Stack._2;
      if (target.$tag === 0) {
        const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel8transfer(_cc, 0, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit));
        const _rem = _bind$2._0;
        const _placed = _bind$2._1;
        _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, slot_idx, new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _placed, _cd));
        self.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _rem, _cd) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        return true;
      } else {
        const _Stack$2 = target;
        const _tit = _Stack$2._0;
        const _tc = _Stack$2._1;
        const _td = _Stack$2._2;
        if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_cit, _tit) && (_M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit) > 1 && _tc < _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit))) {
          const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel8transfer(_cc, _tc, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit));
          const _rem = _bind$2._0;
          const _new_dst = _bind$2._1;
          _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, slot_idx, new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_tit, _new_dst, _td));
          self.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _rem, _cd) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          return true;
        } else {
          _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, slot_idx, self.cursor);
          self.cursor = target;
          return true;
        }
      }
    }
  } else {
    const _bind = self.cursor;
    if (_bind.$tag === 0) {
      if (target.$tag === 0) {
        return false;
      } else {
        self.cursor = target;
        _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, slot_idx, _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__);
        return true;
      }
    } else {
      const _Stack = _bind;
      const _x = _Stack._0;
      const _x$2 = _Stack._1;
      const _x$3 = _Stack._2;
      if (target.$tag === 0) {
        _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, slot_idx, self.cursor);
        self.cursor = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        return true;
      } else {
        const _Stack$2 = target;
        const _tit = _Stack$2._0;
        const _tc = _Stack$2._1;
        const _td = _Stack$2._2;
        if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_x, _tit) && _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_x) > 1) {
          const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(_tc, _x$2, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_x));
          const _merged = _bind$2._0;
          const _rem = _bind$2._1;
          _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, slot_idx, new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_tit, _merged, _td));
          self.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_x, _rem, _x$3) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          return true;
        } else {
          if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_x, _tit) && _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_x) === 1) {
            return false;
          } else {
            _M0MP49hoskinson11selunecraft3src8survival9Inventory9set__slot(self, slot_idx, self.cursor);
            self.cursor = target;
            return true;
          }
        }
      }
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory14drop__selected(self, selected_slot, whole_stack, x, y, z) {
  const s = ((selected_slot % 9 | 0) + 9 | 0) % 9 | 0;
  const _tmp = self.slots;
  const _bind = s >>> 0 < _tmp.length ? _tmp[s] : $oob();
  if (_bind.$tag === 0) {
    return undefined;
  } else {
    const _Stack = _bind;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _d = _Stack._2;
    if (whole_stack || _c <= 1) {
      const _tmp$2 = self.slots;
      if (s >>> 0 < _tmp$2.length) {
        _tmp$2[s] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
      } else {
        $oob();
      }
      return new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, _c, _d, x, y, z);
    } else {
      const _tmp$2 = self.slots;
      if (s >>> 0 < _tmp$2.length) {
        _tmp$2[s] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _c - 1 | 0, _d);
      } else {
        $oob();
      }
      return new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, 1, _d, x, y, z);
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Inventory26return__craft__and__cursor(self, x, y, z) {
  const drops = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
  const _bind = self.cursor;
  if (_bind.$tag === 1) {
    const _Stack = _bind;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _d = _Stack._2;
    self.cursor = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
    const left = _M0MP49hoskinson11selunecraft3src8survival9Inventory17add__item_2einner(self, _it, _c, _d);
    if (left > 0) {
      _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, left, _d, x, y, z));
    }
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 9) {
      const _tmp$2 = self.craft_grid;
      const _bind$2 = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind$2.$tag === 1) {
        const _Stack = _bind$2;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        const _tmp$3 = self.craft_grid;
        if (i >>> 0 < _tmp$3.length) {
          _tmp$3[i] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        } else {
          $oob();
        }
        const left = _M0MP49hoskinson11selunecraft3src8survival9Inventory17add__item_2einner(self, _it, _c, _d);
        if (left > 0) {
          _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, left, _d, x, y, z));
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return drops;
}
function _M0MP49hoskinson11selunecraft3src8survival12FurnaceState8to__name(self) {
  if (self === 0) {
    return "Idle";
  } else {
    return "Burning";
  }
}
function _M0MP49hoskinson11selunecraft3src8survival7Furnace3new() {
  return new _M0TP49hoskinson11selunecraft3src8survival7Furnace(_M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__, _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__, _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__, 0, 0, 0, 0, false);
}
function _M0FP49hoskinson11selunecraft3src8survival18smelt__output__for(input, alloy_primed) {
  _L: {
    switch (input) {
      case 31: {
        return _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4038;
      }
      case 33: {
        return _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4040;
      }
      case 3: {
        break _L;
      }
      case 24: {
        break _L;
      }
      case 10: {
        return _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4042;
      }
      case 40: {
        return _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4044;
      }
      case 43: {
        return _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4046;
      }
      case 32: {
        return !alloy_primed ? { _0: undefined, _1: true } : { _0: undefined, _1: false };
      }
      case 35: {
        return alloy_primed ? _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4048 : { _0: undefined, _1: false };
      }
      default: {
        return { _0: undefined, _1: false };
      }
    }
  }
  return _M0FP49hoskinson11selunecraft3src8survival18smelt__output__forN5tupleS4036;
}
function _M0MP49hoskinson11selunecraft3src8survival7Furnace15can__smelt__now(self) {
  _L: {
    const _bind = self.input;
    if (_bind.$tag === 1) {
      const _Stack = _bind;
      const _in_item = _Stack._0;
      const _c = _Stack._1;
      if (_c > 0) {
        const _bind$2 = _M0FP49hoskinson11selunecraft3src8survival18smelt__output__for(_in_item, self.alloy_primed);
        const _out_opt = _bind$2._0;
        const _primes = _bind$2._1;
        if (_primes) {
          return { _0: true, _1: undefined, _2: true };
        }
        if (_out_opt === undefined) {
          return { _0: false, _1: undefined, _2: false };
        } else {
          const _Some = _out_opt;
          const _out_item = _Some;
          const _bind$3 = self.output;
          if (_bind$3.$tag === 0) {
            return { _0: true, _1: _out_item, _2: false };
          } else {
            const _Stack$2 = _bind$3;
            const _cur_out = _Stack$2._0;
            const _oc = _Stack$2._1;
            return { _0: _M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_cur_out, _out_item) && _oc < 64, _1: _out_item, _2: false };
          }
        }
      } else {
        break _L;
      }
    } else {
      break _L;
    }
  }
  return { _0: false, _1: undefined, _2: false };
}
function _M0MP49hoskinson11selunecraft3src8survival7Furnace4tick(self, dt_ms, paused) {
  if (paused || dt_ms <= 0) {
    return false;
  }
  const prev_state = self.state;
  let rem_dt = dt_ms;
  while (true) {
    if (rem_dt > 0) {
      const step_dt = rem_dt > 10000 ? 10000 : rem_dt;
      rem_dt = rem_dt - step_dt | 0;
      const _bind = _M0MP49hoskinson11selunecraft3src8survival7Furnace15can__smelt__now(self);
      const _can_smelt = _bind._0;
      const _out_opt = _bind._1;
      const _primes_alloy = _bind._2;
      let f_in;
      if (_can_smelt) {
        const _bind$2 = self.input;
        if (_bind$2.$tag === 1) {
          const _Stack = _bind$2;
          const _c = _Stack._1;
          f_in = _c > 64 ? 64 : _c;
        } else {
          f_in = 0;
        }
      } else {
        f_in = 0;
      }
      let f_fuel;
      let fuel_ms;
      _L: {
        _L$2: {
          const _bind$2 = self.fuel;
          if (_bind$2.$tag === 1) {
            const _Stack = _bind$2;
            const _it = _Stack._0;
            const _c = _Stack._1;
            if (_M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(_it) > 0) {
              f_fuel = _c > 64 ? 64 : _c;
              fuel_ms = _M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(_it);
              break _L;
            } else {
              break _L$2;
            }
          } else {
            break _L$2;
          }
        }
        f_fuel = 0;
        fuel_ms = 0;
        break _L;
      }
      const _bind$2 = self.output;
      let f_out;
      if (_bind$2.$tag === 1) {
        const _Stack = _bind$2;
        const _c = _Stack._1;
        f_out = _c > 64 ? 64 : _c;
      } else {
        f_out = 0;
      }
      const kernel_out = _primes_alloy ? 0 : f_out;
      const prev_burn = self.burn_left_ms;
      const _bind$3 = _M0FP59hoskinson11selunecraft3src8survival6kernel13furnace__tick(f_in, f_fuel, kernel_out, self.burn_left_ms, self.progress_ms, step_dt, fuel_ms);
      const _ni = _bind$3._0;
      const _nf = _bind$3._1;
      const _no = _bind$3._2;
      const _nb = _bind$3._3;
      const _np = _bind$3._4;
      const _sm = _bind$3._5;
      if (prev_burn === 0 && _nb > 0) {
        self.burn_total_ms = fuel_ms;
      }
      self.burn_left_ms = _nb;
      self.progress_ms = _np;
      if (_nf < f_fuel) {
        const _bind$4 = self.fuel;
        if (_bind$4.$tag === 1) {
          const _Stack = _bind$4;
          const _it = _Stack._0;
          const _c = _Stack._1;
          const _d = _Stack._2;
          self.fuel = _c <= 1 ? _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__ : new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _c - 1 | 0, _d);
        }
      }
      if (_sm === 1) {
        const _bind$4 = self.input;
        if (_bind$4.$tag === 1) {
          const _Stack = _bind$4;
          const _it = _Stack._0;
          const _d = _Stack._2;
          self.input = _ni <= 0 ? _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__ : new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _ni, _d);
        }
        if (_primes_alloy) {
          self.alloy_primed = true;
        } else {
          if (_out_opt === undefined) {
          } else {
            const _Some = _out_opt;
            const _out_item = _Some;
            if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_out_item, 36)) {
              self.alloy_primed = false;
            }
            self.output = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_out_item, _no, _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_out_item));
          }
        }
      }
      if (self.burn_left_ms === 0) {
        self.burn_total_ms = 0;
        const _bind$4 = _M0MP49hoskinson11selunecraft3src8survival7Furnace15can__smelt__now(self);
        const _more_smelt = _bind$4._0;
        const _bind$5 = self.fuel;
        let has_more_fuel;
        if (_bind$5.$tag === 1) {
          const _Stack = _bind$5;
          const _it = _Stack._0;
          const _c = _Stack._1;
          has_more_fuel = _c > 0 && _M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(_it) > 0;
        } else {
          has_more_fuel = false;
        }
        if (!(_more_smelt && has_more_fuel)) {
          self.state = 0;
          break;
        }
      }
      continue;
    } else {
      break;
    }
  }
  self.state = self.burn_left_ms > 0 ? 1 : 0;
  return _M0IP016_24default__implPB2Eq10not__equalGRP49hoskinson11selunecraft3src8survival12FurnaceStateE(self.state, prev_state);
}
function _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, s) {
  const self = _env._1;
  const slot_idx = _env._0;
  if (slot_idx === 0) {
    self.input = s;
    return;
  } else {
    self.fuel = s;
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slot(self, slot_idx, inv, button, shift) {
  if (slot_idx < 0 || slot_idx >= 39) {
    return false;
  }
  if (slot_idx >= 3) {
    const inv_idx = slot_idx - 3 | 0;
    if (shift) {
      const _tmp = inv.slots;
      const _bind = inv_idx >>> 0 < _tmp.length ? _tmp[inv_idx] : $oob();
      if (_bind.$tag === 0) {
        return false;
      } else {
        const _Stack = _bind;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        let try_fuel;
        if (_M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(_it) > 0) {
          const _bind$2 = self.fuel;
          let _tmp$2;
          if (_bind$2.$tag === 0) {
            _tmp$2 = true;
          } else {
            const _Stack$2 = _bind$2;
            const _fit = _Stack$2._0;
            const _fc = _Stack$2._1;
            _tmp$2 = _M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_fit, _it) && _fc < 64;
          }
          try_fuel = _tmp$2;
        } else {
          try_fuel = false;
        }
        if (try_fuel) {
          const _bind$2 = self.fuel;
          if (_bind$2.$tag === 0) {
            self.fuel = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _c, _d);
            const _tmp$2 = inv.slots;
            if (inv_idx >>> 0 < _tmp$2.length) {
              _tmp$2[inv_idx] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
            } else {
              $oob();
            }
            return true;
          } else {
            const _Stack$2 = _bind$2;
            const _fit = _Stack$2._0;
            const _fc = _Stack$2._1;
            const _fd = _Stack$2._2;
            const _bind$3 = _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(_fc, _c, 64);
            const _m = _bind$3._0;
            const _rem = _bind$3._1;
            self.fuel = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_fit, _m, _fd);
            const _tmp$2 = inv.slots;
            if (inv_idx >>> 0 < _tmp$2.length) {
              _tmp$2[inv_idx] = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _rem, _d) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
            } else {
              $oob();
            }
            return _rem < _c;
          }
        } else {
          const _bind$2 = self.input;
          if (_bind$2.$tag === 0) {
            self.input = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _c, _d);
            const _tmp$2 = inv.slots;
            if (inv_idx >>> 0 < _tmp$2.length) {
              _tmp$2[inv_idx] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
            } else {
              $oob();
            }
            return true;
          } else {
            const _Stack$2 = _bind$2;
            const _iit = _Stack$2._0;
            const _ic = _Stack$2._1;
            const _idur = _Stack$2._2;
            if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_iit, _it) && _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_it) > 1) {
              const _bind$3 = _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(_ic, _c, 64);
              const _m = _bind$3._0;
              const _rem = _bind$3._1;
              self.input = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_iit, _m, _idur);
              const _tmp$2 = inv.slots;
              if (inv_idx >>> 0 < _tmp$2.length) {
                _tmp$2[inv_idx] = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _rem, _d) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
              } else {
                $oob();
              }
              return _rem < _c;
            } else {
              return false;
            }
          }
        }
      }
    }
    return _M0MP49hoskinson11selunecraft3src8survival9Inventory11click__slot(inv, inv_idx, button, false);
  }
  if (slot_idx === 2) {
    const _bind = self.output;
    if (_bind.$tag === 0) {
      return false;
    } else {
      const _Stack = _bind;
      const _oit = _Stack._0;
      const _oc = _Stack._1;
      const _od = _Stack._2;
      if (shift) {
        const left = _M0MP49hoskinson11selunecraft3src8survival9Inventory17add__item_2einner(inv, _oit, _oc, _od);
        self.output = left > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_oit, left, _od) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        return left < _oc;
      }
      const _bind$2 = inv.cursor;
      if (_bind$2.$tag === 0) {
        inv.cursor = self.output;
        self.output = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        return true;
      } else {
        const _Stack$2 = _bind$2;
        const _cit = _Stack$2._0;
        const _cc = _Stack$2._1;
        const _cd = _Stack$2._2;
        if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_cit, _oit) && _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_oit) > 1) {
          const _bind$3 = _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(_cc, _oc, 64);
          const _m = _bind$3._0;
          const _rem = _bind$3._1;
          inv.cursor = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _m, _cd);
          self.output = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_oit, _rem, _od) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          return _rem < _oc;
        } else {
          return false;
        }
      }
    }
  }
  const cur_slot = slot_idx === 0 ? self.input : self.fuel;
  const _env = { _0: slot_idx, _1: self };
  if (shift) {
    if (cur_slot.$tag === 0) {
      return false;
    } else {
      const _Stack = cur_slot;
      const _it = _Stack._0;
      const _c = _Stack._1;
      const _d = _Stack._2;
      const left = _M0MP49hoskinson11selunecraft3src8survival9Inventory17add__item_2einner(inv, _it, _c, _d);
      _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, left > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, left, _d) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__);
      return left < _c;
    }
  }
  if (button === 1) {
    const _bind = inv.cursor;
    if (_bind.$tag === 0) {
      if (cur_slot.$tag === 0) {
        return false;
      } else {
        const _Stack = cur_slot;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel12split__stack(_c);
        const _take = _bind$2._0;
        const _rest = _bind$2._1;
        inv.cursor = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _take, _d);
        _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, _rest > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _rest, _d) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__);
        return true;
      }
    } else {
      const _Stack = _bind;
      const _cit = _Stack._0;
      const _cc = _Stack._1;
      const _cd = _Stack._2;
      if (cur_slot.$tag === 0) {
        if (slot_idx === 1 && _M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(_cit) <= 0) {
          return false;
        }
        const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel8transfer(_cc, 0, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit));
        const _rem = _bind$2._0;
        const _placed = _bind$2._1;
        _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _placed, _cd));
        inv.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _rem, _cd) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        return true;
      } else {
        const _Stack$2 = cur_slot;
        const _tit = _Stack$2._0;
        const _tc = _Stack$2._1;
        const _td = _Stack$2._2;
        if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_cit, _tit) && (_M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit) > 1 && _tc < _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit))) {
          const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel8transfer(_cc, _tc, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit));
          const _rem = _bind$2._0;
          const _new_dst = _bind$2._1;
          _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_tit, _new_dst, _td));
          inv.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _rem, _cd) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          return true;
        } else {
          if (slot_idx === 1 && _M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(_cit) <= 0) {
            return false;
          }
          _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, inv.cursor);
          inv.cursor = cur_slot;
          return true;
        }
      }
    }
  } else {
    const _bind = inv.cursor;
    if (_bind.$tag === 0) {
      if (cur_slot.$tag === 0) {
        return false;
      } else {
        inv.cursor = cur_slot;
        _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__);
        return true;
      }
    } else {
      const _Stack = _bind;
      const _cit = _Stack._0;
      const _x = _Stack._1;
      const _x$2 = _Stack._2;
      if (cur_slot.$tag === 0) {
        if (slot_idx === 1 && _M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(_cit) <= 0) {
          return false;
        }
        _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, inv.cursor);
        inv.cursor = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        return true;
      } else {
        const _Stack$2 = cur_slot;
        const _tit = _Stack$2._0;
        const _tc = _Stack$2._1;
        const _td = _Stack$2._2;
        if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_cit, _tit) && _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit) > 1) {
          const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(_tc, _x, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit));
          const _m = _bind$2._0;
          const _rem = _bind$2._1;
          _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_tit, _m, _td));
          inv.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _rem, _x$2) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          return true;
        } else {
          if (slot_idx === 1 && _M0MP49hoskinson11selunecraft3src8survival6ItemId14fuel__burn__ms(_cit) <= 0) {
            return false;
          }
          _M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slotN11set__targetS4121(_env, inv.cursor);
          inv.cursor = cur_slot;
          return true;
        }
      }
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival7Furnace16drain__as__drops(self, x, y, z) {
  const drops = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
  const _bind = self.input;
  if (_bind.$tag === 1) {
    const _Stack = _bind;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _d = _Stack._2;
    self.input = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
    _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, _c, _d, x, y, z));
  }
  const _bind$2 = self.fuel;
  if (_bind$2.$tag === 1) {
    const _Stack = _bind$2;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _d = _Stack._2;
    self.fuel = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
    _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, _c, _d, x, y, z));
  }
  const _bind$3 = self.output;
  if (_bind$3.$tag === 1) {
    const _Stack = _bind$3;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _d = _Stack._2;
    self.output = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
    _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, _c, _d, x, y, z));
  }
  if (self.alloy_primed) {
    self.alloy_primed = false;
    _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(32, 1, 0, x, y, z));
  }
  return drops;
}
function _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore3new() {
  const _bind = [];
  return new _M0TP49hoskinson11selunecraft3src8survival12FurnaceStore(_M0MPB3Map3MapGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(new _M0TPB9ArrayViewGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceEE(_bind, 0, 0), undefined));
}
function _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore15get__or__create(self, pos) {
  const _bind = _M0MPB3Map3getGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self.furnaces, pos);
  if (_bind === undefined) {
    const f = _M0MP49hoskinson11selunecraft3src8survival7Furnace3new();
    _M0MPB3Map3setGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self.furnaces, pos, f);
    return f;
  } else {
    const _Some = _bind;
    return _Some;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore17remove__and__drop(self, pos) {
  const _bind = _M0MPB3Map3getGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self.furnaces, pos);
  if (_bind === undefined) {
    return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
  } else {
    const _Some = _bind;
    const _f = _Some;
    _M0MPB3Map6removeGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival7FurnaceE(self.furnaces, pos);
    return _M0MP49hoskinson11selunecraft3src8survival7Furnace16drain__as__drops(_f, pos.x + 0 + 0.5, pos.y + 0 + 0.5, pos.z + 0 + 0.5);
  }
}
function _M0FP49hoskinson11selunecraft3src8survival16grid__cell__item(grid, idx) {
  if (idx < 0 || idx >= grid.length) {
    return undefined;
  }
  _L: {
    const _bind = idx >>> 0 < grid.length ? grid[idx] : $oob();
    if (_bind.$tag === 1) {
      const _Stack = _bind;
      const _it = _Stack._0;
      const _c = _Stack._1;
      if (_c > 0) {
        return _it;
      } else {
        break _L;
      }
    } else {
      break _L;
    }
  }
  return undefined;
}
function _M0FP49hoskinson11selunecraft3src8survival15matches__shaped(grid, grid_size, rw, rh, pat) {
  let min_r = grid_size;
  let max_r = -1;
  let min_c = grid_size;
  let max_c = -1;
  let _tmp = 0;
  while (true) {
    const r = _tmp;
    if (r < grid_size) {
      let _tmp$2 = 0;
      while (true) {
        const c = _tmp$2;
        if (c < grid_size) {
          const _bind = _M0FP49hoskinson11selunecraft3src8survival16grid__cell__item(grid, (Math.imul(r, grid_size) | 0) + c | 0);
          if (_bind === undefined) {
          } else {
            if (r < min_r) {
              min_r = r;
            }
            if (r > max_r) {
              max_r = r;
            }
            if (c < min_c) {
              min_c = c;
            }
            if (c > max_c) {
              max_c = c;
            }
          }
          _tmp$2 = c + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp = r + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (max_r < min_r || max_c < min_c) {
    return false;
  }
  const gw = (max_c - min_c | 0) + 1 | 0;
  const gh = (max_r - min_r | 0) + 1 | 0;
  if (gw !== rw || gh !== rh) {
    return false;
  }
  let ok_normal = true;
  let _tmp$2 = 0;
  while (true) {
    const r = _tmp$2;
    if (r < rh) {
      let _tmp$3 = 0;
      while (true) {
        const c = _tmp$3;
        if (c < rw) {
          const _tmp$4 = _M0FP49hoskinson11selunecraft3src8survival16grid__cell__item(grid, (Math.imul(min_r + r | 0, grid_size) | 0) + (min_c + c | 0) | 0);
          const _bind = (Math.imul(r, rw) | 0) + c | 0;
          if (_bind < 0 || _bind >= pat.len) {
            $panic();
          }
          if (_M0IP016_24default__implPB2Eq10not__equalGORP49hoskinson11selunecraft3src8survival6ItemIdE(_tmp$4, pat.buf[_bind])) {
            ok_normal = false;
            break;
          }
          _tmp$3 = c + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      if (!ok_normal) {
        break;
      }
      _tmp$2 = r + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (ok_normal) {
    return true;
  }
  let ok_mirror = true;
  let _tmp$3 = 0;
  while (true) {
    const r = _tmp$3;
    if (r < rh) {
      let _tmp$4 = 0;
      while (true) {
        const c = _tmp$4;
        if (c < rw) {
          const _tmp$5 = _M0FP49hoskinson11selunecraft3src8survival16grid__cell__item(grid, (Math.imul(min_r + r | 0, grid_size) | 0) + (min_c + c | 0) | 0);
          const _bind = (Math.imul(r, rw) | 0) + ((rw - 1 | 0) - c | 0) | 0;
          if (_bind < 0 || _bind >= pat.len) {
            $panic();
          }
          if (_M0IP016_24default__implPB2Eq10not__equalGORP49hoskinson11selunecraft3src8survival6ItemIdE(_tmp$5, pat.buf[_bind])) {
            ok_mirror = false;
            break;
          }
          _tmp$4 = c + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      if (!ok_mirror) {
        break;
      }
      _tmp$3 = r + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return ok_mirror;
}
function _M0FP49hoskinson11selunecraft3src8survival18matches__shapeless(grid, grid_size, req) {
  const present = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival6ItemIdE([], 0);
  const cells = Math.imul(grid_size, grid_size) | 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < cells) {
      const _bind = _M0FP49hoskinson11selunecraft3src8survival16grid__cell__item(grid, i);
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _it = _Some;
        _M0MPC15array5Array4pushGRP49hoskinson11selunecraft3src8survival6ItemIdE(present, _it);
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (present.len !== req.len) {
    return false;
  }
  const used = $make_array_len_and_init(present.len, false);
  const _bind = req.len;
  const _bind$2 = req.buf;
  let _tmp$2 = 0;
  while (true) {
    const _ = _tmp$2;
    if (_ < _bind) {
      const need = _bind$2[_];
      let found = false;
      const _bind$3 = present.len;
      let _tmp$3 = 0;
      while (true) {
        const j = _tmp$3;
        if (j < _bind$3) {
          let _tmp$4;
          if (!(j >>> 0 < used.length ? used[j] : $oob())) {
            if (j < 0 || j >= present.len) {
              $panic();
            }
            _tmp$4 = _M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(present.buf[j], need);
          } else {
            _tmp$4 = false;
          }
          if (_tmp$4) {
            if (j >>> 0 < used.length) {
              used[j] = true;
            } else {
              $oob();
            }
            found = true;
            break;
          }
          _tmp$3 = j + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      if (!found) {
        return false;
      }
      _tmp$2 = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return true;
}
function _M0FP49hoskinson11selunecraft3src8survival13match__recipe(grid, grid_size) {
  const gs = grid_size === 3 ? 3 : 2;
  const recipes = _M0FP49hoskinson11selunecraft3src8survival12all__recipes();
  const _bind = recipes.len;
  const _bind$2 = recipes.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const rec = _bind$2[_];
      _L: {
        if (rec.needs_table && gs < 3) {
          break _L;
        }
        const _bind$3 = rec.kind;
        let matched;
        if (_bind$3.$tag === 0) {
          const _Shaped = _bind$3;
          const _rw = _Shaped._0;
          const _rh = _Shaped._1;
          const _pat = _Shaped._2;
          matched = _M0FP49hoskinson11selunecraft3src8survival15matches__shaped(grid, gs, _rw, _rh, _pat);
        } else {
          const _Shapeless = _bind$3;
          const _req = _Shapeless._0;
          matched = _M0FP49hoskinson11selunecraft3src8survival18matches__shapeless(grid, gs, _req);
        }
        if (matched) {
          return rec;
        }
        break _L;
      }
      _tmp = _ + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return undefined;
}
function _M0FP49hoskinson11selunecraft3src8survival14craft__preview(grid, grid_size) {
  const _bind = _M0FP49hoskinson11selunecraft3src8survival13match__recipe(grid, grid_size);
  if (_bind === undefined) {
    return _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
  } else {
    const _Some = _bind;
    const _rec = _Some;
    return new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_rec.output, _rec.output_count, _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_rec.output));
  }
}
function _M0FP49hoskinson11selunecraft3src8survival14craft__confirm(inv, grid_size) {
  const gs = grid_size === 3 ? 3 : 2;
  const _bind = _M0FP49hoskinson11selunecraft3src8survival13match__recipe(inv.craft_grid, gs);
  if (_bind === undefined) {
    return 0;
  } else {
    const _Some = _bind;
    const _rec = _Some;
    if (!_M0MP49hoskinson11selunecraft3src8survival9Inventory8can__fit(inv, _rec.output, _rec.output_count)) {
      return 0;
    }
    const cells = Math.imul(gs, gs) | 0;
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < cells) {
        const _tmp$2 = inv.craft_grid;
        const _bind$2 = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
        if (_bind$2.$tag === 1) {
          const _Stack = _bind$2;
          const _it = _Stack._0;
          const _c = _Stack._1;
          const _d = _Stack._2;
          if (_c <= 1) {
            const _tmp$3 = inv.craft_grid;
            if (i >>> 0 < _tmp$3.length) {
              _tmp$3[i] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
            } else {
              $oob();
            }
          } else {
            const _tmp$3 = inv.craft_grid;
            if (i >>> 0 < _tmp$3.length) {
              _tmp$3[i] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _c - 1 | 0, _d);
            } else {
              $oob();
            }
          }
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const leftover = _M0MP49hoskinson11selunecraft3src8survival9Inventory17add__item_2einner(inv, _rec.output, _rec.output_count, _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_rec.output));
    return _rec.output_count - leftover | 0;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Container3new() {
  return new _M0TP49hoskinson11selunecraft3src8survival9Container($make_array_len_and_init(27, _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__));
}
function _M0MP49hoskinson11selunecraft3src8survival9Container17add__item_2einner(self, item, count, durability) {
  if (count <= 0) {
    return 0;
  }
  const max_s = _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(item);
  const dur = durability >= 0 ? durability : _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(item);
  let rem = count;
  if (max_s > 1) {
    let _tmp = 0;
    while (true) {
      const i = _tmp;
      if (i < 27) {
        if (rem <= 0) {
          break;
        }
        const _tmp$2 = self.slots;
        const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
        if (_bind.$tag === 1) {
          const _Stack = _bind;
          const _it = _Stack._0;
          const _c = _Stack._1;
          const _d = _Stack._2;
          if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_it, item) && _c < max_s) {
            const add_now = rem > 64 ? 64 : rem;
            const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(_c, add_now, max_s);
            const _merged = _bind$2._0;
            const _left = _bind$2._1;
            const _tmp$3 = self.slots;
            if (i >>> 0 < _tmp$3.length) {
              _tmp$3[i] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _merged, _d);
            } else {
              $oob();
            }
            rem = rem - (add_now - _left | 0) | 0;
          }
        }
        _tmp = i + 1 | 0;
        continue;
      } else {
        break;
      }
    }
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 27) {
      if (rem <= 0) {
        break;
      }
      const _tmp$2 = self.slots;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind.$tag === 0) {
        const put = rem > max_s ? max_s : rem;
        const _tmp$3 = self.slots;
        if (i >>> 0 < _tmp$3.length) {
          _tmp$3[i] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(item, put, dur);
        } else {
          $oob();
        }
        rem = rem - put | 0;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return rem;
}
function _M0MP49hoskinson11selunecraft3src8survival9Container11click__slot(self, slot_idx, inv, button, shift) {
  if (slot_idx < 0 || slot_idx >= 63) {
    return false;
  }
  if (slot_idx < 27) {
    if (shift) {
      const _tmp = self.slots;
      const _bind = slot_idx >>> 0 < _tmp.length ? _tmp[slot_idx] : $oob();
      if (_bind.$tag === 0) {
        return false;
      } else {
        const _Stack = _bind;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        const left = _M0MP49hoskinson11selunecraft3src8survival9Inventory17add__item_2einner(inv, _it, _c, _d);
        const _tmp$2 = self.slots;
        if (slot_idx >>> 0 < _tmp$2.length) {
          _tmp$2[slot_idx] = left > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, left, _d) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        } else {
          $oob();
        }
        return left < _c;
      }
    }
    const _tmp = self.slots;
    const target = slot_idx >>> 0 < _tmp.length ? _tmp[slot_idx] : $oob();
    if (button === 1) {
      const _bind = inv.cursor;
      if (_bind.$tag === 0) {
        if (target.$tag === 0) {
          return false;
        } else {
          const _Stack = target;
          const _it = _Stack._0;
          const _c = _Stack._1;
          const _d = _Stack._2;
          const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel12split__stack(_c);
          const _take = _bind$2._0;
          const _rest = _bind$2._1;
          inv.cursor = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _take, _d);
          const _tmp$2 = self.slots;
          if (slot_idx >>> 0 < _tmp$2.length) {
            _tmp$2[slot_idx] = _rest > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, _rest, _d) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          } else {
            $oob();
          }
          return true;
        }
      } else {
        const _Stack = _bind;
        const _cit = _Stack._0;
        const _cc = _Stack._1;
        const _cd = _Stack._2;
        if (target.$tag === 0) {
          const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel8transfer(_cc, 0, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit));
          const _rem = _bind$2._0;
          const _placed = _bind$2._1;
          const _tmp$2 = self.slots;
          if (slot_idx >>> 0 < _tmp$2.length) {
            _tmp$2[slot_idx] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _placed, _cd);
          } else {
            $oob();
          }
          inv.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _rem, _cd) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          return true;
        } else {
          const _Stack$2 = target;
          const _tit = _Stack$2._0;
          const _tc = _Stack$2._1;
          const _td = _Stack$2._2;
          if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_cit, _tit) && (_M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit) > 1 && _tc < _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit))) {
            const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel8transfer(_cc, _tc, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_cit));
            const _rem = _bind$2._0;
            const _new_dst = _bind$2._1;
            const _tmp$2 = self.slots;
            if (slot_idx >>> 0 < _tmp$2.length) {
              _tmp$2[slot_idx] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_tit, _new_dst, _td);
            } else {
              $oob();
            }
            inv.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_cit, _rem, _cd) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
            return true;
          } else {
            const _tmp$2 = self.slots;
            if (slot_idx >>> 0 < _tmp$2.length) {
              _tmp$2[slot_idx] = inv.cursor;
            } else {
              $oob();
            }
            inv.cursor = target;
            return true;
          }
        }
      }
    } else {
      const _bind = inv.cursor;
      if (_bind.$tag === 0) {
        if (target.$tag === 0) {
          return false;
        } else {
          inv.cursor = target;
          const _tmp$2 = self.slots;
          if (slot_idx >>> 0 < _tmp$2.length) {
            _tmp$2[slot_idx] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          } else {
            $oob();
          }
          return true;
        }
      } else {
        const _Stack = _bind;
        const _x = _Stack._0;
        const _x$2 = _Stack._1;
        const _x$3 = _Stack._2;
        if (target.$tag === 0) {
          const _tmp$2 = self.slots;
          if (slot_idx >>> 0 < _tmp$2.length) {
            _tmp$2[slot_idx] = inv.cursor;
          } else {
            $oob();
          }
          inv.cursor = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          return true;
        } else {
          const _Stack$2 = target;
          const _tit = _Stack$2._0;
          const _tc = _Stack$2._1;
          const _td = _Stack$2._2;
          if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_x, _tit) && _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_x) > 1) {
            const _bind$2 = _M0FP59hoskinson11selunecraft3src8survival6kernel13merge__stacks(_tc, _x$2, _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_x));
            const _merged = _bind$2._0;
            const _rem = _bind$2._1;
            const _tmp$2 = self.slots;
            if (slot_idx >>> 0 < _tmp$2.length) {
              _tmp$2[slot_idx] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_tit, _merged, _td);
            } else {
              $oob();
            }
            inv.cursor = _rem > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_x, _rem, _x$3) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
            return true;
          } else {
            if (_M0IP49hoskinson11selunecraft3src8survival6ItemIdPB2Eq5equal(_x, _tit) && _M0MP49hoskinson11selunecraft3src8survival6ItemId10max__stack(_x) === 1) {
              return false;
            } else {
              const _tmp$2 = self.slots;
              if (slot_idx >>> 0 < _tmp$2.length) {
                _tmp$2[slot_idx] = inv.cursor;
              } else {
                $oob();
              }
              inv.cursor = target;
              return true;
            }
          }
        }
      }
    }
  } else {
    const inv_idx = slot_idx - 27 | 0;
    if (shift) {
      const _tmp = inv.slots;
      const _bind = inv_idx >>> 0 < _tmp.length ? _tmp[inv_idx] : $oob();
      if (_bind.$tag === 0) {
        return false;
      } else {
        const _Stack = _bind;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        const left = _M0MP49hoskinson11selunecraft3src8survival9Container17add__item_2einner(self, _it, _c, _d);
        const _tmp$2 = inv.slots;
        if (inv_idx >>> 0 < _tmp$2.length) {
          _tmp$2[inv_idx] = left > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, left, _d) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        } else {
          $oob();
        }
        return left < _c;
      }
    } else {
      return _M0MP49hoskinson11selunecraft3src8survival9Inventory11click__slot(inv, inv_idx, button, false);
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8survival9Container16drain__as__drops(self, x, y, z) {
  const drops = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 27) {
      const _tmp$2 = self.slots;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind.$tag === 1) {
        const _Stack = _bind;
        const _it = _Stack._0;
        const _c = _Stack._1;
        const _d = _Stack._2;
        const _tmp$3 = self.slots;
        if (i >>> 0 < _tmp$3.length) {
          _tmp$3[i] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        } else {
          $oob();
        }
        _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(_it, _c, _d, x, y, z));
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return drops;
}
function _M0MP49hoskinson11selunecraft3src8survival14ContainerStore3new() {
  const _bind = [];
  return new _M0TP49hoskinson11selunecraft3src8survival14ContainerStore(_M0MPB3Map3MapGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(new _M0TPB9ArrayViewGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(_bind, 0, 0), undefined));
}
function _M0MP49hoskinson11selunecraft3src8survival14ContainerStore15get__or__create(self, pos) {
  const _bind = _M0MPB3Map3getGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self.chests, pos);
  if (_bind === undefined) {
    const c = _M0MP49hoskinson11selunecraft3src8survival9Container3new();
    _M0MPB3Map3setGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self.chests, pos, c);
    return c;
  } else {
    const _Some = _bind;
    return _Some;
  }
}
function _M0MP49hoskinson11selunecraft3src8survival14ContainerStore17remove__and__drop(self, pos) {
  const _bind = _M0MPB3Map3getGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self.chests, pos);
  if (_bind === undefined) {
    return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
  } else {
    const _Some = _bind;
    const _c = _Some;
    _M0MPB3Map6removeGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(self.chests, pos);
    return _M0MP49hoskinson11selunecraft3src8survival9Container16drain__as__drops(_c, pos.x + 0 + 0.5, pos.y + 0 + 0.5, pos.z + 0 + 0.5);
  }
}
function _M0IP49hoskinson11selunecraft3src8entities7AiStatePB2Eq5equal(_x_271, _x_272) {
  switch (_x_271) {
    case 0: {
      if (_x_272 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_272 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_272 === 2) {
        return true;
      } else {
        return false;
      }
    }
    case 3: {
      if (_x_272 === 3) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_272 === 4) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(_x_265, _x_266) {
  switch (_x_265) {
    case 0: {
      if (_x_266 === 0) {
        return true;
      } else {
        return false;
      }
    }
    case 1: {
      if (_x_266 === 1) {
        return true;
      } else {
        return false;
      }
    }
    case 2: {
      if (_x_266 === 2) {
        return true;
      } else {
        return false;
      }
    }
    default: {
      if (_x_266 === 3) {
        return true;
      } else {
        return false;
      }
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities7MobKind7to__int(self) {
  switch (self) {
    case 0: {
      return 0;
    }
    case 1: {
      return 1;
    }
    case 2: {
      return 2;
    }
    default: {
      return 3;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities7MobKind7to__key(self) {
  switch (self) {
    case 0: {
      return "moon_wisp";
    }
    case 1: {
      return "glow_sheep";
    }
    case 2: {
      return "umbra_slime";
    }
    default: {
      return "shadow_stalker";
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__key(s) {
  switch (s) {
    case "moon_wisp": {
      return _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__keyN6constrS4441;
    }
    case "glow_sheep": {
      return _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__keyN6constrS4442;
    }
    case "umbra_slime": {
      return _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__keyN6constrS4443;
    }
    case "shadow_stalker": {
      return _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__keyN6constrS4444;
    }
    default: {
      return undefined;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities7MobKind11is__hostile(self) {
  switch (self) {
    case 2: {
      return true;
    }
    case 3: {
      return true;
    }
    case 0: {
      return false;
    }
    default: {
      return false;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities7MobKind11max__health(self) {
  switch (self) {
    case 0: {
      return 4;
    }
    case 1: {
      return 8;
    }
    case 2: {
      return 8;
    }
    default: {
      return 20;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities7MobKind14attack__damage(self, is_small) {
  switch (self) {
    case 2: {
      return is_small ? 1 : 2;
    }
    case 3: {
      return 4;
    }
    default: {
      return 0;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities7MobKind11half__width(self, is_small) {
  switch (self) {
    case 0: {
      return 0.3;
    }
    case 1: {
      return 0.45;
    }
    case 2: {
      return is_small ? 0.25 : 0.45;
    }
    default: {
      return 0.35;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities7MobKind6height(self, is_small) {
  switch (self) {
    case 0: {
      return 0.6;
    }
    case 1: {
      return 1.1;
    }
    case 2: {
      return is_small ? 0.5 : 0.9;
    }
    default: {
      return 1.85;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld3new(seed) {
  return new _M0TP49hoskinson11selunecraft3src8entities11EntityWorld($make_array_len_and_init(64, undefined), $make_array_len_and_init(256, undefined), $make_array_len_and_init(64, undefined), _M0MP49hoskinson11selunecraft3src5world10Xorshift643new(BigInt.asUintN(64, seed ^ 16244890559263547430n)), 0, 0, 0, 0);
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld18spawn__mob_2einner(self, kind, x, y, z, health, is_small) {
  if (self.mob_count >= 64) {
    return -1;
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = self.mobs;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind === undefined) {
        const hp = health > 0 ? health : is_small && _M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(kind, 2) ? 4 : _M0MP49hoskinson11selunecraft3src8entities7MobKind11max__health(kind);
        const _tmp$3 = self.mobs;
        if (i >>> 0 < _tmp$3.length) {
          _tmp$3[i] = new _M0TP49hoskinson11selunecraft3src8entities3Mob(kind, x, y, z, 0, 0, 0, _M0MP49hoskinson11selunecraft3src5world10Xorshift6412next__double(self.rng) * 6.2831853, hp, 0, 0, 1000 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 2500) | 0, 0, 0, false, is_small, 0, 0);
        } else {
          $oob();
        }
        self.mob_count = self.mob_count + 1 | 0;
        return i;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return -1;
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld11spawn__item(self, drop) {
  if (drop.count <= 0 || self.item_count >= 256) {
    return -1;
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 256) {
      const _tmp$2 = self.items;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind === undefined) {
        const _tmp$3 = self.items;
        if (i >>> 0 < _tmp$3.length) {
          _tmp$3[i] = new _M0TP49hoskinson11selunecraft3src8entities10ItemEntity(drop.item, drop.count, drop.durability, drop.x, drop.y, drop.z, (_M0MP49hoskinson11selunecraft3src5world10Xorshift6412next__double(self.rng) - 0.5) * 1.2, 2, (_M0MP49hoskinson11selunecraft3src5world10Xorshift6412next__double(self.rng) - 0.5) * 1.2, 0);
        } else {
          $oob();
        }
        self.item_count = self.item_count + 1 | 0;
        return i;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return -1;
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld12spawn__drops(self, drops) {
  const _bind = drops.len;
  const _bind$2 = drops.buf;
  let _tmp = 0;
  while (true) {
    const _ = _tmp;
    if (_ < _bind) {
      const d = _bind$2[_];
      _M0MP49hoskinson11selunecraft3src8entities11EntityWorld11spawn__item(self, d);
      _tmp = _ + 1 | 0;
      continue;
    } else {
      return;
    }
  }
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld21spawn__falling__block(self, ev) {
  if (self.falling_count >= 64) {
    return false;
  }
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = self.falling;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind === undefined) {
        const _tmp$3 = self.falling;
        if (i >>> 0 < _tmp$3.length) {
          _tmp$3[i] = new _M0TP49hoskinson11selunecraft3src8entities12FallingBlock(ev.block_id, ev.meta, ev.x, ev.y, ev.z, 0);
        } else {
          $oob();
        }
        self.falling_count = self.falling_count + 1 | 0;
        return true;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FP49hoskinson11selunecraft3src8entities23can__spawn__passive__at(world, x, y, z) {
  if (x < 2 || (x >= 110 || (z < 2 || z >= 110))) {
    return false;
  }
  if (y < 1 || (y + 2 | 0) >= 48) {
    return false;
  }
  return _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y, z) === 1 && (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y + 1 | 0, z) === 0 && (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y + 2 | 0, z) === 0 && _M0MP49hoskinson11selunecraft3src5world5World15get__max__light(world, x, y + 1 | 0, z) >= 8));
}
function _M0FP49hoskinson11selunecraft3src8entities23can__spawn__hostile__at(world, x, y, z, is_night) {
  if (!is_night) {
    return false;
  }
  if (x < 2 || (x >= 110 || (z < 2 || z >= 110))) {
    return false;
  }
  if (y < 1 || (y + 2 | 0) >= 48) {
    return false;
  }
  return _M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, x, y, z) && (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y + 1 | 0, z) === 0 && (_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y + 2 | 0, z) === 0 && _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(world, x, y + 1 | 0, z) < 8));
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld16run__spawn__pass(self, world, player, sky) {
  if (self.mob_count >= 64) {
    return 0;
  }
  let passive_now = 0;
  let hostile_now = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = self.mobs;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _m = _Some;
        if (_M0MP49hoskinson11selunecraft3src8entities7MobKind11is__hostile(_m.kind)) {
          hostile_now = hostile_now + 1 | 0;
        } else {
          passive_now = passive_now + 1 | 0;
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let spawned = 0;
  const is_night = sky.tod >= 0.5;
  const max_hostile = _M0MPC16double6Double7to__int(16 * _M0MP49hoskinson11selunecraft3src8survival8SkyState11spawn__mult(sky));
  const cap_hostile = max_hostile < 6 ? 6 : max_hostile > 36 ? 36 : max_hostile;
  let _tmp$2 = 0;
  while (true) {
    const _attempt = _tmp$2;
    if (_attempt < 8) {
      _L: {
        if (self.mob_count >= 64) {
          break;
        }
        const rx = _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 48) - 24 | 0;
        const rz = _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 48) - 24 | 0;
        if (((Math.imul(rx, rx) | 0) + (Math.imul(rz, rz) | 0) | 0) < 64) {
          break _L;
        }
        const sx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(player.x)) + rx | 0;
        const sz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(player.z)) + rz | 0;
        if (sx < 3 || (sx >= 109 || (sz < 3 || sz >= 109))) {
          break _L;
        }
        const sy = _M0MP49hoskinson11selunecraft3src5world5World13spawn__height(world, sx, sz) - 1 | 0;
        if (is_night && hostile_now < cap_hostile) {
          const shrine_dx = sx - 56 | 0;
          const shrine_dz = sz - 56 | 0;
          if (((Math.imul(rx, rx) | 0) + (Math.imul(rz, rz) | 0) | 0) < 196 || ((Math.imul(shrine_dx, shrine_dx) | 0) + (Math.imul(shrine_dz, shrine_dz) | 0) | 0) < 324) {
            break _L;
          }
          if (_M0FP49hoskinson11selunecraft3src8entities23can__spawn__hostile__at(world, sx, sy, sz, true)) {
            const kind = _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 2) === 0 ? 2 : 3;
            if (_M0MP49hoskinson11selunecraft3src8entities11EntityWorld18spawn__mob_2einner(self, kind, sx + 0 + 0.5, (sy + 1 | 0) + 0, sz + 0 + 0.5, -1, false) >= 0) {
              hostile_now = hostile_now + 1 | 0;
              spawned = spawned + 1 | 0;
            }
          }
        } else {
          if (!is_night && passive_now < 16) {
            if (_M0FP49hoskinson11selunecraft3src8entities23can__spawn__passive__at(world, sx, sy, sz)) {
              const kind = _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 2) === 0 ? 0 : 1;
              const y_off = _M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(kind, 0) ? 1.6 : 0;
              if (_M0MP49hoskinson11selunecraft3src8entities11EntityWorld18spawn__mob_2einner(self, kind, sx + 0 + 0.5, (sy + 1 | 0) + 0 + y_off, sz + 0 + 0.5, -1, false) >= 0) {
                passive_now = passive_now + 1 | 0;
                spawned = spawned + 1 | 0;
              }
            }
          }
        }
        break _L;
      }
      _tmp$2 = _attempt + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return spawned;
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld20has__nearby__hostile(self, px, py, pz, radius) {
  const r2 = radius * radius;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = self.mobs;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _m = _Some;
        if (_M0MP49hoskinson11selunecraft3src8entities7MobKind11is__hostile(_m.kind)) {
          const dx = _m.x - px;
          const dy = _m.y - py;
          const dz = _m.z - pz;
          if (dx * dx + dy * dy + dz * dz <= r2) {
            return true;
          }
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld21clear__hostiles__near(self, cx, cz, radius) {
  const r2 = radius * radius;
  let removed = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = self.mobs;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _m = _Some;
        if (_M0MP49hoskinson11selunecraft3src8entities7MobKind11is__hostile(_m.kind)) {
          const dx = _m.x - cx;
          const dz = _m.z - cz;
          if (dx * dx + dz * dz <= r2) {
            const _tmp$3 = self.mobs;
            if (i >>> 0 < _tmp$3.length) {
              _tmp$3[i] = undefined;
            } else {
              $oob();
            }
            self.mob_count = self.mob_count - 1 | 0;
            removed = removed + 1 | 0;
          }
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return removed;
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld17mob__death__drops(self, m) {
  const drops = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
  const _bind = m.kind;
  switch (_bind) {
    case 0: {
      _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(37, 1, 0, m.x, m.y + 0.4, m.z));
      break;
    }
    case 1: {
      const mutton = 1 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 2) | 0;
      _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(40, mutton, 0, m.x, m.y + 0.4, m.z));
      _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(28, 1, 0, m.x, m.y + 0.4, m.z));
      break;
    }
    case 2: {
      const gel = m.is_small ? 1 : 1 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 2) | 0;
      _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(38, gel, 0, m.x, m.y + 0.4, m.z));
      break;
    }
    default: {
      const bones = _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 3);
      if (bones > 0) {
        _M0MPC15array5Array4pushGUiiEE(drops, new _M0TP49hoskinson11selunecraft3src8survival8ItemDrop(39, bones, 0, m.x, m.y + 0.4, m.z));
      }
    }
  }
  return drops;
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld8hit__mob(self, mob_idx, damage, src_x, src_z) {
  if (mob_idx < 0 || (mob_idx >= 64 || damage <= 0)) {
    return 0;
  }
  const _tmp = self.mobs;
  const _bind = mob_idx >>> 0 < _tmp.length ? _tmp[mob_idx] : $oob();
  if (_bind === undefined) {
    return 0;
  } else {
    const _Some = _bind;
    const _m = _Some;
    if (_m.invuln_ms > 0) {
      return 0;
    }
    const _p = _m.health;
    const next_hp = _M0FP59hoskinson11selunecraft3src8survival6kernel13apply__damage(_p < 0 ? 0 : _p > 20 ? 20 : _p, damage);
    _m.health = next_hp;
    _m.invuln_ms = 500;
    const dx = _m.x - src_x;
    const dz = _m.z - src_z;
    const dlen = Math.sqrt(dx * dx + dz * dz);
    let nx;
    let nz;
    _L: {
      if (dlen > 0.0001) {
        nx = dx / dlen;
        nz = dz / dlen;
        break _L;
      } else {
        nx = 1;
        nz = 0;
        break _L;
      }
    }
    _m.x = _m.x + nx * 0.4;
    _m.y = _m.y + 0.36;
    _m.z = _m.z + nz * 0.4;
    _m.vx = nx * 4;
    _m.vy = 4.2;
    _m.vz = nz * 4;
    if (!_M0MP49hoskinson11selunecraft3src8entities7MobKind11is__hostile(_m.kind)) {
      _m.ai = 2;
      _m.state_timer_ms = 3000;
    } else {
      _m.ai = 3;
    }
    if (_m.health <= 0) {
      const _tmp$2 = self.mobs;
      if (mob_idx >>> 0 < _tmp$2.length) {
        _tmp$2[mob_idx] = undefined;
      } else {
        $oob();
      }
      self.mob_count = self.mob_count - 1 | 0;
      const drops = _M0MP49hoskinson11selunecraft3src8entities11EntityWorld17mob__death__drops(self, _m);
      _M0MP49hoskinson11selunecraft3src8entities11EntityWorld12spawn__drops(self, drops);
      if (_M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(_m.kind, 2) && !_m.is_small) {
        _M0MP49hoskinson11selunecraft3src8entities11EntityWorld18spawn__mob_2einner(self, 2, _m.x + 0.4, _m.y + 0.2, _m.z, 4, true);
        _M0MP49hoskinson11selunecraft3src8entities11EntityWorld18spawn__mob_2einner(self, 2, _m.x - 0.4, _m.y + 0.2, _m.z, 4, true);
      }
    }
    return damage;
  }
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld21player__melee__attack(self, player, held) {
  let dmg;
  if (held.$tag === 1) {
    const _Stack = held;
    const _it = _Stack._0;
    const _c = _Stack._1;
    dmg = _c > 0 ? _M0MP49hoskinson11selunecraft3src8survival6ItemId13melee__damage(_it) : 1;
  } else {
    dmg = 1;
  }
  const _bind = _M0FP49hoskinson11selunecraft3src7physics15look__direction(player.yaw, player.pitch);
  const _lx = _bind._0;
  const _ly = _bind._1;
  const _lz = _bind._2;
  const eye_y = player.y + 1.52;
  let best_idx = -1;
  let best_dist = 3.001;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = self.mobs;
      const _bind$2 = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind$2 === undefined) {
      } else {
        const _Some = _bind$2;
        const _m = _Some;
        const cy = _m.y + _M0MP49hoskinson11selunecraft3src8entities7MobKind6height(_m.kind, _m.is_small) * 0.5;
        const dx = _m.x - player.x;
        const dy = cy - eye_y;
        const dz = _m.z - player.z;
        const dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
        if (dist <= 3 && dist < best_dist) {
          const dot = dist > 0.001 ? (dx * _lx + dy * _ly + dz * _lz) / dist : 1;
          if (dot >= 0.45 || dist <= 1.2) {
            best_dist = dist;
            best_idx = i;
          }
        }
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (best_idx < 0) {
    return { _0: 0, _1: undefined };
  }
  let mx;
  let my;
  let mz;
  let cue;
  _L: {
    const _tmp$2 = self.mobs;
    const _tmp$3 = best_idx;
    const _bind$2 = _tmp$3 >>> 0 < _tmp$2.length ? _tmp$2[_tmp$3] : $oob();
    if (_bind$2 === undefined) {
      mx = player.x;
      my = player.y;
      mz = player.z;
      cue = "hurt_impact";
      break _L;
    } else {
      const _Some = _bind$2;
      const _m = _Some;
      const _bind$3 = _m.kind;
      let c;
      switch (_bind$3) {
        case 2: {
          c = "mob_slime";
          break;
        }
        case 3: {
          c = "mob_stalker";
          break;
        }
        default: {
          c = "hurt_impact";
        }
      }
      mx = _m.x;
      my = _m.y;
      mz = _m.z;
      cue = c;
      break _L;
    }
  }
  const dealt = _M0MP49hoskinson11selunecraft3src8entities11EntityWorld8hit__mob(self, best_idx, dmg, player.x, player.z);
  return dealt > 0 ? { _0: dealt, _1: new _M0TP49hoskinson11selunecraft3src8entities9AudioHint(cue, mx, my, mz) } : { _0: 0, _1: undefined };
}
function _M0FP49hoskinson11selunecraft3src8entities9heuristic(x, y, z, gx, gy, gz) {
  const _p = x - gx | 0;
  const _tmp = _p < 0 ? -_p | 0 : _p;
  const _p$2 = y - gy | 0;
  const _tmp$2 = _tmp + (_p$2 < 0 ? -_p$2 | 0 : _p$2) | 0;
  const _p$3 = z - gz | 0;
  return _tmp$2 + (_p$3 < 0 ? -_p$3 | 0 : _p$3) | 0;
}
function _M0FP49hoskinson11selunecraft3src8entities18is__walkable__cell(world, x, y, z) {
  if (x < 1 || (x >= 111 || (z < 1 || z >= 111))) {
    return false;
  }
  if (y < 1 || (y + 1 | 0) >= 48) {
    return false;
  }
  return _M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, x, y - 1 | 0, z) && (!_M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, x, y, z) && !_M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, x, y + 1 | 0, z));
}
function _M0FP49hoskinson11selunecraft3src8entities16find__next__step(world, sx, sy, sz, gx, gy, gz) {
  if (sx === gx && (sy === gy && sz === gz)) {
    return new _M0TP49hoskinson11selunecraft3src8entities8PathStep(true, sx, sy, sz, 0);
  }
  let _tmp;
  const _p = gx - sx | 0;
  if ((_p < 0 ? -_p | 0 : _p) > 16) {
    _tmp = true;
  } else {
    const _p$2 = gz - sz | 0;
    _tmp = (_p$2 < 0 ? -_p$2 | 0 : _p$2) > 16;
  }
  if (_tmp) {
    return new _M0TP49hoskinson11selunecraft3src8entities8PathStep(false, sx, sy, sz, 0);
  }
  const start_key = sy << 14 | sz << 7 | sx;
  const open = new _M0TPB5ArrayGUiiEE([{ _0: _M0FP49hoskinson11selunecraft3src8entities9heuristic(sx, sy, sz, gx, gy, gz), _1: start_key }], 1);
  const _bind = [];
  const g_score = _M0MPB3Map3MapGiiE(new _M0TPB9ArrayViewGUiiEE(_bind, 0, 0), undefined);
  const _bind$2 = [];
  const parent = _M0MPB3Map3MapGiiE(new _M0TPB9ArrayViewGUiiEE(_bind$2, 0, 0), undefined);
  const _bind$3 = [];
  const closed = _M0MPB3Map3MapGibE(new _M0TPB9ArrayViewGUibEE(_bind$3, 0, 0), undefined);
  _M0MPB3Map3setGiiE(g_score, start_key, 0);
  let expanded = 0;
  let best_key = start_key;
  let best_h = _M0FP49hoskinson11selunecraft3src8entities9heuristic(sx, sy, sz, gx, gy, gz);
  let reached = false;
  let dirs_buf = [_M0FP49hoskinson11selunecraft3src8entities16find__next__stepN5tupleS4619, _M0FP49hoskinson11selunecraft3src8entities16find__next__stepN5tupleS4620, _M0FP49hoskinson11selunecraft3src8entities16find__next__stepN5tupleS4621, _M0FP49hoskinson11selunecraft3src8entities16find__next__stepN5tupleS4622];
  let dirs_len = 4;
  while (true) {
    if (!(open.len === 0) && expanded < 256) {
      let best_idx = 0;
      if (0 >= open.len) {
        $panic();
      }
      let best_f = open.buf[0]._0;
      const _bind$4 = open.len;
      let _tmp$2 = 1;
      while (true) {
        const i = _tmp$2;
        if (i < _bind$4) {
          if (i < 0 || i >= open.len) {
            $panic();
          }
          if (open.buf[i]._0 < best_f) {
            if (i < 0 || i >= open.len) {
              $panic();
            }
            best_f = open.buf[i]._0;
            best_idx = i;
          }
          _tmp$2 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _bind$5 = best_idx;
      if (_bind$5 < 0 || _bind$5 >= open.len) {
        $panic();
      }
      const cur = open.buf[_bind$5]._1;
      const last = open.len - 1 | 0;
      if (best_idx !== last) {
        const _bind$6 = best_idx;
        if (last < 0 || last >= open.len) {
          $panic();
        }
        const _bind$7 = open.buf[last];
        if (_bind$6 < 0 || _bind$6 >= open.len) {
          $panic();
        }
        open.buf[_bind$6] = _bind$7;
      }
      _M0MPC15array5Array3popGUiiEE(open);
      if (_M0MPB3Map8containsGibE(closed, cur)) {
        continue;
      }
      _M0MPB3Map3setGibE(closed, cur, true);
      expanded = expanded + 1 | 0;
      const cx = cur & 127;
      const cz = cur >> 7 & 127;
      const cy = cur >> 14;
      const cur_h = _M0FP49hoskinson11selunecraft3src8entities9heuristic(cx, cy, cz, gx, gy, gz);
      if (cur_h < best_h) {
        best_h = cur_h;
        best_key = cur;
      }
      let _tmp$3;
      if (cx === gx) {
        let _tmp$4;
        if (cz === gz) {
          const _p$2 = cy - gy | 0;
          _tmp$4 = (_p$2 < 0 ? -_p$2 | 0 : _p$2) <= 1;
        } else {
          _tmp$4 = false;
        }
        _tmp$3 = _tmp$4;
      } else {
        _tmp$3 = false;
      }
      if (_tmp$3) {
        best_key = cur;
        reached = true;
        break;
      }
      const cur_g = _M0MPC16option6Option10unwrap__orGiE(_M0MPB3Map3getGiiE(g_score, cur), 0);
      const _bind$6 = dirs_len;
      const _bind$7 = dirs_buf;
      let _tmp$4 = 0;
      while (true) {
        const _ = _tmp$4;
        if (_ < _bind$6) {
          const d = _bind$7[_];
          _L: {
            const nx = cx + d._0 | 0;
            const nz = cz + d._1 | 0;
            let _tmp$5;
            const _p$2 = nx - sx | 0;
            if ((_p$2 < 0 ? -_p$2 | 0 : _p$2) > 16) {
              _tmp$5 = true;
            } else {
              const _p$3 = nz - sz | 0;
              _tmp$5 = (_p$3 < 0 ? -_p$3 | 0 : _p$3) > 16;
            }
            if (_tmp$5) {
              break _L;
            }
            let ny = -1;
            if (_M0FP49hoskinson11selunecraft3src8entities18is__walkable__cell(world, nx, cy, nz)) {
              ny = cy;
            } else {
              if (_M0FP49hoskinson11selunecraft3src8entities18is__walkable__cell(world, nx, cy + 1 | 0, nz) && !_M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, cx, cy + 2 | 0, cz)) {
                ny = cy + 1 | 0;
              } else {
                if (_M0FP49hoskinson11selunecraft3src8entities18is__walkable__cell(world, nx, cy - 1 | 0, nz)) {
                  ny = cy - 1 | 0;
                } else {
                  if (_M0FP49hoskinson11selunecraft3src8entities18is__walkable__cell(world, nx, cy - 2 | 0, nz)) {
                    ny = cy - 2 | 0;
                  }
                }
              }
            }
            if (ny < 0) {
              break _L;
            }
            const _p$3 = ny;
            const nkey = _p$3 << 14 | nz << 7 | nx;
            if (_M0MPB3Map8containsGibE(closed, nkey)) {
              break _L;
            }
            const tent_g = cur_g + 1 | 0;
            const prev_g = _M0MPC16option6Option10unwrap__orGiE(_M0MPB3Map3getGiiE(g_score, nkey), 1000000);
            if (tent_g < prev_g) {
              _M0MPB3Map3setGiiE(g_score, nkey, tent_g);
              _M0MPB3Map3setGiiE(parent, nkey, cur);
              const f = tent_g + _M0FP49hoskinson11selunecraft3src8entities9heuristic(nx, ny, nz, gx, gy, gz) | 0;
              _M0MPC15array5Array4pushGUiiEE(open, { _0: f, _1: nkey });
            }
            break _L;
          }
          _tmp$4 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      continue;
    } else {
      break;
    }
  }
  if (best_key === start_key) {
    return new _M0TP49hoskinson11selunecraft3src8entities8PathStep(false, sx, sy, sz, expanded);
  }
  let step_key = best_key;
  let limit = 0;
  while (true) {
    if (limit < 512) {
      limit = limit + 1 | 0;
      const _bind$4 = _M0MPB3Map3getGiiE(parent, step_key);
      if (_bind$4 === undefined) {
        break;
      } else {
        const _Some = _bind$4;
        const _p$2 = _Some;
        if (_p$2 === start_key) {
          break;
        } else {
          step_key = _p$2;
        }
      }
      continue;
    } else {
      break;
    }
  }
  const rx = step_key & 127;
  const rz = step_key >> 7 & 127;
  const ry = step_key >> 14;
  return new _M0TP49hoskinson11selunecraft3src8entities8PathStep(reached || best_key !== start_key, rx, ry, rz, expanded);
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld4step(self, world, player, vitals, inv, mode, sky, dt_ms) {
  const hints = new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8entities9AudioHintE([], 0);
  let player_hurt = false;
  if (dt_ms <= 0) {
    return { _0: false, _1: hints };
  }
  const dt = (dt_ms + 0) / 1000;
  const is_night = sky.tod >= 0.5;
  self.spawn_timer_ms = self.spawn_timer_ms + dt_ms | 0;
  if (self.spawn_timer_ms >= 4000) {
    self.spawn_timer_ms = self.spawn_timer_ms - 4000 | 0;
    _M0MP49hoskinson11selunecraft3src8entities11EntityWorld16run__spawn__pass(self, world, player, sky);
  }
  const px_i = _M0MPC16double6Double7to__int(_M0FPC16double5floor(player.x));
  const py_i = _M0MPC16double6Double7to__int(_M0FPC16double5floor(player.y));
  const pz_i = _M0MPC16double6Double7to__int(_M0FPC16double5floor(player.z));
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      _L: {
        const _tmp$2 = self.mobs;
        const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
        if (_bind === undefined) {
        } else {
          const _Some = _bind;
          const _m = _Some;
          _m.anim = _m.anim + dt;
          if (_m.invuln_ms > 0) {
            _m.invuln_ms = _m.invuln_ms > dt_ms ? _m.invuln_ms - dt_ms | 0 : 0;
          }
          if (_m.attack_cd_ms > 0) {
            _m.attack_cd_ms = _m.attack_cd_ms > dt_ms ? _m.attack_cd_ms - dt_ms | 0 : 0;
          }
          const mx_i = _M0MPC16double6Double7to__int(_M0FPC16double5floor(_m.x));
          const my_i = _M0MPC16double6Double7to__int(_M0FPC16double5floor(_m.y));
          const mz_i = _M0MPC16double6Double7to__int(_M0FPC16double5floor(_m.z));
          if (_M0MP49hoskinson11selunecraft3src8entities7MobKind11is__hostile(_m.kind) && !is_night) {
            const sl = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(world, mx_i, my_i + 1 | 0, mz_i);
            if (sl >= 12) {
              _m.burning = true;
              _m.burn_timer_ms = _m.burn_timer_ms + dt_ms | 0;
              if (_m.burn_timer_ms >= 1000) {
                _m.burn_timer_ms = _m.burn_timer_ms - 1000 | 0;
                const _p = _m.health;
                _m.health = _M0FP59hoskinson11selunecraft3src8survival6kernel13apply__damage(_p < 0 ? 0 : _p > 20 ? 20 : _p, 2);
                if (_m.health <= 0) {
                  const _tmp$3 = self.mobs;
                  if (i >>> 0 < _tmp$3.length) {
                    _tmp$3[i] = undefined;
                  } else {
                    $oob();
                  }
                  self.mob_count = self.mob_count - 1 | 0;
                  break _L;
                }
              }
            } else {
              _m.burning = false;
            }
          } else {
            _m.burning = false;
          }
          const dx_p = player.x - _m.x;
          const dy_p = player.y - _m.y;
          const dz_p = player.z - _m.z;
          const dist_p = Math.sqrt(dx_p * dx_p + dy_p * dy_p + dz_p * dz_p);
          const can_target_player = !vitals.dead && _M0FP49hoskinson11selunecraft3src8survival19mode__takes__damage(mode);
          if (_M0MP49hoskinson11selunecraft3src8entities7MobKind11is__hostile(_m.kind) && (can_target_player && dist_p <= 16)) {
            if (dist_p <= 1.8) {
              _m.ai = 4;
              if (_m.attack_cd_ms === 0) {
                const atk = _M0MP49hoskinson11selunecraft3src8entities7MobKind14attack__damage(_m.kind, _m.is_small);
                const _bind$2 = _m.kind;
                let cause;
                if (_bind$2 === 2) {
                  cause = "Slain by an Umbra-Slime";
                } else {
                  cause = "Slain by a Shadow-Stalker";
                }
                if (_M0MP49hoskinson11selunecraft3src8survival6Vitals14damage_2einner(vitals, atk, cause, mode, false)) {
                  player_hurt = true;
                  const _bind$3 = _m.kind;
                  let cue;
                  if (_bind$3 === 2) {
                    cue = "mob_slime";
                  } else {
                    cue = "mob_stalker";
                  }
                  _M0MPC15array5Array4pushGUiiEE(hints, new _M0TP49hoskinson11selunecraft3src8entities9AudioHint(cue, _m.x, _m.y, _m.z));
                  _M0MPC15array5Array4pushGUiiEE(hints, new _M0TP49hoskinson11selunecraft3src8entities9AudioHint("hurt_impact", player.x, player.y, player.z));
                }
                _m.attack_cd_ms = 1000;
              }
            } else {
              _m.ai = 3;
              let tx = player.x;
              let tz = player.z;
              if (_M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(_m.kind, 3)) {
                const ps = _M0FP49hoskinson11selunecraft3src8entities16find__next__step(world, mx_i, my_i, mz_i, px_i, py_i, pz_i);
                _m.last_astar_nodes = ps.nodes_expanded;
                if (ps.found) {
                  tx = ps.next_x + 0 + 0.5;
                  tz = ps.next_z + 0 + 0.5;
                }
              }
              const dtx = tx - _m.x;
              const dtz = tz - _m.z;
              const dlen = Math.sqrt(dtx * dtx + dtz * dtz);
              if (dlen > 0.05) {
                const speed = _M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(_m.kind, 3) ? 3.1 : 2.2;
                _m.vx = dtx / dlen * speed;
                _m.vz = dtz / dlen * speed;
                _m.yaw = _M0FPC14math5atan2(_m.vx, _m.vz);
                if (_M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(_m.kind, 2) && _m.state_timer_ms <= 0) {
                  _m.vy = 5.4;
                  _m.state_timer_ms = 900;
                  _M0MPC15array5Array4pushGUiiEE(hints, new _M0TP49hoskinson11selunecraft3src8entities9AudioHint("mob_slime", _m.x, _m.y, _m.z));
                }
              }
            }
          } else {
            if (_M0IP49hoskinson11selunecraft3src8entities7AiStatePB2Eq5equal(_m.ai, 2)) {
              _m.state_timer_ms = _m.state_timer_ms - dt_ms | 0;
              if (_m.state_timer_ms <= 0) {
                _m.ai = 0;
                _m.state_timer_ms = 1500;
              } else {
                if (dist_p > 0.05) {
                  _m.vx = -dx_p / dist_p * 3.6;
                  _m.vz = -dz_p / dist_p * 3.6;
                  _m.yaw = _M0FPC14math5atan2(_m.vx, _m.vz);
                }
              }
            } else {
              _m.state_timer_ms = _m.state_timer_ms - dt_ms | 0;
              if (_m.state_timer_ms <= 0) {
                if (_M0IP49hoskinson11selunecraft3src8entities7AiStatePB2Eq5equal(_m.ai, 0)) {
                  _m.ai = 1;
                  _m.yaw = _M0MP49hoskinson11selunecraft3src5world10Xorshift6412next__double(self.rng) * 6.2831853;
                  _m.state_timer_ms = 1500 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 2500) | 0;
                } else {
                  _m.ai = 0;
                  _m.vx = 0;
                  _m.vz = 0;
                  _m.state_timer_ms = 1200 + _M0MP49hoskinson11selunecraft3src5world10Xorshift649next__int(self.rng, 2000) | 0;
                }
              }
              if (_M0IP49hoskinson11selunecraft3src8entities7AiStatePB2Eq5equal(_m.ai, 1)) {
                const speed = _M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(_m.kind, 0) ? 1.6 : 1.4;
                _m.vx = _M0FPC14math3sin(_m.yaw) * speed;
                _m.vz = _M0FPC14math3cos(_m.yaw) * speed;
              }
            }
          }
          const hw = _M0MP49hoskinson11selunecraft3src8entities7MobKind11half__width(_m.kind, _m.is_small);
          const mh = _M0MP49hoskinson11selunecraft3src8entities7MobKind6height(_m.kind, _m.is_small);
          if (_M0IP49hoskinson11selunecraft3src8entities7MobKindPB2Eq5equal(_m.kind, 0)) {
            const gnd = _M0MP49hoskinson11selunecraft3src5world5World13spawn__height(world, mx_i, mz_i) + 0;
            const target_y = gnd + 1.4 + _M0FPC14math3sin(_m.anim * 2.5) * 0.35;
            _m.vy = (target_y - _m.y) * 2;
          } else {
            _m.vy = _m.vy + -22 * dt;
            if (_m.vy < -25) {
              _m.vy = -25;
            }
          }
          const nx = _m.x + _m.vx * dt;
          if (nx > 1 && (nx < 112 + 0 - 1 && !_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__world(world, nx, _m.y, _m.z, hw, mh))) {
            _m.x = nx;
          } else {
            if (_M0IP016_24default__implPB2Eq10not__equalGRP49hoskinson11selunecraft3src8entities7MobKindE(_m.kind, 0) && !_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__world(world, nx, _m.y + 1.05, _m.z, hw, mh)) {
              _m.x = nx;
              _m.y = _m.y + 1.02;
            } else {
              _m.vx = 0;
            }
          }
          const nz = _m.z + _m.vz * dt;
          if (nz > 1 && (nz < 112 + 0 - 1 && !_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__world(world, _m.x, _m.y, nz, hw, mh))) {
            _m.z = nz;
          } else {
            if (_M0IP016_24default__implPB2Eq10not__equalGRP49hoskinson11selunecraft3src8entities7MobKindE(_m.kind, 0) && !_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__world(world, _m.x, _m.y + 1.05, nz, hw, mh)) {
              _m.z = nz;
              _m.y = _m.y + 1.02;
            } else {
              _m.vz = 0;
            }
          }
          const ny = _m.y + _m.vy * dt;
          if (!_M0FP49hoskinson11selunecraft3src7physics21aabb__collides__world(world, _m.x, ny, _m.z, hw, mh)) {
            _m.y = ny;
          } else {
            if (_m.vy < 0) {
              const by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(ny + 0.0001));
              _m.y = (by + 1 | 0) + 0;
            }
            _m.vy = 0;
          }
          if (_m.y < -16) {
            const _tmp$3 = self.mobs;
            if (i >>> 0 < _tmp$3.length) {
              _tmp$3[i] = undefined;
            } else {
              $oob();
            }
            self.mob_count = self.mob_count - 1 | 0;
          }
        }
        break _L;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < 256) {
      _L: {
        const _tmp$3 = self.items;
        const _bind = i >>> 0 < _tmp$3.length ? _tmp$3[i] : $oob();
        if (_bind === undefined) {
        } else {
          const _Some = _bind;
          const _ent = _Some;
          _ent.age_ms = _ent.age_ms + dt_ms | 0;
          if (_ent.age_ms >= 300000) {
            const _tmp$4 = self.items;
            if (i >>> 0 < _tmp$4.length) {
              _tmp$4[i] = undefined;
            } else {
              $oob();
            }
            self.item_count = self.item_count - 1 | 0;
            break _L;
          }
          _ent.vy = _ent.vy + -22 * dt;
          if (_ent.vy < -20) {
            _ent.vy = -20;
          }
          const nx = _ent.x + _ent.vx * dt;
          const nz = _ent.z + _ent.vz * dt;
          const ny = _ent.y + _ent.vy * dt;
          const bx = _M0MPC16double6Double7to__int(_M0FPC16double5floor(_ent.x));
          const bz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(_ent.z));
          const by = _M0MPC16double6Double7to__int(_M0FPC16double5floor(ny));
          if (by >= 0 && _M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, bx, by, bz)) {
            _ent.y = (by + 1 | 0) + 0 + 0.05;
            _ent.vy = 0;
            _ent.vx = _ent.vx * 0.7;
            _ent.vz = _ent.vz * 0.7;
          } else {
            _ent.y = ny;
            _ent.x = nx;
            _ent.z = nz;
          }
          if (!vitals.dead) {
            const dx = _ent.x - player.x;
            const dy = _ent.y - (player.y + 0.7);
            const dz = _ent.z - player.z;
            if (dx * dx + dy * dy + dz * dz <= 2.25) {
              const left = _M0MP49hoskinson11selunecraft3src8survival9Inventory17add__item_2einner(inv, _ent.item, _ent.count, _ent.durability);
              if (left === 0) {
                const _tmp$4 = self.items;
                if (i >>> 0 < _tmp$4.length) {
                  _tmp$4[i] = undefined;
                } else {
                  $oob();
                }
                self.item_count = self.item_count - 1 | 0;
              } else {
                if (left < _ent.count) {
                  _ent.count = left;
                }
              }
            }
          }
        }
        break _L;
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$3 = 0;
  while (true) {
    const i = _tmp$3;
    if (i < 64) {
      const _tmp$4 = self.falling;
      const _bind = i >>> 0 < _tmp$4.length ? _tmp$4[i] : $oob();
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _fb = _Some;
        _fb.tick_acc_ms = _fb.tick_acc_ms + dt_ms | 0;
        while (true) {
          if (_fb.tick_acc_ms >= 50) {
            _fb.tick_acc_ms = _fb.tick_acc_ms - 50 | 0;
            const below_y = _fb.y - 1 | 0;
            if (below_y <= 0 || _M0MP49hoskinson11selunecraft3src5world5World13is__solid__at(world, _fb.x, below_y, _fb.z)) {
              _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(world, _fb.x, _fb.y, _fb.z, _fb.block_id, _fb.meta);
              const _tmp$5 = self.falling;
              if (i >>> 0 < _tmp$5.length) {
                _tmp$5[i] = undefined;
              } else {
                $oob();
              }
              self.falling_count = self.falling_count - 1 | 0;
              break;
            } else {
              _fb.y = below_y;
            }
            continue;
          } else {
            break;
          }
        }
      }
      _tmp$3 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return { _0: player_hurt, _1: hints };
}
function _M0MP49hoskinson11selunecraft3src8entities11EntityWorld15pack__instances(self) {
  const total = (self.mob_count + self.item_count | 0) + self.falling_count | 0;
  const out = $make_array_len_and_init(Math.imul(total, 8) | 0, Math.fround(0));
  let k = 0;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = self.mobs;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _m = _Some;
        let flags = 0;
        if (_m.invuln_ms > 0) {
          flags = flags | 1;
        }
        if (_m.burning) {
          flags = flags | 2;
        }
        if (_m.is_small) {
          flags = flags | 4;
        }
        if (_M0IP49hoskinson11selunecraft3src8entities7AiStatePB2Eq5equal(_m.ai, 4)) {
          flags = flags | 8;
        }
        const _tmp$3 = k;
        if (_tmp$3 >>> 0 < out.length) {
          out[_tmp$3] = Math.fround(_M0MP49hoskinson11selunecraft3src8entities7MobKind7to__int(_m.kind));
        } else {
          $oob();
        }
        const _tmp$4 = k + 1 | 0;
        if (_tmp$4 >>> 0 < out.length) {
          out[_tmp$4] = Math.fround(_m.x);
        } else {
          $oob();
        }
        const _tmp$5 = k + 2 | 0;
        if (_tmp$5 >>> 0 < out.length) {
          out[_tmp$5] = Math.fround(_m.y);
        } else {
          $oob();
        }
        const _tmp$6 = k + 3 | 0;
        if (_tmp$6 >>> 0 < out.length) {
          out[_tmp$6] = Math.fround(_m.z);
        } else {
          $oob();
        }
        const _tmp$7 = k + 4 | 0;
        if (_tmp$7 >>> 0 < out.length) {
          out[_tmp$7] = Math.fround(_m.yaw);
        } else {
          $oob();
        }
        const _tmp$8 = k + 5 | 0;
        if (_tmp$8 >>> 0 < out.length) {
          out[_tmp$8] = Math.fround(_m.anim);
        } else {
          $oob();
        }
        const _tmp$9 = k + 6 | 0;
        if (_tmp$9 >>> 0 < out.length) {
          out[_tmp$9] = Math.fround(_m.health);
        } else {
          $oob();
        }
        const _tmp$10 = k + 7 | 0;
        if (_tmp$10 >>> 0 < out.length) {
          out[_tmp$10] = Math.fround(flags);
        } else {
          $oob();
        }
        k = k + 8 | 0;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < 256) {
      const _tmp$3 = self.items;
      const _bind = i >>> 0 < _tmp$3.length ? _tmp$3[i] : $oob();
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _ent = _Some;
        const _tmp$4 = k;
        if (_tmp$4 >>> 0 < out.length) {
          out[_tmp$4] = Math.fround(4);
        } else {
          $oob();
        }
        const _tmp$5 = k + 1 | 0;
        if (_tmp$5 >>> 0 < out.length) {
          out[_tmp$5] = Math.fround(_ent.x);
        } else {
          $oob();
        }
        const _tmp$6 = k + 2 | 0;
        if (_tmp$6 >>> 0 < out.length) {
          out[_tmp$6] = Math.fround(_ent.y);
        } else {
          $oob();
        }
        const _tmp$7 = k + 3 | 0;
        if (_tmp$7 >>> 0 < out.length) {
          out[_tmp$7] = Math.fround(_ent.z);
        } else {
          $oob();
        }
        const _tmp$8 = k + 4 | 0;
        if (_tmp$8 >>> 0 < out.length) {
          out[_tmp$8] = Math.fround((_ent.age_ms + 0) * 0.002);
        } else {
          $oob();
        }
        const _tmp$9 = k + 5 | 0;
        if (_tmp$9 >>> 0 < out.length) {
          out[_tmp$9] = Math.fround((_ent.age_ms + 0) * 0.001);
        } else {
          $oob();
        }
        const _tmp$10 = k + 6 | 0;
        if (_tmp$10 >>> 0 < out.length) {
          out[_tmp$10] = Math.fround(_ent.count);
        } else {
          $oob();
        }
        const _tmp$11 = k + 7 | 0;
        if (_tmp$11 >>> 0 < out.length) {
          out[_tmp$11] = Math.fround(_M0MP49hoskinson11selunecraft3src8survival6ItemId8tile__id(_ent.item));
        } else {
          $oob();
        }
        k = k + 8 | 0;
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let _tmp$3 = 0;
  while (true) {
    const i = _tmp$3;
    if (i < 64) {
      const _tmp$4 = self.falling;
      const _bind = i >>> 0 < _tmp$4.length ? _tmp$4[i] : $oob();
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _fb = _Some;
        const tile = _fb.block_id === 27 ? 38 : 4;
        const _tmp$5 = k;
        if (_tmp$5 >>> 0 < out.length) {
          out[_tmp$5] = Math.fround(5);
        } else {
          $oob();
        }
        const _tmp$6 = k + 1 | 0;
        if (_tmp$6 >>> 0 < out.length) {
          out[_tmp$6] = Math.fround(_fb.x + 0 + 0.5);
        } else {
          $oob();
        }
        const _tmp$7 = k + 2 | 0;
        if (_tmp$7 >>> 0 < out.length) {
          out[_tmp$7] = Math.fround(_fb.y + 0);
        } else {
          $oob();
        }
        const _tmp$8 = k + 3 | 0;
        if (_tmp$8 >>> 0 < out.length) {
          out[_tmp$8] = Math.fround(_fb.z + 0 + 0.5);
        } else {
          $oob();
        }
        const _tmp$9 = k + 4 | 0;
        if (_tmp$9 >>> 0 < out.length) {
          out[_tmp$9] = Math.fround(0);
        } else {
          $oob();
        }
        const _tmp$10 = k + 5 | 0;
        if (_tmp$10 >>> 0 < out.length) {
          out[_tmp$10] = Math.fround(0);
        } else {
          $oob();
        }
        const _tmp$11 = k + 6 | 0;
        if (_tmp$11 >>> 0 < out.length) {
          out[_tmp$11] = Math.fround(_fb.block_id);
        } else {
          $oob();
        }
        const _tmp$12 = k + 7 | 0;
        if (_tmp$12 >>> 0 < out.length) {
          out[_tmp$12] = Math.fround(tile);
        } else {
          $oob();
        }
        k = k + 8 | 0;
      }
      _tmp$3 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return out;
}
function _M0FP49hoskinson11selunecraft3src6mesher16facing__to__face(facing) {
  const _bind = facing & 3;
  switch (_bind) {
    case 0: {
      return 4;
    }
    case 1: {
      return 3;
    }
    case 2: {
      return 5;
    }
    default: {
      return 2;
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
        const near_emissive = _M0FP49hoskinson11selunecraft3src5world19block__is__emissive(_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y + 1 | 0, z)) || (_M0FP49hoskinson11selunecraft3src5world19block__is__emissive(_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y - 1 | 0, z)) || (_M0FP49hoskinson11selunecraft3src5world19block__is__emissive(_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x + 1 | 0, y, z)) || (_M0FP49hoskinson11selunecraft3src5world19block__is__emissive(_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x - 1 | 0, y, z)) || (_M0FP49hoskinson11selunecraft3src5world19block__is__emissive(_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y, z + 1 | 0)) || _M0FP49hoskinson11selunecraft3src5world19block__is__emissive(_M0MP49hoskinson11selunecraft3src5world5World10get__block(world, x, y, z - 1 | 0))))));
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
    case 13: {
      return 15;
    }
    case 14: {
      return 16;
    }
    case 15: {
      return 17;
    }
    case 16: {
      return 18;
    }
    case 17: {
      return 19;
    }
    case 18: {
      return face === 0 ? 20 : face === 1 ? 16 : 21;
    }
    case 19: {
      const meta = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(world, x, y, z);
      const front = _M0FP49hoskinson11selunecraft3src6mesher16facing__to__face(meta >> 4 & 3);
      return face === 0 || face === 1 ? 25 : face === front ? ((meta & 1) !== 0 ? 23 : 22) : 24;
    }
    case 20: {
      const meta$2 = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(world, x, y, z);
      const front$2 = _M0FP49hoskinson11selunecraft3src6mesher16facing__to__face(meta$2 >> 4 & 3);
      return face === 0 || face === 1 ? 28 : face === front$2 ? 26 : 27;
    }
    case 21: {
      return 29;
    }
    case 22: {
      return (_M0MP49hoskinson11selunecraft3src5world5World9get__meta(world, x, y, z) & 2) !== 0 ? 31 : 30;
    }
    case 23: {
      return 32;
    }
    case 24: {
      return face === 0 || face === 1 ? 34 : 33;
    }
    case 25: {
      return 35;
    }
    case 26: {
      return face === 0 || face === 1 ? 36 : 37;
    }
    case 27: {
      return 38;
    }
    case 28: {
      return face === 0 || face === 1 ? 40 : 39;
    }
    case 29: {
      return 41;
    }
    case 30: {
      return 42;
    }
    case 31: {
      return 43;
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
function _M0FP49hoskinson11selunecraft3src6mesher20sample__face__lights(world, wx, ly, wz, nx, ny, nz, id, em_level) {
  const nb_b = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(world, wx + nx | 0, ly + ny | 0, wz + nz | 0);
  let bl;
  if (em_level > 0) {
    bl = em_level;
  } else {
    if (!_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id)) {
      const self_b = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(world, wx, ly, wz);
      bl = self_b > nb_b ? self_b : nb_b;
    } else {
      bl = nb_b;
    }
  }
  const nb_s = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(world, wx + nx | 0, ly + ny | 0, wz + nz | 0);
  let sl;
  if (!_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(id)) {
    const self_s = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(world, wx, ly, wz);
    sl = self_s > nb_s ? self_s : nb_s;
  } else {
    sl = nb_s;
  }
  return { _0: bl + 0, _1: sl + 0 };
}
function _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x, y, z, u, v, tile, shade, ao, emissive, block_light, sky_light) {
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
  _M0MPC15array5Array4pushGdE(buf, sky_light);
}
function _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x0, y0, z0, u0, v0, ao0, x1, y1, z1, u1, v1, ao1, x2, y2, z2, u2, v2, ao2, x3, y3, z3, u3, v3, ao3, tile, shade, emissive, block_light, sky_light) {
  if (ao0 + ao2 < ao1 + ao3) {
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light);
    return;
  } else {
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light);
    _M0FP49hoskinson11selunecraft3src6mesher12push__vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light);
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src6mesher17emit__cross__quad(buf, fx, fy, fz, tile, em, bl, sl) {
  const x0 = fx + 0.15;
  const x1 = fx + 1 - 0.15;
  const z0 = fz + 0.15;
  const z1 = fz + 1 - 0.15;
  const y1 = fy + 0.92;
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x0, fy, z0, 0, 1, 1, x1, fy, z1, 1, 1, 1, x1, y1, z1, 1, 0, 1, x0, y1, z0, 0, 0, 1, tile, 0.95, em, bl, sl);
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x1, fy, z1, 0, 1, 1, x0, fy, z0, 1, 1, 1, x0, y1, z0, 1, 0, 1, x1, y1, z1, 0, 0, 1, tile, 0.95, em, bl, sl);
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x0, fy, z1, 0, 1, 1, x1, fy, z0, 1, 1, 1, x1, y1, z0, 1, 0, 1, x0, y1, z1, 0, 0, 1, tile, 0.88, em, bl, sl);
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x1, fy, z0, 0, 1, 1, x0, fy, z1, 1, 1, 1, x0, y1, z1, 1, 0, 1, x1, y1, z0, 0, 0, 1, tile, 0.88, em, bl, sl);
  return 4;
}
function _M0FP49hoskinson11selunecraft3src6mesher15emit__thin__box(buf, fx, fy, fz, meta, tile, bl, sl) {
  const base_facing = meta >> 4 & 3;
  const is_open = (meta & 1) !== 0;
  const eff = is_open ? base_facing + 1 & 3 : base_facing;
  let x0;
  let x1;
  let z0;
  let z1;
  _L: {
    switch (eff) {
      case 0: {
        x0 = fx;
        x1 = fx + 1;
        z0 = fz;
        z1 = fz + 0.1875;
        break _L;
      }
      case 1: {
        x0 = fx + 1 - 0.1875;
        x1 = fx + 1;
        z0 = fz;
        z1 = fz + 1;
        break _L;
      }
      case 2: {
        x0 = fx;
        x1 = fx + 1;
        z0 = fz + 1 - 0.1875;
        z1 = fz + 1;
        break _L;
      }
      default: {
        x0 = fx;
        x1 = fx + 0.1875;
        z0 = fz;
        z1 = fz + 1;
        break _L;
      }
    }
  }
  const y1 = fy + 1;
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x0, y1, z1, 0, 1, 1, x1, y1, z1, 1, 1, 1, x1, y1, z0, 1, 0, 1, x0, y1, z0, 0, 0, 1, tile, 1, 0, bl, sl);
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x0, fy, z0, 0, 0, 1, x1, fy, z0, 1, 0, 1, x1, fy, z1, 1, 1, 1, x0, fy, z1, 0, 1, 1, tile, 0.55, 0, bl, sl);
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x1, fy, z1, 0, 1, 1, x1, fy, z0, 1, 1, 1, x1, y1, z0, 1, 0, 1, x1, y1, z1, 0, 0, 1, tile, 0.85, 0, bl, sl);
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x0, fy, z0, 0, 1, 1, x0, fy, z1, 1, 1, 1, x0, y1, z1, 1, 0, 1, x0, y1, z0, 0, 0, 1, tile, 0.85, 0, bl, sl);
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x0, fy, z1, 0, 1, 1, x1, fy, z1, 1, 1, 1, x1, y1, z1, 1, 0, 1, x0, y1, z1, 0, 0, 1, tile, 0.75, 0, bl, sl);
  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, x1, fy, z0, 0, 1, 1, x0, fy, z0, 1, 1, 1, x0, y1, z0, 1, 0, 1, x1, y1, z0, 0, 0, 1, tile, 0.75, 0, bl, sl);
  return 6;
}
function _M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(block_id, nb_id) {
  return block_id === 5 ? nb_id === 0 || (nb_id === 21 || (nb_id === 29 || nb_id === 30)) : block_id === 9 ? nb_id !== 9 : block_id === 7 || block_id === 25 ? nb_id !== block_id && !_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(nb_id) : !_M0FP49hoskinson11selunecraft3src5world17block__is__opaque(nb_id);
}
function _M0FP49hoskinson11selunecraft3src6mesher11mesh__chunk(world, chunk_idx) {
  if (chunk_idx < 0 || chunk_idx >= world.chunks.len) {
    return new _M0TP49hoskinson11selunecraft3src6mesher9ChunkMesh(0, 0, new _M0TPB5ArrayGdE([], 0), new _M0TPB5ArrayGdE([], 0), new _M0TPB5ArrayGdE([], 0), new _M0TPB5ArrayGdE([], 0), 0, 0, 0);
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
  const cutout = new _M0TPB5ArrayGdE([], 0);
  let glass_quads = 0;
  let cutout_quads = 0;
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
                const meta = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(world, wx, ly, wz);
                const em_level = _M0FP49hoskinson11selunecraft3src5world27block__emission__with__meta(id, meta);
                const is_em = em_level > 0;
                const em = is_em ? 1 : 0;
                const fx = wx + 0;
                const fy = ly + 0;
                const fz = wz + 0;
                if (id === 21 || (id === 29 || id === 30)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 4);
                  const bl = is_em ? em_level + 0 : _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(world, wx, ly, wz) + 0;
                  const sl = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(world, wx, ly, wz) + 0;
                  const emitted = _M0FP49hoskinson11selunecraft3src6mesher17emit__cross__quad(cutout, fx, fy, fz, tile, em, bl, sl);
                  cutout_quads = cutout_quads + emitted | 0;
                  quads = quads + emitted | 0;
                  break _L;
                }
                if (id === 22) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 4);
                  const bl = _M0MP49hoskinson11selunecraft3src5world5World17get__block__light(world, wx, ly, wz) + 0;
                  const sl = _M0MP49hoskinson11selunecraft3src5world5World15get__sky__light(world, wx, ly, wz) + 0;
                  const emitted = _M0FP49hoskinson11selunecraft3src6mesher15emit__thin__box(cutout, fx, fy, fz, meta, tile, bl, sl);
                  cutout_quads = cutout_quads + emitted | 0;
                  quads = quads + emitted | 0;
                  break _L;
                }
                const is_water = id === 5;
                const is_glass = id === 9;
                const is_cutout = _M0FP49hoskinson11selunecraft3src5world17block__is__cutout(id);
                const buf = is_water ? water : is_glass ? glass : is_cutout ? cutout : solid;
                const fx1 = fx + 1;
                const fz1 = fz + 1;
                let fy1;
                if (is_water && _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly + 1 | 0, wz) !== 5) {
                  const lv = meta & 7;
                  const h = 0.88 - (lv + 0) * 0.1;
                  fy1 = fy + (h < 0.15 ? 0.15 : h);
                } else {
                  fy1 = fy + 1;
                }
                const nb_top = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly + 1 | 0, wz);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_top)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 0);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(0);
                  const _bind$2 = _M0FP49hoskinson11selunecraft3src6mesher20sample__face__lights(world, wx, ly, wz, 0, 1, 0, id, em_level);
                  const _bl = _bind$2._0;
                  const _sl = _bind$2._1;
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 1, 0, -1, 0, 0, 0, 0, 1, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 1, 0, 1, 0, 0, 0, 0, 1, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 1, 0, 1, 0, 0, 0, 0, -1, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 1, 0, -1, 0, 0, 0, 0, -1, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx, fy1, fz1, 0, 1, ao0, fx1, fy1, fz1, 1, 1, ao1, fx1, fy1, fz, 1, 0, ao2, fx, fy1, fz, 0, 0, ao3, tile, sh, em, _bl, _sl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                  if (is_cutout) {
                    cutout_quads = cutout_quads + 1 | 0;
                  }
                }
                if (ly > 0) {
                  const nb_bot = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly - 1 | 0, wz);
                  if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_bot)) {
                    const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 1);
                    const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(1);
                    const _bind$2 = _M0FP49hoskinson11selunecraft3src6mesher20sample__face__lights(world, wx, ly, wz, 0, -1, 0, id, em_level);
                    const _bl = _bind$2._0;
                    const _sl = _bind$2._1;
                    const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, -1, 0, -1, 0, 0, 0, 0, -1, is_em);
                    const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, -1, 0, 1, 0, 0, 0, 0, -1, is_em);
                    const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, -1, 0, 1, 0, 0, 0, 0, 1, is_em);
                    const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, -1, 0, -1, 0, 0, 0, 0, 1, is_em);
                    _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx, fy, fz, 0, 0, ao0, fx1, fy, fz, 1, 0, ao1, fx1, fy, fz1, 1, 1, ao2, fx, fy, fz1, 0, 1, ao3, tile, sh, em, _bl, _sl);
                    quads = quads + 1 | 0;
                    if (is_glass) {
                      glass_quads = glass_quads + 1 | 0;
                    }
                    if (is_cutout) {
                      cutout_quads = cutout_quads + 1 | 0;
                    }
                  }
                }
                const nb_east = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx + 1 | 0, ly, wz);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_east)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 2);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(2);
                  const _bind$2 = _M0FP49hoskinson11selunecraft3src6mesher20sample__face__lights(world, wx, ly, wz, 1, 0, 0, id, em_level);
                  const _bl = _bind$2._0;
                  const _sl = _bind$2._1;
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 1, 0, 0, 0, -1, 0, 0, 0, 1, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 1, 0, 0, 0, -1, 0, 0, 0, -1, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 1, 0, 0, 0, 1, 0, 0, 0, -1, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 1, 0, 0, 0, 1, 0, 0, 0, 1, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx1, fy, fz1, 0, 1, ao0, fx1, fy, fz, 1, 1, ao1, fx1, fy1, fz, 1, 0, ao2, fx1, fy1, fz1, 0, 0, ao3, tile, sh, em, _bl, _sl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                  if (is_cutout) {
                    cutout_quads = cutout_quads + 1 | 0;
                  }
                }
                const nb_west = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx - 1 | 0, ly, wz);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_west)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 3);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(3);
                  const _bind$2 = _M0FP49hoskinson11selunecraft3src6mesher20sample__face__lights(world, wx, ly, wz, -1, 0, 0, id, em_level);
                  const _bl = _bind$2._0;
                  const _sl = _bind$2._1;
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, -1, 0, 0, 0, -1, 0, 0, 0, -1, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, -1, 0, 0, 0, -1, 0, 0, 0, 1, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, -1, 0, 0, 0, 1, 0, 0, 0, 1, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, -1, 0, 0, 0, 1, 0, 0, 0, -1, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx, fy, fz, 0, 1, ao0, fx, fy, fz1, 1, 1, ao1, fx, fy1, fz1, 1, 0, ao2, fx, fy1, fz, 0, 0, ao3, tile, sh, em, _bl, _sl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                  if (is_cutout) {
                    cutout_quads = cutout_quads + 1 | 0;
                  }
                }
                const nb_south = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly, wz + 1 | 0);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_south)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 4);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(4);
                  const _bind$2 = _M0FP49hoskinson11selunecraft3src6mesher20sample__face__lights(world, wx, ly, wz, 0, 0, 1, id, em_level);
                  const _bl = _bind$2._0;
                  const _sl = _bind$2._1;
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, 1, -1, 0, 0, 0, -1, 0, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, 1, 1, 0, 0, 0, -1, 0, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, 1, 1, 0, 0, 0, 1, 0, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, 1, -1, 0, 0, 0, 1, 0, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx, fy, fz1, 0, 1, ao0, fx1, fy, fz1, 1, 1, ao1, fx1, fy1, fz1, 1, 0, ao2, fx, fy1, fz1, 0, 0, ao3, tile, sh, em, _bl, _sl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                  if (is_cutout) {
                    cutout_quads = cutout_quads + 1 | 0;
                  }
                }
                const nb_north = _M0MP49hoskinson11selunecraft3src5world5World10get__block(world, wx, ly, wz - 1 | 0);
                if (_M0FP49hoskinson11selunecraft3src6mesher18should__emit__face(id, nb_north)) {
                  const tile = _M0FP49hoskinson11selunecraft3src6mesher17block__face__tile(world, wx, ly, wz, id, 5);
                  const sh = _M0FP49hoskinson11selunecraft3src6mesher11face__shade(5);
                  const _bind$2 = _M0FP49hoskinson11selunecraft3src6mesher20sample__face__lights(world, wx, ly, wz, 0, 0, -1, id, em_level);
                  const _bl = _bind$2._0;
                  const _sl = _bind$2._1;
                  const ao0 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, -1, 1, 0, 0, 0, -1, 0, is_em);
                  const ao1 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, -1, -1, 0, 0, 0, -1, 0, is_em);
                  const ao2 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, -1, -1, 0, 0, 0, 1, 0, is_em);
                  const ao3 = is_water ? 1 : _M0FP49hoskinson11selunecraft3src6mesher18sample__corner__ao(world, wx, ly, wz, 0, 0, -1, 1, 0, 0, 0, 1, 0, is_em);
                  _M0FP49hoskinson11selunecraft3src6mesher10emit__quad(buf, fx1, fy, fz, 0, 1, ao0, fx, fy, fz, 1, 1, ao1, fx, fy1, fz, 1, 0, ao2, fx1, fy1, fz, 0, 0, ao3, tile, sh, em, _bl, _sl);
                  quads = quads + 1 | 0;
                  if (is_glass) {
                    glass_quads = glass_quads + 1 | 0;
                  }
                  if (is_cutout) {
                    cutout_quads = cutout_quads + 1 | 0;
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
  return new _M0TP49hoskinson11selunecraft3src6mesher9ChunkMesh(cx, cz, solid, water, glass, cutout, glass_quads, cutout_quads, quads);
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
function _M0FP49hoskinson11selunecraft3src3web24write__save__slot__tuple(buf, idx, slot) {
  if (slot.$tag === 0) {
    return false;
  } else {
    const _Stack = slot;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _dur = _Stack._2;
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 91);
    const _p = _M0MPC13int3Int18to__string_2einner(idx, 10);
    buf.val = `${buf.val}${_p}`;
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
    _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival6ItemId7to__key(_it));
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
    const _p$2 = _M0MPC13int3Int18to__string_2einner(_c, 10);
    buf.val = `${buf.val}${_p$2}`;
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
    const _p$3 = _M0MPC13int3Int18to__string_2einner(_dur, 10);
    buf.val = `${buf.val}${_p$3}`;
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
    return true;
  }
}
function _M0FP49hoskinson11selunecraft3src3web26write__furnace__slot__json(buf, slot) {
  if (slot.$tag === 0) {
    const _p = "null";
    buf.val = `${buf.val}${_p}`;
    return;
  } else {
    const _Stack = slot;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _dur = _Stack._2;
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 91);
    _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival6ItemId7to__key(_it));
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
    const _p = _M0MPC13int3Int18to__string_2einner(_c, 10);
    buf.val = `${buf.val}${_p}`;
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
    const _p$2 = _M0MPC13int3Int18to__string_2einner(_dur, 10);
    buf.val = `${buf.val}${_p$2}`;
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src3web19float32__buf__empty() {
  return _M0FP49hoskinson11selunecraft3src3web14js__f32__empty();
}
function _M0FP49hoskinson11selunecraft3src3web21create__engine__state(seed, mode, difficulty) {
  const w = _M0MP49hoskinson11selunecraft3src5world5World8generate(seed);
  const p = _M0MP49hoskinson11selunecraft3src7physics6Player5spawn(w);
  let inv;
  if (mode === 1) {
    inv = _M0MP49hoskinson11selunecraft3src8survival9Inventory13new__creative();
  } else {
    inv = _M0MP49hoskinson11selunecraft3src8survival9Inventory22new__survival__starter();
  }
  const entities = _M0MP49hoskinson11selunecraft3src8entities11EntityWorld3new(seed);
  const sky = _M0MP49hoskinson11selunecraft3src8survival8SkyState11new_2einner(0.25, 0);
  _M0MP49hoskinson11selunecraft3src8entities11EntityWorld16run__spawn__pass(entities, w, p, sky);
  return new _M0TP49hoskinson11selunecraft3src3web11EngineState(w, p, mode, difficulty, _M0MP49hoskinson11selunecraft3src8survival6Vitals3new(), inv, _M0MP49hoskinson11selunecraft3src8survival14ContainerStore3new(), _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore3new(), _M0MP49hoskinson11selunecraft3src8survival13BreakProgress3new(), sky, entities, _M0MP49hoskinson11selunecraft3src5world10Xorshift643new(BigInt.asUintN(64, seed ^ 6778177108469350402n)), false, "", undefined, 0, 15000, false, new _M0TPB5ArrayGRP49hoskinson11selunecraft3src3web10AudioEventE([], 0), _M0FP49hoskinson11selunecraft3src3web19float32__buf__empty(), _M0FP49hoskinson11selunecraft3src3web19float32__buf__empty(), _M0FP49hoskinson11selunecraft3src3web19float32__buf__empty(), _M0FP49hoskinson11selunecraft3src3web19float32__buf__empty());
}
function _M0FP49hoskinson11selunecraft3src3web20get__or__init__state() {
  const _bind = _M0FP49hoskinson11selunecraft3src3web13engine__state.val;
  if (_bind === undefined) {
    const st = _M0FP49hoskinson11selunecraft3src3web21create__engine__state(42n, 1, 0);
    _M0FP49hoskinson11selunecraft3src3web13engine__state.val = st;
    return st;
  } else {
    const _Some = _bind;
    return _Some;
  }
}
function _M0FP49hoskinson11selunecraft3src3web12safe__finite(v) {
  return v !== v || (v > _M0FPB18double__max__value || v < _M0FPB18double__min__value) ? 0 : v;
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
function _M0FP49hoskinson11selunecraft3src3web8mc__save() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const w = st.world;
  const p = st.player;
  const v = st.vitals;
  const base = _M0MP49hoskinson11selunecraft3src5world5World8generate(w.seed);
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(512);
  const _p = "{\"schema\":\"";
  buf.val = `${buf.val}${_p}`;
  const _p$2 = "selunecraft-save/2";
  buf.val = `${buf.val}${_p$2}`;
  const _p$3 = "\",\"seed\":\"";
  buf.val = `${buf.val}${_p$3}`;
  const _p$4 = _M0MPC16uint646UInt6418to__string_2einner(w.seed, 10);
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = "\",\"mode\":";
  buf.val = `${buf.val}${_p$5}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival8GameMode8to__name(st.mode));
  const _p$6 = ",\"tod\":";
  buf.val = `${buf.val}${_p$6}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, st.sky.tod);
  const _p$7 = ",\"lunar_phase\":";
  buf.val = `${buf.val}${_p$7}`;
  const _p$8 = _M0MPC13int3Int18to__string_2einner(st.sky.lunar_phase, 10);
  buf.val = `${buf.val}${_p$8}`;
  const _p$9 = ",\"player\":{\"x\":";
  buf.val = `${buf.val}${_p$9}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.x);
  const _p$10 = ",\"y\":";
  buf.val = `${buf.val}${_p$10}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.y);
  const _p$11 = ",\"z\":";
  buf.val = `${buf.val}${_p$11}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.z);
  const _p$12 = ",\"yaw\":";
  buf.val = `${buf.val}${_p$12}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.yaw);
  const _p$13 = ",\"pitch\":";
  buf.val = `${buf.val}${_p$13}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, p.pitch);
  const _p$14 = ",\"health\":";
  buf.val = `${buf.val}${_p$14}`;
  const _p$15 = _M0MPC13int3Int18to__string_2einner(v.health, 10);
  buf.val = `${buf.val}${_p$15}`;
  const _p$16 = ",\"hunger\":";
  buf.val = `${buf.val}${_p$16}`;
  const _p$17 = _M0MPC13int3Int18to__string_2einner(v.hunger, 10);
  buf.val = `${buf.val}${_p$17}`;
  const _p$18 = ",\"oxygen\":";
  buf.val = `${buf.val}${_p$18}`;
  const _p$19 = _M0MPC13int3Int18to__string_2einner(v.oxygen, 10);
  buf.val = `${buf.val}${_p$19}`;
  const _p$20 = ",\"difficulty\":";
  buf.val = `${buf.val}${_p$20}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival10Difficulty8to__name(st.difficulty));
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  const _p$21 = ",\"inventory\":[";
  buf.val = `${buf.val}${_p$21}`;
  let first_inv = true;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 36) {
      const _tmp$2 = st.inv.slots;
      const _bind = i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob();
      if (_bind.$tag === 0) {
      } else {
        if (!first_inv) {
          _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
        }
        _M0FP49hoskinson11selunecraft3src3web24write__save__slot__tuple(buf, i, _bind);
        first_inv = false;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
  const _p$22 = ",\"containers\":[";
  buf.val = `${buf.val}${_p$22}`;
  let first_c = true;
  const _it = _M0MPB3Map4iterGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(st.chests.chests);
  while (true) {
    const _bind = _M0MPB4Iter4nextGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(_it);
    if (_bind === undefined) {
      break;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      const _pos = _entry._0;
      const _cont = _entry._1;
      if (!first_c) {
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      }
      first_c = false;
      const _p$23 = "[[";
      buf.val = `${buf.val}${_p$23}`;
      const _p$24 = _M0MPC13int3Int18to__string_2einner(_pos.x, 10);
      buf.val = `${buf.val}${_p$24}`;
      _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      const _p$25 = _M0MPC13int3Int18to__string_2einner(_pos.y, 10);
      buf.val = `${buf.val}${_p$25}`;
      _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      const _p$26 = _M0MPC13int3Int18to__string_2einner(_pos.z, 10);
      buf.val = `${buf.val}${_p$26}`;
      const _p$27 = "],[";
      buf.val = `${buf.val}${_p$27}`;
      let first_cs = true;
      let _tmp$2 = 0;
      while (true) {
        const i = _tmp$2;
        if (i < 27) {
          const _tmp$3 = _cont.slots;
          const _bind$2 = i >>> 0 < _tmp$3.length ? _tmp$3[i] : $oob();
          if (_bind$2.$tag === 0) {
          } else {
            if (!first_cs) {
              _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
            }
            _M0FP49hoskinson11selunecraft3src3web24write__save__slot__tuple(buf, i, _bind$2);
            first_cs = false;
          }
          _tmp$2 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _p$28 = "]]";
      buf.val = `${buf.val}${_p$28}`;
      continue;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
  const _p$23 = ",\"furnaces\":[";
  buf.val = `${buf.val}${_p$23}`;
  let first_f = true;
  const _it$2 = _M0MPB3Map4iterGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(st.furnaces.furnaces);
  while (true) {
    const _bind = _M0MPB4Iter4nextGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(_it$2);
    if (_bind === undefined) {
      break;
    } else {
      const _Some = _bind;
      const _entry = _Some;
      const _pos = _entry._0;
      const _furn = _entry._1;
      if (!first_f) {
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      }
      first_f = false;
      const _p$24 = "[[";
      buf.val = `${buf.val}${_p$24}`;
      const _p$25 = _M0MPC13int3Int18to__string_2einner(_pos.x, 10);
      buf.val = `${buf.val}${_p$25}`;
      _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      const _p$26 = _M0MPC13int3Int18to__string_2einner(_pos.y, 10);
      buf.val = `${buf.val}${_p$26}`;
      _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      const _p$27 = _M0MPC13int3Int18to__string_2einner(_pos.z, 10);
      buf.val = `${buf.val}${_p$27}`;
      const _p$28 = "],{\"input\":";
      buf.val = `${buf.val}${_p$28}`;
      _M0FP49hoskinson11selunecraft3src3web26write__furnace__slot__json(buf, _furn.input);
      const _p$29 = ",\"fuel\":";
      buf.val = `${buf.val}${_p$29}`;
      _M0FP49hoskinson11selunecraft3src3web26write__furnace__slot__json(buf, _furn.fuel);
      const _p$30 = ",\"output\":";
      buf.val = `${buf.val}${_p$30}`;
      _M0FP49hoskinson11selunecraft3src3web26write__furnace__slot__json(buf, _furn.output);
      const _p$31 = ",\"burn_left_ms\":";
      buf.val = `${buf.val}${_p$31}`;
      const _p$32 = _M0MPC13int3Int18to__string_2einner(_furn.burn_left_ms, 10);
      buf.val = `${buf.val}${_p$32}`;
      const _p$33 = ",\"progress_ms\":";
      buf.val = `${buf.val}${_p$33}`;
      const _p$34 = _M0MPC13int3Int18to__string_2einner(_furn.progress_ms, 10);
      buf.val = `${buf.val}${_p$34}`;
      const _p$35 = ",\"alloy_primed\":";
      buf.val = `${buf.val}${_p$35}`;
      const _p$36 = _furn.alloy_primed ? "true" : "false";
      buf.val = `${buf.val}${_p$36}`;
      const _p$37 = "}]";
      buf.val = `${buf.val}${_p$37}`;
      continue;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
  const _p$24 = ",\"entities\":[";
  buf.val = `${buf.val}${_p$24}`;
  let first_e = true;
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < 64) {
      const _tmp$3 = st.entities.mobs;
      const _bind = i >>> 0 < _tmp$3.length ? _tmp$3[i] : $oob();
      if (_bind === undefined) {
      } else {
        const _Some = _bind;
        const _m = _Some;
        if (!first_e) {
          _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
        }
        first_e = false;
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 91);
        _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8entities7MobKind7to__key(_m.kind));
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
        _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, _m.x);
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
        _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, _m.y);
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
        _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, _m.z);
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
        const _p$25 = _M0MPC13int3Int18to__string_2einner(_m.health, 10);
        buf.val = `${buf.val}${_p$25}`;
        if (_m.is_small) {
          const _p$26 = ",true";
          buf.val = `${buf.val}${_p$26}`;
        }
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
  const _p$25 = ",\"voxel_delta\":[";
  buf.val = `${buf.val}${_p$25}`;
  let first_d = true;
  let _tmp$3 = 0;
  while (true) {
    const y = _tmp$3;
    if (y < 48) {
      let _tmp$4 = 0;
      while (true) {
        const z = _tmp$4;
        if (z < 112) {
          let _tmp$5 = 0;
          while (true) {
            const x = _tmp$5;
            if (x < 112) {
              const cur_b = _M0MP49hoskinson11selunecraft3src5world5World10get__block(w, x, y, z);
              const cur_m = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(w, x, y, z);
              const base_b = _M0MP49hoskinson11selunecraft3src5world5World10get__block(base, x, y, z);
              const base_m = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(base, x, y, z);
              if (cur_b !== base_b || cur_m !== base_m) {
                const vidx = (Math.imul((Math.imul(y, 112) | 0) + z | 0, 112) | 0) + x | 0;
                if (!first_d) {
                  _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
                }
                first_d = false;
                _M0IPB13StringBuilderPB6Logger11write__char(buf, 91);
                const _p$26 = _M0MPC13int3Int18to__string_2einner(vidx, 10);
                buf.val = `${buf.val}${_p$26}`;
                _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
                const _p$27 = _M0MPC13int3Int18to__string_2einner(cur_b, 10);
                buf.val = `${buf.val}${_p$27}`;
                _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
                const _p$28 = _M0MPC13int3Int18to__string_2einner(cur_m, 10);
                buf.val = `${buf.val}${_p$28}`;
                _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
              }
              _tmp$5 = x + 1 | 0;
              continue;
            } else {
              break;
            }
          }
          _tmp$4 = z + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      _tmp$3 = y + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _p$26 = "]}";
  buf.val = `${buf.val}${_p$26}`;
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web19parse__u64__decimal(s) {
  if (s.length === 0) {
    return undefined;
  }
  let acc = 0n;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < s.length) {
      const ch = i >>> 0 < s.length ? s.charCodeAt(i) : $oob();
      if (ch < 48 || ch > 57) {
        return undefined;
      }
      const _tmp$2 = BigInt.asUintN(64, acc * 10n);
      const _p = ch - 48 | 0;
      acc = BigInt.asUintN(64, _tmp$2 + BigInt.asUintN(64, BigInt(_p)));
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return acc;
}
function _M0FP49hoskinson11selunecraft3src3web14json__num__int(j, fallback) {
  if (j.$tag === 3) {
    const _Number = j;
    const _n = _Number._0;
    return _M0MPC16double6Double7to__int(_n);
  } else {
    return fallback;
  }
}
function _M0FP49hoskinson11selunecraft3src3web17json__num__double(j, fallback) {
  if (j.$tag === 3) {
    const _Number = j;
    return _Number._0;
  } else {
    return fallback;
  }
}
function _M0FP49hoskinson11selunecraft3src3web14parse__slot__3(j) {
  _L: {
    if (j.$tag === 5) {
      const _Array = j;
      const _arr = _Array._0;
      if (_arr.len >= 2) {
        if (0 >= _arr.len) {
          $panic();
        }
        const _bind = _arr.buf[0];
        if (_bind.$tag === 4) {
          const _String = _bind;
          const _key = _String._0;
          const _bind$2 = _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__key(_key);
          if (_bind$2 === undefined) {
            return _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          } else {
            const _Some = _bind$2;
            const _it = _Some;
            if (1 >= _arr.len) {
              $panic();
            }
            const cnt = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[1], 1);
            let dur;
            if (_arr.len >= 3) {
              if (2 >= _arr.len) {
                $panic();
              }
              dur = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[2], _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_it));
            } else {
              dur = _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_it);
            }
            return cnt > 0 ? new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, cnt, dur) : _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
          }
        } else {
          return _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
        }
      } else {
        break _L;
      }
    } else {
      break _L;
    }
  }
  return _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
}
function _M0FP49hoskinson11selunecraft3src3web13parse__pos__3(j) {
  _L: {
    if (j.$tag === 5) {
      const _Array = j;
      const _arr = _Array._0;
      if (_arr.len >= 3) {
        if (0 >= _arr.len) {
          $panic();
        }
        const _tmp = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[0], 0);
        if (1 >= _arr.len) {
          $panic();
        }
        const _tmp$2 = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[1], 0);
        if (2 >= _arr.len) {
          $panic();
        }
        return new _M0TP49hoskinson11selunecraft3src8survival8BlockPos(_tmp, _tmp$2, _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[2], 0));
      } else {
        break _L;
      }
    } else {
      break _L;
    }
  }
  return undefined;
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
function _M0FP49hoskinson11selunecraft3src3web8mc__load(save) {
  let parsed;
  let _try_err;
  _L: {
    _L$2: {
      const _bind = _M0FPC14json13parse_2einner(new _M0TPC16string10StringView(save, 0, save.length), 128, false, false);
      if (_bind.$tag === 1) {
        const _ok = _bind;
        parsed = _ok._0;
      } else {
        const _err = _bind;
        _try_err = _err._0;
        break _L$2;
      }
      break _L;
    }
    return 0;
  }
  let root;
  if (parsed.$tag === 6) {
    const _Object = parsed;
    root = _Object._0;
  } else {
    return 0;
  }
  _L$2: {
    _L$3: {
      const _bind = _M0MPB3Map3getGsRPC14json4JsonE(root, "schema");
      if (_bind === undefined) {
        break _L$3;
      } else {
        const _Some = _bind;
        const _x = _Some;
        if (_x.$tag === 4) {
          const _String = _x;
          const _s = _String._0;
          if (_s === "selunecraft-save/2") {
          } else {
            break _L$3;
          }
        } else {
          break _L$3;
        }
      }
      break _L$2;
    }
    return 0;
  }
  let seed;
  _L$3: {
    _L$4: {
      const _bind = _M0MPB3Map3getGsRPC14json4JsonE(root, "seed");
      if (_bind === undefined) {
        break _L$4;
      } else {
        const _Some = _bind;
        const _x = _Some;
        switch (_x.$tag) {
          case 4: {
            const _String = _x;
            const _s = _String._0;
            const _bind$2 = _M0FP49hoskinson11selunecraft3src3web19parse__u64__decimal(_s);
            if (_bind$2 === undefined) {
              return 0;
            } else {
              const _Some$2 = _bind$2;
              seed = _Some$2;
            }
            break;
          }
          case 3: {
            const _Number = _x;
            const _n = _Number._0;
            seed = $i64_trunc_f64(_n);
            break;
          }
          default: {
            break _L$4;
          }
        }
      }
      break _L$3;
    }
    return 0;
  }
  let mode;
  _L$4: {
    _L$5: {
      const _bind = _M0MPB3Map3getGsRPC14json4JsonE(root, "mode");
      if (_bind === undefined) {
        break _L$5;
      } else {
        const _Some = _bind;
        const _x = _Some;
        if (_x.$tag === 4) {
          const _String = _x;
          const _ms = _String._0;
          const _bind$2 = _M0MP49hoskinson11selunecraft3src8survival8GameMode10from__name(_ms);
          if (_bind$2 === undefined) {
            return 0;
          } else {
            const _Some$2 = _bind$2;
            mode = _Some$2;
          }
        } else {
          break _L$5;
        }
      }
      break _L$4;
    }
    mode = 0;
  }
  let difficulty = 0;
  const _bind = _M0MPB3Map3getGsRPC14json4JsonE(root, "player");
  if (_bind === undefined) {
  } else {
    const _Some = _bind;
    const _x = _Some;
    if (_x.$tag === 6) {
      const _Object = _x;
      const _pm = _Object._0;
      const _bind$2 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "difficulty");
      if (_bind$2 === undefined) {
      } else {
        const _Some$2 = _bind$2;
        const _x$2 = _Some$2;
        if (_x$2.$tag === 4) {
          const _String = _x$2;
          const _ds = _String._0;
          const _bind$3 = _M0MP49hoskinson11selunecraft3src8survival10Difficulty10from__name(_ds);
          if (_bind$3 === undefined) {
          } else {
            const _Some$3 = _bind$3;
            const _df = _Some$3;
            difficulty = _df;
          }
        }
      }
    }
  }
  const st = _M0FP49hoskinson11selunecraft3src3web21create__engine__state(seed, mode, difficulty);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 64) {
      const _tmp$2 = st.entities.mobs;
      if (i >>> 0 < _tmp$2.length) {
        _tmp$2[i] = undefined;
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  st.entities.mob_count = 0;
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < 36) {
      const _tmp$3 = st.inv.slots;
      if (i >>> 0 < _tmp$3.length) {
        _tmp$3[i] = _M0DTP49hoskinson11selunecraft3src8survival4Slot5Empty__;
      } else {
        $oob();
      }
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _bind$2 = _M0MPB3Map3getGsRPC14json4JsonE(root, "voxel_delta");
  if (_bind$2 === undefined) {
  } else {
    const _Some = _bind$2;
    const _x = _Some;
    if (_x.$tag === 5) {
      const _Array = _x;
      const _deltas = _Array._0;
      const _bind$3 = _deltas.len;
      const _bind$4 = _deltas.buf;
      let _tmp$3 = 0;
      while (true) {
        const _ = _tmp$3;
        if (_ < _bind$3) {
          const entry = _bind$4[_];
          if (entry.$tag === 5) {
            const _Array$2 = entry;
            const _triple = _Array$2._0;
            if (_triple.len >= 3) {
              if (0 >= _triple.len) {
                $panic();
              }
              const vidx = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_triple.buf[0], -1);
              if (1 >= _triple.len) {
                $panic();
              }
              const bid = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_triple.buf[1], -1);
              if (2 >= _triple.len) {
                $panic();
              }
              const meta = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_triple.buf[2], 0);
              _M0MP49hoskinson11selunecraft3src5world5World19apply__saved__voxel(st.world, vidx, bid, meta);
            }
          }
          _tmp$3 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
  }
  _M0MP49hoskinson11selunecraft3src5world5World21recompute__all__light(st.world);
  _M0MP49hoskinson11selunecraft3src5world5World16mark__all__dirty(st.world);
  const _bind$3 = _M0MPB3Map3getGsRPC14json4JsonE(root, "tod");
  if (_bind$3 === undefined) {
  } else {
    const _Some = _bind$3;
    const _j = _Some;
    st.sky.tod = _M0FP49hoskinson11selunecraft3src3web9wrap__tod(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_j, 0.25));
  }
  const _bind$4 = _M0MPB3Map3getGsRPC14json4JsonE(root, "lunar_phase");
  if (_bind$4 === undefined) {
  } else {
    const _Some = _bind$4;
    const _j = _Some;
    const lp = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_j, 0);
    st.sky.lunar_phase = ((lp % 8 | 0) + 8 | 0) % 8 | 0;
  }
  const _bind$5 = _M0MPB3Map3getGsRPC14json4JsonE(root, "player");
  if (_bind$5 === undefined) {
  } else {
    const _Some = _bind$5;
    const _x = _Some;
    if (_x.$tag === 6) {
      const _Object = _x;
      const _pm = _Object._0;
      const _bind$6 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "x");
      if (_bind$6 === undefined) {
      } else {
        const _Some$2 = _bind$6;
        const _j = _Some$2;
        st.player.x = _M0FP49hoskinson11selunecraft3src3web12safe__finite(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_j, st.player.x));
      }
      const _bind$7 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "y");
      if (_bind$7 === undefined) {
      } else {
        const _Some$2 = _bind$7;
        const _j = _Some$2;
        st.player.y = _M0FP49hoskinson11selunecraft3src3web12safe__finite(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_j, st.player.y));
      }
      const _bind$8 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "z");
      if (_bind$8 === undefined) {
      } else {
        const _Some$2 = _bind$8;
        const _j = _Some$2;
        st.player.z = _M0FP49hoskinson11selunecraft3src3web12safe__finite(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_j, st.player.z));
      }
      const _bind$9 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "yaw");
      if (_bind$9 === undefined) {
      } else {
        const _Some$2 = _bind$9;
        const _j = _Some$2;
        st.player.yaw = _M0FP49hoskinson11selunecraft3src3web12safe__finite(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_j, 0));
      }
      const _bind$10 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "pitch");
      if (_bind$10 === undefined) {
      } else {
        const _Some$2 = _bind$10;
        const _j = _Some$2;
        st.player.pitch = _M0FP49hoskinson11selunecraft3src3web8clamp__d(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_j, 0), -1.55, 1.55);
      }
      const _bind$11 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "health");
      if (_bind$11 === undefined) {
      } else {
        const _Some$2 = _bind$11;
        const _j = _Some$2;
        const _tmp$3 = st.vitals;
        const _p = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_j, 20);
        _tmp$3.health = _p < 0 ? 0 : _p > 20 ? 20 : _p;
      }
      const _bind$12 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "hunger");
      if (_bind$12 === undefined) {
      } else {
        const _Some$2 = _bind$12;
        const _j = _Some$2;
        const _tmp$3 = st.vitals;
        const _p = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_j, 20);
        _tmp$3.hunger = _p < 0 ? 0 : _p > 20 ? 20 : _p;
      }
      const _bind$13 = _M0MPB3Map3getGsRPC14json4JsonE(_pm, "oxygen");
      if (_bind$13 === undefined) {
      } else {
        const _Some$2 = _bind$13;
        const _j = _Some$2;
        const ox = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_j, 10);
        st.vitals.oxygen = ox < 0 ? 0 : ox > 10 ? 10 : ox;
      }
      st.vitals.dead = st.vitals.health <= 0;
    }
  }
  const _bind$6 = _M0MPB3Map3getGsRPC14json4JsonE(root, "inventory");
  if (_bind$6 === undefined) {
  } else {
    const _Some = _bind$6;
    const _x = _Some;
    if (_x.$tag === 5) {
      const _Array = _x;
      const _slots = _Array._0;
      const _bind$7 = _slots.len;
      const _bind$8 = _slots.buf;
      let _tmp$3 = 0;
      while (true) {
        const _ = _tmp$3;
        if (_ < _bind$7) {
          const entry = _bind$8[_];
          if (entry.$tag === 5) {
            const _Array$2 = entry;
            const _arr = _Array$2._0;
            if (_arr.len >= 3) {
              if (0 >= _arr.len) {
                $panic();
              }
              const idx = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[0], -1);
              if (idx >= 0 && idx < 36) {
                if (1 >= _arr.len) {
                  $panic();
                }
                const _bind$9 = _arr.buf[1];
                if (_bind$9.$tag === 4) {
                  const _String = _bind$9;
                  const _key = _String._0;
                  const _bind$10 = _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__key(_key);
                  if (_bind$10 === undefined) {
                  } else {
                    const _Some$2 = _bind$10;
                    const _it = _Some$2;
                    if (2 >= _arr.len) {
                      $panic();
                    }
                    const cnt = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[2], 1);
                    let dur;
                    if (_arr.len >= 4) {
                      if (3 >= _arr.len) {
                        $panic();
                      }
                      dur = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[3], _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_it));
                    } else {
                      dur = _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_it);
                    }
                    if (cnt > 0) {
                      const _tmp$4 = st.inv.slots;
                      if (idx >>> 0 < _tmp$4.length) {
                        _tmp$4[idx] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, cnt, dur);
                      } else {
                        $oob();
                      }
                    }
                  }
                }
              }
            }
          }
          _tmp$3 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
  }
  const _bind$7 = _M0MPB3Map3getGsRPC14json4JsonE(root, "containers");
  if (_bind$7 === undefined) {
  } else {
    const _Some = _bind$7;
    const _x = _Some;
    if (_x.$tag === 5) {
      const _Array = _x;
      const _list = _Array._0;
      const _bind$8 = _list.len;
      const _bind$9 = _list.buf;
      let _tmp$3 = 0;
      while (true) {
        const _ = _tmp$3;
        if (_ < _bind$8) {
          const entry = _bind$9[_];
          if (entry.$tag === 5) {
            const _Array$2 = entry;
            const _pair = _Array$2._0;
            if (_pair.len >= 2) {
              if (0 >= _pair.len) {
                $panic();
              }
              const _bind$10 = _M0FP49hoskinson11selunecraft3src3web13parse__pos__3(_pair.buf[0]);
              if (_bind$10 === undefined) {
              } else {
                const _Some$2 = _bind$10;
                const _pos = _Some$2;
                const cont = _M0MP49hoskinson11selunecraft3src8survival14ContainerStore15get__or__create(st.chests, _pos);
                if (1 >= _pair.len) {
                  $panic();
                }
                const _bind$11 = _pair.buf[1];
                if (_bind$11.$tag === 5) {
                  const _Array$3 = _bind$11;
                  const _cslots = _Array$3._0;
                  const _bind$12 = _cslots.len;
                  const _bind$13 = _cslots.buf;
                  let _tmp$4 = 0;
                  while (true) {
                    const _$2 = _tmp$4;
                    if (_$2 < _bind$12) {
                      const se = _bind$13[_$2];
                      if (se.$tag === 5) {
                        const _Array$4 = se;
                        const _arr = _Array$4._0;
                        if (_arr.len >= 3) {
                          if (0 >= _arr.len) {
                            $panic();
                          }
                          const idx = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[0], -1);
                          if (idx >= 0 && idx < 27) {
                            if (1 >= _arr.len) {
                              $panic();
                            }
                            const _bind$14 = _arr.buf[1];
                            if (_bind$14.$tag === 4) {
                              const _String = _bind$14;
                              const _key = _String._0;
                              const _bind$15 = _M0MP49hoskinson11selunecraft3src8survival6ItemId9from__key(_key);
                              if (_bind$15 === undefined) {
                              } else {
                                const _Some$3 = _bind$15;
                                const _it = _Some$3;
                                if (2 >= _arr.len) {
                                  $panic();
                                }
                                const cnt = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[2], 1);
                                let dur;
                                if (_arr.len >= 4) {
                                  if (3 >= _arr.len) {
                                    $panic();
                                  }
                                  dur = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[3], _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_it));
                                } else {
                                  dur = _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_it);
                                }
                                if (cnt > 0) {
                                  const _tmp$5 = cont.slots;
                                  if (idx >>> 0 < _tmp$5.length) {
                                    _tmp$5[idx] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(_it, cnt, dur);
                                  } else {
                                    $oob();
                                  }
                                }
                              }
                            }
                          }
                        }
                      }
                      _tmp$4 = _$2 + 1 | 0;
                      continue;
                    } else {
                      break;
                    }
                  }
                }
              }
            }
          }
          _tmp$3 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
  }
  const _bind$8 = _M0MPB3Map3getGsRPC14json4JsonE(root, "furnaces");
  if (_bind$8 === undefined) {
  } else {
    const _Some = _bind$8;
    const _x = _Some;
    if (_x.$tag === 5) {
      const _Array = _x;
      const _list = _Array._0;
      const _bind$9 = _list.len;
      const _bind$10 = _list.buf;
      let _tmp$3 = 0;
      while (true) {
        const _ = _tmp$3;
        if (_ < _bind$9) {
          const entry = _bind$10[_];
          if (entry.$tag === 5) {
            const _Array$2 = entry;
            const _pair = _Array$2._0;
            if (_pair.len >= 2) {
              if (0 >= _pair.len) {
                $panic();
              }
              const _bind$11 = _M0FP49hoskinson11selunecraft3src3web13parse__pos__3(_pair.buf[0]);
              if (1 >= _pair.len) {
                $panic();
              }
              const _bind$12 = _pair.buf[1];
              if (_bind$11 === undefined) {
              } else {
                const _Some$2 = _bind$11;
                const _pos = _Some$2;
                if (_bind$12.$tag === 6) {
                  const _Object = _bind$12;
                  const _fm = _Object._0;
                  const furn = _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore15get__or__create(st.furnaces, _pos);
                  const _bind$13 = _M0MPB3Map3getGsRPC14json4JsonE(_fm, "input");
                  if (_bind$13 === undefined) {
                  } else {
                    const _Some$3 = _bind$13;
                    const _j = _Some$3;
                    furn.input = _M0FP49hoskinson11selunecraft3src3web14parse__slot__3(_j);
                  }
                  const _bind$14 = _M0MPB3Map3getGsRPC14json4JsonE(_fm, "fuel");
                  if (_bind$14 === undefined) {
                  } else {
                    const _Some$3 = _bind$14;
                    const _j = _Some$3;
                    furn.fuel = _M0FP49hoskinson11selunecraft3src3web14parse__slot__3(_j);
                  }
                  const _bind$15 = _M0MPB3Map3getGsRPC14json4JsonE(_fm, "output");
                  if (_bind$15 === undefined) {
                  } else {
                    const _Some$3 = _bind$15;
                    const _j = _Some$3;
                    furn.output = _M0FP49hoskinson11selunecraft3src3web14parse__slot__3(_j);
                  }
                  const _bind$16 = _M0MPB3Map3getGsRPC14json4JsonE(_fm, "burn_left_ms");
                  if (_bind$16 === undefined) {
                  } else {
                    const _Some$3 = _bind$16;
                    const _j = _Some$3;
                    const b = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_j, 0);
                    furn.burn_left_ms = b < 0 ? 0 : b > 80000 ? 80000 : b;
                  }
                  const _bind$17 = _M0MPB3Map3getGsRPC14json4JsonE(_fm, "progress_ms");
                  if (_bind$17 === undefined) {
                  } else {
                    const _Some$3 = _bind$17;
                    const _j = _Some$3;
                    const pr = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_j, 0);
                    furn.progress_ms = pr < 0 ? 0 : pr >= 10000 ? 9999 : pr;
                  }
                  const _bind$18 = _M0MPB3Map3getGsRPC14json4JsonE(_fm, "alloy_primed");
                  if (_bind$18 === undefined) {
                  } else {
                    const _Some$3 = _bind$18;
                    const _x$2 = _Some$3;
                    if (_x$2.$tag === 1) {
                      furn.alloy_primed = true;
                    }
                  }
                  furn.state = furn.burn_left_ms > 0 ? 1 : 0;
                }
              }
            }
          }
          _tmp$3 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
  }
  const _bind$9 = _M0MPB3Map3getGsRPC14json4JsonE(root, "entities");
  if (_bind$9 === undefined) {
  } else {
    const _Some = _bind$9;
    const _x = _Some;
    if (_x.$tag === 5) {
      const _Array = _x;
      const _list = _Array._0;
      const _bind$10 = _list.len;
      const _bind$11 = _list.buf;
      let _tmp$3 = 0;
      while (true) {
        const _ = _tmp$3;
        if (_ < _bind$10) {
          const entry = _bind$11[_];
          if (entry.$tag === 5) {
            const _Array$2 = entry;
            const _arr = _Array$2._0;
            if (_arr.len >= 5) {
              if (0 >= _arr.len) {
                $panic();
              }
              const _bind$12 = _arr.buf[0];
              if (_bind$12.$tag === 4) {
                const _String = _bind$12;
                const _kstr = _String._0;
                const _bind$13 = _M0MP49hoskinson11selunecraft3src8entities7MobKind9from__key(_kstr);
                if (_bind$13 === undefined) {
                } else {
                  const _Some$2 = _bind$13;
                  const _kind = _Some$2;
                  if (1 >= _arr.len) {
                    $panic();
                  }
                  const mx = _M0FP49hoskinson11selunecraft3src3web12safe__finite(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_arr.buf[1], 56.5));
                  if (2 >= _arr.len) {
                    $panic();
                  }
                  const my = _M0FP49hoskinson11selunecraft3src3web12safe__finite(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_arr.buf[2], 20));
                  if (3 >= _arr.len) {
                    $panic();
                  }
                  const mz = _M0FP49hoskinson11selunecraft3src3web12safe__finite(_M0FP49hoskinson11selunecraft3src3web17json__num__double(_arr.buf[3], 56.5));
                  if (4 >= _arr.len) {
                    $panic();
                  }
                  const hp = _M0FP49hoskinson11selunecraft3src3web14json__num__int(_arr.buf[4], _M0MP49hoskinson11selunecraft3src8entities7MobKind11max__health(_kind));
                  let small;
                  if (_arr.len >= 6) {
                    if (5 >= _arr.len) {
                      $panic();
                    }
                    const _bind$14 = _arr.buf[5];
                    let _tmp$4;
                    if (_bind$14.$tag === 1) {
                      _tmp$4 = true;
                    } else {
                      _tmp$4 = false;
                    }
                    small = _tmp$4;
                  } else {
                    small = false;
                  }
                  _M0MP49hoskinson11selunecraft3src8entities11EntityWorld18spawn__mob_2einner(st.entities, _kind, mx, my, mz, hp, small);
                }
              }
            }
          }
          _tmp$3 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
    }
  }
  _M0FP49hoskinson11selunecraft3src3web13engine__state.val = st;
  const h = _M0MP49hoskinson11selunecraft3src5world5World11world__hash(st.world);
  const low = Number(BigInt.asIntN(32, BigInt.asUintN(64, h & 4294967295n))) | 0;
  return low === 0 ? 1 : low;
}
function _M0FP49hoskinson11selunecraft3src3web25float32__buf__from__fixed(arr) {
  return _M0FP49hoskinson11selunecraft3src3web20js__f32__from__fixed(arr);
}
function _M0FP49hoskinson11selunecraft3src3web27float32__buf__from__doubles(arr) {
  const n = arr.len;
  const out = $make_array_len_and_init(n, Math.fround(0));
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < n) {
      if (i < 0 || i >= arr.len) {
        $panic();
      }
      if (i >>> 0 < out.length) {
        out[i] = Math.fround(arr.buf[i]);
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return _M0FP49hoskinson11selunecraft3src3web20js__f32__from__fixed(out);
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
function _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, slot) {
  if (slot.$tag === 0) {
    const _p = "null";
    buf.val = `${buf.val}${_p}`;
    return;
  } else {
    const _Stack = slot;
    const _it = _Stack._0;
    const _count = _Stack._1;
    const _dur = _Stack._2;
    const _p = "{\"id\":";
    buf.val = `${buf.val}${_p}`;
    _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival6ItemId7to__key(_it));
    const _p$2 = ",\"name\":";
    buf.val = `${buf.val}${_p$2}`;
    _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival6ItemId13display__name(_it));
    const _p$3 = ",\"count\":";
    buf.val = `${buf.val}${_p$3}`;
    const _p$4 = _M0MPC13int3Int18to__string_2einner(_count, 10);
    buf.val = `${buf.val}${_p$4}`;
    const _p$5 = ",\"durability\":";
    buf.val = `${buf.val}${_p$5}`;
    const _p$6 = _M0MPC13int3Int18to__string_2einner(_dur, 10);
    buf.val = `${buf.val}${_p$6}`;
    const _p$7 = ",\"maxDurability\":";
    buf.val = `${buf.val}${_p$7}`;
    const _p$8 = _M0MPC13int3Int18to__string_2einner(_M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_it), 10);
    buf.val = `${buf.val}${_p$8}`;
    const _p$9 = ",\"tile\":";
    buf.val = `${buf.val}${_p$9}`;
    const _p$10 = _M0MPC13int3Int18to__string_2einner(_M0MP49hoskinson11selunecraft3src8survival6ItemId8tile__id(_it), 10);
    buf.val = `${buf.val}${_p$10}`;
    const _p$11 = ",\"blockId\":";
    buf.val = `${buf.val}${_p$11}`;
    const _p$12 = _M0MPC13int3Int18to__string_2einner(_M0MP49hoskinson11selunecraft3src8survival6ItemId16placeable__block(_it), 10);
    buf.val = `${buf.val}${_p$12}`;
    const _p$13 = ",\"isTool\":";
    buf.val = `${buf.val}${_p$13}`;
    const _p$14 = _M0MP49hoskinson11selunecraft3src8survival6ItemId8is__tool(_it) ? "true" : "false";
    buf.val = `${buf.val}${_p$14}`;
    const _p$15 = ",\"isFood\":";
    buf.val = `${buf.val}${_p$15}`;
    const _p$16 = _M0MP49hoskinson11selunecraft3src8survival6ItemId11food__value(_it) > 0 ? "true" : "false";
    buf.val = `${buf.val}${_p$16}`;
    _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
    return;
  }
}
function _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(self, cue, x, y, z) {
  if (self.audio_queue.len < 64) {
    _M0MPC15array5Array4pushGUiiEE(self.audio_queue, new _M0TP49hoskinson11selunecraft3src3web10AudioEvent(cue, x, y, z));
    return;
  } else {
    return;
  }
}
function _M0FP49hoskinson11selunecraft3src3web21mine__cue__for__block(block_id) {
  switch (block_id) {
    case 6: {
      return "mine_wood";
    }
    case 7: {
      return "mine_wood";
    }
    case 14: {
      return "mine_wood";
    }
    case 18: {
      return "mine_wood";
    }
    case 20: {
      return "mine_wood";
    }
    case 22: {
      return "mine_wood";
    }
    case 24: {
      return "mine_wood";
    }
    case 25: {
      return "mine_wood";
    }
    case 10: {
      return "mine_crystal";
    }
    case 11: {
      return "mine_crystal";
    }
    case 9: {
      return "mine_crystal";
    }
    case 21: {
      return "mine_crystal";
    }
    default: {
      return "mine_stone";
    }
  }
}
function _M0FP49hoskinson11selunecraft3src3web9look__dir(yaw, pitch) {
  return _M0FP49hoskinson11selunecraft3src7physics15look__direction(yaw, pitch);
}
function _M0FP49hoskinson11selunecraft3src3web14player__facing(yaw) {
  const sx = _M0FPC14math3sin(yaw);
  const cz = _M0FPC14math3cos(yaw);
  return Math.abs(sx) > Math.abs(cz) ? (sx > 0 ? 3 : 1) : cz >= 0 ? 0 : 2;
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
function _M0FP49hoskinson11selunecraft3src3web20selected__slot__info(st) {
  const _p = st.player.selected_slot;
  const _p$2 = _p % 9 | 0;
  const slot = _p$2 < 0 ? _p$2 + 9 | 0 : _p$2;
  const _tmp = st.inv.slots;
  const _bind = slot >>> 0 < _tmp.length ? _tmp[slot] : $oob();
  if (_bind.$tag === 1) {
    const _Stack = _bind;
    const _it = _Stack._0;
    const _c = _Stack._1;
    const _dur = _Stack._2;
    return { _0: _M0MP49hoskinson11selunecraft3src8survival6ItemId16placeable__block(_it), _1: _M0MP49hoskinson11selunecraft3src8survival6ItemId13display__name(_it), _2: _M0MP49hoskinson11selunecraft3src8survival6ItemId7to__key(_it), _3: _c, _4: _dur, _5: _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(_it) };
  } else {
    const _bind$2 = st.mode;
    if (_bind$2 === 1) {
      const bid = _M0FP49hoskinson11selunecraft3src7physics13hotbar__block(slot);
      return { _0: bid, _1: _M0FP49hoskinson11selunecraft3src5world11block__name(bid), _2: "", _3: 0, _4: 0, _5: 0 };
    } else {
      return _M0FP49hoskinson11selunecraft3src3web20selected__slot__infoN5tupleS5403;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src3web19compute__ost__track(st) {
  const p = st.player;
  const w = st.world;
  const px = _M0MPC16double6Double7to__int(_M0FPC16double5floor(p.x));
  const pz = _M0MPC16double6Double7to__int(_M0FPC16double5floor(p.z));
  const biome_name = _M0MP49hoskinson11selunecraft3src5world5Biome4name(_M0FP49hoskinson11selunecraft3src5world9biome__at(w.seed, px, pz));
  const tod = st.sky.tod;
  const _p = st.sky;
  const is_night = _p.tod >= 0.5;
  if (is_night || tod >= 0.56) {
    st.has_seen_night = true;
  }
  const track = st.open_screen === "crafting" || st.open_screen === "furnace" ? "ost_06_hands_of_silverfire" : p.y < 18 ? "ost_05_caverns_of_liquid_starlight" : is_night && (_M0MP49hoskinson11selunecraft3src8entities11EntityWorld20has__nearby__hostile(st.entities, p.x, p.y, p.z, 18) || (p.x < 10 || (p.x > 102 || (p.z < 10 || p.z > 102)))) ? "ost_09_ripples_at_the_edge_of_sleep" : tod >= 0.44 && tod < 0.58 ? "ost_07_turning_of_the_eight_moons" : tod >= 0.58 ? "ost_08_astral_midnight" : tod >= 0 && (tod < 0.12 && (st.has_seen_night || (p.x - 56.5) * (p.x - 56.5) + (p.z - 56.5) * (p.z - 56.5) < 484)) ? "ost_10_silver_dawn" : biome_name === "Starlight Canyon" ? "ost_04_starlight_canyon" : biome_name === "Silverpine Highlands" ? "ost_03_silverpine_highlands" : "ost_02_sunlit_moonmeadow";
  return { _0: biome_name, _1: track };
}
function _M0FP49hoskinson11selunecraft3src3web14serialize__hud(st) {
  const p = st.player;
  const w = st.world;
  const v = st.vitals;
  const eye_y = p.y + 1.52;
  const _bind = _M0FP49hoskinson11selunecraft3src3web9look__dir(p.yaw, p.pitch);
  const _dx = _bind._0;
  const _dy = _bind._1;
  const _dz = _bind._2;
  const ray = _M0FP49hoskinson11selunecraft3src7physics14raycast__voxel(w, p.x, eye_y, p.z, _dx, _dy, _dz, 7);
  const _p = p.selected_slot;
  const _p$2 = _p % 9 | 0;
  const slot = _p$2 < 0 ? _p$2 + 9 | 0 : _p$2;
  const _bind$2 = _M0FP49hoskinson11selunecraft3src3web20selected__slot__info(st);
  const _block_id = _bind$2._0;
  const _block_name = _bind$2._1;
  const _sel_key = _bind$2._2;
  const _sel_count = _bind$2._3;
  const _sel_dur = _bind$2._4;
  const _sel_max_dur = _bind$2._5;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(420);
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
  const _p$24 = _M0MPC13int3Int18to__string_2einner(_block_id, 10);
  buf.val = `${buf.val}${_p$24}`;
  const _p$25 = ",\"blockName\":";
  buf.val = `${buf.val}${_p$25}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _block_name);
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
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, st.sky.tod);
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
  const _p$49 = ",\"health\":";
  buf.val = `${buf.val}${_p$49}`;
  const _p$50 = _M0MPC13int3Int18to__string_2einner(v.health, 10);
  buf.val = `${buf.val}${_p$50}`;
  const _p$51 = ",\"hunger\":";
  buf.val = `${buf.val}${_p$51}`;
  const _p$52 = _M0MPC13int3Int18to__string_2einner(v.hunger, 10);
  buf.val = `${buf.val}${_p$52}`;
  const _p$53 = ",\"oxygen\":";
  buf.val = `${buf.val}${_p$53}`;
  const _p$54 = _M0MPC13int3Int18to__string_2einner(v.oxygen, 10);
  buf.val = `${buf.val}${_p$54}`;
  const _p$55 = ",\"mode\":";
  buf.val = `${buf.val}${_p$55}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival8GameMode8to__name(st.mode));
  const _p$56 = ",\"difficulty\":";
  buf.val = `${buf.val}${_p$56}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival10Difficulty8to__name(st.difficulty));
  const _p$57 = ",\"dead\":";
  buf.val = `${buf.val}${_p$57}`;
  const _p$58 = v.dead ? "true" : "false";
  buf.val = `${buf.val}${_p$58}`;
  const _p$59 = ",\"deathCause\":";
  buf.val = `${buf.val}${_p$59}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, v.death_cause);
  const _p$60 = ",\"lunarPhase\":";
  buf.val = `${buf.val}${_p$60}`;
  const _p$61 = _M0MPC13int3Int18to__string_2einner(st.sky.lunar_phase, 10);
  buf.val = `${buf.val}${_p$61}`;
  const _p$62 = ",\"breakStage\":";
  buf.val = `${buf.val}${_p$62}`;
  const _p$63 = _M0MPC13int3Int18to__string_2einner(st.mining.stage, 10);
  buf.val = `${buf.val}${_p$63}`;
  const _p$64 = ",\"selectedItem\":";
  buf.val = `${buf.val}${_p$64}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _sel_key);
  const _p$65 = ",\"selectedCount\":";
  buf.val = `${buf.val}${_p$65}`;
  const _p$66 = _M0MPC13int3Int18to__string_2einner(_sel_count, 10);
  buf.val = `${buf.val}${_p$66}`;
  const _p$67 = ",\"selectedDurability\":";
  buf.val = `${buf.val}${_p$67}`;
  const _p$68 = _M0MPC13int3Int18to__string_2einner(_sel_dur, 10);
  buf.val = `${buf.val}${_p$68}`;
  const _p$69 = ",\"selectedMaxDurability\":";
  buf.val = `${buf.val}${_p$69}`;
  const _p$70 = _M0MPC13int3Int18to__string_2einner(_sel_max_dur, 10);
  buf.val = `${buf.val}${_p$70}`;
  const _p$71 = ",\"openScreen\":";
  buf.val = `${buf.val}${_p$71}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, st.open_screen);
  const _bind$3 = _M0FP49hoskinson11selunecraft3src3web19compute__ost__track(st);
  const _biome_name = _bind$3._0;
  const _ost_track = _bind$3._1;
  const _p$72 = ",\"biome\":";
  buf.val = `${buf.val}${_p$72}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _biome_name);
  const _p$73 = ",\"ostTrack\":";
  buf.val = `${buf.val}${_p$73}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _ost_track);
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web32handle__broken__container__drops(st, broken_id, bx, by, bz) {
  if (broken_id === 20) {
    const pos = new _M0TP49hoskinson11selunecraft3src8survival8BlockPos(bx, by, bz);
    _M0MP49hoskinson11selunecraft3src8entities11EntityWorld12spawn__drops(st.entities, _M0MP49hoskinson11selunecraft3src8survival14ContainerStore17remove__and__drop(st.chests, pos));
    const _bind = st.open_pos;
    if (_bind === undefined) {
      return;
    } else {
      const _Some = _bind;
      const _op = _Some;
      if (_op.x === pos.x && _op.y === pos.y && _op.z === pos.z) {
        st.open_screen = "";
        st.open_pos = undefined;
        return;
      } else {
        return;
      }
    }
  } else {
    if (broken_id === 19) {
      const pos = new _M0TP49hoskinson11selunecraft3src8survival8BlockPos(bx, by, bz);
      _M0MP49hoskinson11selunecraft3src8entities11EntityWorld12spawn__drops(st.entities, _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore17remove__and__drop(st.furnaces, pos));
      const _bind = st.open_pos;
      if (_bind === undefined) {
        return;
      } else {
        const _Some = _bind;
        const _op = _Some;
        if (_op.x === pos.x && _op.y === pos.y && _op.z === pos.z) {
          st.open_screen = "";
          st.open_pos = undefined;
          return;
        } else {
          return;
        }
      }
    } else {
      return;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src3web8mc__init(seed) {
  const s64 = BigInt.asUintN(64, BigInt(seed));
  const st = _M0FP49hoskinson11selunecraft3src3web21create__engine__state(s64, 1, 0);
  _M0FP49hoskinson11selunecraft3src3web13engine__state.val = st;
  return _M0FP49hoskinson11selunecraft3src3web14serialize__hud(st);
}
function _M0FP49hoskinson11selunecraft3src3web14mc__new__world(seed_hi, seed_lo, mode, difficulty) {
  const hi = BigInt.asUintN(64, BigInt(seed_hi >>> 0));
  const lo = BigInt.asUintN(64, BigInt(seed_lo >>> 0));
  const s64 = BigInt.asUintN(64, BigInt.asUintN(64, hi << BigInt(32 & 63)) | lo);
  const m = mode === 1 ? 1 : 0;
  const d = difficulty === 1 ? 1 : 0;
  const st = _M0FP49hoskinson11selunecraft3src3web21create__engine__state(s64, m, d);
  _M0FP49hoskinson11selunecraft3src3web13engine__state.val = st;
  return _M0FP49hoskinson11selunecraft3src3web14serialize__hud(st);
}
function _M0FP49hoskinson11selunecraft3src3web8mc__step(dt, fwd, strafe, vert, yaw, pitch, jump, toggle_fly, time_speed, input_mask) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const p = st.player;
  const w = st.world;
  const clamped_dt = _M0FP49hoskinson11selunecraft3src3web8clamp__d(dt, 0, 0.1);
  const dt_ms = _M0MPC16double6Double7to__int(_M0FPC16double5round(clamped_dt * 1000));
  const mask = input_mask & 255;
  p.yaw = _M0FP49hoskinson11selunecraft3src3web12safe__finite(yaw);
  p.pitch = _M0FP49hoskinson11selunecraft3src3web8clamp__d(pitch, -1.55, 1.55);
  if (toggle_fly && _M0FP49hoskinson11selunecraft3src8survival20mode__allows__flight(st.mode)) {
    p.flying = !p.flying;
    if (p.flying) {
      p.vy = 0;
    }
  } else {
    if (!_M0FP49hoskinson11selunecraft3src8survival20mode__allows__flight(st.mode)) {
      p.flying = false;
    }
  }
  const was_in_water = p.in_water;
  if (!st.vitals.dead) {
    _M0FP49hoskinson11selunecraft3src7physics20step__player_2einner(w, p, clamped_dt, _M0FP49hoskinson11selunecraft3src3web8clamp__d(fwd, -1, 1), _M0FP49hoskinson11selunecraft3src3web8clamp__d(strafe, -1, 1), _M0FP49hoskinson11selunecraft3src3web8clamp__d(vert, -1, 1), jump, mask);
    if (!was_in_water && p.in_water) {
      _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "splash_water", p.x, p.y, p.z);
    }
  }
  const ts = _M0FP49hoskinson11selunecraft3src3web12safe__finite(time_speed);
  const paused = dt_ms <= 0 || ts < 0;
  if (!paused) {
    if (ts > 0) {
      _M0MP49hoskinson11selunecraft3src8survival8SkyState4step(st.sky, clamped_dt * ts * 1200);
    } else {
      _M0MP49hoskinson11selunecraft3src8survival8SkyState4step(st.sky, clamped_dt);
    }
  }
  if (!paused) {
    if (st.break_held && !st.vitals.dead) {
      const eye_y = p.y + 1.52;
      const _bind = _M0FP49hoskinson11selunecraft3src3web9look__dir(p.yaw, p.pitch);
      const _dx = _bind._0;
      const _dy = _bind._1;
      const _dz = _bind._2;
      const ray = _M0FP49hoskinson11selunecraft3src7physics14raycast__voxel(w, p.x, eye_y, p.z, _dx, _dy, _dz, 7);
      const _bind$2 = _M0FP49hoskinson11selunecraft3src8survival12step__mining(st.mining, w, st.inv, p.selected_slot, st.mode, true, ray, dt_ms, st.rng);
      const _broken = _bind$2._0;
      const _drops = _bind$2._1;
      if (_broken > 0) {
        p.blocks_broken = p.blocks_broken + 1 | 0;
        _M0FP49hoskinson11selunecraft3src3web32handle__broken__container__drops(st, _broken, ray.bx, ray.by, ray.bz);
        _M0MP49hoskinson11selunecraft3src8entities11EntityWorld12spawn__drops(st.entities, _drops);
        _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, _M0FP49hoskinson11selunecraft3src3web21mine__cue__for__block(_broken), ray.bx + 0 + 0.5, ray.by + 0 + 0.5, ray.bz + 0 + 0.5);
      }
    } else {
      const _p = st.mining;
      _p.active = false;
      _p.elapsed_ms = 0;
      _p.required_ms = 0;
      _p.stage = 0;
    }
    st.tick_acc_ms = st.tick_acc_ms + dt_ms | 0;
    while (true) {
      if (st.tick_acc_ms >= 50) {
        st.tick_acc_ms = st.tick_acc_ms - 50 | 0;
        const _bind = _M0MP49hoskinson11selunecraft3src5world5World20step__block__updates(w);
        const _falls = _bind._1;
        const _bind$2 = _falls.len;
        const _bind$3 = _falls.buf;
        let _tmp = 0;
        while (true) {
          const _ = _tmp;
          if (_ < _bind$2) {
            const ev = _bind$3[_];
            if (!_M0MP49hoskinson11selunecraft3src8entities11EntityWorld21spawn__falling__block(st.entities, ev)) {
              _M0MP49hoskinson11selunecraft3src5world5World21defer__falling__block(w, ev);
            }
            _tmp = _ + 1 | 0;
            continue;
          } else {
            break;
          }
        }
        continue;
      } else {
        break;
      }
    }
    const _it = _M0MPB3Map4iterGRP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerE(st.furnaces.furnaces);
    while (true) {
      const _bind = _M0MPB4Iter4nextGURP49hoskinson11selunecraft3src8survival8BlockPosRP49hoskinson11selunecraft3src8survival9ContainerEE(_it);
      if (_bind === undefined) {
        break;
      } else {
        const _Some = _bind;
        const _entry = _Some;
        const _pos = _entry._0;
        const _furn = _entry._1;
        if (_M0MP49hoskinson11selunecraft3src8survival7Furnace4tick(_furn, dt_ms, false)) {
          const cur_meta = _M0MP49hoskinson11selunecraft3src5world5World9get__meta(w, _pos.x, _pos.y, _pos.z);
          const next_meta = _M0IP49hoskinson11selunecraft3src8survival12FurnaceStatePB2Eq5equal(_furn.state, 1) ? cur_meta | 1 : cur_meta & 254;
          _M0MP49hoskinson11selunecraft3src5world5World9set__meta(w, _pos.x, _pos.y, _pos.z, next_meta);
          if (_M0IP49hoskinson11selunecraft3src8survival12FurnaceStatePB2Eq5equal(_furn.state, 1)) {
            _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "smelt_fire", _pos.x + 0 + 0.5, _pos.y + 0 + 0.5, _pos.z + 0 + 0.5);
          }
        }
        continue;
      }
    }
    const moving = Math.abs(fwd) > 0.01 || (Math.abs(strafe) > 0.01 || jump);
    const _bind = _M0MP49hoskinson11selunecraft3src8survival6Vitals12step_2einner(st.vitals, dt_ms, st.mode, st.difficulty, p, st.inv, moving || p.sprinting);
    const _vitals_hurt = _bind._0;
    const _death_drops = _bind._1;
    if (_vitals_hurt) {
      _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "hurt_impact", p.x, p.y, p.z);
    }
    if (!(_death_drops.len === 0)) {
      _M0MP49hoskinson11selunecraft3src8entities11EntityWorld12spawn__drops(st.entities, _death_drops);
    }
    let entity_mode;
    if (st.spawn_grace_ms > 0) {
      st.spawn_grace_ms = st.spawn_grace_ms - dt_ms | 0;
      if (st.spawn_grace_ms < 0) {
        st.spawn_grace_ms = 0;
      }
      entity_mode = 1;
    } else {
      entity_mode = st.mode;
    }
    const _bind$2 = _M0MP49hoskinson11selunecraft3src8entities11EntityWorld4step(st.entities, w, p, st.vitals, st.inv, entity_mode, st.sky, dt_ms);
    const _mob_hurt = _bind$2._0;
    const _hints = _bind$2._1;
    if (_mob_hurt && st.vitals.dead) {
      const m_drops = _M0FP49hoskinson11selunecraft3src8survival19mode__drops__blocks(st.mode) ? _M0MP49hoskinson11selunecraft3src8survival9Inventory21drain__all__as__drops(st.inv, p.x, p.y + 0.5, p.z) : new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8survival8ItemDropE([], 0);
      _M0MP49hoskinson11selunecraft3src8entities11EntityWorld12spawn__drops(st.entities, m_drops);
    }
    const _bind$3 = _hints.len;
    const _bind$4 = _hints.buf;
    let _tmp = 0;
    while (true) {
      const _ = _tmp;
      if (_ < _bind$3) {
        const h = _bind$4[_];
        _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, h.cue, h.x, h.y, h.z);
        _tmp = _ + 1 | 0;
        continue;
      } else {
        break;
      }
    }
  }
  return _M0FP49hoskinson11selunecraft3src3web14serialize__hud(st);
}
function _M0FP49hoskinson11selunecraft3src3web13mc__set__slot(slot) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const _p = slot % 9 | 0;
  const s = _p < 0 ? _p + 9 | 0 : _p;
  st.player.selected_slot = s;
  const _bind = _M0FP49hoskinson11selunecraft3src3web20selected__slot__info(st);
  return _bind._0;
}
function _M0FP49hoskinson11selunecraft3src3web13mc__set__time(tod) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  st.sky.tod = _M0FP49hoskinson11selunecraft3src3web9wrap__tod(tod);
}
function _M0FP49hoskinson11selunecraft3src3web9mc__break() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  if (st.vitals.dead) {
    return 0;
  }
  const p = st.player;
  const w = st.world;
  const ray = _M0FP49hoskinson11selunecraft3src7physics15raycast__player(w, p, 7);
  if (!ray.hit || !_M0FP49hoskinson11selunecraft3src5world20block__is__breakable(ray.block_id)) {
    return 0;
  }
  if (_M0FP49hoskinson11selunecraft3src8survival20mode__instant__break(st.mode)) {
    const broken = ray.block_id;
    if (broken === 22) {
      _M0MP49hoskinson11selunecraft3src5world5World17break__door__pair(w, ray.bx, ray.by, ray.bz);
    } else {
      _M0MP49hoskinson11selunecraft3src5world5World10set__block(w, ray.bx, ray.by, ray.bz, 0);
    }
    p.blocks_broken = p.blocks_broken + 1 | 0;
    _M0FP49hoskinson11selunecraft3src3web32handle__broken__container__drops(st, broken, ray.bx, ray.by, ray.bz);
    _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, _M0FP49hoskinson11selunecraft3src3web21mine__cue__for__block(broken), ray.bx + 0 + 0.5, ray.by + 0 + 0.5, ray.bz + 0 + 0.5);
    return broken;
  } else {
    st.break_held = true;
    _M0FP49hoskinson11selunecraft3src8survival12step__mining(st.mining, w, st.inv, p.selected_slot, st.mode, true, ray, 0, st.rng);
    return ray.block_id;
  }
}
function _M0FP49hoskinson11selunecraft3src3web9mc__place() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  if (st.vitals.dead) {
    return 0;
  }
  const p = st.player;
  const w = st.world;
  const ray = _M0FP49hoskinson11selunecraft3src7physics15raycast__player(w, p, 7);
  if (!ray.hit) {
    return 0;
  }
  if (ray.px === ray.bx && (ray.py === ray.by && ray.pz === ray.bz)) {
    return 0;
  }
  if (ray.px < 0 || (ray.px >= 112 || (ray.py < 1 || (ray.py >= 48 || (ray.pz < 0 || ray.pz >= 112))))) {
    return 0;
  }
  const existing = _M0MP49hoskinson11selunecraft3src5world5World10get__block(w, ray.px, ray.py, ray.pz);
  if (existing !== 0 && existing !== 5) {
    return 0;
  }
  const _p = p.selected_slot;
  const _p$2 = _p % 9 | 0;
  const slot = _p$2 < 0 ? _p$2 + 9 | 0 : _p$2;
  let bid;
  _L: {
    _L$2: {
      const _tmp = st.inv.slots;
      const _bind = slot >>> 0 < _tmp.length ? _tmp[slot] : $oob();
      if (_bind.$tag === 1) {
        const _Stack = _bind;
        const _it = _Stack._0;
        const _c = _Stack._1;
        if (_c > 0) {
          bid = _M0MP49hoskinson11selunecraft3src8survival6ItemId16placeable__block(_it);
        } else {
          break _L$2;
        }
      } else {
        break _L$2;
      }
      break _L;
    }
    bid = !_M0FP49hoskinson11selunecraft3src8survival22mode__consumes__placed(st.mode) ? _M0FP49hoskinson11selunecraft3src7physics13hotbar__block(slot) : 0;
  }
  if (bid <= 0) {
    return 0;
  }
  if (_M0FP49hoskinson11selunecraft3src5world16block__is__solid(bid) && _M0FP49hoskinson11selunecraft3src7physics23voxel__overlaps__player(p, ray.px, ray.py, ray.pz)) {
    return 0;
  }
  const facing = _M0FP49hoskinson11selunecraft3src3web14player__facing(p.yaw);
  const placed_ok = bid === 22 ? _M0MP49hoskinson11selunecraft3src5world5World11place__door(w, ray.px, ray.py, ray.pz, facing) : bid === 20 || (bid === 19 || bid === 21) ? _M0MP49hoskinson11selunecraft3src5world5World22set__block__with__meta(w, ray.px, ray.py, ray.pz, bid, (facing & 3) << 4) : _M0MP49hoskinson11selunecraft3src5world5World10set__block(w, ray.px, ray.py, ray.pz, bid);
  if (!placed_ok) {
    return 0;
  }
  if (_M0FP49hoskinson11selunecraft3src8survival22mode__consumes__placed(st.mode)) {
    _M0MP49hoskinson11selunecraft3src8survival9Inventory12consume__one(st.inv, slot);
  }
  p.blocks_placed = p.blocks_placed + 1 | 0;
  _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "place_block", ray.px + 0 + 0.5, ray.py + 0 + 0.5, ray.pz + 0 + 0.5);
  return bid;
}
function _M0FP49hoskinson11selunecraft3src3web16mc__dirty__count() {
  const _p = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state().world;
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
  const est_bytes = 220 + (Math.imul(((mesh.solid.len + mesh.water.len | 0) + mesh.glass.len | 0) + mesh.cutout.len | 0, 6) | 0) | 0;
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
  const _p$7 = ",\"stride\":";
  buf.val = `${buf.val}${_p$7}`;
  const _p$8 = _M0MPC13int3Int18to__string_2einner(11, 10);
  buf.val = `${buf.val}${_p$8}`;
  const _p$9 = ",\"quads\":";
  buf.val = `${buf.val}${_p$9}`;
  const _p$10 = _M0MPC13int3Int18to__string_2einner(mesh.quad_count, 10);
  buf.val = `${buf.val}${_p$10}`;
  const _p$11 = ",\"glass_quads\":";
  buf.val = `${buf.val}${_p$11}`;
  const _p$12 = _M0MPC13int3Int18to__string_2einner(mesh.glass_quads, 10);
  buf.val = `${buf.val}${_p$12}`;
  const _p$13 = ",\"cutout_quads\":";
  buf.val = `${buf.val}${_p$13}`;
  const _p$14 = _M0MPC13int3Int18to__string_2einner(mesh.cutout_quads, 10);
  buf.val = `${buf.val}${_p$14}`;
  const _p$15 = ",\"solidBlocks\":";
  buf.val = `${buf.val}${_p$15}`;
  const _p$16 = _M0MPC13int3Int18to__string_2einner(solid_blocks, 10);
  buf.val = `${buf.val}${_p$16}`;
  const _p$17 = ",\"worldVoxels\":";
  buf.val = `${buf.val}${_p$17}`;
  const _p$18 = _M0MPC13int3Int18to__string_2einner(602112, 10);
  buf.val = `${buf.val}${_p$18}`;
  const _p$19 = ",\"solid\":";
  buf.val = `${buf.val}${_p$19}`;
  _M0FP49hoskinson11selunecraft3src3web17write__num__array(buf, mesh.solid);
  const _p$20 = ",\"water\":";
  buf.val = `${buf.val}${_p$20}`;
  _M0FP49hoskinson11selunecraft3src3web17write__num__array(buf, mesh.water);
  const _p$21 = ",\"glass\":";
  buf.val = `${buf.val}${_p$21}`;
  _M0FP49hoskinson11selunecraft3src3web17write__num__array(buf, mesh.glass);
  const _p$22 = ",\"cutout\":";
  buf.val = `${buf.val}${_p$22}`;
  _M0FP49hoskinson11selunecraft3src3web17write__num__array(buf, mesh.cutout);
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web25mc__pop__chunk__mesh__bin() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const w = st.world;
  const idx = _M0MP49hoskinson11selunecraft3src5world5World17pop__dirty__chunk(w);
  if (idx < 0) {
    return -1;
  }
  const mesh = _M0FP49hoskinson11selunecraft3src6mesher11mesh__chunk(w, idx);
  st.last_bin_solid = _M0FP49hoskinson11selunecraft3src3web27float32__buf__from__doubles(mesh.solid);
  st.last_bin_water = _M0FP49hoskinson11selunecraft3src3web27float32__buf__from__doubles(mesh.water);
  st.last_bin_glass = _M0FP49hoskinson11selunecraft3src3web27float32__buf__from__doubles(mesh.glass);
  st.last_bin_cutout = _M0FP49hoskinson11selunecraft3src3web27float32__buf__from__doubles(mesh.cutout);
  return idx;
}
function _M0FP49hoskinson11selunecraft3src3web16mc__mesh__buffer(kind) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  switch (kind) {
    case 0: {
      return st.last_bin_solid;
    }
    case 1: {
      return st.last_bin_water;
    }
    case 2: {
      return st.last_bin_glass;
    }
    case 3: {
      return st.last_bin_cutout;
    }
    default: {
      return _M0FP49hoskinson11selunecraft3src3web19float32__buf__empty();
    }
  }
}
function _M0FP49hoskinson11selunecraft3src3web20mc__set__break__held(held) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  st.break_held = held;
  if (!held) {
    const _p = st.mining;
    _p.active = false;
    _p.elapsed_ms = 0;
    _p.required_ms = 0;
    _p.stage = 0;
  }
  return st.mining.stage;
}
function _M0FP49hoskinson11selunecraft3src3web20mc__mining__progress() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const m = st.mining;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(96);
  const _p = "{\"pos\":[";
  buf.val = `${buf.val}${_p}`;
  const _p$2 = _M0MPC13int3Int18to__string_2einner(m.bx, 10);
  buf.val = `${buf.val}${_p$2}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
  const _p$3 = _M0MPC13int3Int18to__string_2einner(m.by, 10);
  buf.val = `${buf.val}${_p$3}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
  const _p$4 = _M0MPC13int3Int18to__string_2einner(m.bz, 10);
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = "],\"elapsed_ms\":";
  buf.val = `${buf.val}${_p$5}`;
  const _p$6 = _M0MPC13int3Int18to__string_2einner(m.elapsed_ms, 10);
  buf.val = `${buf.val}${_p$6}`;
  const _p$7 = ",\"required_ms\":";
  buf.val = `${buf.val}${_p$7}`;
  const _p$8 = _M0MPC13int3Int18to__string_2einner(m.required_ms, 10);
  buf.val = `${buf.val}${_p$8}`;
  const _p$9 = ",\"stage\":";
  buf.val = `${buf.val}${_p$9}`;
  const _p$10 = _M0MPC13int3Int18to__string_2einner(m.stage, 10);
  buf.val = `${buf.val}${_p$10}`;
  const _p$11 = ",\"active\":";
  buf.val = `${buf.val}${_p$11}`;
  const _p$12 = m.active ? "true" : "false";
  buf.val = `${buf.val}${_p$12}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web7mc__use() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  if (st.vitals.dead) {
    return 0;
  }
  const p = st.player;
  const w = st.world;
  const ray = _M0FP49hoskinson11selunecraft3src7physics15raycast__player(w, p, 7);
  if (ray.hit) {
    const bid = ray.block_id;
    if (bid === 22) {
      if (_M0MP49hoskinson11selunecraft3src5world5World12toggle__door(w, ray.bx, ray.by, ray.bz)) {
        _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "ui_click", ray.bx + 0 + 0.5, ray.by + 0 + 0.5, ray.bz + 0 + 0.5);
        return bid;
      }
      return 0;
    }
    if (bid === 20) {
      const pos = new _M0TP49hoskinson11selunecraft3src8survival8BlockPos(ray.bx, ray.by, ray.bz);
      _M0MP49hoskinson11selunecraft3src8survival14ContainerStore15get__or__create(st.chests, pos);
      st.open_screen = "chest";
      st.open_pos = pos;
      _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "chest_open", ray.bx + 0 + 0.5, ray.by + 0 + 0.5, ray.bz + 0 + 0.5);
      return bid;
    }
    if (bid === 18) {
      st.open_screen = "crafting";
      st.open_pos = new _M0TP49hoskinson11selunecraft3src8survival8BlockPos(ray.bx, ray.by, ray.bz);
      _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "ui_click", ray.bx + 0 + 0.5, ray.by + 0 + 0.5, ray.bz + 0 + 0.5);
      return bid;
    }
    if (bid === 19) {
      const pos = new _M0TP49hoskinson11selunecraft3src8survival8BlockPos(ray.bx, ray.by, ray.bz);
      _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore15get__or__create(st.furnaces, pos);
      st.open_screen = "furnace";
      st.open_pos = pos;
      _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "ui_click", ray.bx + 0 + 0.5, ray.by + 0 + 0.5, ray.bz + 0 + 0.5);
      return bid;
    }
  }
  const _p = p.selected_slot;
  const _p$2 = _p % 9 | 0;
  const slot = _p$2 < 0 ? _p$2 + 9 | 0 : _p$2;
  const _tmp = st.inv.slots;
  const _bind = slot >>> 0 < _tmp.length ? _tmp[slot] : $oob();
  if (_bind.$tag === 1) {
    const _Stack = _bind;
    const _it = _Stack._0;
    const _c = _Stack._1;
    if (_c > 0 && _M0MP49hoskinson11selunecraft3src8survival6ItemId11food__value(_it) > 0) {
      if (_M0MP49hoskinson11selunecraft3src8survival6Vitals3eat(st.vitals, _it)) {
        if (_M0FP49hoskinson11selunecraft3src8survival22mode__consumes__placed(st.mode)) {
          _M0MP49hoskinson11selunecraft3src8survival9Inventory12consume__one(st.inv, slot);
        }
        _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "eat_food", p.x, p.y + 1.52, p.z);
        return 100;
      } else {
        return 0;
      }
    }
  }
  return ray.hit ? 0 : -1;
}
function _M0FP49hoskinson11selunecraft3src3web10mc__attack() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  if (st.vitals.dead) {
    return 0;
  }
  const _p = st.player.selected_slot;
  const _p$2 = _p % 9 | 0;
  const slot = _p$2 < 0 ? _p$2 + 9 | 0 : _p$2;
  const _tmp = st.inv.slots;
  const held = slot >>> 0 < _tmp.length ? _tmp[slot] : $oob();
  const _bind = _M0MP49hoskinson11selunecraft3src8entities11EntityWorld21player__melee__attack(st.entities, st.player, held);
  const _dmg = _bind._0;
  const _hint_opt = _bind._1;
  if (_hint_opt === undefined) {
  } else {
    const _Some = _hint_opt;
    const _h = _Some;
    _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, _h.cue, _h.x, _h.y, _h.z);
  }
  return _dmg;
}
function _M0FP49hoskinson11selunecraft3src3web13mc__inventory() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(1024);
  const _p = "{\"slots\":[";
  buf.val = `${buf.val}${_p}`;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 36) {
      if (i > 0) {
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      }
      const _tmp$2 = st.inv.slots;
      _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob());
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _p$2 = "],\"cursor\":";
  buf.val = `${buf.val}${_p$2}`;
  _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, st.inv.cursor);
  const _p$3 = ",\"craftGrid\":[";
  buf.val = `${buf.val}${_p$3}`;
  let _tmp$2 = 0;
  while (true) {
    const i = _tmp$2;
    if (i < 9) {
      if (i > 0) {
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      }
      const _tmp$3 = st.inv.craft_grid;
      _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, i >>> 0 < _tmp$3.length ? _tmp$3[i] : $oob());
      _tmp$2 = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _p$4 = "],\"selected\":";
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = st.player.selected_slot;
  const _p$6 = _p$5 % 9 | 0;
  const _p$7 = _M0MPC13int3Int18to__string_2einner(_p$6 < 0 ? _p$6 + 9 | 0 : _p$6, 10);
  buf.val = `${buf.val}${_p$7}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web14mc__inv__click(slot, button, shift) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  if (shift && (slot >= 0 && (slot < 36 && st.open_screen === "chest"))) {
    const _bind = st.open_pos;
    if (_bind === undefined) {
    } else {
      const _Some = _bind;
      const _pos = _Some;
      const chest = _M0MP49hoskinson11selunecraft3src8survival14ContainerStore15get__or__create(st.chests, _pos);
      if (_M0MP49hoskinson11selunecraft3src8survival9Container11click__slot(chest, 27 + slot | 0, st.inv, button, true)) {
        _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "ui_click", st.player.x, st.player.y, st.player.z);
        return 1;
      }
      return 0;
    }
  }
  if (_M0MP49hoskinson11selunecraft3src8survival9Inventory11click__slot(st.inv, slot, button, shift)) {
    _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "ui_click", st.player.x, st.player.y, st.player.z);
    return 1;
  } else {
    return 0;
  }
}
function _M0FP49hoskinson11selunecraft3src3web18mc__drop__selected(whole_stack) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  if (st.vitals.dead) {
    return 0;
  }
  const p = st.player;
  const _bind = _M0FP49hoskinson11selunecraft3src3web9look__dir(p.yaw, 0);
  const _dx = _bind._0;
  const _dz = _bind._2;
  const _bind$2 = _M0MP49hoskinson11selunecraft3src8survival9Inventory14drop__selected(st.inv, p.selected_slot, whole_stack, p.x + _dx * 1.2, p.y + 1.1, p.z + _dz * 1.2);
  if (_bind$2 === undefined) {
    return 0;
  } else {
    const _Some = _bind$2;
    const _drop = _Some;
    _M0MP49hoskinson11selunecraft3src8entities11EntityWorld11spawn__item(st.entities, _drop);
    return _drop.count;
  }
}
function _M0FP49hoskinson11selunecraft3src3web18mc__craft__preview(grid_size) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const _bind = _M0FP49hoskinson11selunecraft3src8survival14craft__preview(st.inv.craft_grid, grid_size);
  if (_bind.$tag === 0) {
    return "";
  } else {
    const buf = _M0MPB13StringBuilder21StringBuilder_2einner(128);
    _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, _bind);
    return buf.val;
  }
}
function _M0FP49hoskinson11selunecraft3src3web18mc__craft__confirm(grid_size) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const crafted = _M0FP49hoskinson11selunecraft3src8survival14craft__confirm(st.inv, grid_size);
  if (crafted > 0) {
    _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "craft_anvil", st.player.x, st.player.y, st.player.z);
  }
  return crafted;
}
function _M0FP49hoskinson11selunecraft3src3web15mc__chest__open(x, y, z) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const pos = new _M0TP49hoskinson11selunecraft3src8survival8BlockPos(x, y, z);
  const chest = _M0MP49hoskinson11selunecraft3src8survival14ContainerStore15get__or__create(st.chests, pos);
  st.open_screen = "chest";
  st.open_pos = pos;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(512);
  const _p = "{\"pos\":[";
  buf.val = `${buf.val}${_p}`;
  const _p$2 = _M0MPC13int3Int18to__string_2einner(x, 10);
  buf.val = `${buf.val}${_p$2}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
  const _p$3 = _M0MPC13int3Int18to__string_2einner(y, 10);
  buf.val = `${buf.val}${_p$3}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
  const _p$4 = _M0MPC13int3Int18to__string_2einner(z, 10);
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = "],\"slots\":[";
  buf.val = `${buf.val}${_p$5}`;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < 27) {
      if (i > 0) {
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      }
      const _tmp$2 = chest.slots;
      _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, i >>> 0 < _tmp$2.length ? _tmp$2[i] : $oob());
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  const _p$6 = "]}";
  buf.val = `${buf.val}${_p$6}`;
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web16mc__chest__click(slot, button, shift) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const _bind = st.open_pos;
  if (_bind === undefined) {
    return 0;
  } else {
    const _Some = _bind;
    const _pos = _Some;
    const chest = _M0MP49hoskinson11selunecraft3src8survival14ContainerStore15get__or__create(st.chests, _pos);
    if (_M0MP49hoskinson11selunecraft3src8survival9Container11click__slot(chest, slot, st.inv, button, shift)) {
      _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "ui_click", st.player.x, st.player.y, st.player.z);
      return 1;
    } else {
      return 0;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src3web18mc__furnace__state(x, y, z) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const pos = new _M0TP49hoskinson11selunecraft3src8survival8BlockPos(x, y, z);
  const furn = _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore15get__or__create(st.furnaces, pos);
  st.open_screen = "furnace";
  st.open_pos = pos;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(256);
  const _p = "{\"pos\":[";
  buf.val = `${buf.val}${_p}`;
  const _p$2 = _M0MPC13int3Int18to__string_2einner(x, 10);
  buf.val = `${buf.val}${_p$2}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
  const _p$3 = _M0MPC13int3Int18to__string_2einner(y, 10);
  buf.val = `${buf.val}${_p$3}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
  const _p$4 = _M0MPC13int3Int18to__string_2einner(z, 10);
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = "],\"input\":";
  buf.val = `${buf.val}${_p$5}`;
  _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, furn.input);
  const _p$6 = ",\"fuel\":";
  buf.val = `${buf.val}${_p$6}`;
  _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, furn.fuel);
  const _p$7 = ",\"output\":";
  buf.val = `${buf.val}${_p$7}`;
  _M0FP49hoskinson11selunecraft3src3web17write__slot__json(buf, furn.output);
  const _p$8 = ",\"burn_left_ms\":";
  buf.val = `${buf.val}${_p$8}`;
  const _p$9 = _M0MPC13int3Int18to__string_2einner(furn.burn_left_ms, 10);
  buf.val = `${buf.val}${_p$9}`;
  const _p$10 = ",\"burn_total_ms\":";
  buf.val = `${buf.val}${_p$10}`;
  const _p$11 = _M0MPC13int3Int18to__string_2einner(furn.burn_total_ms, 10);
  buf.val = `${buf.val}${_p$11}`;
  const _p$12 = ",\"progress_ms\":";
  buf.val = `${buf.val}${_p$12}`;
  const _p$13 = _M0MPC13int3Int18to__string_2einner(furn.progress_ms, 10);
  buf.val = `${buf.val}${_p$13}`;
  const _p$14 = ",\"smelt_total_ms\":";
  buf.val = `${buf.val}${_p$14}`;
  const _p$15 = _M0MPC13int3Int18to__string_2einner(10000, 10);
  buf.val = `${buf.val}${_p$15}`;
  const _p$16 = ",\"state\":";
  buf.val = `${buf.val}${_p$16}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival12FurnaceState8to__name(furn.state));
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web18mc__furnace__click(slot, button, shift) {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const _bind = st.open_pos;
  if (_bind === undefined) {
    return 0;
  } else {
    const _Some = _bind;
    const _pos = _Some;
    const furn = _M0MP49hoskinson11selunecraft3src8survival12FurnaceStore15get__or__create(st.furnaces, _pos);
    if (_M0MP49hoskinson11selunecraft3src8survival7Furnace11click__slot(furn, slot, st.inv, button, shift)) {
      _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "ui_click", st.player.x, st.player.y, st.player.z);
      return 1;
    } else {
      return 0;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src3web20mc__close__container() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const overflow = _M0MP49hoskinson11selunecraft3src8survival9Inventory26return__craft__and__cursor(st.inv, st.player.x, st.player.y + 0.5, st.player.z);
  _M0MP49hoskinson11selunecraft3src8entities11EntityWorld12spawn__drops(st.entities, overflow);
  st.open_screen = "";
  st.open_pos = undefined;
}
function _M0FP49hoskinson11selunecraft3src3web12mc__entities() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  return _M0FP49hoskinson11selunecraft3src3web25float32__buf__from__fixed(_M0MP49hoskinson11selunecraft3src8entities11EntityWorld15pack__instances(st.entities));
}
function _M0FP49hoskinson11selunecraft3src3web7mc__sky() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(140);
  const _p = "{\"tod\":";
  buf.val = `${buf.val}${_p}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, st.sky.tod);
  const _p$2 = ",\"lunar_phase\":";
  buf.val = `${buf.val}${_p$2}`;
  const _p$3 = _M0MPC13int3Int18to__string_2einner(st.sky.lunar_phase, 10);
  buf.val = `${buf.val}${_p$3}`;
  const _p$4 = ",\"phase_name\":";
  buf.val = `${buf.val}${_p$4}`;
  _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, _M0MP49hoskinson11selunecraft3src8survival8SkyState11phase__name(st.sky));
  const _p$5 = ",\"night_brightness\":";
  buf.val = `${buf.val}${_p$5}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, _M0MP49hoskinson11selunecraft3src8survival8SkyState17night__brightness(st.sky));
  const _p$6 = ",\"spawn_mult\":";
  buf.val = `${buf.val}${_p$6}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, _M0MP49hoskinson11selunecraft3src8survival8SkyState11spawn__mult(st.sky));
  const _p$7 = ",\"daylight\":";
  buf.val = `${buf.val}${_p$7}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, _M0MP49hoskinson11selunecraft3src8survival8SkyState8daylight(st.sky));
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web17mc__audio__events() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(128);
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 91);
  const _bind = st.audio_queue.len;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
      if (i > 0) {
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 44);
      }
      const _bind$2 = st.audio_queue;
      if (i < 0 || i >= _bind$2.len) {
        $panic();
      }
      const ev = _bind$2.buf[i];
      const _p = "{\"cue\":";
      buf.val = `${buf.val}${_p}`;
      _M0FP49hoskinson11selunecraft3src3web16write__json__str(buf, ev.cue);
      const _p$2 = ",\"x\":";
      buf.val = `${buf.val}${_p$2}`;
      _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, ev.x);
      const _p$3 = ",\"y\":";
      buf.val = `${buf.val}${_p$3}`;
      _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, ev.y);
      const _p$4 = ",\"z\":";
      buf.val = `${buf.val}${_p$4}`;
      _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, ev.z);
      _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 93);
  _M0MPC15array5Array5clearGRP49hoskinson11selunecraft3src3web10AudioEventE(st.audio_queue);
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src3web11mc__respawn() {
  const st = _M0FP49hoskinson11selunecraft3src3web20get__or__init__state();
  _M0MP49hoskinson11selunecraft3src8survival6Vitals7respawn(st.vitals, st.player, st.world);
  const _p = st.mining;
  _p.active = false;
  _p.elapsed_ms = 0;
  _p.required_ms = 0;
  _p.stage = 0;
  st.break_held = false;
  st.spawn_grace_ms = 12000;
  _M0MP49hoskinson11selunecraft3src8entities11EntityWorld21clear__hostiles__near(st.entities, 56.5, 56.5, 20);
  if (_M0IP49hoskinson11selunecraft3src8survival8GameModePB2Eq5equal(st.mode, 0)) {
    const _tmp = st.inv.slots;
    const _bind = 0 >>> 0 < _tmp.length ? _tmp[0] : $oob();
    if (_bind.$tag === 0) {
      const _tmp$2 = st.inv.slots;
      if (0 >>> 0 < _tmp$2.length) {
        _tmp$2[0] = new _M0DTP49hoskinson11selunecraft3src8survival4Slot5Stack(56, 1, _M0MP49hoskinson11selunecraft3src8survival6ItemId15max__durability(56));
      } else {
        $oob();
      }
    }
  }
  _M0MP49hoskinson11selunecraft3src3web11EngineState11push__audio(st, "shrine_chime", st.player.x, st.player.y, st.player.z);
  return _M0FP49hoskinson11selunecraft3src3web14serialize__hud(st);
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
  const sim_p = new _M0TP49hoskinson11selunecraft3src7physics6Player(st.player.x, st.player.y, st.player.z, 0, 0, 0, st.player.yaw, 0, st.player.on_ground, st.player.in_water, st.player.eye_in_water, false, false, false, st.player.selected_slot, 0, 0, st.player.y, 0, 0);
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
  return _M0FP49hoskinson11selunecraft3src6mesher11mesh__chunk(st.world, idx).quad_count;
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
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(200);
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
  const _p$9 = ",\"cutout_quads\":";
  buf.val = `${buf.val}${_p$9}`;
  const _p$10 = _M0MPC13int3Int18to__string_2einner(mesh.cutout_quads, 10);
  buf.val = `${buf.val}${_p$10}`;
  const _p$11 = ",\"cullRatio\":";
  buf.val = `${buf.val}${_p$11}`;
  _M0FP49hoskinson11selunecraft3src3web17write__json__num3(buf, cull_ratio);
  const _p$12 = ",\"worldVoxels\":";
  buf.val = `${buf.val}${_p$12}`;
  const _p$13 = _M0MPC13int3Int18to__string_2einner(602112, 10);
  buf.val = `${buf.val}${_p$13}`;
  const _p$14 = ",\"solidBlocks\":";
  buf.val = `${buf.val}${_p$14}`;
  const _p$15 = _M0MPC13int3Int18to__string_2einner(solid_blocks, 10);
  buf.val = `${buf.val}${_p$15}`;
  const _p$16 = ",\"hits\":";
  buf.val = `${buf.val}${_p$16}`;
  const _p$17 = _M0MPC13int3Int18to__string_2einner(hits, 10);
  buf.val = `${buf.val}${_p$17}`;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 125);
  return buf.val;
}
export { _M0FP49hoskinson11selunecraft3src3web8mc__save as mc_save, _M0FP49hoskinson11selunecraft3src3web8mc__load as mc_load, _M0FP49hoskinson11selunecraft3src3web8mc__init as mc_init, _M0FP49hoskinson11selunecraft3src3web14mc__new__world as mc_new_world, _M0FP49hoskinson11selunecraft3src3web8mc__step as mc_step, _M0FP49hoskinson11selunecraft3src3web13mc__set__slot as mc_set_slot, _M0FP49hoskinson11selunecraft3src3web13mc__set__time as mc_set_time, _M0FP49hoskinson11selunecraft3src3web9mc__break as mc_break, _M0FP49hoskinson11selunecraft3src3web9mc__place as mc_place, _M0FP49hoskinson11selunecraft3src3web16mc__dirty__count as mc_dirty_count, _M0FP49hoskinson11selunecraft3src3web20mc__pop__chunk__mesh as mc_pop_chunk_mesh, _M0FP49hoskinson11selunecraft3src3web25mc__pop__chunk__mesh__bin as mc_pop_chunk_mesh_bin, _M0FP49hoskinson11selunecraft3src3web16mc__mesh__buffer as mc_mesh_buffer, _M0FP49hoskinson11selunecraft3src3web20mc__set__break__held as mc_set_break_held, _M0FP49hoskinson11selunecraft3src3web20mc__mining__progress as mc_mining_progress, _M0FP49hoskinson11selunecraft3src3web7mc__use as mc_use, _M0FP49hoskinson11selunecraft3src3web10mc__attack as mc_attack, _M0FP49hoskinson11selunecraft3src3web13mc__inventory as mc_inventory, _M0FP49hoskinson11selunecraft3src3web14mc__inv__click as mc_inv_click, _M0FP49hoskinson11selunecraft3src3web18mc__drop__selected as mc_drop_selected, _M0FP49hoskinson11selunecraft3src3web18mc__craft__preview as mc_craft_preview, _M0FP49hoskinson11selunecraft3src3web18mc__craft__confirm as mc_craft_confirm, _M0FP49hoskinson11selunecraft3src3web15mc__chest__open as mc_chest_open, _M0FP49hoskinson11selunecraft3src3web16mc__chest__click as mc_chest_click, _M0FP49hoskinson11selunecraft3src3web18mc__furnace__state as mc_furnace_state, _M0FP49hoskinson11selunecraft3src3web18mc__furnace__click as mc_furnace_click, _M0FP49hoskinson11selunecraft3src3web20mc__close__container as mc_close_container, _M0FP49hoskinson11selunecraft3src3web12mc__entities as mc_entities, _M0FP49hoskinson11selunecraft3src3web7mc__sky as mc_sky, _M0FP49hoskinson11selunecraft3src3web17mc__audio__events as mc_audio_events, _M0FP49hoskinson11selunecraft3src3web11mc__respawn as mc_respawn, _M0FP49hoskinson11selunecraft3src3web18mc__bench__raycast as mc_bench_raycast, _M0FP49hoskinson11selunecraft3src3web15mc__bench__step as mc_bench_step, _M0FP49hoskinson11selunecraft3src3web15mc__bench__mesh as mc_bench_mesh, _M0FP49hoskinson11selunecraft3src3web15mc__bench__tick as mc_bench_tick }
