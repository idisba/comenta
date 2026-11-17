# Speaker Notes - Comenta Presentation

## Pre-Talk Checklist ✅

### 1 Day Before
- [ ] Test presentation renders correctly
- [ ] Capture all 3 screenshots
- [ ] Practice timing (aim for 13-14 min, leave time for Q&A)
- [ ] Test live demo flow
- [ ] Prepare backup (screenshots if demo fails)
- [ ] Check laptop/projector connection

### Morning of Talk
- [ ] Install fresh Comenta from GitHub
- [ ] Start Ollama service
- [ ] Load sample files (PDF, HTML)
- [ ] Open presentation in browser
- [ ] Test clicker/keyboard shortcuts
- [ ] Charge laptop fully
- [ ] Have water bottle ready

---

## Slide-by-Slide Guide

### Slide 1: Title
**Time: 30 seconds**

*"Good morning/afternoon everyone. My name is Josep, and I'm from the bioinformatics team at IDISBA in Spain. Today I'm excited to share Comenta - a tool we built to solve a real problem we were facing in our daily research work."*

**Transition:** "Let me start by telling you about that problem..."

---

### Slide 2: About Me
**Time: 30 seconds**

*"Quick intro - I work at IDISBA, the health research institute of the Balearic Islands. We do a lot of genomics and clinical research, which means we review tons of scientific documents every day."*

**Key point:** Establish credibility - we built this because we needed it.

**Transition:** "So what was the problem?"

---

### Slide 3: The Problem
**Time: 2 minutes**

*"Every day, research teams like ours review dozens of documents - papers, sequencing reports like MultiQC and FastQC, clinical data reports. And we needed to annotate them, discuss findings with the team, and keep track of insights."*

**Click** - reveals bullet points incrementally

*"But here's the thing - current tools just don't work well for this:"*
- **Generic** - "They're not designed for scientific workflows"
- **No AI** - "Nobody's helping us interpret what we're reading"
- **Poor collaboration** - "Hard to share insights with the team"
- **Format issues** - "They don't understand bioinformatics report formats"

**Personal story:** *"We literally spent hours every week manually reviewing reports, copying insights into emails, and then losing that knowledge when team members moved on."*

**Transition:** "So we looked at what was out there..."

---

### Slide 4: Existing Solutions
**Time: 1 minute**

*"We tried everything. Hypothesis for web annotations - but no AI. Mendeley for PDFs - but no collaboration. Google Docs - but it's not made for scientific documents. Slack for discussions - but then all those annotations are lost in chat history."*

**Point to the callout box:**

*"The gap was clear - nobody was combining scientific document formats with AI interpretation AND team collaboration."*

**Transition:** "So we built it ourselves."

---

### Slide 5: Introducing Comenta
**Time: 1 minute**

**Big reveal!**

*"Introducing Comenta - which stands for Collaborative Mentions and Notes with AI."*

**Wait for text animation**

*"Here's what makes it special:"*

**Left column:** *"Four specialized Shiny applications, AI-powered interpretation, built for team collaboration, automatic linking to biomedical databases, and you can export everything."*

**Right column:** *"Built with R and Shiny of course, using both Gemini and Ollama for AI, Python for PDF handling, SQLite for collaboration, and it has 36 automated tests because we actually use this in production."*

**Transition:** "Let me show you those four applications..."

---

### Slide 6: Four Applications
**Time: 2 minutes**

**Use tabs to click through each one:**

**PDF Tab:** *"First, PDF annotation. You can add sticky notes, the AI interprets what you've selected, and it generates an automatic summary page at the end. All permanent annotations using PyMuPDF."*

**HTML Tab:** *"Second, HTML reports. This is huge for us - we use MultiQC and FastQC constantly. Hover over a table, a toolbar appears, click interpret, and the AI explains what those numbers mean in plain language."*

**Graphics Tab:** *"Third, annotating graphics. Click anywhere on a PNG image, add a comment with coordinate markers. Perfect for marking up experimental plots or figures."*

**Collaborative Tab:** *"And fourth, collaborative mode. Multiple users, SQLite database, everyone can see who wrote what, and you can export the full annotation history."*

**Transition:** "Now the secret sauce - the AI integration..."

---

### Slide 7: AI Integration
**Time: 2 minutes**

**Left column - Gemini:**

*"You can use Google's Gemini for powerful cloud-based interpretation."*

**Point to code:**

*"Just pass it some text - like 'mean coverage 45x' from a sequencing report - and it gives you a full interpretation about whether that's good enough for variant calling."*

**Right column - Ollama:**

*"Or use Ollama locally. Same interface, but the data never leaves your server. This is crucial for clinical data or unpublished results."*

**Callout box:**

*"And the key is - users choose. Need power? Use Gemini. Need privacy? Use Ollama. Same interface for both."*

**Transition:** "How does this all fit together?"

---

### Slide 8: Architecture
**Time: 2 minutes**

**Show diagram:**

*"The architecture is clean. User launches one of the run functions - run_pdf, run_colab, etc. That loads the Shiny app from the installed package. The apps use helper functions for AI, PyMuPDF for PDFs, SQLite for collaboration, and automatically link terms to PubMed, NCBI, and UniProt."*

**Show file structure:**

*"As an R package, it's simple - R folder has the helper functions and launch functions, inst folder has the four apps, and tests folder has... well, tests!"*

**Transition:** "Let me show you what it looks like in action..."

---

### Slide 9: Live Demo
**Time: 2 minutes**

**Options:**

**A) Screenshots (safer):**

*"Here's the PDF interface..."* **[click]**
*"Here's the HTML annotation..."* **[click]**
*"And here's collaborative mode..."* **[click]**

**B) Live demo (risky but impressive):**

*"Actually, let me show you this live. One second..."*

**[Switch to browser, show app]**

*"See? Real-time annotation with AI interpretation."*

**Return to slides quickly**

**Transition:** "And using it is dead simple..."

---

### Slide 10: Code Example
**Time: 1 minute**

*"Installation is one line - install from GitHub."*

**Point to code:**

*"Then just library Comenta, run_pdf, and you're annotating."*

**Wait for next reveal:**

*"And here's something cool - it auto-detects biomedical terms. Type BRCA1, it links to NCBI Gene. Type a PMID, it links to PubMed. Type a DOI, clickable link. Automatic."*

**Transition:** "What about the technical quality?"

---

### Slide 11: Technical Highlights
**Time: 1 minute**

**Left column:**

*"Quality is important to us. 36 automated tests that run on every commit. GitHub Actions CI. Comprehensive documentation. Zenodo DOI so you can cite it. MIT license so you can use it however you want."*

**Right column:**

*"And the features that make it unique - it's specialized for science, not a generic tool. Dual AI support - you choose. Auto-linking to databases. And easy to deploy - it's just an R package."*

**Transition:** "Is anyone using this?"

---

### Slide 12: Impact & Adoption
**Time: 1 minute**

**Click through incrementally:**

*"We use it daily at IDISBA for reviewing sequencing results. Cut our review time by about 40%, and we're actually retaining knowledge now."*

*"As of today - 50 GitHub stars, over 100 installations, permanent DOI on Zenodo."*

*"We've submitted to JOSS - the Journal of Open Source Software - currently under peer review."*

*"And it's fully open source with MIT license. Contributions are welcome!"*

**Transition:** "What are people using it for?"

---

### Slide 13: Use Cases (SKIP if short on time)
**Time: 1 minute**

**Click through tabs quickly:**

*"Genomics teams use it for sequencing QC."*
*"Clinical researchers for literature review."*
*"We even have people using it for teaching bioinformatics."*

**Transition:** "Where are we going next?"

---

### Slide 14: Roadmap
**Time: 1 minute**

*"Short term - mobile-responsive interface, export to Word, plugin system for custom AI models, and multi-language support."*

*"Long term - more formats like Excel and Jupyter notebooks, analytics dashboard, LIMS integration, and maybe a cloud-hosted version."*

**Point to callout:**

*"And we want community input - if you have feature requests, open an issue on GitHub!"*

**Transition:** "Let me leave you with the key takeaways..."

---

### Slide 15: Key Takeaways
**Time: 30 seconds**

**Click through incrementally, pause after each:**

*"One - Comenta fills a real gap in scientific annotation tools."*

*"Two - combining AI with collaboration creates powerful workflow enhancements."*

*"Three - it's open source and production-tested."*

*"Four - installation is literally one line of code."*

*"And five - it's flexible. Cloud or local, multiple formats, you choose."*

**Point to callout:**

*"Bottom line - try it today. It's free, it works, and it takes two minutes to install."*

**Transition:** "Thank you!"

---

### Slide 16: Thank You
**Time: 30 seconds**

*"Thank you! Here are all the links - GitHub, DOI, documentation, issue tracker. The code is right there - github.com/idisba/comenta."*

**Show install command:**

*"Install command is on screen. Takes one minute."*

**Open for questions:**

*"Happy to take questions!"*

---

## Potential Questions & Answers

### "Does it work with Word documents?"

*"Not yet, but it's on our roadmap! Right now it's PDF, HTML, and PNG images. Word export is coming in Q1 2027."*

### "What about data privacy with Gemini?"

*"Great question. That's exactly why we support Ollama - if you have sensitive data, use Ollama and nothing leaves your server. You get to choose based on your privacy needs."*

### "How much does it cost?"

*"It's completely free and open source - MIT license. Gemini API has free tier and then costs a few cents per thousand tokens. Ollama is totally free since it runs locally."*

### "Can it handle non-English documents?"

*"The interface is currently in English and Catalan. The AI works with any language that Gemini or your Ollama model supports. Multi-language interface is on our roadmap."*

### "What's the learning curve?"

*"If you know Shiny, zero. If you're just a user - upload document, click, annotate. It's designed to be intuitive. We use it with researchers who aren't programmers."*

### "Can I customize the AI prompts?"

*"Not through the UI yet, but the code is open source - you can fork and modify the helper functions. A plugin system for custom prompts is on our roadmap."*

### "Does it work on Windows/Mac?"

*"Yes! It's an R package, so it works anywhere R works. The only platform-specific thing is PyMuPDF for PDFs, which has installers for all platforms."*

### "How do I cite it?"

*"We have a Zenodo DOI - 10.5281/zenodo.24310215. There's also a CITATION file in the package. Once JOSS accepts our paper, cite that too!"*

---

## Emergency Backup Plans

### If demo fails:
*"Looks like the demo gods aren't with us today! Let me show you some screenshots instead..."*

### If running long (>14 min):
- Skip Use Cases slide (13)
- Shorten Roadmap (14)

### If running short (<12 min):
- Expand on Personal Story (slide 3)
- Add anecdote about a specific use case
- Do live demo instead of screenshots

---

## Post-Talk

### At the Q&A mic:
- Smile, repeat the question for the room
- Keep answers under 1 minute
- If you don't know, say so: *"Great question, I don't know off the top of my head, but open an issue on GitHub and we'll figure it out!"*

### After the talk:
- Share link on Twitter/Mastodon
- Upload slides to SlideShare/Speaker Deck
- Blog post about the talk
- Thank attendees who approach you

---

**Break a leg! 🎤 You've got this! 🚀**
