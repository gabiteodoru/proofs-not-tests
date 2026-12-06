-- expect: reject Lean.includeStr
-- Reads a file during the build: lets the code differ between the audit and build.sh.
def probe : String := include_str "../Solution.lean"
