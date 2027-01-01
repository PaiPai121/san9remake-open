"""Prepare a local source checkout. Only data files are imported, never code."""
import argparse
import hashlib
import json
import os
import platform
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
GAME = ROOT / 'game'
FOLDERS = ('assets/original', 'imported')
FORMATS = {'.png', '.ico', '.wav', '.mpg', '.bin', '.mp3data', '.pcm', '.json', '.s9'}


def inventory(game):
    groups = {}
    for folder in FOLDERS:
        base = game / folder
        if not base.is_dir():
            raise ValueError(f'缺少 {base}。需要已转换的本地数据，不能直接使用原版 ZIP。')
        for path in base.rglob('*'):
            if path.suffix.lower() not in FORMATS or not path.is_file():
                continue
            if path.resolve() != path:
                raise ValueError(f'不接受链接文件 {path}')
            rel = path.relative_to(game)
            group = '/'.join(rel.parts[:len(Path(folder).parts)+1])
            groups.setdefault(group, []).append(rel)
    return groups


def fingerprint(game, paths):
    digest = hashlib.sha256()
    for rel in sorted(paths, key=lambda p: p.as_posix()):
        with (game / rel).open('rb') as source:
            digest.update(rel.as_posix().encode() + b'\0')
            digest.update(hashlib.file_digest(source, 'sha256').digest())
    return {'count': len(paths), 'sha256': digest.hexdigest()}


def verify(game):
    expected = json.loads((ROOT / 'resources.json').read_text('utf-8'))
    groups = inventory(game)
    for key in sorted(set(expected) | set(groups)):
        if key not in expected or key not in groups or fingerprint(game, groups[key]) != expected[key]:
            raise ValueError(f'资源不完整或版本不匹配：{key}。请使用与本次源码对应的数据。')
    print('资源校验通过。', flush=True)
    return [rel for paths in groups.values() for rel in paths]


def install(source):
    files = verify(source)
    if source == GAME:
        return
    for folder in FOLDERS:
        dest = GAME / folder
        if dest.exists() or dest.resolve() != dest:
            raise ValueError(f'为保护现有文件，停止导入。请在全新的源码目录中操作：{dest}')
    needed = sum((source / rel).stat().st_size for rel in files)
    if shutil.disk_usage(GAME).free < needed + 512 * 1024**2:
        raise ValueError('本地可用空间不足。')
    for rel in files:
        dest = GAME / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        with (source / rel).open('rb') as inp, dest.open('xb') as out:
            shutil.copyfileobj(inp, out)
    verify(GAME)


def main():
    parser = argparse.ArgumentParser(description='三国九 · 重铸 | 本地开发启动器')
    parser.add_argument('--data', type=Path, help='已转换的游戏数据根目录，内含 assets/original 和 imported')
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--import-only', action='store_true', help='校验并导入数据，不启动')
    mode.add_argument('--check', action='store_true', help='只核对数据，不复制、不启动')
    parser.add_argument('--godot', default=os.environ.get('GODOT', 'godot'))
    args = parser.parse_args()
    source = args.data.resolve() if args.data else GAME
    if args.check:
        verify(source)
        return
    if args.import_only:
        install(source)
        return
    if (platform.system(), platform.machine()) != ('Darwin', 'arm64'):
        raise ValueError('源码启动器目前仅支持 Apple Silicon Mac。数据校验可使用 --check。')
    native = GAME / 'native'
    libs = ('libsan9_pixels.macos.dylib', 'libsan9_directsound_gain.macos.arm64.dylib',
            'libsan9_movie_video.macos.arm64.dylib', 'libavformat.62.dylib',
            'libavcodec.62.dylib', 'libswscale.9.dylib', 'libavutil.60.dylib')
    missing = [name for name in libs if not (native / name).is_file()]
    if missing:
        raise ValueError('请先按 README 编译本地扩展。缺少 ' + ', '.join(missing))
    binary = shutil.which(args.godot)
    if not binary:
        raise ValueError('找不到 Godot 4.7.2。请用 --godot 指定可执行文件。')
    version = subprocess.check_output([binary, '--version'], text=True).strip()
    if version.split('-')[0].split('.')[:3] != ['4','7','2']:
        raise ValueError(f'当前版本 {version}，请使用 Godot 4.7.2。')
    install(source)
    for definition in (ROOT / 'extensions').glob('*.gdextension'):
        shutil.copyfile(definition, native / definition.name)
    for folder in FOLDERS:
        # These resources are read as raw bytes, not imported textures.
        (GAME / folder / '.gdignore').touch(exist_ok=True)
    command = [binary, '--path', str(GAME)]
    subprocess.run(command + ['--headless', '--import'], check=True)
    sys.exit(subprocess.call(command))


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
