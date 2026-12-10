import Lake.Toml.Load
open Lean Lake Toml

/-!
# The allowlist for the problem's Lake configuration (DRAFT, Dec 10, 2026; not yet audited)

Usage: `lean --run CheckLakefile.lean [DIR]` (DIR defaults to the current
folder; `audit.sh` and `build.sh` run it in the tree's `lean/`). Exit 0 and
`ok` if DIR's Lake configuration passes; exit 1 and the first reason it fails
otherwise.

Why it exists: Lake passes settings from the configuration to every `lean`
it starts. `CheckImplementation.lean` parses the implementation file with
default options, so a setting that changes parsing (`leanOptions`,
`moreLeanArgs`, `weakLeanArgs`, per-library ones) would let the build parse
the file differently from the check; and some settings run code of their own
in the build (`--plugin`, `--load-dynlib`, `plugins`, `dynlibs`, a
`lakefile.lean`). The configuration is a human-audited file, but this danger
is a fact about the infrastructure that a problem's auditor needn't know, so
it is checked here (another Claude's review, Dec 10; notes/infra-split-plan.md).

How: it requires `lakefile.toml` and no `lakefile.lean` (Lake would use the
latter if both were present), parses `lakefile.toml` with Lake's own TOML
parser (the one `lake` uses, from the same toolchain), and rejects the parsed
table unless every key is on the lists below with a value of the listed type.
A key spelled any other way, or nested differently, isn't on the list.

The lists are provisional, like CheckImplementation.lean's: short on purpose,
to be widened only after each addition is checked.
-/

set_option autoImplicit false

/-- The type a listed key's value must have. -/
inductive Expect where
  | string | boolean | strings
  | table (keys : List (String × Expect))
  | tables (keys : List (String × Expect))

/-- Top-level keys allowed, with their types. -/
def allowedTop : List (String × Expect) := [
  ("name", .string),
  ("version", .string),
  ("defaultTargets", .strings),
  -- options passed to every `lean` Lake starts; each allowed one must not
  -- change parsing
  ("leanOptions", .table [("autoImplicit", .boolean)]),
  ("lean_lib", .tables [("name", .string)])
]

partial def checkValue (path : String) : Expect → Value → Except String Unit
  | .string, .string .. => pure ()
  | .boolean, .boolean .. => pure ()
  | .strings, .array _ xs =>
    for x in xs do
      match x with
      | .string .. => pure ()
      | _ => throw s!"`{path}` must hold only strings"
  | .table keys, .table _ t => checkTable path keys t
  | .tables keys, .array _ xs =>
    for x in xs do
      match x with
      | .table _ t => checkTable path keys t
      | _ => throw s!"`{path}` must hold only tables"
  | _, _ => throw s!"`{path}` has the wrong type"
where
  checkTable (path : String) (keys : List (String × Expect)) (t : Table) : Except String Unit := do
    for (k, v) in t.items do
      let p := if path.isEmpty then k.toString else s!"{path}.{k}"
      match keys.lookup k.toString with
      | some e => checkValue p e v
      | none => throw s!"`{p}` is not an allowed key"

def main (args : List String) : IO UInt32 := do
  let dir : System.FilePath := args.head?.getD "."
  let report (why : String) : IO UInt32 := do
    IO.println s!"REJECTED {dir / "lakefile.toml"}: {why}"
    return 1
  if ← (dir / "lakefile.lean").pathExists then
    return ← report "a lakefile.lean is present (Lake would use it instead)"
  let file := dir / "lakefile.toml"
  unless ← file.pathExists do return ← report "missing"
  let text ← IO.FS.readFile file
  match ← (loadToml (Parser.mkInputContext text file.toString)).toBaseIO with
  | .error _ => report "doesn't parse"
  | .ok t =>
    match checkValue.checkTable "" allowedTop t with
    | .error e => report e
    | .ok () =>
      IO.println s!"ok {file}"
      return 0
