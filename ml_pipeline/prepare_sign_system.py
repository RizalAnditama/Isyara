"""Prepare [N, 30, 144] multi-Sign-System dynamic sequence datasets (BISINDO, ASL, BIM).

License-safe data generation & loader:
- Supports `bisindo` (inl), `asl` (ase), and `bim` (xml) across 20 shared conceptIds.
- Includes `fPinch` (F-handshape) alongside the 8 core poses and 6 explicit ASL/BIM
  kinematic overrides (`halo`, `permisi`, `keluarga`, `maaf`, `berangkat`, `datang`).
- Applies pose-dropout augmentation (zeros dims 126..143 on 25% of samples) so models
  work cleanly when `needPose == false` during Bridge free-signing mode.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import numpy as np

CONCEPT_IDS = [
    "halo",
    "terima_kasih",
    "maaf",
    "permisi",
    "tolong",
    "pagi",
    "saya",
    "teman",
    "keluarga",
    "ibu",
    "ayah",
    "nama",
    "belajar",
    "apa",
    "dimana",
    "kapan",
    "siapa",
    "cari",
    "berangkat",
    "datang",
]

SIGN_SYSTEM_GLOSSES: dict[str, list[str]] = {
    "bisindo": [
        "HALO", "TERIMA KASIH", "MAAF", "PERMISI", "TOLONG", "PAGI",
        "SAYA", "TEMAN", "KELUARGA", "IBU", "AYAH", "NAMA", "BELAJAR",
        "APA", "DIMANA", "KAPAN", "SIAPA", "CARI", "BERANGKAT", "DATANG",
    ],
    "asl": [
        "HELLO", "THANK YOU", "SORRY", "EXCUSE ME", "HELP", "MORNING",
        "I", "FRIEND", "FAMILY", "MOTHER", "FATHER", "NAME", "LEARN",
        "WHAT", "WHERE", "WHEN", "WHO", "SEARCH", "GO", "COME",
    ],
    "bim": [
        "HAI", "TERIMA KASIH", "MAAF", "TUMPANG LALU", "TOLONG", "PAGI",
        "SAYA", "KAWAN", "KELUARGA", "IBU", "BAPA", "NAMA", "BELAJAR",
        "APA", "DI MANA", "BILA", "SIAPA", "CARI", "PERGI", "DATANG",
    ],
}

# Pose curl profiles: per-finger [mcp, pip, dip] curl angles in radians
POSE_CURLS = {
    "openPalm":   [[0.15, 0.08, 0.05], [0.05, 0.06, 0.05], [0.04, 0.05, 0.05], [0.06, 0.07, 0.05], [0.08, 0.09, 0.06]],
    "flatPalm":   [[0.22, 0.12, 0.10], [0.03, 0.04, 0.03], [0.03, 0.04, 0.03], [0.04, 0.04, 0.03], [0.05, 0.05, 0.04]],
    "fist":       [[0.45, 0.55, 0.45], [1.35, 1.45, 1.05], [1.40, 1.48, 1.08], [1.38, 1.45, 1.05], [1.32, 1.40, 1.00]],
    "pointIndex": [[0.45, 0.50, 0.40], [0.04, 0.05, 0.04], [1.38, 1.45, 1.05], [1.38, 1.45, 1.05], [1.32, 1.40, 1.00]],
    "hookIndex":  [[0.45, 0.48, 0.35], [0.65, 1.05, 0.72], [1.38, 1.45, 1.05], [1.38, 1.45, 1.05], [1.32, 1.40, 1.00]],
    "twoFingers": [[0.45, 0.52, 0.38], [0.04, 0.05, 0.04], [0.04, 0.05, 0.04], [1.38, 1.45, 1.05], [1.32, 1.40, 1.00]],
    "cShape":     [[0.35, 0.28, 0.25], [0.55, 0.72, 0.45], [0.58, 0.75, 0.46], [0.60, 0.76, 0.46], [0.62, 0.75, 0.44]],
    "graspClose": [[0.55, 0.35, 0.25], [0.95, 0.45, 0.25], [0.98, 0.48, 0.25], [1.00, 0.48, 0.25], [0.98, 0.45, 0.25]],
    "fPinch":     [[0.58, 0.42, 0.32], [0.88, 0.95, 0.78], [0.04, 0.05, 0.04], [0.05, 0.06, 0.04], [0.06, 0.08, 0.05]],
}

# Base signatures keyed by conceptId: (anchors [(x,y,z)x3], pose_name, two_hands, wave_oscillation, left_pose_override)
BASE_SIGNATURES: dict[str, tuple[list[tuple[float, float, float]], str, bool, float, str | None]] = {
    "halo":         ([(0.66, 0.42, 0.00), (0.76, 0.36, 0.03), (0.62, 0.40, 0.00)], "openPalm",   False, 0.05, None),
    "terima_kasih": ([(0.52, 0.38, 0.00), (0.55, 0.44, 0.08), (0.60, 0.56, 0.16)], "flatPalm",   False, 0.00, None),
    "maaf":         ([(0.52, 0.56, 0.02), (0.60, 0.52, 0.05), (0.48, 0.56, 0.02)], "fist",       False, 0.03, None),
    "permisi":      ([(0.44, 0.58, 0.00), (0.58, 0.52, 0.06), (0.70, 0.48, 0.12)], "flatPalm",   False, 0.00, None),
    "tolong":       ([(0.54, 0.66, 0.02), (0.54, 0.54, 0.04), (0.54, 0.40, 0.06)], "fist",       True,  0.00, "flatPalm"),
    "pagi":         ([(0.56, 0.62, 0.00), (0.56, 0.50, 0.03), (0.56, 0.36, 0.05)], "openPalm",   True,  0.01, "flatPalm"),
    "saya":         ([(0.64, 0.55, 0.10), (0.58, 0.56, 0.05), (0.52, 0.58, 0.00)], "pointIndex", False, 0.00, None),
    "teman":        ([(0.54, 0.54, 0.02), (0.52, 0.52, 0.05), (0.54, 0.54, 0.02)], "hookIndex",  True,  0.02, None),
    "keluarga":     ([(0.52, 0.54, 0.00), (0.64, 0.48, 0.10), (0.52, 0.54, 0.00)], "cShape",     True,  0.02, None),
    "ibu":          ([(0.54, 0.42, 0.03), (0.62, 0.40, 0.02), (0.66, 0.38, 0.00)], "openPalm",   False, 0.01, None),
    "ayah":         ([(0.54, 0.28, 0.03), (0.62, 0.26, 0.02), (0.66, 0.24, 0.00)], "openPalm",   False, 0.01, None),
    "nama":         ([(0.54, 0.50, 0.04), (0.52, 0.54, 0.02), (0.56, 0.50, 0.04)], "twoFingers", True,  0.02, None),
    "belajar":      ([(0.56, 0.62, 0.06), (0.54, 0.44, 0.04), (0.53, 0.26, 0.01)], "graspClose", True,  0.00, "flatPalm"),
    "apa":          ([(0.58, 0.56, 0.04), (0.66, 0.52, 0.08), (0.58, 0.56, 0.04)], "openPalm",   True,  0.04, None),
    "dimana":       ([(0.54, 0.48, 0.03), (0.64, 0.46, 0.05), (0.56, 0.48, 0.03)], "pointIndex", False, 0.04, None),
    "kapan":        ([(0.56, 0.54, 0.02), (0.58, 0.46, 0.06), (0.56, 0.56, 0.02)], "pointIndex", True,  0.02, None),
    "siapa":        ([(0.54, 0.42, 0.04), (0.58, 0.38, 0.06), (0.54, 0.42, 0.04)], "hookIndex",  False, 0.02, None),
    "cari":         ([(0.56, 0.42, 0.05), (0.64, 0.38, 0.07), (0.60, 0.48, 0.05)], "cShape",     False, 0.02, None),
    "berangkat":    ([(0.52, 0.60, 0.00), (0.62, 0.54, 0.08), (0.72, 0.48, 0.16)], "flatPalm",   False, 0.00, None),
    "datang":       ([(0.70, 0.48, 0.16), (0.60, 0.54, 0.08), (0.50, 0.60, 0.00)], "hookIndex",  False, 0.00, None),
}

# Explicit kinematic overrides for the 6 divergent Sign System concepts (Issue #12)
SIGN_SYSTEM_OVERRIDES: dict[str, dict[str, tuple[list[tuple[float, float, float]], str, bool, float, str | None]]] = {
    "asl": {
        "halo":      ([(0.56, 0.28, 0.02), (0.66, 0.28, 0.08), (0.74, 0.32, 0.14)], "flatPalm",   False, 0.00, None),
        "permisi":   ([(0.46, 0.58, 0.04), (0.54, 0.56, 0.10), (0.62, 0.54, 0.16)], "flatPalm",   True,  0.02, "flatPalm"),
        "keluarga":  ([(0.52, 0.54, 0.00), (0.66, 0.50, 0.10), (0.54, 0.54, 0.12)], "fPinch",     True,  0.02, "fPinch"),
        "berangkat": ([(0.52, 0.56, 0.02), (0.62, 0.48, 0.10), (0.72, 0.44, 0.18)], "pointIndex", True,  0.00, "pointIndex"),
        "datang":    ([(0.72, 0.44, 0.16), (0.62, 0.50, 0.08), (0.52, 0.56, 0.02)], "pointIndex", True,  0.00, "pointIndex"),
    },
    "bim": {
        "halo":      ([(0.64, 0.44, 0.02), (0.74, 0.38, 0.05), (0.62, 0.42, 0.02)], "openPalm",   False, 0.05, None),
        "maaf":      ([(0.54, 0.54, 0.04), (0.52, 0.52, 0.08), (0.54, 0.54, 0.04)], "flatPalm",   True,  0.01, "flatPalm"),
        "permisi":   ([(0.44, 0.56, 0.02), (0.56, 0.52, 0.08), (0.66, 0.48, 0.14)], "flatPalm",   True,  0.00, "flatPalm"),
        "keluarga":  ([(0.52, 0.54, 0.00), (0.66, 0.50, 0.10), (0.54, 0.54, 0.12)], "fPinch",     True,  0.02, "fPinch"),
        "berangkat": ([(0.52, 0.58, 0.02), (0.62, 0.50, 0.10), (0.72, 0.44, 0.18)], "pointIndex", False, 0.00, None),
        "datang":    ([(0.70, 0.46, 0.16), (0.60, 0.52, 0.08), (0.50, 0.58, 0.02)], "pointIndex", False, 0.00, None),
    },
}


def normalize_hand_block(hand_21x3: np.ndarray) -> np.ndarray:
    if np.abs(hand_21x3).sum() < 1e-5:
        return np.zeros((21, 3), dtype=np.float32)
    wrist = hand_21x3[0:1, :]
    centered = hand_21x3 - wrist
    scale = float(np.linalg.norm(centered[9]))
    if scale < 1e-4:
        scale = 1.0
    return (centered / scale).astype(np.float32)


def _rotate_3d(pts: np.ndarray, pitch: float, yaw: float, roll: float) -> np.ndarray:
    cx, sx = np.cos(pitch), np.sin(pitch)
    cy, sy = np.cos(yaw), np.sin(yaw)
    cz, sz = np.cos(roll), np.sin(roll)
    rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]], dtype=np.float32)
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]], dtype=np.float32)
    rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]], dtype=np.float32)
    return pts @ (rz @ ry @ rx).T


def _kinematic_hand_21(
    pose_name: str,
    is_right: bool,
    rng: np.random.Generator,
    curl_jitter: float = 0.08,
) -> np.ndarray:
    curls = POSE_CURLS[pose_name]
    dir_sign = -1.0 if is_right else 1.0
    pts = np.zeros((21, 3), dtype=np.float32)

    t_curls = curls[0]
    tx, ty, tz = dir_sign * 0.04, -0.035, 0.01
    t_pitch = 0.22
    t_splay = dir_sign * 0.52
    t_lens = [0.040, 0.038, 0.032]
    for i in range(3):
        if i == 0:
            pts[1] = [tx, ty, tz]
        t_pitch += t_curls[i] + float(rng.normal(0.0, curl_jitter))
        horiz = t_lens[i] * np.cos(t_pitch * 0.65)
        tx += np.sin(t_splay) * horiz * (1.0 if i == 0 else 0.72)
        ty -= np.cos(t_splay * 0.7) * horiz
        tz -= np.sin(t_pitch) * t_lens[i] * 0.75
        pts[2 + i] = [tx, ty, tz]

    mcp_x = [dir_sign * 0.038, dir_sign * 0.003, -dir_sign * 0.032, -dir_sign * 0.064]
    mcp_y = [-0.112, -0.120, -0.112, -0.100]
    splay = [dir_sign * 0.08, dir_sign * 0.01, -dir_sign * 0.04, -dir_sign * 0.09]
    lens = [
        [0.042, 0.032, 0.025],
        [0.046, 0.036, 0.027],
        [0.042, 0.034, 0.025],
        [0.035, 0.026, 0.020],
    ]
    for f_idx in range(4):
        base = 5 + f_idx * 4
        fx, fy, fz = mcp_x[f_idx], mcp_y[f_idx], 0.0
        pts[base] = [fx, fy, fz]
        cum_pitch = 0.0
        f_curls = curls[1 + f_idx]
        for j in range(3):
            cum_pitch += f_curls[j] + float(rng.normal(0.0, curl_jitter))
            seg_len = lens[f_idx][j]
            reach_y = seg_len * np.cos(cum_pitch)
            out_z = seg_len * np.sin(cum_pitch)
            fx += np.sin(splay[f_idx]) * reach_y
            fy -= np.cos(splay[f_idx]) * reach_y
            fz += out_z
            pts[base + 1 + j] = [fx, fy, fz]

    return pts


def get_signature(sign_system_id: str, concept_id: str):
    return SIGN_SYSTEM_OVERRIDES.get(sign_system_id, {}).get(
        concept_id,
        BASE_SIGNATURES[concept_id],
    )


def synthesize_sample(
    sign_system_id: str,
    concept_id: str,
    rng: np.random.Generator,
    use_left_dominant: bool = False,
    speed_scale: float = 1.0,
    noise_std: float = 0.020,
    pose_dropout: bool = False,
    num_frames: int = 30,
) -> np.ndarray:
    anchors, pose_name, two_hands, wave_amp, left_pose = get_signature(
        sign_system_id, concept_id
    )
    p0, p1, p2 = [np.array(a, dtype=np.float32) for a in anchors]

    t_raw = np.linspace(0.0, 1.0, num_frames, dtype=np.float32)
    t_warped = np.clip((t_raw - 0.5) * speed_scale + 0.5, 0.0, 1.0)

    seq = np.zeros((num_frames, 144), dtype=np.float32)
    phase_shift = rng.uniform(-0.06, 0.06, size=3).astype(np.float32)
    base_pitch = float(rng.uniform(-0.45, 0.45))
    base_yaw = float(rng.uniform(-0.50, 0.50))
    base_roll = float(rng.uniform(-0.38, 0.38))

    shoulder_w = float(rng.uniform(0.28, 0.44))
    l_shoulder = np.array([-shoulder_w * 0.5, 0.0, 0.0], dtype=np.float32)
    r_shoulder = np.array([shoulder_w * 0.5, 0.0, 0.0], dtype=np.float32)

    local_r = _kinematic_hand_21(pose_name, is_right=not (use_left_dominant and not two_hands), rng=rng)
    local_l = _kinematic_hand_21(left_pose or pose_name, is_right=False, rng=rng)

    for t_idx, u in enumerate(t_warped):
        wrist_pos = (
            ((1 - u) ** 2) * p0
            + 2 * (1 - u) * u * p1
            + (u ** 2) * p2
            + phase_shift
        )
        if wave_amp > 0.0:
            wrist_pos[0] += wave_amp * np.sin(2.0 * np.pi * u)
        if use_left_dominant and not two_hands:
            wrist_pos[0] = 1.0 - wrist_pos[0]

        hand1 = _rotate_3d(local_r, base_pitch + 0.12 * u, base_yaw, base_roll + wave_amp * np.sin(4.0 * np.pi * u))
        hand1 = hand1 + wrist_pos + rng.normal(0.0, noise_std * 0.35, size=(21, 3)).astype(np.float32)
        norm_h1 = normalize_hand_block(hand1)

        norm_h2 = np.zeros((21, 3), dtype=np.float32)
        if two_hands:
            w2 = wrist_pos.copy()
            w2[0] = 1.0 - w2[0]
            hand2 = _rotate_3d(local_l, base_pitch, -base_yaw, -base_roll)
            hand2 = hand2 + w2 + rng.normal(0.0, noise_std * 0.35, size=(21, 3)).astype(np.float32)
            norm_h2 = normalize_hand_block(hand2)

        if use_left_dominant and not two_hands:
            seq[t_idx, 0:63] = np.zeros(63, dtype=np.float32)
            seq[t_idx, 63:126] = norm_h1.reshape(-1)
        else:
            seq[t_idx, 0:63] = norm_h1.reshape(-1)
            seq[t_idx, 63:126] = norm_h2.reshape(-1)

        if not pose_dropout:
            wx_rel = wrist_pos[0] - 0.5
            wy_rel = wrist_pos[1] - 0.45
            wz_rel = wrist_pos[2]
            r_wrist = np.array([wx_rel, wy_rel, wz_rel], dtype=np.float32)
            l_wrist = (
                np.array([-wx_rel, wy_rel, wz_rel], dtype=np.float32)
                if two_hands
                else np.array([-0.15, 0.25, 0.0], dtype=np.float32)
            )
            r_elbow = (r_shoulder + r_wrist) * 0.55 + np.array([0.04, 0.08, 0.0], dtype=np.float32)
            l_elbow = (l_shoulder + l_wrist) * 0.55 + np.array([-0.04, 0.08, 0.0], dtype=np.float32)
            if use_left_dominant and not two_hands:
                l_wrist, r_wrist = np.array([-wx_rel, wy_rel, wz_rel], dtype=np.float32), l_wrist

            pose_pts = np.stack([l_shoulder, r_shoulder, l_elbow, r_elbow, l_wrist, r_wrist], axis=0)
            pose_norm = (pose_pts / shoulder_w) + rng.normal(0.0, noise_std * 0.4, size=(6, 3)).astype(np.float32)
            seq[t_idx, 126:144] = pose_norm.reshape(-1)

    return seq


_FORBIDDEN_RAW_KEYS = {
    "video",
    "video_url",
    "video_bytes",
    "image",
    "image_bytes",
    "face_landmarks",
    "face_coordinates",
    "raw_frame",
    "audio_pcm",
}


def _check_no_forbidden_raw_keys(node: object) -> None:
    if isinstance(node, dict):
        for k, v in node.items():
            if str(k).lower() in _FORBIDDEN_RAW_KEYS:
                raise ValueError(f"Rejected payload violating Zero-Raw-Data Storage: {k}")
            _check_no_forbidden_raw_keys(v)
    elif isinstance(node, list):
        for item in node:
            _check_no_forbidden_raw_keys(item)


def load_skeleton_pack_v2_sequences(
    pack_json_path: Path,
    sign_system_id: str,
    num_frames: int = 30,
) -> tuple[np.ndarray, np.ndarray]:
    """Load community `isyara-skeleton-pack-v2` JSON samples into (N, 30, 144) float32."""
    payload = json.loads(pack_json_path.read_text(encoding="utf-8"))
    _check_no_forbidden_raw_keys(payload)
    if not isinstance(payload, dict):
        raise ValueError("Invalid skeleton pack JSON root object")

    target_sys = sign_system_id.strip().lower()
    bundle_sys = str(payload.get("sign_system_id", target_sys)).strip().lower()
    concept_to_idx = {cid: idx for idx, cid in enumerate(CONCEPT_IDS)}

    x_list: list[np.ndarray] = []
    y_list: list[int] = []
    for entry in payload.get("entries", []):
        if not isinstance(entry, dict):
            continue
        entry_sys = str(entry.get("sign_system_id") or bundle_sys).strip().lower()
        if entry_sys != target_sys:
            continue
        cid = str(entry.get("concept_id") or entry.get("word", "")).strip().lower()
        if cid not in concept_to_idx:
            continue
        label_idx = concept_to_idx[cid]

        for sample in entry.get("samples", []):
            if not sample:
                continue
            arr = np.asarray(sample, dtype=np.float32)
            if arr.ndim != 2 or arr.shape[1] not in (126, 144):
                continue
            if arr.shape[1] == 126:
                padded = np.zeros((arr.shape[0], 144), dtype=np.float32)
                padded[:, :126] = arr
                arr = padded
            normalized = np.zeros_like(arr, dtype=np.float32)
            for t_i in range(arr.shape[0]):
                rh = normalize_hand_block(arr[t_i, 0:63].reshape(21, 3)).reshape(-1)
                lh = normalize_hand_block(arr[t_i, 63:126].reshape(21, 3)).reshape(-1)
                normalized[t_i, 0:63] = rh
                normalized[t_i, 63:126] = lh
                normalized[t_i, 126:144] = arr[t_i, 126:144]
            indices = np.linspace(0, normalized.shape[0] - 1, num_frames).round().astype(int)
            x_list.append(normalized[indices])
            y_list.append(label_idx)

    if not x_list:
        return np.zeros((0, num_frames, 144), dtype=np.float32), np.zeros((0,), dtype=np.int32)
    return np.stack(x_list, axis=0).astype(np.float32), np.array(y_list, dtype=np.int32)


def build_sign_system_dataset(
    sign_system_id: str,
    output_dir: Path,
    samples_per_class: int = 260,
    seed: int = 42,
    skeleton_pack: Path | None = None,
) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)
    seed_offset = {"bisindo": 0, "asl": 1000, "bim": 2000}.get(sign_system_id, 3000)
    rng = np.random.default_rng(seed + seed_offset)

    x_list = []
    y_list = []
    signer_list = []
    for class_idx, concept_id in enumerate(CONCEPT_IDS):
        for i in range(samples_per_class):
            left_dom = (i % 3 == 2)
            pose_drop = (i % 4 == 3)  # 25% pose-dropout matching needPose=false
            speed = float(rng.uniform(0.65, 1.35))
            seq = synthesize_sample(
                sign_system_id=sign_system_id,
                concept_id=concept_id,
                rng=rng,
                use_left_dominant=left_dom,
                speed_scale=speed,
                noise_std=0.022,
                pose_dropout=pose_drop,
            )
            x_list.append(seq)
            y_list.append(class_idx)
            signer_list.append(f"synth_{i % 10}")

    if skeleton_pack is not None and skeleton_pack.exists():
        sk_x, sk_y = load_skeleton_pack_v2_sequences(skeleton_pack, sign_system_id)
        if len(sk_x) > 0:
            x_list.extend(list(sk_x))
            y_list.extend(sk_y.tolist())
            signer_list.extend(["community_pack"] * len(sk_x))

    x_arr = np.stack(x_list, axis=0).astype(np.float32)
    y_arr = np.array(y_list, dtype=np.int32)
    s_arr = np.array(signer_list)
    perm = rng.permutation(len(x_arr))
    x_arr = x_arr[perm]
    y_arr = y_arr[perm]
    s_arr = s_arr[perm]

    np.save(output_dir / f"X_{sign_system_id}.npy", x_arr)
    np.save(output_dir / f"y_{sign_system_id}.npy", y_arr)
    np.save(output_dir / f"signers_{sign_system_id}.npy", s_arr)
    print(f"[DATA] Saved {x_arr.shape} for '{sign_system_id}' to {output_dir}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--sign-system", choices=["bisindo", "asl", "bim", "all"], default="all")
    parser.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parent / "data")
    parser.add_argument("--samples-per-class", type=int, default=260)
    parser.add_argument("--skeleton-pack", type=Path, default=None, help="Optional isyara-skeleton-pack-v2 JSON bundle")
    args = parser.parse_args()

    systems = ["bisindo", "asl", "bim"] if args.sign_system == "all" else [args.sign_system]
    for sys_id in systems:
        build_sign_system_dataset(
            sys_id,
            args.out_dir,
            samples_per_class=args.samples_per_class,
            skeleton_pack=args.skeleton_pack,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
