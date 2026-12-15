#!/usr/bin/env python3
"""Compare deterministic Yun visual-suite captures against Linux golden baselines."""

from __future__ import annotations

import argparse
import json
import shutil
import struct
import sys
import zlib
from dataclasses import dataclass
from pathlib import Path

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


class PngError(ValueError):
    pass


@dataclass
class PngImage:
    width: int
    height: int
    rgba: bytes


def png_dimensions(data: bytes) -> tuple[int, int]:
    if not data.startswith(PNG_SIGNATURE):
        raise PngError("not a PNG")
    pos = len(PNG_SIGNATURE)
    width = height = None
    saw_idat = False
    saw_iend = False
    while pos + 8 <= len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        chunk_type = data[pos + 4 : pos + 8]
        chunk_start = pos + 8
        chunk_end = chunk_start + length
        if chunk_end + 4 > len(data):
            raise PngError("truncated PNG chunk")
        if chunk_type == b"IHDR":
            if length != 13:
                raise PngError("invalid IHDR length")
            width, height = struct.unpack(">II", data[chunk_start : chunk_start + 8])
        elif chunk_type == b"IDAT":
            saw_idat = True
        elif chunk_type == b"IEND":
            saw_iend = True
            break
        pos = chunk_end + 4
    if width is None or height is None:
        raise PngError("missing IHDR")
    if not saw_idat:
        raise PngError("missing IDAT")
    if not saw_iend:
        raise PngError("missing IEND")
    if width <= 0 or height <= 0:
        raise PngError(f"invalid dimensions {width}x{height}")
    return width, height


def decode_png_bytes(data: bytes, label: str = "PNG") -> PngImage:
    if not data.startswith(PNG_SIGNATURE):
        raise PngError(f"{label}: not a PNG")
    pos = len(PNG_SIGNATURE)
    width = height = None
    bit_depth = color_type = interlace = None
    palette = None
    transparency = None
    idat = bytearray()
    saw_iend = False
    while pos + 8 <= len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        chunk_type = data[pos + 4 : pos + 8]
        chunk_start = pos + 8
        chunk_end = chunk_start + length
        if chunk_end + 4 > len(data):
            raise PngError(f"{label}: truncated PNG chunk")
        chunk = data[chunk_start:chunk_end]
        pos = chunk_end + 4
        if chunk_type == b"IHDR":
            if length != 13:
                raise PngError(f"{label}: invalid IHDR length")
            (
                width,
                height,
                bit_depth,
                color_type,
                compression,
                filter_method,
                interlace,
            ) = struct.unpack(">IIBBBBB", chunk)
            if compression != 0 or filter_method != 0:
                raise PngError(f"{label}: unsupported PNG compression/filter method")
        elif chunk_type == b"PLTE":
            palette = chunk
        elif chunk_type == b"tRNS":
            transparency = chunk
        elif chunk_type == b"IDAT":
            idat.extend(chunk)
        elif chunk_type == b"IEND":
            saw_iend = True
            break
    if width is None or height is None or color_type is None:
        raise PngError(f"{label}: missing IHDR")
    if not saw_iend:
        raise PngError(f"{label}: missing IEND")
    if width <= 0 or height <= 0:
        raise PngError(f"{label}: invalid dimensions {width}x{height}")
    if bit_depth != 8:
        raise PngError(f"{label}: unsupported bit depth {bit_depth}")
    if interlace != 0:
        raise PngError(f"{label}: interlaced PNG is unsupported")
    channels_by_type = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}
    if color_type not in channels_by_type:
        raise PngError(f"{label}: unsupported color type {color_type}")
    channels = channels_by_type[color_type]
    try:
        raw = zlib.decompress(bytes(idat))
    except zlib.error as exc:
        raise PngError(f"{label}: invalid zlib stream: {exc}") from exc
    stride = width * channels
    expected = (stride + 1) * height
    if len(raw) != expected:
        raise PngError(f"{label}: decoded size {len(raw)} does not match expected {expected}")
    recon = bytearray(stride * height)
    previous = bytearray(stride)
    cursor = 0
    for y in range(height):
        filter_type = raw[cursor]
        cursor += 1
        row = bytearray(raw[cursor : cursor + stride])
        cursor += stride
        if filter_type == 1:
            for i in range(channels, stride):
                row[i] = (row[i] + row[i - channels]) & 0xFF
        elif filter_type == 2:
            for i in range(stride):
                row[i] = (row[i] + previous[i]) & 0xFF
        elif filter_type == 3:
            for i in range(stride):
                left = row[i - channels] if i >= channels else 0
                row[i] = (row[i] + ((left + previous[i]) >> 1)) & 0xFF
        elif filter_type == 4:
            for i in range(stride):
                left = row[i - channels] if i >= channels else 0
                above = previous[i]
                upper_left = previous[i - channels] if i >= channels else 0
                p = left + above - upper_left
                pa = abs(p - left)
                pb = abs(p - above)
                pc = abs(p - upper_left)
                if pa <= pb and pa <= pc:
                    predictor = left
                elif pb <= pc:
                    predictor = above
                else:
                    predictor = upper_left
                row[i] = (row[i] + predictor) & 0xFF
        elif filter_type != 0:
            raise PngError(f"{label}: unsupported PNG filter {filter_type}")
        recon[y * stride : (y + 1) * stride] = row
        previous = row

    if color_type == 6:
        return PngImage(width, height, bytes(recon))
    pixels = width * height
    rgba = bytearray(pixels * 4)
    if color_type == 2:
        for i in range(pixels):
            r, g, b = recon[i * 3 : i * 3 + 3]
            o = i * 4
            rgba[o] = r
            rgba[o + 1] = g
            rgba[o + 2] = b
            rgba[o + 3] = 255
    elif color_type == 0:
        for i in range(pixels):
            v = recon[i]
            o = i * 4
            rgba[o] = v
            rgba[o + 1] = v
            rgba[o + 2] = v
            rgba[o + 3] = 255
    elif color_type == 4:
        for i in range(pixels):
            v = recon[i * 2]
            a = recon[i * 2 + 1]
            o = i * 4
            rgba[o] = v
            rgba[o + 1] = v
            rgba[o + 2] = v
            rgba[o + 3] = a
    elif color_type == 3:
        if palette is None or len(palette) % 3 != 0:
            raise PngError("indexed PNG is missing a valid PLTE chunk")
        entry_count = len(palette) // 3
        alpha_bytes = transparency or b""
        for i, index in enumerate(recon):
            if index >= entry_count:
                raise PngError("palette index out of range")
            base = index * 3
            a = alpha_bytes[index] if index < len(alpha_bytes) else 255
            o = i * 4
            rgba[o] = palette[base]
            rgba[o + 1] = palette[base + 1]
            rgba[o + 2] = palette[base + 2]
            rgba[o + 3] = a
    return PngImage(width, height, bytes(rgba))


def decode_png(path: Path) -> PngImage:
    try:
        data = path.read_bytes()
    except OSError as exc:
        raise PngError(f"could not read {path}: {exc}") from exc
    return decode_png_bytes(data, path.name)


@dataclass
class Manifest:
    data: dict
    names: list[str]

    @property
    def window(self) -> tuple[int, int]:
        window = self.data["window"]
        return int(window["width"]), int(window["height"])


def fail(message: str) -> None:
    print(f"visual compare: {message}", file=sys.stderr)


def load_manifest(directory: Path, label: str) -> Manifest:
    path = directory / "manifest.json"
    if not path.is_file():
        raise ValueError(f"{label} manifest missing: {path}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"{label} manifest invalid: {exc}") from exc
    if not isinstance(data, dict):
        raise ValueError(f"{label} manifest must be a JSON object")
    if data.get("suite") != "yun-visual":
        raise ValueError(f"{label} manifest has unexpected suite {data.get('suite')!r}")
    if data.get("version") != 1:
        raise ValueError(f"{label} manifest has unexpected version {data.get('version')!r}")
    window = data.get("window")
    if not isinstance(window, dict) or not isinstance(window.get("width"), int) or not isinstance(window.get("height"), int):
        raise ValueError(f"{label} manifest has invalid window metadata")
    if window["width"] <= 0 or window["height"] <= 0:
        raise ValueError(f"{label} manifest has invalid window dimensions")
    states = data.get("states")
    if not isinstance(states, list) or not states:
        raise ValueError(f"{label} manifest has no states")
    names: list[str] = []
    seen: set[str] = set()
    for index, state in enumerate(states):
        if not isinstance(state, dict):
            raise ValueError(f"{label} manifest state {index} is not an object")
        name = state.get("name")
        if not isinstance(name, str) or not name:
            raise ValueError(f"{label} manifest state {index} has no name")
        if name in seen:
            raise ValueError(f"{label} manifest has duplicate state {name}")
        if state.get("index") != index:
            raise ValueError(f"{label} manifest state {name} has unexpected index {state.get('index')!r}")
        if state.get("image") != f"{name}.png":
            raise ValueError(f"{label} manifest state {name} has unexpected image {state.get('image')!r}")
        if state.get("snapshot") != f"snapshots/{name}.json":
            raise ValueError(f"{label} manifest state {name} has unexpected snapshot {state.get('snapshot')!r}")
        seen.add(name)
        names.append(name)
    return Manifest(data, names)


def check_directory_layout(directory: Path, manifest: Manifest, label: str, errors: list[str]) -> None:
    if not directory.is_dir():
        errors.append(f"{label} directory missing: {directory}")
        return
    expected_top = {"manifest.json"} | {f"{name}.png" for name in manifest.names}
    actual_top = {entry.name for entry in directory.iterdir()}
    for missing in sorted(expected_top - actual_top):
        errors.append(f"{label} missing file: {missing}")
    for unexpected in sorted(actual_top - expected_top - {"snapshots"}):
        errors.append(f"{label} unexpected file: {unexpected}")
    snapshots_dir = directory / "snapshots"
    if not snapshots_dir.is_dir():
        errors.append(f"{label} missing directory: snapshots")
        return
    expected_snapshots = {f"{name}.json" for name in manifest.names}
    actual_snapshots = {entry.name for entry in snapshots_dir.iterdir()}
    for missing in sorted(expected_snapshots - actual_snapshots):
        errors.append(f"{label} missing snapshot: snapshots/{missing}")
    for unexpected in sorted(actual_snapshots - expected_snapshots):
        errors.append(f"{label} unexpected snapshot: snapshots/{unexpected}")


def diff_json(expected, actual, path: str = "$") -> list[str]:
    errors: list[str] = []
    if type(expected) is not type(actual):
        return [f"{path}: expected {type(expected).__name__}, got {type(actual).__name__}"]
    if isinstance(expected, dict):
        for key in sorted(set(expected) | set(actual)):
            if key not in expected:
                errors.append(f"{path}.{key}: unexpected")
            elif key not in actual:
                errors.append(f"{path}.{key}: missing")
            else:
                errors.extend(diff_json(expected[key], actual[key], f"{path}.{key}"))
            if len(errors) >= 8:
                break
        return errors
    if isinstance(expected, list):
        if len(expected) != len(actual):
            return [f"{path}: expected length {len(expected)}, got {len(actual)}"]
        for i, (e, a) in enumerate(zip(expected, actual)):
            errors.extend(diff_json(e, a, f"{path}[{i}]"))
            if len(errors) >= 8:
                break
        return errors
    if expected != actual:
        errors.append(f"{path}: expected {expected!r}, got {actual!r}")
    return errors


def pixel_difference(golden: PngImage, actual: PngImage, channel_tolerance: int):
    if golden.rgba == actual.rgba:
        return 0, 0.0, 0, (None, None, -1, -1)
    differing = 0
    max_channel_diff = 0
    min_x = min_y = None
    max_x = max_y = -1
    g = golden.rgba
    a = actual.rgba
    width = golden.width
    for offset in range(0, len(g), 4):
        dr = g[offset] - a[offset]
        if dr < 0:
            dr = -dr
        dg = g[offset + 1] - a[offset + 1]
        if dg < 0:
            dg = -dg
        db = g[offset + 2] - a[offset + 2]
        if db < 0:
            db = -db
        da = g[offset + 3] - a[offset + 3]
        if da < 0:
            da = -da
        worst = dr
        if dg > worst:
            worst = dg
        if db > worst:
            worst = db
        if da > worst:
            worst = da
        if worst > max_channel_diff:
            max_channel_diff = worst
        if worst > channel_tolerance:
            differing += 1
            pixel = offset >> 2
            x = pixel % width
            y = pixel // width
            if min_x is None or x < min_x:
                min_x = x
            if max_x < x:
                max_x = x
            if min_y is None or y < min_y:
                min_y = y
            if max_y < y:
                max_y = y
    total = golden.width * golden.height
    ratio = differing / total if total else 0.0
    return differing, ratio, max_channel_diff, (min_x, min_y, max_x, max_y)


def validate_actual(actual: Path, errors: list[str]) -> Manifest | None:
    try:
        manifest = load_manifest(actual, "actual")
    except ValueError as exc:
        errors.append(str(exc))
        return None
    check_directory_layout(actual, manifest, "actual", errors)
    window_size = manifest.window
    for name in manifest.names:
        png_path = actual / f"{name}.png"
        if not png_path.is_file():
            continue
        try:
            image = decode_png(png_path)
        except PngError as exc:
            errors.append(f"actual {name}.png: {exc}")
            continue
        if (image.width, image.height) != window_size:
            errors.append(
                f"actual {name}.png: dimensions {image.width}x{image.height} do not match manifest window {window_size[0]}x{window_size[1]}"
            )
        snapshot_path = actual / "snapshots" / f"{name}.json"
        if not snapshot_path.is_file():
            continue
        try:
            snapshot = json.loads(snapshot_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            errors.append(f"actual snapshot {name}.json invalid: {exc}")
            continue
        if not isinstance(snapshot, dict) or snapshot.get("name") != name or snapshot.get("index") != manifest.data["states"][manifest.names.index(name)]["index"]:
            errors.append(f"actual snapshot {name}.json does not match manifest name/index")
    return manifest


def compare_directories(
    golden_dir: Path,
    actual_dir: Path,
    max_diff_ratio: float,
    channel_tolerance: int,
) -> int:
    errors: list[str] = []
    try:
        golden_manifest = load_manifest(golden_dir, "golden")
    except ValueError as exc:
        fail(str(exc))
        return 1
    try:
        actual_manifest = load_manifest(actual_dir, "actual")
    except ValueError as exc:
        fail(str(exc))
        return 1
    check_directory_layout(golden_dir, golden_manifest, "golden", errors)
    check_directory_layout(actual_dir, actual_manifest, "actual", errors)
    golden_names = set(golden_manifest.names)
    actual_names = set(actual_manifest.names)
    for missing in sorted(golden_names - actual_names):
        errors.append(f"missing visual state: {missing}")
    for unexpected in sorted(actual_names - golden_names):
        errors.append(f"unexpected visual state: {unexpected}")
    if actual_manifest.data != golden_manifest.data:
        for detail in diff_json(golden_manifest.data, actual_manifest.data, "manifest")[:8]:
            errors.append(f"manifest mismatch: {detail}")
    if errors:
        for error in errors:
            fail(error)
        return 1

    failed_states = 0
    window_size = actual_manifest.window
    for name in golden_manifest.names:
        golden_png_path = golden_dir / f"{name}.png"
        actual_png_path = actual_dir / f"{name}.png"
        try:
            golden_data = golden_png_path.read_bytes()
            actual_data = actual_png_path.read_bytes()
            golden_dims = png_dimensions(golden_data)
            actual_dims = png_dimensions(actual_data)
        except (OSError, PngError) as exc:
            fail(f"{name}: {exc}")
            failed_states += 1
            continue
        if actual_dims != window_size:
            fail(
                f"{name}: dimension mismatch: actual {actual_dims[0]}x{actual_dims[1]}, "
                f"manifest {window_size[0]}x{window_size[1]}"
            )
            failed_states += 1
            continue
        if golden_dims != actual_dims:
            fail(
                f"{name}: dimension mismatch: golden {golden_dims[0]}x{golden_dims[1]}, "
                f"actual {actual_dims[0]}x{actual_dims[1]}"
            )
            failed_states += 1
            continue
        state_failed = False
        if golden_data == actual_data:
            differing = 0
            ratio = 0.0
            max_channel_diff = 0
        else:
            try:
                golden_image = decode_png_bytes(golden_data, f"golden {name}.png")
                actual_image = decode_png_bytes(actual_data, f"actual {name}.png")
            except PngError as exc:
                fail(f"{name}: {exc}")
                failed_states += 1
                continue
            differing, ratio, max_channel_diff, bbox = pixel_difference(
                golden_image, actual_image, channel_tolerance
            )
            if ratio > max_diff_ratio:
                min_x, min_y, max_x, max_y = bbox
                fail(
                    f"{name}: {differing} differing pixels ({ratio:.6f} > {max_diff_ratio:.6f}), "
                    f"max channel diff {max_channel_diff}, bbox ({min_x},{min_y})-({max_x},{max_y})"
                )
                state_failed = True
        golden_snapshot_path = golden_dir / "snapshots" / f"{name}.json"
        actual_snapshot_path = actual_dir / "snapshots" / f"{name}.json"
        try:
            golden_snapshot = json.loads(golden_snapshot_path.read_text(encoding="utf-8"))
            actual_snapshot = json.loads(actual_snapshot_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            fail(f"{name}: snapshot read failed: {exc}")
            state_failed = True
        else:
            snapshot_diff = diff_json(golden_snapshot, actual_snapshot, "snapshot")
            if snapshot_diff:
                for detail in snapshot_diff[:8]:
                    fail(f"{name}: semantic snapshot mismatch: {detail}")
                state_failed = True
        if state_failed:
            failed_states += 1
        else:
            print(
                f"{name}: OK {actual_dims[0]}x{actual_dims[1]} "
                f"(differing {differing}, ratio {ratio:.6f}, max channel diff {max_channel_diff})"
            )
    if failed_states:
        fail(f"{failed_states} state(s) failed comparison")
        return 1
    print(f"visual compare passed: {len(golden_manifest.names)} states match {golden_dir}")
    return 0


def update_goldens(golden_dir: Path, actual_dir: Path) -> int:
    errors: list[str] = []
    manifest = validate_actual(actual_dir, errors)
    if errors or manifest is None:
        for error in errors:
            fail(error)
        return 1
    if golden_dir.exists():
        shutil.rmtree(golden_dir)
    (golden_dir / "snapshots").mkdir(parents=True, exist_ok=True)
    shutil.copy2(actual_dir / "manifest.json", golden_dir / "manifest.json")
    for name in manifest.names:
        shutil.copy2(actual_dir / f"{name}.png", golden_dir / f"{name}.png")
        shutil.copy2(
            actual_dir / "snapshots" / f"{name}.json",
            golden_dir / "snapshots" / f"{name}.json",
        )
    print(f"updated visual goldens: {len(manifest.names)} states in {golden_dir}")
    return 0


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)
    compare = subparsers.add_parser("compare", help="compare actual captures to golden baselines")
    compare.add_argument("--golden", required=True, type=Path)
    compare.add_argument("--actual", required=True, type=Path)
    compare.add_argument("--max-diff-ratio", type=float, default=0.001)
    compare.add_argument("--channel-tolerance", type=int, default=3)
    update = subparsers.add_parser("update", help="replace golden baselines with validated captures")
    update.add_argument("--golden", required=True, type=Path)
    update.add_argument("--actual", required=True, type=Path)
    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    if args.command == "compare":
        if args.max_diff_ratio < 0.0:
            print("visual compare: --max-diff-ratio must be >= 0", file=sys.stderr)
            return 2
        if args.channel_tolerance < 0 or args.channel_tolerance > 255:
            print("visual compare: --channel-tolerance must be between 0 and 255", file=sys.stderr)
            return 2
        return compare_directories(
            args.golden, args.actual, args.max_diff_ratio, args.channel_tolerance
        )
    if args.command == "update":
        return update_goldens(args.golden, args.actual)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
