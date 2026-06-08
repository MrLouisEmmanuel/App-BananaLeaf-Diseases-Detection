import os
import io
import json
import datetime
import uuid
import traceback

import cv2
import numpy as np
from fastapi import FastAPI, File, UploadFile, Request
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
import uvicorn

import tensorflow as tf
from dotenv import load_dotenv
import google.generativeai as genai
from PIL import Image

# ============================================================
# 1. SETUP ENVIRONMENT & API KEY
# ============================================================
load_dotenv()
GEMINI_API_KEY = os.getenv("GEMINI_API_KEY")

if GEMINI_API_KEY:
    genai.configure(api_key=GEMINI_API_KEY)
    print("✅ Gemini API Key configured successfully.")
else:
    print("⚠️  WARNING: GEMINI_API_KEY not found in .env file!")

# ============================================================
# 2. GEMINI MODEL CONFIGURATION (3-Tier Fallback)
# ============================================================
GEMINI_MODELS = [
    {"name": "gemini-3.5-flash",      "label": "Model Utama"},
    {"name": "gemini-flash-latest",   "label": "Model Cadangan 1"},
    {"name": "gemini-3.1-flash-lite", "label": "Model Cadangan 2"},
]

# ============================================================
# 3. INITIALIZE FASTAPI
# ============================================================
app = FastAPI(title="Banana Leaf Disease Detection API")

STATIC_DIR = "static"
os.makedirs(STATIC_DIR, exist_ok=True)
app.mount("/static", StaticFiles(directory=STATIC_DIR), name="static")

# ============================================================
# 4. LOAD U-NET MODEL
# ============================================================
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
    print("✅ Model U-Net successfully loaded.")
    print(f"   Input shape : {unet_model.input_shape}")
    print(f"   Output shape: {unet_model.output_shape}")
except Exception as e:
    unet_model = None
    print(f"❌ Failed to load model: {e}")



# ============================================================
# 6. HEATMAP OVERLAY (Magenta Style - matching reference)
# ============================================================
def create_heatmap_overlay(original_img, pred_mask_2d, threshold=0.5):
    """
    Creates a segmentation overlay with:
    - Magenta/pink solid overlay on diseased areas
    - Gold/yellow boundary edge between healthy and diseased
    - Healthy areas remain untouched
    """
    h, w = original_img.shape[:2]

    # Resize mask to original image dimensions
    mask_resized = cv2.resize(pred_mask_2d, (w, h), interpolation=cv2.INTER_LINEAR)

    # Create binary mask
    binary_mask = (mask_resized > threshold).astype(np.uint8)

    # --- Magenta overlay on diseased area ---
    magenta_overlay = np.zeros_like(original_img, dtype=np.uint8)
    magenta_overlay[:, :] = [255, 0, 255]  # BGR: Magenta

    # Semi-transparent blend (55% magenta, 45% original) on diseased areas only
    alpha = 0.55
    result = original_img.copy()
    diseased_region = binary_mask.astype(bool)
    result[diseased_region] = cv2.addWeighted(
        original_img[diseased_region], 1 - alpha,
        magenta_overlay[diseased_region], alpha,
        0
    )

    # --- Gold/yellow boundary edge ---
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    dilated = cv2.dilate(binary_mask, kernel, iterations=1)
    eroded = cv2.erode(binary_mask, kernel, iterations=1)
    edge_zone = (dilated - eroded).astype(bool)

    gold_color = np.array([0, 190, 255], dtype=np.uint8)  # BGR: Gold
    result[edge_zone] = cv2.addWeighted(
        result[edge_zone], 0.4,
        np.full_like(result[edge_zone], gold_color), 0.6,
        0
    )

    # --- Draw contour outline ---
    contours, _ = cv2.findContours(binary_mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    cv2.drawContours(result, contours, -1, (0, 165, 255), 2)  # Orange contour

    return result, mask_resized


# ============================================================
# 7. GEMINI AI WITH 3-TIER FALLBACK
# ============================================================
def call_gemini_api(image_bytes, infected_area_percentage):
    """
    Calls Gemini API with 3-tier fallback strategy.
    """
    if not GEMINI_API_KEY:
        print("⚠️  No API key, skipping Gemini analysis.")
        return None, "Tidak tersedia"

    pil_img = Image.open(io.BytesIO(image_bytes))

    prompt = f"""Kamu adalah ahli penyakit tanaman pisang.
Lihat foto daun pisang ini. Sistem AI sudah mendeteksi bahwa {infected_area_percentage:.1f}% area daun terinfeksi penyakit.

Tugasmu:
1. Sebutkan nama penyakitnya (gunakan nama lokal dan ilmiah).
2. Jelaskan penyakit ini dengan bahasa sederhana yang bisa dipahami petani Indonesia. Jelaskan penyebabnya dan apa akibatnya jika tidak ditangani.
3. Berikan 4-5 langkah penanganan dan pencegahan yang praktis dan bisa langsung dilakukan petani.

PENTING: Jawab HANYA dalam format JSON mentah berikut (TANPA markdown, TANPA code block):
{{"disease_name": "Nama Penyakit", "description": "Penjelasan singkat dan mudah dipahami...", "solutions": ["Langkah 1", "Langkah 2", "Langkah 3", "Langkah 4"]}}"""

    for model_config in GEMINI_MODELS:
        model_name = model_config["name"]
        model_label = model_config["label"]

        try:
            print(f"🔄 Mencoba {model_label}: {model_name}...")
            model = genai.GenerativeModel(model_name)
            response = model.generate_content([prompt, pil_img])
            response_text = response.text.strip()

            # Clean markdown formatting
            response_text = response_text.replace("```json", "").replace("```", "").strip()

            gemini_data = json.loads(response_text)
            print(f"✅ Berhasil menggunakan {model_label}: {model_name}")
            return gemini_data, model_name

        except Exception as e:
            error_msg = str(e).lower()
            print(f"❌ {model_label} ({model_name}) gagal: {e}")

            if any(kw in error_msg for kw in ["429", "rate", "quota", "limit", "resource", "exhausted"]):
                print(f"⏳ Kuota habis, beralih ke model berikutnya...")
                continue
            else:
                print(f"⚠️  Error non-kuota, mencoba model berikutnya...")
                continue

    print("❌ Semua model Gemini gagal.")
    return None, "Semua model gagal"


# ============================================================
# 8. MAIN DETECTION ENDPOINT
# ============================================================
@app.post("/api/v1/detect")
async def detect_disease(request: Request, file: UploadFile = File(...)):
    try:
        contents = await file.read()

        # Decode image
        nparr = np.frombuffer(contents, np.uint8)
        img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)

        if img is None:
            return JSONResponse(status_code=400, content={
                "status": "error", "message": "Format gambar tidak valid"
            })

        orig_img = img.copy()

        # Setup filenames
        file_id = str(uuid.uuid4())[:8]
        orig_filename = f"orig_{file_id}.jpg"
        heatmap_filename = f"heatmap_{file_id}.jpg"
        orig_filepath = os.path.join(STATIC_DIR, orig_filename)
        heatmap_filepath = os.path.join(STATIC_DIR, heatmap_filename)

        cv2.imwrite(orig_filepath, orig_img)

        # --- U-NET SEGMENTATION ---
        infected_area_percentage = 0.0
        confidence_score = 0.0
        if unet_model is not None:
            input_size = (224, 224)
            resized_img = cv2.resize(img, input_size)

            # Do NOT normalize to 0-1, model has built-in Lambda layer
            input_tensor = np.expand_dims(resized_img, axis=0).astype(np.float32)

            # Predict
            pred_mask = unet_model.predict(input_tensor, verbose=0)[0]

            # Debug: print mask stats to verify correct behavior
            print(f"📊 Mask stats: shape={pred_mask.shape}, "
                  f"min={pred_mask.min():.4f}, max={pred_mask.max():.4f}, "
                  f"mean={pred_mask.mean():.4f}")

            # Squeeze to 2D (model output is (224, 224, 1) with sigmoid)
            if pred_mask.ndim == 3:
                pred_mask_2d = pred_mask[:, :, 0]
            else:
                pred_mask_2d = pred_mask

            pred_mask_2d = pred_mask_2d.astype(np.float32)

            # Calculate Metrics
            threshold = 0.5
            infected_area_percentage = round(float(np.mean(pred_mask_2d > threshold) * 100), 2)
            
            diseased_pixels = pred_mask_2d[pred_mask_2d > threshold]
            if len(diseased_pixels) > 0:
                confidence_score = round(float(np.mean(diseased_pixels) * 100), 2)
            else:
                confidence_score = 0.0
                
            print(f"📊 Infected Area: {infected_area_percentage}% | Confidence: {confidence_score}%")

            # Create magenta-style heatmap overlay
            heatmap_overlay, _ = create_heatmap_overlay(orig_img, pred_mask_2d)
            cv2.imwrite(heatmap_filepath, heatmap_overlay)
        else:
            cv2.imwrite(heatmap_filepath, orig_img)

        # --- GEMINI AI ANALYSIS (with fallback) ---
        disease_name = "Tidak Diketahui"
        description = "Analisis AI tidak tersedia. Pastikan API Key Gemini sudah dikonfigurasi."
        solutions = ["Konsultasikan dengan petugas penyuluh pertanian (PPL) terdekat."]
        gemini_model_used = "Tidak tersedia"

        gemini_data, gemini_model_used = call_gemini_api(contents, infected_area_percentage)
        if gemini_data:
            disease_name = gemini_data.get("disease_name", disease_name)
            description = gemini_data.get("description", description)
            solutions = gemini_data.get("solutions", solutions)

        # Dynamic Base URL based on the incoming request (Fix for physical devices)
        base_url = str(request.base_url).rstrip("/")

        response_data = {
            "status": "success",
            "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "detection_results": {
                "disease_name": disease_name,
                "infected_area_percentage": infected_area_percentage,
                "confidence_score": confidence_score,
                "original_image_url": f"{base_url}/{STATIC_DIR}/{orig_filename}",
                "heatmap_image_url": f"{base_url}/{STATIC_DIR}/{heatmap_filename}"
            },
            "ai_explanation": {
                "description": description,
                "solutions": solutions,
                "model_used": gemini_model_used
            }
        }

        return JSONResponse(content=response_data)

    except Exception as e:
        traceback.print_exc()
        return JSONResponse(status_code=500, content={
            "status": "error", "message": str(e)
        })


if __name__ == "__main__":
    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=True)
