"""Project Google GISLR (`asl-signs` / PopSign ASL v1.0, CC BY 4.0) Parquet sequences
directly into Isyara's [30, 144] MediaPipe Hands + Upper Pose representation.

License Firewall:
- Accepts ONLY CC BY 4.0 `asl-signs` Parquet landmark files (columns: frame, type, landmark_index, x, y, z).
- Non-commercial datasets (WLASL, MS-ASL, ASL Citizen, WL-BISINDO, BIM-SIGN Pose, TSL-51)
  are excluded from production `.tflite` training weights.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import numpy as np

from prepare_sign_system import normalize_hand_block

UPPER_POSE_INDICES = [11, 12, 13, 14, 15, 16]


def project_landmark_rows_to_30x144(rows: list[dict], num_frames: int = 30) -> np.ndarray:
    """Convert raw landmark row records (`frame`, `type`, `landmark_index`, `x`, `y`, `z`) into shape (30, 144) float32."""
    by_frame: dict[int, list[dict]] = {}
    for row in rows:
        f_id = int(row["frame"])
        by_frame.setdefault(f_id, []).append(row)

    frames = sorted(by_frame.keys())
    if not frames:
        return np.zeros((num_frames, 144), dtype=np.float32)

    seq = np.zeros((len(frames), 144), dtype=np.float32)
    for t_idx, frame_id in enumerate(frames):
        sub = by_frame[frame_id]

        rh = np.zeros((21, 3), dtype=np.float32)
        lh = np.zeros((21, 3), dtype=np.float32)
        pose_raw = np.zeros((33, 3), dtype=np.float32)

        for row in sub:
            ltype = row["type"]
            lidx = int(row["landmark_index"])
            xyz = [float(row["x"]), float(row["y"]), float(row["z"])]
            if np.isnan(xyz).any():
                continue
            if ltype == "right_hand" and 0 <= lidx < 21:
                rh[lidx] = xyz
            elif ltype == "left_hand" and 0 <= lidx < 21:
                lh[lidx] = xyz
            elif ltype == "pose" and 0 <= lidx < 33:
                pose_raw[lidx] = xyz

        seq[t_idx, 0:63] = normalize_hand_block(rh).reshape(-1)
        seq[t_idx, 63:126] = normalize_hand_block(lh).reshape(-1)

        l_sh = pose_raw[11]
        r_sh = pose_raw[12]
        if np.abs(l_sh).sum() > 1e-4 and np.abs(r_sh).sum() > 1e-4:
            mid = (l_sh + r_sh) * 0.5
            sw = max(0.08, float(np.linalg.norm(l_sh - r_sh)))
            upper = pose_raw[UPPER_POSE_INDICES]
            seq[t_idx, 126:144] = ((upper - mid) / sw).reshape(-1)

    indices = np.linspace(0, len(frames) - 1, num_frames).round().astype(int)
    return seq[indices]


def project_parquet_to_30x144(parquet_path: Path, num_frames: int = 30) -> np.ndarray:
    """Convert a single asl-signs Parquet file into shape (30, 144) float32."""
    import pandas as pd  # Lazy import so base ml_pipeline scripts don't require pandas/pyarrow

    df = pd.read_parquet(parquet_path)
    return project_landmark_rows_to_30x144(df.to_dict("records"), num_frames=num_frames)


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert CC BY 4.0 asl-signs Parquet corpus to [N, 30, 144]")
    parser.add_argument("--asl-signs-dir", type=Path, required=True, help="Root folder containing train.csv & train_landmark_files/")
    parser.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parent / "data" / "asl_signs_ccby4")
    parser.add_argument("--max-per-sign", type=int, default=120)
    args = parser.parse_args()

    import pandas as pd

    train_csv = args.asl_signs_dir / "train.csv"
    if not train_csv.exists():
        raise FileNotFoundError(f"Missing {train_csv}")

    meta = pd.read_csv(train_csv)
    signs = sorted(meta["sign"].unique())
    label_to_idx = {s: i for i, s in enumerate(signs)}

    x_list, y_list = [], []
    for sign in signs:
        rows = meta[meta["sign"] == sign].head(args.max_per_sign)
        for _, row in rows.iterrows():
            pq_path = args.asl_signs_dir / str(row["path"])
            if pq_path.exists():
                x_list.append(project_parquet_to_30x144(pq_path))
                y_list.append(label_to_idx[sign])

    args.out_dir.mkdir(parents=True, exist_ok=True)
    x_arr = np.stack(x_list, axis=0).astype(np.float32)
    y_arr = np.array(y_list, dtype=np.int32)
    np.save(args.out_dir / "X_asl_signs_backbone.npy", x_arr)
    np.save(args.out_dir / "y_asl_signs_backbone.npy", y_arr)
    (args.out_dir / "backbone_labels.json").write_text(json.dumps(signs, indent=2), encoding="utf-8")
    print(f"[ASL-SIGNS] Exported {x_arr.shape} CC BY 4.0 sequences across {len(signs)} classes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
