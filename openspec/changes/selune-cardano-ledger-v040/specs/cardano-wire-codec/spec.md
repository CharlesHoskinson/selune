# Babbage, Conway and Dijkstra CBOR

The applicable CDDL and reference acceptance rules govern semantics. Keep original spans separate from encoded output. Derive the production resource envelope from the claimed protocol-valid input space.

## ADDED Requirements

### Requirement: CL-REQ-010 Era-aware decoding

When decoding a wire object, the codec shall enforce the pinned CDDL and decoder rules for its era and protocol version.

#### Scenario: Qualified case

- **GIVEN** pinned accepted and rejected wire objects for every era/version branch
- **WHEN** the decoder reads them with the declared era and version
- **THEN** acceptance and typed decoder error class match upstream

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an object legal only in a later version is decoded under the earlier one
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-011 Set and indefinite-length rules

When reading a set or an indefinite-length item, the codec shall apply the pinned rules for tag `258`, lengths, duplicates and termination.

#### Scenario: Qualified case

- **GIVEN** historical and current tag-258 sets and indefinite-length items
- **WHEN** the same bytes are decoded under each applicable version
- **THEN** termination, duplicate policy and acceptance match the reference

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an illegal break, disallowed duplicate or version-incompatible tag is presented
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-012 Original byte spans

When accepting a wire object, the codec shall retain the original byte spans required by ledger hash preimages.

#### Scenario: Qualified case

- **GIVEN** two accepted encodings of the same value with distinct hash preimages
- **WHEN** both wire objects are decoded and their hash inputs exported
- **THEN** each span equals the corresponding original slice, including noncanonical forms that upstream accepts

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a normalized re-encoding replaces the original slice
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-013 Transaction ID preimage

When deriving a transaction ID, the codec shall compute BLAKE2b-256 over the corresponding original transaction body bytes.

#### Scenario: Qualified case

- **GIVEN** accepted nonidentical wire encodings with the same decoded body
- **WHEN** the codec derives the transaction IDs
- **THEN** each ID is the upstream BLAKE2b-256 digest of its own original body bytes

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** the codec hashes the entire transaction or re-encoded body
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-014 Script data preimage

When deriving `script_data_hash`, the codec shall reproduce the pinned preimage for redeemers, datums and the applicable language views.

#### Scenario: Qualified case

- **GIVEN** redeemers, datums and language views at a pinned protocol version
- **WHEN** the script data preimage and digest are exported
- **THEN** both match upstream for each active language view, including absent components

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** language-view order, original datum bytes or the versioned encoding is changed
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-015 New object reference encoding

When encoding newly constructed objects, the codec shall emit the pinned era's reference encoding.

#### Scenario: Qualified case

- **GIVEN** a newly built object with maps, sets and optional fields
- **WHEN** the target-era encoder serializes it
- **THEN** the resulting bytes equal the pinned encoder output

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** the encoder applies a different era's set encoding
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-016 Bounded decoder failures

If decoding fails or exceeds a configured resource limit, then the codec shall return a typed error before exposing a partial object.

#### Scenario: Qualified case

- **GIVEN** fixtures at and one unit beyond size, nesting, collection and work limits
- **WHEN** the decoder reads each fixture
- **THEN** each valid in-envelope object is returned and all out-of-envelope or malformed cases expose a typed error with no partial object

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a limit check is moved after allocation or a failed parse exposes a partial value
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-017 Wire differential matrix

The conformance runner shall compare acceptance, output bytes and hash preimages against upstream across every supported era and version branch.

#### Scenario: Qualified case

- **GIVEN** the complete era/version/object inventory and the pinned encoder and decoder
- **WHEN** the runner compares all rows
- **THEN** each expected row records both results and exact relevant bytes and preimages

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an entire era/version branch is omitted from an otherwise green report
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-018 Protocol-valid decoder envelope

The codec shall accept every object that is valid under the pinned protocol limits of the claimed scope.

#### Scenario: Qualified case

- **GIVEN** valid wire objects exercising boundary sizes, nesting depths, collection counts and work budgets admitted by the pinned protocol limits
- **WHEN** the production codec decodes each object under its declared era and protocol version
- **THEN** every protocol-valid object in the claimed scope is accepted without spurious local resource exhaustion

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a configured decoder limit rejects a wire object that upstream accepts under the pinned protocol limits
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit
