/*
 * mbt_ts_bridge.c — Pinned Tree-Sitter MoonBit & MBTP Syntax Adapter Bridge
 *
 * Links directly against libtree-sitter and the pinned C grammars from
 * tools/vendor/tree-sitter-moonbit (main grammar for .mbt/.mbti/moon.pkg
 * and mbtp grammar for .mbtp predicate files).
 *
 * Security & Robustness Hardening (P1-11 / C18):
 * - Enforces an explicit input ceiling strictly below Tree-sitter's 32-bit
 *   uint32_t limit (default 64 MiB, configurable via --max-bytes, hard-capped
 *   at UINT32_MAX - 1) BEFORE allocation and BEFORE ts_parser_parse_string.
 * - Rejects directories, negative sizes, incomplete/short reads, concurrent
 *   file growth during read, and I/O stream errors (ferror) with non-zero exit.
 * - Uses checked unsigned arithmetic and bounded growth (256 MiB output cap)
 *   on all buffer allocations; checks EVERY malloc/realloc/strdup/fwrite.
 *
 * Emits deterministic JSON ("moonbit-syntax-extract/1") with declarations,
 * spans, edit anchors, imports, attributes, derives, foreign linkages/exports,
 * and syntax error diagnostics.
 */

#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <tree_sitter/api.h>

extern const TSLanguage *tree_sitter_moonbit(void);
extern const TSLanguage *tree_sitter_moonbit_mbtp(void);

/* Tree-sitter takes uint32_t byte lengths; enforce a practical default cap
 * (64 MiB) and an absolute ceiling strictly below UINT32_MAX. */
#define MBT_DEFAULT_MAX_INPUT_BYTES ((size_t)(64u * 1024u * 1024u))
#define MBT_HARD_MAX_INPUT_BYTES    ((size_t)(UINT32_MAX - 1u))
#define MBT_MAX_OUTPUT_BYTES        ((size_t)(256u * 1024u * 1024u))

static void *xmalloc(size_t n) {
  if (n == 0) n = 1;
  void *p = malloc(n);
  if (!p) {
    fprintf(stderr, "error: out of memory allocating %zu bytes\n", n);
    exit(2);
  }
  return p;
}

static char *xstrdup(const char *s) {
  if (!s) return NULL;
  size_t len = strlen(s);
  if (len == SIZE_MAX) {
    fprintf(stderr, "error: string length overflow\n");
    exit(2);
  }
  char *out = (char *)xmalloc(len + 1);
  memcpy(out, s, len + 1);
  return out;
}

typedef struct {
  char *data;
  size_t len;
  size_t cap;
  size_t max_cap;
} StrBuf;

static void sb_init_cap(StrBuf *sb, size_t max_cap) {
  size_t init_cap = 4096;
  if (max_cap < 1) {
    fprintf(stderr, "error: invalid buffer cap\n");
    exit(2);
  }
  if (init_cap > max_cap) init_cap = max_cap;
  sb->cap = init_cap;
  sb->len = 0;
  sb->max_cap = max_cap;
  sb->data = (char *)xmalloc(sb->cap);
  sb->data[0] = '\0';
}

static void sb_init(StrBuf *sb) {
  sb_init_cap(sb, MBT_MAX_OUTPUT_BYTES);
}

static void sb_reserve(StrBuf *sb, size_t extra) {
  /* Checked overflow-free growth bounded by sb->max_cap */
  if (extra >= sb->max_cap || sb->len > sb->max_cap - 1 - extra) {
    fprintf(stderr, "error: buffer limit exceeded (max %zu bytes)\n", sb->max_cap - 1);
    free(sb->data);
    sb->data = NULL;
    exit(4);
  }
  size_t needed = sb->len + extra + 1;
  if (needed <= sb->cap) return;
  size_t new_cap = sb->cap;
  while (new_cap < needed) {
    if (new_cap > sb->max_cap / 2) {
      new_cap = sb->max_cap;
      break;
    }
    new_cap *= 2;
  }
  char *grown = (char *)realloc(sb->data, new_cap);
  if (!grown) {
    fprintf(stderr, "error: out of memory growing buffer to %zu bytes\n", new_cap);
    free(sb->data);
    sb->data = NULL;
    exit(2);
  }
  sb->data = grown;
  sb->cap = new_cap;
}

static void sb_append_n(StrBuf *sb, const char *s, size_t n) {
  sb_reserve(sb, n);
  if (n > 0) memcpy(sb->data + sb->len, s, n);
  sb->len += n;
  sb->data[sb->len] = '\0';
}

static void sb_append(StrBuf *sb, const char *s) {
  sb_append_n(sb, s, strlen(s));
}

static void sb_append_char(StrBuf *sb, char c) {
  sb_reserve(sb, 1);
  sb->data[sb->len++] = c;
  sb->data[sb->len] = '\0';
}

static void sb_append_u32(StrBuf *sb, uint32_t v) {
  char tmp[32];
  snprintf(tmp, sizeof(tmp), "%u", v);
  sb_append(sb, tmp);
}

static void sb_append_json_str_n(StrBuf *sb, const char *s, size_t n) {
  sb_append_char(sb, '"');
  for (size_t i = 0; i < n; i++) {
    unsigned char c = (unsigned char)s[i];
    switch (c) {
      case '"':  sb_append(sb, "\\\""); break;
      case '\\': sb_append(sb, "\\\\"); break;
      case '\b': sb_append(sb, "\\b"); break;
      case '\f': sb_append(sb, "\\f"); break;
      case '\n': sb_append(sb, "\\n"); break;
      case '\r': sb_append(sb, "\\r"); break;
      case '\t': sb_append(sb, "\\t"); break;
      default:
        if (c < 0x20) {
          char esc[8];
          snprintf(esc, sizeof(esc), "\\u%04x", (unsigned int)c);
          sb_append(sb, esc);
        } else {
          sb_append_char(sb, (char)c);
        }
        break;
    }
  }
  sb_append_char(sb, '"');
}

static void sb_append_json_str(StrBuf *sb, const char *s) {
  if (!s) {
    sb_append(sb, "null");
  } else {
    sb_append_json_str_n(sb, s, strlen(s));
  }
}

static void sb_append_span(StrBuf *sb, TSNode node) {
  TSPoint sp = ts_node_start_point(node);
  TSPoint ep = ts_node_end_point(node);
  sb_append(sb, "{\"start_byte\":");
  sb_append_u32(sb, ts_node_start_byte(node));
  sb_append(sb, ",\"end_byte\":");
  sb_append_u32(sb, ts_node_end_byte(node));
  sb_append(sb, ",\"start_row\":");
  sb_append_u32(sb, sp.row);
  sb_append(sb, ",\"start_col\":");
  sb_append_u32(sb, sp.column);
  sb_append(sb, ",\"end_row\":");
  sb_append_u32(sb, ep.row);
  sb_append(sb, ",\"end_col\":");
  sb_append_u32(sb, ep.column);
  sb_append_char(sb, '}');
}

static void sb_append_anchor(StrBuf *sb, uint32_t sbyte, uint32_t ebyte, uint32_t srow, uint32_t erow) {
  sb_append(sb, "{\"start_byte\":");
  sb_append_u32(sb, sbyte);
  sb_append(sb, ",\"end_byte\":");
  sb_append_u32(sb, ebyte);
  sb_append(sb, ",\"start_line\":");
  sb_append_u32(sb, srow + 1);
  sb_append(sb, ",\"end_line\":");
  sb_append_u32(sb, erow + 1);
  sb_append_char(sb, '}');
}

static char *slice_trimmed(const char *src, size_t src_len, uint32_t start, uint32_t end) {
  if ((size_t)start > src_len) start = (uint32_t)src_len;
  if ((size_t)end > src_len) end = (uint32_t)src_len;
  while (start < end && isspace((unsigned char)src[start])) start++;
  while (end > start && isspace((unsigned char)src[end - 1])) end--;
  size_t n = (end > start) ? (size_t)(end - start) : 0;
  char *out = (char *)xmalloc(n + 1);
  if (n > 0) memcpy(out, src + start, n);
  out[n] = '\0';
  return out;
}

static char *node_text(TSNode node, const char *src, size_t src_len) {
  if (ts_node_is_null(node)) return NULL;
  return slice_trimmed(src, src_len, ts_node_start_byte(node), ts_node_end_byte(node));
}

static char *unquote_string(const char *s) {
  if (!s) return NULL;
  size_t n = strlen(s);
  if (n >= 2 && s[0] == '"' && s[n - 1] == '"') {
    char *out = (char *)xmalloc(n - 1);
    memcpy(out, s + 1, n - 2);
    out[n - 2] = '\0';
    return out;
  }
  return xstrdup(s);
}

static TSNode find_child_by_type(TSNode parent, const char *type) {
  uint32_t count = ts_node_child_count(parent);
  for (uint32_t i = 0; i < count; i++) {
    TSNode c = ts_node_child(parent, i);
    if (strcmp(ts_node_type(c), type) == 0) return c;
  }
  TSNode empty = {0};
  return empty;
}

static bool has_token_child(TSNode parent, const char *tok) {
  uint32_t count = ts_node_child_count(parent);
  for (uint32_t i = 0; i < count; i++) {
    TSNode c = ts_node_child(parent, i);
    if (strcmp(ts_node_type(c), tok) == 0) return true;
  }
  return false;
}

static void collect_errors(TSNode node, StrBuf *sb, uint32_t *err_count) {
  const char *t = ts_node_type(node);
  bool is_err = ts_node_is_error(node) || ts_node_is_missing(node) || strcmp(t, "ERROR") == 0;
  if (is_err) {
    if (*err_count > 0) sb_append_char(sb, ',');
    (*err_count)++;
    TSPoint sp = ts_node_start_point(node);
    TSPoint ep = ts_node_end_point(node);
    sb_append(sb, "{\"kind\":");
    sb_append_json_str(sb, ts_node_is_missing(node) ? "MISSING" : "ERROR");
    sb_append(sb, ",\"start_byte\":");
    sb_append_u32(sb, ts_node_start_byte(node));
    sb_append(sb, ",\"end_byte\":");
    sb_append_u32(sb, ts_node_end_byte(node));
    sb_append(sb, ",\"start_row\":");
    sb_append_u32(sb, sp.row);
    sb_append(sb, ",\"start_col\":");
    sb_append_u32(sb, sp.column);
    sb_append(sb, ",\"end_row\":");
    sb_append_u32(sb, ep.row);
    sb_append(sb, ",\"end_col\":");
    sb_append_u32(sb, ep.column);
    sb_append_char(sb, '}');
    return;
  }
  uint32_t count = ts_node_child_count(node);
  for (uint32_t i = 0; i < count; i++) {
    TSNode c = ts_node_child(node, i);
    if (ts_node_has_error(c) || ts_node_is_missing(c)) {
      collect_errors(c, sb, err_count);
    }
  }
}

/* Extract attributes from an optional `attributes` child node */
static void append_attributes_json(TSNode decl, const char *src, size_t src_len, StrBuf *sb,
                                   StrBuf *derives_out, bool *has_derive_out,
                                   bool *has_external_attr_out) {
  TSNode attrs = find_child_by_type(decl, "attributes");
  sb_append_char(sb, '[');
  bool first = true;
  if (!ts_node_is_null(attrs)) {
    uint32_t n = ts_node_named_child_count(attrs);
    for (uint32_t i = 0; i < n; i++) {
      TSNode attr = ts_node_named_child(attrs, i);
      if (strcmp(ts_node_type(attr), "attribute") != 0) continue;
      char *txt = node_text(attr, src, src_len);
      if (!txt) continue;
      if (!first) sb_append_char(sb, ',');
      first = false;
      sb_append_json_str(sb, txt);
      if (strncmp(txt, "#external", 9) == 0 || strstr(txt, "#external(") != NULL) {
        *has_external_attr_out = true;
      }
      if (strncmp(txt, "#derive(", 8) == 0) {
        const char *p = txt + 8;
        const char *end = strrchr(p, ')');
        if (end && end > p) {
          const char *cur = p;
          while (cur < end) {
            while (cur < end && (isspace((unsigned char)*cur) || *cur == ',')) cur++;
            const char *tok_start = cur;
            int depth = 0;
            while (cur < end && !(depth == 0 && *cur == ',')) {
              if (*cur == '(' || *cur == '[') depth++;
              else if (*cur == ')' || *cur == ']') depth--;
              cur++;
            }
            const char *tok_end = cur;
            while (tok_end > tok_start && isspace((unsigned char)tok_end[-1])) tok_end--;
            if (tok_end > tok_start) {
              if (*has_derive_out) sb_append_char(derives_out, ',');
              *has_derive_out = true;
              sb_append_json_str_n(derives_out, tok_start, (size_t)(tok_end - tok_start));
            }
          }
        }
      }
      free(txt);
    }
  }
  sb_append_char(sb, ']');
}

/* Extract derive(...) directive items */
static void append_derive_directive_items(TSNode decl, const char *src, size_t src_len,
                                          StrBuf *derives_out, bool *has_derive_out) {
  TSNode dd = find_child_by_type(decl, "derive_directive");
  if (ts_node_is_null(dd)) return;
  uint32_t n = ts_node_named_child_count(dd);
  for (uint32_t i = 0; i < n; i++) {
    TSNode item = ts_node_named_child(dd, i);
    if (strcmp(ts_node_type(item), "derive_item") == 0) {
      char *txt = node_text(item, src, src_len);
      if (txt) {
        if (*has_derive_out) sb_append_char(derives_out, ',');
        *has_derive_out = true;
        sb_append_json_str(derives_out, txt);
        free(txt);
      }
    }
  }
}

/* Extract moon.pkg link exports recursively from package_map_entry */
static void collect_pkg_exports(TSNode node, const char *src, size_t src_len, const char *target_ctx,
                                StrBuf *exports_sb, uint32_t *export_count) {
  const char *t = ts_node_type(node);
  if (strcmp(t, "package_map_entry") == 0 || strcmp(t, "package_argument") == 0) {
    TSNode key = ts_node_child_by_field_name(node, "key", 3);
    if (ts_node_is_null(key)) key = ts_node_child_by_field_name(node, "name", 4);
    TSNode val = ts_node_child_by_field_name(node, "value", 5);
    if (ts_node_is_null(key) && ts_node_named_child_count(node) >= 2) {
      key = ts_node_named_child(node, 0);
      val = ts_node_named_child(node, 1);
    }
    char *ktxt = node_text(key, src, src_len);
    char *kunq = unquote_string(ktxt);
    if (kunq && strcmp(kunq, "exports") == 0 && !ts_node_is_null(val)) {
      uint32_t n = ts_node_named_child_count(val);
      TSNode arr = val;
      if (n == 1 && strcmp(ts_node_type(ts_node_named_child(val, 0)), "package_array_expression") == 0) {
        arr = ts_node_named_child(val, 0);
      }
      uint32_t an = ts_node_named_child_count(arr);
      for (uint32_t i = 0; i < an; i++) {
        TSNode elem = ts_node_named_child(arr, i);
        char *etxt = node_text(elem, src, src_len);
        char *eunq = unquote_string(etxt);
        if (eunq && eunq[0] != '\0') {
          if (*export_count > 0) sb_append_char(exports_sb, ',');
          (*export_count)++;
          sb_append(exports_sb, "{\"kind\":\"pkg_link_export\",\"name\":");
          sb_append_json_str(exports_sb, eunq);
          sb_append(exports_sb, ",\"target\":");
          sb_append_json_str(exports_sb, target_ctx ? target_ctx : "default");
          sb_append(exports_sb, ",\"symbol\":");
          sb_append_json_str(exports_sb, eunq);
          sb_append(exports_sb, ",\"span\":");
          sb_append_span(exports_sb, elem);
          sb_append_char(exports_sb, '}');
        }
        free(etxt);
        free(eunq);
      }
      free(ktxt);
      free(kunq);
      return;
    }
    const char *next_target = target_ctx;
    if (kunq && (strcmp(kunq, "js") == 0 || strcmp(kunq, "wasm") == 0 ||
                 strcmp(kunq, "wasm-gc") == 0 || strcmp(kunq, "native") == 0 ||
                 strcmp(kunq, "c") == 0)) {
      next_target = kunq;
    }
    if (!ts_node_is_null(val)) {
      collect_pkg_exports(val, src, src_len, next_target, exports_sb, export_count);
    }
    free(ktxt);
    free(kunq);
    return;
  }
  uint32_t n = ts_node_named_child_count(node);
  for (uint32_t i = 0; i < n; i++) {
    collect_pkg_exports(ts_node_named_child(node, i), src, src_len, target_ctx, exports_sb, export_count);
  }
}

static void emit_declaration(TSNode node, const char *src, size_t src_len, bool is_mbtp,
                             StrBuf *decls_sb, uint32_t *decl_count,
                             StrBuf *exports_sb, uint32_t *export_count) {
  const char *nt = ts_node_type(node);
  const char *kind = NULL;

  if (is_mbtp) {
    if (strcmp(nt, "predicate_definition") == 0) kind = "predicate";
    else if (strcmp(nt, "logic_function_definition") == 0) kind = "logic_fn";
    else if (strcmp(nt, "lemma_definition") == 0) kind = "lemma";
    else return;
  } else {
    if (strcmp(nt, "function_definition") == 0) kind = "fn";
    else if (strcmp(nt, "struct_definition") == 0) kind = "struct";
    else if (strcmp(nt, "tuple_struct_definition") == 0) kind = "tuple_struct";
    else if (strcmp(nt, "enum_definition") == 0) kind = "enum";
    else if (strcmp(nt, "extenum_definition") == 0) kind = "extenum";
    else if (strcmp(nt, "extenum_extension") == 0) kind = "extenum_extension";
    else if (strcmp(nt, "type_definition") == 0) kind = "type";
    else if (strcmp(nt, "error_type_definition") == 0) kind = "error_type";
    else if (strcmp(nt, "type_alias_definition") == 0) kind = "type_alias";
    else if (strcmp(nt, "trait_definition") == 0) kind = "trait";
    else if (strcmp(nt, "trait_alias_definition") == 0) kind = "trait_alias";
    else if (strcmp(nt, "function_alias_definition") == 0) kind = "fn_alias";
    else if (strcmp(nt, "using_declaration") == 0) kind = "using";
    else if (strcmp(nt, "impl_definition") == 0) kind = "impl";
    else if (strcmp(nt, "impl_declaration") == 0) kind = "impl_decl";
    else if (strcmp(nt, "trait_method_extension") == 0) kind = "trait_extension";
    else if (strcmp(nt, "const_definition") == 0) kind = "const";
    else if (strcmp(nt, "value_definition") == 0) kind = "val";
    else if (strcmp(nt, "test_definition") == 0) kind = "test";
    else return;
  }

  char *vis = NULL;
  TSNode vis_node = find_child_by_type(node, "visibility");
  if (!ts_node_is_null(vis_node)) {
    vis = node_text(vis_node, src, src_len);
  } else if (has_token_child(node, "pub")) {
    vis = xstrdup("pub");
  } else {
    vis = xstrdup("implicit");
  }

  bool is_async = has_token_child(node, "async");
  TSNode ext_link = find_child_by_type(node, "external_linkage");
  TSNode ext_src = find_child_by_type(node, "external_source");
  bool is_extern = !ts_node_is_null(ext_link) || has_token_child(node, "extern");
  char *extern_linkage = node_text(ext_link, src, src_len);
  char *extern_source = node_text(ext_src, src, src_len);

  char *name = NULL;
  char *receiver = NULL;
  char *trait_name = NULL;
  char *target_type = NULL;
  TSNode name_node = {0};
  TSNode body_node = {0};

  if (is_mbtp) {
    TSNode r = ts_node_child_by_field_name(node, "receiver", 8);
    TSNode nm = ts_node_child_by_field_name(node, "name", 4);
    TSNode bd = ts_node_child_by_field_name(node, "body", 4);
    if (!ts_node_is_null(r)) receiver = node_text(r, src, src_len);
    if (!ts_node_is_null(nm)) {
      name_node = nm;
      name = node_text(nm, src, src_len);
    }
    if (!ts_node_is_null(bd)) body_node = bd;
    TSNode stub = ts_node_child_by_field_name(node, "stub", 4);
    if (!ts_node_is_null(stub)) {
      is_extern = true;
      extern_source = node_text(stub, src, src_len);
    }
  } else if (strcmp(kind, "fn") == 0) {
    TSNode fn_id = find_child_by_type(node, "function_identifier");
    if (!ts_node_is_null(fn_id)) {
      name_node = fn_id;
      TSNode tn = find_child_by_type(fn_id, "type_name");
      if (!ts_node_is_null(tn)) {
        kind = "method";
        receiver = node_text(tn, src, src_len);
        uint32_t nc = ts_node_named_child_count(fn_id);
        if (nc >= 2 && receiver) {
          TSNode mn = ts_node_named_child(fn_id, nc - 1);
          char *mtxt = node_text(mn, src, src_len);
          size_t rlen = strlen(receiver);
          size_t mlen = mtxt ? strlen(mtxt) : 0;
          if (rlen > SIZE_MAX - 3 || mlen > SIZE_MAX - 3 - rlen) {
            fprintf(stderr, "error: method name length overflow\n");
            free(mtxt);
            exit(2);
          }
          size_t flen = rlen + 2 + mlen + 1;
          name = (char *)xmalloc(flen);
          snprintf(name, flen, "%s::%s", receiver, mtxt ? mtxt : "");
          free(mtxt);
        } else {
          name = node_text(fn_id, src, src_len);
        }
      } else {
        name = node_text(fn_id, src, src_len);
      }
    }
    body_node = find_child_by_type(node, "block_expression");
  } else if (strcmp(kind, "impl") == 0 || strcmp(kind, "impl_decl") == 0) {
    TSNode tn = find_child_by_type(node, "type_name");
    if (!ts_node_is_null(tn)) {
      trait_name = node_text(tn, src, src_len);
      name_node = tn;
    }
    uint32_t cc = ts_node_child_count(node);
    for (uint32_t i = 0; i + 1 < cc; i++) {
      if (strcmp(ts_node_type(ts_node_child(node, i)), "for") == 0) {
        TSNode tt = ts_node_child(node, i + 1);
        target_type = node_text(tt, src, src_len);
        break;
      }
    }
    TSNode fn_id = find_child_by_type(node, "function_identifier");
    char *method_name = !ts_node_is_null(fn_id) ? node_text(fn_id, src, src_len) : NULL;
    StrBuf tmp;
    sb_init(&tmp);
    sb_append(&tmp, trait_name ? trait_name : "_");
    if (target_type) {
      sb_append(&tmp, " for ");
      sb_append(&tmp, target_type);
    }
    if (method_name) {
      sb_append(&tmp, "::");
      sb_append(&tmp, method_name);
    }
    name = tmp.data;
    free(method_name);
    body_node = find_child_by_type(node, "block_expression");
  } else if (strcmp(kind, "test") == 0) {
    TSNode sl = find_child_by_type(node, "string_literal");
    if (!ts_node_is_null(sl)) {
      name_node = sl;
      char *raw = node_text(sl, src, src_len);
      name = unquote_string(raw);
      free(raw);
    } else {
      name = xstrdup("<anonymous_test>");
    }
    body_node = find_child_by_type(node, "block_expression");
  } else if (strcmp(kind, "const") == 0) {
    TSNode id = find_child_by_type(node, "uppercase_identifier");
    if (!ts_node_is_null(id)) {
      name_node = id;
      name = node_text(id, src, src_len);
    }
    uint32_t cc = ts_node_child_count(node);
    for (uint32_t i = 0; i + 1 < cc; i++) {
      if (strcmp(ts_node_type(ts_node_child(node, i)), "=") == 0) {
        body_node = ts_node_child(node, i + 1);
        break;
      }
    }
  } else if (strcmp(kind, "val") == 0) {
    TSNode id = find_child_by_type(node, "lowercase_identifier");
    if (!ts_node_is_null(id)) {
      name_node = id;
      name = node_text(id, src, src_len);
    }
    uint32_t cc = ts_node_child_count(node);
    for (uint32_t i = 0; i + 1 < cc; i++) {
      if (strcmp(ts_node_type(ts_node_child(node, i)), "=") == 0) {
        body_node = ts_node_child(node, i + 1);
        break;
      }
    }
  } else if (strcmp(kind, "trait_extension") == 0) {
    TSNode ty = ts_node_child_by_field_name(node, "type", 4);
    TSNode tr = ts_node_child_by_field_name(node, "trait", 5);
    target_type = node_text(ty, src, src_len);
    trait_name = node_text(tr, src, src_len);
    name_node = ty;
    StrBuf tmp;
    sb_init(&tmp);
    sb_append(&tmp, target_type ? target_type : "_");
    sb_append(&tmp, " with ");
    sb_append(&tmp, trait_name ? trait_name : "_");
    name = tmp.data;
  } else {
    TSNode id = find_child_by_type(node, "identifier");
    if (!ts_node_is_null(id)) {
      name_node = id;
      name = node_text(id, src, src_len);
    } else {
      uint32_t nc = ts_node_named_child_count(node);
      for (uint32_t i = 0; i < nc; i++) {
        TSNode c = ts_node_named_child(node, i);
        const char *ct = ts_node_type(c);
        if (strcmp(ct, "attributes") != 0 && strcmp(ct, "visibility") != 0) {
          name_node = c;
          name = node_text(c, src, src_len);
          break;
        }
      }
    }
  }

  StrBuf attrs_sb, derives_sb;
  sb_init(&attrs_sb);
  sb_init(&derives_sb);
  bool has_derive = false;
  bool has_external_attr = false;
  append_attributes_json(node, src, src_len, &attrs_sb, &derives_sb, &has_derive, &has_external_attr);
  append_derive_directive_items(node, src, src_len, &derives_sb, &has_derive);

  uint32_t decl_sbyte = ts_node_start_byte(node);
  uint32_t decl_ebyte = ts_node_end_byte(node);
  TSPoint decl_sp = ts_node_start_point(node);
  TSPoint decl_ep = ts_node_end_point(node);

  bool has_body = !ts_node_is_null(body_node);
  uint32_t sig_sbyte = decl_sbyte;
  uint32_t sig_ebyte = has_body ? ts_node_start_byte(body_node) : decl_ebyte;
  TSPoint sig_ep = has_body ? ts_node_start_point(body_node) : decl_ep;

  char *sig_text = slice_trimmed(src, src_len, sig_sbyte, sig_ebyte);
  char *body_text = has_body ? node_text(body_node, src, src_len) : NULL;

  /* Record foreign exports/linkages */
  if (is_extern || has_external_attr) {
    if (*export_count > 0) sb_append_char(exports_sb, ',');
    (*export_count)++;
    sb_append(exports_sb, "{\"kind\":");
    sb_append_json_str(exports_sb, is_extern ? "extern_fn" : "external_attr");
    sb_append(exports_sb, ",\"name\":");
    sb_append_json_str(exports_sb, name ? name : "");
    sb_append(exports_sb, ",\"target\":");
    sb_append_json_str(exports_sb, extern_linkage ? extern_linkage : "external");
    sb_append(exports_sb, ",\"symbol\":");
    char *sym_unq = unquote_string(extern_source ? extern_source : (name ? name : ""));
    sb_append_json_str(exports_sb, sym_unq ? sym_unq : "");
    free(sym_unq);
    sb_append(exports_sb, ",\"span\":");
    sb_append_span(exports_sb, node);
    sb_append_char(exports_sb, '}');
  }

  if (*decl_count > 0) sb_append_char(decls_sb, ',');
  (*decl_count)++;

  sb_append(decls_sb, "{\"kind\":");
  sb_append_json_str(decls_sb, kind);
  sb_append(decls_sb, ",\"name\":");
  sb_append_json_str(decls_sb, name ? name : "");
  sb_append(decls_sb, ",\"receiver\":");
  sb_append_json_str(decls_sb, receiver);
  sb_append(decls_sb, ",\"trait_name\":");
  sb_append_json_str(decls_sb, trait_name);
  sb_append(decls_sb, ",\"target_type\":");
  sb_append_json_str(decls_sb, target_type);
  sb_append(decls_sb, ",\"visibility\":");
  sb_append_json_str(decls_sb, vis);
  sb_append(decls_sb, ",\"is_async\":");
  sb_append(decls_sb, is_async ? "true" : "false");
  sb_append(decls_sb, ",\"is_extern\":");
  sb_append(decls_sb, (is_extern || has_external_attr) ? "true" : "false");
  sb_append(decls_sb, ",\"extern_linkage\":");
  sb_append_json_str(decls_sb, extern_linkage);
  sb_append(decls_sb, ",\"extern_source\":");
  sb_append_json_str(decls_sb, extern_source);
  sb_append(decls_sb, ",\"attributes\":");
  sb_append(decls_sb, attrs_sb.data);
  sb_append(decls_sb, ",\"derives\":[");
  sb_append(decls_sb, derives_sb.data);
  sb_append(decls_sb, "],\"has_body\":");
  sb_append(decls_sb, has_body ? "true" : "false");
  sb_append(decls_sb, ",\"span\":");
  sb_append_span(decls_sb, node);
  sb_append(decls_sb, ",\"name_span\":");
  if (!ts_node_is_null(name_node)) sb_append_span(decls_sb, name_node);
  else sb_append(decls_sb, "null");
  sb_append(decls_sb, ",\"signature_span\":{\"start_byte\":");
  sb_append_u32(decls_sb, sig_sbyte);
  sb_append(decls_sb, ",\"end_byte\":");
  sb_append_u32(decls_sb, sig_ebyte);
  sb_append(decls_sb, ",\"start_row\":");
  sb_append_u32(decls_sb, decl_sp.row);
  sb_append(decls_sb, ",\"start_col\":");
  sb_append_u32(decls_sb, decl_sp.column);
  sb_append(decls_sb, ",\"end_row\":");
  sb_append_u32(decls_sb, sig_ep.row);
  sb_append(decls_sb, ",\"end_col\":");
  sb_append_u32(decls_sb, sig_ep.column);
  sb_append(decls_sb, "},\"body_span\":");
  if (has_body) sb_append_span(decls_sb, body_node);
  else sb_append(decls_sb, "null");
  sb_append(decls_sb, ",\"signature_text\":");
  sb_append_json_str(decls_sb, sig_text);
  sb_append(decls_sb, ",\"body_text\":");
  sb_append_json_str(decls_sb, body_text);
  sb_append(decls_sb, ",\"anchors\":{\"decl\":");
  sb_append_anchor(decls_sb, decl_sbyte, decl_ebyte, decl_sp.row, decl_ep.row);
  sb_append(decls_sb, ",\"name\":");
  if (!ts_node_is_null(name_node)) {
    TSPoint nsp = ts_node_start_point(name_node);
    TSPoint nep = ts_node_end_point(name_node);
    sb_append_anchor(decls_sb, ts_node_start_byte(name_node), ts_node_end_byte(name_node), nsp.row, nep.row);
  } else {
    sb_append(decls_sb, "null");
  }
  sb_append(decls_sb, ",\"signature\":");
  sb_append_anchor(decls_sb, sig_sbyte, sig_ebyte, decl_sp.row, sig_ep.row);
  sb_append(decls_sb, ",\"body\":");
  if (has_body) {
    TSPoint bsp = ts_node_start_point(body_node);
    TSPoint bep = ts_node_end_point(body_node);
    sb_append_anchor(decls_sb, ts_node_start_byte(body_node), ts_node_end_byte(body_node), bsp.row, bep.row);
  } else {
    sb_append(decls_sb, "null");
  }
  sb_append(decls_sb, "}}");

  free(vis);
  free(extern_linkage);
  free(extern_source);
  free(name);
  free(receiver);
  free(trait_name);
  free(target_type);
  free(sig_text);
  free(body_text);
  free(attrs_sb.data);
  free(derives_sb.data);
}

/* Stream reader enforcing max_bytes (strictly < UINT32_MAX) and ferror checks */
static char *read_stream_bounded(FILE *f, const char *label, size_t max_bytes, size_t *out_len) {
  StrBuf sb;
  sb_init_cap(&sb, max_bytes + 1);
  char chunk[4096];
  size_t n;
  while ((n = fread(chunk, 1, sizeof(chunk), f)) > 0) {
    if (n > max_bytes - sb.len) {
      fprintf(stderr, "error: input '%s' exceeds maximum supported size (%zu bytes)\n",
              label, max_bytes);
      free(sb.data);
      exit(4);
    }
    sb_append_n(&sb, chunk, n);
  }
  if (ferror(f)) {
    fprintf(stderr, "error: I/O read failure on '%s'\n", label);
    free(sb.data);
    exit(1);
  }
  *out_len = sb.len;
  return sb.data;
}

static char *read_all_file(const char *path, size_t max_bytes, size_t *out_len) {
  FILE *f = fopen(path, "rb");
  if (!f) {
    fprintf(stderr, "error: cannot open file '%s': %s\n", path, strerror(errno));
    exit(1);
  }
  struct stat st;
  if (fstat(fileno(f), &st) != 0) {
    fprintf(stderr, "error: cannot stat file '%s': %s\n", path, strerror(errno));
    fclose(f);
    exit(1);
  }
  if (S_ISDIR(st.st_mode)) {
    fprintf(stderr, "error: path '%s' is a directory\n", path);
    fclose(f);
    exit(1);
  }
  if (!S_ISREG(st.st_mode)) {
    char *data = read_stream_bounded(f, path, max_bytes, out_len);
    fclose(f);
    return data;
  }
  if (st.st_size < 0) {
    fprintf(stderr, "error: invalid negative size for '%s'\n", path);
    fclose(f);
    exit(1);
  }
  uintmax_t file_sz = (uintmax_t)st.st_size;
  if (file_sz > (uintmax_t)max_bytes || file_sz > (uintmax_t)MBT_HARD_MAX_INPUT_BYTES) {
    fprintf(stderr,
            "error: file '%s' size (%ju bytes) exceeds maximum supported size (%zu bytes)\n",
            path, file_sz, max_bytes);
    fclose(f);
    exit(4);
  }
  size_t expected = (size_t)file_sz;
  char *buf = (char *)xmalloc(expected + 1);
  size_t total = 0;
  while (total < expected) {
    size_t rd = fread(buf + total, 1, expected - total, f);
    if (rd == 0) {
      if (ferror(f)) {
        fprintf(stderr, "error: I/O error reading '%s' at byte %zu\n", path, total);
      } else {
        fprintf(stderr, "error: incomplete read on '%s' (expected %zu bytes, got %zu)\n",
                path, expected, total);
      }
      free(buf);
      fclose(f);
      exit(1);
    }
    total += rd;
  }
  /* Reject concurrent growth beyond measured size so we never silently parse a prefix */
  int extra_byte = fgetc(f);
  if (ferror(f)) {
    fprintf(stderr, "error: I/O error verifying EOF on '%s'\n", path);
    free(buf);
    fclose(f);
    exit(1);
  }
  if (extra_byte != EOF) {
    fprintf(stderr, "error: file '%s' grew during read beyond %zu bytes\n", path, expected);
    free(buf);
    fclose(f);
    exit(1);
  }
  fclose(f);
  buf[total] = '\0';
  *out_len = total;
  return buf;
}

static bool parse_max_bytes_arg(const char *arg, size_t *out) {
  if (!arg || arg[0] == '\0' || arg[0] == '-') return false;
  errno = 0;
  char *end = NULL;
  unsigned long long v = strtoull(arg, &end, 10);
  if (errno != 0 || !end || *end != '\0') return false;
  if (v == 0 || v > (unsigned long long)MBT_HARD_MAX_INPUT_BYTES) return false;
  *out = (size_t)v;
  return true;
}

static bool ends_with(const char *s, const char *suf) {
  size_t sl = strlen(s), sufl = strlen(suf);
  return sl >= sufl && strcmp(s + sl - sufl, suf) == 0;
}

static const char *detect_kind(const char *path, const char *forced) {
  if (forced && strcmp(forced, "auto") != 0) return forced;
  if (!path) return "mbt";
  if (ends_with(path, ".mbtp")) return "mbtp";
  if (ends_with(path, ".mbti")) return "mbti";
  if (ends_with(path, "moon.pkg") || ends_with(path, ".moon.pkg")) return "moon_pkg";
  return "mbt";
}

int main(int argc, char **argv) {
  if (argc < 2) {
    fprintf(stderr, "Usage:\n"
                    "  %s parse <file> [--kind auto|mbt|mbti|moon_pkg|mbtp] [--max-bytes N] [--sexp]\n"
                    "  %s parse-stdin [--kind mbt|mbti|moon_pkg|mbtp] [--path <name>] [--max-bytes N] [--sexp]\n",
                    argv[0], argv[0]);
    return 2;
  }

  bool use_stdin = false;
  const char *path = NULL;
  const char *forced_kind = "auto";
  bool include_sexp = false;
  size_t max_bytes = MBT_DEFAULT_MAX_INPUT_BYTES;

  if (strcmp(argv[1], "parse") == 0) {
    if (argc < 3) {
      fprintf(stderr, "error: missing file path\n");
      return 2;
    }
    path = argv[2];
    for (int i = 3; i < argc; i++) {
      if (strcmp(argv[i], "--kind") == 0 && i + 1 < argc) {
        forced_kind = argv[++i];
      } else if (strcmp(argv[i], "--max-bytes") == 0 && i + 1 < argc) {
        if (!parse_max_bytes_arg(argv[++i], &max_bytes)) {
          fprintf(stderr, "error: invalid --max-bytes value (must be 1..%zu)\n",
                  MBT_HARD_MAX_INPUT_BYTES);
          return 2;
        }
      } else if (strcmp(argv[i], "--sexp") == 0) {
        include_sexp = true;
      } else {
        fprintf(stderr, "error: unknown or incomplete option '%s'\n", argv[i]);
        return 2;
      }
    }
  } else if (strcmp(argv[1], "parse-stdin") == 0) {
    use_stdin = true;
    path = "<stdin>";
    for (int i = 2; i < argc; i++) {
      if (strcmp(argv[i], "--kind") == 0 && i + 1 < argc) {
        forced_kind = argv[++i];
      } else if (strcmp(argv[i], "--path") == 0 && i + 1 < argc) {
        path = argv[++i];
      } else if (strcmp(argv[i], "--max-bytes") == 0 && i + 1 < argc) {
        if (!parse_max_bytes_arg(argv[++i], &max_bytes)) {
          fprintf(stderr, "error: invalid --max-bytes value (must be 1..%zu)\n",
                  MBT_HARD_MAX_INPUT_BYTES);
          return 2;
        }
      } else if (strcmp(argv[i], "--sexp") == 0) {
        include_sexp = true;
      } else {
        fprintf(stderr, "error: unknown or incomplete option '%s'\n", argv[i]);
        return 2;
      }
    }
  } else {
    fprintf(stderr, "error: unknown subcommand '%s'\n", argv[1]);
    return 2;
  }

  size_t src_len = 0;
  char *src = use_stdin
      ? read_stream_bounded(stdin, path, max_bytes, &src_len)
      : read_all_file(path, max_bytes, &src_len);

  if (src_len > max_bytes || src_len > MBT_HARD_MAX_INPUT_BYTES) {
    fprintf(stderr, "error: source length %zu exceeds Tree-sitter 32-bit limit\n", src_len);
    free(src);
    return 4;
  }

  const char *file_kind = detect_kind(path, forced_kind);
  bool is_mbtp = (strcmp(file_kind, "mbtp") == 0);

  TSParser *parser = ts_parser_new();
  if (!parser) {
    fprintf(stderr, "error: failed to allocate tree-sitter parser\n");
    free(src);
    return 3;
  }
  const TSLanguage *lang = is_mbtp ? tree_sitter_moonbit_mbtp() : tree_sitter_moonbit();
  if (!ts_parser_set_language(parser, lang)) {
    fprintf(stderr, "error: failed to set tree-sitter language\n");
    ts_parser_delete(parser);
    free(src);
    return 3;
  }

  TSTree *tree = ts_parser_parse_string(parser, NULL, src, (uint32_t)src_len);
  if (!tree) {
    fprintf(stderr, "error: tree-sitter parse returned NULL\n");
    ts_parser_delete(parser);
    free(src);
    return 3;
  }

  TSNode root = ts_tree_root_node(tree);
  bool has_error = ts_node_has_error(root);

  StrBuf errors_sb, imports_sb, exports_sb, decls_sb, out_sb;
  sb_init(&errors_sb);
  sb_init(&imports_sb);
  sb_init(&exports_sb);
  sb_init(&decls_sb);
  sb_init(&out_sb);

  uint32_t err_count = 0, import_count = 0, export_count = 0, decl_count = 0;
  if (has_error) {
    collect_errors(root, &errors_sb, &err_count);
  }

  char *package_name = NULL;

  uint32_t nc = ts_node_named_child_count(root);
  for (uint32_t i = 0; i < nc; i++) {
    TSNode item = ts_node_named_child(root, i);
    const char *it = ts_node_type(item);

    if (!is_mbtp && strcmp(it, "package_declaration") == 0) {
      TSNode sl = find_child_by_type(item, "string_literal");
      if (!ts_node_is_null(sl)) {
        char *raw = node_text(sl, src, src_len);
        free(package_name);
        package_name = unquote_string(raw);
        free(raw);
      }
    } else if (!is_mbtp && strcmp(it, "import_declaration") == 0) {
      char *for_kind = NULL;
      TSNode fk = find_child_by_type(item, "package_import_kind");
      if (ts_node_is_null(fk)) {
        TSNode fc = find_child_by_type(item, "package_import_for_clause");
        if (!ts_node_is_null(fc)) fk = find_child_by_type(fc, "package_import_kind");
      }
      if (!ts_node_is_null(fk)) {
        char *raw = node_text(fk, src, src_len);
        for_kind = unquote_string(raw);
        free(raw);
      } else {
        for_kind = xstrdup("main");
      }

      uint32_t ic = ts_node_named_child_count(item);
      for (uint32_t j = 0; j < ic; j++) {
        TSNode child = ts_node_named_child(item, j);
        if (strcmp(ts_node_type(child), "import_item") != 0) continue;
        TSNode sl = find_child_by_type(child, "string_literal");
        TSNode alias = find_child_by_type(child, "package_identifier");
        char *pkg_raw = node_text(sl, src, src_len);
        char *pkg_unq = unquote_string(pkg_raw);
        char *alias_txt = node_text(alias, src, src_len);

        if (import_count > 0) sb_append_char(&imports_sb, ',');
        import_count++;
        sb_append(&imports_sb, "{\"package\":");
        sb_append_json_str(&imports_sb, pkg_unq ? pkg_unq : "");
        sb_append(&imports_sb, ",\"alias\":");
        sb_append_json_str(&imports_sb, alias_txt);
        sb_append(&imports_sb, ",\"for_kind\":");
        sb_append_json_str(&imports_sb, for_kind);
        sb_append(&imports_sb, ",\"span\":");
        sb_append_span(&imports_sb, child);
        sb_append_char(&imports_sb, '}');

        free(pkg_raw);
        free(pkg_unq);
        free(alias_txt);
      }
      free(for_kind);
    } else if (!is_mbtp && strcmp(it, "package_statement") == 0) {
      collect_pkg_exports(item, src, src_len, NULL, &exports_sb, &export_count);
    } else if (is_mbtp && strcmp(it, "mbtp_declaration") == 0) {
      if (ts_node_named_child_count(item) > 0) {
        emit_declaration(ts_node_named_child(item, 0), src, src_len, true,
                         &decls_sb, &decl_count, &exports_sb, &export_count);
      }
    } else {
      emit_declaration(item, src, src_len, is_mbtp, &decls_sb, &decl_count, &exports_sb, &export_count);
    }
  }

  sb_append(&out_sb, "{\"schema\":\"moonbit-syntax-extract/1\",\"grammar\":");
  sb_append_json_str(&out_sb, is_mbtp ? "tree-sitter-moonbit-mbtp" : "tree-sitter-moonbit");
  sb_append(&out_sb, ",\"file_kind\":");
  sb_append_json_str(&out_sb, file_kind);
  sb_append(&out_sb, ",\"path\":");
  sb_append_json_str(&out_sb, path);
  sb_append(&out_sb, ",\"has_error\":");
  sb_append(&out_sb, has_error ? "true" : "false");
  sb_append(&out_sb, ",\"error_count\":");
  sb_append_u32(&out_sb, err_count);
  sb_append(&out_sb, ",\"errors\":[");
  sb_append(&out_sb, errors_sb.data);
  sb_append(&out_sb, "],\"package_name\":");
  sb_append_json_str(&out_sb, package_name);
  sb_append(&out_sb, ",\"imports\":[");
  sb_append(&out_sb, imports_sb.data);
  sb_append(&out_sb, "],\"foreign_exports\":[");
  sb_append(&out_sb, exports_sb.data);
  sb_append(&out_sb, "],\"declarations\":[");
  sb_append(&out_sb, decls_sb.data);
  sb_append_char(&out_sb, ']');

  if (include_sexp) {
    char *sexp = ts_node_string(root);
    sb_append(&out_sb, ",\"sexp\":");
    sb_append_json_str(&out_sb, sexp);
    free(sexp);
  }
  sb_append(&out_sb, "}\n");

  int exit_code = 0;
  if (fwrite(out_sb.data, 1, out_sb.len, stdout) != out_sb.len || fflush(stdout) != 0 || ferror(stdout)) {
    fprintf(stderr, "error: failed to write complete output to stdout\n");
    exit_code = 1;
  }

  free(package_name);
  free(errors_sb.data);
  free(imports_sb.data);
  free(exports_sb.data);
  free(decls_sb.data);
  free(out_sb.data);
  ts_tree_delete(tree);
  ts_parser_delete(parser);
  free(src);
  return exit_code;
}
