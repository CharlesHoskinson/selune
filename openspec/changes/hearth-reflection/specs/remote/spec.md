# Hearth remote protocol: BRP JSON-RPC methods, transports and schemas

## ADDED Requirements

### Requirement: HRF-177 JSON-RPC request handling

When the remote protocol server receives a request object with jsonrpc 2.0, a method name and an optional id and params, the Hearth remote protocol server shall run the handler registered for that method with the params and reply with a jsonrpc 2.0 response holding its result or error and echoing any non-null id.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1145`, `crates/bevy_remote/src/lib.rs:1501`, `crates/bevy_remote/src/lib.rs:1171`, `crates/bevy_remote/src/http.rs:386`, `crates/bevy_remote/src/lib.rs:1611`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a request with jsonrpc 2.0, method world.list_resources and id 7
- **WHEN** the request is processed
- **THEN** the response has jsonrpc 2.0, id 7 and a result array of type paths

#### Scenario: Request without id

- **GIVEN** a request with jsonrpc 2.0 and method world.list_resources and no id
- **WHEN** the request is processed
- **THEN** the response has a result and no id member

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-177
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-177 fails

### Requirement: HRF-178 Unknown methods

If a request names a method that is not registered in the receiving world, then the Hearth remote protocol server shall reply with error code -32601 and a message naming the method and go on processing the later requests queued in the same frame.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1490`, `crates/bevy_remote/src/lib.rs:1496`.

Deviation from Bevy v0.20.1: Bevy returns from the drain loop after an unknown method, so later queued requests wait for the next frame, contrary to its documentation that the system drains the mailbox every frame, citing `crates/bevy_remote/src/lib.rs:1465` and `crates/bevy_remote/src/lib.rs:1496`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a request with method world.unknown
- **WHEN** the request is processed
- **THEN** the response error code is -32601 and the message names world.unknown

#### Scenario: Requests queued behind an unknown method

- **GIVEN** requests world.unknown and then world.list_resources queued in the same frame
- **WHEN** the frame runs
- **THEN** both replies are sent in that frame, the -32601 error first and then the world.list_resources result

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-178
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-178 fails

### Requirement: HRF-179 Malformed requests

If a request body is not valid JSON, a request entry is not a valid request object, or a handler cannot parse its params, then the Hearth remote protocol server shall reply with error code -32700, -32600 or -32602 respectively, echoing the id member of an invalid entry object as sent and omitting the id for an unparseable body.

Source: Bevy v0.20.1 `crates/bevy_remote/src/http.rs:344`, `crates/bevy_remote/src/http.rs:391`, `crates/bevy_remote/src/http.rs:395`, `crates/bevy_remote/src/lib.rs:1145`, `crates/bevy_remote/src/builtin_methods.rs:577`, `crates/bevy_remote/src/builtin_methods.rs:586`.

Deviation from Bevy v0.20.1: Bevy answers a body that is not valid JSON with INVALID_REQUEST -32600, although its error code table documents PARSE_ERROR -32700 as the code for invalid JSON and never uses it, citing `crates/bevy_remote/src/http.rs:344` and `crates/bevy_remote/src/lib.rs:1391`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the request body {"method": 3}
- **WHEN** the request is processed
- **THEN** the response has error code -32600 and no id member

#### Scenario: Invalid JSON body

- **GIVEN** a request body that is not valid JSON
- **WHEN** the request is processed
- **THEN** the response has error code -32700 and no id member

#### Scenario: Wrong jsonrpc version keeps the id

- **GIVEN** a request with jsonrpc 1.0, method world.list_resources and id 4
- **WHEN** the request is processed
- **THEN** the response has error code -32600 and id 4

#### Scenario: Missing params

- **GIVEN** a request with method world.get_components and no params
- **WHEN** the request is processed
- **THEN** the response has error code -32602 and the message Params not provided

#### Scenario: Invalid entry with a null id

- **GIVEN** the request body {"jsonrpc": "2.0", "id": null}
- **WHEN** the request is processed
- **THEN** the response has error code -32600 and id null

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-179
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-179 fails

### Requirement: HRF-180 Batch requests

When the remote protocol server receives a JSON array of request entries, the Hearth remote protocol server shall process the entries in order and reply with an array holding one response per entry, answering any watching method entry with error code -32600 because streaming is not allowed in a batch.

Source: Bevy v0.20.1 `crates/bevy_remote/src/http.rs:322`, `crates/bevy_remote/src/http.rs:330`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a batch of a valid world.list_resources request and an unknown-method request
- **WHEN** the batch is processed
- **THEN** the reply is an array of two responses, a result and a -32601 error

#### Scenario: Watching method in a batch

- **GIVEN** a batch holding one world.get_components+watch request with id 3
- **WHEN** the batch is processed
- **THEN** the reply array holds one response with id 3 and error code -32600

#### Scenario: Empty batch

- **GIVEN** the request body []
- **WHEN** the batch is processed
- **THEN** the reply is an empty array

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-180
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-180 fails

### Requirement: HRF-181 BRP error objects

The Hearth remote protocol server shall report BRP failures as error objects with a code, a message and optional data, using -23401 for an entity not found, -23402 for a component error, -23403 for a missing component, -23404 for self reparenting, -23501 for a resource error and -23502 for a missing resource.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1317`, `crates/bevy_remote/src/lib.rs:1327`, `crates/bevy_remote/src/lib.rs:1347`, `crates/bevy_remote/src/lib.rs:1377`.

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

When world.get_components is called with an entity and component type paths, the Hearth remote protocol server shall return, in non-strict mode, a components map of the present reflected values and an errors map for unknown, unreflectable or absent components, or, in strict mode, the components map alone, and fail with -23401 for a missing entity.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:598`, `crates/bevy_remote/src/builtin_methods.rs:761`, `crates/bevy_remote/src/builtin_methods.rs:801`, `crates/bevy_remote/src/builtin_methods.rs:1803`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity holding Transform but not Name
- **WHEN** world.get_components asks for Transform and Name in non-strict mode
- **THEN** the result components map holds the Transform value and the errors map holds an error with code -23403 for Name

#### Scenario: Missing entity

- **GIVEN** an entity id that does not exist
- **WHEN** world.get_components is called for it
- **THEN** the response error code is -23401

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-182
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-182 fails

### Requirement: HRF-183 Strict mode

If a strict-mode world.get_components or world.query request names a component type it cannot resolve or, for world.get_components, a component absent from the entity, then the Hearth remote protocol server shall fail the whole request with error code -23402 or -23403 respectively.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:787`, `crates/bevy_remote/src/builtin_methods.rs:807`, `crates/bevy_remote/src/builtin_methods.rs:1844`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity holding Transform but not Name
- **WHEN** world.get_components asks for Transform and Name in strict mode
- **THEN** the response error code is -23403 and no component values are returned

#### Scenario: Strict query with an unknown type

- **GIVEN** a world with entities holding Transform
- **WHEN** world.query requests Transform with option game::Unknown in strict mode
- **THEN** the response error code is -23402

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-183
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-183 fails

### Requirement: HRF-184 Query

When world.query is called, the Hearth remote protocol server shall return one row per entity that has every requested and with component and no without component, holding the entity, the reflected values of requested and present optional components and a presence flag per has component, with no rows in non-strict mode for an unregistered requested or with type.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:857`, `crates/bevy_remote/src/builtin_methods.rs:913`, `crates/bevy_remote/src/builtin_methods.rs:963`, `crates/bevy_remote/src/builtin_methods.rs:1863`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** entities A with Transform and Name and B with Transform only
- **WHEN** world.query requests Transform with option Name and filter without Visibility
- **THEN** two rows are returned, A with both values and B with Transform only

#### Scenario: Unregistered with type in non-strict mode

- **GIVEN** entities A and B holding Transform
- **WHEN** world.query requests Transform with filter with game::Unknown in non-strict mode
- **THEN** the result is an empty array

#### Scenario: Has flags

- **GIVEN** entity A with Transform and Name and entity B with Transform only
- **WHEN** world.query requests Transform with has Name
- **THEN** row A has Name true and row B has Name false

#### Scenario: Option all

- **GIVEN** entity A with Transform and Name, both registered with component reflection data
- **WHEN** world.query requests Transform with option all
- **THEN** the row for A holds both the Transform and the Name values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-184
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-184 fails

### Requirement: HRF-185 Spawn entities

When world.spawn_entity is called with component values, the Hearth remote protocol server shall deserialize every value before spawning one entity with those components and return its identifier, spawning nothing and failing with -23402 for an unknown type path, an invalid value or a type without component or bundle reflection data.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1058`, `crates/bevy_remote/src/builtin_methods.rs:1068`, `crates/bevy_remote/src/builtin_methods.rs:1070`, `crates/bevy_remote/src/builtin_methods.rs:1908`.

Deviation from Bevy v0.20.1: for a registered type without component or bundle reflection data Bevy spawns an empty entity and then panics in insert_reflect, terminating the process, citing `crates/bevy_remote/src/builtin_methods.rs:1070` and `crates/bevy_ecs/src/reflect/entity_commands.rs:376`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty world
- **WHEN** world.spawn_entity is called with a Transform value
- **THEN** the result holds the new entity id and that entity holds the Transform

#### Scenario: Unknown component type

- **GIVEN** an empty world
- **WHEN** world.spawn_entity is called with a value for game::Unknown
- **THEN** the response error code is -23402 and no entity is spawned

#### Scenario: Type without component reflection

- **GIVEN** an empty world and a type game::Settings registered for reflection without component or bundle reflection data
- **WHEN** world.spawn_entity is called with a value for game::Settings
- **THEN** the response error code is -23402 and no entity is spawned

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

#### Scenario: Missing entity

- **GIVEN** an entity id that does not exist
- **WHEN** world.despawn_entity is called with it
- **THEN** the response error code is -23401

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-186
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-186 fails

### Requirement: HRF-187 Insert and remove components

When world.insert_components or world.remove_components is called for an entity, the Hearth remote protocol server shall insert the given reflected component values, including types registered for reflection only, or remove the named components, failing with -23402 and changing nothing for a value whose type has no component or bundle reflection data.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1117`, `crates/bevy_remote/src/builtin_methods.rs:1284`.

Deviation from Bevy v0.20.1: for a registered type without component or bundle reflection data Bevy panics in insert_reflect, terminating the process, citing `crates/bevy_remote/src/builtin_methods.rs:1129` and `crates/bevy_ecs/src/reflect/entity_commands.rs:376`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity holding Name
- **WHEN** world.insert_components inserts a reflect-only component and world.remove_components removes Name
- **THEN** the entity holds the inserted component and no Name

#### Scenario: Unregistered type on remove

- **GIVEN** an entity holding Name
- **WHEN** world.remove_components names Name and game::Unknown
- **THEN** the response error code is -23402 and the entity still holds Name

#### Scenario: Insert a type without component reflection

- **GIVEN** an entity holding Name and a type game::Settings registered for reflection without component or bundle reflection data
- **WHEN** world.insert_components inserts a value for game::Settings
- **THEN** the response error code is -23402 and the entity holds only Name

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-187
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-187 fails

### Requirement: HRF-188 Mutate components

When world.mutate_components is called with an entity, a component type path, a reflect path and a value, the Hearth remote protocol server shall set the element at that path of the component to the value, failing with -23401 for a missing entity.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1168`, `crates/bevy_remote/src/builtin_methods.rs:1194`, `crates/bevy_remote/src/builtin_methods.rs:1219`.

Deviation from Bevy v0.20.1: Bevy calls world.entity_mut for the target entity, which panics for a missing entity and terminates the process, citing `crates/bevy_remote/src/builtin_methods.rs:1194`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity with Transform translation x = 0
- **WHEN** world.mutate_components sets path .translation.x to 5
- **THEN** the entity Transform has translation x = 5

#### Scenario: Component absent from the entity

- **GIVEN** an entity without Transform
- **WHEN** world.mutate_components sets path .translation.x of Transform to 5
- **THEN** the response error code is -23402

#### Scenario: Missing entity

- **GIVEN** an entity id that does not exist
- **WHEN** world.mutate_components sets path .translation.x of Transform to 5 on it
- **THEN** the response error code is -23401

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-188
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-188 fails

### Requirement: HRF-189 Reparent entities

When world.reparent_entities is called with entities and an optional parent, the Hearth remote protocol server shall make each entity a child of the given parent or, for a request without a parent, remove its parent, failing with -23401 for a missing parent or a missing listed entity.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1347`, `crates/bevy_remote/src/builtin_methods.rs:1359`, `crates/bevy_remote/src/builtin_methods.rs:1370`.

Deviation from Bevy v0.20.1: with a parent given, Bevy calls add_child for each listed entity, which panics for a missing entity and terminates the process, citing `crates/bevy_remote/src/builtin_methods.rs:1364` and `crates/bevy_ecs/src/relationship/related_methods.rs:46`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** entities A and B with no parent
- **WHEN** world.reparent_entities makes B a child of A
- **THEN** B has parent A

#### Scenario: Remove parent

- **GIVEN** entity B a child of A
- **WHEN** world.reparent_entities is called with B and no parent
- **THEN** B has no parent

#### Scenario: Missing parent

- **GIVEN** entity B and a parent id that does not exist
- **WHEN** world.reparent_entities is called with B and that parent
- **THEN** the response error code is -23401

#### Scenario: Missing listed entity

- **GIVEN** entity A and an entity id that does not exist
- **WHEN** world.reparent_entities is called with that id and parent A
- **THEN** the response error code is -23401

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-189
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-189 fails

### Requirement: HRF-190 Self reparent rejected

If world.reparent_entities lists the parent among the entities to reparent, then the Hearth remote protocol server shall reject the request with error code -23404 on reaching that entity, leaving the entities listed before it reparented.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1361`, `crates/bevy_remote/src/builtin_methods.rs:1362`, `crates/bevy_remote/src/lib.rs:1377`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity A
- **WHEN** world.reparent_entities makes A a child of A
- **THEN** the response error code is -23404 and A has no parent

#### Scenario: Earlier entities stay reparented

- **GIVEN** entities A and B with no parent
- **WHEN** world.reparent_entities is called with entities B then A and parent A
- **THEN** the response error code is -23404 and B has parent A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-190
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-190 fails

### Requirement: HRF-191 List components

When world.list_components is called, the Hearth remote protocol server shall return the sorted names of all components on the given entity, reflected or not, or, for a call without params, the sorted type paths of all types registered with component reflection data, failing with -23401 for a missing entity.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1378`, `crates/bevy_remote/src/builtin_methods.rs:1394`, `crates/bevy_remote/src/builtin_methods.rs:1408`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity holding Transform and Name
- **WHEN** world.list_components is called with that entity
- **THEN** the result lists the Transform and Name type paths

#### Scenario: Without params

- **GIVEN** a registry with reflected components Name and Transform
- **WHEN** world.list_components is called without params
- **THEN** the result lists their type paths in sorted order

#### Scenario: Missing entity

- **GIVEN** an entity id that does not exist
- **WHEN** world.list_components is called with it
- **THEN** the response error code is -23401

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-191
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-191 fails

### Requirement: HRF-192 Resource methods

When world.get_resources, world.insert_resources, world.remove_resources, world.mutate_resources or world.list_resources is called, the Hearth remote protocol server shall read, insert, remove, mutate by reflect path or list the registered reflected resources.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:618`, `crates/bevy_remote/src/builtin_methods.rs:1136`, `crates/bevy_remote/src/builtin_methods.rs:1229`, `crates/bevy_remote/src/builtin_methods.rs:1313`, `crates/bevy_remote/src/builtin_methods.rs:1414`, `crates/bevy_remote/src/builtin_methods.rs:2006`.

Known Bevy quirk: a registered resource that was never inserted gives RESOURCE_ERROR -23501 rather than RESOURCE_NOT_PRESENT -23502 for get, mutate and remove, and world.insert_resources fails with -23501 for a resource type never initialized in the world, `crates/bevy_remote/src/builtin_methods.rs:2016`, `crates/bevy_remote/src/builtin_methods.rs:2020`, `crates/bevy_remote/src/builtin_methods.rs:1157`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registered resource Score(1)
- **WHEN** world.mutate_resources sets path .0 to 7 and world.get_resources reads Score
- **THEN** the read value is Score(7)

#### Scenario: Unknown resource type

- **GIVEN** no type registered at path game::Missing
- **WHEN** world.get_resources reads game::Missing
- **THEN** the response error code is -23501

#### Scenario: Resource never inserted

- **GIVEN** a registered reflected resource Score that was never inserted into the world
- **WHEN** world.get_resources reads Score
- **THEN** the response error code is -23501

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-192
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-192 fails

### Requirement: HRF-193 Trigger events and write messages

When world.trigger_event or world.write_message is called with a registered event or message type path and a value, the Hearth remote protocol server shall trigger the event or write the message with the reflected value, including types registered for reflection only.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1481`, `crates/bevy_remote/src/builtin_methods.rs:1519`, `crates/bevy_remote/src/builtin_methods.rs:2092`, `crates/bevy_remote/src/builtin_methods.rs:2176`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an observer of event Ping and a reader of message Note
- **WHEN** world.trigger_event sends Ping and world.write_message sends Note
- **THEN** the observer runs once and the reader receives one Note

#### Scenario: Unknown event type

- **GIVEN** no type registered at path game::Missing
- **WHEN** world.trigger_event sends game::Missing
- **THEN** the response error code is -23501

#### Scenario: Omitted value

- **GIVEN** a registered reflect-only unit event Pass with an observer
- **WHEN** world.trigger_event sends Pass with no value
- **THEN** the observer runs once and the response result is null

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-193
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-193 fails

### Requirement: HRF-194 Watching requests

While a world.get_components+watch or world.list_components+watch request is open, the Hearth remote protocol server shall send one response in each frame in which watched components were added, changed or removed on the entity, or for list watching added or removed, holding only those components, and no response in other frames.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:662`, `crates/bevy_remote/src/builtin_methods.rs:730`, `crates/bevy_remote/src/builtin_methods.rs:1435`, `crates/bevy_remote/src/builtin_methods.rs:1449`, `crates/bevy_remote/src/lib.rs:1527`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an open world.get_components+watch request for Transform on entity E
- **WHEN** Transform of E changes in frame 2 and nothing changes in frame 3
- **THEN** one response arrives for frame 2 and none for frame 3

#### Scenario: List watching ignores value changes

- **GIVEN** an open world.list_components+watch request on entity E
- **WHEN** Name is inserted on E in frame 2 and Transform of E changes in frame 3
- **THEN** frame 2 sends a response with Name in added and frame 3 sends none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-194
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-194 fails

### Requirement: HRF-195 Observe events remotely

While a world.observe+watch request for an event type is open, the Hearth remote protocol server shall send, in each frame in which events of that type were captured since the previous poll, one response holding an array of their reflected values, the observer being registered on the first poll and scoped to an optional named entity.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1570`, `crates/bevy_remote/src/builtin_methods.rs:1630`, `crates/bevy_remote/src/builtin_methods.rs:1654`, `crates/bevy_remote/src/builtin_methods.rs:2123`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an open world.observe+watch request for event Ping whose observer is registered
- **WHEN** Ping is triggered twice with values 1 and 2 in one frame
- **THEN** one response carries an array of the two Ping values

#### Scenario: No events captured

- **GIVEN** an open world.observe+watch request for event Ping whose observer is registered
- **WHEN** a frame runs without Ping being triggered
- **THEN** no response is sent for that frame

#### Scenario: Unknown event type

- **GIVEN** no type registered at path game::Missing
- **WHEN** world.observe+watch is requested for game::Missing
- **THEN** an error response with code -23501 is sent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-195
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-195 fails

### Requirement: HRF-196 Registry schema

When registry.schema is called, the Hearth remote protocol server shall return, keyed by type path, a JSON schema for each registered reflected type that passes the optional crate and reflect type filters, holding its kind, JSON type, fields or items, reflect type data names and, for a component known to the world, its component metadata.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1668`, `crates/bevy_remote/src/builtin_methods.rs:1683`, `crates/bevy_remote/src/schemas/json_schema.rs:61`, `crates/bevy_remote/src/schemas/json_schema.rs:101`, `crates/bevy_remote/src/schemas/json_schema.rs:469`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registered struct Foo with fields a: f32 and b: Option of f32 and Resource, Default, Serialize and Deserialize type data
- **WHEN** registry.schema is called without filters
- **THEN** the schema for Foo has kind Struct, properties a and b, required holding only a, and reflect types including Resource

#### Scenario: Crate filter

- **GIVEN** a registered type Foo in crate game
- **WHEN** registry.schema is called with with_crates holding only bevy_ecs
- **THEN** the result has no entry for Foo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-196
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-196 fails

### Requirement: HRF-197 Schedule introspection

When schedule.list or schedule.graph is called, the Hearth remote protocol server shall return the available, running and empty schedule labels or, for one schedule label, its systems, system sets, hierarchy and dependency edges, accessed components and conflicts, initializing a changed schedule first and failing with -23501 for an unknown or running label.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1722`, `crates/bevy_remote/src/builtin_methods.rs:1748`, `crates/bevy_remote/src/builtin_methods.rs:1757`, `crates/bevy_remote/src/builtin_methods.rs:1765`, `crates/bevy_remote/src/builtin_methods.rs:2361`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a schedule MySchedule that has not run, with f1 inserting a resource through deferred commands, f2, f3 and f4 reading it, f1 and f2 chained, f3 in set S1 and f4 in set S2 after S1
- **WHEN** schedule.graph is called for MySchedule
- **THEN** the result has 5 systems including apply_deferred, 6 system sets, 6 hierarchy edges, 4 dependency edges, 2 components and 0 conflicts

#### Scenario: Schedule list groups

- **GIVEN** Schedule1 available, ScheduleOuter and Schedule3 running and Schedule2 without a schedule
- **WHEN** schedule.list is called from Schedule3
- **THEN** the result holds 1 available, 2 unavailable and 1 empty label

#### Scenario: Unknown label

- **GIVEN** no schedule labelled Nope
- **WHEN** schedule.graph is called for Nope
- **THEN** the response error code is -23501

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-197
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-197 fails

### Requirement: HRF-198 Service discovery

When rpc.discover is called, the Hearth remote protocol server shall return an OpenRPC 1.3.2 document naming every method registered in that world and, only where the HTTP transport is configured on a native target, one server entry with its address and port.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1079`, `crates/bevy_remote/src/builtin_methods.rs:1086`, `crates/bevy_remote/src/builtin_methods.rs:1109`, `crates/bevy_remote/src/schemas/open_rpc.rs:112`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a server with the built-in methods and one custom method
- **WHEN** rpc.discover is called
- **THEN** the document lists all methods including the custom one

#### Scenario: No HTTP transport

- **GIVEN** a server without the HTTP transport
- **WHEN** rpc.discover is called
- **THEN** the document servers field is null

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-198
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-198 fails

### Requirement: HRF-199 Custom methods

When an instant or watching handler system is registered under a method name for the main or render world, the Hearth remote protocol server shall run it with the params of requests to that world naming the method, a later registration replacing an earlier one, and reply with error code -32603 for a system that cannot run.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:591`, `crates/bevy_remote/src/lib.rs:976`, `crates/bevy_remote/src/lib.rs:1501`, `crates/bevy_remote/src/lib.rs:1504`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a remote plugin with a custom instant method game.reset registered for the main world
- **WHEN** a game.reset request with params {"hard": true} is processed
- **THEN** the handler system runs once with those params and its result is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-199
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-199 fails

### Requirement: HRF-200 Request processing schedule

The Hearth remote protocol server shall process pending remote requests in the remote-last schedule, which runs after the Last schedule in the main app and after the Render schedule in any render app, with request processing ordered before cleanup of closed watchers.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:832`, `crates/bevy_remote/src/lib.rs:835`, `crates/bevy_remote/src/lib.rs:842`, `crates/bevy_remote/src/lib.rs:855`, `crates/bevy_remote/src/lib.rs:885`.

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

The Hearth remote protocol server shall accept requests from any transport through a channel bounded at 16 messages and created at startup, whose messages carry the method, the params and a reply channel for handler results, leaving the id and response framing to the transport.

Source: Bevy v0.20.1 `crates/bevy_remote/src/lib.rs:1470`, `crates/bevy_remote/src/lib.rs:1472`, `crates/bevy_remote/src/lib.rs:1482`, `crates/bevy_remote/src/lib.rs:1559`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a test transport holding the sender
- **WHEN** it sends a world.list_resources message with a reply channel
- **THEN** the reply channel receives one result holding the resource type paths

#### Scenario: Closed watching reply channel

- **GIVEN** an open watching message whose reply channel the transport closes
- **WHEN** the next frame runs
- **THEN** the watching request is removed in the cleanup step

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-201
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-201 fails

### Requirement: HRF-202 HTTP transport

Where the target is MoonBit native and the HTTP transport plugin is added, the Hearth remote protocol server shall read each HTTP request body as JSON-RPC on 127.0.0.1 port 15702 by default and reply with content type application/json, or with text/event-stream data events on the open connection for a single watching request, setting each configured header after the content type so that a configured header of the same name replaces it.

Source: Bevy v0.20.1 `crates/bevy_remote/src/http.rs:135`, `crates/bevy_remote/src/http.rs:304`, `crates/bevy_remote/src/http.rs:364`, `crates/bevy_remote/src/http.rs:378`, `crates/bevy_remote/src/http.rs:419`, `crates/bevy_remote/src/http.rs:451`.

Host: native only: TCP listener and HTTP/1 via a C FFI host extern, no Jenevelle op; Bevy has none on wasm (http.rs:11).

#### Scenario: Acceptance

- **GIVEN** an app with the remote plugin and the HTTP transport plugin with header X-Test: 1
- **WHEN** a client posts a world.list_resources request to 127.0.0.1:15702
- **THEN** the client receives the JSON-RPC response with header X-Test: 1

#### Scenario: Streamed watching responses

- **GIVEN** an app with the remote plugin and the HTTP transport plugin
- **WHEN** a client posts a world.get_components+watch request and the component changes
- **THEN** the response has content type text/event-stream and each change arrives as a data: line holding a JSON-RPC response

#### Scenario: Configured content type replaces the default

- **GIVEN** an app with the remote plugin and the HTTP transport plugin with header Content-Type: text/plain
- **WHEN** a client posts a world.list_resources request
- **THEN** the response has content type text/plain and a JSON-RPC response body

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-202
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-202 fails

### Requirement: HRF-203 Render world transport port

Where the target is MoonBit native, the HTTP transport plugin is added and a render world exists, the Hearth remote protocol server shall serve render world requests on a second listener at the configured address on port 15703, which the main port setting does not change.

Source: Bevy v0.20.1 `crates/bevy_remote/src/http.rs:129`, `crates/bevy_remote/src/http.rs:152`, `crates/bevy_remote/src/http.rs:155`.

Host: native only: same C FFI host extern as the HTTP transport.

#### Scenario: Acceptance

- **GIVEN** the HTTP transport plugin added for the render world
- **WHEN** the app starts
- **THEN** the server listens on port 15703

#### Scenario: Main port setting leaves the render port

- **GIVEN** the HTTP transport plugin with main port 20000 and a render world
- **WHEN** the app starts
- **THEN** the main world listens on port 20000 and the render world on port 15703

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-203
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-203 fails

### Requirement: HRF-246 Unserializable observed events

If an event captured for a world.observe+watch request cannot be serialized, then the Hearth remote protocol server shall put in its place in the response array an object whose event member holds the event type path.

Source: Bevy v0.20.1 `crates/bevy_remote/src/builtin_methods.rs:1619`, `crates/bevy_remote/src/builtin_methods.rs:1622`, `crates/bevy_remote/src/builtin_methods.rs:1653`.

Deviation from Bevy v0.20.1: Bevy pushes this placeholder and then panics on expect("event keyed by its type path") when draining the buffer, terminating the process, contrary to its comment that the placeholder notifies the client, citing `crates/bevy_remote/src/builtin_methods.rs:1621` and `crates/bevy_remote/src/builtin_methods.rs:1658`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an open world.observe+watch request for event game::Ping whose observer is registered and a Ping value that fails to serialize
- **WHEN** Ping is triggered once in a frame
- **THEN** one response carries an array holding the object {"event": "game::Ping"}

#### Scenario: Serializable events keep their values

- **GIVEN** an open world.observe+watch request for event game::Ping whose observer is registered
- **WHEN** Ping is triggered with value 42
- **THEN** one response carries an array holding the Ping value with value 42

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-246
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-246 fails
