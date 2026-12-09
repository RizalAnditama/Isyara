"""Train Multi-Scale Conv1D + Residual Bi-GRU BISINDO classifier & export pure TFLite.

Output:
- isyara_app/assets/models/bisindo_model.tflite  (Input: [1, 30, 144], Output: [1, 20])
- isyara_app/assets/models/labels.txt
"""

from __future__ import annotations

from pathlib import Path
import numpy as np
import tensorflow as tf

from prepare_wl_bisindo import BISINDO_CLASSES

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = Path(__file__).resolve().parent / "data"
MODELS_OUT = ROOT / "isyara_app" / "assets" / "models"


def build_architecture(inputs: tf.keras.Input, num_classes: int) -> tf.keras.Model:
    # Multi-scale temporal feature extractors (k=3 fast flicks, k=5 smooth arcs)
    c3 = tf.keras.layers.Conv1D(48, kernel_size=3, padding="same", activation="relu")(inputs)
    c5 = tf.keras.layers.Conv1D(48, kernel_size=5, padding="same", activation="relu")(inputs)
    merged = tf.keras.layers.Concatenate()([c3, c5])
    normed = tf.keras.layers.LayerNormalization()(merged)

    seq_gru = tf.keras.layers.Bidirectional(
        tf.keras.layers.GRU(64, return_sequences=True, unroll=True)
    )(normed)
    proj = tf.keras.layers.Dense(128)(normed)
    res = tf.keras.layers.Add()([seq_gru, proj])
    res = tf.keras.layers.Dropout(0.28)(res)

    tail = tf.keras.layers.GRU(48, unroll=True)(res)
    head = tf.keras.layers.Dense(96, activation="relu")(tail)
    head = tf.keras.layers.Dropout(0.20)(head)
    outputs = tf.keras.layers.Dense(num_classes, activation="softmax", name="probs")(head)
    return tf.keras.Model(inputs=inputs, outputs=outputs)


def main() -> int:
    x = np.load(DATA_DIR / "X_bisindo.npy")
    y = np.load(DATA_DIR / "y_bisindo.npy")

    split = int(len(x) * 0.85)
    x_train, x_val = x[:split], x[split:]
    y_train, y_val = y[:split], y[split:]

    train_inputs = tf.keras.Input(shape=(30, 144), name="landmarks_seq")
    train_model = build_architecture(train_inputs, len(BISINDO_CLASSES))

    train_model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=2.0e-3),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )

    early_stop = tf.keras.callbacks.EarlyStopping(
        monitor="val_accuracy",
        patience=6,
        restore_best_weights=True,
    )

    train_model.fit(
        x_train,
        y_train,
        validation_data=(x_val, y_val),
        epochs=32,
        batch_size=32,
        callbacks=[early_stop],
        verbose=2,
    )

    val_loss, val_acc = train_model.evaluate(x_val, y_val, verbose=0)
    print(f"[TRAIN] Validation accuracy: {val_acc * 100:.2f}% (loss={val_loss:.4f})")

    # Transfer weights to fixed batch_size=1 unrolled model for pure TFLite builtin ops
    export_inputs = tf.keras.Input(batch_shape=(1, 30, 144), name="landmarks_seq")
    export_model = build_architecture(export_inputs, len(BISINDO_CLASSES))
    export_model.set_weights(train_model.get_weights())

    converter = tf.lite.TFLiteConverter.from_keras_model(export_model)
    converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS]
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_bytes = converter.convert()

    MODELS_OUT.mkdir(parents=True, exist_ok=True)
    tflite_path = MODELS_OUT / "bisindo_model.tflite"
    labels_path = MODELS_OUT / "labels.txt"

    tflite_path.write_bytes(tflite_bytes)
    labels_path.write_text("\n".join(BISINDO_CLASSES) + "\n", encoding="utf-8")

    # Verify exported TFLite inference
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
        f"[TFLITE] Exported {tflite_path} ({len(tflite_bytes):,} bytes) | "
        f"input={in_det['shape'].tolist()} output={out_det['shape'].tolist()} | "
        f"verified {correct}/{total} val samples ({correct/total*100:.1f}%)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
