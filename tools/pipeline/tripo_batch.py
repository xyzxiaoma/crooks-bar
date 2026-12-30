#!/usr/bin/env python3
"""
Tripo3D OpenAPI v3 Batch Pipeline for Crook's Bar (奸商酒馆).

Converts 2D concept PNGs into PBR .glb assets via Tripo3D OpenAPI v3
(https://openapi.tripo3d.ai/v3) using only the Python standard library.

Security:
  - Reads TRIPO_API_KEY from environment or --env-file (.env.local).
  - NEVER prints, logs, or writes the API key into stdout, stderr, or manifests.

Usage examples:
  python3 tools/pipeline/tripo_batch.py --check-balance --env-file .env.local
  python3 tools/pipeline/tripo_batch.py \
      --input-dir tools/pipeline/concepts/characters \
      --output-dir tools/pipeline/raw_glb/characters \
      --category characters --concurrency 4 \
      --manifest tools/pipeline/raw_glb/characters/manifest.json
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import mimetypes
import os
import struct
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

API_BASE_DEFAULT = "https://openapi.tripo3d.ai/v3"
DEFAULT_MODEL = "v3.1-20260211"

# Priority & face-limit defaults aligned with Crook's Bar Blender pipeline
CHARACTER_IDS = [
    "don-porky",
    "clucky",
    "madame-foxy",
    "deadpan-shiba",
    "landlord-owl",
]

HERO_PROP_IDS = [
    "revolver",
    "mystery_box",
    "bomb_prop",
    "gold_prop",
    "saloon_chair",
    "ashtray",
    "whiskey_glass",
]

MINOR_PROP_IDS = [
    "bottle_whiskey",
    "bottle_absinthe",
    "bottle_wine",
    "pendant_lamp",
    "wall_sconce",
]

DEFAULT_FACE_LIMITS = {
    "characters": 25000,
    "hero_prop": 12000,
    "minor_prop": 6000,
}

GLB_MAGIC = b"glTF"
GLB_CHUNK_JSON = 0x4E4F534A


def load_api_key(env_file: Optional[Path]) -> str:
    """Load TRIPO_API_KEY from environment or an .env file without ever logging it."""
    key = os.environ.get("TRIPO_API_KEY", "").strip()
    if key:
        return key
    if env_file and env_file.is_file():
        for raw_line in env_file.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("export "):
                line = line[len("export ") :].strip()
            if "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k.strip() == "TRIPO_API_KEY":
                v = v.strip().strip('"').strip("'")
                if v:
                    return v
    raise RuntimeError(
        "TRIPO_API_KEY not found in environment or --env-file. "
        "Provide TRIPO_API_KEY via environment variable or .env.local."
    )


def infer_face_limit(asset_id: str, category: str, override: Optional[int]) -> int:
    if override is not None and override > 0:
        return override
    if category == "characters" or asset_id in CHARACTER_IDS:
        return DEFAULT_FACE_LIMITS["characters"]
    if asset_id in MINOR_PROP_IDS:
        return DEFAULT_FACE_LIMITS["minor_prop"]
    return DEFAULT_FACE_LIMITS["hero_prop"]


def priority_sort_key(path: Path) -> Tuple[int, str]:
    stem = path.stem
    if stem in CHARACTER_IDS:
        return (0 + CHARACTER_IDS.index(stem), stem)
    if stem in HERO_PROP_IDS:
        return (100 + HERO_PROP_IDS.index(stem), stem)
    if stem in MINOR_PROP_IDS:
        return (200 + MINOR_PROP_IDS.index(stem), stem)
    return (300, stem)


def inspect_glb(glb_path: Path) -> Dict[str, Any]:
    """Validate glTF 2.0 binary header and parse vertex/triangle/texture counts."""
    data = glb_path.read_bytes()
    size = len(data)
    if size < 20:
        raise ValueError(f"{glb_path.name}: file too small ({size} bytes)")
    magic, version, total_len = struct.unpack_from("<4sII", data, 0)
    if magic != GLB_MAGIC:
        raise ValueError(f"{glb_path.name}: invalid GLB magic {magic!r}")
    if version != 2:
        raise ValueError(f"{glb_path.name}: unsupported glTF version {version}")
    if total_len > size:
        raise ValueError(
            f"{glb_path.name}: truncated GLB (header={total_len}, actual={size})"
        )

    chunk_len, chunk_type = struct.unpack_from("<II", data, 12)
    if chunk_type != GLB_CHUNK_JSON:
        raise ValueError(f"{glb_path.name}: first chunk is not JSON")
    json_bytes = data[20 : 20 + chunk_len]
    gltf = json.loads(json_bytes.decode("utf-8"))

    accessors = gltf.get("accessors", [])
    meshes = gltf.get("meshes", [])
    materials = gltf.get("materials", [])
    images = gltf.get("images", [])

    total_verts = 0
    total_tris = 0
    for mesh in meshes:
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            pos_idx = attrs.get("POSITION")
            if isinstance(pos_idx, int) and 0 <= pos_idx < len(accessors):
                total_verts += int(accessors[pos_idx].get("count", 0))
            idx_acc = prim.get("indices")
            mode = prim.get("mode", 4)  # 4 = TRIANGLES
            if isinstance(idx_acc, int) and 0 <= idx_acc < len(accessors):
                icount = int(accessors[idx_acc].get("count", 0))
                if mode == 4:
                    total_tris += icount // 3
                elif mode in (5, 6) and icount >= 3:
                    total_tris += icount - 2
            elif isinstance(pos_idx, int) and 0 <= pos_idx < len(accessors):
                vcount = int(accessors[pos_idx].get("count", 0))
                if mode == 4:
                    total_tris += vcount // 3

    return {
        "valid_glb": True,
        "bytes": size,
        "kb": round(size / 1024.0, 1),
        "meshes": len(meshes),
        "vertices": total_verts,
        "triangles": total_tris,
        "materials": len(materials),
        "images": len(images),
    }


class TripoAPIError(RuntimeError):
    def __init__(self, status: int, code: Optional[int], message: str, body: Any = None):
        super().__init__(f"HTTP {status} (code={code}): {message}")
        self.status = status
        self.code = code
        self.message = message
        self.body = body


class TripoV3Client:
    """Minimal zero-dependency Tripo3D OpenAPI v3 HTTP client."""

    def __init__(self, api_key: str, base_url: str = API_BASE_DEFAULT, timeout: int = 60):
        self._api_key = api_key
        self.base_url = base_url.rstrip("/")
        self.timeout = timeout

    def _headers(self, extra: Optional[Dict[str, str]] = None) -> Dict[str, str]:
        headers = {
            "Authorization": f"Bearer {self._api_key}",
            "User-Agent": "crooks-bar-tripo-pipeline/1.0",
        }
        if extra:
            headers.update(extra)
        return headers

    def _request_json(
        self,
        method: str,
        path: str,
        body: Optional[bytes] = None,
        headers: Optional[Dict[str, str]] = None,
        retries: int = 3,
    ) -> Dict[str, Any]:
        url = f"{self.base_url}{path}"
        req_headers = self._headers(headers)
        last_err: Optional[Exception] = None

        for attempt in range(retries):
            req = urllib.request.Request(url, data=body, headers=req_headers, method=method)
            try:
                with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                    raw = resp.read().decode("utf-8", errors="replace")
                    parsed = json.loads(raw) if raw else {}
                    if isinstance(parsed, dict) and parsed.get("code", 0) not in (0, None):
                        raise TripoAPIError(
                            resp.status,
                            parsed.get("code"),
                            str(parsed.get("message", "API error")),
                            parsed,
                        )
                    return parsed
            except urllib.error.HTTPError as exc:
                raw = exc.read().decode("utf-8", errors="replace")
                parsed = None
                try:
                    parsed = json.loads(raw)
                except Exception:
                    pass
                code = parsed.get("code") if isinstance(parsed, dict) else None
                msg = (
                    parsed.get("message")
                    if isinstance(parsed, dict) and parsed.get("message")
                    else raw[:300]
                )
                # Retry transient 429 / 5xx errors with backoff
                if exc.code in (429, 500, 502, 503, 504) and attempt + 1 < retries:
                    time.sleep(2.0 * (2**attempt))
                    last_err = TripoAPIError(exc.code, code, str(msg), parsed)
                    continue
                raise TripoAPIError(exc.code, code, str(msg), parsed) from None
            except urllib.error.URLError as exc:
                last_err = exc
                if attempt + 1 < retries:
                    time.sleep(2.0 * (2**attempt))
                    continue
                raise RuntimeError(f"Network error calling {path}: {exc.reason}") from None

        raise RuntimeError(f"Request failed for {path}: {last_err}")

    def get_balance(self) -> Dict[str, Any]:
        resp = self._request_json("GET", "/account/balance")
        return resp.get("data", resp)

    def upload_file(self, image_path: Path) -> str:
        """Upload a local PNG/JPG image via POST /files and return file_token."""
        boundary = f"----CrooksBarTripo{uuid.uuid4().hex}"
        mime_type = mimetypes.guess_type(str(image_path))[0] or "image/png"
        file_bytes = image_path.read_bytes()

        parts = [
            f"--{boundary}\r\n".encode("utf-8"),
            (
                f'Content-Disposition: form-data; name="file"; '
                f'filename="{image_path.name}"\r\n'
            ).encode("utf-8"),
            f"Content-Type: {mime_type}\r\n\r\n".encode("utf-8"),
            file_bytes,
            f"\r\n--{boundary}--\r\n".encode("utf-8"),
        ]
        payload = b"".join(parts)
        resp = self._request_json(
            "POST",
            "/files",
            body=payload,
            headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
        )
        data = resp.get("data", {})
        token = data.get("file_token") or data.get("image_token")
        if not token:
            raise RuntimeError(f"Upload response missing file_token: {resp}")
        return str(token)

    def create_image_to_model_task(
        self,
        file_token: str,
        model: str = DEFAULT_MODEL,
        face_limit: Optional[int] = None,
        texture: bool = True,
        pbr: bool = True,
        texture_quality: str = "detailed",
        geometry_quality: Optional[str] = None,
        quad: Optional[bool] = None,
    ) -> str:
        payload: Dict[str, Any] = {
            "model": model,
            "input": {
                "file_token": file_token,
            },
            "texture": texture,
            "pbr": pbr,
        }
        if texture_quality:
            payload["texture_quality"] = texture_quality
        if face_limit is not None and face_limit > 0:
            payload["face_limit"] = int(face_limit)
        if geometry_quality:
            payload["geometry_quality"] = geometry_quality
        if quad is not None:
            payload["quad"] = quad

        body = json.dumps(payload).encode("utf-8")
        resp = self._request_json(
            "POST",
            "/generation/image-to-model",
            body=body,
            headers={"Content-Type": "application/json"},
        )
        task_id = resp.get("data", {}).get("task_id")
        if not task_id:
            raise RuntimeError(f"Task creation missing task_id: {resp}")
        return str(task_id)

    def create_text_to_model_task(
        self,
        prompt: str,
        model: str = DEFAULT_MODEL,
        face_limit: Optional[int] = None,
        texture: bool = True,
        pbr: bool = True,
        texture_quality: str = "detailed",
        negative_prompt: Optional[str] = None,
    ) -> str:
        payload: Dict[str, Any] = {
            "model": model,
            "prompt": prompt,
            "texture": texture,
            "pbr": pbr,
        }
        if texture_quality:
            payload["texture_quality"] = texture_quality
        if face_limit is not None and face_limit > 0:
            payload["face_limit"] = int(face_limit)
        if negative_prompt:
            payload["negative_prompt"] = negative_prompt

        body = json.dumps(payload).encode("utf-8")
        resp = self._request_json(
            "POST",
            "/generation/text-to-model",
            body=body,
            headers={"Content-Type": "application/json"},
        )
        task_id = resp.get("data", {}).get("task_id")
        if not task_id:
            raise RuntimeError(f"Task creation missing task_id: {resp}")
        return str(task_id)

    def get_task(self, task_id: str) -> Dict[str, Any]:
        resp = self._request_json("GET", f"/tasks/{task_id}")
        return resp.get("data", resp)

    def wait_for_task(
        self,
        task_id: str,
        label: str,
        timeout_sec: float = 600.0,
        initial_delay: float = 3.0,
        max_delay: float = 12.0,
    ) -> Dict[str, Any]:
        start = time.monotonic()
        delay = initial_delay
        last_progress = -1

        while True:
            task = self.get_task(task_id)
            status = str(task.get("status", "")).lower()
            progress = task.get("progress")
            if isinstance(progress, (int, float)) and int(progress) != last_progress:
                last_progress = int(progress)
                print(
                    f"[{label}] task={task_id} status={status} progress={last_progress}%",
                    flush=True,
                )

            if status == "success":
                return task
            if status in ("failed", "cancelled", "banned", "expired", "unknown"):
                raise RuntimeError(
                    f"[{label}] task={task_id} ended with status={status}: {task}"
                )

            elapsed = time.monotonic() - start
            if elapsed > timeout_sec:
                raise TimeoutError(
                    f"[{label}] task={task_id} timed out after {elapsed:.1f}s (status={status})"
                )

            time.sleep(delay)
            delay = min(max_delay, delay * 1.35)

    def download_file(self, url: str, dest: Path, retries: int = 3) -> None:
        dest.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = dest.with_suffix(dest.suffix + ".part")
        last_err: Optional[Exception] = None
        for attempt in range(retries):
            req = urllib.request.Request(
                url, headers={"User-Agent": "crooks-bar-tripo-pipeline/1.0"}
            )
            try:
                with urllib.request.urlopen(req, timeout=180) as resp:
                    with tmp_path.open("wb") as f:
                        while True:
                            chunk = resp.read(65536)
                            if not chunk:
                                break
                            f.write(chunk)
                tmp_path.replace(dest)
                return
            except Exception as exc:
                last_err = exc
                if tmp_path.exists():
                    tmp_path.unlink(missing_ok=True)
                if attempt + 1 < retries:
                    time.sleep(2.0 * (2**attempt))
                    continue
        raise RuntimeError(f"Failed downloading {dest.name}: {last_err}")


def extract_model_url(task_data: Dict[str, Any]) -> str:
    output = task_data.get("output") or {}
    for key in ("pbr_model", "model_url", "model", "base_model"):
        val = output.get(key)
        if isinstance(val, str) and val.startswith("http"):
            return val
        if isinstance(val, dict) and isinstance(val.get("url"), str):
            return val["url"]
    raise RuntimeError(f"No downloadable model URL found in task output: {output}")


def process_single_image(
    client: TripoV3Client,
    image_path: Path,
    output_dir: Path,
    category: str,
    model: str,
    face_limit_override: Optional[int],
    texture_quality: str,
    pbr: bool,
    geometry_quality: Optional[str],
    skip_existing: bool,
    min_bytes: int,
    timeout_sec: float,
) -> Dict[str, Any]:
    asset_id = image_path.stem
    dest = output_dir / f"{asset_id}.glb"
    face_limit = infer_face_limit(asset_id, category, face_limit_override)
    t0 = time.monotonic()

    if skip_existing and dest.is_file() and dest.stat().st_size >= min_bytes:
        try:
            stats = inspect_glb(dest)
            print(f"[{asset_id}] SKIP existing valid GLB ({stats['kb']} KB)", flush=True)
            return {
                "id": asset_id,
                "status": "skipped",
                "source": str(image_path),
                "output": str(dest),
                "face_limit": face_limit,
                "elapsed_sec": 0.0,
                **stats,
            }
        except Exception:
            pass

    print(
        f"[{asset_id}] Uploading {image_path.name} (model={model}, face_limit={face_limit}, "
        f"pbr={pbr}, texture_quality={texture_quality})...",
        flush=True,
    )
    file_token = client.upload_file(image_path)
    task_id = client.create_image_to_model_task(
        file_token=file_token,
        model=model,
        face_limit=face_limit,
        texture=True,
        pbr=pbr,
        texture_quality=texture_quality,
        geometry_quality=geometry_quality,
    )
    print(f"[{asset_id}] Submitted task_id={task_id}", flush=True)

    task_data = client.wait_for_task(task_id, label=asset_id, timeout_sec=timeout_sec)
    model_url = extract_model_url(task_data)
    client.download_file(model_url, dest)
    stats = inspect_glb(dest)

    if stats["bytes"] < min_bytes:
        raise RuntimeError(
            f"[{asset_id}] Downloaded GLB too small: {stats['bytes']} < {min_bytes} bytes"
        )

    elapsed = round(time.monotonic() - t0, 1)
    print(
        f"[{asset_id}] DONE -> {dest.name} ({stats['kb']} KB, "
        f"{stats['vertices']} verts, {stats['triangles']} tris, {elapsed}s)",
        flush=True,
    )
    return {
        "id": asset_id,
        "status": "success",
        "task_id": task_id,
        "model": model,
        "face_limit": face_limit,
        "source": str(image_path),
        "output": str(dest),
        "elapsed_sec": elapsed,
        **stats,
    }


def collect_images(
    input_dir: Optional[Path], files: List[str], only: Optional[List[str]]
) -> List[Path]:
    paths: List[Path] = []
    if input_dir:
        for ext in ("*.png", "*.jpg", "*.jpeg", "*.webp"):
            paths.extend(input_dir.glob(ext))
    for f in files:
        p = Path(f)
        if p.is_file():
            paths.append(p)
        else:
            raise FileNotFoundError(f"Input image not found: {f}")

    # Deduplicate by resolved path
    seen = set()
    unique: List[Path] = []
    for p in paths:
        rp = p.resolve()
        if rp not in seen:
            seen.add(rp)
            unique.append(p)

    if only:
        allowed = {item.strip() for item in only if item.strip()}
        unique = [p for p in unique if p.stem in allowed or p.name in allowed]

    unique.sort(key=priority_sort_key)
    return unique


def print_balance(bal: Dict[str, Any]) -> None:
    credits = bal.get("balance", "unknown")
    frozen = bal.get("frozen", 0)
    currency = bal.get("currency", "USD")
    amount = bal.get("balance_amount", "unknown")
    frozen_amt = bal.get("frozen_amount", "0.00")
    print(
        f"Tripo Balance: {credits} credits ({currency} {amount}) | "
        f"Frozen: {frozen} credits ({currency} {frozen_amt})",
        flush=True,
    )


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Tripo3D OpenAPI v3 batch image-to-3D pipeline for Crook's Bar."
    )
    parser.add_argument(
        "--env-file",
        type=Path,
        default=Path(".env.local"),
        help="Path to env file containing TRIPO_API_KEY (default: .env.local)",
    )
    parser.add_argument(
        "--api-base",
        default=API_BASE_DEFAULT,
        help=f"Tripo OpenAPI v3 base URL (default: {API_BASE_DEFAULT})",
    )
    parser.add_argument(
        "--check-balance",
        action="store_true",
        help="Query Tripo account balance and exit (if no inputs are provided).",
    )
    parser.add_argument(
        "--inspect-glb",
        nargs="+",
        help="Validate and print stats for existing local .glb file(s), then exit.",
    )
    parser.add_argument("--input-dir", type=Path, help="Directory of concept PNG/JPG images.")
    parser.add_argument(
        "--files",
        nargs="*",
        default=[],
        help="Explicit list of concept image paths to convert.",
    )
    parser.add_argument(
        "--only",
        nargs="*",
        help="Optional asset IDs (file stems) to process, in priority order.",
    )
    parser.add_argument("--output-dir", type=Path, help="Directory to save downloaded .glb files.")
    parser.add_argument(
        "--category",
        choices=["auto", "characters", "props"],
        default="auto",
        help="Asset category for default face_limit selection (default: auto).",
    )
    parser.add_argument(
        "--model",
        default=DEFAULT_MODEL,
        help=f"Tripo v3 model version (default: {DEFAULT_MODEL}; e.g. v3.5-20261108, v3.0-20250812).",
    )
    parser.add_argument(
        "--face-limit",
        type=int,
        default=None,
        help="Override target polygon face_limit for all items in this run.",
    )
    parser.add_argument(
        "--texture-quality",
        choices=["fast", "standard", "detailed", "extreme"],
        default="detailed",
        help="Tripo texture_quality tier (default: detailed).",
    )
    parser.add_argument(
        "--geometry-quality",
        choices=["standard", "detailed"],
        default=None,
        help="Optional Tripo geometry_quality tier.",
    )
    parser.add_argument(
        "--no-pbr",
        action="store_true",
        help="Disable PBR material generation (default: PBR enabled).",
    )
    parser.add_argument(
        "--concurrency",
        type=int,
        default=4,
        help="Maximum parallel Tripo tasks (default: 4).",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=600.0,
        help="Per-task poll timeout in seconds (default: 600).",
    )
    parser.add_argument(
        "--min-bytes",
        type=int,
        default=50_000,
        help="Minimum valid GLB size in bytes (default: 50000).",
    )
    parser.add_argument(
        "--skip-existing",
        action="store_true",
        help="Skip assets whose valid .glb already exists in --output-dir.",
    )
    parser.add_argument(
        "--manifest",
        type=Path,
        default=None,
        help="Optional path to write JSON manifest report.",
    )
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    if args.inspect_glb:
        results = []
        ok = True
        for raw_p in args.inspect_glb:
            p = Path(raw_p)
            try:
                stats = inspect_glb(p)
                results.append({"file": str(p), **stats})
                print(
                    f"[OK] {p.name}: {stats['kb']} KB | {stats['meshes']} meshes | "
                    f"{stats['vertices']} verts | {stats['triangles']} tris | "
                    f"{stats['materials']} mats | {stats['images']} textures"
                )
            except Exception as exc:
                ok = False
                results.append({"file": str(p), "valid_glb": False, "error": str(exc)})
                print(f"[FAIL] {p}: {exc}", file=sys.stderr)
        return 0 if ok else 1

    try:
        api_key = load_api_key(args.env_file)
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    client = TripoV3Client(api_key=api_key, base_url=args.api_base)

    balance_before: Optional[Dict[str, Any]] = None
    try:
        balance_before = client.get_balance()
        print_balance(balance_before)
    except Exception as exc:
        print(f"ERROR checking Tripo balance: {exc}", file=sys.stderr)
        return 3

    has_inputs = bool(args.input_dir or args.files)
    if args.check_balance and not has_inputs:
        if args.manifest:
            args.manifest.parent.mkdir(parents=True, exist_ok=True)
            args.manifest.write_text(
                json.dumps({"balance": balance_before}, indent=2), encoding="utf-8"
            )
        return 0

    if not has_inputs:
        parser.error("Provide --check-balance, --inspect-glb, or --input-dir/--files.")
    if not args.output_dir:
        parser.error("--output-dir is required when generating models.")

    images = collect_images(args.input_dir, args.files, args.only)
    if not images:
        print("No input images matched.", file=sys.stderr)
        return 1

    args.output_dir.mkdir(parents=True, exist_ok=True)
    print(
        f"Starting Tripo v3 batch: {len(images)} assets | model={args.model} | "
        f"concurrency={args.concurrency} | pbr={not args.no_pbr} | "
        f"texture_quality={args.texture_quality}",
        flush=True,
    )

    items_report: List[Dict[str, Any]] = []
    failures = 0

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.concurrency)) as pool:
        future_map = {
            pool.submit(
                process_single_image,
                client,
                img,
                args.output_dir,
                args.category,
                args.model,
                args.face_limit,
                args.texture_quality,
                not args.no_pbr,
                args.geometry_quality,
                args.skip_existing,
                args.min_bytes,
                args.timeout,
            ): img
            for img in images
        }
        for fut in concurrent.futures.as_completed(future_map):
            img = future_map[fut]
            try:
                res = fut.result()
                items_report.append(res)
            except TripoAPIError as exc:
                failures += 1
                print(f"[{img.stem}] API ERROR: {exc}", file=sys.stderr, flush=True)
                items_report.append(
                    {
                        "id": img.stem,
                        "status": "error",
                        "source": str(img),
                        "http_status": exc.status,
                        "api_code": exc.code,
                        "error": exc.message,
                    }
                )
            except Exception as exc:
                failures += 1
                print(f"[{img.stem}] ERROR: {exc}", file=sys.stderr, flush=True)
                items_report.append(
                    {
                        "id": img.stem,
                        "status": "error",
                        "source": str(img),
                        "error": str(exc),
                    }
                )

    items_report.sort(key=lambda r: priority_sort_key(Path(r["id"])))

    balance_after: Optional[Dict[str, Any]] = None
    try:
        balance_after = client.get_balance()
        print("After batch -> ", end="", flush=True)
        print_balance(balance_after)
    except Exception as exc:
        print(f"WARN: could not fetch post-run balance: {exc}", file=sys.stderr)

    manifest_data = {
        "api_base": args.api_base,
        "model": args.model,
        "pbr": not args.no_pbr,
        "texture_quality": args.texture_quality,
        "balance_before": balance_before,
        "balance_after": balance_after,
        "total": len(images),
        "succeeded": sum(1 for r in items_report if r["status"] in ("success", "skipped")),
        "failed": failures,
        "items": items_report,
    }

    if args.manifest:
        args.manifest.parent.mkdir(parents=True, exist_ok=True)
        args.manifest.write_text(json.dumps(manifest_data, indent=2), encoding="utf-8")
        print(f"Wrote manifest: {args.manifest}", flush=True)

    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
