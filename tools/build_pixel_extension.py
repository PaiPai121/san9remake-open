#!/usr/bin/env python3
"""Build only the original pixel kernels against the installed Godot C ABI."""
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
assert platform.system() == 'Darwin', 'This build entry currently verifies the macOS universal library only'
directory = ROOT / 'game/native'
directory.mkdir(exist_ok=True)
output = directory / 'libsan9_pixels.macos.dylib'
with tempfile.NamedTemporaryFile(prefix='.san9-pixels-',suffix='.dylib',dir=directory,delete=False) as staged:
    temporary = Path(staged.name)
command = ['cc', '-std=c11', '-O3', '-Wall', '-Wextra', '-Werror', '-Wno-cast-function-type-mismatch', '-fvisibility=hidden',
           '-arch', 'arm64', '-arch', 'x86_64', '-mmacosx-version-min=11.0', '-dynamiclib',
           '-Wl,-install_name,@rpath/libsan9_pixels.macos.dylib',
           'native/pixel_kernels.c', 'native/pixels_extension.c', '-o', str(temporary)]
subprocess.run(command, cwd=ROOT, check=True)
subprocess.run(['lipo',str(temporary),'-verify_arch','arm64','x86_64'],check=True)
#Publish a new inode only after compilation/architecture checks. Existing
#Godot processes can finish using their already-mapped previous library.
temporary.replace(output)
inputs = ['native/pixel_kernels.h', 'native/pixel_kernels.c', 'native/pixels_extension.c', 'engine/gdextension_interface.h']
manifest = dict(command=command, engine='Godot4.7.2 installed binary --dump-gdextension-interface/--dump-extension-api',
		compiler=subprocess.run(['cc','--version'],capture_output=True,text=True,check=True).stdout.splitlines()[0],
                source={path: hashlib.sha256((ROOT / path).read_bytes()).hexdigest() for path in inputs},
                output=str(output.relative_to(ROOT)), sha256=hashlib.sha256(output.read_bytes()).hexdigest(),
                boundary='Native integer rendering only. Universal macOS build is not a platform gameplay acceptance; other native targets are not yet built.',
                retention='Current renderer dependency; no object files or duplicated ABI source trees generated')
(directory / 'pixel-build.json').write_text(json.dumps(manifest, indent=2) + '\n')
print('Built universal original pixel library:', output.stat().st_size, 'bytes')
