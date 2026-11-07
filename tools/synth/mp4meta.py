"""MP4 box editing for synthetic test clips: Android-style slow-motion metadata and rotation.

Android's MPEG4Writer stores the slow-motion capture rate as a moov-level QuickTime metadata
entry `com.android.capture.fps` with data type 23 (big-endian float32). ffmpeg can only write
mdta values as UTF-8 strings (type 1), which neither AOSP's MPEG4Extractor nor Media3 accept for
this key, so this module writes the boxes byte-for-byte the way MPEG4Writer does:

    moov
      mvhd
      meta                      (QuickTime style: no version/flags)
        hdlr  handler 'mdta'
        keys  [ 'mdta' 'com.android.capture.fps' ]
        ilst  [ item 1: data(type 23, locale 0, float32 BE) ]
      trak ...

It also rewrites the video track's tkhd matrix with MPEG4Writer's rotation matrices (what
MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION reads back).

The moov box must come after mdat (ffmpeg's default without +faststart) so that growing it does
not move sample data and stale stco/co64 offsets are impossible; this is checked.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass

FIXED_ONE = 0x00010000
FIXED_MINUS_ONE = 0xFFFF0000

# MPEG4Writer::writeCompositionMatrix (a, b, c, d) per clockwise display rotation.
ROTATION_MATRICES = {
    0: (FIXED_ONE, 0, 0, FIXED_ONE),
    90: (0, FIXED_ONE, FIXED_MINUS_ONE, 0),
    180: (FIXED_MINUS_ONE, 0, 0, FIXED_MINUS_ONE),
    270: (0, FIXED_MINUS_ONE, FIXED_ONE, 0),
}

CONTAINER_TYPES = {b"moov", b"trak", b"mdia", b"minf", b"stbl", b"udta", b"edts", b"dinf"}


@dataclass
class Box:
    type: bytes
    start: int        # offset of the size field in the parent buffer
    header: int       # 8 or 16
    size: int         # total size including header

    @property
    def payload_start(self) -> int:
        return self.start + self.header

    @property
    def end(self) -> int:
        return self.start + self.size


def iter_boxes(data: bytes, start: int = 0, end: int | None = None):
    pos = start
    end = len(data) if end is None else end
    while pos + 8 <= end:
        size, = struct.unpack_from(">I", data, pos)
        btype = bytes(data[pos + 4:pos + 8])
        header = 8
        if size == 1:
            size, = struct.unpack_from(">Q", data, pos + 8)
            header = 16
        elif size == 0:
            size = end - pos
        if size < header or pos + size > end:
            raise ValueError(f"malformed box {btype!r} at {pos}")
        yield Box(btype, pos, header, size)
        pos += size


def find_child(data: bytes, parent: Box, btype: bytes) -> Box | None:
    for b in iter_boxes(data, parent.payload_start, parent.end):
        if b.type == btype:
            return b
    return None


def _box(btype: bytes, payload: bytes) -> bytes:
    return struct.pack(">I", 8 + len(payload)) + btype + payload


def capture_fps_meta_box(fps: float) -> bytes:
    key = b"com.android.capture.fps"
    hdlr = _box(b"hdlr", struct.pack(">II", 0, 0) + b"mdta" + b"\0" * 12 + b"\0")
    keys = _box(b"keys", struct.pack(">II", 0, 1) + struct.pack(">I", len(key) + 8) + b"mdta" + key)
    data = _box(b"data", struct.pack(">II", 23, 0) + struct.pack(">f", fps))
    item = struct.pack(">I", 8 + len(data)) + struct.pack(">I", 1) + data
    ilst = _box(b"ilst", item)
    return _box(b"meta", hdlr + keys + ilst)


def _top_level(data: bytes) -> dict[bytes, Box]:
    boxes = {}
    for b in iter_boxes(data):
        boxes.setdefault(b.type, b)
    if b"moov" not in boxes or b"mdat" not in boxes:
        raise ValueError("not an MP4 with moov + mdat")
    if boxes[b"moov"].start < boxes[b"mdat"].start:
        raise ValueError("moov precedes mdat: re-encode without +faststart")
    if boxes[b"moov"].header != 8:
        raise ValueError("64-bit moov size is not supported")
    return boxes


def _video_tkhd(data: bytes, moov: Box) -> Box:
    for trak in iter_boxes(data, moov.payload_start, moov.end):
        if trak.type != b"trak":
            continue
        mdia = find_child(data, trak, b"mdia")
        hdlr = find_child(data, mdia, b"hdlr") if mdia else None
        if hdlr and data[hdlr.payload_start + 8:hdlr.payload_start + 12] == b"vide":
            tkhd = find_child(data, trak, b"tkhd")
            if tkhd is None:
                raise ValueError("video trak without tkhd")
            return tkhd
    raise ValueError("no video track")


def edit_mp4(path: str, capture_fps: float | None = None, rotation: int | None = None) -> None:
    """Adds com.android.capture.fps (float32) and/or sets the video rotation, in place."""
    with open(path, "rb") as f:
        data = bytearray(f.read())
    boxes = _top_level(data)
    moov = boxes[b"moov"]

    if rotation is not None:
        if rotation not in ROTATION_MATRICES:
            raise ValueError("rotation must be 0, 90, 180 or 270")
        tkhd = _video_tkhd(data, moov)
        version = data[tkhd.payload_start]
        matrix_offset = tkhd.payload_start + (52 if version == 1 else 40)
        a, b, c, d = ROTATION_MATRICES[rotation]
        struct.pack_into(">9I", data, matrix_offset, a, b, 0, c, d, 0, 0, 0, 0x40000000)

    if capture_fps is not None:
        for child in iter_boxes(data, moov.payload_start, moov.end):
            if child.type == b"meta":
                raise ValueError("moov already has a meta box")
        mvhd = find_child(data, moov, b"mvhd")
        if mvhd is None:
            raise ValueError("moov without mvhd")
        meta = capture_fps_meta_box(capture_fps)
        data[mvhd.end:mvhd.end] = meta
        struct.pack_into(">I", data, moov.start, moov.size + len(meta))

    with open(path, "wb") as f:
        f.write(data)


def read_capture_fps(path: str) -> float | None:
    """Parses moov/meta the way Media3's BoxParser.parseMdtaFromMeta does (verification helper)."""
    with open(path, "rb") as f:
        data = f.read()
    moov = _top_level(data)[b"moov"]
    meta = find_child(data, moov, b"meta")
    if meta is None:
        return None
    pos = meta.payload_start
    if data[pos + 4:pos + 8] != b"hdlr":  # ISO-style meta with version/flags
        pos += 4
    children = {b.type: b for b in iter_boxes(data, pos, meta.end)}
    keys, ilst = children.get(b"keys"), children.get(b"ilst")
    if keys is None or ilst is None:
        return None
    count, = struct.unpack_from(">I", data, keys.payload_start + 4)
    names, p = [], keys.payload_start + 8
    for _ in range(count):
        size, = struct.unpack_from(">I", data, p)
        names.append(data[p + 8:p + size].decode())
        p += size
    for item in iter_boxes(data, ilst.payload_start, ilst.end):
        index = struct.unpack_from(">I", data, item.start + 4)[0] - 1
        if 0 <= index < len(names) and names[index] == "com.android.capture.fps":
            d = find_child(data, item, b"data")
            type_indicator, = struct.unpack_from(">I", data, d.payload_start)
            if type_indicator == 23:
                return struct.unpack_from(">f", data, d.payload_start + 8)[0]
    return None


def read_rotation(path: str) -> int:
    with open(path, "rb") as f:
        data = f.read()
    tkhd = _video_tkhd(data, _top_level(data)[b"moov"])
    version = data[tkhd.payload_start]
    a, b, _, c, d = struct.unpack_from(">5I", data, tkhd.payload_start + (52 if version == 1 else 40))
    for degrees, m in ROTATION_MATRICES.items():
        if m == (a, b, c, d):
            return degrees
    return 0
