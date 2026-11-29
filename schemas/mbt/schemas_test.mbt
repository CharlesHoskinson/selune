///| Comprehensive cross-target unit tests for `hoskinson/agentic_schemas`:
/// regex engine, YAML 1.2 parser & serializer, Draft 2020-12 JSON Schema
/// validator, structural meta-schema checker, OGS 1.1.0 generator, and OGS rules.

///|
fn mk_obj(entries : Array[(String, Json)]) -> Json {
  let m : Map[String, Json] = Map([])
  for e in entries {
    m[e.0] = e.1
  }
  Json::object(m)
}

///|
fn mk_int(n : Int) -> Json {
  Json::number(n.to_double(), repr=n.to_string())
}

///|
fn rep_ch(ch : Char, n : Int) -> String {
  let buf = StringBuilder()
  for _i = 0; _i < n; _i = _i + 1 {
    buf.write_char(ch)
  }
  buf.to_string()
}

// ============================================================================
// 1. Regex Engine Tests
// ============================================================================

///|
test "regex anchors, dot, classes, negation, and trailing hyphen" {
  assert_eq(@agentic_schemas.regex_is_match("^hello$", "hello"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^hello$", "hello!"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^hello$", "say hello"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("hello", "say hello!"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a.c$", "abc"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a.c$", "a\nc"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^[a-z]+$", "moonbit"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^[a-z]+$", "MoonBit"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^[^0-9]+$", "abc-xyz"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^[^0-9]+$", "abc5"), Ok(false))
  // Trailing literal '-' inside character class
  assert_eq(@agentic_schemas.regex_is_match("^[A-Za-z0-9_.:@$-]+$", "foo-bar@v1$"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^[A-Za-z0-9_.:/@-]+$", "tests/auth-1:ok"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^[A-Za-z0-9_.:/@-]+$", "bad space"), Ok(false))
}

///|
test "regex escapes, groups, alternation, and quantifiers" {
  assert_eq(@agentic_schemas.regex_is_match("^\\d{4}-\\d{2}-\\d{2}$", "2026-11-29"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^\\d{4}-\\d{2}-\\d{2}$", "2026-1-29"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^\\w+\\s+\\w+$", "foo_1   bar_2"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^\\D+$", "abc"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^\\D+$", "ab3"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^\\W+$", "---"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^\\S+$", "nospace"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^\\S+$", "a b"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^a\\.b\\+c\\(d\\)$", "a.b+c(d)"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a\\.b$", "axb"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^(tc:|if:|man:)?sha256:[0-9a-f]{4}$", "sha256:abcd"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^(tc:|if:|man:)?sha256:[0-9a-f]{4}$", "tc:sha256:0123"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^(tc:|if:|man:)?sha256:[0-9a-f]{4}$", "bad:sha256:0123"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^(?:foo|bar)+$", "foobarfoo"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a{2,}$", "a"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^a{2,}$", "aaaa"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a{2,4}$", "aaa"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a{2,4}$", "aaaaa"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^a*b?$", ""), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a*b?$", "aaab"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a*b?$", "aaabb"), Ok(false))
}

///|
test "regex matches all authoritative MoonBit schema patterns" {
  let h64 = rep_ch('a', 64)
  let h63 = rep_ch('a', 63)
  assert_eq(@agentic_schemas.regex_is_match("^rev:[0-9a-f]{7,64}$", "rev:" + rep_ch('1', 40)), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^rev:[0-9a-f]{7,64}$", "rev:123456"), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^tc:sha256:[0-9a-f]{64}$", "tc:sha256:" + h64), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^tc:sha256:[0-9a-f]{64}$", "tc:sha256:" + h63), Ok(false))
  assert_eq(
    @agentic_schemas.regex_is_match(
      "^def:[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+/[A-Za-z0-9_.:@$-]+$",
      "def:ledgerflow/auth/fn/verify",
    ),
    Ok(true),
  )
  assert_eq(
    @agentic_schemas.regex_is_match(
      "^def:[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+/[A-Za-z0-9_.:@$-]+$",
      "def:onlyone/part",
    ),
    Ok(false),
  )
  assert_eq(@agentic_schemas.regex_is_match("^(spec:)?sha256:[0-9a-f]{64}$", "spec:sha256:" + h64), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^(spec:)?sha256:[0-9a-f]{64}$", "sha256:" + h64), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^cand:[A-Za-z0-9_.:-]+$", "cand:0001"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^ffi:[A-Za-z0-9_.:/@-]+$", "ffi:mbcrypto_hmac_sha256"), Ok(true))
}

///|
test "regex rejects malformed patterns" {
  assert_true(@agentic_schemas.compile_regex("[abc") is Err(_))
  assert_true(@agentic_schemas.compile_regex("(abc") is Err(_))
  assert_true(@agentic_schemas.compile_regex("abc)") is Err(_))
  assert_true(@agentic_schemas.compile_regex("*abc") is Err(_))
  assert_true(@agentic_schemas.compile_regex("a{5,2}") is Err(_))
  assert_true(@agentic_schemas.compile_regex("abc\\") is Err(_))
}

///|
test "regex NFA handles nested quantifiers in linear time without backtracking blowup" {
  assert_eq(@agentic_schemas.regex_is_match("^(a+)+b$", rep_ch('a', 40)), Ok(false))
  assert_eq(@agentic_schemas.regex_is_match("^(a+)+b$", rep_ch('a', 40) + "b"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^(a*)*$", "aaaa"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a{0}b$", "b"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a{0,2}$", ""), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a{0,2}$", "aa"), Ok(true))
  assert_eq(@agentic_schemas.regex_is_match("^a{0,2}$", "aaa"), Ok(false))
}

// ============================================================================
// 2. YAML 1.2 Parser & Serializer Tests
// ============================================================================

///|
test "yaml parses comments, mappings, same-indent and indented sequences, and multiline plain scalars" {
  let doc =
    #|# Header comment
    #|schema: https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json # trailing comment
    #|version: 1.0.0
    #|description: First line of folded plain scalar
    #|  second line continues here
    #|  and third line ends it.
    #|nodes:
    #|  repository:
    #|    label: Repository
    #|    aliases:
    #|    - Repo
    #|    - Codebase
    #|    indented_list:
    #|      - alpha
    #|      - beta
    #|    pattern: ^rev:[0-9a-f]{7,64}$
    #|    must_exist: true
    #|    count: 13
    #|    ratio: 1.25
    #|    empty_val: null
    #|    tilde_null: ~
    #|    blank_null:
  let parsed = match @agentic_schemas.parse_yaml(doc) {
    Ok(v) => v
    Err(e) => fail("YAML parse failed: " + e)
  }
  match parsed {
    Object(root) => {
      assert_eq(
        root.get("schema"),
        Some(Json::string("https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json")),
      )
      // 1.0.0 must remain string, not float
      assert_eq(root.get("version"), Some(Json::string("1.0.0")))
      assert_eq(
        root.get("description"),
        Some(
          Json::string(
            "First line of folded plain scalar second line continues here and third line ends it.",
          ),
        ),
      )
      match root.get("nodes") {
        Some(Object(nodes)) =>
          match nodes.get("repository") {
            Some(Object(repo)) => {
              assert_eq(
                repo.get("aliases"),
                Some(Json::array([Json::string("Repo"), Json::string("Codebase")])),
              )
              assert_eq(
                repo.get("indented_list"),
                Some(Json::array([Json::string("alpha"), Json::string("beta")])),
              )
              assert_eq(
                repo.get("pattern"),
                Some(Json::string("^rev:[0-9a-f]{7,64}$")),
              )
              assert_eq(repo.get("must_exist"), Some(Json::boolean(true)))
              assert_true(@agentic_schemas.is_json_integer(repo.get("count").unwrap()))
              assert_false(@agentic_schemas.is_json_integer(repo.get("ratio").unwrap()))
              assert_eq(repo.get("empty_val"), Some(Json::null()))
              assert_eq(repo.get("tilde_null"), Some(Json::null()))
              assert_eq(repo.get("blank_null"), Some(Json::null()))
            }
            _ => fail("expected repository object")
          }
        _ => fail("expected nodes object")
      }
    }
    _ => fail("expected root object")
  }
}

///|
test "yaml parses quoted strings, block scalars, flow collections, and inline sequence maps" {
  let doc =
    #|---
    #|single: 'it''s fine # not a comment'
    #|double: "line1\nline2\t\"quoted\" \u0041"
    #|flow_list: [1, true, "three", [4, 5], []]
    #|flow_map: {a: 1, "b:c": false, empty: {}}
    #|literal: |-
    #|  alpha
    #|  beta
    #|folded: >-
    #|  hello
    #|  world
    #|items:
    #|  - name: first
    #|    tags:
    #|    - x
    #|    - y
    #|  - name: second
    #|    count: 0x10
    #|...
  let parsed = match @agentic_schemas.parse_yaml(doc) {
    Ok(v) => v
    Err(e) => fail("YAML parse failed: " + e)
  }
  match parsed {
    Object(m) => {
      assert_eq(m.get("single"), Some(Json::string("it's fine # not a comment")))
      assert_eq(m.get("double"), Some(Json::string("line1\nline2\t\"quoted\" A")))
      assert_eq(m.get("literal"), Some(Json::string("alpha\nbeta")))
      assert_eq(m.get("folded"), Some(Json::string("hello world")))
      match m.get("flow_list") {
        Some(Array(arr)) => {
          assert_eq(arr.length(), 5)
          assert_eq(arr[1], Json::boolean(true))
          assert_eq(arr[2], Json::string("three"))
          assert_eq(arr[4], Json::array([]))
        }
        _ => fail("expected flow_list array")
      }
      match m.get("flow_map") {
        Some(Object(fm)) => {
          assert_eq(fm.get("b:c"), Some(Json::boolean(false)))
          assert_eq(fm.get("empty"), Some(Json::object(Map([]))))
        }
        _ => fail("expected flow_map object")
      }
      match m.get("items") {
        Some(Array(items)) => {
          assert_eq(items.length(), 2)
          match items[1] {
            Object(it) =>
              assert_true(@agentic_schemas.json_equal(it.get("count").unwrap(), mk_int(16)))
            _ => fail("expected object item")
          }
        }
        _ => fail("expected items array")
      }
    }
    _ => fail("expected root object")
  }
}

///|
test "yaml serializer round-trips complex nested Json including edge-case strings" {
  let original = mk_obj([
    ("str_plain", Json::string("hello-world")),
    ("str_version", Json::string("1.0.0")),
    ("str_bool_like", Json::string("true")),
    ("str_num_like", Json::string("42")),
    ("str_null_like", Json::string("null")),
    ("str_colon_space", Json::string("a: b")),
    ("str_hash", Json::string("foo # bar")),
    ("str_multiline", Json::string("line1\nline2")),
    ("str_empty", Json::string("")),
    ("str_regex", Json::string("^rev:[0-9a-f]{7,64}$")),
    ("num_int", mk_int(13)),
    ("num_float", Json::number(3.5, repr="3.5")),
    ("bool_t", Json::boolean(true)),
    ("bool_f", Json::boolean(false)),
    ("nil", Json::null()),
    ("empty_arr", Json::array([])),
    ("empty_obj", Json::object(Map([]))),
    (
      "list_of_objs",
      Json::array([
        mk_obj([
          ("id", Json::string("k1")),
          ("tags", Json::array([Json::string("a"), Json::string("b")])),
        ]),
        mk_obj([("id", Json::string("k2")), ("nested", mk_obj([("x", mk_int(7))]))]),
      ]),
    ),
    ("key[bracket]", Json::string("safe")),
  ])
  let serialized = @agentic_schemas.json_to_yaml(original)
  let reparsed = match @agentic_schemas.parse_yaml(serialized) {
    Ok(v) => v
    Err(e) => fail("Round-trip YAML parse failed: " + e + "\n" + serialized)
  }
  assert_true(@agentic_schemas.json_equal(original, reparsed))
}

// ============================================================================
// 3. Draft 2020-12 JSON Schema Validator & Meta-Schema Tests
// ============================================================================

///|
test "validator distinguishes integer vs number and checks numeric bounds" {
  let int_schema = mk_obj([
    ("type", Json::string("integer")),
    ("minimum", mk_int(1)),
    ("maximum", mk_int(10)),
  ])
  assert_eq(@agentic_schemas.validate_schema(int_schema, mk_int(5)).length(), 0)
  assert_true(@agentic_schemas.validate_schema(int_schema, Json::number(5.5, repr="5.5")).length() > 0)
  assert_true(@agentic_schemas.validate_schema(int_schema, mk_int(0)).length() > 0)
  assert_true(@agentic_schemas.validate_schema(int_schema, mk_int(11)).length() > 0)
  assert_true(@agentic_schemas.validate_schema(int_schema, Json::boolean(true)).length() > 0)

  let num_or_null = mk_obj([
    ("type", Json::array([Json::string("number"), Json::string("null")])),
  ])
  assert_eq(@agentic_schemas.validate_schema(num_or_null, Json::number(1.5, repr="1.5")).length(), 0)
  assert_eq(@agentic_schemas.validate_schema(num_or_null, mk_int(2)).length(), 0)
  assert_eq(@agentic_schemas.validate_schema(num_or_null, Json::null()).length(), 0)
  assert_true(@agentic_schemas.validate_schema(num_or_null, Json::string("2")).length() > 0)
}

///|
test "validator supports $defs/$ref recursion, patternProperties, propertyNames, and additionalProperties" {
  let schema = mk_obj([
    ("type", Json::string("object")),
    ("required", Json::array([Json::string("name")])),
    (
      "properties",
      mk_obj([
        ("name", mk_obj([("type", Json::string("string")), ("minLength", mk_int(1)), ("maxLength", mk_int(16))])),
        ("child", mk_obj([("$ref", Json::string("#/$defs/Node"))])),
      ]),
    ),
    (
      "patternProperties",
      mk_obj([
        ("^x-", mk_obj([("type", Json::string("integer"))])),
      ]),
    ),
    ("additionalProperties", Json::boolean(false)),
    (
      "propertyNames",
      mk_obj([("pattern", Json::string("^[a-z][a-z0-9_-]*$"))]),
    ),
    (
      "$defs",
      mk_obj([
        (
          "Node",
          mk_obj([
            ("type", Json::string("object")),
            ("required", Json::array([Json::string("id")])),
            (
              "properties",
              mk_obj([
                ("id", mk_obj([("type", Json::string("string"))])),
                ("next", mk_obj([("$ref", Json::string("#/$defs/Node"))])),
              ]),
            ),
            ("additionalProperties", Json::boolean(false)),
          ]),
        ),
      ]),
    ),
  ])
  assert_eq(@agentic_schemas.check_schema(schema).length(), 0)

  let valid_doc = mk_obj([
    ("name", Json::string("root")),
    ("x-rank", mk_int(3)),
    (
      "child",
      mk_obj([
        ("id", Json::string("n1")),
        ("next", mk_obj([("id", Json::string("n2"))])),
      ]),
    ),
  ])
  assert_eq(@agentic_schemas.validate_schema(schema, valid_doc).length(), 0)

  // Violates patternProperties type
  let bad_pat = mk_obj([("name", Json::string("root")), ("x-rank", Json::string("three"))])
  assert_true(@agentic_schemas.validate_schema(schema, bad_pat).length() > 0)

  // Violates additionalProperties: false
  let bad_add = mk_obj([("name", Json::string("root")), ("unknown", mk_int(1))])
  assert_true(@agentic_schemas.validate_schema(schema, bad_add).length() > 0)

  // Violates recursive $ref inner required field
  let bad_rec = mk_obj([
    ("name", Json::string("root")),
    ("child", mk_obj([("id", Json::string("n1")), ("next", mk_obj([]))])),
  ])
  assert_true(@agentic_schemas.validate_schema(schema, bad_rec).length() > 0)
}

///|
test "validator supports arrays, uniqueItems, allOf, anyOf, oneOf, not, and if/then/else" {
  let schema = mk_obj([
    ("type", Json::string("object")),
    (
      "properties",
      mk_obj([
        (
          "tags",
          mk_obj([
            ("type", Json::string("array")),
            ("minItems", mk_int(1)),
            ("maxItems", mk_int(3)),
            ("uniqueItems", Json::boolean(true)),
            ("items", mk_obj([("type", Json::string("string"))])),
          ]),
        ),
        (
          "choice",
          mk_obj([
            (
              "oneOf",
              Json::array([
                mk_obj([("type", Json::string("string")), ("pattern", Json::string("^a"))]),
                mk_obj([("type", Json::string("string")), ("pattern", Json::string("b$"))]),
              ]),
            ),
          ]),
        ),
        (
          "kind",
          mk_obj([
            ("enum", Json::array([Json::string("timeout"), Json::string("passed")])),
            ("not", mk_obj([("const", Json::string("forbidden"))])),
          ]),
        ),
        ("cacheable", mk_obj([("type", Json::string("boolean"))])),
      ]),
    ),
    (
      "allOf",
      Json::array([
        mk_obj([
          (
            "if",
            mk_obj([
              ("properties", mk_obj([("kind", mk_obj([("const", Json::string("timeout"))]))])),
            ]),
          ),
          (
            "then",
            mk_obj([
              ("properties", mk_obj([("cacheable", mk_obj([("const", Json::boolean(false))]))])),
            ]),
          ),
          (
            "else",
            mk_obj([
              (
                "anyOf",
                Json::array([
                  mk_obj([("properties", mk_obj([("cacheable", mk_obj([("const", Json::boolean(true))]))]))]),
                  mk_obj([("properties", mk_obj([("cacheable", mk_obj([("const", Json::boolean(false))]))]))]),
                ]),
              ),
            ]),
          ),
        ]),
      ]),
    ),
  ])
  assert_eq(@agentic_schemas.check_schema(schema).length(), 0)

  let ok_doc = mk_obj([
    ("tags", Json::array([Json::string("x"), Json::string("y")])),
    ("choice", Json::string("ax")),
    ("kind", Json::string("timeout")),
    ("cacheable", Json::boolean(false)),
  ])
  assert_eq(@agentic_schemas.validate_schema(schema, ok_doc).length(), 0)

  // Duplicate items in uniqueItems
  let dup_tags = mk_obj([
    ("tags", Json::array([Json::string("x"), Json::string("x")])),
    ("choice", Json::string("ax")),
    ("kind", Json::string("passed")),
    ("cacheable", Json::boolean(true)),
  ])
  assert_true(@agentic_schemas.validate_schema(schema, dup_tags).length() > 0)

  // Matches BOTH branches of oneOf ("ab" starts with a and ends with b) -> must fail!
  let both_oneof = mk_obj([
    ("tags", Json::array([Json::string("x")])),
    ("choice", Json::string("ab")),
    ("kind", Json::string("passed")),
    ("cacheable", Json::boolean(true)),
  ])
  assert_true(@agentic_schemas.validate_schema(schema, both_oneof).length() > 0)

  // Violates if/then (timeout with cacheable=true)
  let bad_if_then = mk_obj([
    ("tags", Json::array([Json::string("x")])),
    ("choice", Json::string("ax")),
    ("kind", Json::string("timeout")),
    ("cacheable", Json::boolean(true)),
  ])
  assert_true(@agentic_schemas.validate_schema(schema, bad_if_then).length() > 0)
}

///|
test "check_schema rejects broken schemas" {
  let bad_type = mk_obj([("type", Json::string("not-a-type"))])
  assert_true(@agentic_schemas.check_schema(bad_type).length() > 0)

  let bad_regex = mk_obj([("type", Json::string("string")), ("pattern", Json::string("[unclosed"))])
  assert_true(@agentic_schemas.check_schema(bad_regex).length() > 0)

  let bad_ref = mk_obj([("$ref", Json::string("#/$defs/DoesNotExist"))])
  assert_true(@agentic_schemas.check_schema(bad_ref).length() > 0)

  let bad_min = mk_obj([("minItems", mk_int(-1))])
  assert_true(@agentic_schemas.check_schema(bad_min).length() > 0)
}

///|
test "validator evaluates Draft 2020-12 $ref siblings and additionalProperties schema" {
  let schema = mk_obj([
    (
      "$defs",
      mk_obj([
        ("BaseStr", mk_obj([("type", Json::string("string")), ("minLength", mk_int(2))])),
      ]),
    ),
    ("type", Json::string("object")),
    (
      "properties",
      mk_obj([
        (
          "code",
          mk_obj([
            ("$ref", Json::string("#/$defs/BaseStr")),
            ("maxLength", mk_int(4)),
          ]),
        ),
      ]),
    ),
    ("additionalProperties", mk_obj([("type", Json::string("integer")), ("minimum", mk_int(0))])),
  ])
  assert_eq(@agentic_schemas.check_schema(schema).length(), 0)
  assert_eq(
    @agentic_schemas.validate_schema(schema, mk_obj([("code", Json::string("abc")), ("extra", mk_int(5))])).length(),
    0,
  )
  // Violates sibling maxLength alongside $ref
  assert_true(
    @agentic_schemas.validate_schema(schema, mk_obj([("code", Json::string("abcdef"))])).length() > 0,
  )
  // Violates additionalProperties schema (negative integer)
  assert_true(
    @agentic_schemas.validate_schema(schema, mk_obj([("code", Json::string("ab")), ("extra", mk_int(-1))])).length() > 0,
  )
}

// ============================================================================
// 4. OGS Rules & Generator Tests
// ============================================================================

///|
test "validate_ogs_rules catches every semantic violation" {
  let bad_doc = mk_obj([
    ("schema", Json::string("https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json")),
    ("version", Json::string("1.0.0")),
    ("id", Json::string("test-model")),
    ("name", Json::string(rep_ch('x', 260))),
    (
      "nodes",
      mk_obj([
        (
          "a",
          mk_obj([
            ("label", Json::string("A")),
            ("aliases", Json::array([Json::string("dup"), Json::string("dup")])),
            (
              "properties",
              mk_obj([
                (
                  "p1",
                  mk_obj([
                    ("type", Json::string("STRING")),
                    ("pattern", Json::string("^a$")),
                    ("one_of", Json::array([Json::string("a")])),
                  ]),
                ),
              ]),
            ),
            (
              "constraints",
              mk_obj([
                (
                  "c1",
                  mk_obj([
                    ("type", Json::string("EXISTS")),
                    ("properties", Json::array([Json::string("p1"), Json::string("missing_p")])),
                  ]),
                ),
              ]),
            ),
            (
              "extensions",
              mk_obj([
                (
                  "indexes",
                  mk_obj([
                    (
                      "idx1",
                      mk_obj([
                        ("type", Json::string("RANGE")),
                        ("labels", Json::array([Json::string("A")])),
                        ("properties", Json::array([Json::string("missing_idx_prop")])),
                        ("options", mk_obj([("type", Json::string("POINT"))])),
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    ),
    (
      "relationships",
      mk_obj([
        (
          "r1",
          mk_obj([
            ("type", Json::string("PROVES")),
            (
              "from",
              mk_obj([
                ("node", Json::string("missing_node")),
                ("count", mk_int(1)),
                ("min_count", mk_int(2)),
                ("max_count", mk_int(1)),
              ]),
            ),
            ("to", mk_obj([("node", Json::string("a")), ("min_count", mk_int(-1))])),
          ]),
        ),
      ]),
    ),
    (
      "extensions",
      mk_obj([
        ("custom", mk_obj([("bad_null", Json::null())])),
      ]),
    ),
  ])
  let errs = @agentic_schemas.validate_ogs_rules(bad_doc)
  // Expect at least 10 distinct semantic violations caught
  assert_true(errs.length() >= 10)
}

///|
test "pascal_to_kebab and OGS generator reject PROVES" {
  assert_eq(@agentic_schemas.pascal_to_kebab("Repository"), "repository")
  assert_eq(@agentic_schemas.pascal_to_kebab("LogicalDefinition"), "logical-definition")
  assert_eq(@agentic_schemas.pascal_to_kebab("ProofObligation"), "proof-obligation")
  assert_eq(@agentic_schemas.pascal_to_kebab("ForeignSymbol"), "foreign-symbol")

  let bad_src = mk_obj([
    ("x-ontology-spec", mk_obj([])),
    (
      "$defs",
      mk_obj([
        (
          "EntityType",
          mk_obj([
            (
              "enum",
              Json::array([
                Json::string("Repository"),
                Json::string("Snapshot"),
                Json::string("LogicalDefinition"),
                Json::string("DefinitionVersion"),
                Json::string("Service"),
                Json::string("Specification"),
                Json::string("ProofObligation"),
                Json::string("Evidence"),
                Json::string("EditCandidate"),
                Json::string("ContextPack"),
                Json::string("ForeignSymbol"),
                Json::string("BuildArtifact"),
                Json::string("Document"),
              ]),
            ),
          ]),
        ),
        (
          "RelationshipType",
          mk_obj([
            (
              "enum",
              Json::array([
                Json::string("CONTAINS"),
                Json::string("VERSION_OF"),
                Json::string("DEPENDS_ON"),
                Json::string("CALLS"),
                Json::string("REQUIRES_SERVICE"),
                Json::string("SPECIFIED_BY"),
                Json::string("CREATES_OBLIGATION"),
                Json::string("CHECKED_BY"),
                Json::string("DERIVED_FROM"),
                Json::string("CONTEXT_FOR"),
                Json::string("BINDS_FOREIGN_SYMBOL"),
                Json::string("PROVES"),
              ]),
            ),
          ]),
        ),
        (
          "ProvenanceClass",
          mk_obj([
            (
              "enum",
              Json::array([
                Json::string("compiler_resolved"),
                Json::string("parser_extracted"),
                Json::string("build_metadata"),
                Json::string("ffi_manifest"),
                Json::string("runtime_observed"),
                Json::string("formal_evidence"),
                Json::string("human_asserted"),
                Json::string("llm_inferred"),
              ]),
            ),
          ]),
        ),
      ]),
    ),
  ])
  assert_true(@agentic_schemas.generate_ogs_model(bad_src) is Err(_))
}

///|
test "OGS generator produces valid 13-node 14-binding model and YAML round-trips cleanly" {
  let str_prop = fn() -> Json { mk_obj([("type", Json::string("string"))]) }
  let mk_props = fn(req : Array[String], extra : Array[(String, Json)]) -> Json {
    let pmap : Map[String, Json] = Map([])
    for r in req {
      pmap[r] = str_prop()
    }
    for e in extra {
      pmap[e.0] = e.1
    }
    let req_arr : Array[Json] = []
    for r in req {
      req_arr.push(Json::string(r))
    }
    mk_obj([
      ("type", Json::string("object")),
      ("required", Json::array(req_arr)),
      ("properties", Json::object(pmap)),
    ])
  }
  let mk_binding = fn(id : String, rt : String, f : String, t : String) -> Json {
    mk_obj([
      ("id", Json::string(id)),
      ("type", Json::string(rt)),
      ("from", Json::string(f)),
      ("to", Json::string(t)),
      ("description", Json::string("Binding " + id)),
    ])
  }

  let src = mk_obj([
    (
      "$defs",
      mk_obj([
        ("RevisionId", mk_obj([("type", Json::string("string")), ("pattern", Json::string("^rev:[0-9a-f]{7,64}$"))])),
        (
          "EntityType",
          mk_obj([
            (
              "enum",
              Json::array([
                Json::string("Repository"),
                Json::string("Snapshot"),
                Json::string("LogicalDefinition"),
                Json::string("DefinitionVersion"),
                Json::string("Service"),
                Json::string("Specification"),
                Json::string("ProofObligation"),
                Json::string("Evidence"),
                Json::string("EditCandidate"),
                Json::string("ContextPack"),
                Json::string("ForeignSymbol"),
                Json::string("BuildArtifact"),
                Json::string("Document"),
              ]),
            ),
          ]),
        ),
        (
          "RelationshipType",
          mk_obj([
            (
              "enum",
              Json::array([
                Json::string("CONTAINS"),
                Json::string("VERSION_OF"),
                Json::string("DEPENDS_ON"),
                Json::string("CALLS"),
                Json::string("REQUIRES_SERVICE"),
                Json::string("SPECIFIED_BY"),
                Json::string("CREATES_OBLIGATION"),
                Json::string("CHECKED_BY"),
                Json::string("DERIVED_FROM"),
                Json::string("CONTEXT_FOR"),
                Json::string("BINDS_FOREIGN_SYMBOL"),
                Json::string("DESCRIBES"),
              ]),
            ),
          ]),
        ),
        (
          "ProvenanceClass",
          mk_obj([
            (
              "enum",
              Json::array([
                Json::string("compiler_resolved"),
                Json::string("parser_extracted"),
                Json::string("build_metadata"),
                Json::string("ffi_manifest"),
                Json::string("runtime_observed"),
                Json::string("formal_evidence"),
                Json::string("human_asserted"),
                Json::string("llm_inferred"),
              ]),
            ),
          ]),
        ),
        ("RepositoryProps", mk_props(["repository_id", "name"], [])),
        ("SnapshotProps", mk_props(["revision", "repository_id", "toolchain_digest"], [])),
        ("LogicalDefinitionProps", mk_props(["logical_id", "package", "kind", "name", "visibility"], [])),
        ("DefinitionVersionProps", mk_props(["logical_id", "interface_digest", "body_digest", "closure_digest", "package", "signature"], [])),
        ("ServiceProps", mk_props(["service_id", "name"], [("deterministic", mk_obj([("type", Json::string("boolean"))]))])),
        ("SpecificationProps", mk_props(["specification_digest", "kind"], [("protected", mk_obj([("type", Json::string("boolean"))]))])),
        ("ProofObligationProps", mk_props(["obligation_id", "kind", "specification_digest"], [("protected", mk_obj([("type", Json::string("boolean"))]))])),
        ("EvidenceProps", mk_props(["evidence_id", "candidate_id", "closure_digest", "obligation_id", "specification_digest", "method", "toolchain_digest", "result", "receipt_digest"], [])),
        ("EditCandidateProps", mk_props(["candidate_id", "base_revision", "toolchain_digest", "status"], [])),
        ("ContextPackProps", mk_props(["pack_id", "revision", "toolchain_digest", "task_kind"], [])),
        ("ForeignSymbolProps", mk_props(["foreign_symbol_id", "abi", "extern_name"], [])),
        ("BuildArtifactProps", mk_props(["artifact_digest", "kind", "package", "target", "toolchain_digest"], [])),
        ("DocumentProps", mk_props(["content_hash", "path", "media_type"], [("untrusted", mk_obj([("type", Json::string("boolean"))]))])),
      ]),
    ),
    (
      "x-ontology-spec",
      mk_obj([
        ("id", Json::string("moonbit-agentic-source-facts")),
        ("name", Json::string("MoonBit Agentic Source Facts Ontology")),
        ("model_version", Json::string("1.0.0")),
        ("ogs_schema_uri", Json::string("https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json")),
        ("provenance_schema", Json::string("moonbit-provenance/1")),
        ("forbidden_relationships", Json::array([Json::string("PROVES"), Json::string("proves")])),
        (
          "relationship_bindings",
          Json::array([
            mk_binding("repo-contains-snapshot", "CONTAINS", "repository", "snapshot"),
            mk_binding("snapshot-contains-def-version", "CONTAINS", "snapshot", "definition-version"),
            mk_binding("version-of", "VERSION_OF", "definition-version", "logical-definition"),
            mk_binding("depends-on", "DEPENDS_ON", "definition-version", "definition-version"),
            mk_binding("calls", "CALLS", "definition-version", "definition-version"),
            mk_binding("requires-service", "REQUIRES_SERVICE", "definition-version", "service"),
            mk_binding("specified-by", "SPECIFIED_BY", "definition-version", "specification"),
            mk_binding("creates-obligation", "CREATES_OBLIGATION", "specification", "proof-obligation"),
            mk_binding("checked-by", "CHECKED_BY", "proof-obligation", "evidence"),
            mk_binding("derived-from", "DERIVED_FROM", "build-artifact", "definition-version"),
            mk_binding("candidate-derived-from-snapshot", "DERIVED_FROM", "edit-candidate", "snapshot"),
            mk_binding("context-for", "CONTEXT_FOR", "context-pack", "edit-candidate"),
            mk_binding("binds-foreign-symbol", "BINDS_FOREIGN_SYMBOL", "definition-version", "foreign-symbol"),
            mk_binding("describes", "DESCRIBES", "document", "logical-definition"),
          ]),
        ),
      ]),
    ),
  ])

  let model = match @agentic_schemas.generate_ogs_model(src) {
    Ok(m) => m
    Err(e) => fail("generate_ogs_model failed: " + e)
  }
  assert_eq(@agentic_schemas.validate_ogs_rules(model).length(), 0)

  let yaml_out = match @agentic_schemas.generate_ogs_yaml(src) {
    Ok(y) => y
    Err(e) => fail("generate_ogs_yaml failed: " + e)
  }
  let reparsed = match @agentic_schemas.parse_yaml(yaml_out) {
    Ok(v) => v
    Err(e) => fail("reparse generated YAML failed: " + e)
  }
  assert_true(@agentic_schemas.json_equal(model, reparsed))
  assert_eq(@agentic_schemas.validate_ogs_rules(reparsed).length(), 0)

  let json_out = match @agentic_schemas.generate_ogs_json(src) {
    Ok(j) => j
    Err(e) => fail("generate_ogs_json failed: " + e)
  }
  assert_true(json_out.contains("\"moonbit-agentic-source-facts\""))
}

///|
test "SCIP Proto3 wire-format round-trip and lint invariants (G16)" {
  let valid_pb = @agentic_schemas.build_sample_scip_protobuf()
  match @agentic_schemas.lint_scip_protobuf(valid_pb) {
    Ok(summary) => {
      assert_eq(summary.tool_name, "selune-moonbit")
      assert_eq(summary.project_root, "file:///workspace/selune")
      assert_eq(summary.documents, 1)
      assert_eq(summary.occurrences, 2)
      assert_eq(summary.symbols, 1)
      assert_eq(summary.definitions, 1)
    }
    Err(errs) => fail("expected valid SCIP protobuf, got: " + errs.join("; "))
  }
  assert_true(@agentic_schemas.is_valid_scip_symbol("scip-moonbit moonbit hoskinson/selune 0.1.0 pkg/fn()."))
  assert_true(@agentic_schemas.is_valid_scip_symbol("local 0"))
  assert_true(!@agentic_schemas.is_valid_scip_symbol("not-a-valid-scip-symbol"))
  // Negative control: empty and truncated payloads rejected
  assert_true(@agentic_schemas.lint_scip_protobuf(Bytes::from_array([])) is Err(_))
  assert_true(@agentic_schemas.lint_scip_protobuf(Bytes::from_array([b'\x0a', b'\x20', b'\x01'])) is Err(_))
}
