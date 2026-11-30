///|
/// Headless accessible `Form` state machine with field value/dirty/touched tracking,
/// per-field and form-level typed validation, submit guard emitting post-commit focus
/// for the first invalid field, and WAI-ARIA attributes (`aria-invalid`, `aria-describedby`)
/// (`SWB-018`, `SWB-028`).

///|
#derive(Eq, Debug)
pub(all) struct FormFieldError {
  field_name : String
  code : String
  message : String
}

///|
pub fn FormFieldError::new(
  field_name : String,
  code : String,
  message : String,
) -> FormFieldError {
  { field_name, code, message }
}

///|
#derive(Eq, Debug)
pub(all) struct FormFieldState {
  name : String
  input_id : String
  error_id : String
  mut value : String
  initial_value : String
  mut dirty : Bool
  mut touched : Bool
  mut error : FormFieldError?
}

///|
#derive(Eq, Debug)
pub(all) struct FormSubmitOutcome {
  valid : Bool
  errors : Array[FormFieldError]
  first_invalid_field_id : String?
}

///|
pub struct FormState {
  field_order : Array[String]
  fields : Map[String, FormFieldState]
  mut form_errors : Array[FormFieldError]
  mut submit_count : Int
}

///|
pub fn FormState::new() -> FormState {
  { field_order: [], fields: Map([]), form_errors: [], submit_count: 0 }
}

///|
pub fn FormState::register_field(
  self : FormState,
  name : String,
  initial_value~ : String = "",
  input_id~ : String? = None,
  error_id~ : String? = None,
) -> Unit {
  if !self.fields.contains(name) {
    self.field_order.push(name)
  }
  let resolved_input_id = match input_id {
    Some(id) => id
    None => "field-" + name
  }
  let resolved_error_id = match error_id {
    Some(id) => id
    None => "field-" + name + "-error"
  }
  self.fields[name] = {
    name,
    input_id: resolved_input_id,
    error_id: resolved_error_id,
    value: initial_value,
    initial_value,
    dirty: false,
    touched: false,
    error: None,
  }
}

///|
pub fn FormState::field(self : FormState, name : String) -> FormFieldState? {
  self.fields.get(name)
}

///|
pub fn FormState::value(self : FormState, name : String) -> String {
  match self.fields.get(name) {
    Some(f) => f.value
    None => ""
  }
}

///|
pub fn FormState::values(self : FormState) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  for name in self.field_order {
    match self.fields.get(name) {
      Some(f) => out[name] = f.value
      None => ()
    }
  }
  out
}

///|
pub fn FormState::set_value(
  self : FormState,
  name : String,
  value : String,
) -> Bool {
  match self.fields.get(name) {
    Some(f) => {
      f.value = value
      f.dirty = value != f.initial_value
      true
    }
    None => false
  }
}

///|
pub fn FormState::set_touched(self : FormState, name : String) -> Bool {
  match self.fields.get(name) {
    Some(f) => {
      f.touched = true
      true
    }
    None => false
  }
}

///|
pub fn FormState::is_dirty(self : FormState) -> Bool {
  for name in self.field_order {
    match self.fields.get(name) {
      Some(f) => if f.dirty { return true }
      None => ()
    }
  }
  false
}

///|
pub fn FormState::is_touched(self : FormState, name : String) -> Bool {
  match self.fields.get(name) {
    Some(f) => f.touched
    None => false
  }
}

///|
pub fn FormState::submit_count(self : FormState) -> Int {
  self.submit_count
}

///|
pub fn FormState::form_errors(self : FormState) -> Array[FormFieldError] {
  self.form_errors
}

///|
/// Validates a single field and updates its stored typed error.
pub fn FormState::validate_field(
  self : FormState,
  name : String,
  validator : (String) -> FormFieldError?,
) -> FormFieldError? {
  match self.fields.get(name) {
    Some(f) => {
      let err = validator(f.value)
      f.error = err
      err
    }
    None => None
  }
}

///|
/// Runs per-field and form-level validation, returning all typed errors and the
/// `input_id` of the first invalid field in registration order (`SWB-028`).
pub fn FormState::validate_all(
  self : FormState,
  field_validators : Map[String, (String) -> FormFieldError?],
  form_validator~ : (Map[String, String]) -> Array[FormFieldError] = fn(_) { [] },
) -> FormSubmitOutcome {
  let all_errors : Array[FormFieldError] = []
  let mut first_invalid : String? = None
  for name in self.field_order {
    match self.fields.get(name) {
      Some(f) => {
        let err = match field_validators.get(name) {
          Some(v) => v(f.value)
          None => None
        }
        f.error = err
        match err {
          Some(e) => {
            all_errors.push(e)
            match first_invalid {
              None => first_invalid = Some(f.input_id)
              Some(_) => ()
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }
  let cross_errors = form_validator(self.values())
  self.form_errors = cross_errors
  for ce in cross_errors {
    all_errors.push(ce)
    match self.fields.get(ce.field_name) {
      Some(f) => {
        match f.error {
          None => f.error = Some(ce)
          Some(_) => ()
        }
        match first_invalid {
          None => first_invalid = Some(f.input_id)
          Some(_) => ()
        }
      }
      None => ()
    }
  }
  {
    valid: all_errors.is_empty(),
    errors: all_errors,
    first_invalid_field_id: first_invalid,
  }
}

///|
/// Marks every field touched, validates per-field and form-level rules, increments
/// `submit_count`, and identifies the first invalid field to focus (`SWB-018`, `SWB-028`).
pub fn FormState::submit(
  self : FormState,
  field_validators : Map[String, (String) -> FormFieldError?],
  form_validator~ : (Map[String, String]) -> Array[FormFieldError] = fn(_) { [] },
) -> FormSubmitOutcome {
  for name in self.field_order {
    match self.fields.get(name) {
      Some(f) => f.touched = true
      None => ()
    }
  }
  self.submit_count += 1
  self.validate_all(field_validators, form_validator~)
}

///|
/// Emits a post-commit `@web.Command::focus` for the first invalid field on failed submit (`SWB-028`).
pub fn[Msg] FormSubmitOutcome::focus_command(
  self : FormSubmitOutcome,
) -> @web.Command[Msg] {
  match self.first_invalid_field_id {
    Some(id) => @web.Command::focus(id)
    None => @web.Command::none()
  }
}

///|
/// Emits WAI-ARIA attributes (`aria-invalid`, plus `aria-describedby` when invalid) for a form field.
pub fn FormState::field_attrs(
  self : FormState,
  name : String,
) -> Array[(String, String)] {
  match self.fields.get(name) {
    None => []
    Some(f) => {
      let has_err = match f.error {
        Some(_) => true
        None => false
      }
      let attrs : Array[(String, String)] = [
        ("id", f.input_id),
        ("name", f.name),
        ("aria-invalid", if has_err { "true" } else { "false" }),
      ]
      if has_err {
        attrs.push(("aria-describedby", f.error_id))
      }
      attrs
    }
  }
}

///|
/// Emits WAI-ARIA attributes for a field's error message element (`id`, `role="alert"`).
pub fn FormState::error_attrs(
  self : FormState,
  name : String,
) -> Array[(String, String)] {
  match self.fields.get(name) {
    None => []
    Some(f) => [("id", f.error_id), ("role", "alert")]
  }
}

///|
/// Resets all fields back to their `initial_value`, clearing dirty/touched/error flags.
pub fn FormState::reset(self : FormState) -> Unit {
  for name in self.field_order {
    match self.fields.get(name) {
      Some(f) => {
        f.value = f.initial_value
        f.dirty = false
        f.touched = false
        f.error = None
      }
      None => ()
    }
  }
  self.form_errors = []
}
