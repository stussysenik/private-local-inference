import cv2
import yt_dlp
import base64
import os
import sys
import json
import tempfile
from PIL import Image
import io

def download_video(url, download_path):
    ydl_opts = {
        'format': 'bestvideo[height<=720]+bestaudio/best[height<=720]',
        'outtmpl': download_path,
        'quiet': True,
        'no_warnings': True,
    }
    with yt_dlp.YoutubeDL(ydl_opts) as ydl:
        ydl.download([url])

def extract_frames(video_path, max_frames=15):
    cap = cv2.VideoCapture(video_path)
    total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    fps = cap.get(cv2.CAP_PROP_FPS)
    
    if total_frames <= 0:
        return []

    # Sample frames uniformly
    interval = max(1, total_frames // max_frames)
    frames = []
    
    for i in range(0, total_frames, interval):
        cap.set(cv2.CAP_PROP_POS_FRAMES, i)
        ret, frame = cap.read()
        if not ret:
            break
        
        # Convert BGR to RGB
        frame_rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
        img = Image.fromarray(frame_rgb)
        
        # Resize to maintain aspect ratio but cap at 512px max dim for speed/context
        img.thumbnail((512, 512))
        
        # Convert to Base64
        buffered = io.BytesIO()
        img.save(buffered, format="JPEG")
        img_str = base64.b64encode(buffered.getvalue()).decode("utf-8")
        frames.append(img_str)
        
        if len(frames) >= max_frames:
            break
            
    cap.release()
    return frames

def main():
    if len(sys.argv) < 2:
        print(json.dumps({"error": "No URL provided"}))
        return

    url = sys.argv[1]
    
    with tempfile.TemporaryDirectory() as tmp_dir:
        video_file = os.path.join(tmp_dir, "video.mp4")
        try:
            download_video(url, video_file)
            # Find the actual file if yt-dlp added an extension
            downloaded_files = [f for f in os.listdir(tmp_dir) if f.startswith("video")]
            if not downloaded_files:
                print(json.dumps({"error": "Download failed"}))
                return
            
            actual_path = os.path.join(tmp_dir, downloaded_files[0])
            frames, duration = extract_frames(actual_path)
            
            print(json.dumps({
                "status": "success",
                "duration_seconds": round(duration, 2),
                "frames_count": len(frames),
                "images": frames
            }))
        except Exception as e:
            print(json.dumps({"error": str(e)}))

if __name__ == "__main__":
    main()
ccess",
                "frames_count": len(frames),
                "images": frames
            }))
        except Exception as e:
            print(json.dumps({"error": str(e)}))

if __name__ == "__main__":
    main()
