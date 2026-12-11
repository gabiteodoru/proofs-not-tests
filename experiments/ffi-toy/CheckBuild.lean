import Lean
open Lean

/-!
# The check of the built implementation (DRAFT, Dec 11, 2026; not yet audited)

Usage, from the folder holding the problem's Lean project, after
`lake build Toy.Export:c` and before anything is compiled from its C:
  `lean --run ../CheckBuild.lean`
Exit 0 and `ok` if the built module `Implementation` passes; exit 1 and every
reason it fails otherwise. It must run on the Lean version the module was built
with: `build.sh` fixes it to the pinned release and checks it (`LEAN_PIN` in
`sandbox/common.sh`). `audit.sh` doesn't run it (`notes/post-build-check.md`,
"Where it runs").

Why it exists: Lean's compiler doesn't compile the definitions the kernel
checked. It compiles from its own records (the compiled code, IR, and the
intermediate forms, LCNF), and a module can make those differ from its
definitions: by declaring a name the compiler uses itself (`X._unsafe_rec`),
by an attribute (`implemented_by`, `extern`), or by code run during the build
that writes the records (Lean issue #16435). `CheckImplementation.lean`, run
before the build, is meant to rule all of these out. This program is a second,
independent layer: it reads what the build wrote, and rejects it unless the
records belong to the module's own declarations in the forms Lean itself
makes. Plan, experiments and the forgeries it was tested on:
`notes/post-build-check.md`.

How: it loads the built `Implementation.olean`, from `.lake/build/lib/lean`
only, with `importModules`, without enabling initializers, so no code of the
module runs. Then it checks four rules (agreed with the user, Dec 11):
1. kernel constants: a constant is `partial` exactly when its last name
   component is `_unsafe_rec`, and then it is the compiled form of a
   non-`partial` definition of the module (only Lean makes `partial`
   constants in a file the allowlist accepts); an `unsafe` constant is
   `X.ctorIdx._impl` for an inductive `X` of the module;
2. compiler records (IR, and the LCNF base, mono and impure-signature
   forms): every name is one Lean assigns to this module, and none appears
   twice in one record;
3. `implemented_by`: only `X.ctorIdx -> X.ctorIdx._impl`, which Lean adds
   itself for an inductive `X` of the module;
4. the module has entries only in the extensions on `allowedExtensions`.

Known limits:
- It inspects the records the build wrote; it doesn't recompile and compare.
  So it can't tell honest compiled code from different, well-formed code for
  the module's own declaration, and if agent code runs during the build (a
  hole in `CheckImplementation.lean`), that code can also forge everything
  this program reads. Against that, the allowlist is the only layer.
- The contents of the extensions on `allowedExtensions` other than those in
  rules 1-3 aren't inspected.
- It is tested, not proved, like the allowlist.
- On a Lean upgrade, re-run the experiment in `notes/post-build-check.md`:
  the names Lean generates and its extensions change between releases.
-/

set_option autoImplicit false

/-- The module this program checks (fixed by `README-infrastructure.md`,
"Problem layout"). -/
def implModule : Name := `Implementation

/-- Where `lake build` writes it, relative to the Lean project's folder. -/
def buildLib : System.FilePath := ".lake/build/lib/lean"

/-- Loads the built module and the modules it imports, from `buildLib` and
the toolchain's own library only (not from `LEAN_PATH`), without running any
of their code. Returns the environment and the module's index in it. -/
def load : IO (Environment × ModuleIdx) := do
  searchPathRef.set (buildLib :: (← getBuiltinSearchPath (← findSysroot)))
  let olean ← findOLean implModule
  unless olean == buildLib / "Implementation.olean" do
    throw <| IO.userError s!"`{implModule}` was found at {olean}, not in {buildLib}"
  let env ← importModules #[{ module := implModule }] {}
  let some idx := env.getModuleIdx? implModule
    | throw <| IO.userError s!"`{implModule}` is not in the loaded environment"
  return (env, idx)

/-- Whether Lean assigns the name `n` to the module `idx`: one of its kernel
constants, or a name its compiler generated while compiling it (the `.olean`
lists both). -/
def inModule (env : Environment) (idx : ModuleIdx) (n : Name) : Bool :=
  env.getModuleIdxFor? n == some idx

/-- Whether `n` is an inductive type declared in the module `idx`. -/
def isOwnInductive (env : Environment) (idx : ModuleIdx) (n : Name) : Bool :=
  inModule env idx n && match env.find? n with
    | some (.inductInfo _) => true
    | _ => false

/-- Rule 1, the module's kernel constants. A `partial` constant is the
compiled form Lean makes for a recursive definition `f`, named
`f._unsafe_rec`; a user-declared `f._unsafe_rec` would replace `f`'s compiled
code, and isn't `partial`. The only `unsafe` constant Lean makes for the
allowed features is `X.ctorIdx._impl`, for an inductive `X`. -/
def checkConstants (env : Environment) (idx : ModuleIdx) : Array String := Id.run do
  let mut bad := #[]
  for c in env.header.moduleData[idx.toNat]!.constants do
    let n := c.name
    let isUnsafeRec := match n with
      | .str _ "_unsafe_rec" => true
      | _ => false
    if c.isPartial && !isUnsafeRec then
      bad := bad.push s!"rule 1: `{n}` is `partial` but isn't named `f._unsafe_rec`"
    if isUnsafeRec then
      if !c.isPartial then
        bad := bad.push s!"rule 1: `{n}` is named like a compiled form but isn't `partial`"
      match env.find? n.getPrefix with
      | some (.defnInfo d) =>
        unless inModule env idx n.getPrefix && d.safety == .safe do
          bad := bad.push s!"rule 1: `{n}` isn't the compiled form of a safe definition of the module"
      | _ =>
        bad := bad.push s!"rule 1: `{n}` isn't the compiled form of a definition"
    if c.isUnsafe then
      let ok := match n with
        | .str (.str x "ctorIdx") "_impl" => isOwnInductive env idx x
        | _ => false
      unless ok do
        bad := bad.push s!"rule 1: `{n}` is `unsafe` but isn't `X.ctorIdx._impl` for an inductive `X` of the module"
  return bad

/-- Rule 2 for one record: every name in `names` is assigned to the module,
and none appears twice. A name assigned to another module would give that
module's function different compiled code (#16435's "push their own IR"); a
name appearing twice means two definitions were compiled under one name, as
with a user-declared `f._unsafe_rec`. -/
def checkRecordNames (env : Environment) (idx : ModuleIdx) (record : String)
    (names : Array Name) : Array String := Id.run do
  let mut bad := #[]
  let mut seen : NameSet := {}
  for n in names do
    unless inModule env idx n do
      let owner := match env.getModuleIdxFor? n with
        | some i => s!"module `{env.header.moduleNames[i.toNat]!}`"
        | none => "no module"
      bad := bad.push s!"rule 2: {record} has `{n}`, a name Lean assigns to {owner}"
    if seen.contains n then
      bad := bad.push s!"rule 2: {record} has `{n}` twice"
    seen := seen.insert n
  return bad

/-- Rule 2, the compiler's records for the module: its IR (both the part
stored in the `.olean` and the part kept for the interpreter) and its LCNF
forms at each stored phase. -/
def checkCompilerRecords (env : Environment) (idx : ModuleIdx) : Array String :=
  checkRecordNames env idx "IR" ((IR.declMapExt.getModuleEntries env idx).map (·.name)) ++
  checkRecordNames env idx "IR (interpreter part)"
    ((IR.declMapExt.getModuleIREntries env idx).map (·.name)) ++
  checkRecordNames env idx "LCNF base"
    ((Compiler.LCNF.baseExt.getModuleEntries env idx).map (·.name)) ++
  checkRecordNames env idx "LCNF mono"
    ((Compiler.LCNF.monoExt.getModuleEntries env idx).map (·.name)) ++
  checkRecordNames env idx "LCNF impure signatures"
    ((Compiler.LCNF.impureSigExt.getModuleEntries env idx).map (·.name))

/-- Rule 3, the module's `implemented_by` entries, each of which makes the
compiler use another constant's code. The allowlist bans the attribute; Lean
adds only `X.ctorIdx -> X.ctorIdx._impl` itself, for an inductive `X`. -/
def checkImplementedBy (env : Environment) (idx : ModuleIdx) : Array String := Id.run do
  let mut bad := #[]
  for (decl, impl) in Compiler.implementedByAttr.ext.getModuleEntries env idx do
    let ok := match decl with
      | .str x "ctorIdx" => impl == decl ++ `_impl && isOwnInductive env idx x
      | _ => false
    unless ok do
      bad := bad.push s!"rule 3: `{decl}` is implemented by `{impl}`"
  return bad

/-- The extensions in which the module may have entries: those an honest build
of the allowlist's accepting fixtures (`attacks/allowlist/good-*.lean`) and of
the placeholder `lean/Implementation.lean` wrote, Lean 4.36.0, Dec 11
(`notes/post-build-check.md`). An entry elsewhere (an `extern` or `export`
attribute, a `csimp` lemma, an initializer, ...) means the module did
something those don't. Widen it only for a feature the allowlist accepts.
Written as printed (`toString`), since names with a numeric component, such
as those of private declarations, have no backtick form. -/
def allowedExtensions : List String := [
  -- declarations, names, documentation
  "Lean.protectedExt", "_private.Lean.Namespace.0.Lean.namespacesExt",
  "Lean.declRangeExt", "Lean.docStringExt",
  "_private.Lean.DocString.Extension.0.Lean.moduleDocExt", "Lean.deprecatedModuleExt",
  "_private.Lean.Util.CollectAxioms.0.Lean.exportedAxiomsExt",
  "_private.Lean.ExtraModUses.0.Lean.extraModUses",
  "_private.Lean.Compiler.ModPkgExt.0.Lean.modPkgExt",
  -- what Lean generates for inductives, structures, recursion and `match`
  "Lean.auxRecExt", "_private.Lean.AuxRecursor.0.Lean.sparseCasesOnExt", "Lean.noConfusionExt",
  "recExt", "Lean.projectionFnInfoExt", "_private.Lean.Structure.0.Lean.structureExt",
  "Lean.Meta.Match.Extension.extension",
  "_private.Lean.Meta.Constructions.SparseCasesOn.0.Lean.Meta.sparseCasesOnInfoExt",
  "Lean.Elab.Structural.eqnInfoExt", "Lean.Elab.WF.eqnInfoExt",
  -- attributes and instances Lean adds, or the allowed source sets
  "reducibilityCore", "Lean.Meta.instanceExtension", "Lean.backwardDefeqAttr", "Lean.defeqAttr",
  "Lean.Meta.simpExtension", "Lean.Meta.completionBlackListExt", "Lean.Elab.Term.elabAsElim",
  "_private.Lean.Meta.MethodSpecs.0.Lean.methodSpecsAttr", "Lean.Meta.Grind.grindExt",
  -- the compiler (rules 2 and 3 check the first three's contents)
  "Lean.IR.declMapExt", "Lean.Compiler.implementedByAttr", "Lean.Compiler.inlineAttrs",
  "Lean.Compiler.LCNF.baseExt", "Lean.Compiler.LCNF.monoExt", "Lean.Compiler.LCNF.impureSigExt",
  "Lean.Compiler.LCNF.monoTypeExt",
  "_private.Lean.Compiler.LCNF.MonoTypes.0.Lean.Compiler.LCNF.trivialStructureInfoExt",
  "_private.Lean.Compiler.LCNF.ToImpureType.0.Lean.Compiler.LCNF.impureTypeExt",
  "_private.Lean.Compiler.LCNF.ToImpureType.0.Lean.Compiler.LCNF.impureTrivialStructureInfoExt",
  "_private.Lean.Compiler.LCNF.ToImpureType.0.Lean.Compiler.LCNF.ctorLayoutExt",
  "_private.Lean.Compiler.LCNF.Specialize.0.Lean.Compiler.LCNF.Specialize.specCacheExt",
  "Lean.Compiler.LCNF.UnreachableBranches.functionSummariesExt"]

/-- Rule 4, the extensions the module has entries in, as stored in its
`.olean`. -/
def checkExtensions (env : Environment) (idx : ModuleIdx) : Array String := Id.run do
  let mut bad := #[]
  for (ext, entries) in env.header.moduleData[idx.toNat]!.entries do
    if !entries.isEmpty && !allowedExtensions.contains (toString ext) then
      bad := bad.push s!"rule 4: entries in extension `{ext}`"
  return bad

def main : IO UInt32 := do
  let (env, idx) ← load
  let bad := checkConstants env idx ++ checkCompilerRecords env idx ++
    checkImplementedBy env idx ++ checkExtensions env idx
  if bad.isEmpty then
    IO.println s!"ok {implModule}"
    return 0
  for b in bad do
    IO.println s!"REJECTED {implModule}: {b}"
  return 1
