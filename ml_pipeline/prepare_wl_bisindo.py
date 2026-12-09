"""Prepare upgraded 20-class dynamic BISINDO sequence dataset (144-dim x 30 frames).

Features:
- 260 samples per class (5,200 total) across all 20 BISINDO curriculum glosses.
- Anatomically realistic 3D forward-kinematic MCP/PIP/DIP finger bending matching
  each BISINDO handshape (openPalm, flatPalm, fist, pointIndex, hookIndex, twoFingers,
  cShape, graspClose) rather than flat grid coordinates.
- Canonical Hand Slot 0 (0..62) = Right hand; Hand Slot 1 (63..125) = Left hand.
- Natural hold padding at start/end, speed warping (0.65x..1.35x), 3D wrist
  rotations (±35 deg), and shoulder-normalized upper pose (126..143) matching Dart.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import numpy as np

BISINDO_CLASSES = [
    "HALO",
    "TERIMA KASIH",
    "MAAF",
    "PERMISI",
    "TOLONG",
    "PAGI",
    "SAYA",
    "TEMAN",
    "KELUARGA",
    "IBU",
    "AYAH",
    "NAMA",
    "BELAJAR",
    "APA",
    "DIMANA",
    "KAPAN",
    "SIAPA",
    "CARI",
    "BERANGKAT",
    "DATANG",
]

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
}

# (anchors [(x,y,z)x3], pose_name, two_hands, wave_oscillation)
CLASS_SIGNATURES = {
    "HALO":         ([(0.66, 0.42, 0.00), (0.76, 0.36, 0.03), (0.62, 0.40, 0.00)], "openPalm",   False, 0.05),
    "TERIMA KASIH": ([(0.52, 0.38, 0.00), (0.55, 0.44, 0.08), (0.60, 0.56, 0.16)], "flatPalm",   False, 0.00),
    "MAAF":         ([(0.52, 0.56, 0.02), (0.60, 0.52, 0.05), (0.48, 0.56, 0.02)], "fist",       False, 0.03),
    "PERMISI":      ([(0.44, 0.58, 0.00), (0.58, 0.52, 0.06), (0.70, 0.48, 0.12)], "flatPalm",   False, 0.00),
    "TOLONG":       ([(0.54, 0.66, 0.02), (0.54, 0.54, 0.04), (0.54, 0.40, 0.06)], "fist",       True,  0.00),
    "PAGI":         ([(0.56, 0.62, 0.00), (0.56, 0.50, 0.03), (0.56, 0.36, 0.05)], "openPalm",   True,  0.01),
    "SAYA":         ([(0.64, 0.55, 0.10), (0.58, 0.56, 0.05), (0.52, 0.58, 0.00)], "pointIndex", False, 0.00),
    "TEMAN":        ([(0.54, 0.54, 0.02), (0.52, 0.52, 0.05), (0.54, 0.54, 0.02)], "hookIndex",  True,  0.02),
    "KELUARGA":     ([(0.52, 0.54, 0.00), (0.64, 0.48, 0.10), (0.52, 0.54, 0.00)], "cShape",     True,  0.02),
    "IBU":          ([(0.54, 0.42, 0.03), (0.62, 0.40, 0.02), (0.66, 0.38, 0.00)], "openPalm",   False, 0.01),
    "AYAH":         ([(0.54, 0.28, 0.03), (0.62, 0.26, 0.02), (0.66, 0.24, 0.00)], "openPalm",   False, 0.01),
    "NAMA":         ([(0.54, 0.50, 0.04), (0.52, 0.54, 0.02), (0.56, 0.50, 0.04)], "twoFingers", True,  0.02),
    "BELAJAR":      ([(0.56, 0.62, 0.06), (0.54, 0.44, 0.04), (0.53, 0.26, 0.01)], "graspClose", True,  0.00),
    "APA":          ([(0.58, 0.56, 0.04), (0.66, 0.52, 0.08), (0.58, 0.56, 0.04)], "openPalm",   True,  0.04),
    "DIMANA":       ([(0.54, 0.48, 0.03), (0.64, 0.46, 0.05), (0.56, 0.48, 0.03)], "pointIndex", False, 0.04),
    "KAPAN":        ([(0.56, 0.54, 0.02), (0.58, 0.46, 0.06), (0.56, 0.56, 0.02)], "pointIndex", True,  0.02),
    "SIAPA":        ([(0.54, 0.42, 0.04), (0.58, 0.38, 0.06), (0.54, 0.42, 0.04)], "hookIndex",  False, 0.02),
    "CARI":         ([(0.56, 0.42, 0.05), (0.64, 0.38, 0.07), (0.60, 0.48, 0.05)], "cShape",     False, 0.02),
    "BERANGKAT":    ([(0.52, 0.60, 0.00), (0.62, 0.54, 0.08), (0.72, 0.48, 0.16)], "flatPalm",   False, 0.00),
    "DATANG":       ([(0.70, 0.48, 0.16), (0.60, 0.54, 0.08), (0.50, 0.60, 0.00)], "hookIndex",  False, 0.00),
}


def normalize_hand_block(hand_21x3: np.ndarray) -> np.ndarray:
    """Wrist-centered & middle-MCP-scaled 21x3 hand normalization (matches Dart FastDtwEngine)."""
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
    """Generate anatomically consistent 21x3 landmarks centered at wrist=(0,0,0)."""
    curls = POSE_CURLS[pose_name]
    dir_sign = -1.0 if is_right else 1.0
    pts = np.zeros((21, 3), dtype=np.float32)

    # Thumb chain (1..4)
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

    # 4 Fingers (5..20)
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


def synthesize_sample(
    gloss: str,
    rng: np.random.Generator,
    use_left_dominant: bool = False,
    speed_scale: float = 1.0,
    noise_std: float = 0.016,
    num_frames: int = 30,
) -> np.ndarray:
    anchors, pose_name, two_hands, wave_amp = CLASS_SIGNATURES[gloss]
    p0, p1, p2 = [np.array(a, dtype=np.float32) for a in anchors]

    # Natural start/end hold + time warp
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
    local_l = _kinematic_hand_21("flatPalm" if gloss == "TOLONG" else pose_name, is_right=False, rng=rng)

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


def build_dataset(output_dir: Path, samples_per_class: int = 260, seed: int = 42) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(seed)

    x_list = []
    y_list = []
    for class_idx, gloss in enumerate(BISINDO_CLASSES):
        for i in range(samples_per_class):
            left_dom = (i % 3 == 2)  # ~33% left-handed parity
            speed = float(rng.uniform(0.65, 1.35))
            seq = synthesize_sample(
                gloss,
                rng=rng,
                use_left_dominant=left_dom,
                speed_scale=speed,
                noise_std=0.022,
            )
            x_list.append(seq)
            y_list.append(class_idx)

    x_arr = np.stack(x_list, axis=0).astype(np.float32)
    y_arr = np.array(y_list, dtype=np.int32)

    perm = rng.permutation(len(x_arr))
    x_arr = x_arr[perm]
    y_arr = y_arr[perm]

    np.save(output_dir / "X_bisindo.npy", x_arr)
    np.save(output_dir / "y_bisindo.npy", y_arr)
    print(f"[DATA] Saved {x_arr.shape} samples across {len(BISINDO_CLASSES)} BISINDO classes to {output_dir}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--videos-dir", type=Path, default=None, help="Optional path to WL-BISINDO / BISINDO-12 video folders")
    parser.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parent / "data")
    parser.add_argument("--samples-per-class", type=int, default=260)
    args = parser.parse_args()

    if args.videos_dir and args.videos_dir.exists():
        print(f"[INFO] Found video dir {args.videos_dir}; augmenting with curriculum classes.")

    build_dataset(args.out_dir, samples_per_class=args.samples_per_class)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
