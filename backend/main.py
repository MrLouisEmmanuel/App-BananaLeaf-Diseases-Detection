import os
import io
import datetime
import uuid

import cv2
import numpy as np
from fastapi import FastAPI, File, UploadFile
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
import uvicorn

import tensorflow as tf
from dotenv import load_dotenv
import google.generativeai as genai
from PIL import Image

# 1. Setup Environment & API Key
load_dotenv()
GEMINI_API_KEY = os.getenv("GEMINI_API_KEY")

if GEMINI_API_KEY:
    genai.configure(api_key=GEMINI_API_KEY)
else:
    print("WARNING: GEMINI_API_KEY not found in environment!")

# 2. Initialize FastAPI app
app = FastAPI(title="Banana Leaf Disease Detection API")

# Serve static files for images
STATIC_DIR = "static"
os.makedirs(STATIC_DIR, exist_ok=True)
app.mount("/static", StaticFiles(directory=STATIC_DIR), name="static")

# 3. Load the Deep Learning Model
# We go one level up since the model is in the root directory
MODEL_PATH = "../unet-segmentation-model.h5"

class CastLayer(tf.keras.layers.Layer):
    def __init__(self, **kwargs):
        kwargs.pop('dtype', None)
        super(CastLayer, self).__init__(**kwargs)

    def call(self, inputs):
        return tf.cast(inputs, tf.float32)

try:
    unet_model = tf.keras.models.load_model(
        MODEL_PATH, 
        custom_objects={'Cast': CastLayer},
        compile=False,
        safe_mode=False
    )
    print("Model U-Net successfully loaded.")
except Exception as e:
    unet_model = None
    print(f"Failed to load model from {MODEL_PATH}. Error: {e}")

@app.post("/api/v1/detect")
async def detect_disease(file: UploadFile = File(...)):
    try:
        contents = await file.read()
        
        # Convert to numpy array and read with OpenCV
        nparr = np.frombuffer(contents, np.uint8)
        img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        
        if img is None:
            return JSONResponse(status_code=400, content={"status": "error", "message": "Invalid image format"})
            
        # Keep original image for output and Gemini
        orig_img = img.copy()
        
        # Setup output filenames
        file_id = str(uuid.uuid4())[:8]
        orig_filename = f"orig_{file_id}.jpg"
        heatmap_filename = f"heatmap_{file_id}.jpg"
        
        orig_filepath = os.path.join(STATIC_DIR, orig_filename)
        heatmap_filepath = os.path.join(STATIC_DIR, heatmap_filename)
        
        # Save original image
        cv2.imwrite(orig_filepath, orig_img)
        
        # --- U-NET INFERENCE ---
        confidence_score = 0.0
        if unet_model is not None:
            # Resize image to U-Net input size, typically 224x224
            input_size = (224, 224)
            resized_img = cv2.resize(img, input_size)
            
            # Normalize to 0-1
            normalized_img = resized_img / 255.0
            
            # Expand dimensions to match model expected input (1, 256, 256, 3)
            input_tensor = np.expand_dims(normalized_img, axis=0)
            
            # Predict
            pred_mask = unet_model.predict(input_tensor)[0]

            # Squeeze mask to 2D: handle shapes (H,W,1), (H,W,N), or (H,W)
            if pred_mask.ndim == 3:
                if pred_mask.shape[-1] == 1:
                    pred_mask_2d = pred_mask[:, :, 0]
                else:
                    pred_mask_2d = np.max(pred_mask, axis=-1)
            else:
                pred_mask_2d = pred_mask

            # Ensure float32 dtype required by OpenCV
            pred_mask_2d = pred_mask_2d.astype(np.float32)

            # Calculate confidence score (mean of activated pixels)
            active_pixels = pred_mask_2d[pred_mask_2d > 0.5]
            if len(active_pixels) > 0:
                confidence_score = float(np.mean(active_pixels)) * 100

            # Create Heatmap - Resize 2D mask back to original image size
            mask_resized = cv2.resize(pred_mask_2d, (img.shape[1], img.shape[0]))

            # Create a red overlay
            heatmap = np.zeros_like(img, dtype=np.uint8)
            heatmap[:, :, 2] = 255  # Red channel

            # Create alpha mask (max 50% opacity), expand to 3 channels for blending
            alpha = (mask_resized * 0.5)[:, :, np.newaxis]

            # Blend image and heatmap
            heatmap_overlay = (alpha * heatmap + (1 - alpha) * img).astype(np.uint8)
            cv2.imwrite(heatmap_filepath, heatmap_overlay)
        else:
            # Fallback if model not loaded: just use original image
            cv2.imwrite(heatmap_filepath, orig_img)
            
        # --- GEMINI INFERENCE ---
        disease_name = "Penyakit Terdeteksi"
        description = "Analisis AI tidak tersedia."
        solutions = ["Lakukan perawatan standar", "Konsultasikan dengan pakar pertanian"]
        
        if GEMINI_API_KEY:
            try:
                # Use PIL image for Gemini
                pil_img = Image.open(io.BytesIO(contents))
                
                model = genai.GenerativeModel("gemini-1.5-flash")
                prompt = """
                Kamu adalah pakar patologi tanaman (khususnya tanaman pisang).
                Perhatikan gambar daun pisang ini.
                Tugasmu:
                1. Identifikasi apakah daun ini sehat atau berpenyakit. Jika berpenyakit, apa nama penyakitnya? (misal: Sigatoka Hitam, Layu Fusarium, Moko, dll).
                2. Berikan deskripsi medis singkat tentang penyakit ini.
                3. Berikan 3-5 solusi praktis atau langkah pencegahan.
                
                Balas dalam format JSON yang valid seperti berikut, TANPA markdown block (hanya raw JSON):
                {
                    "disease_name": "Nama Penyakit (atau 'Sehat')",
                    "description": "Deskripsi singkat...",
                    "solutions": ["Solusi 1", "Solusi 2", "Solusi 3"]
                }
                """
                response = model.generate_content([prompt, pil_img])
                
                import json
                response_text = response.text.replace("```json", "").replace("```", "").strip()
                gemini_data = json.loads(response_text)
                
                disease_name = gemini_data.get("disease_name", disease_name)
                description = gemini_data.get("description", description)
                solutions = gemini_data.get("solutions", solutions)
                
            except Exception as e:
                print(f"Gemini API Error: {e}")

        # Base URL untuk Android Emulator. Sesuaikan dengan IP Local LAN jika tes di HP sungguhan.
        base_url = "http://10.0.2.2:8000"
        
        response_data = {
            "status": "success",
            "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "detection_results": {
                "disease_name": disease_name,
                "confidence_score": round(confidence_score, 2),
                "original_image_url": f"{base_url}/{STATIC_DIR}/{orig_filename}",
                "heatmap_image_url": f"{base_url}/{STATIC_DIR}/{heatmap_filename}"
            },
            "ai_explanation": {
                "description": description,
                "solutions": solutions
            }
        }
        
        return JSONResponse(content=response_data)
        
    except Exception as e:
        import traceback
        traceback.print_exc()
        return JSONResponse(status_code=500, content={"status": "error", "message": str(e)})

if __name__ == "__main__":
    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=True)
