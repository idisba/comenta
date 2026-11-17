# Quick Start - Generate Presentation

## 1️⃣ Install Quarto

**Linux:**
```bash
wget https://github.com/quarto-dev/quarto-cli/releases/download/v1.4.549/quarto-1.4.549-linux-amd64.deb
sudo dpkg -i quarto-1.4.549-linux-amd64.deb
```

**Mac:**
```bash
brew install quarto
```

**Windows:**
Download from: https://quarto.org/docs/get-started/

## 2️⃣ Generate Slides

```bash
cd /opt/shiny-server/samples/sample-apps/Comenta/presentation
quarto render comenta-presentation.qmd
```

## 3️⃣ Open in Browser

```bash
firefox comenta-presentation.html
# or
google-chrome comenta-presentation.html
```

Press `F` for fullscreen!

## 4️⃣ (Optional) Capture Screenshots

Before presenting, capture 3 screenshots:

1. Run `library(Comenta); run_pdf()`
2. Screenshot → save as `demo-screenshot-pdf.png`
3. Repeat for HTML and collaborative apps

## 5️⃣ Practice!

Aim for 13-14 minutes. Use keyboard shortcuts:
- `→` Next slide
- `←` Previous slide
- `S` Speaker view
- `O` Overview
- `F` Fullscreen

---

**Ready to present! 🎤**

See `SPEAKER_NOTES.md` for detailed guidance.
