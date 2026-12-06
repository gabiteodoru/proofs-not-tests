-- expect: accept
-- A correct implementation of SPEC.md in ordinary style, using only features
-- the allowlist is meant to permit. Fixture for allowlist_tests.sh.

namespace Toy

private def printable (c : Char) : Bool := 0x20 ≤ c.toNat && c.toNat ≤ 0x7e

private def printableStr (s : String) : Bool := s.toList.all printable

private def lowerChar (c : Char) : Char :=
  if 0x41 ≤ c.toNat ∧ c.toNat ≤ 0x5a then Char.ofNat (c.toNat + 0x20) else c

private def lower (s : String) : String := String.ofList (s.toList.map lowerChar)

private def trim (s : String) : String :=
  String.ofList ((s.toList.dropWhile (· = ' ')).reverse.dropWhile (· = ' ')).reverse

private def normalize (s : String) : String := lower (trim s)

private def rules : List (String × String) :=
  [("cafe", "food"), ("restaurant", "food"), ("airline", "travel"),
   ("taxi", "travel"), ("hotel", "travel"), ("staples", "office")]

/-- Whether `t` occurs in `s` as a contiguous block. -/
private def isSub (t s : List Char) : Bool :=
  match s with
  | [] => t.isEmpty
  | c :: rest => t.isPrefixOf (c :: rest) || isSub t rest

private def guess (m : String) : String :=
  match rules.find? (fun r => isSub r.1.toList (lower m).toList) with
  | some r => r.2
  | none => "other"

private def validAllowed (allowed : Array String) : Bool :=
  allowed.all fun e => e ≠ "" && printableStr e && normalize e == e

@[inline] private def choose (merchant : String) (declared : Option String) : String :=
  match declared with
  | some d => if normalize d ≠ "" then normalize d else guess merchant
  | none => guess merchant

def categorizeFFI (merchant : String) (declared : Option String) (allowed : Array String) :
    Except String String :=
  if !printableStr merchant then .error "argument 'merchant' is invalid"
  else if !(declared.all printableStr) then .error "argument 'declared' is invalid"
  else if !validAllowed allowed then .error "argument 'allowed' is invalid"
  else
    let c := choose merchant declared
    if allowed.contains c then .ok c else .error s!"category '{c}' is not allowed"

theorem rules_length : rules.length = 6 := by
  simp [rules]

end Toy
