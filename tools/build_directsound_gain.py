#!/usr/bin/env python3
"""Build the small, independent macOS arm64 DirectSound gain consumer."""
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]

def main():
    source = ROOT / 'native/directsound_gain.c'
    output = ROOT / 'game/native/libsan9_directsound_gain.macos.arm64.dylib'
    candidate = output.with_suffix('.candidate.dylib')
    command = ['cc', '-std=c11', '-Wall', '-Wextra', '-Werror', '-Wno-cast-function-type-mismatch', '-O2', '-fPIC',
               '-dynamiclib', '-arch', 'arm64', '-mmacosx-version-min=13.0',
               '-Wl,-install_name,@rpath/' + output.name,
               str(source), '-o', str(candidate)]
    subprocess.run(command, cwd=ROOT, check=True)
    candidate.replace(output)
    paths = [source, ROOT / 'engine/gdextension_interface.h',
             ROOT / 'extensions/san9_directsound_gain.gdextension', output]
    report = {'scope': 'macOS arm64 Godot 4.7 stereo centibel DSP; not device validation',
              'command': command, 'files': {str(p.relative_to(ROOT)): {
                  'sha256': hashlib.sha256(p.read_bytes()).hexdigest(), 'bytes': p.stat().st_size}
                  for p in paths}, 'retention': 'library is current product input; source/header regenerate it; no temporary candidate remains'}
    target = ROOT / 'game/native/original-directsound-gain-build.json'
    target.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report))

if __name__ == '__main__':
    main()
