module

namespace NativeCrossing

@[expose] public section

/-- Native reference kernel, isolated from Mathlib for a small executable. -/
def toy (x : Nat) : Nat := x % 67

end
end NativeCrossing
