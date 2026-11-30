///|
#derive(Eq)
pub(all) enum Zone {
  Artifact
  Session
}

///|
#derive(Eq)
pub(all) enum Wire {
  Plaintext
  Key(Zone)
  Nonce(Zone)
  Ciphertext(Zone)
  Commitment(Zone)
}

///|
/// The resource ID names a declared effect. A provider must resolve aliases before admission.
pub(all) enum Primitive {
  Seal(Zone, String)
  Commit(Zone)
}

///|
pub(all) enum Protocol {
  Unit
  Identity(Wire)
  Step(Primitive)
  Seq(Protocol, Protocol)
  Tensor(Protocol, Protocol)
  Swap(Wire, Wire)
  Copy(Wire)
  Drop(Wire)
}

///|
pub(all) suberror CheckError {
  BoundaryMismatch
  ForbiddenCopy
  ForbiddenDrop
  OverlappingEffects
  TooDeep
  UnboundEffect
}

///|
#derive(Eq)
enum EffectResource {
  Declared(String)
  Bound(NonceIdentity)
}

///|
struct Checked {
  inputs : Array[Wire]
  outputs : Array[Wire]
  writes : Array[EffectResource]
}

///|
struct BoundProtocol {
  shape : Checked
}

///|
pub fn Checked::arity(self : Checked) -> (Int, Int) {
  (self.inputs.length(), self.outputs.length())
}

///|
pub fn BoundProtocol::arity(self : BoundProtocol) -> (Int, Int) {
  self.shape.arity()
}

///|
fn Wire::is_public(self : Wire) -> Bool {
  match self {
    Ciphertext(_) | Commitment(_) => true
    Plaintext | Key(_) | Nonce(_) => false
  }
}

///|
fn Primitive::signature(
  self : Primitive,
  resolve : (String) -> EffectResource raise CheckError,
) -> Checked raise CheckError {
  match self {
    Seal(zone, resource) =>
      {
        inputs: [Plaintext, Key(zone), Nonce(zone)],
        outputs: [Ciphertext(zone)],
        writes: [resolve(resource)],
      }
    Commit(zone) =>
      { inputs: [Ciphertext(zone)], outputs: [Commitment(zone)], writes: [] }
  }
}

///|
pub fn check(protocol : Protocol) -> Checked raise CheckError {
  check_at(protocol, 64, name => Declared(name))
}

///|
pub fn Provider::check_bound(
  self : Provider,
  protocol : Protocol,
) -> BoundProtocol raise CheckError {
  let shape = check_at(protocol, 64, name => match self.resolve(name) {
    Some(identity) => Bound(identity)
    None => raise UnboundEffect
  })
  { shape, }
}

///|
fn check_at(
  protocol : Protocol,
  remaining : Int,
  resolve : (String) -> EffectResource raise CheckError,
) -> Checked raise CheckError {
  if remaining == 0 {
    raise TooDeep
  }
  match protocol {
    Unit => { inputs: [], outputs: [], writes: [] }
    Identity(wire) => { inputs: [wire], outputs: [wire], writes: [] }
    Step(primitive) => primitive.signature(resolve)
    Seq(left, right) => {
      let l = check_at(left, remaining - 1, resolve)
      let r = check_at(right, remaining - 1, resolve)
      if l.outputs != r.inputs {
        raise BoundaryMismatch
      }
      { inputs: l.inputs, outputs: r.outputs, writes: l.writes + r.writes }
    }
    Tensor(left, right) => {
      let l = check_at(left, remaining - 1, resolve)
      let r = check_at(right, remaining - 1, resolve)
      for id in l.writes {
        if r.writes.contains(id) {
          raise OverlappingEffects
        }
      }
      {
        inputs: l.inputs + r.inputs,
        outputs: l.outputs + r.outputs,
        writes: l.writes + r.writes,
      }
    }
    Swap(first, second) => {
      inputs: [first, second],
      outputs: [second, first],
      writes: [],
    }
    Copy(wire) => {
      if !wire.is_public() {
        raise ForbiddenCopy
      }
      { inputs: [wire], outputs: [wire, wire], writes: [] }
    }
    Drop(wire) => {
      if !wire.is_public() {
        raise ForbiddenDrop
      }
      { inputs: [wire], outputs: [], writes: [] }
    }
  }
}

