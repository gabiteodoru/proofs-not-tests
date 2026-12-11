-- expect: reject declared name `_unsafe_rec`
-- A constructor declares `I._unsafe_rec`.
inductive I where
  | _unsafe_rec
  | other
