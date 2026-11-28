"""
Konversi model U-Net segmentasi daun pisang (.h5) ke TFLite FP16 (.tflite)
yang bersih dari layer Lambda dan mixed_float16 untuk inferensi on-device Flutter.

Jalankan dengan Python 3.12 + TensorFlow >= 2.16:
    python scripts/convert_unet_to_tflite.py
"""
import os
import time
import numpy as np
import tensorflow as tf

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
H5_PATH = os.path.join(ROOT_DIR, "backend", "models", "unet-segmentation-model.h5")
TFLITE_OUT = os.path.join(
    ROOT_DIR, "frontend", "assets", "models", "unet_banana_fp16.tflite"
)


class CastLayer(tf.keras.layers.Layer):
    def __init__(self, **kwargs):
        kwargs.pop("dtype", None)
        super().__init__(**kwargs)

    def call(self, inputs):
        return tf.cast(inputs, tf.float32)


def build_clean_unet() -> tf.keras.Model:
    """Bangun arsitektur U-Net float32 bersih dengan Rescaling native TFLite."""
    inputs = tf.keras.layers.Input(
        shape=(224, 224, 3), dtype=tf.float32, name="image_rgb"
    )
    s = tf.keras.layers.Rescaling(1.0 / 255.0, name="rescale")(inputs)

    c1 = tf.keras.layers.Conv2D(32, (3, 3), activation="elu", padding="same")(s)
    c1 = tf.keras.layers.BatchNormalization()(c1)
    c1 = tf.keras.layers.Dropout(0.1)(c1)
    c1 = tf.keras.layers.Conv2D(32, (3, 3), activation="elu", padding="same")(c1)
    c1 = tf.keras.layers.BatchNormalization()(c1)
    p1 = tf.keras.layers.MaxPooling2D((2, 2))(c1)

    c2 = tf.keras.layers.Conv2D(64, (3, 3), activation="elu", padding="same")(p1)
    c2 = tf.keras.layers.BatchNormalization()(c2)
    c2 = tf.keras.layers.Dropout(0.1)(c2)
    c2 = tf.keras.layers.Conv2D(64, (3, 3), activation="elu", padding="same")(c2)
    c2 = tf.keras.layers.BatchNormalization()(c2)
    p2 = tf.keras.layers.MaxPooling2D((2, 2))(c2)

    c3 = tf.keras.layers.Conv2D(128, (3, 3), activation="elu", padding="same")(p2)
    c3 = tf.keras.layers.BatchNormalization()(c3)
    c3 = tf.keras.layers.Dropout(0.2)(c3)
    c3 = tf.keras.layers.Conv2D(128, (3, 3), activation="elu", padding="same")(c3)
    c3 = tf.keras.layers.BatchNormalization()(c3)
    p3 = tf.keras.layers.MaxPooling2D((2, 2))(c3)

    c4 = tf.keras.layers.Conv2D(256, (3, 3), activation="elu", padding="same")(p3)
    c4 = tf.keras.layers.BatchNormalization()(c4)
    c4 = tf.keras.layers.Dropout(0.2)(c4)
    c4 = tf.keras.layers.Conv2D(256, (3, 3), activation="elu", padding="same")(c4)
    c4 = tf.keras.layers.BatchNormalization()(c4)
    p4 = tf.keras.layers.MaxPooling2D((2, 2))(c4)

    c5 = tf.keras.layers.Conv2D(512, (3, 3), activation="elu", padding="same")(p4)
    c5 = tf.keras.layers.BatchNormalization()(c5)
    c5 = tf.keras.layers.Dropout(0.3)(c5)
    c5 = tf.keras.layers.Conv2D(512, (3, 3), activation="elu", padding="same")(c5)
    c5 = tf.keras.layers.BatchNormalization()(c5)

    u6 = tf.keras.layers.Conv2DTranspose(256, (2, 2), strides=(2, 2), padding="same")(c5)
    u6 = tf.keras.layers.concatenate([u6, c4])
    c6 = tf.keras.layers.Conv2D(256, (3, 3), activation="elu", padding="same")(u6)
    c6 = tf.keras.layers.BatchNormalization()(c6)
    c6 = tf.keras.layers.Dropout(0.2)(c6)
    c6 = tf.keras.layers.Conv2D(256, (3, 3), activation="elu", padding="same")(c6)
    c6 = tf.keras.layers.BatchNormalization()(c6)

    u7 = tf.keras.layers.Conv2DTranspose(128, (2, 2), strides=(2, 2), padding="same")(c6)
    u7 = tf.keras.layers.concatenate([u7, c3])
    c7 = tf.keras.layers.Conv2D(128, (3, 3), activation="elu", padding="same")(u7)
    c7 = tf.keras.layers.BatchNormalization()(c7)
    c7 = tf.keras.layers.Dropout(0.2)(c7)
    c7 = tf.keras.layers.Conv2D(128, (3, 3), activation="elu", padding="same")(c7)
    c7 = tf.keras.layers.BatchNormalization()(c7)

    u8 = tf.keras.layers.Conv2DTranspose(64, (2, 2), strides=(2, 2), padding="same")(c7)
    u8 = tf.keras.layers.concatenate([u8, c2])
    c8 = tf.keras.layers.Conv2D(64, (3, 3), activation="elu", padding="same")(u8)
    c8 = tf.keras.layers.BatchNormalization()(c8)
    c8 = tf.keras.layers.Dropout(0.1)(c8)
    c8 = tf.keras.layers.Conv2D(64, (3, 3), activation="elu", padding="same")(c8)
    c8 = tf.keras.layers.BatchNormalization()(c8)

    u9 = tf.keras.layers.Conv2DTranspose(32, (2, 2), strides=(2, 2), padding="same")(c8)
    u9 = tf.keras.layers.concatenate([u9, c1])
    c9 = tf.keras.layers.Conv2D(32, (3, 3), activation="elu", padding="same")(u9)
    c9 = tf.keras.layers.BatchNormalization()(c9)
    c9 = tf.keras.layers.Dropout(0.1)(c9)
    c9 = tf.keras.layers.Conv2D(32, (3, 3), activation="elu", padding="same")(c9)
    c9 = tf.keras.layers.BatchNormalization()(c9)

    outputs = tf.keras.layers.Conv2D(
        1, (1, 1), activation="sigmoid", name="mask_prob"
    )(c9)
    return tf.keras.Model(inputs=inputs, outputs=outputs, name="clean_unet_banana")


def main():
    orig_model = tf.keras.models.load_model(
        H5_PATH, custom_objects={"Cast": CastLayer}, compile=False, safe_mode=False
    )

    tf.keras.mixed_precision.set_global_policy("float32")
    clean_model = build_clean_unet()

    orig_weighted = [l for l in orig_model.layers if len(l.get_weights()) > 0]
    clean_weighted = [l for l in clean_model.layers if len(l.get_weights()) > 0]
    assert len(orig_weighted) == len(clean_weighted)

    for ol, cl in zip(orig_weighted, clean_weighted):
        cl.set_weights([arr.astype(np.float32) for arr in ol.get_weights()])

    converter = tf.lite.TFLiteConverter.from_keras_model(clean_model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.target_spec.supported_types = [tf.float16]
    tflite_bytes = converter.convert()

    os.makedirs(os.path.dirname(TFLITE_OUT), exist_ok=True)
    with open(TFLITE_OUT, "wb") as f:
        f.write(tflite_bytes)

    size_mb = len(tflite_bytes) / (1024 * 1024)
    print(f"TFLite model saved: {TFLITE_OUT} ({size_mb:.2f} MB)")


if __name__ == "__main__":
    main()
