# Hearth remote protocol: BRP JSON-RPC methods, transports and schemas

## ADDED Requirements

### Requirement: HRF-177 JSON-RPC request handling

When the remote protocol server receives a request object with a method name, an optional id and optional params, the Hearth remote protocol server shall run the handler registered for that method and reply with a JSON-RPC 2.0 response that echoes the id and holds either the handler result or its error.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1040`, `crates/bevy_remote/src/lib.rs:1161`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a request with method world.list_resources and id 7
- **WHEN** the request is processed
- **THEN** the response has jsonrpc 2.0, id 7 and a result array

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-177
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-177 fails

### Requirement: HRF-178 Unknown methods

If a request names a method that is not registered, then the Hearth remote protocol server shall reply with error code -32601 and a message that names the method.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1398`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a request with method world.unknown
- **WHEN** the request is processed
- **THEN** the response error code is -32601

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-178
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-178 fails

### Requirement: HRF-179 Malformed requests

If a request body is not valid JSON, is not a request object or has params that do not match the method, then the Hearth remote protocol server shall reply with error code -32700, -32600 or -32602 respectively, with a null id for a request whose id cannot be read.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1392`, `crates/bevy_remote/src/lib.rs:1401`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the request body {"method": 3}
- **WHEN** the request is processed
- **THEN** the response has error code -32600 and id null

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-179
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-179 fails

### Requirement: HRF-180 Batch requests

When the remote protocol server receives a JSON array of request objects, the Hearth remote protocol server shall process each request and reply with an array holding one response per request.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1435`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a batch of a valid world.list_resources request and an unknown-method request
- **WHEN** the batch is processed
- **THEN** the reply is an array of two responses, a result and a -32601 error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-180
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-180 fails

### Requirement: HRF-181 BRP error objects

The Hearth remote protocol server shall report BRP failures as error objects with a code, a message and optional data, using -23401 for an entity not found, -23402 for a component error, -23403 for a missing component, -23404 for self reparenting, -23501 for a resource error and -23502 for a missing resource.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1304`, `crates/bevy_remote/src/lib.rs:1409`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a request world.get_components for an entity that does not exist
- **WHEN** the request is processed
- **THEN** the response error code is -23401 and the message names the entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-181
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-181 fails

### Requirement: HRF-182 Get components

When world.get_components is called with an entity and component type paths, the Hearth remote protocol server shall return the reflected values of the present components and, in non-strict mode, an errors map for absent or unreflectable components.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:45`, `crates/bevy_remote/src/builtin_methods.rs:598`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity holding Transform but not Name
- **WHEN** world.get_components asks for Transform and Name in non-strict mode
- **THEN** the result holds the Transform value and an error for Name

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-182
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-182 fails

### Requirement: HRF-183 Strict mode

If a strict-mode BRP request names a component that is absent from the entity or cannot be reflected, then the Hearth remote protocol server shall fail the whole request with a component error.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:118`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity holding Transform but not Name
- **WHEN** world.get_components asks for Transform and Name in strict mode
- **THEN** the response is an error and no component values are returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-183
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-183 fails

### Requirement: HRF-184 Query

When world.query is called, the Hearth remote protocol server shall return one row per entity that has every with component, has no without component and has every requested component, holding the entity, the values of requested and present optional components and the presence flags of any named has components.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:48`, `crates/bevy_remote/src/builtin_methods.rs:857`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** entities A with Transform and Name and B with Transform only
- **WHEN** world.query requests Transform with option Name and filter without Visibility
- **THEN** two rows are returned, A with both values and B with Transform only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-184
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-184 fails

### Requirement: HRF-185 Spawn entities

When world.spawn_entity is called with component values, the Hearth remote protocol server shall spawn an entity with those components and return its identifier.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1058`, `crates/bevy_remote/src/builtin_methods.rs:1335`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty world
- **WHEN** world.spawn_entity is called with a Transform value
- **THEN** the returned entity exists and holds the Transform

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-185
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-185 fails

### Requirement: HRF-186 Despawn entities

When world.despawn_entity is called with an entity, the Hearth remote protocol server shall despawn that entity.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1335`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a live entity E
- **WHEN** world.despawn_entity is called with E
- **THEN** E no longer exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-186
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-186 fails

### Requirement: HRF-187 Insert and remove components

When world.insert_components or world.remove_components is called for an entity, the Hearth remote protocol server shall insert the given reflected component values, including types registered for reflection only, or remove the named components.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1117`, `crates/bevy_remote/src/builtin_methods.rs:1284`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity holding Name
- **WHEN** world.insert_components inserts a reflect-only component and world.remove_components removes Name
- **THEN** the entity holds the inserted component and no Name

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-187
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-187 fails

### Requirement: HRF-188 Mutate components

When world.mutate_components is called with an entity, a component type path, a reflect path and a value, the Hearth remote protocol server shall set the element at that path of the component to the value.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1168`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity with Transform translation x = 0
- **WHEN** world.mutate_components sets path .translation.x to 5
- **THEN** the entity Transform has translation x = 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-188
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-188 fails

### Requirement: HRF-189 Reparent entities

When world.reparent_entities is called with entities and an optional parent, the Hearth remote protocol server shall make each entity a child of the given parent or, for a request without a parent, remove its parent.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1347`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** entities A and B with no parent
- **WHEN** world.reparent_entities makes B a child of A
- **THEN** B has parent A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-189
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-189 fails

### Requirement: HRF-190 Self reparent rejected

If world.reparent_entities names an entity as its own parent, then the Hearth remote protocol server shall reject the request with error code -23404.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1418`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity A
- **WHEN** world.reparent_entities makes A a child of A
- **THEN** the response error code is -23404 and A has no parent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-190
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-190 fails

### Requirement: HRF-191 List components

When world.list_components is called, the Hearth remote protocol server shall return the type paths of the reflected components on the given entity or, for a call without params, of all registered reflected components.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1378`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity holding Transform and Name
- **WHEN** world.list_components is called with that entity
- **THEN** the result lists the Transform and Name type paths

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-191
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-191 fails

### Requirement: HRF-192 Resource methods

When world.get_resources, world.insert_resources, world.remove_resources, world.mutate_resources or world.list_resources is called, the Hearth remote protocol server shall read, insert, remove, mutate by reflect path or list the registered reflected resources.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:618`, `crates/bevy_remote/src/builtin_methods.rs:1414`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registered resource Score(1)
- **WHEN** world.mutate_resources sets path .0 to 7 and world.get_resources reads Score
- **THEN** the read value is Score(7)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-192
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-192 fails

### Requirement: HRF-193 Trigger events and write messages

When world.trigger_event or world.write_message is called with a registered event or message type path and a value, the Hearth remote protocol server shall trigger the event or write the message with the reflected value, including types registered for reflection only.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1481`, `crates/bevy_remote/src/builtin_methods.rs:1519`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an observer of event Ping and a reader of message Note
- **WHEN** world.trigger_event sends Ping and world.write_message sends Note
- **THEN** the observer runs once and the reader receives one Note

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-193
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-193 fails

### Requirement: HRF-194 Watching requests

While a watching request on world.get_components+watch or world.list_components+watch is open, the Hearth remote protocol server shall send one new response for each frame in which the watched values or component set change.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:662`, `crates/bevy_remote/src/lib.rs:997`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an open world.get_components+watch request for Transform on entity E
- **WHEN** Transform of E changes in frame 2 and nothing changes in frame 3
- **THEN** one response arrives for frame 2 and none for frame 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-194
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-194 fails

### Requirement: HRF-195 Observe events remotely

While a world.observe+watch request for an event type is open, the Hearth remote protocol server shall send each triggered event of that type as a reflected value in a response.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:105`, `crates/bevy_remote/src/builtin_methods.rs:1570`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an open world.observe+watch request for event Ping
- **WHEN** Ping is triggered twice
- **THEN** two responses carry the two Ping values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-195
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-195 fails

### Requirement: HRF-196 Registry schema

When registry.schema is called, the Hearth remote protocol server shall return a JSON schema for each registered reflected type that passes the optional crate and type data filters, keyed by type path, with its kind, fields or items, reflect type data names and component or resource metadata.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1668`, `crates/bevy_remote/src/schemas/json_schema.rs:224`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registered struct Foo with fields a: i32 and b: String and component type data
- **WHEN** registry.schema is called without filters
- **THEN** the schema for Foo is an object with properties a and b, both required, and reflect types including Component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-196
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-196 fails

### Requirement: HRF-197 Schedule introspection

When schedule.list or schedule.graph is called, the Hearth remote protocol server shall return the labels of all schedules or, for one schedule, its systems, system sets, hierarchy edges, dependency edges, accessed components and conflicts, building a schedule that has not run before reading it.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1748`, `crates/bevy_remote/src/builtin_methods.rs:2361`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a schedule MySchedule that has not run, with systems f1 and f2 chained, f3 in set S1 and f4 in set S2 after S1
- **WHEN** schedule.graph is called for MySchedule
- **THEN** the result has 5 systems, 6 system sets, 6 hierarchy edges and 4 dependency edges

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-197
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-197 fails

### Requirement: HRF-198 Service discovery

When rpc.discover is called, the Hearth remote protocol server shall return an OpenRPC document listing every registered method name and the server address of each active transport.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:111`, `crates/bevy_remote/src/schemas/open_rpc.rs:14`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a server with the built-in methods and one custom method
- **WHEN** rpc.discover is called
- **THEN** the document lists all methods including the custom one

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-198
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-198 fails

### Requirement: HRF-199 Custom methods

When a method handler is registered for the main world or the render world, the Hearth remote protocol server shall route requests with that method name to the handler with exclusive world access and the request params.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:591`, `crates/bevy_remote/src/lib.rs:965`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a remote plugin with a custom method game.reset registered for the main world
- **WHEN** a game.reset request is processed
- **THEN** the handler runs once with the params and its result is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-199
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-199 fails

### Requirement: HRF-200 Request processing schedule

The Hearth remote protocol server shall process all pending remote requests in the remote-last schedule, which runs after the Last schedule in the main app and after the Render schedule in the render app, with request processing ordered before cleanup of closed watchers.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:911`, `crates/bevy_remote/src/lib.rs:917`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two requests queued during a frame
- **WHEN** the frame runs
- **THEN** both are answered after the Last schedule of that frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-200
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-200 fails

### Requirement: HRF-201 Transport channel

The Hearth remote protocol server shall accept requests from any transport through a sender and receiver channel whose messages carry the method, params and a reply channel for the responses.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1461`, `crates/bevy_remote/src/lib.rs:1468`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a test transport holding the sender
- **WHEN** it sends a world.list_resources message with a reply channel
- **THEN** the reply channel receives one response

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-201
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-201 fails

### Requirement: HRF-202 HTTP transport

Where the target is MoonBit native and the HTTP transport plugin is added, the Hearth remote protocol server shall accept JSON-RPC requests as HTTP POST bodies on address 127.0.0.1 port 15702 by default, add the configured response headers, and stream watching responses on the open connection.

Source: Bevy v0.20.1 `crates/bevy_remote/src/http.rs:113`, `crates/bevy_remote/src/http.rs:52`.

Host: native only: TCP listener and HTTP/1 via a C FFI host extern, no Jenevelle op; Bevy has none on wasm (http.rs:11).

#### Scenario: Acceptance

- **GIVEN** an app with the remote plugin and the HTTP transport plugin with header X-Test: 1
- **WHEN** a client posts a world.list_resources request to 127.0.0.1:15702
- **THEN** the client receives the JSON-RPC response with header X-Test: 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-202
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-202 fails

### Requirement: HRF-203 Render world transport port

Where the target is MoonBit native and the HTTP transport serves the render world, the Hearth remote protocol server shall listen on port 15703 by default.

Source: Bevy v0.20.1 `crates/bevy_remote/src/http.rs:57`.

Host: native only: same C FFI host extern as the HTTP transport.

#### Scenario: Acceptance

- **GIVEN** the HTTP transport plugin added for the render world
- **WHEN** the app starts
- **THEN** the server listens on port 15703

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-203
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-203 fails
