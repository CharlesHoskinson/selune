module

public import NativeCrossing.Core

@[expose] public section

def main : IO Unit := do
  for i in [0:79] do
    IO.println (NativeCrossing.toy i)
