"""Train Multi-Scale Conv1D + Residual Bi-GRU classifiers per Sign System (BISINDO, ASL, BIM).

Architecture & License Compliance:
- Uniform [1, 30, 144] pure TFLITE_BUILTINS contract matching IsyaraVisionBridge.kt.
- Optional shared spatiotemporal encoder pre-training on CC BY 4.0 `asl-signs` Parquet corpus.
- Exports per-Sign System packs to `isyara_app/assets/packs/<signSystemId>/model.tflite` & `labels.txt`,
  while keeping `isyara_app/assets/models/bisindo_model.tflite` & `labels.txt` synced.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import numpy as np
import tensorflow as tf

from prepare_sign_system import CONCEPT_IDS, SIGN_SYSTEM_GLOSSES, build_sign_system_dataset

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = Path(__file__).resolve().parent / "data"
PACKS_ROOT = ROOT / "isyara_app" / "assets" / "packs"
LEGACY_MODELS_OUT = ROOT / "isyara_app" / "assets" / "models"


def build_encoder(inputs: tf.keras.Input) -> tf.Tensor:
    c3 = tf.keras.layers.Conv1D(48, kernel_size=3, padding="same", activation="relu", name="conv_k3")(inputs)
    c5 = tf.keras.layers.Conv1D(48, kernel_size=5, padding="same", activation="relu", name="conv_k5")(inputs)
    merged = tf.keras.layers.Concatenate(name="concat_ms")([c3, c5])
    normed = tf.keras.layers.LayerNormalization(name="ln_ms")(merged)

    seq_gru = tf.keras.layers.Bidirectional(
        tf.keras.layers.GRU(64, return_sequences=True, unroll=True),
        name="bi_gru",
    )(normed)
    proj = tf.keras.layers.Dense(128, name="res_proj")(normed)
    res = tf.keras.layers.Add(name="res_add")([seq_gru, proj])
    res = tf.keras.layers.Dropout(0.28, name="drop_seq")(res)

    tail = tf.keras.layers.GRU(48, unroll=True, name="tail_gru")(res)
    head = tf.keras.layers.Dense(96, activation="relu", name="head_dense")(tail)
    return tf.keras.layers.Dropout(0.20, name="drop_head")(head)


def build_classifier(inputs: tf.keras.Input, num_classes: int) -> tf.keras.Model:
    feats = build_encoder(inputs)
    outputs = tf.keras.layers.Dense(num_classes, activation="softmax", name="probs")(feats)
    return tf.keras.Model(inputs=inputs, outputs=outputs)


def maybe_pretrain_backbone(backbone_weights_path: Path) -> Path | None:
    ccby4_x = DATA_DIR / "asl_signs_ccby4" / "X_asl_signs_backbone.npy"
    ccby4_y = DATA_DIR / "asl_signs_ccby4" / "y_asl_signs_backbone.npy"
    if not (ccby4_x.exists() and ccby4_y.exists()):
        return None

    x = np.load(ccby4_x)
    y = np.load(ccby4_y)
    num_classes = int(y.max()) + 1
    inputs = tf.keras.Input(shape=(30, 144), name="landmarks_seq")
    model = build_classifier(inputs, num_classes)
    model.compile(
        optimizer=tf.keras.optimizers.Adam(1.5e-3),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )
    model.fit(x, y, epochs=12, batch_size=64, validation_split=0.1, verbose=2)
    backbone_weights_path.parent.mkdir(parents=True, exist_ok=True)
    model.save_weights(backbone_weights_path)
    print(f"[BACKBONE] Saved CC BY 4.0 pre-trained weights -> {backbone_weights_path}")
    return backbone_weights_path


def train_and_export_system(
    sign_system_id: str,
    backbone_weights: Path | None = None,
    epochs: int = 24,
) -> None:
    x_path = DATA_DIR / f"X_{sign_system_id}.npy"
    y_path = DATA_DIR / f"y_{sign_system_id}.npy"
    if not (x_path.exists() and y_path.exists()):
        build_sign_system_dataset(sign_system_id, DATA_DIR)

    x = np.load(x_path)
    y = np.load(y_path)
    split = int(len(x) * 0.85)
    x_train, x_val = x[:split], x[split:]
    y_train, y_val = y[:split], y[split:]

    glosses = SIGN_SYSTEM_GLOSSES[sign_system_id]
    num_classes = len(CONCEPT_IDS)

    train_inputs = tf.keras.Input(shape=(30, 144), name="landmarks_seq")
    train_model = build_classifier(train_inputs, num_classes)

    if backbone_weights is not None and backbone_weights.exists():
        train_model.load_weights(backbone_weights, skip_mismatch=True)
        print(f"[{sign_system_id}] Loaded shared CC BY 4.0 backbone weights (by_name/skip_mismatch).")

    train_model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=2.0e-3),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )
    early_stop = tf.keras.callbacks.EarlyStopping(
        monitor="val_accuracy",
        patience=5,
        restore_best_weights=True,
    )
    train_model.fit(
        x_train,
        y_train,
        validation_data=(x_val, y_val),
        epochs=epochs,
        batch_size=32,
        callbacks=[early_stop],
        verbose=2,
    )

    val_loss, val_acc = train_model.evaluate(x_val, y_val, verbose=0)
    print(f"[{sign_system_id}] Validation accuracy: {val_acc * 100:.2f}% (loss={val_loss:.4f})")

    export_inputs = tf.keras.Input(batch_shape=(1, 30, 144), name="landmarks_seq")
    export_model = build_classifier(export_inputs, num_classes)
    export_model.set_weights(train_model.get_weights())

    converter = tf.lite.TFLiteConverter.from_keras_model(export_model)
    converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS]
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_bytes = converter.convert()

    pack_dir = PACKS_ROOT / sign_system_id
    pack_dir.mkdir(parents=True, exist_ok=True)
    tflite_path = pack_dir / "model.tflite"
    labels_path = pack_dir / "labels.txt"

    tflite_path.write_bytes(tflite_bytes)
    labels_path.write_text("\n".join(glosses) + "\n", encoding="utf-8")

    if sign_system_id == "bisindo":
        LEGACY_MODELS_OUT.mkdir(parents=True, exist_ok=True)
        (LEGACY_MODELS_OUT / "bisindo_model.tflite").write_bytes(tflite_bytes)
        (LEGACY_MODELS_OUT / "labels.txt").write_text("\n".join(glosses) + "\n", encoding="utf-8")

    interpreter = tf.lite.Interpreter(model_path=str(tflite_path))
    interpreter.allocate_tensors()
    in_det = interpreter.get_input_details()[0]
    out_det = interpreter.get_output_details()[0]

    correct = 0
    total = min(80, len(x_val))
    for i in range(total):
        sample = np.expand_dims(x_val[i], axis=0).astype(np.float32)
        interpreter.set_tensor(in_det["index"], sample)
        interpreter.invoke()
        pred = int(np.argmax(interpreter.get_tensor(out_det["index"])[0]))
        if pred == int(y_val[i]):
            correct += 1

    print(
        f"[TFLITE:{sign_system_id}] Exported {tflite_path} ({len(tflite_bytes):,} bytes) | "
        f"input={in_det['shape'].tolist()} output={out_det['shape'].tolist()} | "
        f"verified {correct}/{total} val samples ({correct/total*100:.1f}%)"
    )


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--sign-system", choices=["bisindo", "asl", "bim", "all"], default="all")
    parser.add_argument("--epochs", type=int, default=20)
    args = parser.parse_args()

    backbone_weights = maybe_pretrain_backbone(DATA_DIR / "asl_backbone.weights.h5")
    systems = ["bisindo", "asl", "bim"] if args.sign_system == "all" else [args.sign_system]
    for sys_id in systems:
        train_and_export_system(sys_id, backbone_weights=backbone_weights, epochs=args.epochs)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
