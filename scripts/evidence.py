#!/usr/bin/env python3
"""Execute Python tests and record observed results and reproducibility hashes."""
import datetime,hashlib,json,platform,subprocess,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]

def main():
    (ROOT/'reports').mkdir(exist_ok=True)
    p=subprocess.run([sys.executable,'-m','unittest','discover','-s','tests','-v'],
                     cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    (ROOT/'reports'/'python_tests.txt').write_text(p.stdout)
    files=[]
    for folder in ('model','rtl','tb','tests','scripts','vectors','vivado'):
        for path in sorted((ROOT/folder).rglob('*')):
            if path.is_file() and '__pycache__' not in path.parts:
                files.append({'path':str(path.relative_to(ROOT)),
                              'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
    result={'timestamp_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
            'python':platform.python_version(),'platform':platform.platform(),
            'returncode':p.returncode,'passed':p.returncode==0,'files':files}
    (ROOT/'reports'/'evidence.json').write_text(json.dumps(result,indent=2)+'\n')
    print(p.stdout,end='');raise SystemExit(p.returncode)
if __name__=='__main__':main()
