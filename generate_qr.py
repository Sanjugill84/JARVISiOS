#!/usr/bin/env python3
"""
Generate QR code for TestFlight install link.
Run after successful TestFlight upload.
"""

import qrcode
import sys


def generate_testflight_qr(testflight_url: str, output_path: str = "testflight_qr.png"):
    """Generate QR code for TestFlight install link."""

    qr = qrcode.QRCode(
        version=1,
        error_correction=qrcode.constants.ERROR_CORRECT_H,
        box_size=10,
        border=4,
    )
    qr.add_data(testflight_url)
    qr.make(fit=True)

    img = qr.make_image(fill_color="black", back_color="white")
    img.save(output_path)

    print(f"✅ QR code saved to {output_path}")
    print(f"📱 Scan with iPhone camera to open TestFlight")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python3 generate_qr.py <testflight_url> [output_path]")
        print(
            "Example: python3 generate_qr.py https://testflight.apple.com/join/abc123"
        )
        sys.exit(1)

    url = sys.argv[1]
    output = sys.argv[2] if len(sys.argv) > 2 else "testflight_qr.png"

    generate_testflight_qr(url, output)
