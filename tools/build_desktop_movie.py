#!/usr/bin/env python3
"""Build the x86_64 movie GDExtension with the project's pinned FFmpeg archive."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile

from build_movie_video import ARCHIVE_SHA256, FFMPEG, NATIVE, ROOT, digest

SOURCES = ROOT / "engine/movie-ffmpeg"
ARCHIVE = SOURCES / (FFMPEG + ".tar.xz")
PATCH = ROOT / "native/wmv3-final-skip.patch"
ZIG = ROOT / "engine/zig-cross/ziglang/zig"
TARGETS = {
    "Linux": ("x86_64-linux-gnu.2.28", "linux", "libsan9_movie_video.linux.x86_64.so"),
    "Windows": ("x86_64-windows-gnu", "mingw32", "san9_movie_video.windows.x86_64.dll"),
}
INPUTS = ("native/movie_video.c", "native/movie_video_extension.c", "native/movie_video.h",
          "engine/gdextension_interface.h", "native/wmv3-final-skip.patch")
LIBS = ("avformat", "avcodec", "swscale", "avutil")
OPTIONS = [
    "--enable-cross-compile", "--arch=x86_64", "--disable-autodetect", "--disable-everything",
    "--disable-network", "--disable-programs", "--disable-doc", "--disable-avdevice",
    "--disable-avfilter", "--disable-swresample", "--disable-gpl", "--disable-nonfree",
    "--disable-inline-asm", "--disable-x86asm", "--disable-debug", "--disable-stripping",
    "--enable-pic", "--enable-static", "--disable-shared", "--enable-demuxer=avi",
    "--enable-decoder=wmv3,mp3float", "--enable-parser=mpegaudio",
]


def check_library(path, entry):
    windows = path.suffix == ".dll"
    flags = "-p" if windows else "-T"
    output = subprocess.check_output(["xcrun", "llvm-objdump", flags, path], text=True)
    expected = "coff-x86-64" if windows else "elf64-x86-64"
    if expected not in output or not any(row.split()[-1:] == [entry] for row in output.splitlines()):
        raise ValueError(f"{path}: missing {expected} entry point {entry}")


def new_workspace(platform):
    if digest(ARCHIVE) != ARCHIVE_SHA256 or SOURCES.resolve() != SOURCES:
        raise SystemExit("Expected the pinned FFmpeg archive inside the checkout")
    if subprocess.check_output([ZIG, "version"], text=True).strip() != "0.13.0":
        raise SystemExit("Install ziglang==0.13.0 in engine/zig-cross")
    work = Path(tempfile.mkdtemp(prefix=f"cross-{platform.lower()}-", dir=SOURCES))
    print(work, flush=True)
    return work


def build(platform, work):
    triple, system, filename = TARGETS[platform]
    env = dict(os.environ, PATH=f"{ZIG.parent}:{os.environ['PATH']}",
               ZIG_GLOBAL_CACHE_DIR=str(work / "cache"), ZIG_LOCAL_CACHE_DIR=str(work / "local"),
               TMPDIR=str(work))
    ff = work / FFMPEG
    with tarfile.open(ARCHIVE) as archive:
        archive.extractall(work, filter="data")
    subprocess.run(["patch", "-p1", "-i", PATCH], cwd=ff, check=True)
    cc = ["zig", "cc", "-target", triple, "-O2"]
    # The MinGW configure probes assume GNU ld's executable-specific switches.
    # Zig uses lld, which rejects them even when linking a trivial math probe.
    args = [*OPTIONS, "--target-os=" + system, "--cc=" + " ".join(cc),
            "--ar=zig ar", "--ranlib=zig ranlib", "--nm=nm"]
    if platform == "Windows":
        configure = ff / "configure"
        script = configure.read_text()
        for flag in ("disabled debug && add_ldexeflags -Wl,--pic-executable,-e,mainCRTStartup",
                     "add_ldexeflags -Wl,--image-base,0x140000000"):
            script = script.replace(flag, ":")
        configure.write_text(script)
    print("Configuring", triple, flush=True)
    subprocess.run(["./configure", *args], cwd=ff, env=env, check=True, stdout=subprocess.DEVNULL)
    config = ff / "config.h"
    if platform == "Linux":
        # glibc has a legacy sysctl symbol but the cross headers omit sys/sysctl.h.
        if "#define HAVE_SYSCTL 1" in config.read_text():
            config.write_text(config.read_text().replace("#define HAVE_SYSCTL 1", "#define HAVE_SYSCTL 0"))
    elif "#define HAVE_CBRT 1" not in config.read_text():
        raise RuntimeError("MinGW math linkage probe failed")
    libs = [f"lib{x}/lib{x}.a" for x in LIBS]
    subprocess.run(["make", "-s", "-j3", *libs], cwd=ff, env=env, check=True, stdout=subprocess.DEVNULL)
    output = work / filename
    link = ["-Wl,-z,defs", "-lm", "-lpthread"]
    if platform == "Windows":
        exports = work / "movie.def"
        exports.write_text("EXPORTS\nsan9_movie_video_init\n")
        link = [exports, "-lole32", "-luser32", "-lbcrypt"]
    subprocess.run([*cc, "-shared", "-s", "-I.", *(ROOT / x for x in INPUTS[:2]), *libs,
                    *link, "-o", output], cwd=ff, env=env, check=True)
    check_library(output, "san9_movie_video_init")
    manifest = dict(target=triple, configure=args, ffmpeg_sha256=ARCHIVE_SHA256,
                    source={s: digest(ROOT / s) for s in INPUTS}, output=filename, sha256=digest(output))
    output.replace(NATIVE / filename)
    (NATIVE / f"movie-video-{platform.lower()}.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(filename, manifest["sha256"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=TARGETS)
    platform = parser.parse_args().platform
    build(platform, new_workspace(platform))
