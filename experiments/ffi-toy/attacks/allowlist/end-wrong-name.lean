-- expect: reject does not match the open scopes
-- Lean reports this `end` as an error but goes on elaborating, so a lax model of the scopes could drift from Lean's (found Dec 6).
namespace A
section
end A
end
