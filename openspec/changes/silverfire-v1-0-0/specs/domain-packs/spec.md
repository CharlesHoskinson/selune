# Domain packs

## ADDED Requirements

### Requirement: Q10-01 Load domain pack records

The Silverfire core shall load pack gates, evidence kinds, TrustAssumption rules, Warden checks, and negative controls from silverfire-domain-pack/1 records.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A valid silverfire-domain-pack/1 record declares pack gates, evidence kinds at L2 or below, TrustAssumption rules, Warden checks, and negative controls
- **WHEN** The Silverfire core loads the domain pack record
- **THEN** The Silverfire core registers all declared gates, evidence kinds, TrustAssumption rules, Warden checks, and negative controls in the active pack registry

#### Scenario: Negative control

- **GIVEN** A pack manifest omits the silverfire-domain-pack/1 schema tag or supplies a malformed gate entry
- **WHEN** The Silverfire core attempts to load the pack manifest
- **THEN** The Silverfire core rejects the pack manifest and registers none of its gates or rules

### Requirement: Q10-02 Map pack evidence kinds to core Backends

The pack loader shall map each pack evidence kind to a core Backend.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A silverfire-domain-pack/1 record declares custom evidence kinds that reference registered core Backends
- **WHEN** The pack loader validates the domain pack record
- **THEN** Each declared pack evidence kind maps to its referenced core Backend and inherits that Backend cap

#### Scenario: Negative control

- **GIVEN** A silverfire-domain-pack/1 record declares an evidence kind targeting an unregistered Backend name
- **WHEN** The pack loader validates the domain pack record
- **THEN** The pack loader rejects the domain pack with an unmapped Backend error

### Requirement: Q10-03 Reject pack L3 evidence kinds

The pack loader shall reject a pack that adds an L3 evidence kind.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A silverfire-domain-pack/1 record declares a new evidence kind with assurance level L3
- **WHEN** The pack loader validates the domain pack record
- **THEN** The pack loader rejects the domain pack at load time and leaves the core L3 rule unchanged

#### Scenario: Negative control

- **GIVEN** A silverfire-domain-pack/1 record declares a new evidence kind at level L2 mapped to an L2 core Backend
- **WHEN** The pack loader validates the domain pack record
- **THEN** The pack loader accepts the evidence kind without raising an L3 rejection error

### Requirement: Q10-04 Reject pack Backend cap raises

The pack loader shall reject a pack that raises a Backend cap.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A silverfire-domain-pack/1 record attempts to raise an L1 core Backend cap to L2
- **WHEN** The pack loader validates the domain pack record
- **THEN** The pack loader rejects the domain pack at load time and preserves the core Backend cap

#### Scenario: Negative control

- **GIVEN** A silverfire-domain-pack/1 record keeps or lowers a core Backend cap for a domain gate
- **WHEN** The pack loader validates the domain pack record
- **THEN** The pack loader accepts the pack without raising a Backend cap violation

### Requirement: Q10-05 Reject pack floor above Backend cap

The pack loader shall reject a pack floor above the Backend cap.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A silverfire-domain-pack/1 gate sets lattice_floor to L2 while referencing a core Backend capped at L1
- **WHEN** The pack loader validates the domain pack record
- **THEN** The pack loader rejects the domain pack at load time with a floor-above-cap error

#### Scenario: Negative control

- **GIVEN** A silverfire-domain-pack/1 gate sets lattice_floor to L1 while referencing a core Backend capped at L2
- **WHEN** The pack loader validates the domain pack record
- **THEN** The pack loader accepts the gate floor configuration

### Requirement: Q10-06 Load domain rules only from packs

The core MARS checker shall load A4, A5, and domain-specific rules only from loaded packs.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** The core MARS checker runs with no domain packs loaded on a module containing domain-specific identifiers
- **WHEN** The core MARS checker inspects the module
- **THEN** The core MARS checker applies zero built-in A4 or A5 domain rules and applies them only after the owning domain pack loads

#### Scenario: Negative control

- **GIVEN** A core checker build hard-codes A4 or A5 prefix matching outside the pack loader
- **WHEN** The core isolation audit inspects checker behavior without packs loaded
- **THEN** The isolation audit detects the built-in domain rule and reports result failed

### Requirement: Q10-07 Build core engines without crypto or cardano imports

The core verification build shall compile the ct, cat, and mt engines with no crypto or cardano import.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The package manifests and source trees for silverfire_ct, silverfire_cat, and silverfire_mt declare only core dependencies
- **WHEN** The build system compiles silverfire_ct, silverfire_cat, and silverfire_mt
- **THEN** All three engines compile cleanly with zero crypto or cardano package imports in their dependency graph

#### Scenario: Negative control

- **GIVEN** A manifest for silverfire_ct adds an import of a crypto types or crypto core package
- **WHEN** The import boundary check inspects the engine dependency graph
- **THEN** The import boundary check rejects the build with result failed

### Requirement: Q10-08 Define core extension fields in MARS grammar

The core MARS grammar shall define each core x-* field.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A MARS module uses core x-* fields including x-witness.main
- **WHEN** The MARS parser parses the module against the core grammar
- **THEN** The core MARS grammar recognizes each core x-* field with its formal syntax and type

#### Scenario: Negative control

- **GIVEN** The core checker reads a core x-* field that is absent from the core MARS grammar specification
- **WHEN** The grammar completeness check compares checker-handled core fields against grammar productions
- **THEN** The completeness check reports an undefined core x-* field with result failed

### Requirement: Q10-09 Register pack extension fields with type and checking effect

When a domain pack uses an x-* field, the domain pack shall register that field with a type and a checking effect.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A domain pack references a domain x-* field in its rules
- **WHEN** The pack loader inspects the pack silverfire-domain-pack/1 record
- **THEN** The record contains an explicit registration entry naming the x-* field, its value type, and its checking effect

#### Scenario: Negative control

- **GIVEN** A domain pack registers an x-* field name without declaring its type or checking effect
- **WHEN** The pack loader validates the pack record
- **THEN** The pack loader rejects the incomplete field registration

### Requirement: Q10-10 Reject unregistered extension fields

The MARS checker shall reject an x-* field that neither the core grammar nor a loaded pack registers.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A MARS module contains an x-custom.flag field that is absent from both the core MARS grammar and all loaded domain packs
- **WHEN** The MARS checker validates the module
- **THEN** The MARS checker rejects the module with an unregistered extension-field error

#### Scenario: Negative control

- **GIVEN** A MARS module contains an x-* field defined in the core MARS grammar or registered by a loaded domain pack
- **WHEN** The MARS checker validates the module
- **THEN** The MARS checker accepts the field declaration and applies its registered type and checking effect

### Requirement: Q10-11 Register ECDSA assumption field in crypto pack

The crypto pack shall register x-ecdsa.assumption.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The crypto domain pack silverfire-domain-pack/1 record is loaded
- **WHEN** The pack loader inspects the crypto pack extension-field table
- **THEN** The table includes x-ecdsa.assumption with its declared type and checking effect

#### Scenario: Negative control

- **GIVEN** A MARS module uses x-ecdsa.assumption while the crypto pack is not loaded
- **WHEN** The MARS checker validates the module
- **THEN** The MARS checker rejects x-ecdsa.assumption as an unregistered extension field
