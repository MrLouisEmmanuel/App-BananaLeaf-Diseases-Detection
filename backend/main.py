import os
import sys
import json
import datetime
import uuid
import traceback

# Fix Windows console encoding for emoji/unicode output
if sys.platform == "win32":
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    sys.stderr.reconfigure(encoding='utf-8', errors='replace')

import cv2
import numpy as np
from fastapi import FastAPI, File, UploadFile, Request
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
import uvicorn

# Force TensorFlow to use Keras 2 instead of Keras 3 (required for loading old .h5 models in TF 2.16+)
os.environ["TF_USE_LEGACY_KERAS"] = "1"
import tensorflow as tf
from dotenv import load_dotenv
from google import genai
from PIL import Image
import re

# ============================================================
# 1. SETUP ENVIRONMENT & API KEY
# ============================================================
load_dotenv()
GEMINI_API_KEY = os.environ.get("GEMINI_API_KEY")

if not GEMINI_API_KEY:
    print("❌ GEMINI_API_KEY tidak ditemukan di .env")
else:
    print("✅ Gemini API Key configured successfully.")

# ============================================================
# 2. GEMINI MODEL CONFIGURATION (3-Tier Fallback)
# ============================================================
GEMINI_MODELS = [
    {"name": "gemma-4-31b-it",        "label": "Model Utama"},
    {"name": "gemini-3.5-flash",      "label": "Model Cadangan 1"},
    {"name": "gemini-3.1-flash-lite", "label": "Model Cadangan 2"},
]

# Area coverage threshold: >= 1.0% = diseased, < 1.0% = healthy
AREA_THRESHOLD_PERCENT = 1.0

# ============================================================
# 3. INITIALIZE FASTAPI
# ============================================================
app = FastAPI(title="Banana Leaf Disease Detection API (Final U-Net)")

STATIC_DIR = "static"
os.makedirs(STATIC_DIR, exist_ok=True)
app.mount("/static", StaticFiles(directory=STATIC_DIR), name="static")

# ============================================================
# 4. LOAD U-NET MODEL (TensorFlow)
# ============================================================
MODEL_PATH = "models/unet-segmentation-model.h5"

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
    print("✅ Model U-Net loaded successfully.")
    print(f"   Input shape : {unet_model.input_shape}")
    print(f"   Output shape: {unet_model.output_shape}")
except Exception as e:
    unet_model = None
    print(f"❌ Failed to load U-Net model: {e}")

# ============================================================
# 5. CORE FUNCTIONS
# ============================================================

def run_unet_inference(img_bgr):
    """
    Run U-Net inference on an image.
    Returns the 2D probability mask (0-1) at 224x224.
    """
    input_size = (224, 224)
    resized = cv2.resize(img_bgr, input_size)
    input_tensor = np.expand_dims(resized, axis=0).astype(np.float32)

    pred_mask = unet_model.predict(input_tensor, verbose=0)[0]

    if pred_mask.ndim == 3:
        pred_mask_2d = pred_mask[:, :, 0]
    else:
        pred_mask_2d = pred_mask

    return pred_mask_2d.astype(np.float32)


def calculate_metrics(unet_mask_2d, threshold=0.5):
    """
    Menghitung Area Coverage (%) dan Accuracy (Confidence rata-rata %).
    """
    binary_mask = (unet_mask_2d > threshold)
    total_pixels = binary_mask.size
    infected_pixels = np.sum(binary_mask)
    
    infected_area_percentage = (infected_pixels / total_pixels) * 100.0
    
    # Accuracy diambil dari rata-rata probabilitas pada pixel yang dianggap sakit
    if infected_pixels > 0:
        accuracy = np.mean(unet_mask_2d[binary_mask]) * 100.0
    else:
        accuracy = 0.0
        
    return round(infected_area_percentage, 2), round(accuracy, 2)


def create_heatmap_overlay(original_img, binary_mask):
    """
    Creates a pure red overlay on diseased areas to match U-Net visualization.
    """
    h, w = original_img.shape[:2]
    if binary_mask.shape[:2] != (h, w):
        binary_mask = cv2.resize(binary_mask, (w, h), interpolation=cv2.INTER_NEAREST)

    mask_bool = binary_mask.astype(bool)

    result = original_img.copy()
    
    # Ganti area yang terinfeksi dengan warna MERAH murni (BGR: [0, 0, 255])
    result[mask_bool] = [0, 0, 255]

    return result

# ============================================================
# 6. GEMINI AI FINAL ANALYSIS
# ============================================================

def call_gemini_api(image_path, is_healthy, accuracy, area_coverage):
    """
    Final Analysis menggunakan Gemini API berdasarkan status sakit/sehat.
    """
    if not GEMINI_API_KEY:
        return None, "Tidak tersedia"

    try:
        pil_img = Image.open(image_path)
    except Exception as e:
        print(f"❌ Gagal memuat gambar untuk Gemini: {e}")
        return None, "Gagal memuat gambar"

    if is_healthy:
        prompt = f"""Kamu adalah ahli perawatan tanaman pisang.
Lihat foto daun pisang ini. Sistem AI mendeteksi bahwa daun ini SEHAT (Area infeksi < 1%).

Tugasmu:
1. Konfirmasi bahwa daun terlihat sehat berdasarkan pengamatanmu.
2. Jelaskan secara singkat ciri-ciri daun pisang yang sehat agar petani bisa membandingkan.
3. Berikan 4-5 tips perawatan rutin dan pencegahan penyakit yang praktis untuk menjaga tanaman pisang tetap sehat.

PENTING: Jawab HANYA dalam format JSON mentah berikut (TANPA markdown, TANPA code block):
{{"disease_name": "Sehat", "description": "Penjelasan singkat...", "solutions": ["Tips 1", "Tips 2", "Tips 3"]}}"""
    else:
        prompt = f"""Kamu adalah ahli penyakit tanaman pisang.
Lihat foto deteksi daun pisang ini. Sistem AI telah menyoroti area yang sakit dengan warna merah (Overlay).
(Accuracy / Keyakinan Model: {accuracy}%, Area Infeksi: {area_coverage}%).

Tugasmu:
1. Sebutkan nama penyakitnya (gunakan nama lokal dan ilmiah) berdasarkan pola area merah dan gambar aslinya.
2. Jelaskan penyakit ini dengan bahasa sederhana yang bisa dipahami petani Indonesia. Jelaskan penyebabnya dan akibatnya jika tidak ditangani.
3. Berikan 4-5 langkah penanganan dan pencegahan yang praktis dan bisa langsung dilakukan petani.

PENTING: Jawab HANYA dalam format JSON mentah berikut (TANPA markdown, TANPA code block):
{{"disease_name": "Nama Penyakit", "description": "Penjelasan singkat...", "solutions": ["Langkah 1", "Langkah 2", "Langkah 3"]}}"""

    for model_config in GEMINI_MODELS:
        model_name = model_config["name"]
        model_label = model_config["label"]

        try:
            print(f"🔄 Final Analysis - Mencoba {model_label}: {model_name}...")
            client = genai.Client(api_key=GEMINI_API_KEY)
            response = client.models.generate_content(
                model=model_name,
                contents=[prompt, pil_img]
            )
            response_text = response.text.strip()
            
            start = response_text.find('{')
            end = response_text.rfind('}')
            if start != -1 and end != -1 and end > start:
                json_str = response_text[start:end+1]
            else:
                json_str = response_text
                
            json_str = re.sub(r',\s*([}\]])', r'\1', json_str)
            gemini_data = json.loads(json_str)
            print(f"✅ Berhasil analisis dengan {model_name}")
            return gemini_data, model_name

        except Exception as e:
            print(f"⚠️ {model_name} gagal: {e}")
            continue

    return None, "Semua model gagal"


# ============================================================
# 7. MAIN DETECTION ENDPOINT
# ============================================================
@app.post("/api/v1/detect")
async def detect_disease(request: Request, file: UploadFile = File(...)):
    try:
        contents = await file.read()
        nparr = np.frombuffer(contents, np.uint8)
        img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)

        if img is None:
            return JSONResponse(status_code=400, content={
                "status": "error", "message": "Format gambar tidak valid"
            })

        orig_img = img.copy()
        h, w = orig_img.shape[:2]

        file_id = str(uuid.uuid4())[:8]
        orig_filename = f"orig_{file_id}.jpg"
        heatmap_filename = f"heatmap_{file_id}.jpg"
        orig_filepath = os.path.join(STATIC_DIR, orig_filename)
        heatmap_filepath = os.path.join(STATIC_DIR, heatmap_filename)

        cv2.imwrite(orig_filepath, orig_img)

        # ==============================================
        # FINAL PIPELINE (U-Net Only + Area Metrics)
        # ==============================================
        accuracy = 0.0
        infected_area_percentage = 0.0
        is_healthy = True
        unet_binary = None

        if unet_model is not None:
            print("\n" + "=" * 50)
            print("🧠 STEP 1: U-Net Inference & Metrics Calculation")
            print("=" * 50)
            unet_mask_2d = run_unet_inference(img)
            
            infected_area_percentage, accuracy = calculate_metrics(unet_mask_2d, threshold=0.5)
            print(f"   Area Coverage: {infected_area_percentage:.2f}%")
            print(f"   Accuracy (Confidence): {accuracy:.2f}%")

            # Threshold Decision
            if infected_area_percentage >= AREA_THRESHOLD_PERCENT:
                is_healthy = False
                print(f"   🔴 PENYAKIT TERDETEKSI (Coverage >= {AREA_THRESHOLD_PERCENT}%)")
            else:
                is_healthy = True
                print(f"   🟢 DAUN SEHAT (Coverage < {AREA_THRESHOLD_PERCENT}%)")

            # Resize binary mask back to original resolution
            unet_binary = (cv2.resize(unet_mask_2d, (w, h)) > 0.5).astype(np.uint8)

        # --- Create heatmap overlay ---
        print("\n🎨 STEP 2: Heatmap Overlay Creation")
        if not is_healthy and unet_binary is not None:
            heatmap_overlay = create_heatmap_overlay(orig_img, unet_binary)
            cv2.imwrite(heatmap_filepath, heatmap_overlay)
            gemini_image_target = heatmap_filepath  # Gemini menganalisis Overlay Merah!
            print("   Overlay merah berhasil disimpan.")
        else:
            cv2.imwrite(heatmap_filepath, orig_img)
            gemini_image_target = orig_filepath
            print("   Tidak ada overlay (Daun Sehat).")

        # --- STEP 3: Gemini AI Final Analysis ---
        print(f"\n🤖 STEP 3: Gemini AI Analysis (Target: {gemini_image_target})")
        disease_name = "Sehat" if is_healthy else "Tidak Diketahui"
        description = "Analisis AI tidak tersedia."
        solutions = ["Konsultasikan dengan petugas penyuluh pertanian (PPL) terdekat."]
        gemini_model_used = "Tidak tersedia"

        gemini_data, gemini_model_used = call_gemini_api(
            image_path=gemini_image_target, 
            is_healthy=is_healthy, 
            accuracy=accuracy, 
            area_coverage=infected_area_percentage
        )
        
        if gemini_data:
            disease_name = gemini_data.get("disease_name", disease_name)
            description = gemini_data.get("description", description)
            solutions = gemini_data.get("solutions", solutions)

        base_url = str(request.base_url).rstrip("/")
        response_data = {
            "status": "success",
            "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "detection_results": {
                "is_healthy": is_healthy,
                "disease_name": disease_name,
                "accuracy": accuracy,
                "infected_area_percentage": infected_area_percentage,
                "original_image_url": f"{base_url}/{STATIC_DIR}/{orig_filename}",
                "heatmap_image_url": f"{base_url}/{STATIC_DIR}/{heatmap_filename}"
            },
            "ai_explanation": {
                "description": description,
                "solutions": solutions,
                "model_used": gemini_model_used
            }
        }

        print(f"\n✅ Response: is_healthy={is_healthy}, acc={accuracy}%, area={infected_area_percentage:.2f}%, "
              f"disease={disease_name}, gemini={gemini_model_used}")
        print("=" * 50 + "\n")

        return JSONResponse(content=response_data)

    except Exception as e:
        traceback.print_exc()
        return JSONResponse(status_code=500, content={
            "status": "error", "message": str(e)
        })

if __name__ == "__main__":
    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=True)
