# Primary Source: BINSEC `INSTALL.md` & `doc/sse/`

- **URL:** https://github.com/binsec/binsec/blob/master/INSTALL.md
- **Retrieved via:** `gh api`

## INSTALL.md
# Installing BINSEC from sources

The latest public revision of `binsec` is available on GitHub:
https://github.com/binsec/binsec.

#### (optional) OCaml "environment"

:information_source: **Local opam switch**
Similarly to Python's venv, `opam` offers a mechanism for isolated OCaml environments, called switches.
In particular, local switches are activated when inside the specified directory.

A local switch makes the installation of dependencies, including OCaml supported version, not impacting the system wide OCaml configuration.
*Doing so, everything installed will be readily available but only inside the BINSEC directory.*

---
If `opam` is available, using the following command will create a new OCaml switch inside the BINSEC tree.
```bash
OCAML_COMPILER=4.14.3 make switch
```
Use `OCAML_COMPILER=4.14.3 make switch-dev` to also set up editor support (`merlin` and `user-setup`).

---
If you require a local switch in a parent directory to BINSEC's, look into:
```bash
opam switch create . 4.14.3
```

:warning: You might have to load the new switch, as indicated by `opam` at the end of the creation, or after a `opam switch`.
```bash
eval $(opam env)
```

#### Dependencies

Dependencies can be automatically installed via
[*opam*](https://opam.ocaml.org/doc/Install.html).  
```bash
$ opam install dune dune-site menhir grain_dypgen ocamlgraph zarith toml mula
$ opam install bitwuzla bitwuzla-cxx z3 # optional -- for native SMT solver bindings
$ opam install unisim_archisec # optional -- for x86-64, ARMv7 and ARMv8
$ opam install curses # optional -- for real time summary window
```

##### System

- [GMP v6.1 (GNU Multi-Precision arithmetic library)](https://gmplib.org)
- [OCaml >= 4.14](https://github.com/ocaml/ocaml)

##### OCaml

- [dune >= 3.18](https://github.com/ocaml/dune)
- [menhir](https://gitlab.inria.fr/fpottier/menhir)
- [toml](https://github.com/ocaml-toml/To.ml)
- [ocamlgraph >= 1.8.5](https://github.com/backtracking/ocamlgraph)
- [zarith >= 1.4](https://github.com/ocaml/Zarith)
- *[unisim_archisec](https://github.com/binsec/unisim_archisec) (optional)*
- *[bitwuzla](https://github.com/bitwuzla/ocaml-bitwuzla) (optional)*
- *[z3](https://github.com/Z3Prover/z3) (optional)*
- *[curses](https://github.com/mbacarella/curses) (optional)*
- [odoc](https://github.com/ocaml/odoc) (*documentation*)
- [qcheck](https://github.com/c-cube/qcheck) (*test*)
- [ounit2](https://github.com/gildor478/ounit) (*test*)

## Build instructions

#### With `make`

[Makefile](Makefile) is a wrapper around `dune` build system.  
When `opam` is available, using the command `make` will automatically install the missing dependencies.

---

Run the following in order to build the `binsec` executable:
```bash
make
```
Then run the following in order to install `binsec` in the current switch:
```bash
make install
```

#### With `dune`

Make sure the above dependencies are available.

Run the following in order to build `binsec` executable:
```bash
dune build @install
```

`binsec` executable can be found in
`_build/install/default/bin`.

Run the following in order to install `binsec` in the current switch:
```bash
dune install
```
Or use it locally with:
```bash
dune exec -- binsec [...]
```

## doc/sse files
["README.md","advanced_users.md","beginners.md","exploration_board.md","exploration_board.png","fcsc_licorne.md","intermediates_1.md","intermediates_2.md","licorne","plugins_1.md","plugins_2.md","quick_merge.md","references.md","relse.md","secret-erasure.md","shadow_stack"]

## doc/sse/checkct.md (or related CT doc)
### references.md
# Symbolic Execution Reference Manual

## DBA Expression

```
      <e> ::= <cst> | <lval> | <unop> <e> | <e> <binop> <e> | <e> "?" <e> ":" <e> | "(" <e> ")"
   <lval> ::= <var> | <mem>
  <array> ::= "@" | <name>
    <mem> ::= <array> "[" <e> [["," ("<-" | "->")] "," <n>] "]"
   <unop> ::= "~" | "-" | "uext"<n> <e> | "sext"<n> <e> | <e> "{" <n> ".." <n> "}"
  <binop> ::= <boolean> | <cmp> | <arith> | <bitwize> | "::"
<boolean> ::= "!" | "&&" | "||"
    <cmp> ::= "=" | "<>" | "<"["u"] | "<s" | "<="["u"] | "<=s" | ">"["u"] | ">s" | ">="["u"] | ">=s"
  <arith> ::= "+" | "-" | "*" | "/"["u"] | "/s" | "%"["u"] | "%s" | "asr"
<bitwize> ::= "&" | "|" | "^" | "lsl" | "lsr" | "rol" | "ror"
```

#### Constant `CST`

- Boolean value (e.g. `true` or `false`)

- Numeric value
  - binary format (e.g. `0b101010`)
  - hexadecimal format (e.g. `0x2a` or `0x2A`)
  - decimal format (e.g. `42`)
  
- ASCII string (e.g. `"ASCII string"` is equivalent to `0x676e69727473204949435341`)
  - Strings are not zero-terminated by default
  - The explicit suffix `z` adds a `'\0'` at the end of the string
    (e.g. `"ASCII string"z` is equivalent to `"ASCII string\0"`)

- Symbol value (e.g. `<.text>`)

#### Variable *ident[*`<`*bit-size*`>`*]* 
(e.g. `eax` or `eax<32>`)

Names in script file are not case-sensitive. So writing `eax` or `EAX` behaves the same.

#### Memory access *array*`[`*address[[*`,`*endianness]*`,`*byte-size]*`]`

- arbitrary *array* name (e.g. `stdin`, `data`, etc.) or main memory `@`
- arbitrary *address* expression (e.g `0x4000`, `esp - 4`, etc.)
- little endian multi-byte access `<-`  
  (e.g. `@[0x4000,<-,4]` is equivalent to `@[0x4003] :: @[0x4002] :: @[0x4001] :: @[0x4000]`)
- big endian multi-byte access `->`  
  (e.g. `@[0x4000,->,4]` is equivalent to `@[0x4000] :: @[0x4001] :: @[0x4002] :: @[0x4003]`)
- *byte size* should be constant positive interger [default: 1] 

#### Parenthesis `(`*expr*`)`
(e.g. `4 * (ecx + 1)`) 

#### Arithmetic operator

- negation `-`***expr***  
  (e.g. `-eax`)

- addition ***expr*** `+` ***expr***  
  (e.g. `eax + edx`)

- substraction ***expr*** `-` ***expr***  
  (e.g. `eax - edx`)

- multiplication ***expr*** `*` ***expr***  
  (e.g. `eax * edx`)

- unsigned division ***expr*** `/`***[u]*** ***expr***  
  (e.g. `eax / edx` or `eax /u edx`)

- signed division ***expr*** `/s` ***expr***  
  (e.g. `eax /s edx`)

- unsigned remainder ***expr*** `%`***[u]*** ***expr***  
  (e.g. `eax % edx` or `eax %u edx`)
  
- signed remainder ***expr*** `%s` ***expr***  
  (e.g. `eax %s edx`)
  
- arithmetic shift ***expr*** `asr` ***expr***  
  (e.g. `eax asr edx`)

#### Boolean operator

- negation `!`***bool***  
  (e.g. `!zf`)
  
- conjonction ***bool***`&&`***bool***  
  (e.g. `zf && sf`)

- disjonction ***bool***`||`***bool***  
  (e.g. `zf || sf`)

#### Comparison operator

- equal ***expr*** `=` ***expr*** *[chainable]*  
  (e.g. `eax = edx = ecx`)
  
- distinct ***expr*** `<>` ***expr***  
  (e.g. `eax <> edx` is equivalent to `!(eax = edx)`)
  
- unsigned lower than ***expr*** `<`***[u]*** ***expr*** *[chainable]*  
  (e.g. `0 < eax < 31` or `0 <u eax <u 31`)
  
- signed lower than ***expr*** `<s` ***expr*** *[chainable]*  
  (e.g. `-31 <s eax <s 31`)
  
- unsigned lower or equal ***expr*** `<=`***[u]*** ***expr*** *[chainable]*  
  (e.g. `0 <= eax <= 31` or `0 <=u eax <=u 31`)
  
- signed lower or equal ***expr*** `<=s` ***expr*** *[chainable]*  
  (e.g. `-31 <=s eax <=s 31`)

- unsigned greater than ***expr*** `>`***[u]*** ***expr*** *[chainable]*  
  (e.g. `31 > eax > 0` or `31 >u eax >u 0`)
  
- signed greater than ***expr*** `>s` ***expr*** *[chainable]*  
  (e.g. `31 >s eax >s -31`)
  
- unsigned greater or equal ***expr*** `>=`***[u]*** ***expr*** *[chainable]*  
  (e.g. `31 >= eax >= 0` or `31 >=u eax >=u 0`)
  
- signed greater or equal ***expr*** `>=s` ***expr*** *[chainable]*  
  (e.g. `31 >=s eax >=s -31`)
  


#### Bitwize operator

- bitwize not `~`***expr***  
  (e.g. `~eax`)
  
- bitwize and ***expr*** `&` ***expr***  
  (e.g. `eax & edx`)
  
- bitwize or ***expr*** `|` ***expr***  
  (e.g. `eax | edx`)
  
- bitwize xor ***expr*** `^` ***expr***  
  (e.g. `eax ^ edx`)
  
- logical shift left ***expr*** `lsl` ***expr***  
