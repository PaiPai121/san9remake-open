#!/usr/bin/env python3
"""Compare a supplied movie's complete decoded frames to installed FFmpeg8.

Only compact RGB hashes/timestamps are retained. This is a native decoding
comparison, not Windows MPEGMovie/D3D output, audio sync or player acceptance.
"""
import argparse
import shutil
import ctypes as C
import hashlib
import json
from pathlib import Path
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def reference_avi(ffmpeg, path):
    """Give stock FFmpeg lookahead after byte-aligned WMV3 skip bits.

    Only the comparison copy is remuxed. The game reads the original packets.
    A streaming video-only AVI has no index offsets to relocate.
    """
    avi = subprocess.check_output([str(ffmpeg), '-nostdin', '-v', 'error', '-i', str(path),
                                   '-map', '0:v:0', '-c:v', 'copy', '-f', 'avi', '-'])
    pos = avi.index(b'movi') + 4
    result = bytearray(avi[:pos])
    while pos < len(avi):
        tag, size = struct.unpack_from('<4sI', avi, pos)
        assert tag == b'00dc' and pos + 8 + size <= len(avi)
        packet = avi[pos + 8:pos + 8 + size]
        pos += 8 + size + size % 2
        if packet and packet[-1] & 1:
            packet += b'\0'
        result.extend(struct.pack('<4sI', tag, len(packet)))
        result.extend(packet)
        if len(packet) % 2:
            result.append(0)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--movie-id', type=int, help='Verify this movie in memory, leaving the opening report untouched')
    parser.add_argument('--library', type=Path, default=ROOT / 'game/native/libsan9_movie_video.macos.arm64.dylib')
    parser.add_argument('--reference-report', type=Path, help='Compare against recorded timestamps and RGB hashes without running FFmpeg or changing the report')
    args = parser.parse_args()
    manifest = json.loads((ROOT / 'game/assets/original/movies/index.json').read_text())
    entries = manifest['entries']
    if args.movie_id is not None and args.movie_id not in range(len(entries)):
        parser.error('movie ID is outside the original table')
    source = entries[19 if args.movie_id is None else args.movie_id]
    path = ROOT / 'game/assets/original/movies' / source['payload']
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == source['source_sha256']
    library_path = args.library.resolve(strict=True)
    library = C.CDLL(str(library_path))
    library.san9_movie_video_open.argtypes = [C.c_void_p, C.c_size_t]
    library.san9_movie_video_open.restype = C.c_void_p
    library.san9_movie_video_close.argtypes = [C.c_void_p]
    for name in ['next', 'width', 'height']:
        function = getattr(library, 'san9_movie_video_' + name)
        function.argtypes = [C.c_void_p]
        function.restype = C.c_int
    library.san9_movie_video_time_us.argtypes = [C.c_void_p]
    library.san9_movie_video_time_us.restype = C.c_int64
    library.san9_movie_video_rgb.argtypes = [C.c_void_p]
    library.san9_movie_video_rgb.restype = C.c_void_p
    buffer = C.create_string_buffer(raw)
    movie = library.san9_movie_video_open(buffer, len(raw))
    assert movie, 'Original WMV3 source did not open'
    frames = []
    try:
        width = library.san9_movie_video_width(movie)
        height = library.san9_movie_video_height(movie)
        while True:
            status = library.san9_movie_video_next(movie)
            assert status >= 0, ('native video decode error', status, len(frames))
            if status == 0:
                break
            rgb = C.string_at(library.san9_movie_video_rgb(movie), width * height * 3)
            frames.append(dict(index=len(frames), time_us=library.san9_movie_video_time_us(movie),
                               rgb24_sha256=hashlib.sha256(rgb).hexdigest()))
    finally:
        library.san9_movie_video_close(movie)
    if args.reference_report:
        reference = json.loads(args.reference_report.read_text())
        assert reference['complete_source_video'] and not reference['failures']
        assert reference['source_sha256'] == source['source_sha256']
        assert reference['size'] == [width, height]
        assert len(frames) == len(reference['frames']), ('frame count', len(frames), len(reference['frames']))
        for actual, expected in zip(frames, reference['frames']):
            assert actual == expected, ('RGB or presentation timestamp mismatch', actual, expected)
        print(source['payload'], len(frames), 'RGB frames and timestamps match the recorded reference')
        return 0
    binary = shutil.which('ffmpeg')
    if not binary:
        raise SystemExit('Install FFmpeg 8.0.1 on PATH')
    ffmpeg = Path(binary)
    command = [str(ffmpeg), '-nostdin', '-v', 'repeat+warning', '-copyts', '-i', '-',
               '-map', '0:v:0', '-c:v', 'rawvideo', '-pix_fmt', 'rgb24', '-f', 'framehash', '-']
    result = subprocess.run(command, input=reference_avi(ffmpeg, path), capture_output=True, check=True)
    expected = []
    time_base = None
    for line in result.stdout.decode().splitlines():
        if line.startswith('#tb 0: '):
            time_base = [int(x) for x in line.split(':', 1)[1].strip().split('/')]
        if not line or line.startswith('#'):
            continue
        parts = [x.strip() for x in line.split(',')]
        expected.append(dict(pts=int(parts[2]), rgb24_sha256=parts[-1]))
    failures = []
    corrupt = result.stderr.count(b'corrupt decoded frame')
    if corrupt:
        failures.append(f'{corrupt} damaged reference frames')
    if len(expected) != len(frames) or not frames or time_base is None:
        failures.append('incomplete FFmpeg frame count/time base')
    for actual, original in zip(frames, expected):
        if actual['rgb24_sha256'] != original['rgb24_sha256']:
            failures.append(dict(frame=actual['index'], actual=actual['rgb24_sha256'], expected=original['rgb24_sha256']))
        if time_base:
            numerator, denominator = time_base
            expected_us = (original['pts'] * numerator * 1000000 + denominator // 2) // denominator
            if actual['time_us'] != expected_us:
                failures.append(dict(frame=actual['index'], time_us=actual['time_us'], expected_us=expected_us))
    if args.movie_id is not None:
        print(source['payload'], len(frames), 'native frames,', len(expected), 'CLI frames,',
              len(failures), 'failures,', corrupt,
              'corrupt decoded frame warnings')
        for failure in failures[:3]:
            print(failure)
        return int(bool(failures))
    report = dict(source_member=source['source_member'], source_sha256=source['source_sha256'],
                  library_sha256=hashlib.sha256(library_path.read_bytes()).hexdigest(),
                  ffmpeg_sha256=hashlib.sha256(ffmpeg.read_bytes()).hexdigest(), command=command,
                  size=[width, height], frames=frames, ffmpeg=expected, failures=failures,
                  scope=__doc__.strip())
    report['complete_source_video'] = not failures
    report['reference_input'] = 'reference_avi: video-only stream with zero lookahead after final set bit'
    target = ROOT / 'checks/local-campaign/original-movie-video-wmv3-report.json'
    if failures:
        print(failures[:3])
        return 1
    target.write_text(json.dumps(report, indent=2) + '\n')
    print('Source190 opening video:', len(frames), 'RGB frames;', len(failures), 'differences')
    return 1 if failures else 0


if __name__ == '__main__':
    raise SystemExit(main())
