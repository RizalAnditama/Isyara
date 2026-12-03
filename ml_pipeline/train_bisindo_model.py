"""Train lightweight Bi-GRU BISINDO sequence classifier and export pure-builtin TFLite.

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


def build_model(num_classes: int) -> tf.keras.Model:
    inputs = tf.keras.Input(batch_shape=(1, 30, 144), name="landmarks_seq")
    x = tf.keras.layers.Bidirectional(
        tf.keras.layers.GRU(48, return_sequences=True, unroll=True)
    )(inputs)
    x = tf.keras.layers.Dropout(0.25)(x)
    x = tf.keras.layers.GRU(32, unroll=True)(x)
    x = tf.keras.layers.Dense(64, activation="relu")(x)
    outputs = tf.keras.layers.Dense(num_classes, activation="softmax", name="probs")(x)
    return tf.keras.Model(inputs=inputs, outputs=outputs)


def main() -> int:
    x = np.load(DATA_DIR / "X_bisindo.npy")
    y = np.load(DATA_DIR / "y_bisindo.npy")

    split = int(len(x) * 0.85)
    x_train, x_val = x[:split], x[split:]
    y_train, y_val = y[:split], y[split:]

    # Train with batch_size=1 or train with dynamic batch then copy weights to batch=1 export model
    train_inputs = tf.keras.Input(shape=(30, 144), name="landmarks_seq")
    tx = tf.keras.layers.Bidirectional(
        tf.keras.layers.GRU(48, return_sequences=True, unroll=True)
    )(train_inputs)
    tx = tf.keras.layers.Dropout(0.25)(tx)
    tx = tf.keras.layers.GRU(32, unroll=True)(tx)
    tx = tf.keras.layers.Dense(64, activation="relu")(tx)
    train_outputs = tf.keras.layers.Dense(len(BISINDO_CLASSES), activation="softmax")(tx)
    train_model = tf.keras.Model(inputs=train_inputs, outputs=train_outputs)

    train_model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=2.5e-3),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )

    train_model.fit(
        x_train,
        y_train,
        validation_data=(x_val, y_val),
        epochs=28,
        batch_size=32,
        verbose=2,
    )

    val_loss, val_acc = train_model.evaluate(x_val, y_val, verbose=0)
    print(f"[TRAIN] Validation accuracy: {val_acc * 100:.2f}% (loss={val_loss:.4f})")

    # Transfer weights to fixed batch_size=1 unrolled model for pure TFLite builtin ops
    export_model = build_model(len(BISINDO_CLASSES))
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
    total = min(50, len(x_val))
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
