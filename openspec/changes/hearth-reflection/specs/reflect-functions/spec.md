# Hearth reflection: dynamic functions and the function registry

## ADDED Requirements

### Requirement: HRF-104 Dynamic function call

When a dynamic function is called with an argument count it accepts, the Hearth function reflection shall pass the arguments in order to the selected function and return its result as an owned, shared or mutable value, with unit as an owned unit.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:279`, `crates/bevy_reflect/src/func/dynamic_function_internal.rs:114`, `crates/bevy_reflect/src/func/reflect_fn.rs:101`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function made from add(a: i32, b: i32) -> i32
- **WHEN** it is called with owned 25 and owned 75
- **THEN** the return value is owned 100

#### Scenario: Unit result

- **GIVEN** a dynamic function made from a function that returns unit
- **WHEN** it is called with matching arguments
- **THEN** the return value is an owned unit and reports itself as unit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-104
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-104 fails

### Requirement: HRF-105 Argument count mismatch

If a dynamic function is called with an argument count that none of its signatures accepts, then the Hearth function reflection shall return an argument count mismatch error with the accepted counts and the received count, before any overload or argument check.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function_internal.rs:114`, `crates/bevy_reflect/src/func/error.rs:21`, `crates/bevy_reflect/src/func/dynamic_function.rs:280`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function made from a closure taking two i32 arguments
- **WHEN** it is called with the single argument owned 25
- **THEN** the call returns an argument count mismatch error with expected counts {2} and received 1

#### Scenario: Overloaded counts

- **GIVEN** a dynamic function taking two i32 arguments with an overload taking three i32 arguments
- **WHEN** it is called with four i32 arguments 1, 2, 3 and 4
- **THEN** the call returns an argument count mismatch error with expected counts {2, 3} and received 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-105
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-105 fails

### Requirement: HRF-106 Argument type and ownership errors

If an argument of a dynamic function call has the wrong ownership of owned, shared or mutable, or the wrong type, then the Hearth function reflection shall return an argument error that names the argument index and the expected and received ownership or type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/args/arg.rs:85`, `crates/bevy_reflect/src/func/args/arg.rs:120`, `crates/bevy_reflect/src/func/args/error.rs:11`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function made from a function taking an owned i32
- **WHEN** it is called with a shared reference to an i32 and then with an owned String
- **THEN** the first call returns an invalid ownership error with index 0, expected owned and received shared, and the second an unexpected type error with index 0, expected i32 and received the String type path

#### Scenario: Ownership checked before type

- **GIVEN** a function taking a mutable i32
- **WHEN** it is called with an owned String
- **THEN** the call returns an invalid ownership error with index 0, expected mutable and received owned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-106
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-106 fails

### Requirement: HRF-107 Function overloading

When a dynamic function with more than one signature is called, the Hearth function reflection shall dispatch the call to the overload whose argument types equal the call argument types in order, calling a single-signature function directly.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function_internal.rs:60`, `crates/bevy_reflect/src/func/dynamic_function_internal.rs:141`, `crates/bevy_reflect/src/func/dynamic_function.rs:244`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function add over i32 with an overload add over f32
- **WHEN** it is called with owned 25 and 75 as i32 and with owned 25.0 and 75.0 as f32
- **THEN** the calls return owned i32 100 and owned f32 100.0

#### Scenario: Overloads by argument count

- **GIVEN** a dynamic function add_2 over two i32 with an overload add_3 over three i32
- **WHEN** it is called with 25 and 75 and then with 25, 75 and 100
- **THEN** the calls return owned 100 and owned 200

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-107
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-107 fails

### Requirement: HRF-108 Overload errors

If an added overload repeats an existing argument signature, or an overloaded function gets unmatched argument types, then the Hearth function reflection shall return a duplicate signature error and keep the function unchanged, or a no-overload error with expected and received types.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function_internal.rs:141`, `crates/bevy_reflect/src/func/dynamic_function_internal.rs:60`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function add over i32 with an overload add over f32
- **WHEN** it is called with owned 25 and 75 as u32
- **THEN** the call returns a no-overload error with expected {(i32, i32), (f32, f32)} and received (u32, u32)

#### Scenario: Duplicate signature

- **GIVEN** a dynamic function over (i8, i16) and an overloaded function over (u8, u16) and (i8, i16)
- **WHEN** the second is added as an overload of the first with the non-panicking add
- **THEN** the add returns a duplicate signature error for (i8, i16) and the first function still has one signature and is not overloaded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-108
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-108 fails

### Requirement: HRF-109 Mutable dynamic functions

When a mutable dynamic function is called, or called once, the Hearth function reflection shall validate the arguments as for a dynamic function and run the selected function with write access to its captured state.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function_mut.rs:236`, `crates/bevy_reflect/src/func/dynamic_function_mut.rs:270`, `crates/bevy_reflect/src/func/dynamic_function_mut.rs:407`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a mutable dynamic function made from a closure that sets a captured total to a + b and returns it, with total 0
- **WHEN** it is called with 25 and 75
- **THEN** the call returns owned 100 and the captured total is 100

#### Scenario: Call once

- **GIVEN** a mutable dynamic function made from a closure that adds its argument to a captured count of 0
- **WHEN** it is called once with 5
- **THEN** the call succeeds and the count is 5

#### Scenario: Count mismatch on call once

- **GIVEN** a mutable dynamic function taking two i32 arguments
- **WHEN** it is called once with the single argument 25
- **THEN** the call returns an argument count mismatch error with expected {2} and received 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-109
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-109 fails

### Requirement: HRF-110 Conversion into dynamic functions

When a named function, a closure or a function pointer is converted into a dynamic function, the Hearth function reflection shall record the full name of a named function, no name for a closure or function pointer, and the type and ownership of each argument and of the return value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/into_function.rs:31`, `crates/bevy_reflect/src/func/info.rs:737`, `crates/bevy_reflect/src/func/info.rs:776`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a named function add(a: i32, b: i32) -> i32, a closure with the same signature and add cast to a function pointer
- **WHEN** all three are converted into dynamic functions
- **THEN** add reports its full path name ending in add, the closure and the function pointer report no name, and each reports two owned i32 arguments and an owned i32 return

#### Scenario: Closure returning unit

- **GIVEN** a closure that assigns a + b to a captured total
- **WHEN** its function info is read
- **THEN** it reports no name, two i32 arguments and a unit return

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-110
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-110 fails

### Requirement: HRF-111 Function info

The Hearth function reflection shall describe each dynamic function with a function info holding an optional name, its accepted argument counts and its signatures, each with an optional name, each argument index, optional name, type and ownership, and the return type and ownership.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/info.rs:25`, `crates/bevy_reflect/src/func/info.rs:245`, `crates/bevy_reflect/src/func/args/info.rs:32`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a function greet(name: &String) -> String converted into a dynamic function
- **WHEN** its function info is read
- **THEN** it reports one signature whose argument 0 has no name, the shared String type and shared ownership, and an owned String return

#### Scenario: Overloaded counts

- **GIVEN** a dynamic function over two i32 arguments with an overload over three i32 arguments
- **WHEN** its function info is read
- **THEN** it reports two signatures, is overloaded, and its accepted argument counts are {2, 3}

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-111
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-111 fails

### Requirement: HRF-112 Function info pretty printing

When a function info is pretty printed, the Hearth function reflection shall write each signature as its argument list and return type, with an underscore for a missing name, the fn token and name each added on request, and an overloaded function as a set of signatures.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/info.rs:433`, `crates/bevy_reflect/src/func/info.rs:511`, `crates/bevy_reflect/src/func/info.rs:832`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the function info of add(i32, i32) -> i32 named add
- **WHEN** it is pretty printed plain, with the fn token, with the name, and with both
- **THEN** the texts are (_: i32, _: i32) -> i32, fn(_: i32, _: i32) -> i32, add(_: i32, _: i32) -> i32 and fn add(_: i32, _: i32) -> i32

#### Scenario: Overloaded set

- **GIVEN** the function info of add over i32 with an overload over f32, named add
- **WHEN** it is pretty printed with the fn token and the name
- **THEN** the text is fn add {(_: i32, _: i32) -> i32, (_: f32, _: f32) -> f32}

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-112
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-112 fails

### Requirement: HRF-113 Function registry

When a function is registered, the Hearth function registry shall store it under its own name or a given name, return, call and test it by that name, list all functions and report their count, and give no result for an unregistered name.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/registry.rs:105`, `crates/bevy_reflect/src/func/registry.rs:200`, `crates/bevy_reflect/src/func/registry.rs:295`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty function registry
- **WHEN** add(a: i32, b: i32) -> i32 is registered and then called by its full path name with 25 and 75
- **THEN** the registry holds 1 function and the call returns owned 100

#### Scenario: Given name and unknown name

- **GIVEN** an empty function registry
- **WHEN** a closure returning 123 is registered with the name foo and the registry is called with the name bar
- **THEN** calling foo returns owned 123, contains foo is true, and the call to bar gives no result

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-113
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-113 fails

### Requirement: HRF-114 Function registration errors

If a function is registered under a name that is already taken, or a function without a name is registered, then the Hearth function registry shall return a duplicate name error or a missing name error and keep the existing entries.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/registry.rs:105`, `crates/bevy_reflect/src/func/error.rs:72`, `crates/bevy_reflect/src/func/registry.rs:432`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding foo that returns 123
- **WHEN** bar that returns 321 is registered under the name of foo, and a closure is registered without a name
- **THEN** the first registration returns a duplicate name error, the second a missing name error, the registry holds 1 function and calling foo returns 123

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-114
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-114 fails

### Requirement: HRF-115 Argument lists

The Hearth function reflection shall keep argument list entries in push order indexed by position, take from the front and pop from the back with typed checks, return an empty list error for an empty list, and renumber remaining arguments from 0 at the next push after a take.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/args/list.rs:61`, `crates/bevy_reflect/src/func/args/list.rs:150`, `crates/bevy_reflect/src/func/args/list.rs:242`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an argument list with owned 1, shared 2 and mutable 3
- **WHEN** one argument is taken from the front, one popped from the back, and owned 4 is then pushed
- **THEN** the take yields owned 1, the pop yields mutable 3, shared 2 keeps index 1 until the push, and after the push shared 2 has index 0 and owned 4 has index 1

#### Scenario: Empty list

- **GIVEN** an empty argument list
- **WHEN** an argument is taken and an argument is popped
- **THEN** both return an empty argument list error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-115
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-115 fails

### Requirement: HRF-116 Argument counts

The Hearth function reflection shall represent accepted argument counts as a set of counts from 0 to 63, adding and removing counts idempotently, returning an out-of-bounds error for a count above 63 on create, add or remove, and reporting every stored count as contained and a count above 63 as not contained on every target.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/args/count.rs:60`, `crates/bevy_reflect/src/func/args/count.rs:93`, `crates/bevy_reflect/src/func/args/count.rs:128`.
Deviation from Bevy v0.20.1: contains bounds the count by usize::BITS, so on 32-bit targets a stored count from 32 to 63 reports false, contradicting the documented maximum of 63; Hearth checks against 63 on every target, citing `crates/bevy_reflect/src/func/args/count.rs:94` and `crates/bevy_reflect/src/func/args/count.rs:11`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty argument count set
- **WHEN** 3 is added twice, 5 and 7 are added, 9 is removed, and 64 is added and removed
- **THEN** the set has length 3, iterates 3, 5, 7 in order, and the adding and removing of 64 each return an out-of-bounds error for 64

#### Scenario: Out of range contains

- **GIVEN** an empty argument count set
- **WHEN** it is tested for 64
- **THEN** the test reports false and no error is returned

#### Scenario: High stored count

- **GIVEN** an argument count set holding 40, on native and on wasm-gc
- **WHEN** it is tested for 40
- **THEN** the test reports true on both targets

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-116
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-116 fails

### Requirement: HRF-117 Return values

The Hearth function reflection shall represent a function result as owned, shared or mutable, with unit as an owned unit value, report unit only for an owned unit, and panic on an unwrap as an ownership the result does not hold.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/return_type.rs:22`, `crates/bevy_reflect/src/func/return_type.rs:27`, `crates/bevy_reflect/src/func/return_type.rs:39`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an owned return holding 5
- **WHEN** it is unwrapped as owned and, separately, as shared
- **THEN** the owned unwrap gives 5 and the shared unwrap panics with expected reference value

#### Scenario: Unit

- **GIVEN** a unit return
- **WHEN** it is tested for unit
- **THEN** it reports unit and unwraps as owned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-117
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-117 fails

### Requirement: HRF-118 Function debug output

When a dynamic function or a function registry is debug formatted, the Hearth function reflection shall write the function pretty printed with fn token and name inside a DynamicFunction or DynamicFunctionMut wrapper, and a registry as the set of its functions.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:458`, `crates/bevy_reflect/src/func/dynamic_function_internal.rs:176`, `crates/bevy_reflect/src/func/registry.rs:331`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function made from a closure over two i32 returning i32
- **WHEN** it is debug formatted
- **THEN** the text is DynamicFunction(fn _(_: i32, _: i32) -> i32), with an underscore for the missing name

#### Scenario: Overloaded and registry

- **GIVEN** add over i32 with an overload over f32 named add, and a registry holding foo() -> i32 registered as foo
- **WHEN** both are debug formatted
- **THEN** the texts are DynamicFunction(fn add {(_: i32, _: i32) -> i32, (_: f32, _: f32) -> f32}) and {DynamicFunction(fn foo() -> i32)}

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-118
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-118 fails

### Requirement: HRF-119 Missing function info

If a dynamic function is built from a callback without any signature info, then the Hearth function reflection shall stop with a panic that reports the missing signature error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:109`, `crates/bevy_reflect/src/func/info.rs:54`, `crates/bevy_reflect/src/func/dynamic_function_mut.rs:99`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a callback and an empty signature list
- **WHEN** a dynamic function is built from them
- **THEN** the build panics with a message naming MissingSignature

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-119
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-119 fails

### Requirement: HRF-120 Functions as reflected values

The Hearth function reflection shall reflect a dynamic function as a value of function kind that reports its name and function info, can be called through the reflected value, and on apply takes another function value or returns a mismatched types error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:357`, `crates/bevy_reflect/src/func/dynamic_function.rs:395`, `crates/bevy_reflect/src/func/dynamic_function.rs:408`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic function add over two i32 stored as a reflected value
- **WHEN** its kind is read and it is called through the reflected value with 25 and 75
- **THEN** the kind is function and the call returns owned 100

#### Scenario: Apply

- **GIVEN** a reflected dynamic function made from a closure that adds two i32
- **WHEN** a closure that multiplies two i32 is applied to it and it is called with 5 and 5
- **THEN** the call returns owned 25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-120
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-120 fails

### Requirement: HRF-229 Function registration overwrite

When a function is registered with overwrite, the Hearth function registry shall store it under its own name or a given name, replacing and returning any function already stored under that name, and return a missing name error for a function without a name.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/registry.rs:233`, `crates/bevy_reflect/src/func/registry.rs:268`, `crates/bevy_reflect/src/func/registry.rs:459`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding foo that returns 123
- **WHEN** bar that returns 321 is registered with overwrite under the name of foo
- **THEN** the overwrite returns the previous foo, the registry holds 1 function and calling the name returns owned 321

#### Scenario: Unnamed closure

- **GIVEN** an empty function registry
- **WHEN** a closure returning 123 is registered with overwrite without a name
- **THEN** the overwrite returns a missing name error and the registry stays empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-229
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-229 fails

### Requirement: HRF-230 Too many function arguments

If function info is built from a signature list that holds a signature with more than 63 arguments, then the Hearth function reflection shall return a too-many-arguments error whose message names that signature and the maximum of 63.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/info.rs:56`, `crates/bevy_reflect/src/func/info.rs:65`, `crates/bevy_reflect/src/func/error.rs:60`.
Deviation from Bevy v0.20.1: the error message passes the literal 0 instead of the signature field, so it prints argument signature `0`; Hearth prints the signature, citing `crates/bevy_reflect/src/func/error.rs:60` and `crates/bevy_reflect/src/func/error.rs:62`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a signature list whose first signature takes 64 i32 arguments
- **WHEN** function info is built from it
- **THEN** the build returns a too-many-arguments error holding that 64-argument signature, and its message shows that signature and max 63

#### Scenario: Overload over the limit

- **GIVEN** a signature list of one signature taking two i32 arguments and a second taking 64 i32 arguments
- **WHEN** function info is built from it
- **THEN** the build returns a too-many-arguments error holding the second signature

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-230
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-230 fails
