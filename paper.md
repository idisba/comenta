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

Scientific research increasingly relies on collaborative review of documents such as analysis reports, manuscripts and figures, yet existing annotation tools rarely integrate AI assistants or handle the formats produced by bioinformatics workflows. `Comenta` is an R package that provides four Shiny applications for annotating PDF documents, annotating HTML reports (including multi-chapter Quarto books), reviewing documents collaboratively and converting figures into editable presentations. The applications integrate cloud-based (Google Gemini) and local (Ollama) language models to interpret, summarise, analyse and translate selected content. Users can ask the AI about any selected passage without copying and pasting it, search for a term across all loaded documents, and work in Catalan, Spanish or English. Because local models are supported, sensitive documents never need to leave the institution.

# Statement of need

Research teams in biomedicine routinely review scientific documents: publications, sequencing and quality-control reports (e.g., MultiQC, FastQC), Quarto or R Markdown analysis reports and figures. General-purpose annotation software exists (e.g., Hypothesis, Mendeley), but these tools typically (1) lack specific support for bioinformatics report formats, (2) do not integrate AI-assisted interpretation, (3) cannot run models locally, which matters when documents contain unpublished or clinical data, and (4) offer limited support for collaborative review.

`Comenta` fills this gap with annotation capabilities tailored to scientific workflows. It enables researchers to:

- **Annotate PDFs** with permanent annotations and automatically generated summary pages using PyMuPDF [@pymupdf], with optional OCR for scanned documents.
- **Annotate HTML reports**, including several chapters of a self-contained Quarto book [@quarto] in one session, with links between chapters preserved in the viewer and in the exported files.
- **Ask the AI about any selection**: text selected in the PDF viewer, or any table, figure, paragraph or section of an HTML report, can be interpreted, summarised, analysed, translated or processed with a free-form instruction. The answer can then be added as an annotation, labelled with the model that produced it.
- **Search across all loaded documents**, ignoring case and accents, and jump to each match.
- **Review collaboratively** through a shared SQLite database with user authentication and attribution.
- **Convert figures into editable presentations**: PNG images and saved `ggplot2` objects are exported as editable PowerPoint graphics.

In addition, the PDF application links gene names, UniProt accessions, PubMed identifiers and DOIs in annotations to PubMed, NCBI Gene, UniProt and doi.org, which speeds up literature review.

# Implementation

`Comenta` is implemented as an R package using the Shiny [@shiny] framework, with bs4Dash [@bs4dash] for the user interface. The package provides four applications:

1. **PDF annotation** (`run_pdf()`): writes permanent annotations through PyMuPDF via reticulate [@reticulate]. The browser viewer uses PDF.js [@pdfjs] with a selectable text layer, so selected passages can be sent directly to the AI. Several PDFs can be loaded and annotated in one session.
2. **HTML annotation** (`run_public()`): JavaScript-based annotation of HTML reports, with AI actions on tables, figures, paragraphs and sections. Several documents can be loaded at once and exported as annotated HTML files. Nothing is stored on the server.
3. **Collaborative mode** (`run_colab()`): multi-user annotation with an SQLite database [@rsqlite] and authentication through shinymanager [@shinymanager].
4. **Figures to PowerPoint** (`run_grafics()`): converts PNG images and `ggplot2` objects into editable vector graphics in PowerPoint files using officer [@officer] and rvg [@rvg].

All AI features share a single prompt layer. The user writes a free-form instruction or chooses an editable template; the package adds the role, the response language and a word limit. When Gemini is used, the package tries several free-tier models in turn, so a request still succeeds if one model is unavailable or over quota. Ollama models run entirely on local hardware.

Text for cross-document search is extracted once per document: with xml2 [@xml2] for HTML (excluding navigation elements such as the Quarto table of contents) and with pdftools [@pdftools] for PDF. Matching is case- and accent-insensitive through stringi [@stringi]. The browser applies the same normalisation, so each result can be highlighted at its exact position.

The HTML and PDF applications are available in Catalan, Spanish and English. All interface texts and AI templates are stored in JSON files, so a new language can be added without changing code. The language is chosen from the browser settings or a URL parameter. An optional, anonymous usage log records events such as uploads, AI calls and searches, without IP addresses or document content. It keeps only an approximate region and a pseudonymous visitor identifier that changes daily, so institutions can monitor usage while respecting privacy requirements.

The package includes a testthat [@testthat] test suite and passes `R CMD check` without errors, warnings or notes.

# Availability

`Comenta` is released under the MIT license and is available at https://github.com/idisba/comenta. Installation requires R ≥ 4.0.0 and can be performed via:

```r
devtools::install_github("idisba/comenta")
```

PDF annotation requires Python 3 with PyMuPDF; OCR of scanned PDFs additionally requires OCRmyPDF. AI features require either a Google Gemini API key or a local Ollama installation. Documentation includes installation guides, usage examples and a developer guide for contributors.

# Acknowledgments

This work was developed by the Bioinformatics team at Institut d'Investigació Sanitària Illes Balears (IDISBA).

# References
