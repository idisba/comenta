# Comenta - Conference Presentation

**15-minute presentation for R conferences**

## 📋 Contents

- `comenta-presentation.qmd` - Main presentation (Quarto/Reveal.js)
- `custom.scss` - Custom styling
- `README.md` - This file

## 🚀 How to Generate the Presentation

### Prerequisites

```r
install.packages("quarto")
```

Or install Quarto CLI from: https://quarto.org/docs/get-started/

### Generate HTML Slides

```bash
cd /opt/shiny-server/samples/sample-apps/Comenta/presentation
quarto render comenta-presentation.qmd
```

This creates `comenta-presentation.html` - open it in any browser!

### Generate PDF (for sharing)

```bash
quarto render comenta-presentation.qmd --to pdf
```

Requires Chrome/Chromium installed.

## 🎤 Presenting

### Option 1: Browser (Recommended)

```bash
# Open the HTML file
firefox comenta-presentation.html

# Or serve with live reload
quarto preview comenta-presentation.qmd
```

### Option 2: Full-screen presentation mode

Press `F` in the browser to enter full-screen mode.

## ⌨️ Keyboard Shortcuts

| Key | Action |
|-----|--------|
| `→` / `Space` | Next slide |
| `←` | Previous slide |
| `F` | Full screen |
| `S` | Speaker notes |
| `O` | Overview mode |
| `B` | Pause (blank screen) |
| `?` | Help |

## 📸 Screenshots Needed

Before presenting, capture 3 screenshots and save to this directory:

1. **demo-screenshot-pdf.png** - PDF annotation interface
   - Open run_pdf()
   - Upload a sample PDF
   - Add some annotations
   - Screenshot the interface

2. **demo-screenshot-html.png** - HTML report annotation
   - Open run_public()
   - Upload MultiQC or similar
   - Show the toolbar on a table
   - Screenshot

3. **demo-screenshot-colab.png** - Collaborative mode
   - Open run_colab()
   - Show the annotation list
   - Screenshot

### Quick Screenshot Script

```r
# Install webshot if needed
install.packages("webshot2")

library(shiny)
library(Comenta)

# Take screenshots programmatically
# (Run each app, wait 5 seconds, screenshot)

app <- run_pdf(launch.browser = FALSE, port = 3838)
Sys.sleep(5)
webshot2::webshot(
  "http://localhost:3838",
  "demo-screenshot-pdf.png",
  delay = 2
)
```

## 🎬 Live Demo Plan (7 minutes)

If doing live demo during presentation:

### Setup (before talk)
1. Have Comenta installed and tested
2. Prepare sample files:
   - A scientific PDF
   - A MultiQC HTML report
3. Have Ollama running with qwen2.5:7b
4. Open apps in background tabs (ready to switch)

### Demo Flow
1. **Install & launch** (2 min)
   ```r
   devtools::install_github("idisba/comenta")
   library(Comenta)
   run_pdf()
   ```

2. **PDF annotation** (3 min)
   - Upload sample PDF
   - Select text from results table
   - Click "📊 Analyze"
   - Show AI interpretation
   - Generate annotated PDF

3. **Show Ollama** (2 min)
   - Switch to Ollama model
   - Same text, local interpretation
   - Emphasize privacy

**Backup**: If live demo fails, switch to screenshots!

## 📝 Speaker Notes

### Timing Guide (15 minutes total)

| Slides | Time | Topic |
|--------|------|-------|
| 1-2 | 1 min | Title + About |
| 3-4 | 2 min | Problem + Existing solutions |
| 5 | 1 min | Introducing Comenta |
| 6-7 | 3 min | Four apps + AI integration |
| 8 | 2 min | Architecture |
| 9 | 2 min | Demo screenshots |
| 10 | 1 min | Code example |
| 11 | 1 min | Technical highlights |
| 12 | 1 min | Impact & adoption |
| 13 | 1 min | Roadmap |
| 14 | 30 sec | Key takeaways |
| 15 | 30 sec | Thank you + questions |

**Total: ~15 minutes** (includes buffer for questions)

## 🎨 Customization

### Change Colors

Edit `custom.scss`:

```scss
$link-color: #YOUR_COLOR;  // Links
$code-color: #YOUR_COLOR;  // Code blocks
```

### Add Your Photo

Replace line in `.qmd`:

```yaml
author:
  - name: Josep Muncunill Farreny
    affiliation: IDISBA
    photo: your-photo.jpg  # Add this
```

### Change Logo

Replace:
```yaml
logo: ../inst/www/comenta_logo.png
```

## 📤 Exporting for Conference

### HTML (self-contained)

```bash
quarto render comenta-presentation.qmd --to revealjs --embed-resources
```

This creates a single HTML file with everything embedded - easy to share!

### PowerPoint (if required)

```bash
quarto render comenta-presentation.qmd --to pptx
```

## 🐛 Troubleshooting

### "Quarto not found"

Install from: https://quarto.org/docs/get-started/

### Images not loading

Check paths are correct:
- Logo: `../inst/www/comenta_logo.png`
- Screenshots: `./demo-screenshot-*.png`

### Fonts look weird

The presentation uses web fonts. Present with internet connection
or download fonts locally.

## 📞 Questions?

Contact: bioinformatica@idisba.es

---

**Good luck with your presentation! 🎤✨**
