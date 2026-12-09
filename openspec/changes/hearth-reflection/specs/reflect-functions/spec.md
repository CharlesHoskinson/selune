# Hearth reflection: dynamic functions and the function registry

## ADDED Requirements

### Requirement: HRF-104 Dynamic function call

When a dynamic function is called with an argument list that matches one of its signatures, the Hearth function reflection shall call the underlying function with the arguments in order and return its result as an owned, shared or mutable return value, or unit.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:67`, `crates/bevy_reflect/src/func/dynamic_function.rs:279`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function made from add(a: i32, b: i32) -> i32
- **WHEN** it is called with 2 and 3
- **THEN** the return value is owned 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-104
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-104 fails

### Requirement: HRF-105 Argument count mismatch

If a dynamic function is called with a number of arguments that none of its signatures accepts, then the Hearth function reflection shall return an argument count error that lists the accepted counts and the received count.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/error.rs:15`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function taking 2 arguments
- **WHEN** it is called with 1 argument and with 3 arguments
- **THEN** each call returns an argument count error with expected 2 and the received count

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-105
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-105 fails

### Requirement: HRF-106 Argument type and ownership errors

If an argument of a dynamic function call has the wrong type or the wrong ownership of owned, shared or mutable, then the Hearth function reflection shall return an argument error that names the argument index, the expected and the received type or ownership.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/args/error.rs:11`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a function taking an owned i32
- **WHEN** it is called with a shared reference to an i32 and then with an owned string
- **THEN** the calls return an invalid ownership error and an invalid type error for argument 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-106
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-106 fails

### Requirement: HRF-107 Function overloading

When a dynamic function is extended with an overload of a different signature, the Hearth function reflection shall dispatch each call to the overload whose argument types match the call arguments.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:224`, `crates/bevy_reflect/src/func/dynamic_function_internal.rs:141`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function add over i32 with an overload over f32
- **WHEN** it is called with two i32 values and with two f32 values
- **THEN** each call runs the matching overload

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-107
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-107 fails

### Requirement: HRF-108 Overload errors

If an overload with an existing signature is added to a dynamic function, or a call matches no overload, then the Hearth function reflection shall return an overload error that names the duplicate or the unmatched argument signature.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/error.rs:48`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function over i32
- **WHEN** an overload with the same signature is added, and the function is called with a string
- **THEN** the add returns a duplicate signature error and the call returns a no-overload error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-108
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-108 fails

### Requirement: HRF-109 Mutable dynamic functions

When a mutable dynamic function is called, the Hearth function reflection shall let the function change its captured state and, for a call-once, consume the function.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function_mut.rs:70`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a mutable dynamic function made from a closure that adds its argument to a captured total of 0
- **WHEN** it is called with 2 and then called once with 3
- **THEN** the captured total is 5 and the function can no longer be called

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-109
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-109 fails

### Requirement: HRF-110 Conversion into dynamic functions

When a named function or a closure is converted into a dynamic function, the Hearth function reflection shall record the function name for a named function, no name for a closure, and the argument and return types of its signature.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/into_function.rs:22`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a named function add and a closure with the same signature
- **WHEN** both are converted into dynamic functions
- **THEN** add reports its full name, the closure reports no name, and both report two i32 arguments and an i32 return

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-110
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-110 fails

### Requirement: HRF-111 Function info

The Hearth function reflection shall describe each dynamic function with a function info that holds its name, its signatures, each argument index, name, type and ownership, and its return type and ownership.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/info.rs:25`, `crates/bevy_reflect/src/func/info.rs:245`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a function fn greet(name: &String) -> String
- **WHEN** its function info is read
- **THEN** it reports one signature with argument 0 name of shared String and an owned String return

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-111
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-111 fails

### Requirement: HRF-112 Function info pretty printing

When a function info is pretty printed, the Hearth function reflection shall write each signature as a function-like text with its argument types and return type, with the name and the fn token included on request.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/info.rs:403`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the function info of add(i32, i32) -> i32
- **WHEN** it is pretty printed with name and fn token
- **THEN** the text is fn add(_: i32, _: i32) -> i32

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-112
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-112 fails

### Requirement: HRF-113 Function registry

When a function is registered under a name, the Hearth function registry shall store it, call it by that name, list it and report its count.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/registry.rs:21`, `crates/bevy_reflect/src/func/registry.rs:105`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty function registry
- **WHEN** add is registered and then called by name with 2 and 3
- **THEN** the registry holds 1 function and the call returns 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-113
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-113 fails

### Requirement: HRF-114 Function registration errors

If a function is registered under a name that is already taken, or an anonymous function is registered without a name, then the Hearth function registry shall return a registration error and keep the existing entries.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/error.rs:72`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding add
- **WHEN** another function is registered under add and a closure is registered without a name
- **THEN** both registrations return errors and the registry still holds the original add

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-114
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-114 fails

### Requirement: HRF-115 Argument lists

The Hearth function reflection shall keep argument list entries in push order, index each argument by its position, take arguments from the front and pop them from the back with typed ownership checks, and reindex the remaining arguments after a take.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/args/list.rs:39`, `crates/bevy_reflect/src/func/args/arg.rs:13`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an argument list with owned 1, shared 2 and mutable 3
- **WHEN** one argument is taken from the front and one popped from the back
- **THEN** the take yields owned 1, the pop yields mutable 3, and shared 2 now has index 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-115
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-115 fails

### Requirement: HRF-116 Argument counts

The Hearth function reflection shall represent the accepted argument counts of a function as a set of counts from 0 to the maximum count, adding, removing and testing counts idempotently and rejecting a count above the maximum with an out-of-bounds error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/args/count.rs:21`, `crates/bevy_reflect/src/func/args/count.rs:32`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty argument count set
- **WHEN** counts 1 and 3 are added twice and the maximum plus one is added
- **THEN** the set holds 1 and 3 and the last add returns an out-of-bounds error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-116
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-116 fails

### Requirement: HRF-117 Return values

The Hearth function reflection shall represent a function result as unit, owned, shared or mutable and unwrap it only as its own ownership.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/return_type.rs:9`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an owned return holding 5
- **WHEN** it is unwrapped as owned and, separately, as shared
- **THEN** the owned unwrap gives 5 and the shared unwrap fails

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-117
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-117 fails

### Requirement: HRF-118 Function debug output

When a dynamic function or a function registry is debug formatted, the Hearth function reflection shall write the function name or anonymous marker with its signatures, and for a registry each registered function.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:773`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function add over i32
- **WHEN** it is debug formatted
- **THEN** the text is DynamicFunction(fn add(_: i32, _: i32) -> i32)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-118
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-118 fails

### Requirement: HRF-119 Missing function info

If a dynamic function is built from a callback without any signature info, then the Hearth function reflection shall stop with a panic that reports the missing function info.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:663`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a callback and an empty signature list
- **WHEN** a dynamic function is built from them
- **THEN** the build panics with a missing function info message

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-119
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-119 fails

### Requirement: HRF-120 Functions as reflected values

The Hearth function reflection shall reflect a dynamic function as a value of function kind that reports its function info and can be called through the reflected value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/function.rs:38`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function stored as a reflected value
- **WHEN** its kind is read and it is called through the reflected value with 2 and 3
- **THEN** the kind is function and the call returns 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-120
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-120 fails
