///|
fn find_track_node(root : CstNode, track_name : String) -> CstNode? {
  let mut found : CstNode? = None
  for el in root.children {
    match el {
      Node(nd) if nd.kind == TrackDecl =>
        match first_token_of_kind(nd, Ident) {
          Some(id_tok) if id_tok.text == track_name => found = Some(nd)
          _ => ()
        }
      _ => ()
    }
  }
  found
}

///|
fn control_matches(method_name : String, target_control : String) -> Bool {
  if method_name == target_control {
    return true
  }
  match (lookup_control_schema(method_name), lookup_control_schema(target_control)) {
    (Some(a), Some(b)) => a.canonical == b.canonical
    _ => false
  }
}

///|
fn arglist_inner_span(arg_list : CstNode) -> TextSpan? {
  let mut lparen_end = -1
  let mut rparen_start = -1
  for el in arg_list.children {
    match el {
      Tok(t) if t.kind == LParen && lparen_end == -1 => lparen_end = t.span.end
      Tok(t) if t.kind == RParen => rparen_start = t.span.start
      _ => ()
    }
  }
  if lparen_end >= 0 && rparen_start >= lparen_end {
    Some({ start: lparen_end, end: rparen_start })
  } else {
    None
  }
}

///|
fn find_control_method_inner_span(
  chain : CstNode,
  control_name : String,
) -> TextSpan? {
  let mut found : TextSpan? = None
  for el in chain.children {
    match el {
      Node(m) if m.kind == MethodCall =>
        match (first_token_of_kind(m, Ident), first_node_of_kind(m, ArgList)) {
          (Some(m_tok), Some(al)) if control_matches(m_tok.text, control_name) =>
            match arglist_inner_span(al) {
              Some(sp) => found = Some(sp)
              None => ()
            }
          _ => ()
        }
      _ => ()
    }
  }
  found
}

///|
pub fn read_track_control(
  source : String,
  track_name : String,
  control_name : String,
) -> String? {
  let parsed = parse_cst(source)
  let track = match find_track_node(parsed.root, track_name) {
    Some(t) => t
    None => return None
  }
  let chain = match first_node_of_kind(track, ExprChain) {
    Some(c) => c
    None => return None
  }
  match find_control_method_inner_span(chain, control_name) {
    Some(sp) => Some(slice_span(source, sp))
    None => None
  }
}

///|
pub fn update_track_control(
  source : String,
  track_name : String,
  control_name : String,
  new_val : String,
) -> TextEdit? {
  // Reject unknown control names cleanly.
  guard lookup_control_schema(control_name) is Some(schema) else { return None }
  let parsed = parse_cst(source)
  let track = match find_track_node(parsed.root, track_name) {
    Some(t) => t
    None => return None
  }
  let chain = match first_node_of_kind(track, ExprChain) {
    Some(c) => c
    None => return None
  }
  match find_control_method_inner_span(chain, schema.canonical) {
    Some(inner_span) =>
      // Minimal in-place argument rewrite preserving all comments, whitespace & sibling tracks.
      Some({ span: inner_span, replacement: new_val })
    None => {
      // Append `.control(new_val)` right at end of ExprChain, strictly before trailing inline comments/newlines.
      let insert_pos = chain.span.end
      Some({
        span: TextSpan::new(insert_pos, insert_pos),
        replacement: "." + schema.canonical + "(" + new_val + ")",
      })
    }
  }
}
