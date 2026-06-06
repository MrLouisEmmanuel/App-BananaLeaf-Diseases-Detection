import tensorflow as tf

class CastLayer(tf.keras.layers.Layer):
    def __init__(self, **kwargs):
        kwargs.pop('dtype', None)
        super(CastLayer, self).__init__(**kwargs)

    def call(self, inputs):
        return tf.cast(inputs, tf.float32)

print("Keras version:", tf.keras.__version__)
print("TF version:", tf.__version__)

try:
    model = tf.keras.models.load_model(
        '../unet-segmentation-model.h5',
        custom_objects={'Cast': CastLayer},
        compile=False,
        safe_mode=False
    )
    print("SUCCESS: Model loaded!")
except Exception as e:
    print("FAILED to load model:", str(e))
