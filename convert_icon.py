#!/usr/bin/env python3
"""
Convert SVG to PNG for Flutter app icon
Requires: pip install cairosvg pillow
"""

import os
import cairosvg
from PIL import Image
import io

def convert_svg_to_png(svg_path, png_path, size=(512, 512)):
    """Convert SVG to PNG with specified size"""
    try:
        # Convert SVG to PNG bytes
        png_bytes = cairosvg.svg2png(url=svg_path, output_width=size[0], output_height=size[1])
        
        # Open with PIL to ensure proper format
        img = Image.open(io.BytesIO(png_bytes))
        
        # Convert to RGBA if needed
        if img.mode != 'RGBA':
            img = img.convert('RGBA')
        
        # Save as PNG
        img.save(png_path, 'PNG')
        print(f"✅ Converted {svg_path} to {png_path} ({size[0]}x{size[1]})")
        return True
        
    except Exception as e:
        print(f"❌ Error converting {svg_path}: {e}")
        return False

def main():
    """Main conversion function"""
    svg_path = "assets/images/app_icon.svg"
    png_path = "assets/images/app_icon.png"
    
    if not os.path.exists(svg_path):
        print(f"❌ SVG file not found: {svg_path}")
        return
    
    # Create assets/images directory if it doesn't exist
    os.makedirs(os.path.dirname(png_path), exist_ok=True)
    
    # Convert to different sizes for different platforms
    sizes = [
        (512, 512),  # High resolution
        (256, 256),  # Medium resolution
        (128, 128),  # Low resolution
        (64, 64),    # Very low resolution
    ]
    
    success_count = 0
    for size in sizes:
        if convert_svg_to_png(svg_path, png_path, size):
            success_count += 1
    
    if success_count > 0:
        print(f"\n🎉 Successfully converted {success_count} icon(s)")
        print(f"📱 Icon saved as: {png_path}")
        print("\n📋 Next steps:")
        print("1. Run: flutter pub get")
        print("2. Run: flutter pub run flutter_launcher_icons:main")
        print("3. Rebuild your app")
    else:
        print("\n❌ No icons were converted successfully")

if __name__ == "__main__":
    main()

