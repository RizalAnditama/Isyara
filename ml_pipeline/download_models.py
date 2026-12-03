"""Download on-device MediaPipe (.task) and YAMNet (.tflite + class map) models.

Stores assets directly in:
- isyara_app/assets/models/yamnet.tflite
- isyara_app/assets/models/yamnet_class_map.csv
- isyara_app/android/app/src/main/assets/hand_landmarker.task
- isyara_app/android/app/src/main/assets/face_landmarker.task
- isyara_app/android/app/src/main/assets/pose_landmarker_lite.task
"""

from pathlib import Path
import sys
import requests

ROOT = Path(__file__).resolve().parent.parent
FLUTTER_MODELS_DIR = ROOT / "isyara_app" / "assets" / "models"
ANDROID_ASSETS_DIR = ROOT / "isyara_app" / "android" / "app" / "src" / "main" / "assets"

MODELS = [
    (
        "https://storage.googleapis.com/mediapipe-models/audio_classifier/yamnet/float32/1/yamnet.tflite",
        FLUTTER_MODELS_DIR / "yamnet.tflite",
    ),
    (
        "https://raw.githubusercontent.com/tensorflow/models/master/research/audioset/yamnet/yamnet_class_map.csv",
        FLUTTER_MODELS_DIR / "yamnet_class_map.csv",
    ),
    (
        "https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task",
        ANDROID_ASSETS_DIR / "hand_landmarker.task",
    ),
    (
        "https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task",
        ANDROID_ASSETS_DIR / "face_landmarker.task",
    ),
    (
        "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task",
        ANDROID_ASSETS_DIR / "pose_landmarker_lite.task",
    ),
]


def download_file(url: str, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size > 1024:
        print(f"[SKIP] {dest} already exists ({dest.stat().st_size:,} bytes)")
        return
    print(f"[DOWN] {url} -> {dest}")
    with requests.get(url, stream=True, timeout=60) as resp:
        resp.raise_for_status()
        with open(dest, "wb") as f:
            for chunk in resp.iter_content(chunk_size=65536):
                if chunk:
                    f.write(chunk)
    print(f"[DONE] {dest} ({dest.stat().st_size:,} bytes)")


def inspect_yamnet() -> None:
    yamnet_path = FLUTTER_MODELS_DIR / "yamnet.tflite"
    if not yamnet_path.exists():
        return
    try:
        import tensorflow as tf

        interpreter = tf.lite.Interpreter(model_path=str(yamnet_path))
        interpreter.allocate_tensors()
        in_details = interpreter.get_input_details()
        out_details = interpreter.get_output_details()
        print("[YAMNET] Input details:", [(d["name"], d["shape"].tolist(), str(d["dtype"])) for d in in_details])
        print("[YAMNET] Output details:", [(d["name"], d["shape"].tolist(), str(d["dtype"])) for d in out_details])
    except Exception as exc:
        print(f"[WARN] Could not inspect yamnet.tflite: {exc}")


def main() -> int:
    for url, dest in MODELS:
        try:
            download_file(url, dest)
        except Exception as exc:
            print(f"[ERROR] Failed {url}: {exc}", file=sys.stderr)
            return 1
    inspect_yamnet()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
