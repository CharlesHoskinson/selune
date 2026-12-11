namespace Lamp

inductive State where
  | on
  | off

def toggle : State → State
  | .on => .off
  | .off => .on

theorem twice (s : State) : toggle (toggle s) = s := by cases s <;> rfl

theorem inhabitedState : ∃ _ : State, True := ⟨.off, trivial⟩

end Lamp
