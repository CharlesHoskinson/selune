///|
/// Published EARS Identity Conformance Vectors & Reader Pin Gate (`Q03-02`, `Q03-03`).
///
/// Embeds canonical conformance vectors covering:
/// - All 15 real frozen Silverfire v1.0.0 `Q03-01`..`Q03-15` requirements
///   (verified byte-for-byte against `openspec/changes/silverfire-v1-0-0/requirements.json`)
/// - Canonical DrWatt 0.3.0 & MARS 1.0 interop reference vectors
/// - Edge-case vectors for punctuation, whitespace, accented Unicode, and non-BMP UTF-8
///
/// Mirrors `libs/identity/corpus/ears_digest_vectors.json` byte-for-byte.

///|
#derive(Debug, Eq)
pub(all) struct EarsConformanceVector {
  name : String
  category : String
  id : String
  title : String
  heading : String
  uid : String
  statement : String
  expected_slug : String
  expected_digest : String
}

///|
/// Return the canonical published suite of 21 `uid`, DrWatt slug, and
/// `sha256-ears-utf8-v1` conformance vectors (`Q03-02`).
pub fn published_conformance_vectors() -> Array[EarsConformanceVector] {
  [
    // 1..15: Real frozen Silverfire v1.0.0 Q03-01..Q03-15 requirements
    {
      name: "silverfire-q03-01",
      category: "frozen-silverfire",
      id: "Q03-01",
      title: "Single Authoritative Identity Library",
      heading: "Requirement: Q03-01 Single Authoritative Identity Library",
      uid: "4e4c0beb-bcfe-4055-af8c-652ec214b5be",
      statement: "The shared MoonBit identity library shall serve as the sole implementation of requirement uid, slug and sha256-ears-utf8-v1 digest computation.",
      expected_slug: "requirement-q03-01-single-authoritative-identity-library",
      expected_digest: "sha256-ears-utf8-v1:b06f2f3fbb65fa97bcc38c6c75d6392408799947bcee5d7952dc4332158876ef",
    },
    {
      name: "silverfire-q03-02",
      category: "frozen-silverfire",
      id: "Q03-02",
      title: "Published Digest Conformance Vectors",
      heading: "Requirement: Q03-02 Published Digest Conformance Vectors",
      uid: "59413060-eeaf-408e-b5cc-8381e7469030",
      statement: "The shared MoonBit identity library shall publish uid, slug and sha256-ears-utf8-v1 digest conformance vectors.",
      expected_slug: "requirement-q03-02-published-digest-conformance-vectors",
      expected_digest: "sha256-ears-utf8-v1:61a89fa4c35490776e012c4135185c8cf0b302f8fb2a26e14209e45f2a5a888d",
    },
    {
      name: "silverfire-q03-03",
      category: "frozen-silverfire",
      id: "Q03-03",
      title: "Reader Conformance Gate Prior To Pinning",
      heading: "Requirement: Q03-03 Reader Conformance Gate Prior To Pinning",
      uid: "451f1c17-3027-426e-a0cc-34f0dc58c776",
      statement: "When pinning any reader of requirement identity, the toolchain lock process shall require passing evidence against the published conformance vectors.",
      expected_slug: "requirement-q03-03-reader-conformance-gate-prior-to-pinning",
      expected_digest: "sha256-ears-utf8-v1:8b1a19bffdd01f037919e9dc0a1479f285211698439aded873b997d9b7a3fdca",
    },
    {
      name: "silverfire-q03-04",
      category: "frozen-silverfire",
      id: "Q03-04",
      title: "Exact Identity Sentence Copy In Spec",
      heading: "Requirement: Q03-04 Exact Identity Sentence Copy In Spec",
      uid: "f2922119-554f-4935-ae1a-e9477d425f9f",
      statement: "The spec generator shall copy the manifest identity sentence byte for byte as the first paragraph of every requirement in spec.md.",
      expected_slug: "requirement-q03-04-exact-identity-sentence-copy-in-spec",
      expected_digest: "sha256-ears-utf8-v1:84c5e6af5e4369c32362a1c2d96f3d79b792cfa525c798724adede208777b934",
    },
    {
      name: "silverfire-q03-05",
      category: "frozen-silverfire",
      id: "Q03-05",
      title: "Mandatory Priority Paragraph Generation",
      heading: "Requirement: Q03-05 Mandatory Priority Paragraph Generation",
      uid: "277a4764-f226-42e7-94d0-cf1ac535e561",
      statement: "When generating spec.md for a mandatory priority requirement row, the spec generator shall emit the fixed mandatory priority paragraph immediately below the identity sentence.",
      expected_slug: "requirement-q03-05-mandatory-priority-paragraph-generation",
      expected_digest: "sha256-ears-utf8-v1:b7dc6553c23d78a932c81a83a802d1e36898dd50d9bc5b50f0df5eb8f0ba89a9",
    },
    {
      name: "silverfire-q03-06",
      category: "frozen-silverfire",
      id: "Q03-06",
      title: "Non Mandatory Priority Paragraph Generation",
      heading: "Requirement: Q03-06 Non Mandatory Priority Paragraph Generation",
      uid: "5a173486-eb84-4699-b65d-e646827e50df",
      statement: "When generating spec.md for non-mandatory priority P, the spec generator shall emit the fixed priority paragraph below the identity sentence.",
      expected_slug: "requirement-q03-06-non-mandatory-priority-paragraph-generation",
      expected_digest: "sha256-ears-utf8-v1:85066c06124c6d7bc10880e62ad166d765858ad25a21f77b827c3efb02bc586d",
    },
    {
      name: "silverfire-q03-07",
      category: "frozen-silverfire",
      id: "Q03-07",
      title: "Exclude Priority Paragraph From Digest",
      heading: "Requirement: Q03-07 Exclude Priority Paragraph From Digest",
      uid: "f49bd3a4-a080-444e-a73e-89d9ca2c5c71",
      statement: "The identity library shall exclude the trailing priority paragraph from the sha256-ears-utf8-v1 digest computation.",
      expected_slug: "requirement-q03-07-exclude-priority-paragraph-from-digest",
      expected_digest: "sha256-ears-utf8-v1:68d8dbe75936ea858af8505b79e4d2dee5d68114f4eda4f00cf3c9819ce45614",
    },
    {
      name: "silverfire-q03-08",
      category: "frozen-silverfire",
      id: "Q03-08",
      title: "Reject Overlong New Requirement Text",
      heading: "Requirement: Q03-08 Reject Overlong New Requirement Text",
      uid: "329b1d6d-cb01-4dc7-be82-72afc79d0b43",
      statement: "When generated requirement text including its trailing priority paragraph exceeds 500 characters for a new row, the spec generator shall reject the row without waiver.",
      expected_slug: "requirement-q03-08-reject-overlong-new-requirement-text",
      expected_digest: "sha256-ears-utf8-v1:167d11d052d647886073b974dcd2724121bf42f789735aa95cb89debe3ec25a6",
    },
    {
      name: "silverfire-q03-09",
      category: "frozen-silverfire",
      id: "Q03-09",
      title: "Migrate Overlong Legacy Requirements With Aliases",
      heading: "Requirement: Q03-09 Migrate Overlong Legacy Requirements With Aliases",
      uid: "fd466662-f2ac-4b24-89e0-da854ca2e5d5",
      statement: "When a legacy requirement exceeds 500 characters, the migration workflow shall split the requirement into compliant new rows with alias records mapping the old uid.",
      expected_slug: "requirement-q03-09-migrate-overlong-legacy-requirements-with-aliases",
      expected_digest: "sha256-ears-utf8-v1:f2271fb60623104e9f1e81ad9287add665d1a6430725a73b19b83cb4726bd60c",
    },
    {
      name: "silverfire-q03-10",
      category: "frozen-silverfire",
      id: "Q03-10",
      title: "Runner Fields Outside Requirement Identity",
      heading: "Requirement: Q03-10 Runner Fields Outside Requirement Identity",
      uid: "6217601e-d406-4803-a3ab-23e62ce923cf",
      statement: "The requirement schema shall classify check and timeout as runner fields outside requirement identity computation.",
      expected_slug: "requirement-q03-10-runner-fields-outside-requirement-identity",
      expected_digest: "sha256-ears-utf8-v1:cb82e2c9407429e328786137ab8d6abe7b401954f3346666d98ed619ee34e80f",
    },
    {
      name: "silverfire-q03-11",
      category: "frozen-silverfire",
      id: "Q03-11",
      title: "Spec Gate Rejects Statement Drift",
      heading: "Requirement: Q03-11 Spec Gate Rejects Statement Drift",
      uid: "7d7921e6-90c5-4788-b9f1-a0d59af77925",
      statement: "When the first paragraph of a requirement in spec.md differs from its manifest statement, the spec gate shall fail.",
      expected_slug: "requirement-q03-11-spec-gate-rejects-statement-drift",
      expected_digest: "sha256-ears-utf8-v1:9e7068400e5a7fd4b63d55a102b91604286bb673154b8f4d5527363b51e0dccb",
    },
    {
      name: "silverfire-q03-12",
      category: "frozen-silverfire",
      id: "Q03-12",
      title: "Spec Gate Rejects Unresolved Anchor",
      heading: "Requirement: Q03-12 Spec Gate Rejects Unresolved Anchor",
      uid: "5d845405-9a53-4a2a-bb8a-3d201b240d22",
      statement: "When any requirement specification anchor fails to resolve to a heading in its target Markdown file, the spec gate shall fail.",
      expected_slug: "requirement-q03-12-spec-gate-rejects-unresolved-anchor",
      expected_digest: "sha256-ears-utf8-v1:f7db368566e67b41be8e9435ee989d6e7947529aa10575982f9e20fd8d3a2a19",
    },
    {
      name: "silverfire-q03-13",
      category: "frozen-silverfire",
      id: "Q03-13",
      title: "Spec Gate Enforces Strict OpenSpec",
      heading: "Requirement: Q03-13 Spec Gate Enforces Strict OpenSpec",
      uid: "136bf4c0-13b7-40dd-b78b-41a48e32e8ff",
      statement: "When strict OpenSpec validation exits with an error, the spec gate shall fail.",
      expected_slug: "requirement-q03-13-spec-gate-enforces-strict-openspec",
      expected_digest: "sha256-ears-utf8-v1:dcf10fbf456e0bc64eb6ed913155703cb19cd3d81357be1bf90a4fb50585e815",
    },
    {
      name: "silverfire-q03-14",
      category: "frozen-silverfire",
      id: "Q03-14",
      title: "Spec Gate Enforces Pinned Validator Receipt",
      heading: "Requirement: Q03-14 Spec Gate Enforces Pinned Validator Receipt",
      uid: "51b5c2d5-0d34-461a-acaf-e3518c68d5ab",
      statement: "When the pinned validator fails or lacks a passing current Receipt, the spec gate shall fail closed.",
      expected_slug: "requirement-q03-14-spec-gate-enforces-pinned-validator-receipt",
      expected_digest: "sha256-ears-utf8-v1:dabb86062a7e93b357d6623c8aef94f7713e42229ae79c61112ae6a411e0a287",
    },
    {
      name: "silverfire-q03-15",
      category: "frozen-silverfire",
      id: "Q03-15",
      title: "Pin Validator Engine Binary Digest",
      heading: "Requirement: Q03-15 Pin Validator Engine Binary Digest",
      uid: "940fd6d6-503b-4def-8a87-fe71e588e1dd",
      statement: "The toolchain lock shall pin the validator engine binary by its sha256 digest rather than a wrapper or launcher script.",
      expected_slug: "requirement-q03-15-pin-validator-engine-binary-digest",
      expected_digest: "sha256-ears-utf8-v1:06e7b5910487967b5f83fecd871ebd48b88e125563f02b277a77160978401d2f",
    },
    // 16..18: Canonical DrWatt 0.3.0 & MARS 1.0 interop reference vectors
    {
      name: "drwatt-ref-gate",
      category: "drwatt-spec",
      id: "DRW-001",
      title: "Gate Input Rejection",
      heading: "Requirement: DRW-001 Gate Input Rejection",
      uid: "11111111-1111-4111-8111-111111111111",
      statement: "The gate shall reject the input.",
      expected_slug: "requirement-drw-001-gate-input-rejection",
      expected_digest: "sha256-ears-utf8-v1:87cf81faf2e5d433f36208acc73b298ca0f3e38a65e635c3c9f138739f28a8f0",
    },
    {
      name: "mars-interop-missing-key",
      category: "drwatt-spec",
      id: "CAT-001",
      title: "Missing Key Rejection",
      heading: "Requirement: CAT-001 Missing Key Rejection",
      uid: "18018f72-7194-4af9-b585-0756d8eb3e2c",
      statement: "If a sample has a missing key, then the catalog shall reject the sample.",
      expected_slug: "requirement-cat-001-missing-key-rejection",
      expected_digest: "sha256-ears-utf8-v1:e4c241bde322a6534762d775ff12c88d23c10d85b446099c1bf65a40b37feddb",
    },
    {
      name: "token-escrow-esc-001",
      category: "drwatt-spec",
      id: "ESC-001",
      title: "Token Conservation",
      heading: "Requirement: ESC-001 Token Conservation",
      uid: "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
      statement: "The escrow model shall conserve one token across the sender, escrow and recipient accounts.",
      expected_slug: "requirement-esc-001-token-conservation",
      expected_digest: "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053",
    },
    // 19..21: Punctuation, whitespace, accented Unicode & non-BMP UTF-8 vectors
    {
      name: "edge-punctuation-and-accents",
      category: "punctuation-utf8",
      id: "EDGE-01",
      title: "Selûne_v1.0 & `code`: Foo - Bar--Baz",
      heading: "Requirement: EDGE-01 Selûne_v1.0 & `code`: Foo - Bar--Baz",
      uid: "22222222-2222-4222-9222-222222222222",
      statement: "When Selûne receives `v1.0` — UTF-8 bytes, the identity library shall hash exact UTF-8 bytes.",
      expected_slug: "requirement-edge-01-selnev10-code-foo---bar--baz",
      expected_digest: "sha256-ears-utf8-v1:c7927f9c549bc26d203a2f2a4151144cc8ed9329e1edecdba6afdc2f48e0dbfa",
    },
    {
      name: "edge-whitespace-heading",
      category: "whitespace",
      id: "EDGE-02",
      title: "  Multiple   Spaces\tand\tTabs  ",
      heading: "Requirement: EDGE-02   Multiple   Spaces\tand\tTabs  ",
      uid: "33333333-3333-4333-a333-333333333333",
      statement: "The parser shall preserve  two  spaces inside a statement byte for byte.",
      expected_slug: "requirement-edge-02-multiple-spaces-and-tabs",
      expected_digest: "sha256-ears-utf8-v1:0852f5b5527d528e6d3e6a496473bb881d7feaf67224dd2a68a7bb964f2af2e4",
    },
    {
      name: "edge-unicode-nonbmp",
      category: "utf8-multibyte",
      id: "EDGE-03",
      title: "Math ∀x and Key 🔐",
      heading: "Requirement: EDGE-03 Math ∀x and Key 🔐",
      uid: "44444444-4444-4444-b444-444444444444",
      statement: "When an input contains ∀x and 🔐, the identity library shall encode UTF-8 rather than UTF-16.",
      expected_slug: "requirement-edge-03-math-x-and-key",
      expected_digest: "sha256-ears-utf8-v1:9d5440e2613af7cfd2e9d10b340ba8b2fdaf7dcbb88888db7c9cfd19c4a636a9",
    },
  ]
}

///|
fn write_json_escaped(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for ch in s {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      c => {
        let code = c.to_int()
        if code < 0x20 {
          buf.write_string("\\u00")
          let hex_digits = "0123456789abcdef"
          buf.write_char(hex_digits[code / 16].to_int().unsafe_to_char())
          buf.write_char(hex_digits[code % 16].to_int().unsafe_to_char())
        } else {
          buf.write_char(c)
        }
      }
    }
  }
  buf.write_char('"')
}

///|
/// Serialize a vector list to canonical deterministic JSON (`Q03-02`).
pub fn encode_conformance_vectors_json(
  vectors : Array[EarsConformanceVector],
) -> String {
  let buf = StringBuilder()
  buf.write_string("{\n")
  buf.write_string("  \"schema\": ")
  write_json_escaped(buf, CONFORMANCE_VECTORS_SCHEMA)
  buf.write_string(",\n")
  buf.write_string("  \"authority\": ")
  write_json_escaped(buf, AUTHORITATIVE_IDENTITY_PACKAGE)
  buf.write_string(",\n")
  buf.write_string("  \"digest_domain\": ")
  write_json_escaped(buf, EARS_DIGEST_DOMAIN)
  buf.write_string(",\n")
  buf.write_string("  \"digest_prefix\": ")
  write_json_escaped(buf, EARS_DIGEST_PREFIX)
  buf.write_string(",\n")
  buf.write_string("  \"vector_count\": ")
  buf.write_string(vectors.length().to_string())
  buf.write_string(",\n")
  buf.write_string("  \"vectors\": [\n")
  for i = 0; i < vectors.length(); i = i + 1 {
    let v = vectors[i]
    buf.write_string("    {\n")
    buf.write_string("      \"name\": ")
    write_json_escaped(buf, v.name)
    buf.write_string(",\n")
    buf.write_string("      \"category\": ")
    write_json_escaped(buf, v.category)
    buf.write_string(",\n")
    buf.write_string("      \"id\": ")
    write_json_escaped(buf, v.id)
    buf.write_string(",\n")
    buf.write_string("      \"title\": ")
    write_json_escaped(buf, v.title)
    buf.write_string(",\n")
    buf.write_string("      \"heading\": ")
    write_json_escaped(buf, v.heading)
    buf.write_string(",\n")
    buf.write_string("      \"uid\": ")
    write_json_escaped(buf, v.uid)
    buf.write_string(",\n")
    buf.write_string("      \"statement\": ")
    write_json_escaped(buf, v.statement)
    buf.write_string(",\n")
    buf.write_string("      \"expected_slug\": ")
    write_json_escaped(buf, v.expected_slug)
    buf.write_string(",\n")
    buf.write_string("      \"expected_digest\": ")
    write_json_escaped(buf, v.expected_digest)
    buf.write_string("\n    }")
    if i + 1 < vectors.length() {
      buf.write_char(',')
    }
    buf.write_char('\n')
  }
  buf.write_string("  ]\n")
  buf.write_string("}\n")
  buf.to_string()
}

///|
/// Return the canonical JSON document of all published conformance vectors (`Q03-02`).
pub fn published_conformance_vectors_json() -> String {
  encode_conformance_vectors_json(published_conformance_vectors())
}

///|
/// Return the exact canonical UTF-8 bytes of all published conformance vectors (`Q03-02`).
pub fn published_conformance_vectors_bytes() -> Bytes {
  @utf8.encode(published_conformance_vectors_json())
}

///|
/// Return the SHA-256 hex digest of the canonical published conformance vector UTF-8 bytes.
pub fn published_conformance_vectors_sha256() -> String {
  sha256_bytes_hex(published_conformance_vectors_bytes())
}

///|
fn j_req_nonempty_str(
  m : Map[String, Json],
  key : String,
) -> Result[String, SentenceError] {
  match m.get(key) {
    Some(String(s)) =>
      if s.is_empty() {
        Err(InvalidConformanceVectors("empty string field '" + key + "'"))
      } else {
        Ok(s)
      }
    _ => Err(InvalidConformanceVectors("missing string field '" + key + "'"))
  }
}

///|
/// Parse and validate a published conformance vectors JSON document (`Q03-02`).
/// Rejects malformed JSON, duplicate keys, wrong schema, empty vectors, missing
/// expected digest hashes, invalid UUIDv4 UIDs, or duplicate vector names.
pub fn parse_conformance_vectors_json(
  raw : String,
) -> Result[Array[EarsConformanceVector], SentenceError] {
  let parsed = @json.parse(raw, reject_duplicate_keys=true) catch {
    err => return Err(InvalidConformanceVectors("invalid JSON: " + err.to_string()))
  }
  let root = match parsed {
    Object(m) => m
    _ => return Err(InvalidConformanceVectors("root must be a JSON object"))
  }
  let schema = match j_req_nonempty_str(root, "schema") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if schema != CONFORMANCE_VECTORS_SCHEMA {
    return Err(
      InvalidConformanceVectors(
        "unexpected schema '" +
        schema +
        "', expected '" +
        CONFORMANCE_VECTORS_SCHEMA +
        "'",
      ),
    )
  }
  let authority = match j_req_nonempty_str(root, "authority") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if authority != AUTHORITATIVE_IDENTITY_PACKAGE {
    return Err(
      InvalidConformanceVectors(
        "unexpected authority '" + authority + "'",
      ),
    )
  }
  let items = match root.get("vectors") {
    Some(Array(xs)) => xs
    _ => return Err(InvalidConformanceVectors("missing 'vectors' array"))
  }
  if items.is_empty() {
    return Err(InvalidConformanceVectors("conformance vector suite is empty"))
  }
  match root.get("vector_count") {
    Some(Number(n, ..)) =>
      if n.to_int() != items.length() {
        return Err(
          InvalidConformanceVectors(
            "vector_count mismatch: header=" +
            n.to_int().to_string() +
            ", actual=" +
            items.length().to_string(),
          ),
        )
      }
    Some(_) =>
      return Err(InvalidConformanceVectors("vector_count must be an integer"))
    None => ()
  }
  let out : Array[EarsConformanceVector] = []
  let seen_names : Map[String, Bool] = Map([])
  for item in items {
    let m = match item {
      Object(obj) => obj
      _ => return Err(InvalidConformanceVectors("vector entry must be object"))
    }
    let name = match j_req_nonempty_str(m, "name") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if seen_names.get(name) is Some(true) {
      return Err(
        InvalidConformanceVectors("duplicate vector name '" + name + "'"),
      )
    }
    seen_names.set(name, true)
    let category = match j_req_nonempty_str(m, "category") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let id = match j_req_nonempty_str(m, "id") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let title = match j_req_nonempty_str(m, "title") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let heading = match j_req_nonempty_str(m, "heading") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let uid = match j_req_nonempty_str(m, "uid") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if !is_valid_uuidv4(uid) {
      return Err(InvalidUuidV4(uid))
    }
    let statement = match j_req_nonempty_str(m, "statement") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let expected_slug = match j_req_nonempty_str(m, "expected_slug") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let expected_digest = match j_req_nonempty_str(m, "expected_digest") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if !is_valid_ears_statement_digest(expected_digest) {
      return Err(InvalidEarsDigest(expected_digest))
    }
    out.push({
      name,
      category,
      id,
      title,
      heading,
      uid,
      statement,
      expected_slug,
      expected_digest,
    })
  }
  Ok(out)
}

///|
/// Verify every conformance vector against the authoritative MoonBit identity
/// functions (`uid`, DrWatt slug, and `sha256-ears-utf8-v1` digest) (`Q03-02`).
pub fn verify_conformance_vectors(
  vectors : Array[EarsConformanceVector],
) -> Result[Int, Array[String]] {
  if vectors.is_empty() {
    return Err(["conformance vector suite is empty"])
  }
  let failures : Array[String] = []
  for v in vectors {
    if !is_valid_uuidv4(v.uid) {
      failures.push(v.name + ": invalid UUIDv4 uid '" + v.uid + "'")
    }
    let got_slug = compute_drwatt_slug(v.heading)
    if got_slug != v.expected_slug {
      failures.push(
        v.name +
        ": slug mismatch got='" +
        got_slug +
        "' expected='" +
        v.expected_slug +
        "'",
      )
    }
    let got_digest = compute_ears_statement_digest(v.statement).to_string()
    if got_digest != v.expected_digest {
      failures.push(
        v.name +
        ": digest mismatch got='" +
        got_digest +
        "' expected='" +
        v.expected_digest +
        "'",
      )
    }
  }
  if failures.is_empty() {
    Ok(vectors.length())
  } else {
    Err(failures)
  }
}

///|
/// One observed vector evaluation produced by a candidate identity reader (`Q03-03`).
#derive(Debug, Eq)
pub(all) struct ReaderVectorObservation {
  vector_name : String
  observed_uid : String
  observed_slug : String
  observed_digest : String
}

///|
/// Conformance verification Receipt emitted for a candidate requirement identity
/// reader prior to pinning in `toolchain.lock` (`Q03-03`).
#derive(Debug, Eq)
pub(all) struct ReaderConformanceReceipt {
  reader_name : String
  reader_binary_sha256 : String
  vectors_sha256 : String
  verdict : String
  passed_count : Int
  total_count : Int
  failures : Array[String]
}

///|
/// Evaluate a candidate identity reader's outputs against every published
/// conformance vector and produce a typed `ReaderConformanceReceipt` (`Q03-03`).
///
/// Never trusts the caller-supplied `vectors_sha256`: always recomputes the
/// SHA-256 digest directly from the canonical UTF-8 bytes of `vectors` actually
/// exercised, binds `receipt.vectors_sha256` to that recomputed digest, and fails
/// conformance if the exercised vectors deviate from the canonical published
/// conformance corpus or disagree with the claimed `vectors_sha256`.
pub fn evaluate_reader_conformance(
  reader_name : String,
  reader_binary_sha256 : String,
  vectors : Array[EarsConformanceVector],
  vectors_sha256 : String,
  observations : Array[ReaderVectorObservation],
) -> ReaderConformanceReceipt {
  let exercised_bytes = @utf8.encode(encode_conformance_vectors_json(vectors))
  let computed_vectors_sha256 = sha256_bytes_hex(exercised_bytes)
  let published_vectors = published_conformance_vectors()
  let published_sha256 = published_conformance_vectors_sha256()
  let by_name : Map[String, ReaderVectorObservation] = Map([])
  let known_names : Map[String, Bool] = Map([])
  let failures : Array[String] = []
  if reader_name.trim().to_owned().is_empty() {
    failures.push("reader_name must be non-empty")
  }
  if !is_valid_sha256_hex(reader_binary_sha256) {
    failures.push(
      "invalid reader_binary_sha256 '" + reader_binary_sha256 + "'",
    )
  }
  if vectors.is_empty() {
    failures.push("published conformance vector list is empty")
  } else {
    match verify_conformance_vectors(vectors) {
      Ok(_) => ()
      Err(errs) =>
        for e in errs {
          failures.push("exercised vector invalid: " + e)
        }
    }
  }
  if computed_vectors_sha256 != published_sha256 || vectors != published_vectors {
    failures.push(
      "exercised vector corpus does not match canonical published corpus: computed='" +
      computed_vectors_sha256 +
      "' published='" +
      published_sha256 +
      "'",
    )
  }
  if vectors_sha256 != computed_vectors_sha256 {
    failures.push(
      "claimed vectors_sha256 '" +
      vectors_sha256 +
      "' does not match recomputed exercised corpus digest '" +
      computed_vectors_sha256 +
      "'",
    )
  }
  for v in vectors {
    known_names.set(v.name, true)
  }
  for obs in observations {
    if by_name.get(obs.vector_name) is Some(_) {
      failures.push("duplicate observation for vector '" + obs.vector_name + "'")
    } else {
      by_name.set(obs.vector_name, obs)
    }
    if !(known_names.get(obs.vector_name) is Some(true)) {
      failures.push(
        "unexpected observation for unknown vector '" + obs.vector_name + "'",
      )
    }
  }
  let mut passed = 0
  for v in vectors {
    match by_name.get(v.name) {
      None => failures.push("missing observation for vector '" + v.name + "'")
      Some(obs) => {
        let mut ok = true
        if obs.observed_uid != v.uid {
          ok = false
          failures.push(
            v.name +
            ": uid mismatch got='" +
            obs.observed_uid +
            "' expected='" +
            v.uid +
            "'",
          )
        }
        if obs.observed_slug != v.expected_slug {
          ok = false
          failures.push(
            v.name +
            ": slug mismatch got='" +
            obs.observed_slug +
            "' expected='" +
            v.expected_slug +
            "'",
          )
        }
        if obs.observed_digest != v.expected_digest {
          ok = false
          failures.push(
            v.name +
            ": digest mismatch got='" +
            obs.observed_digest +
            "' expected='" +
            v.expected_digest +
            "'",
          )
        }
        if ok {
          passed = passed + 1
        }
      }
    }
  }
  let verdict = if !vectors.is_empty() &&
    passed == vectors.length() &&
    failures.is_empty() {
    "passed"
  } else {
    "failed"
  }
  {
    reader_name,
    reader_binary_sha256,
    vectors_sha256: computed_vectors_sha256,
    verdict,
    passed_count: passed,
    total_count: vectors.length(),
    failures,
  }
}

///|
/// Evaluate a candidate identity reader directly against raw published vector
/// corpus JSON bytes (`Q03-03`), hashing the exact exercised bytes and rejecting
/// any byte-level deviation from the canonical published corpus.
pub fn evaluate_reader_conformance_corpus_bytes(
  reader_name : String,
  reader_binary_sha256 : String,
  corpus_json_bytes : Bytes,
  observations : Array[ReaderVectorObservation],
) -> Result[ReaderConformanceReceipt, SentenceError] {
  let raw_sha = sha256_bytes_hex(corpus_json_bytes)
  let raw_json = @utf8.decode(corpus_json_bytes) catch {
    _ =>
      return Err(
        InvalidConformanceVectors("invalid UTF-8 corpus bytes"),
      )
  }
  let vectors = match parse_conformance_vectors_json(raw_json) {
    Ok(vs) => vs
    Err(e) => return Err(e)
  }
  let receipt = evaluate_reader_conformance(
    reader_name,
    reader_binary_sha256,
    vectors,
    raw_sha,
    observations,
  )
  let published_bytes = published_conformance_vectors_bytes()
  let published_sha = sha256_bytes_hex(published_bytes)
  if corpus_json_bytes != published_bytes || raw_sha != published_sha {
    let failures = receipt.failures
    failures.push(
      "raw corpus bytes digest '" +
      raw_sha +
      "' does not match canonical published corpus bytes digest '" +
      published_sha +
      "'",
    )
    Ok({
      ..receipt,
      vectors_sha256: raw_sha,
      verdict: "failed",
      failures,
    })
  } else {
    Ok(receipt)
  }
}

///|
/// Toolchain lock gate enforcing passing conformance vector evidence prior to
/// pinning any requirement identity reader (`Q03-03`).
/// Always verifies against the canonical published conformance vector corpus bytes
/// (and optional `published_corpus_bytes`, `expected_reader_name`, and
/// `reader_binary_bytes`), delegating the final admission decision directly to
/// proved kernel `@proofs.q03_reader_pin_allowed`.
pub fn verify_reader_pin_gate(
  receipt : ReaderConformanceReceipt?,
  expected_vectors_sha256 : String,
  expected_reader_binary_sha256 : String,
  expected_reader_name? : String? = None,
  published_corpus_bytes? : Bytes? = None,
  reader_binary_bytes? : Bytes? = None,
) -> Result[Unit, SentenceError] {
  let canonical_vectors = published_conformance_vectors()
  let canonical_bytes = published_conformance_vectors_bytes()
  let canonical_sha = sha256_bytes_hex(canonical_bytes)
  let canonical_count = canonical_vectors.length()

  let corpus_bytes_ok = match published_corpus_bytes {
    None => true
    Some(raw) => raw == canonical_bytes && sha256_bytes_hex(raw) == canonical_sha
  }
  let reader_bytes_ok = match reader_binary_bytes {
    None => true
    Some(raw) =>
      raw.length() > 0 &&
      is_compiled_binary_magic(raw) &&
      !detect_launcher_script_bytes(raw) &&
      sha256_bytes_hex(raw) == expected_reader_binary_sha256
  }

  let (
    receipt_present,
    reader_name_matches,
    verdict_code,
    exercised_matches_published,
    expected_matches_published,
    passed_count,
    total_count,
    bin_pin_ok,
    failures_empty,
    diag_name,
    diag_verdict,
  ) = match receipt {
    None =>
      (false, false, -1, false, false, 0, 0, false, false, "<missing>", "NEEDS-RUN")
    Some(r) => {
      let vc = q03_verdict_to_code(r.verdict)
      let name_ok = !r.reader_name.trim().to_owned().is_empty() &&
        (match expected_reader_name {
          None => true
          Some(exp) =>
            !exp.trim().to_owned().is_empty() && r.reader_name == exp
        })
      let exercised_ok = is_valid_sha256_hex(r.vectors_sha256) &&
        r.vectors_sha256 == canonical_sha &&
        corpus_bytes_ok
      let expected_ok = is_valid_sha256_hex(expected_vectors_sha256) &&
        expected_vectors_sha256 == canonical_sha &&
        r.vectors_sha256 == expected_vectors_sha256 &&
        corpus_bytes_ok
      let bin_ok = is_valid_sha256_hex(expected_reader_binary_sha256) &&
        is_valid_sha256_hex(r.reader_binary_sha256) &&
        r.reader_binary_sha256 == expected_reader_binary_sha256 &&
        reader_bytes_ok
      (
        true,
        name_ok,
        vc,
        exercised_ok,
        expected_ok,
        r.passed_count,
        r.total_count,
        bin_ok,
        r.failures.is_empty(),
        r.reader_name,
        r.verdict,
      )
    }
  }

  let allowed = @proofs.q03_reader_pin_allowed(
    receipt_present,
    reader_name_matches,
    verdict_code,
    exercised_matches_published,
    expected_matches_published,
    passed_count,
    total_count,
    canonical_count,
    bin_pin_ok,
    failures_empty,
  )
  if allowed {
    Ok(())
  } else if !receipt_present {
    Err(
      ReaderConformanceRejected(
        "missing conformance vector verification Receipt prior to pinning",
      ),
    )
  } else {
    Err(
      ReaderConformanceRejected(
        "reader '" +
        diag_name +
        "' rejected prior to pinning (verdict=" +
        diag_verdict +
        ", reader_name_matches=" +
        reader_name_matches.to_string() +
        ", passed=" +
        passed_count.to_string() +
        "/" +
        total_count.to_string() +
        ", expected_vectors=" +
        canonical_count.to_string() +
        ", exercised_matches_published=" +
        exercised_matches_published.to_string() +
        ", expected_matches_published=" +
        expected_matches_published.to_string() +
        ", binary_pin_ok=" +
        bin_pin_ok.to_string() +
        ", failures_empty=" +
        failures_empty.to_string() +
        ")",
      ),
    )
  }
}
