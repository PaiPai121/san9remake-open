#!/usr/bin/env python3
"""Build the Apple Silicon libraries for the supplied WMV3 movies."""
import hashlib
import json
from pathlib import Path
import os
import platform
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FFMPEG = "ffmpeg-8.0.1"
ARCHIVE_SHA256 = "05ee0b03119b45c0bdb4df654b96802e909e0a752f72e4fe3794f487229e5a41"
DEPLOYMENT_TARGET = "13.0"
LIBRARIES = ("libavformat.62.dylib", "libavcodec.62.dylib", "libswscale.9.dylib", "libavutil.60.dylib")
NATIVE = ROOT / "game/native"
EXTENSION = "libsan9_movie_video.macos.arm64.dylib"
CONFIGURE = [
    "--arch=arm64", "--disable-autodetect", "--disable-everything", "--disable-network",
    "--disable-programs", "--disable-doc", "--disable-avdevice", "--disable-avfilter",
    "--disable-swresample", "--disable-static", "--enable-shared", "--disable-gpl",
    "--disable-nonfree", "--install-name-dir=@loader_path",
    "--enable-demuxer=avi", "--enable-decoder=wmv3,mp3float", "--enable-parser=mpegaudio",
]


def digest(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def dependencies(path):
    output = subprocess.check_output(["otool", "-L", str(path)], text=True)
    names = [line.strip().split(" (", 1)[0] for line in output.splitlines()[1:]]
    permitted = {"@loader_path/" + name for name in LIBRARIES} | {"@rpath/" + EXTENSION}
    for name in names:
        if name not in permitted and not name.startswith(("/usr/lib/", "/System/Library/")):
            raise RuntimeError(f"{path.name} depends on {name}")
    return names


def retire_build(work):
    # The private build directory only contains regenerable inputs and outputs
    # from the subprocesses above, which have exited. Archive/licenses and the
    # active dylibs are outside the directory.
    device = ROOT.stat().st_dev
    assert work.resolve(strict=True) == work and work.is_relative_to(ROOT)
    entries = [work, *work.rglob("*")]
    for path in entries:
        status = path.lstat()
        assert status.st_dev == device
        assert path.resolve(strict=True).is_relative_to(work)
    size = sum(path.lstat().st_blocks * 512 for path in entries if path.is_file())
    shutil.rmtree(work)
    print(f"Retired {len(entries)} generated build entries ({size} allocated bytes).")


def main():
    if platform.system() != "Darwin" or platform.machine() != "arm64":
        raise SystemExit("The macOS opening decoder must be built on Apple Silicon.")
    sources = ROOT / "engine/movie-ffmpeg"
    archive = sources / (FFMPEG + ".tar.xz")
    if not archive.is_file() or digest(archive) != ARCHIVE_SHA256:
        raise SystemExit(f"Expected the verified source archive at {archive}. See README.md.")
    assert sources.resolve(strict=True) == sources and sources.stat().st_dev == ROOT.stat().st_dev
    work = Path(tempfile.mkdtemp(prefix="build-", dir=sources))
    sdk = work / "install"
    env = dict(os.environ, MACOSX_DEPLOYMENT_TARGET=DEPLOYMENT_TARGET)
    with tarfile.open(archive) as source_tar:
        source_tar.extractall(work, filter="data")
    source = work / FFMPEG
    patch = ROOT / "native/wmv3-final-skip.patch"
    subprocess.run(["patch", "-p1", "-i", str(patch)], cwd=source, check=True)
    configure = ["./configure", f"--prefix={sdk}", *CONFIGURE]
    subprocess.run(configure, cwd=source, env=env, check=True)
    subprocess.run(["make", "-s", "-j", "6", "install"], cwd=source, env=env, check=True)

    # Place the extension next to the libraries during link and dependency
    # validation, matching both the project layout and Contents/Frameworks.
    libraries = sdk / "lib"
    candidate = libraries / EXTENSION
    src = ("native/movie_video.c", "native/movie_video_extension.c")
    command = [
        "cc", "-std=c11", "-Wall", "-Wextra", "-Werror",
        "-Wno-cast-function-type-mismatch", "-O2", "-dynamiclib", "-arch", "arm64",
        "-I" + str(sdk / "include"), *src, "-L" + str(libraries),
        "-lavformat", "-lavcodec", "-lavutil", "-lswscale",
        "-Wl,-install_name,@rpath/" + EXTENSION, "-o", str(candidate),
    ]
    subprocess.run(command, cwd=ROOT, env=env, check=True)
    files = {}
    for name in (*LIBRARIES, EXTENSION):
        path = libraries / name
        arch = subprocess.check_output(["lipo", "-archs", str(path)], text=True).strip()
        if arch != "arm64":
            raise RuntimeError(f"{name}: expected arm64, got {arch}")
        files[name] = {"sha256": digest(path), "loads": dependencies(path)}
    for movie_id in (8, 19):
        subprocess.run([
            "python3", "-B", "tools/verify_original_movie_video.py", "--library", str(candidate),
            "--movie-id", str(movie_id),
        ], cwd=ROOT, check=True)
    for name in files:
        if (NATIVE / name).exists() and digest(NATIVE / name) == files[name]["sha256"]:
            continue
        staged = work / name
        shutil.copy(libraries / name, staged)
        staged.replace(NATIVE / name)
    shutil.copyfile(source / "COPYING.LGPLv2.1", NATIVE / "FFmpeg-COPYING.LGPLv2.1.txt")
    manifest = {
        "ffmpeg_archive": f"https://ffmpeg.org/releases/{archive.name}",
        "ffmpeg_sha256": ARCHIVE_SHA256,
        "patches": {str(patch.relative_to(ROOT)): digest(patch)},
        "configure": CONFIGURE,
        "architecture": "arm64",
        "macos_deployment_target": DEPLOYMENT_TARGET,
        "files": files,
        "source": {name: digest(ROOT / name) for name in (*src, "native/movie_video.h", "engine/gdextension_interface.h")},
        "regenerate": "python3 tools/build_movie_video.py",
    }
    (NATIVE / "movie-video-build.json").write_text(json.dumps(manifest, indent=2) + "\n")
    retire_build(work)


if __name__ == "__main__":
    main()
