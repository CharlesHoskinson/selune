function _M0TPC13ref3RefGRP49hoskinson11selunecraft3src8launcher14OstPlayerStateE(param0) {
  this.val = param0;
}
function _M0TP49hoskinson11selunecraft3src8launcher14OstPlayerState(param0, param1, param2, param3, param4) {
  this.current_index = param0;
  this.playing = param1;
  this.repeat_one = param2;
  this.volume = param3;
  this.muted = param4;
}
function _M0TPC13ref3RefGjE(param0) {
  this.val = param0;
}
function _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(param0, param1, param2, param3, param4, param5, param6, param7, param8, param9) {
  this.number = param0;
  this.id = param1;
  this.title = param2;
  this.key_mode = param3;
  this.bpm = param4;
  this.duration_hint = param5;
  this.context = param6;
  this.chapter = param7;
  this.filename = param8;
  this.art_filename = param9;
}
function _M0TPC16string10StringView(param0, param1, param2) {
  this.str = param0;
  this.start = param1;
  this.end = param2;
}
function _M0TPB13StringBuilder(param0) {
  this.val = param0;
}
class $PanicError extends Error {}
function $panic(message) {
  throw new $PanicError(message);
}
var _M0FPB19int__to__string__js = (x, radix) => {
  return x.toString(radix);
};
function $oob() {
  throw new Error("Index out of bounds");
}
function _M0TPB5ArrayGRP49hoskinson11selunecraft3src8launcher12OstTrackInfoE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TP49hoskinson11selunecraft3src8launcher14LauncherConfig(param0, param1, param2, param3, param4) {
  this.seed = param0;
  this.mode = param1;
  this.difficulty = param2;
  this.tod = param3;
  this.bench = param4;
}
var _M0FP49hoskinson11selunecraft3src8launcher10ost__state = new _M0TPC13ref3RefGRP49hoskinson11selunecraft3src8launcher14OstPlayerStateE(new _M0TP49hoskinson11selunecraft3src8launcher14OstPlayerState(0, false, false, 0.85, false));
var _M0FP49hoskinson11selunecraft3src8launcher11prng__state = new _M0TPC13ref3RefGjE(1578127047);
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS71 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(1, "ost_01_awakening_in_the_dream", "Awakening in the Dream (A Fold in the Silver Mist)", "D Lydian", 90, "3:30", "Title & Moonstone Shrine Awakening", "Silver mist folds into alabaster silk as seven points of starlight appear through the skylight and Selûne's first waking thought notices you.", "ost_01_awakening_in_the_dream.mp3", "art/01.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS72 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(2, "ost_02_sunlit_moonmeadow", "Sunlit Moonmeadow", "G Major / E Dorian", 102, "3:30", "Moonmeadow Daytime Exploration", "Outside the shrine, daylight settles warmly across emerald terraces and pale birch trees as seven curious wisps drift among opening moonflowers.", "ost_02_sunlit_moonmeadow.mp3", "art/02.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS73 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(3, "ost_03_silverpine_highlands", "Silverpine Highlands", "E Dorian", 88, "3:30", "Alpine Ridges & Snow-Lit Overlooks", "Cool ridges stretch apart until white clouds drift comfortably between tall silver-needled pines and high wind finishes a phrase across the next crest.", "ost_03_silverpine_highlands.mp3", "art/03.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS74 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(4, "ost_04_starlight_canyon", "Starlight Canyon", "A Mixolydian", 98, "3:30", "Rose-Gold Mesas & Crystal Gardens", "Banded cliffs of rose-gold sandstone rise above violet starlight sand where cyan crystal flowers open to bright noon.", "ost_04_starlight_canyon.mp3", "art/04.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS75 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(5, "ost_05_caverns_of_liquid_starlight", "Caverns of Liquid Starlight", "B Aeolian / D Major", 78, "3:30", "Crystal Grottos & Underground Pools", "Far beneath the sleeping hills, crystal skylights pour hushed silverfire into mineral grottos and mirror-smooth subterranean lakes.", "ost_05_caverns_of_liquid_starlight.mp3", "art/05.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS76 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(6, "ost_06_hands_of_silverfire", "Hands of Silverfire (The Co-Dreamer)", "D Major", 96, "3:20", "Crafting, Silverfire Hearth & Sanctuary", "Beside a lit Silverfire hearth, the wanderer blows starlight glass and sets a cooling pane on the sill—for the first time, she is not dreaming alone.", "ost_06_hands_of_silverfire.mp3", "art/06.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS77 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(7, "ost_07_turning_of_the_eight_moons", "Turning of the Eight Moons", "A Dorian (6/8)", 84, "3:40", "Twilight Crossing & Eight Lunar Phases", "Rose-gold fades into twilight amethyst as eight luminous lunar phases begin their slow rotation overhead above mirror travertine pools.", "ost_07_turning_of_the_eight_moons.mp3", "art/07.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS78 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(8, "ost_08_astral_midnight", "Astral Midnight", "E Aeolian", 74, "3:40", "Deep Midnight & Starlit Shrines", "In the deepest velvet center of the living dream, starlight hangs close enough to touch while crystal shrines mirror themselves on ink-dark water.", "ost_08_astral_midnight.mp3", "art/08.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS79 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(9, "ost_09_ripples_at_the_edge_of_sleep", "Ripples at the Edge of Sleep", "B Phrygian", 108, "3:20", "Nocturnal Tension & Shadow Stalkers", "At the unlit fringe of the dream, half-formed silhouettes ripple across pale mist and dark water, calling the wanderer to sharp nocturnal alertness.", "ost_09_ripples_at_the_edge_of_sleep.mp3", "art/09.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS80 = new _M0TP49hoskinson11selunecraft3src8launcher12OstTrackInfo(10, "ost_10_silver_dawn", "Silver Dawn (The Dream Endures)", "D Lydian", 92, "3:45", "Sunrise Return & Grand Album Finale", "Silver-gold morning climbs the alabaster arches of the Moonstone Shrine as the stone itself remembers the wanderer's glass—the dream endures.", "ost_10_silver_dawn.mp3", "art/10.jpg");
var _M0FP49hoskinson11selunecraft3src8launcher14sanitize__seedN5max64S139 = 2147483647n;
var _M0FP49hoskinson11selunecraft3src8launcher9join__urlN6recordS99 = new _M0TPC16string10StringView("/", 0, 1);
function _M0MPB13StringBuilder21StringBuilder_2einner(capacity) {
  return capacity >= 0 ? new _M0TPB13StringBuilder("") : $panic("capacity must be non-negative");
}
function _M0IPB13StringBuilderPB6Logger11write__char(self, ch) {
  self.val = `${self.val}${String.fromCodePoint(ch)}`;
}
function _M0MPC16string6String26unsafe__clamp__end__offset(self, base, lo, end_bound, end) {
  const rel_lo = lo - base | 0;
  const len = end_bound - base | 0;
  if (end <= rel_lo) {
    return lo;
  } else {
    if (end >= len) {
      return end_bound;
    } else {
      const pos = base + end | 0;
      let _tmp;
      const _p = self.charCodeAt(pos);
      if (_p >= 56320 && _p <= 57343) {
        const _p$2 = self.charCodeAt(pos - 1 | 0);
        _tmp = _p$2 >= 55296 && _p$2 <= 56319;
      } else {
        _tmp = false;
      }
      if (_tmp) {
        return pos - 1 | 0;
      } else {
        return pos;
      }
    }
  }
}
function _M0MPC16string6String28unsafe__clamp__start__offset(self, base, end_bound, start) {
  const len = end_bound - base | 0;
  if (start <= 0) {
    return base;
  } else {
    if (start >= len) {
      return end_bound;
    } else {
      const pos = base + start | 0;
      let _tmp;
      const _p = self.charCodeAt(pos);
      if (_p >= 56320 && _p <= 57343) {
        const _p$2 = self.charCodeAt(pos - 1 | 0);
        _tmp = _p$2 >= 55296 && _p$2 <= 56319;
      } else {
        _tmp = false;
      }
      if (_tmp) {
        return pos + 1 | 0;
      } else {
        return pos;
      }
    }
  }
}
function _M0MPC13int3Int18to__string_2einner(self, radix) {
  return _M0FPB19int__to__string__js(self, radix);
}
function _M0MPC16string10StringView9to__owned(self) {
  return self.str.substring(self.start, self.end);
}
function _M0MPC16string6String20unsafe__range__equal(self, start, other, other_start, len) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < len) {
      if (self.charCodeAt(start + i | 0) === other.charCodeAt(other_start + i | 0)) {
      } else {
        return false;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return true;
}
function _M0MPC16string10StringView11has__suffix(self, str) {
  const self_len = self.end - self.start | 0;
  const str_len = str.end - str.start | 0;
  if (str_len <= self_len) {
    const start = self_len - str_len | 0;
    return str_len === 0 || self.str.charCodeAt(self.start + start | 0) === str.str.charCodeAt(str.start) ? _M0MPC16string6String20unsafe__range__equal(self.str, self.start + start | 0, str.str, str.start, str_len) : false;
  } else {
    return false;
  }
}
function _M0MPC16string6String11has__suffix(self, str) {
  return _M0MPC16string10StringView11has__suffix(new _M0TPC16string10StringView(self, 0, self.length), str);
}
function _M0MPC16double6Double7to__int(self) {
  return self !== self ? 0 : self >= 2147483647 ? 2147483647 : self <= -2147483648 ? -2147483648 : self | 0;
}
function _M0MPC16double6Double5floor(_tmp) {
  return Math.floor(_tmp);
}
function _M0FP49hoskinson11selunecraft3src8launcher11ost__tracks() {
  return new _M0TPB5ArrayGRP49hoskinson11selunecraft3src8launcher12OstTrackInfoE([_M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS71, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS72, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS73, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS74, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS75, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS76, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS77, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS78, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS79, _M0FP49hoskinson11selunecraft3src8launcher11ost__tracksN6recordS80], 10);
}
function _M0FP49hoskinson11selunecraft3src8launcher18ost__clamp__volume(vol) {
  return vol !== vol || vol <= 0 ? 0 : vol >= 1 ? 1 : vol;
}
function _M0FP49hoskinson11selunecraft3src8launcher17ost__format__time(sec) {
  if (sec !== sec || sec <= 0) {
    return "0:00";
  }
  const total = _M0MPC16double6Double7to__int(_M0MPC16double6Double5floor(sec));
  const mins = total / 60 | 0;
  const rem = total % 60 | 0;
  const sb = _M0MPB13StringBuilder21StringBuilder_2einner(8);
  const _p = _M0MPC13int3Int18to__string_2einner(mins, 10);
  sb.val = `${sb.val}${_p}`;
  _M0IPB13StringBuilderPB6Logger11write__char(sb, 58);
  if (rem < 10) {
    _M0IPB13StringBuilderPB6Logger11write__char(sb, 48);
  }
  const _p$2 = _M0MPC13int3Int18to__string_2einner(rem, 10);
  sb.val = `${sb.val}${_p$2}`;
  return sb.val;
}
function _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, s) {
  _M0IPB13StringBuilderPB6Logger11write__char(sb, 34);
  const _bind = s.length;
  let _tmp = 0;
  while (true) {
    const _string_index = _tmp;
    if (_string_index < _bind) {
      let _decoded_next_string_index;
      let _decoded_char;
      _L: {
        const _bind$2 = s.charCodeAt(_string_index);
        if (_bind$2 >= 55296 && _bind$2 <= 56319 && (_string_index + 1 | 0) < _bind) {
          const _bind$3 = s.charCodeAt(_string_index + 1 | 0);
          if (_bind$3 >= 56320 && _bind$3 <= 57343) {
            const _tmp$2 = _string_index + 2 | 0;
            const _p = (((Math.imul(_bind$2 - 55296 | 0, 1024) | 0) + _bind$3 | 0) - 56320 | 0) + 65536 | 0;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          } else {
            const _tmp$2 = _string_index + 1 | 0;
            const _p = _bind$2;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          }
        } else {
          const _tmp$2 = _string_index + 1 | 0;
          const _p = _bind$2;
          _decoded_next_string_index = _tmp$2;
          _decoded_char = _p;
          break _L;
        }
      }
      if (_decoded_char === 34) {
        const _p = "\\\"";
        sb.val = `${sb.val}${_p}`;
      } else {
        if (_decoded_char === 92) {
          const _p = "\\\\";
          sb.val = `${sb.val}${_p}`;
        } else {
          if (_decoded_char === 10) {
            const _p = "\\n";
            sb.val = `${sb.val}${_p}`;
          } else {
            if (_decoded_char === 13) {
              const _p = "\\r";
              sb.val = `${sb.val}${_p}`;
            } else {
              if (_decoded_char === 9) {
                const _p = "\\t";
                sb.val = `${sb.val}${_p}`;
              } else {
                _M0IPB13StringBuilderPB6Logger11write__char(sb, _decoded_char);
              }
            }
          }
        }
      }
      _tmp = _decoded_next_string_index;
      continue;
    } else {
      break;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(sb, 34);
}
function _M0FP49hoskinson11selunecraft3src8launcher9join__url(base, rel) {
  return base === "" ? rel : _M0MPC16string6String11has__suffix(base, _M0FP49hoskinson11selunecraft3src8launcher9join__urlN6recordS99) ? `${base}${rel}` : `${base}/${rel}`;
}
function _M0FP49hoskinson11selunecraft3src8launcher18write__track__json(sb, t, audio_base) {
  const _p = "{\"number\":";
  sb.val = `${sb.val}${_p}`;
  const _p$2 = _M0MPC13int3Int18to__string_2einner(t.number, 10);
  sb.val = `${sb.val}${_p$2}`;
  const _p$3 = ",\"index\":";
  sb.val = `${sb.val}${_p$3}`;
  const _p$4 = _M0MPC13int3Int18to__string_2einner(t.number - 1 | 0, 10);
  sb.val = `${sb.val}${_p$4}`;
  const _p$5 = ",\"id\":";
  sb.val = `${sb.val}${_p$5}`;
  _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, t.id);
  const _p$6 = ",\"title\":";
  sb.val = `${sb.val}${_p$6}`;
  _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, t.title);
  const _p$7 = ",\"keyMode\":";
  sb.val = `${sb.val}${_p$7}`;
  _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, t.key_mode);
  const _p$8 = ",\"bpm\":";
  sb.val = `${sb.val}${_p$8}`;
  const _p$9 = _M0MPC13int3Int18to__string_2einner(t.bpm, 10);
  sb.val = `${sb.val}${_p$9}`;
  const _p$10 = ",\"durationHint\":";
  sb.val = `${sb.val}${_p$10}`;
  _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, t.duration_hint);
  const _p$11 = ",\"context\":";
  sb.val = `${sb.val}${_p$11}`;
  _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, t.context);
  const _p$12 = ",\"chapter\":";
  sb.val = `${sb.val}${_p$12}`;
  _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, t.chapter);
  const _p$13 = ",\"audioUrl\":";
  sb.val = `${sb.val}${_p$13}`;
  _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, _M0FP49hoskinson11selunecraft3src8launcher9join__url(audio_base, t.filename));
  const _p$14 = ",\"artUrl\":";
  sb.val = `${sb.val}${_p$14}`;
  _M0FP49hoskinson11selunecraft3src8launcher16write__json__str(sb, _M0FP49hoskinson11selunecraft3src8launcher9join__url(audio_base, t.art_filename));
  _M0IPB13StringBuilderPB6Logger11write__char(sb, 125);
}
function _M0FP49hoskinson11selunecraft3src8launcher18ost__catalog__json(audio_base) {
  const tracks = _M0FP49hoskinson11selunecraft3src8launcher11ost__tracks();
  const sb = _M0MPB13StringBuilder21StringBuilder_2einner(4096);
  _M0IPB13StringBuilderPB6Logger11write__char(sb, 91);
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < tracks.len) {
      if (i > 0) {
        _M0IPB13StringBuilderPB6Logger11write__char(sb, 44);
      }
      if (i < 0 || i >= tracks.len) {
        $panic();
      }
      _M0FP49hoskinson11selunecraft3src8launcher18write__track__json(sb, tracks.buf[i], audio_base);
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  _M0IPB13StringBuilderPB6Logger11write__char(sb, 93);
  return sb.val;
}
function _M0FP49hoskinson11selunecraft3src8launcher16ost__state__json(audio_base) {
  const tracks = _M0FP49hoskinson11selunecraft3src8launcher11ost__tracks();
  const st = _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val;
  const _p = st.current_index;
  const _p$2 = tracks.len;
  const idx = _p$2 <= 0 ? 0 : ((_p % _p$2 | 0) + _p$2 | 0) % _p$2 | 0;
  const eff_vol = st.muted ? 0 : st.volume;
  const sb = _M0MPB13StringBuilder21StringBuilder_2einner(768);
  const _p$3 = "{\"index\":";
  sb.val = `${sb.val}${_p$3}`;
  const _p$4 = _M0MPC13int3Int18to__string_2einner(idx, 10);
  sb.val = `${sb.val}${_p$4}`;
  const _p$5 = ",\"count\":";
  sb.val = `${sb.val}${_p$5}`;
  const _p$6 = _M0MPC13int3Int18to__string_2einner(tracks.len, 10);
  sb.val = `${sb.val}${_p$6}`;
  const _p$7 = ",\"playing\":";
  sb.val = `${sb.val}${_p$7}`;
  const _p$8 = st.playing ? "true" : "false";
  sb.val = `${sb.val}${_p$8}`;
  const _p$9 = ",\"repeatOne\":";
  sb.val = `${sb.val}${_p$9}`;
  const _p$10 = st.repeat_one ? "true" : "false";
  sb.val = `${sb.val}${_p$10}`;
  const _p$11 = ",\"volume\":";
  sb.val = `${sb.val}${_p$11}`;
  const _p$12 = String(st.volume);
  sb.val = `${sb.val}${_p$12}`;
  const _p$13 = ",\"muted\":";
  sb.val = `${sb.val}${_p$13}`;
  const _p$14 = st.muted ? "true" : "false";
  sb.val = `${sb.val}${_p$14}`;
  const _p$15 = ",\"effectiveVolume\":";
  sb.val = `${sb.val}${_p$15}`;
  const _p$16 = String(eff_vol);
  sb.val = `${sb.val}${_p$16}`;
  const _p$17 = ",\"track\":";
  sb.val = `${sb.val}${_p$17}`;
  if (idx < 0 || idx >= tracks.len) {
    $panic();
  }
  _M0FP49hoskinson11selunecraft3src8launcher18write__track__json(sb, tracks.buf[idx], audio_base);
  _M0IPB13StringBuilderPB6Logger11write__char(sb, 125);
  return sb.val;
}
function _M0FP49hoskinson11selunecraft3src8launcher14lc__ost__count() {
  return _M0FP49hoskinson11selunecraft3src8launcher11ost__tracks().len;
}
function _M0FP49hoskinson11selunecraft3src8launcher22lc__ost__catalog__json(audio_base) {
  return _M0FP49hoskinson11selunecraft3src8launcher18ost__catalog__json(audio_base);
}
function _M0FP49hoskinson11selunecraft3src8launcher20lc__ost__state__json(audio_base) {
  return _M0FP49hoskinson11selunecraft3src8launcher16ost__state__json(audio_base);
}
function _M0FP49hoskinson11selunecraft3src8launcher15lc__ost__select(idx, autoplay) {
  const n = _M0FP49hoskinson11selunecraft3src8launcher11ost__tracks().len;
  const next = n <= 0 ? 0 : ((idx % n | 0) + n | 0) % n | 0;
  _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.current_index = next;
  if (autoplay) {
    _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.playing = true;
  }
  return next;
}
function _M0FP49hoskinson11selunecraft3src8launcher13lc__ost__step(delta) {
  const n = _M0FP49hoskinson11selunecraft3src8launcher11ost__tracks().len;
  const _p = _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.current_index + delta | 0;
  const next = n <= 0 ? 0 : ((_p % n | 0) + n | 0) % n | 0;
  _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.current_index = next;
  return next;
}
function _M0FP49hoskinson11selunecraft3src8launcher14lc__ost__ended() {
  const st = _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val;
  return st.repeat_one ? st.current_index : _M0FP49hoskinson11selunecraft3src8launcher13lc__ost__step(1);
}
function _M0FP49hoskinson11selunecraft3src8launcher21lc__ost__set__playing(playing) {
  _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.playing = playing;
  return playing;
}
function _M0FP49hoskinson11selunecraft3src8launcher23lc__ost__toggle__repeat() {
  _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.repeat_one = !_M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.repeat_one;
  return _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.repeat_one;
}
function _M0FP49hoskinson11selunecraft3src8launcher20lc__ost__set__volume(vol) {
  const v = _M0FP49hoskinson11selunecraft3src8launcher18ost__clamp__volume(vol);
  _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.volume = v;
  if (v > 0) {
    _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.muted = false;
  }
  return v;
}
function _M0FP49hoskinson11selunecraft3src8launcher21lc__ost__toggle__mute() {
  _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.muted = !_M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.muted;
  return _M0FP49hoskinson11selunecraft3src8launcher10ost__state.val.muted;
}
function _M0FP49hoskinson11selunecraft3src8launcher21lc__ost__format__time(sec) {
  return _M0FP49hoskinson11selunecraft3src8launcher17ost__format__time(sec);
}
function _M0MP49hoskinson11selunecraft3src8launcher14LauncherConfig3new(seed, mode, difficulty, tod, bench) {
  return new _M0TP49hoskinson11selunecraft3src8launcher14LauncherConfig(seed < 0 ? 0 : seed > 2147483647 ? 2147483647 : seed, mode === "" ? "survival" : mode, difficulty, tod === "" ? "day" : tod, bench);
}
function _M0FP49hoskinson11selunecraft3src8launcher15next__prng__u32() {
  let x = _M0FP49hoskinson11selunecraft3src8launcher11prng__state.val;
  if (x === 0) {
    x = 1578127047;
  }
  x = x ^ x << 13;
  x = x ^ (x >>> 17 | 0);
  x = x ^ x << 5;
  _M0FP49hoskinson11selunecraft3src8launcher11prng__state.val = x;
  return x;
}
function _M0FP49hoskinson11selunecraft3src8launcher14sanitize__seed(raw) {
  let state = 0;
  let acc = 0n;
  const _bind = raw.length;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
      const cu = i >>> 0 < raw.length ? raw.charCodeAt(i) : $oob();
      if (cu === 45) {
        if (state === 0) {
          state = 1;
        } else {
          if (state === 1) {
            return 42;
          } else {
            break;
          }
        }
      } else {
        if (cu >= 48 && cu <= 57) {
          const digit = BigInt.asUintN(64, BigInt(cu - 48 | 0));
          if (state !== 2) {
            state = 2;
            acc = digit;
          } else {
            if (BigInt.asIntN(64, acc) < BigInt.asIntN(64, _M0FP49hoskinson11selunecraft3src8launcher14sanitize__seedN5max64S139)) {
              const next = BigInt.asUintN(64, BigInt.asUintN(64, acc * 10n) + digit);
              acc = BigInt.asIntN(64, next) >= BigInt.asIntN(64, _M0FP49hoskinson11selunecraft3src8launcher14sanitize__seedN5max64S139) ? _M0FP49hoskinson11selunecraft3src8launcher14sanitize__seedN5max64S139 : next;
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
  return state !== 2 ? 42 : Number(BigInt.asIntN(32, acc)) | 0;
}
function _M0FP49hoskinson11selunecraft3src8launcher24random__seed__from__unit(rand_unit) {
  if (rand_unit >= 0 && rand_unit < 1) {
    const raw_off = _M0MPC16double6Double7to__int(rand_unit * (999899 + 0));
    const off = raw_off < 0 ? 0 : raw_off > 999898 ? 999898 : raw_off;
    return 100 + off | 0;
  } else {
    if (rand_unit >= 1) {
      return 999998;
    } else {
      const span_u = 999899;
      return 100 + ((_M0FP49hoskinson11selunecraft3src8launcher15next__prng__u32() >>> 0) % (span_u >>> 0) | 0) | 0;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8launcher13is__ascii__ws(cu) {
  return cu === 32 || (cu === 9 || (cu === 10 || cu === 13));
}
function _M0FP49hoskinson11selunecraft3src8launcher15trim__ascii__ws(s) {
  const len = s.length;
  let start = 0;
  while (true) {
    let _tmp;
    if (start < len) {
      const _tmp$2 = start;
      _tmp = _M0FP49hoskinson11selunecraft3src8launcher13is__ascii__ws(_tmp$2 >>> 0 < s.length ? s.charCodeAt(_tmp$2) : $oob());
    } else {
      _tmp = false;
    }
    if (_tmp) {
      start = start + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  let end = len;
  while (true) {
    let _tmp;
    if (end > start) {
      const _tmp$2 = end - 1 | 0;
      _tmp = _M0FP49hoskinson11selunecraft3src8launcher13is__ascii__ws(_tmp$2 >>> 0 < s.length ? s.charCodeAt(_tmp$2) : $oob());
    } else {
      _tmp = false;
    }
    if (_tmp) {
      end = end - 1 | 0;
      continue;
    } else {
      break;
    }
  }
  if (start === 0 && end === len) {
    return s;
  }
  const _bind = start;
  const _bind$2 = end;
  const _bind$3 = s.length;
  const _bind$4 = _M0MPC16string6String28unsafe__clamp__start__offset(s, 0, _bind$3, _bind);
  const _bind$5 = _M0MPC16string6String26unsafe__clamp__end__offset(s, 0, _bind$4, _bind$3, _bind$2);
  return _M0MPC16string10StringView9to__owned(new _M0TPC16string10StringView(s, _bind$4, _bind$5));
}
function _M0FP49hoskinson11selunecraft3src8launcher12preset__seed(preset, rand_unit) {
  const key = _M0FP49hoskinson11selunecraft3src8launcher15trim__ascii__ws(preset);
  _L: {
    switch (key) {
      case "42": {
        return 42;
      }
      case "1337": {
        return 1337;
      }
      case "777": {
        return 777;
      }
      case "random": {
        break _L;
      }
      case "RANDOM": {
        break _L;
      }
      case "Random": {
        break _L;
      }
      default: {
        return _M0FP49hoskinson11selunecraft3src8launcher14sanitize__seed(preset);
      }
    }
  }
  return _M0FP49hoskinson11selunecraft3src8launcher24random__seed__from__unit(rand_unit);
}
function _M0FP49hoskinson11selunecraft3src8launcher18is__preset__active(preset, seed) {
  return preset === _M0MPC13int3Int18to__string_2einner(seed < 0 ? 0 : seed > 2147483647 ? 2147483647 : seed, 10);
}
function _M0FP49hoskinson11selunecraft3src8launcher13toggle__theme(current) {
  return (current === "vellum" ? "vellum" : "midnight") === "vellum" ? "midnight" : "vellum";
}
function _M0FP49hoskinson11selunecraft3src8launcher20theme__button__label(theme) {
  return (theme === "vellum" ? "vellum" : "midnight") === "vellum" ? "Midnight" : "Vellum";
}
function _M0FP49hoskinson11selunecraft3src8launcher11mode__label(mode) {
  const resolved = mode === "" ? "survival" : mode;
  switch (resolved) {
    case "survival": {
      return "Survival";
    }
    case "creative": {
      return "Creative";
    }
    case "walk": {
      return "Walk";
    }
    case "fly": {
      return "Fly";
    }
    default: {
      return resolved;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8launcher10tod__label(tod) {
  const resolved = tod === "" ? "day" : tod;
  switch (resolved) {
    case "day": {
      return "Sunlit Day";
    }
    case "twilight": {
      return "Twilight";
    }
    case "night": {
      return "Astral Midnight";
    }
    default: {
      return resolved;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8launcher17difficulty__label(difficulty) {
  switch (difficulty) {
    case "": {
      return "";
    }
    case "moonmeadow": {
      return "Moonmeadow";
    }
    case "astral": {
      return "Astral";
    }
    default: {
      return difficulty;
    }
  }
}
function _M0FP49hoskinson11selunecraft3src8launcher26is__urlencoded__unreserved(cp) {
  return cp >= 48 && cp <= 57 || (cp >= 65 && cp <= 90 || (cp >= 97 && cp <= 122 || (cp === 42 || (cp === 45 || (cp === 46 || cp === 95)))));
}
function _M0FP49hoskinson11selunecraft3src8launcher10hex__upper(nibble) {
  const v = nibble & 15;
  return v < 10 ? 48 + v | 0 : 55 + v | 0;
}
function _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, byte) {
  const b = byte & 255;
  _M0IPB13StringBuilderPB6Logger11write__char(buf, 37);
  _M0IPB13StringBuilderPB6Logger11write__char(buf, _M0FP49hoskinson11selunecraft3src8launcher10hex__upper(b >> 4));
  _M0IPB13StringBuilderPB6Logger11write__char(buf, _M0FP49hoskinson11selunecraft3src8launcher10hex__upper(b & 15));
}
function _M0FP49hoskinson11selunecraft3src8launcher24encode__query__component(value) {
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(value.length + 8 | 0);
  const _bind = value.length;
  let _tmp = 0;
  while (true) {
    const _string_index = _tmp;
    if (_string_index < _bind) {
      let _decoded_next_string_index;
      let _decoded_char;
      _L: {
        const _bind$2 = value.charCodeAt(_string_index);
        if (_bind$2 >= 55296 && _bind$2 <= 56319 && (_string_index + 1 | 0) < _bind) {
          const _bind$3 = value.charCodeAt(_string_index + 1 | 0);
          if (_bind$3 >= 56320 && _bind$3 <= 57343) {
            const _tmp$2 = _string_index + 2 | 0;
            const _p = (((Math.imul(_bind$2 - 55296 | 0, 1024) | 0) + _bind$3 | 0) - 56320 | 0) + 65536 | 0;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          } else {
            const _tmp$2 = _string_index + 1 | 0;
            const _p = _bind$2;
            _decoded_next_string_index = _tmp$2;
            _decoded_char = _p;
            break _L;
          }
        } else {
          const _tmp$2 = _string_index + 1 | 0;
          const _p = _bind$2;
          _decoded_next_string_index = _tmp$2;
          _decoded_char = _p;
          break _L;
        }
      }
      const cp = _decoded_char;
      if (cp === 32) {
        _M0IPB13StringBuilderPB6Logger11write__char(buf, 43);
      } else {
        if (_M0FP49hoskinson11selunecraft3src8launcher26is__urlencoded__unreserved(cp)) {
          _M0IPB13StringBuilderPB6Logger11write__char(buf, _decoded_char);
        } else {
          if (cp < 128) {
            _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, cp);
          } else {
            if (cp < 2048) {
              _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 192 | cp >> 6);
              _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 128 | cp & 63);
            } else {
              if (cp < 65536) {
                _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 224 | cp >> 12);
                _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 128 | cp >> 6 & 63);
                _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 128 | cp & 63);
              } else {
                _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 240 | cp >> 18);
                _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 128 | cp >> 12 & 63);
                _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 128 | cp >> 6 & 63);
                _M0FP49hoskinson11selunecraft3src8launcher16write__pct__byte(buf, 128 | cp & 63);
              }
            }
          }
        }
      }
      _tmp = _decoded_next_string_index;
      continue;
    } else {
      break;
    }
  }
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src8launcher21has__query__separator(s) {
  const _bind = s.length;
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < _bind) {
      if ((i >>> 0 < s.length ? s.charCodeAt(i) : $oob()) === 63) {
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
function _M0FP49hoskinson11selunecraft3src8launcher21format__query__params(cfg) {
  const _p = cfg.seed;
  const seed = _p < 0 ? 0 : _p > 2147483647 ? 2147483647 : _p;
  const _p$2 = cfg.mode;
  const mode = _p$2 === "" ? "survival" : _p$2;
  const _p$3 = cfg.tod;
  const tod = _p$3 === "" ? "day" : _p$3;
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(96);
  const _p$4 = "seed=";
  buf.val = `${buf.val}${_p$4}`;
  const _p$5 = _M0MPC13int3Int18to__string_2einner(seed, 10);
  buf.val = `${buf.val}${_p$5}`;
  const _p$6 = "&mode=";
  buf.val = `${buf.val}${_p$6}`;
  const _p$7 = _M0FP49hoskinson11selunecraft3src8launcher24encode__query__component(mode);
  buf.val = `${buf.val}${_p$7}`;
  const _p$8 = cfg.difficulty;
  const _p$9 = "";
  if (!(_p$8 === _p$9)) {
    const _p$10 = "&difficulty=";
    buf.val = `${buf.val}${_p$10}`;
    const _p$11 = _M0FP49hoskinson11selunecraft3src8launcher24encode__query__component(cfg.difficulty);
    buf.val = `${buf.val}${_p$11}`;
  }
  const _p$10 = "&tod=";
  buf.val = `${buf.val}${_p$10}`;
  const _p$11 = _M0FP49hoskinson11selunecraft3src8launcher24encode__query__component(tod);
  buf.val = `${buf.val}${_p$11}`;
  if (cfg.bench) {
    const _p$12 = "&bench=1";
    buf.val = `${buf.val}${_p$12}`;
  }
  const _p$12 = "&autostart=1";
  buf.val = `${buf.val}${_p$12}`;
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src8launcher18build__launch__url(base_url, seed, mode, difficulty, tod, bench) {
  const base = base_url === "" ? "web/index.html" : base_url;
  const cfg = _M0MP49hoskinson11selunecraft3src8launcher14LauncherConfig3new(seed, mode, difficulty, tod, bench);
  const query = _M0FP49hoskinson11selunecraft3src8launcher21format__query__params(cfg);
  const len = base.length;
  const _tmp = len - 1 | 0;
  const last = _tmp >>> 0 < base.length ? base.charCodeAt(_tmp) : $oob();
  return last === 63 || last === 38 ? `${base}${query}` : _M0FP49hoskinson11selunecraft3src8launcher21has__query__separator(base) ? `${base}&${query}` : `${base}?${query}`;
}
function _M0FP49hoskinson11selunecraft3src8launcher18stage__badge__text(seed, mode, difficulty, tod, bench) {
  const s = seed < 0 ? 0 : seed > 2147483647 ? 2147483647 : seed;
  const mode_txt = _M0FP49hoskinson11selunecraft3src8launcher11mode__label(mode);
  const diff_txt = _M0FP49hoskinson11selunecraft3src8launcher17difficulty__label(difficulty);
  const tod_txt = _M0FP49hoskinson11selunecraft3src8launcher10tod__label(tod);
  const buf = _M0MPB13StringBuilder21StringBuilder_2einner(64);
  const _p = "Seed ";
  buf.val = `${buf.val}${_p}`;
  const _p$2 = _M0MPC13int3Int18to__string_2einner(s, 10);
  buf.val = `${buf.val}${_p$2}`;
  const _p$3 = " · ";
  buf.val = `${buf.val}${_p$3}`;
  buf.val = `${buf.val}${mode_txt}`;
  const _p$4 = "";
  if (!(diff_txt === _p$4)) {
    const _p$5 = " · ";
    buf.val = `${buf.val}${_p$5}`;
    buf.val = `${buf.val}${diff_txt}`;
  }
  const _p$5 = " · ";
  buf.val = `${buf.val}${_p$5}`;
  buf.val = `${buf.val}${tod_txt}`;
  if (bench) {
    const _p$6 = " · Bench";
    buf.val = `${buf.val}${_p$6}`;
  }
  return buf.val;
}
function _M0FP49hoskinson11selunecraft3src8launcher18lc__sanitize__seed(raw) {
  return _M0FP49hoskinson11selunecraft3src8launcher14sanitize__seed(raw);
}
function _M0FP49hoskinson11selunecraft3src8launcher14lc__build__url(base_url, seed, mode, difficulty, tod, bench) {
  return _M0FP49hoskinson11selunecraft3src8launcher18build__launch__url(base_url, seed, mode, difficulty, tod, bench);
}
function _M0FP49hoskinson11selunecraft3src8launcher16lc__stage__badge(seed, mode, difficulty, tod, bench) {
  return _M0FP49hoskinson11selunecraft3src8launcher18stage__badge__text(seed, mode, difficulty, tod, bench);
}
function _M0FP49hoskinson11selunecraft3src8launcher17lc__toggle__theme(current) {
  return _M0FP49hoskinson11selunecraft3src8launcher13toggle__theme(current);
}
function _M0FP49hoskinson11selunecraft3src8launcher16lc__preset__seed(preset, rand_unit) {
  return _M0FP49hoskinson11selunecraft3src8launcher12preset__seed(preset, rand_unit);
}
function _M0FP49hoskinson11selunecraft3src8launcher20lc__normalize__theme(raw) {
  return raw === "vellum" ? "vellum" : "midnight";
}
function _M0FP49hoskinson11selunecraft3src8launcher16lc__theme__label(theme) {
  return _M0FP49hoskinson11selunecraft3src8launcher20theme__button__label(theme);
}
function _M0FP49hoskinson11selunecraft3src8launcher22lc__is__preset__active(preset, seed) {
  return _M0FP49hoskinson11selunecraft3src8launcher18is__preset__active(preset, seed);
}
function _M0FP49hoskinson11selunecraft3src8launcher17lc__format__query(seed, mode, difficulty, tod, bench) {
  return _M0FP49hoskinson11selunecraft3src8launcher21format__query__params(_M0MP49hoskinson11selunecraft3src8launcher14LauncherConfig3new(seed, mode, difficulty, tod, bench));
}
export { _M0FP49hoskinson11selunecraft3src8launcher14lc__ost__count as lc_ost_count, _M0FP49hoskinson11selunecraft3src8launcher22lc__ost__catalog__json as lc_ost_catalog_json, _M0FP49hoskinson11selunecraft3src8launcher20lc__ost__state__json as lc_ost_state_json, _M0FP49hoskinson11selunecraft3src8launcher15lc__ost__select as lc_ost_select, _M0FP49hoskinson11selunecraft3src8launcher13lc__ost__step as lc_ost_step, _M0FP49hoskinson11selunecraft3src8launcher14lc__ost__ended as lc_ost_ended, _M0FP49hoskinson11selunecraft3src8launcher21lc__ost__set__playing as lc_ost_set_playing, _M0FP49hoskinson11selunecraft3src8launcher23lc__ost__toggle__repeat as lc_ost_toggle_repeat, _M0FP49hoskinson11selunecraft3src8launcher20lc__ost__set__volume as lc_ost_set_volume, _M0FP49hoskinson11selunecraft3src8launcher21lc__ost__toggle__mute as lc_ost_toggle_mute, _M0FP49hoskinson11selunecraft3src8launcher21lc__ost__format__time as lc_ost_format_time, _M0FP49hoskinson11selunecraft3src8launcher18lc__sanitize__seed as lc_sanitize_seed, _M0FP49hoskinson11selunecraft3src8launcher14lc__build__url as lc_build_url, _M0FP49hoskinson11selunecraft3src8launcher16lc__stage__badge as lc_stage_badge, _M0FP49hoskinson11selunecraft3src8launcher17lc__toggle__theme as lc_toggle_theme, _M0FP49hoskinson11selunecraft3src8launcher16lc__preset__seed as lc_preset_seed, _M0FP49hoskinson11selunecraft3src8launcher20lc__normalize__theme as lc_normalize_theme, _M0FP49hoskinson11selunecraft3src8launcher16lc__theme__label as lc_theme_label, _M0FP49hoskinson11selunecraft3src8launcher22lc__is__preset__active as lc_is_preset_active, _M0FP49hoskinson11selunecraft3src8launcher17lc__format__query as lc_format_query }
