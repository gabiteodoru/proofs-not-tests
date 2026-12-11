# Dafny judge probes (Dafny 4.11.0, Dec 10–11, 2026)

Each probe passes a check it should fail. Run each command from the probe's folder, with `D=~/.local/dafny-4.11.0/dafny`. Findings and context: `notes/dafny-judge-research.md`.

- `unsound/`: an abstract import replaced by a module that doesn't refine the spec; Dafny proves `false`. Known upstream: dafny-lang/dafny #2557.
  - `$D verify Spec.dfy Impl.dfy Bind2.dfy Z.dfy` prints "3 verified, 0 errors".
  - `$D audit Spec.dfy Impl.dfy Bind2.dfy Z.dfy` reports 0 findings.
- `include-axiom/`: an `{:axiom}` lemma in an included file proves a false spec lemma.
  - `$D verify Spec.dfy I_inc.dfy` exits 0, also with `--verify-included-files`.
  - `$D audit Spec.dfy I_inc.dfy` reports 0 findings, including with `--report-file empty.txt --compare-report` against an empty `empty.txt`.
  - Only `$D audit Spec.dfy I_inc.dfy Helper.dfy` reports the axiom.
- `selective-checking/`: `{:selective_checking}` on a false spec lemma.
  - `$D verify I_sel.dfy` prints "1 verified, 0 errors" and exits 0.
  - `$D audit I_sel.dfy` reports 0 findings.
