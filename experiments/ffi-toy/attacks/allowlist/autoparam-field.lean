-- expect: reject identifier `autoParam`
-- A structure field with an `autoParam` type: `{}` leaves it out, so Lean runs `t`.
structure Box where
  ok : autoParam (1 = 2) t
