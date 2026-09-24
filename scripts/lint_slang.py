#!/usr/bin/env python3
"""Optional independent SystemVerilog elaboration using pyslang 12.0.0."""
import json
from pathlib import Path
import pyslang
ROOT=Path(__file__).resolve().parents[1]

def main():
    c=pyslang.ast.Compilation()
    sources=(ROOT/'rtl'/'files.f').read_text().splitlines()
    for path in sources+[str(p.relative_to(ROOT)) for p in sorted((ROOT/'tb').glob('*.sv'))]:
        c.addSyntaxTree(pyslang.syntax.SyntaxTree.fromFile(str(ROOT/path)))
    ds=c.getAllDiagnostics();errors=sum(d.isError() for d in ds)
    (ROOT/'reports'/'slang_diagnostics.txt').write_text(pyslang.DiagnosticEngine.reportAll(c.sourceManager,ds))
    result={'pyslang_version':pyslang.__version__,'errors':errors,'diagnostics':len(ds)}
    (ROOT/'reports'/'slang_results.json').write_text(json.dumps(result,indent=2)+'\n')
    print(result);raise SystemExit(bool(errors))
if __name__=='__main__':main()
