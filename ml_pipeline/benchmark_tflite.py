"""Signer-disjoint split & TFLite inference latency/accuracy benchmark for Sign System packs."""

from __future__ import annotations

import argparse
import time
from pathlib import Path
import numpy as np
import tensorflow as tf

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = Path(__file__).resolve().parent / "data"
PACKS_ROOT = ROOT / "isyara_app" / "assets" / "packs"


def signer_disjoint_split(
    signer_ids: np.ndarray,
    val_ratio: float = 0.2,
    seed: int = 42,
) -> tuple[np.ndarray, np.ndarray]:
    """Split sample indices so no signer appears in both train and validation sets."""
    rng = np.random.default_rng(seed)
    unique_signers = np.unique(signer_ids)
    shuffled = unique_signers.copy()
    rng.shuffle(shuffled)

    val_count = max(1, int(round(len(shuffled) * val_ratio))) if len(shuffled) > 1 else 0
    val_signers = set(shuffled[:val_count].tolist())

    val_mask = np.isin(signer_ids, list(val_signers))
    val_idx = np.where(val_mask)[0]
    train_idx = np.where(~val_mask)[0]
    return train_idx, val_idx


def evaluate_tflite_model(
    model_path: Path,
    x_eval: np.ndarray,
    y_eval: np.ndarray,
    num_runs_warmup: int = 2,
) -> dict[str, float | int]:
    """Evaluate classification accuracy and per-sample p50/p95 inference latency (ms)."""
    interpreter = tf.lite.Interpreter(model_path=str(model_path))
    interpreter.allocate_tensors()
    input_idx = interpreter.get_input_details()[0]["index"]
    output_idx = interpreter.get_output_details()[0]["index"]

    n = int(len(x_eval))
    if n == 0:
        return {"num_samples": 0, "accuracy": 0.0, "p50_ms": 0.0, "p95_ms": 0.0}

    for i in range(min(num_runs_warmup, n)):
        interpreter.set_tensor(input_idx, x_eval[i : i + 1].astype(np.float32))
        interpreter.invoke()

    latencies_ms: list[float] = []
    correct = 0
    for i in range(n):
        sample = x_eval[i : i + 1].astype(np.float32)
        t0 = time.perf_counter()
        interpreter.set_tensor(input_idx, sample)
        interpreter.invoke()
        probs = interpreter.get_tensor(output_idx)[0]
        dt_ms = (time.perf_counter() - t0) * 1000.0
        latencies_ms.append(dt_ms)
        if int(np.argmax(probs)) == int(y_eval[i]):
            correct += 1

    lat_arr = np.array(latencies_ms, dtype=np.float64)
    return {
        "num_samples": n,
        "accuracy": float(correct / n),
        "p50_ms": float(np.percentile(lat_arr, 50)),
        "p95_ms": float(np.percentile(lat_arr, 95)),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Benchmark built-in TFLite Sign System packs")
    parser.add_argument("--sign-system", choices=["bisindo", "asl", "bim", "all"], default="all")
    parser.add_argument("--max-samples", type=int, default=120)
    args = parser.parse_args()

    systems = ["bisindo", "asl", "bim"] if args.sign_system == "all" else [args.sign_system]
    for sys_id in systems:
        model_path = PACKS_ROOT / sys_id / "model.tflite"
        x_path = DATA_DIR / f"X_{sys_id}.npy"
        y_path = DATA_DIR / f"y_{sys_id}.npy"
        s_path = DATA_DIR / f"signers_{sys_id}.npy"
        if not (model_path.exists() and x_path.exists() and y_path.exists()):
            print(f"[SKIP] Missing model or dataset for '{sys_id}'")
            continue
        x_arr = np.load(x_path)
        y_arr = np.load(y_path)
        if s_path.exists():
            signers = np.load(s_path)
            _, val_idx = signer_disjoint_split(signers, val_ratio=0.2, seed=42)
            x_arr = x_arr[val_idx]
            y_arr = y_arr[val_idx]
        x_arr = x_arr[: args.max_samples]
        y_arr = y_arr[: args.max_samples]
        metrics = evaluate_tflite_model(model_path, x_arr, y_arr)
        print(
            f"[BENCH] {sys_id}: n={metrics['num_samples']} acc={metrics['accuracy']:.3f} "
            f"p50={metrics['p50_ms']:.2f}ms p95={metrics['p95_ms']:.2f}ms"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
