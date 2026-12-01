---
title: 'Comenta: Collaborative Scientific Document Annotation with AI Support'
tags:
  - R
  - Shiny
  - annotation
  - collaboration
  - artificial intelligence
  - scientific documents
  - bioinformatics
authors:
  - name: Josep Muncunill Farreny
    orcid: 0000-0002-7678-0205
    affiliation: 1
affiliations:
  - name: Plataforma Genòmica i Bioinformatica Institut d'Investigació Sanitària Illes Balears (IDISBA), Palma, Spain
    index: 1
date: 1 December 2026
bibliography: paper.bib
---

# Summary

Scientific research increasingly relies on collaborative review of documents such as analysis reports, manuscripts and figures, yet existing annotation tools rarely integrate AI assistants or handle the formats produced by bioinformatics workflows. `Comenta` is an R package that provides four Shiny applications for annotating PDF documents, annotating HTML reports (including multi-chapter Quarto books), reviewing documents collaboratively and converting figures into editable presentations. The applications integrate language models from several providers (Google Gemini, Anthropic Claude, OpenAI and OpenAI-compatible services such as Groq or Mistral), each used with the researcher's own API key, as well as local models through Ollama, to interpret, summarise, analyse and translate selected content. Users can ask the AI about any selected passage without copying and pasting it, generate figure captions and alternative text, search for a term across all loaded documents or in biomedical databases, and work in Catalan, Spanish or English. Because local models are supported, sensitive documents never need to leave the institution.

# Statement of need

Biomedical research teams routinely review publications, sequencing and quality-control reports (e.g., MultiQC, FastQC), Quarto or R Markdown analysis reports and figures. General-purpose annotation software exists (e.g., Hypothesis, Mendeley), but these tools typically (1) lack specific support for bioinformatics report formats, (2) do not integrate AI-assisted interpretation, (3) cannot run models locally, which matters when documents contain unpublished or clinical data, and (4) offer limited support for collaborative review.

`Comenta` fills this gap. It enables researchers to:

- **Annotate PDFs** with permanent annotations and automatically generated summary pages using PyMuPDF [@pymupdf], with optional OCR for scanned documents.
- **Annotate HTML reports**, including several chapters of a self-contained Quarto book [@quarto] in one session, with links between chapters preserved in the viewer and in the exported files.
- **Ask the AI about any selection**: text selected in the PDF viewer, or any table, figure, paragraph or section of an HTML report, can be interpreted, summarised, analysed, translated or processed with a free-form instruction. The answer can be added as an annotation.
- **Search across all loaded documents**, ignoring case and accents, and jump to each match.
- **Review collaboratively** through a shared SQLite database with user authentication and attribution.
- **Prepare figures for publication**: PNG images and saved `ggplot2` objects are exported as editable PowerPoint graphics. For `ggplot2` figures, the AI drafts a caption and an alternative text for accessibility, and translates the title, axis and legend labels into another language.
- **Look up terms in biomedical databases**: selected text can be searched in 15 resources, including PubMed, NCBI Gene, UniProt, Ensembl, ClinVar, OMIM and ClinicalTrials.gov.

The PDF application also links gene names, UniProt accessions, PubMed identifiers and DOIs in annotations to their databases.

# Implementation

`Comenta` is implemented as an R package using the Shiny [@shiny] framework, with bs4Dash [@bs4dash] for the user interface. The package provides four applications:

1. **PDF annotation** (`run_pdf()`): writes permanent annotations through PyMuPDF via reticulate [@reticulate]. The browser viewer uses PDF.js [@pdfjs] with a selectable text layer, so selected passages can be sent directly to the AI. Several PDFs can be loaded and annotated in one session. Each annotation is placed by locating its text in the PDF with a tolerant match that ignores punctuation, end-of-line hyphenation, ligatures, case and accents.
2. **HTML annotation** (`run_public()`): JavaScript-based annotation of HTML reports, with AI actions on tables, figures, paragraphs and sections. Several documents can be loaded at once and exported as annotated HTML files. Nothing is stored on the server.
3. **Collaborative mode** (`run_colab()`): multi-user annotation with an SQLite database [@rsqlite] and authentication through shinymanager [@shinymanager].
4. **Figures to PowerPoint** (`run_grafics()`): converts PNG images and `ggplot2` objects into editable vector graphics in PowerPoint files using officer [@officer] and rvg [@rvg], with the caption on the slide and the caption and alternative text in the slide notes. For captions and label translation, the AI receives a textual description of the `ggplot2` object (labels, layers, mapped variables with their ranges or categories, and facets), so no vision-capable model is required.

All AI features share a single prompt layer. The user writes a free-form instruction or chooses an editable template; the package adds the role, the response language and a word limit. API keys are entered by each user, kept only in the session and passed with each request, so the server never stores them and usage is billed to each user's own account. When Gemini is used, the package tries several free-tier models in turn, so a request still succeeds if one model is unavailable or over quota. AI output is never added silently: by default it is placed in the annotation form for review, and every annotation records which model produced it.

Text for cross-document search is extracted once per document: with xml2 [@xml2] for HTML (excluding navigation elements such as the Quarto table of contents) and with pdftools [@pdftools] for PDF. Matching is case- and accent-insensitive through stringi [@stringi]. The browser applies the same normalisation to highlight each match.

The HTML, PDF and figure applications are available in Catalan, Spanish and English. All interface texts and AI templates are stored in JSON files, so a new language can be added without changing code. The language is chosen from the browser settings or a URL parameter. An optional anonymous usage log records events such as uploads, AI calls and searches, without IP addresses or document content, keeping only an approximate region and a daily pseudonymous visitor identifier.

The package includes a testthat [@testthat] test suite and passes `R CMD check` without errors, warnings or notes.

# Availability

`Comenta` is released under the MIT license and is available at https://github.com/idisba/comenta. Installation requires R ≥ 4.0.0 and can be performed via:

```r
devtools::install_github("idisba/comenta")
```

PDF annotation requires Python 3 with PyMuPDF; OCR of scanned PDFs additionally requires OCRmyPDF. AI features require an API key from one of the supported providers (several, such as Gemini and Groq, offer free tiers) or a local Ollama installation. Documentation includes installation guides, usage examples and a developer guide for contributors.

# Acknowledgments

This work was developed by the Bioinformatics team at Institut d'Investigació Sanitària Illes Balears (IDISBA).

# References
