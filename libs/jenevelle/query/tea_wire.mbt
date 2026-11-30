///|
/// Pure TEA wiring for `QueryCache[V]`: inbound `QueryMsg[V]` messages,
/// deterministic `@web.Command[Msg]` translation via `Command::perform_scoped`
/// and `Command::batch`, and declarative visibility/connectivity/GC `@web.SubSpec[Msg]`
/// helpers (`SWB2-022`, `SWB2-023`).
///
/// Holds ZERO Promises or host handles inside `QueryCache[V]` state.

///|
/// Pure inbound TEA message union for `QueryCache[V]` transitions (`SWB2-023`).
#derive(Eq, Debug)
pub(all) enum QueryMsg[V] {
  FlightSucceeded(
    key~ : QueryKey,
    entry_gen~ : Int,
    flight_id~ : Int,
    value~ : V,
    charged_bytes~ : Int,
    now_ms~ : Int,
  )
  FlightFailed(
    key~ : QueryKey,
    entry_gen~ : Int,
    flight_id~ : Int,
    error~ : String,
    now_ms~ : Int,
  )
  PageFlightSucceeded(
    key~ : QueryKey,
    cursor~ : String,
    entry_gen~ : Int,
    flight_id~ : Int,
    value~ : V,
    next_cursor~ : String?,
    charged_bytes~ : Int,
    now_ms~ : Int,
  )
  PageFlightFailed(
    key~ : QueryKey,
    cursor~ : String,
    entry_gen~ : Int,
    flight_id~ : Int,
    error~ : String,
    now_ms~ : Int,
  )
  MutationSucceeded(
    mutation_id~ : MutationId,
    confirmed~ : Array[(QueryKey, V, Int)],
    now_ms~ : Int,
  )
  MutationFailed(mutation_id~ : MutationId, error~ : String, now_ms~ : Int)
  VisibilityChanged(state~ : VisibilityState, now_ms~ : Int)
  ConnectivityChanged(state~ : ConnectivityState, now_ms~ : Int)
  HostSignalsChanged(
    visibility~ : VisibilityState,
    connectivity~ : ConnectivityState,
    now_ms~ : Int,
  )
  FocusTriggered(now_ms~ : Int)
  ReconnectTriggered(now_ms~ : Int)
  Invalidate(targets~ : Array[InvalidationTarget], now_ms~ : Int)
  CollectGarbage(now_ms~ : Int)
}

///|
/// Pure TEA reducer step applying a `QueryMsg[V]` to `QueryCache[V]`.
pub fn[V] QueryCache::dispatch_msg(
  self : QueryCache[V],
  msg : QueryMsg[V],
) -> Result[Array[QueryEffect[V]], QueryError] {
  match msg {
    FlightSucceeded(key~, entry_gen~, flight_id~, value~, charged_bytes~, now_ms~) =>
      self.flight_succeeded(
        key,
        entry_gen,
        flight_id,
        value,
        charged_bytes~,
        now_ms~,
      )
    FlightFailed(key~, entry_gen~, flight_id~, error~, now_ms~) =>
      self.flight_failed(key, entry_gen, flight_id, error, now_ms~)
    PageFlightSucceeded(
      key~,
      cursor~,
      entry_gen~,
      flight_id~,
      value~,
      next_cursor~,
      charged_bytes~,
      now_ms~,
    ) =>
      self.page_flight_succeeded(
        key,
        cursor,
        entry_gen,
        flight_id,
        value,
        next_cursor~,
        charged_bytes~,
        now_ms~,
      )
    PageFlightFailed(key~, cursor~, entry_gen~, flight_id~, error~, now_ms~) =>
      self.page_flight_failed(
        key,
        cursor,
        entry_gen,
        flight_id,
        error,
        now_ms~,
      )
    MutationSucceeded(mutation_id~, confirmed~, now_ms~) =>
      self.settle_mutation_success(mutation_id, confirmed, now_ms~)
    MutationFailed(mutation_id~, error~, now_ms~) =>
      self.settle_mutation_failure(mutation_id, error, now_ms~)
    VisibilityChanged(state~, now_ms~) => self.set_visibility(state, now_ms~)
    ConnectivityChanged(state~, now_ms~) =>
      self.set_connectivity(state, now_ms~)
    HostSignalsChanged(visibility~, connectivity~, now_ms~) =>
      self.apply_host_signals(visibility, connectivity, now_ms~)
    FocusTriggered(now_ms~) => self.on_focus(now_ms~)
    ReconnectTriggered(now_ms~) => self.on_reconnect(now_ms~)
    Invalidate(targets~, now_ms~) => self.invalidate(targets, now_ms~)
    CollectGarbage(now_ms~) =>
      match self.collect_garbage(now_ms~) {
        Ok(_) => Ok([])
        Err(e) => Err(e)
      }
  }
}

///|
/// Deterministic command key for a query flight scoped under `@web.CommandMode::Latest`.
pub fn flight_command_key(key : QueryKey) -> String {
  "query:flight:" + key.canonical_encoding()
}

///|
/// Deterministic command key for a cursor-scoped paginated query flight.
pub fn page_command_key(key : QueryKey, cursor : String) -> String {
  "query:page:" +
  key.canonical_encoding() +
  ":" +
  cursor.length().to_string() +
  ":" +
  cursor
}

///|
/// Deterministic command key for a serialized optimistic mutation transport write.
pub fn mutation_command_key(mutation_id : MutationId) -> String {
  "query:mutation:" + mutation_id.id.to_string()
}

///|
/// Deterministic command key for observer notification delivery.
pub fn notify_command_key(key : QueryKey) -> String {
  "query:notify:" + key.canonical_encoding()
}

///|
/// Host-provided pure interpreter mapping `QueryEffect[V]` values into Jenevelle v1
/// `@web.Command[Msg]` effects (`SWB2-023`).
pub(all) struct QueryEffectInterpreter[V, Msg] {
  owner : String
  start_flight : (
    QueryKey,
    Int,
    Int,
    FetchReason,
    (QueryMsg[V]) -> Unit,
  ) -> @web.AbortHandle
  start_page_flight : (
    QueryKey,
    String,
    Int,
    Int,
    (QueryMsg[V]) -> Unit,
  ) -> @web.AbortHandle
  dispatch_mutation : (
    MutationId,
    Array[QueryKey],
    String,
    (QueryMsg[V]) -> Unit,
  ) -> @web.AbortHandle
  on_cancel_flight : (QueryKey, Int, Int) -> Unit
  on_cancel_page_flight : (QueryKey, String, Int, Int) -> Unit
  on_notify_observers : (QueryKey, Array[ObserverId], V?) -> Unit
  lift : (QueryMsg[V]) -> Msg
}

///|
/// Translates a pure `Array[QueryEffect[V]]` into a Jenevelle v1 `@web.Command[Msg]`
/// using `@web.Command::perform_scoped` and `@web.Command::batch` (`SWB2-023`).
pub fn[V, Msg] effects_to_command(
  effects : Array[QueryEffect[V]],
  interp : QueryEffectInterpreter[V, Msg],
) -> @web.Command[Msg] {
  if effects.is_empty() {
    return @web.Command::none()
  }
  let cmds : Array[@web.Command[Msg]] = []
  for eff in effects {
    match eff {
      StartFlight(key~, entry_gen~, flight_id~, reason~) =>
        cmds.push(
          @web.Command::perform_scoped(
            interp.owner,
            flight_command_key(key),
            @web.CommandMode::Latest,
            fn(dispatch) {
              (interp.start_flight)(
                key,
                entry_gen,
                flight_id,
                reason,
                fn(qmsg) { dispatch((interp.lift)(qmsg)) },
              )
            },
          ),
        )
      CancelFlight(key~, entry_gen~, flight_id~) =>
        cmds.push(
          @web.Command::perform_scoped(
            interp.owner,
            flight_command_key(key),
            @web.CommandMode::Latest,
            fn(_dispatch) {
              (interp.on_cancel_flight)(key, entry_gen, flight_id)
              @web.AbortHandle::noop()
            },
          ),
        )
      StartPageFlight(key~, cursor~, entry_gen~, flight_id~) =>
        cmds.push(
          @web.Command::perform_scoped(
            interp.owner,
            page_command_key(key, cursor),
            @web.CommandMode::Latest,
            fn(dispatch) {
              (interp.start_page_flight)(
                key,
                cursor,
                entry_gen,
                flight_id,
                fn(qmsg) { dispatch((interp.lift)(qmsg)) },
              )
            },
          ),
        )
      CancelPageFlight(key~, cursor~, entry_gen~, flight_id~) =>
        cmds.push(
          @web.Command::perform_scoped(
            interp.owner,
            page_command_key(key, cursor),
            @web.CommandMode::Latest,
            fn(_dispatch) {
              (interp.on_cancel_page_flight)(key, cursor, entry_gen, flight_id)
              @web.AbortHandle::noop()
            },
          ),
        )
      DispatchMutation(mutation_id~, affected_keys~, tag~) =>
        cmds.push(
          @web.Command::perform_scoped(
            interp.owner,
            mutation_command_key(mutation_id),
            @web.CommandMode::Concurrent,
            fn(dispatch) {
              (interp.dispatch_mutation)(
                mutation_id,
                affected_keys,
                tag,
                fn(qmsg) { dispatch((interp.lift)(qmsg)) },
              )
            },
          ),
        )
      NotifyObservers(key~, observer_ids~, value~) =>
        cmds.push(
          @web.Command::perform_scoped(
            interp.owner,
            notify_command_key(key),
            @web.CommandMode::Concurrent,
            fn(_dispatch) {
              (interp.on_notify_observers)(key, observer_ids, value)
              @web.AbortHandle::noop()
            },
          ),
        )
    }
  }
  if cmds.length() == 1 {
    cmds[0]
  } else {
    @web.Command::batch(cmds)
  }
}

///|
/// Declarative TEA subscription bridging host visibility notifications into `QueryMsg::VisibilityChanged`.
pub fn[V, Msg] visibility_sub(
  sub_key : String,
  subscribe : ((VisibilityState, Int) -> Unit) -> () -> Unit,
  lift : (QueryMsg[V]) -> Msg,
) -> @web.SubSpec[Msg] {
  @web.sub_custom(sub_key, fn(dispatch) {
    subscribe(fn(state, now_ms) {
      dispatch(lift(VisibilityChanged(state~, now_ms~)))
    })
  })
}

///|
/// Declarative TEA subscription bridging host connectivity notifications into `QueryMsg::ConnectivityChanged`.
pub fn[V, Msg] connectivity_sub(
  sub_key : String,
  subscribe : ((ConnectivityState, Int) -> Unit) -> () -> Unit,
  lift : (QueryMsg[V]) -> Msg,
) -> @web.SubSpec[Msg] {
  @web.sub_custom(sub_key, fn(dispatch) {
    subscribe(fn(state, now_ms) {
      dispatch(lift(ConnectivityChanged(state~, now_ms~)))
    })
  })
}

///|
/// Declarative TEA subscription bridging host focus wakeups into `QueryMsg::FocusTriggered`.
pub fn[V, Msg] focus_sub(
  sub_key : String,
  subscribe : ((Int) -> Unit) -> () -> Unit,
  lift : (QueryMsg[V]) -> Msg,
) -> @web.SubSpec[Msg] {
  @web.sub_custom(sub_key, fn(dispatch) {
    subscribe(fn(now_ms) { dispatch(lift(FocusTriggered(now_ms~))) })
  })
}

///|
/// Declarative TEA subscription bridging periodic GC ticks into `QueryMsg::CollectGarbage`.
pub fn[V, Msg] gc_tick_sub(
  sub_key : String,
  subscribe : ((Int) -> Unit) -> () -> Unit,
  lift : (QueryMsg[V]) -> Msg,
) -> @web.SubSpec[Msg] {
  @web.sub_custom(sub_key, fn(dispatch) {
    subscribe(fn(now_ms) { dispatch(lift(CollectGarbage(now_ms~))) })
  })
}
