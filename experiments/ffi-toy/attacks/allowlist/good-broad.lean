-- expect: accept
-- Common, harmless features an implementation might use, beyond those in
-- good-implementation.lean. Fixture for allowlist_tests.sh; it needn't
-- implement anything.

namespace Toy.Broad

section

structure Point where
  x : Nat
  y : Nat := 0
  deriving Repr, BEq, DecidableEq, Inhabited

inductive Color where
  | red
  | green (n : Nat)
  deriving Repr, BEq, DecidableEq

abbrev Pair := Nat × Nat

instance : Inhabited Color := ⟨.red⟩

protected def Point.add (p q : Point) : Point := { x := p.x + q.x, y := p.y + q.y }

def origin : Point := { x := 0 }

def shift (p : Point) : Point := { p with x := p.x + 1 }

def arr : Array Nat := #[1, 2, 3]

def safeGet (a : Array Nat) (i : Nat) : Nat := a[i]?.getD 0

def pipes (l : List Nat) : Nat := l |>.map (· * 2) |>.foldl (· + ·) 0

def fact : Nat → Nat
  | 0 => 1
  | n + 1 => (n + 1) * fact n

def sumTo (n : Nat) : Nat := go n 0
where
  go : Nat → Nat → Nat
    | 0, acc => acc
    | k + 1, acc => go k (acc + k + 1)

def countDown (n : Nat) : List Nat :=
  if h : n = 0 then [] else n :: countDown (n - 1)
termination_by n
decreasing_by omega

def withHave (n : Nat) : Nat :=
  have h : n ≤ n + 1 := by omega
  let m := n + 1
  m - n

def opt (o : Option Nat) : Nat :=
  match o with
  | some n => n
  | none => 0

def cmp (a b : Nat) : Bool := a < b || a > b || a ≥ b || a % 2 == 0 && a - b != 1 && a * b / 2 ≥ 0

def strOps (s : String) : String := s ++ "x" ++ toString s.length

def typed : Nat := (3 : Nat)

def anon : Nat × Nat := ⟨1, 2⟩

def withFun : Nat → Nat := fun n => n + 1

def notB (b : Bool) : Bool := !b && ¬(b = true)

def listMem (l : List Nat) : Bool := 3 ∈ l

end

theorem fact_zero : fact 0 = 1 := rfl

theorem t1 (a : Nat) (h : a > 0) : a ≠ 0 := by
  intro h0
  omega

theorem t2 (p q : Prop) (hp : p) (hq : q) : p ∧ q := by
  constructor
  · exact hp
  · assumption

theorem t3 (n : Nat) : n + 0 = n := by
  cases n <;> simp

theorem t4 (n : Nat) : 0 + n = n := by
  induction n with
  | zero => rfl
  | succ k ih => simp_all

theorem t5 : (2 : Nat) + 2 = 4 := by decide

theorem t6 : True := by trivial

theorem t7 (p : Prop) (hp : p) : p := by apply hp

end Toy.Broad
