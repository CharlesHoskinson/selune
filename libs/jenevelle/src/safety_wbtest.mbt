///|
/// Whitebox tests for `libs/jenevelle/src/safety.mbt` (`SWB-021`).

///|
test "SWB-021 tag validation accepts safe HTML/custom tags and rejects invalid or raw-text tags" {
  assert_eq(is_valid_tag_name("div"), true)
  assert_eq(is_valid_tag_name("h1"), true)
  assert_eq(is_valid_tag_name("my-widget-2"), true)
  assert_eq(is_valid_tag_name("input"), true)
  assert_eq(is_valid_tag_name(""), false)
  assert_eq(is_valid_tag_name("1div"), false)
  assert_eq(is_valid_tag_name("div onclick=x"), false)
  assert_eq(is_valid_tag_name("x>y"), false)
  assert_eq(is_valid_tag_name("div/"), false)
  // Raw-text tags rejected in default safe mode
  assert_eq(is_raw_text_tag("script"), true)
  assert_eq(is_raw_text_tag("SCRIPT"), true)
  assert_eq(is_raw_text_tag("Style"), true)
  assert_eq(is_valid_tag_name("script"), false)
  assert_eq(is_valid_tag_name("STYLE"), false)
  assert_eq(validate_tag_name("script"), Err(DisallowedRawTextTag("script")))
  assert_eq(validate_tag_name("div onclick=x"), Err(InvalidTagName("div onclick=x")))
}

///|
test "SWB-021 attribute grammar and case-insensitive on* rejection" {
  assert_eq(is_valid_attr_name("class"), true)
  assert_eq(is_valid_attr_name("data-world-id"), true)
  assert_eq(is_valid_attr_name("aria-label"), true)
  assert_eq(is_valid_attr_name("xlink:href"), true)
  assert_eq(is_valid_attr_name("_custom.v1"), true)
  // Invalid syntax
  assert_eq(is_valid_attr_name(""), false)
  assert_eq(is_valid_attr_name("1bad"), false)
  assert_eq(is_valid_attr_name("x>y"), false)
  assert_eq(is_valid_attr_name("a b"), false)
  assert_eq(is_valid_attr_name("a=\"1\""), false)
  // Event handlers rejected case-insensitively
  assert_eq(is_valid_attr_name("onclick"), false)
  assert_eq(is_valid_attr_name("ONCLICK"), false)
  assert_eq(is_valid_attr_name("OnMouseOver"), false)
  assert_eq(is_valid_attr_name("onfocus"), false)
  assert_eq(
    validate_element_attr("button", "OnClick", "alert(1)"),
    Err(EventHandlerAttrForbidden("OnClick")),
  )
}

///|
test "SWB-021 URL sink allowlist rejects dangerous schemes, obfuscation, protocol-relative, and backslash URLs" {
  assert_eq(is_url_sink_attr("href"), true)
  assert_eq(is_url_sink_attr("SRC"), true)
  assert_eq(is_url_sink_attr("action"), true)
  assert_eq(is_url_sink_attr("formAction"), true)
  assert_eq(is_url_sink_attr("xlink:href"), true)
  assert_eq(is_url_sink_attr("title"), false)

  // Allowed safe URLs
  assert_eq(is_safe_url("https://example.com/worlds/42?x=1#top"), true)
  assert_eq(is_safe_url("HTTP://localhost:8080/app"), true)
  assert_eq(is_safe_url("/worlds/42"), true)
  assert_eq(is_safe_url("./assets/logo.png"), true)
  assert_eq(is_safe_url("../index.html"), true)
  assert_eq(is_safe_url("#section-2"), true)
  assert_eq(is_safe_url("?page=3"), true)
  assert_eq(is_safe_url("worlds/42"), true)
  assert_eq(is_safe_url("worlds/a:b"), true)
  assert_eq(is_safe_url(""), true)

  // Rejected unsafe URLs
  assert_eq(is_safe_url("javascript:alert(1)"), false)
  assert_eq(is_safe_url("JaVaScRiPt:alert(1)"), false)
  assert_eq(is_safe_url("  javascript:alert(1)"), false)
  assert_eq(is_safe_url("java\tscript:alert(1)"), false)
  assert_eq(is_safe_url("java\nscript:alert(1)"), false)
  assert_eq(is_safe_url("java\rscript:alert(1)"), false)
  assert_eq(is_safe_url("\u{0001}javascript:alert(1)"), false)
  assert_eq(is_safe_url("data:text/html,<script>alert(1)</script>"), false)
  assert_eq(is_safe_url("vbscript:msgbox(1)"), false)
  assert_eq(is_safe_url("//evil.example/x"), false)
  assert_eq(is_safe_url("/\\evil.example/x"), false)
  assert_eq(is_safe_url("\\evil.example/x"), false)
  assert_eq(is_safe_url("http://"), false)
  assert_eq(is_safe_url("https:///evil"), false)

  assert_eq(
    validate_element_attr("a", "href", "javascript:alert(1)"),
    Err(UnsafeUrl(attr="href", url="javascript:alert(1)")),
  )
  assert_eq(
    validate_element_attr("form", "action", "//evil.example/steal"),
    Err(UnsafeUrl(attr="action", url="//evil.example/steal")),
  )
  assert_eq(validate_element_attr("a", "href", "/worlds/42"), Ok(()))
}

///|
test "SWB-021 void elements and child rejection" {
  let voids = [
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta",
    "param", "source", "track", "wbr",
  ]
  for v in voids {
    assert_eq(is_void_element(v), true)
    assert_eq(validate_element_children(v, 0), Ok(()))
    assert_eq(
      validate_element_children(v, 1),
      Err(VoidElementCannotHaveChildren(v)),
    )
  }
  assert_eq(is_void_element("BR"), true)
  assert_eq(is_void_element("div"), false)
  assert_eq(validate_element_children("div", 3), Ok(()))
}

///|
test "SWB-021 HTML text, attr, and CSP nonce-safe hydration script JSON escaping" {
  assert_eq(escape_html_text("a < b & c > d"), "a &lt; b &amp; c &gt; d")
  assert_eq(
    escape_html_attr("a&\"b'<c>"),
    "a&amp;&quot;b&#39;&lt;c&gt;",
  )
  let hostile_json = "{\"x\":\"</script><script>alert(1)</script>&\u{2028}\u{2029}\"}"
  let escaped = escape_script_json(hostile_json)
  assert_eq(escaped.contains("</script>"), false)
  assert_eq(escaped.contains("<"), false)
  assert_eq(escaped.contains(">"), false)
  assert_eq(escaped.contains("&"), false)
  assert_eq(escaped.contains("\\u003c/script\\u003e"), true)
  assert_eq(escaped.contains("\\u2028\\u2029"), true)

  match render_hydration_script("selune-state", hostile_json, nonce=Some("abc123+/=")) {
    Ok(html) => {
      assert_eq(
        html.has_prefix(
          "<script id=\"selune-state\" type=\"application/json\" nonce=\"abc123+/=\">",
        ),
        true,
      )
      assert_eq(html.has_suffix("</script>"), true)
      assert_eq(html.contains("<script>alert(1)"), false)
    }
    Err(_) => fail("expected valid hydration script")
  }
  assert_eq(
    render_hydration_script("selune-state", "{}", nonce=Some("bad\"nonce")),
    Err(InvalidNonce("bad\"nonce")),
  )
}

///|
test "SWB-021 unified element-aware sink policy rejects srcdoc, object data, srcset, poster, ping across SSR, VNode, TestHost, and BrowserHost" {
  // Case-insensitive srcdoc rejected as both attribute and property
  assert_eq(is_valid_attr_name("srcdoc"), false)
  assert_eq(is_valid_attr_name("SRCDOC"), false)
  assert_eq(
    validate_element_attr("iframe", "srcdoc", "<script>alert(1)</script>"),
    Err(InvalidAttrName("srcdoc")),
  )
  assert_eq(
    validate_element_attr("iframe", "SrcDoc", "<p>hi</p>"),
    Err(InvalidAttrName("SrcDoc")),
  )
  assert_eq(
    validate_element_prop_str("iframe", "srcdoc", "<p>hi</p>"),
    Err(InvalidAttrName("srcdoc")),
  )
  assert_eq(
    validate_element_prop_str("iframe", "SRCDOC", "<p>hi</p>"),
    Err(InvalidAttrName("SRCDOC")),
  )

  // Element-aware URL sinks: <object data>, srcset, poster, ping, SVG <set to>
  assert_eq(
    validate_element_attr("object", "data", "javascript:alert(1)"),
    Err(UnsafeUrl(attr="data", url="javascript:alert(1)")),
  )
  assert_eq(
    validate_element_attr("object", "data", "https://example.com/app.pdf"),
    Ok(()),
  )
  assert_eq(
    validate_element_attr("div", "data", "javascript:ok-on-non-object"),
    Ok(()),
  )
  assert_eq(
    validate_element_attr(
      "img",
      "srcset",
      "https://example.com/a.png 1x, javascript:alert(1) 2x",
    ),
    Err(
      UnsafeUrl(
        attr="srcset",
        url="https://example.com/a.png 1x, javascript:alert(1) 2x",
      ),
    ),
  )
  assert_eq(
    validate_element_attr(
      "img",
      "srcset",
      "https://example.com/a.png 1x, /img/b.png 2x",
    ),
    Ok(()),
  )
  assert_eq(
    validate_element_attr("video", "poster", "data:text/html,<svg>"),
    Err(UnsafeUrl(attr="poster", url="data:text/html,<svg>")),
  )
  assert_eq(
    validate_element_attr("video", "poster", "/posters/v1.jpg"),
    Ok(()),
  )
  assert_eq(
    validate_element_attr("a", "ping", "https://ok.example/p javascript:alert(1)"),
    Err(
      UnsafeUrl(attr="ping", url="https://ok.example/p javascript:alert(1)"),
    ),
  )
  assert_eq(
    validate_element_attr("a", "ping", "https://ok.example/p /track"),
    Ok(()),
  )
  assert_eq(
    validate_element_attr("set", "to", "javascript:alert(1)"),
    Err(UnsafeUrl(attr="to", url="javascript:alert(1)")),
  )

  // SSR rejects iframe srcdoc on BOTH attribute and property paths
  let iframe_attr : VNode[Unit] = vel(
    "iframe",
    attrs=[("SRCDOC", "<script>alert(1)</script>")],
  )
  let iframe_prop : VNode[Unit] = vel(
    "iframe",
    props=[StrProp("srcdoc", "<script>alert(1)</script>")],
  )
  assert_eq(render_vnode_to_html(iframe_attr), Err(InvalidAttrName("SRCDOC")))
  assert_eq(render_vnode_to_html(iframe_prop), Err(InvalidAttrName("srcdoc")))

  // VNode validation rejects both
  assert_eq(
    validate_vnode_list([iframe_attr]),
    Err(UnsafeMarkup(InvalidAttrName("SRCDOC"))),
  )
  assert_eq(
    validate_vnode_list([iframe_prop]),
    Err(UnsafeMarkup(InvalidAttrName("srcdoc"))),
  )

  // Both TestHost and BrowserHost reject iframe srcdoc on attr AND property paths
  let th = TestHost::new()
  let th_iframe = match Host::create_element(th, "iframe") {
    Ok(n) => n
    Err(_) => fail("th iframe")
  }
  assert_eq(
    Host::set_attr(th, th_iframe, "srcdoc", "<p>x</p>"),
    Err(UnsafeMarkup(InvalidAttrName("srcdoc"))),
  )
  assert_eq(
    Host::set_property_str(th, th_iframe, "srcdoc", "<p>x</p>"),
    Err(UnsafeMarkup(InvalidAttrName("srcdoc"))),
  )
  let th_obj = match Host::create_element(th, "object") {
    Ok(n) => n
    Err(_) => fail("th object")
  }
  assert_eq(
    Host::set_attr(th, th_obj, "data", "javascript:alert(1)"),
    Err(UnsafeMarkup(UnsafeUrl(attr="data", url="javascript:alert(1)"))),
  )
  assert_eq(
    Host::set_property_str(th, th_obj, "data", "javascript:alert(1)"),
    Err(UnsafeMarkup(UnsafeUrl(attr="data", url="javascript:alert(1)"))),
  )

  let bh = BrowserHost::new()
  let bh_iframe = match Host::create_element(bh, "iframe") {
    Ok(n) => n
    Err(_) => fail("bh iframe")
  }
  assert_eq(
    Host::set_attr(bh, bh_iframe, "SrcDoc", "<p>x</p>"),
    Err(UnsafeMarkup(InvalidAttrName("SrcDoc"))),
  )
  assert_eq(
    Host::set_property_str(bh, bh_iframe, "SrcDoc", "<p>x</p>"),
    Err(UnsafeMarkup(InvalidAttrName("SrcDoc"))),
  )
  let bh_img = match Host::create_element(bh, "img") {
    Ok(n) => n
    Err(_) => fail("bh img")
  }
  assert_eq(
    Host::set_attr(bh, bh_img, "srcset", "javascript:alert(1) 1x"),
    Err(UnsafeMarkup(UnsafeUrl(attr="srcset", url="javascript:alert(1) 1x"))),
  )
}

///|
test "SWB-021 zero-alloc scan-first escaping and streaming writers preserve UTF-16 surrogates and entities" {
  let clean = "Plain ASCII & UTF-16 🚀 emoji 12345"
  assert_eq(escape_html_text("Plain safe text 🚀"), "Plain safe text 🚀")
  assert_eq(escape_html_attr("plain-attr-🚀"), "plain-attr-🚀")
  assert_eq(escape_script_json("{\"ok\":true,\"icon\":\"🚀\"}"), "{\"ok\":true,\"icon\":\"🚀\"}")
  assert_eq(
    escape_html_text(clean + " <tag>"),
    "Plain ASCII &amp; UTF-16 🚀 emoji 12345 &lt;tag&gt;",
  )
  let tbuf = StringBuilder()
  write_escaped_html_text(tbuf, clean + " <tag>")
  assert_eq(tbuf.to_string(), escape_html_text(clean + " <tag>"))
  let dirty_attr = "a\"b'c<d>&e🚀"
  let abuf = StringBuilder()
  write_escaped_html_attr(abuf, dirty_attr)
  assert_eq(abuf.to_string(), "a&quot;b&#39;c&lt;d&gt;&amp;e🚀")
  assert_eq(abuf.to_string(), escape_html_attr(dirty_attr))
  assert_eq(
    escape_script_json("{\"x\":\"</script>&\u{2028}\u{2029}\"}"),
    "{\"x\":\"\\u003c/script\\u003e\\u0026\\u2028\\u2029\"}",
  )
}
