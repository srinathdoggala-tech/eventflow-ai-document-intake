"""Builders for synthetic test documents."""

import io

from pypdf import PdfReader, PdfWriter
from reportlab.pdfgen.canvas import Canvas


def pdf(*pages: str) -> bytes:
    buffer = io.BytesIO()
    canvas = Canvas(buffer)
    for text in pages:
        for index, line in enumerate(text.splitlines()):
            canvas.drawString(72, 760 - 16 * index, line)
        canvas.showPage()
    canvas.save()
    return buffer.getvalue()


def encrypted_pdf(text: str) -> bytes:
    writer = PdfWriter(clone_from=PdfReader(io.BytesIO(pdf(text))))
    writer.encrypt("secret", algorithm="RC4-128")
    buffer = io.BytesIO()
    writer.write(buffer)
    return buffer.getvalue()


def zero_page_pdf() -> bytes:
    writer = PdfWriter()
    buffer = io.BytesIO()
    writer.write(buffer)
    return buffer.getvalue()


def realistic_pdf(sections: list[tuple[str, list[str]]]) -> bytes:
    """Build a multi-page structured PDF with headings, bullets, and wrapped body paragraphs."""
    buffer = io.BytesIO()
    canvas = Canvas(buffer)
    for heading, paragraphs in sections:
        y = 770
        canvas.setFont("Helvetica-Bold", 14)
        canvas.drawString(64, y, heading)
        y -= 24
        canvas.setFont("Helvetica", 10)
        for paragraph in paragraphs:
            words = paragraph.split()
            line = ""
            for word in words:
                candidate = f"{line} {word}".strip()
                if len(candidate) > 84 and line:
                    canvas.drawString(64, y, line)
                    y -= 14
                    line = word
                else:
                    line = candidate
            if line:
                canvas.drawString(64, y, line)
                y -= 20
        canvas.showPage()
    canvas.save()
    return buffer.getvalue()
