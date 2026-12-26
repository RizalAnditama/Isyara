import json
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from prepare_asl_signs_parquet import project_landmark_rows_to_30x144  # noqa: E402
from prepare_sign_system import load_skeleton_pack_v2_sequences  # noqa: E402
import benchmark_tflite  # noqa: E402


class TestMlPipelineSeams(unittest.TestCase):
    def test_load_skeleton_pack_v2_rejects_raw_keys_and_projects_126_and_144(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)

            poisoned = tmp_path / "poisoned.json"
            poisoned.write_text(
                json.dumps({
                    "schema": "isyara-skeleton-pack-v2",
                    "sign_system_id": "bisindo",
                    "entries": [
                        {
                            "word": "Halo",
                            "concept_id": "halo",
                            "face_coordinates": [0.1, 0.2],
                            "samples": [[[0.0] * 144]],
                        }
                    ],
                }),
                encoding="utf-8",
            )
            with self.assertRaises(ValueError):
                load_skeleton_pack_v2_sequences(poisoned, sign_system_id="bisindo")

            valid = tmp_path / "community.json"
            sample_144 = [[0.05] * 144 for _ in range(12)]
            sample_126 = [[0.03] * 126 for _ in range(40)]
            valid.write_text(
                json.dumps({
                    "schema": "isyara-skeleton-pack-v2",
                    "sign_system_id": "bisindo",
                    "entries": [
                        {
                            "word": "Halo",
                            "concept_id": "halo",
                            "samples": [sample_144, sample_126],
                        },
                        {
                            "word": "Tolong",
                            "concept_id": "tolong",
                            "sign_system_id": "asl",
                            "samples": [sample_144],
                        },
                    ],
                }),
                encoding="utf-8",
            )
            x_arr, y_arr = load_skeleton_pack_v2_sequences(
                valid, sign_system_id="bisindo"
            )
            self.assertEqual(x_arr.shape, (2, 30, 144))
            self.assertEqual(x_arr.dtype, np.float32)
            self.assertEqual(y_arr.tolist(), [0, 0])

    def test_project_landmark_rows_to_30x144_normalizes_upper_pose(self):
        rows = []
        for frame in (0, 2, 5):
            # Pose shoulders (11, 12) + right wrist (16)
            rows.append({"frame": frame, "type": "pose", "landmark_index": 11, "x": 0.4, "y": 0.5, "z": 0.0})
            rows.append({"frame": frame, "type": "pose", "landmark_index": 12, "x": 0.6, "y": 0.5, "z": 0.0})
            rows.append({"frame": frame, "type": "pose", "landmark_index": 16, "x": 0.7, "y": 0.3, "z": 0.0})
            # Right hand wrist (0) + middle MCP (9) with NaN landmark tolerance
            rows.append({"frame": frame, "type": "right_hand", "landmark_index": 0, "x": 0.7, "y": 0.3, "z": 0.0})
            rows.append({"frame": frame, "type": "right_hand", "landmark_index": 9, "x": 0.7, "y": 0.2, "z": 0.0})
            rows.append({"frame": frame, "type": "right_hand", "landmark_index": 8, "x": float("nan"), "y": 0.1, "z": 0.0})

        seq = project_landmark_rows_to_30x144(rows, num_frames=30)
        self.assertEqual(seq.shape, (30, 144))
        self.assertEqual(seq.dtype, np.float32)
        self.assertFalse(np.isnan(seq).any())
        # Shoulder width = 0.2 -> pose indices populated in 126..144
        self.assertGreater(np.abs(seq[:, 126:144]).sum(), 0.5)

    def test_signer_disjoint_split_and_tflite_benchmark(self):
        signers = np.array(["s1", "s1", "s2", "s2", "s3", "s3", "s4", "s4", "s5", "s5"])
        train_idx, val_idx = benchmark_tflite.signer_disjoint_split(
            signers, val_ratio=0.2, seed=7
        )
        self.assertEqual(len(train_idx) + len(val_idx), len(signers))
        self.assertTrue(set(signers[train_idx]).isdisjoint(set(signers[val_idx])))

        model_path = ROOT.parent / "isyara_app" / "assets" / "packs" / "bisindo" / "model.tflite"
        x_eval = np.zeros((4, 30, 144), dtype=np.float32)
        y_eval = np.zeros((4,), dtype=np.int32)
        metrics = benchmark_tflite.evaluate_tflite_model(
            model_path, x_eval, y_eval, num_runs_warmup=1
        )
        self.assertEqual(metrics["num_samples"], 4)
        self.assertIn("accuracy", metrics)
        self.assertGreaterEqual(metrics["p50_ms"], 0.0)
        self.assertGreaterEqual(metrics["p95_ms"], metrics["p50_ms"])


if __name__ == "__main__":
    unittest.main()
