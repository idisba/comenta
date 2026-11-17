#!/bin/bash
# Convert Reveal.js HTML to PDF using Chrome/Firefox

HTML_FILE="comenta-presentation.html"
PDF_FILE="comenta-presentation.pdf"

echo "📄 Converting HTML to PDF..."

# Try with Chrome/Chromium
if command -v google-chrome &> /dev/null; then
    google-chrome --headless --disable-gpu --print-to-pdf="$PDF_FILE" "$HTML_FILE?print-pdf"
    echo "✅ PDF created with Chrome: $PDF_FILE"
elif command -v chromium &> /dev/null; then
    chromium --headless --disable-gpu --print-to-pdf="$PDF_FILE" "$HTML_FILE?print-pdf"
    echo "✅ PDF created with Chromium: $PDF_FILE"
elif command -v firefox &> /dev/null; then
    echo "⚠️  Firefox detectat - cal fer manualment:"
    echo "1. Obre: file://$(pwd)/$HTML_FILE?print-pdf"
    echo "2. Ctrl+P"
    echo "3. Desa com a PDF"
    firefox "$(pwd)/$HTML_FILE?print-pdf" &
else
    echo "❌ No s'ha trobat Chrome ni Firefox"
    echo ""
    echo "Opció 1: Instal·la Chrome:"
    echo "  wget https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
    echo "  sudo dpkg -i google-chrome-stable_current_amd64.deb"
    echo ""
    echo "Opció 2: Manual amb navegador:"
    echo "  Obre: file://$(pwd)/$HTML_FILE?print-pdf"
    echo "  Imprimeix a PDF (Ctrl+P)"
fi
