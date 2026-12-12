import Lean
open Lean Parser

/-!
# The allowlist for the implementation file (DRAFT, Dec 6, 2026; not yet audited)

Usage, from the folder holding the problem's Lean project:
  `lean --run ../CheckImplementation.lean FILE [IMPORT ...]`
FILE is the agent's implementation file; each IMPORT is a module FILE may
import (`judge.sh` and `build.sh` allow none). It must run on the Lean version
FILE is built with: `judge.sh` and `build.sh` fix it to the pinned release and
check it (`LEAN_PIN` in `sandbox/common.sh`). Exit 0 and `ok` if FILE passes; exit 1 and the
first reason it fails otherwise.

Why it exists: building a Lean file runs any code the file asks Lean to run
(`#eval`, macros, elaborators, `initialize`, ...), and some features make the
compiled code differ from the definition the kernel checks (`implemented_by`,
`extern`, `partial`, a name Lean reserves such as `X._unsafe_rec`, ...). This
program reads FILE as text and rejects it,
before anything is built, unless every piece of its syntax is on a short list
of features that run no code of the file's own during the build and don't
change the compiled code. Then the proofs, the audit's builds and `build.sh`
all get the same definition from FILE. Notes: `notes/writable-tree.md`.

The invariant every list entry must keep (Dec 11): in an accepted FILE,
1. no term or command written in FILE is executed as a program (compiled or
   interpreted) during the build; reducing terms inside the type checker, as
   `decide` and `simp` do, is not executing them;
2. nothing in FILE changes what the compiled code computes, compared with the
   definition the kernel checks (`@[inline]` changes how it compiles, not what
   it computes).
Checked, not proved, by a grep of Lean 4.36's source for Lean's evaluation
functions and the C++ functions that run code, Dec 11 (`notes/writable-tree.md`,
"Allowlist: next steps"). Each call found runs a term from a syntax kind this
program rejects, or a constant registered by an attribute or command, which
FILE can't add, except two that evaluate a constant named in FILE: `autoParam`
and `ParserDescr`, closed by `bannedComponents` (`notes/writable-tree.md`, "The
autoParam hole"). The six allowed deriving handlers call none
of them and add no attribute that changes compiled code. Other routes to
execution are a known risk.

How: it parses FILE with Lean's own parser, in the environment FILE's build
will use (its imports, which must be among the IMPORTs), one command at a
time, without elaborating anything, and visits every node of every command.
Each node's kind must be in `allowedKinds`, with the extra conditions in
`checkNode`, and each atom (keyword, punctuation) outside literals in
`allowedAtoms`: some keywords change a command's meaning without changing its
kind.

Why the parse matches the real build's: the parser's state changes during a
file only through commands that declare syntax or set options (all rejected,
so the file is rejected at the first one), and through `namespace` and `open`
activating scoped syntax. `open` is rejected; `namespace` is allowed only into
namespaces with no scoped entries of any kind. FILE's bytes must be UTF-8
without carriage returns, other control characters (tab included) or a byte
order mark, so that no text normalisation can differ. The parse uses default
options; the build's come from the Lake configuration, where
`CheckLakefile.lean` allows only ones that don't change parsing.

The lists are provisional (the user, Dec 6): short on purpose, to be widened
only after each addition is checked.
-/

set_option autoImplicit false

/-- Syntax kinds allowed anywhere in FILE. Each is ordinary core syntax whose
elaborator runs only Lean's own code. Collected from the fixtures
`attacks/allowlist/good-*.lean` and reviewed by hand. -/
def allowedKinds : List Name := [
  -- structure of the parse
  `null, `group, `ident, `num, `str, `char, `fieldIdx, `hygieneInfo,
  `interpolatedStrKind, `interpolatedStrLitKind,
  -- commands: declarations and scopes
  `Lean.Parser.Command.declaration, `Lean.Parser.Command.definition,
  `Lean.Parser.Command.theorem, `Lean.Parser.Command.abbrev,
  `Lean.Parser.Command.instance, `Lean.Parser.Command.structure,
  `Lean.Parser.Command.structureTk, `Lean.Parser.Command.structFields,
  `Lean.Parser.Command.structSimpleBinder, `Lean.Parser.Command.inductive,
  `Lean.Parser.Command.ctor, `Lean.Parser.Command.optDeriving,
  `Lean.Parser.Command.derivingClass, `Lean.Parser.Command.declId,
  `Lean.Parser.Command.declModifiers, `Lean.Parser.Command.declSig,
  `Lean.Parser.Command.optDeclSig, `Lean.Parser.Command.declValSimple,
  `Lean.Parser.Command.declValEqns, `Lean.Parser.Command.private,
  `Lean.Parser.Command.protected, `Lean.Parser.Command.docComment,
  `Lean.Parser.Command.moduleDoc,
  `Lean.Parser.Command.commentBody, `Lean.Parser.Command.namespace,
  `Lean.Parser.Command.section, `Lean.Parser.Command.sectionHeader,
  `Lean.Parser.Command.end,
  -- attributes (which ones: `allowedSimpleAttrs`)
  `Lean.Parser.Term.attributes, `Lean.Parser.Term.attrInstance,
  `Lean.Parser.Term.attrKind, `Lean.Parser.Attr.simple,
  -- termination
  `Lean.Parser.Termination.suffix, `Lean.Parser.Termination.terminationBy,
  `Lean.Parser.Termination.decreasingBy,
  -- terms
  `Lean.Parser.Term.app, `Lean.Parser.Term.paren, `Lean.Parser.Term.tuple,
  `Lean.Parser.Term.hygienicLParen, `Lean.Parser.Term.typeAscription,
  `Lean.Parser.Term.typeSpec, `Lean.Parser.Term.explicitBinder,
  `Lean.Parser.Term.binderDefault, `Lean.Parser.Term.arrow,
  `Lean.Parser.Term.prop, `Lean.Parser.Term.hole, `Lean.Parser.Term.fun, `Lean.Parser.Term.basicFun,
  `Lean.Parser.Term.cdot, `Lean.cdot, `Lean.cdotTk, `Lean.binderIdent,
  `Lean.Parser.Term.dotIdent, `Lean.Parser.Term.proj,
  `Lean.Parser.Term.pipeProj, `Lean.Parser.Term.anonymousCtor,
  `Lean.Parser.Term.structInst, `Lean.Parser.Term.structInstFields,
  `Lean.Parser.Term.structInstField, `Lean.Parser.Term.structInstFieldDef,
  `Lean.Parser.Term.structInstLVal, `Lean.Parser.Term.optEllipsis,
  `Lean.Parser.Term.let, `Lean.Parser.Term.letConfig,
  `Lean.Parser.Term.letDecl, `Lean.Parser.Term.letId,
  `Lean.Parser.Term.letIdDecl, `Lean.Parser.Term.letEqnsDecl,
  `Lean.Parser.Term.letRecDecl, `Lean.Parser.Term.have,
  `Lean.Parser.Term.whereDecls, `Lean.Parser.Term.match,
  `Lean.Parser.Term.matchAlt, `Lean.Parser.Term.matchAlts,
  `Lean.Parser.Term.matchAltsWhereDecls, `Lean.Parser.Term.matchDiscr,
  `termIfThenElse, `termDepIfThenElse, `termS!_, `term!_, `«term¬_»,
  `«term#[_,]», `«term[_]», `«term__[_]_?»,
  `«term_+_», `«term_-_», `«term_*_», `«term_/_», `«term_%_», `«term_++_»,
  `«term_::_», `«term_×_», `«term_=_», `«term_==_», `«term_!=_», `«term_≠_»,
  `«term_<_», `«term_>_», `«term_≤_», `«term_≥_», `«term_&&_», `«term_||_»,
  `«term_∧_», `«term_∈_»,
  -- tactics (provisional short list; options are rejected because their
  -- kinds aren't listed, so `optConfig` is always empty)
  `Lean.Parser.Term.byTactic, `Lean.Parser.Tactic.tacticSeq,
  `Lean.Parser.Tactic.tacticSeq1Indented, `Lean.Parser.Tactic.optConfig,
  `Lean.Parser.Tactic.«tactic_<;>_»,
  `Lean.Parser.Tactic.tacticRfl, `Lean.Parser.Tactic.exact,
  `Lean.Parser.Tactic.decide, `Lean.Parser.Tactic.simp,
  `Lean.Parser.Tactic.simpLemma, `Lean.Parser.Tactic.simpAll,
  `Lean.Parser.Tactic.omega, `Lean.Parser.Tactic.intro,
  `Lean.Parser.Tactic.apply, `Lean.Parser.Tactic.constructor,
  `Lean.Parser.Tactic.cases, `Lean.Parser.Tactic.induction,
  `Lean.Parser.Tactic.inductionAlts, `Lean.Parser.Tactic.inductionAlt,
  `Lean.Parser.Tactic.inductionAltLHS, `Lean.Parser.Tactic.elimTarget,
  `Lean.Parser.Tactic.assumption, `Lean.Parser.Tactic.tacticTrivial
]

/-- Attributes written as a plain name (`Lean.Parser.Attr.simple`) that are
allowed: they guide the compiler or the elaborator without changing what the
code computes. -/
def allowedSimpleAttrs : List Name := [`inline, `reducible]

/-- Classes that may be derived; their deriving handlers are Lean's own. -/
def allowedDerive : List Name := [`Repr, `BEq, `DecidableEq, `Inhabited, `Hashable, `Ord]

/-- Keywords and punctuation allowed outside literals and comments. A keyword
that changes a command's meaning is sometimes an atom inside an allowed kind
(`noncomputable section`, `termination_by structural`), so atoms are checked
too. -/
def allowedAtoms : List String := [
  "def", "theorem", "abbrev", "instance", "structure", "inductive", "deriving",
  "where", "private", "protected", "namespace", "section", "end",
  "fun", "let", "have", "match", "with", "if", "then", "else", "by", "s!",
  "termination_by", "decreasing_by",
  "rfl", "exact", "decide", "simp", "simp_all", "only", "omega", "intro",
  "apply", "constructor", "cases", "induction", "assumption", "trivial", "<;>",
  "Prop", "_",
  "(", ")", "[", "]", "{", "}", "⟨", "⟩", "#[", "@[", ",", ".", ":", ":=",
  "|", "=>", "↦", "·", "|>.", "?", "/--", "/-!", "-/",
  "+", "-", "*", "/", "%", "++", "::", "×", "→", "->",
  "=", "==", "!=", "≠", "<", ">", "≤", "<=", "≥", ">=", "&&", "||", "!", "¬",
  "∧", "∈"
]

/-- Name components no identifier may have, wherever it occurs (a reference, a
type, a declared name). `autoParam T tac` makes Lean evaluate the file's
constant `tac`, of type `Syntax`, and run the result as a tactic, during the
build (`notes/writable-tree.md`, "The autoParam hole"). The pretty printer
evaluates a `ParserDescr` constant named after a syntax kind
(`PrettyPrinter.runForNodeKind`). An implementation has no use for any of
them. Banning `autoParam` closes the hole; the others are a second layer. Any
component, not only the last, so that `Lean.Syntax.node` is caught. -/
def bannedComponents : List String :=
  ["autoParam", "Syntax", "ParserDescr", "TrailingParserDescr"]

/-- Whether `n` has a component in `bannedComponents`. -/
def hasBannedComponent : Name → Bool
  | .anonymous => false
  | .str p h => bannedComponents.contains h || hasBannedComponent p
  | .num p _ => hasBannedComponent p

/-- Kinds whose atoms are literal text (string, number and character literals,
doc comment text), not keywords. -/
def literalKinds : List Name :=
  [`str, `num, `char, `fieldIdx, `interpolatedStrKind, `interpolatedStrLitKind,
   `Lean.Parser.Command.commentBody]

/-- A rejection: where, and why. -/
structure Reject where
  pos : String.Pos.Raw
  why : String

/-- One open scope, as Lean keeps it: the header (one name component, or ""
for an unnamed section) and whether it is a namespace. Innermost first. -/
abbrev Scopes := List (String × Bool)

abbrev M := ExceptT Reject (StateT Scopes IO)

def fail {α : Type} (stx : Syntax) (why : String) : M α :=
  throw { pos := stx.getPos?.getD 0, why }

/-- Every identifier inside `stx`. -/
partial def idents (stx : Syntax) : List Name :=
  match stx with
  | .ident _ _ n _ => [n]
  | .node _ _ args => args.toList.flatMap idents
  | _ => []

/-- The current namespace: the namespace headers, outermost first. -/
def currNamespace (s : Scopes) : Name :=
  s.foldr (fun (h, isNs) acc => if isNs then .str acc h else acc) .anonymous

/-- A scope header's components, outermost first; `none` unless every
component is a plain string other than `_root_`. -/
def components : Name → Option (List String)
  | .anonymous => some []
  | .str p h => if h == "_root_" then none else (components p).map (· ++ [h])
  | .num .. => none

/-- Whether a name FILE declares is allowed: every component a plain string not
starting with `_`. Lean reserves names of that form for its own declarations,
and one, `X._unsafe_rec`, replaces `X`'s compiled code without changing the
`X` the kernel checks (`notes/writable-tree.md`, "The reserved-name hole").
Names are compared parsed, so `«_unsafe_rec»` counts too. -/
def isAllowedDeclName : Name → Bool
  | .anonymous => true
  | .str p h => !h.startsWith "_" && isAllowedDeclName p
  | .num .. => false

/-- Fails unless `id`, the name a declaration in `stx` declares, is an
identifier and allowed. -/
def checkDeclName (stx id : Syntax) : M Unit := do
  unless id.isIdent do fail stx "expected the declared name here"
  unless isAllowedDeclName id.getId do
    fail stx s!"declared name `{id.getId}` has a component starting with `_`"

/-- Whether any scoped extension (parser, macros, instances, simp sets, ...) has
entries for `ns` in `env`. -/
def hasScopedEntries (env : Environment) (ns : Name) : IO Bool := do
  for ext in (← scopedEnvExtensionsRef.get) do
    if (ext.ext.getState env).scopedEntries.map.contains ns then return true
  return false

/-- The extra conditions for some kinds, and the scope tracking. The scope rules
are at least as strict as Lean's (`Lean/Elab/BuiltinCommand.lean`: `addScopes`,
`elabSection`, `elabEnd`), so that in an accepted file the namespace this
program tracks is always Lean's: Lean reports a bad `end` as an error but goes
on elaborating. -/
def checkNode (env : Environment) (stx : Syntax) : M Unit := do
  match stx.getKind with
  | `Lean.Parser.Attr.simple =>
    let n := stx[0].getId
    unless allowedSimpleAttrs.contains n && stx[1].getNumArgs == 0 do
      fail stx s!"attribute `{stx}` is not allowed"
  | `Lean.Parser.Command.derivingClass =>
    for n in idents stx do
      unless allowedDerive.contains n do fail stx s!"deriving `{n}` is not allowed"
  -- Every node that declares a name (`isAllowedDeclName`); the namespace's is
  -- checked below. `let rec` would be another, but its kind isn't allowed.
  | `Lean.Parser.Command.declId => checkDeclName stx stx[0]
  | `Lean.Parser.Command.structSimpleBinder => checkDeclName stx stx[1]
  | `Lean.Parser.Command.ctor => checkDeclName stx stx[3]
  | `Lean.Parser.Term.letRecDecl =>
    -- a `where` function: `letRecDecl` → `letDecl` → `letIdDecl` or
    -- `letEqnsDecl` → `letId` → the name
    checkDeclName stx stx[2][0][0][0]
  | `Lean.Parser.Command.namespace =>
    let some cs := components stx[1].getId
      | fail stx "namespace name must be plain name components, without `_root_`"
    -- One scope per component; each new namespace activates its scoped entries.
    for h in cs do
      if h.startsWith "_" then fail stx s!"namespace `{h}` starts with `_`"
      let ns := Name.str (currNamespace (← get)) h
      if (← hasScopedEntries env ns) then
        fail stx s!"namespace `{ns}` has scoped entries, which `namespace` would activate"
      modify ((h, true) :: ·)
  | `Lean.Parser.Command.section =>
    -- `@[expose]`, `public`, `noncomputable`, `meta` before `section` are atoms
    -- (rejected by the atom list); the header must be empty here as well.
    unless stx[0].getArgs.all (fun a => a.isOfKind `null && a.getNumArgs == 0) do
      fail stx "`section` with modifiers is not allowed"
    let n := stx[2].getOptionalIdent?.getD .anonymous
    let some cs := components n
      | fail stx "section name must be plain name components, without `_root_`"
    if cs.isEmpty then modify (("", false) :: ·)
    else for h in cs do modify ((h, false) :: ·)
  | `Lean.Parser.Command.end =>
    -- Parsed as `end` [] or `end` [name []]; the inner [] holds a trailing dot
    -- (`end A.`), which Lean accepts for completion; rejected here.
    let n ← match stx[1].getArgs with
      | #[] => pure Name.anonymous
      | #[id, dot] =>
        unless id.isIdent && dot.isOfKind `null && dot.getNumArgs == 0 do
          fail stx "`end` must be followed by a name or nothing"
        pure id.getId
      | _ => fail stx "`end` must be followed by a name or nothing"
    let some cs := components n | fail stx "`end` name must be plain name components"
    let s ← get
    let expected := if cs.isEmpty then [""] else cs.reverse
    unless expected.length < s.length + 1 && (s.take expected.length).map (·.1) == expected do
      fail stx s!"`end {n}` does not match the open scopes {s.map (·.1)}"
    set (s.drop expected.length)
  | _ => pure ()

/-- Visits every node of a command, parents before children. -/
partial def visit (env : Environment) (stx : Syntax) (parent : Name := .anonymous) : M Unit := do
  match stx with
  | .missing => fail stx "parse error (missing syntax)"
  | .atom _ v =>
    unless literalKinds.contains parent || allowedAtoms.contains v do
      fail stx s!"keyword or symbol `{v}` is not allowed"
  | .ident _ _ n _ =>
    if hasBannedComponent n then
      fail stx s!"identifier `{n}` is not allowed: it has a component in `bannedComponents`"
  | .node _ k args =>
    unless allowedKinds.contains k do fail stx s!"syntax kind `{k}` is not allowed"
    checkNode env stx
    for a in args do visit env a k

/-- FILE's bytes: UTF-8, no control character other than newline, no byte order mark. -/
def checkText (bytes : ByteArray) : Except String String := do
  let some text := String.fromUTF8? bytes | throw "FILE is not valid UTF-8"
  for b in bytes.toList do
    if b < 0x20 && b != 0x0a then throw s!"FILE contains the control byte {b}"
    if b == 0x7f then throw "FILE contains the control byte 127"
  if text.contains (Char.ofNat 0xFEFF) then throw "FILE contains a byte order mark (U+FEFF)"
  return text

/-- The header: plain `import X` lines only, each X among the allowed imports. -/
def checkHeader (hdr : Syntax) (allowed : List Name) : Except String (Array Import) := do
  unless hdr[0].getNumArgs == 0 && hdr[1].getNumArgs == 0 do
    throw "the header may hold only `import` lines (no `module`, no `prelude`)"
  let mut imports := #[{ module := `Init : Import }]
  for imp in hdr[2].getArgs do
    let atoms := imp.getArgs.toList.filterMap fun a => if a.isAtom then some a.getAtomVal else none
    let flat := imp.getArgs.toList.flatMap fun a => if a.isOfKind `null then a.getArgs.toList else [a]
    let hasModifier := flat.any fun a => !a.isIdent && !(a.isAtom && a.getAtomVal == "import")
    match idents imp with
    | [n] =>
      if hasModifier || atoms != ["import"] then throw s!"import of `{n}` has a modifier"
      unless allowed.contains n do throw s!"import of `{n}` is not allowed"
      imports := imports.push { module := n }
    | _ => throw "malformed import"
  return imports

unsafe def main (args : List String) : IO UInt32 := do
  let some file := args.head? | IO.println "usage: CheckImplementation.lean FILE [IMPORT ...]"; return 2
  let allowed := args.tail.map String.toName
  let report (pos? : Option Position) (why : String) : IO UInt32 := do
    let where_ := match pos? with | some p => s!"{file}:{p.line}:{p.column + 1}: " | none => s!"{file}: "
    IO.println s!"REJECTED {where_}{why}"
    return 1
  let text ← match checkText (← IO.FS.readBinFile file) with
    | .ok t => pure t
    | .error e => return ← report none e
  let ictx := mkInputContext text file
  let (hdr, mps, msgs) ← parseHeader ictx
  if msgs.hasErrors then return ← report none "the header doesn't parse"
  let imports ← match checkHeader hdr allowed with
    | .ok i => pure i
    | .error e => return ← report none e
  initSearchPath (← findSysroot)
  -- Imports only modules allowed by the caller: Lean's core and frozen modules.
  enableInitializersExecution
  let env ← importModules imports {} (loadExts := true)
  let mut mps := mps
  let mut msgs := msgs
  let mut scopes : Scopes := []
  repeat
    let (cmd, mps', msgs') := parseCommand ictx { env, options := {} } mps msgs
    mps := mps'
    if msgs'.hasErrors then
      return ← report (some (ictx.fileMap.toPosition (cmd.getPos?.getD 0))) "parse error"
    msgs := msgs'
    -- Stop at the end of the file only: `#exit` also counts as terminal for
    -- Lean, and is rejected below like any other command not on the list.
    if cmd.isOfKind ``Command.eoi then break
    match ← ((visit env cmd).run).run scopes with
    | (.ok (), s) => scopes := s
    | (.error r, _) => return ← report (some (ictx.fileMap.toPosition r.pos)) r.why
  IO.println s!"ok {file}"
  return 0
