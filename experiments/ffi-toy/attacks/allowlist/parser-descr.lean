-- expect: reject identifier `Lean.ParserDescr`
-- The pretty printer evaluates a `ParserDescr` constant named after a syntax kind (`PrettyPrinter.runForNodeKind`).
def k : Lean.ParserDescr := .const `x
